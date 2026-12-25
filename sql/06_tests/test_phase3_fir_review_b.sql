-- test_phase3_fir_review_b.sql : run on casevault after a full rebuild. Expected: every row PASS (or SKIP).
-- Every test is rolled back, so the data stays as it was.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));

DECLARE @A INT, @B INT, @C INT, @cog INT, @non INT, @case INT, @fir INT, @n INT, @n2 INT, @msg VARCHAR(400);
DECLARE @stA INT, @maxbefore INT, @newst INT;

-- create three fresh incidents waiting for review (copied from incident 1, status Reported); removed again at the end
DECLARE @new TABLE (incident_id INT);
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at)
  OUTPUT inserted.incident_id INTO @new
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, DATEADD(DAY, -1, SYSDATETIME()) FROM incidents WHERE incident_id = 1
UNION ALL SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, DATEADD(DAY, -1, SYSDATETIME()) FROM incidents WHERE incident_id = 1
UNION ALL SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, DATEADD(DAY, -1, SYSDATETIME()) FROM incidents WHERE incident_id = 1;
SELECT @A = MIN(incident_id) FROM @new;
SELECT @B = MIN(incident_id) FROM @new WHERE incident_id > @A;
SELECT @C = MAX(incident_id) FROM @new;
SELECT @cog = MIN(section_id) FROM legal_sections WHERE is_cognizable = 1;
SELECT @non = MIN(section_id) FROM legal_sections WHERE is_cognizable = 0;
SELECT @stA = station_id FROM incidents WHERE incident_id = @A;

IF @A IS NULL OR @C IS NULL OR @cog IS NULL
BEGIN
  INSERT @r (test, result, detail) VALUES ('Setup: three reviewable incidents and a cognizable section', 'FAIL', 'not found in seed data');
  SELECT * FROM @r; RETURN;
END

-- 1-4. Case Opened creates the FIR with its sections
SELECT @maxbefore = ISNULL(MAX(fir_no), 0) FROM firs WHERE station_id = @stA AND fir_year = YEAR(SYSDATETIME());
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @A, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, @cog;
SELECT @fir = fir_id FROM firs WHERE incident_id = @A;
SELECT @n = COUNT(*) FROM firs WHERE incident_id = @A AND station_id = @stA;
SELECT @n2 = COUNT(*) FROM fir_sections WHERE fir_id = @fir AND section_id = @cog;
DECLARE @no INT = (SELECT fir_no FROM firs WHERE fir_id = @fir);
DECLARE @vw INT = (SELECT COUNT(*) FROM v_fir_register WHERE incident_id = @A AND case_id = @case);
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('1 Case Opened registers one FIR at the incident station', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('FIRs found: ', @n));
INSERT @r (test, result, detail) VALUES ('2 The FIR number is the next one for that station and year', CASE WHEN @no = @maxbefore + 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('number ', @no, ', previous highest ', @maxbefore));
INSERT @r (test, result, detail) VALUES ('3 The given section is stored on the FIR', CASE WHEN @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @n2));
INSERT @r (test, result, detail) VALUES ('4 The FIR shows in the FIR register with its case', CASE WHEN @vw = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @vw));

-- 5. Case Opened without sections is REJECTED under CrPC s.154 (error 50601)
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_review_incident @B, 'Case Opened', 1, NULL, NULL, @case OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
SELECT @n = COUNT(*) FROM firs WHERE incident_id = @B;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 Without sections Case Opened is rejected (CrPC s.154 requires cognizable section)', CASE WHEN @msg LIKE '%cognizable legal section%' AND @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('FIRs ', @n, '; ', @msg));

-- 6. additional sections can be added later; a repeated section is rejected
DECLARE @cog2 INT = (SELECT MIN(section_id) FROM legal_sections WHERE is_cognizable = 1 AND section_id > @cog);
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @B, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, @cog;
SELECT @fir = fir_id FROM firs WHERE incident_id = @B;
EXEC dbo.sp_add_fir_section @fir, @cog2, 1;
SELECT @n = COUNT(*) FROM fir_sections WHERE fir_id = @fir AND section_id = @cog2;
SET @msg = 'no error';
BEGIN TRY EXEC dbo.sp_add_fir_section @fir, @cog2, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6a Additional section can be added to an FIR later', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @n));
INSERT @r (test, result, detail) VALUES ('6b The same section cannot be added twice', CASE WHEN @msg LIKE '%already on the FIR%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- 7. unknown section id is rejected and nothing is created
SET @msg = 'no error';
BEGIN TRY EXEC dbo.sp_review_incident @C, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, '99999'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SELECT @n = COUNT(*) FROM firs WHERE incident_id = @C;
SELECT @n2 = incident_status_id FROM incidents WHERE incident_id = @C;
INSERT @r (test, result, detail) VALUES ('7 An unknown section id is rejected, nothing created', CASE WHEN @msg LIKE '%does not exist%' AND @n = 0 AND @n2 IN (1, 2) THEN 'PASS' ELSE 'FAIL' END, @msg);

-- 8. only non-cognizable sections: rejected
IF @non IS NULL
  INSERT @r (test, result, detail) VALUES ('8 Only non-cognizable sections are rejected', 'SKIP', 'no non-cognizable section in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRY EXEC dbo.sp_review_incident @C, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, @non; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  SELECT @n = COUNT(*) FROM firs WHERE incident_id = @C;
  SELECT @n2 = incident_status_id FROM incidents WHERE incident_id = @C;
  INSERT @r (test, result, detail) VALUES ('8 Only non-cognizable sections are rejected', CASE WHEN @msg LIKE '%non-cognizable%' AND @n = 0 AND @n2 IN (1, 2) THEN 'PASS' ELSE 'FAIL' END, @msg);
END

-- 9. sections given with another outcome are rejected
SET @msg = 'no error';
BEGIN TRY EXEC dbo.sp_review_incident @C, 'Invalid', 1, 'x', NULL, @case OUTPUT, NULL, @cog; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 Sections with an outcome other than Case Opened are rejected', CASE WHEN @msg LIKE '%only be given%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- 10. No Investigation Required = daily register entry, no FIR
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @C, 'No Investigation Required', 1, 'Minor quarrel, parties settled';
SELECT @n = COUNT(*) FROM v_daily_register WHERE incident_id = @C AND reason = 'Minor quarrel, parties settled';
SELECT @n2 = COUNT(*) FROM firs WHERE incident_id = @C;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 No Investigation Required appears in the daily register, with no FIR', CASE WHEN @n = 1 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('register rows ', @n, ', FIRs ', @n2));

-- 11. station correction: the FIR follows the corrected station and is registered by an officer there
SELECT TOP 1 @newst = o.station_id FROM officers o WHERE o.station_id <> @stA ORDER BY o.station_id;
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @A, 'Case Opened', 1, NULL, NULL, @case OUTPUT, @newst, @cog;
SELECT @n = COUNT(*) FROM firs f JOIN officers o ON o.officer_id = f.registered_by
WHERE f.incident_id = @A AND f.station_id = @newst AND o.station_id = @newst;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 With a corrected station, the FIR belongs to the new station', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @n));

DELETE FROM incidents WHERE incident_id IN (@A, @B, @C);
SELECT n, test, result, detail FROM @r ORDER BY n;
GO
