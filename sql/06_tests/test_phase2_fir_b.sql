-- test_phase2_fir_b.sql : run after a full rebuild. Expected: every row PASS.
SET NOCOUNT ON;
DECLARE @r TABLE (id INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @t NVARCHAR(200);

SELECT @n = COUNT(*) FROM legal_sections;
INSERT @r (test, result, detail) VALUES ('At least 8 legal sections are seeded', CASE WHEN @n >= 8 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM firs;
INSERT @r (test, result, detail) VALUES ('Every case has a seeded FIR (>= 8)', CASE WHEN @n >= 8 AND @n = (SELECT COUNT(*) FROM cases) THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM firs f WHERE NOT EXISTS (SELECT 1 FROM fir_sections fs WHERE fs.fir_id = f.fir_id);
INSERT @r (test, result, detail) VALUES ('Every FIR charges at least one section', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' FIRs without a section'));

SELECT @n = COUNT(*) FROM (SELECT station_id, fir_year, MAX(fir_no) AS mx, COUNT(*) AS cnt FROM firs GROUP BY station_id, fir_year) x WHERE x.mx <> x.cnt;
INSERT @r (test, result, detail) VALUES ('FIR numbers run 1, 2, 3 ... with no gaps per station and year', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' groups with gaps'));

SELECT @n = COUNT(*) FROM firs f JOIN incidents i ON i.incident_id = f.incident_id JOIN incident_statuses s ON s.incident_status_id = i.incident_status_id WHERE s.status_name <> 'Case Opened';
INSERT @r (test, result, detail) VALUES ('Every FIR belongs to an incident whose case was opened', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' violations'));

SELECT @n = COUNT(*) FROM v_fir_register;
INSERT @r (test, result, detail) VALUES ('FIR register view matches total FIR count', CASE WHEN @n = (SELECT COUNT(*) FROM firs) AND @n >= 8 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @t = fir_label FROM v_fir_register WHERE incident_id = 1;
INSERT @r (test, result, detail) VALUES ('Incident 1 has FIR number 1/2026', CASE WHEN @t = '1/2026' THEN 'PASS' ELSE 'FAIL' END, @t);

SELECT @t = sections FROM v_fir_register WHERE incident_id = 2;
INSERT @r (test, result, detail) VALUES ('The FIR for incident 2 charges PPC 392', CASE WHEN @t = 'PPC 392' THEN 'PASS' ELSE 'FAIL' END, @t);

-- Rejections. Each runs in its own transaction and is rolled back, so the data stays as it was.
-- 1. second FIR for the same incident
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, 1, 2, 999, '2026-11-20T10:00:00', 'x');
  INSERT @r (test, result, detail) VALUES ('A second FIR for the same incident is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('A second FIR for the same incident is rejected', CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 2. FIR for a duplicate incident (incident 10 is a Duplicate)
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (2, 10, 7, 999, '2026-11-29T10:00:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR for a duplicate incident is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR for a duplicate incident is rejected', CASE WHEN ERROR_NUMBER() = 50210 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- For the next four tests create a temporary Case Opened incident inside each rolled-back transaction
-- (firs can never be deleted per CrPC s.154!).
-- 3. wrong station
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
  VALUES (1, 1, 1, 3, 2, 1, '2026-11-02T21:00:00', '2026-11-03T09:30:00');
  DECLARE @tmp3 INT = SCOPE_IDENTITY();
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (2, @tmp3, 2, 999, '2026-11-03T10:30:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR at the wrong station is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR at the wrong station is rejected', CASE WHEN ERROR_NUMBER() = 50211 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 4. registered before the incident was reported
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
  VALUES (1, 1, 1, 3, 2, 1, '2026-11-02T21:00:00', '2026-11-03T09:30:00');
  DECLARE @tmp4 INT = SCOPE_IDENTITY();
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, @tmp4, 2, 999, '2026-11-01T10:00:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR dated before the report is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR dated before the report is rejected', CASE WHEN ERROR_NUMBER() = 50212 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 5. registered by an officer of another station (officer 5 belongs to station 2)
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
  VALUES (1, 1, 1, 3, 2, 1, '2026-11-02T21:00:00', '2026-11-03T09:30:00');
  DECLARE @tmp5 INT = SCOPE_IDENTITY();
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, @tmp5, 5, 999, '2026-11-03T10:30:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR registered by an officer of another station is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR registered by an officer of another station is rejected', CASE WHEN ERROR_NUMBER() = 50213 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 6. the same FIR number twice at one station in one year (station 1 already has 2/2026)
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
  VALUES (1, 1, 1, 3, 2, 1, '2026-11-02T21:00:00', '2026-11-03T09:30:00');
  DECLARE @tmp6 INT = SCOPE_IDENTITY();
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, @tmp6, 2, 2, '2026-11-03T10:30:00', 'x');
  INSERT @r (test, result, detail) VALUES ('Duplicate FIR number at a station in a year is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Duplicate FIR number at a station in a year is rejected', CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT test, result, detail FROM @r ORDER BY id;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed, COUNT(*) AS total FROM @r;
