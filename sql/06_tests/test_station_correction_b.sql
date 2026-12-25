-- =====================================================================
-- U11  The SHO / SP corrects the station during review          (owner: B)
-- EXPECTED RESULT: sp_review_incident with the optional @station_id changes incidents.station_id,
--   the new case takes that station (cases have no station column, the Original incident gives it),
--   the change is audited as CORRECT_STATION, a station that does not exist is rejected (50148),
--   and leaving @station_id out changes nothing.
-- Every step must show PASS. Rolled back at the end. Run it in the casevault database.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, step VARCHAR(100), actual VARCHAR(100), result VARCHAR(4));
DECLARE @A INT, @B INT, @old_station INT, @new_station INT, @c INT, @c2 INT, @audits_before INT, @msg VARCHAR(200);

BEGIN TRANSACTION;

-- two copies of incident 9 (status Reported)
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 9;
SET @A = SCOPE_IDENTITY();
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 9;
SET @B = SCOPE_IDENTITY();

SET @old_station = (SELECT station_id FROM incidents WHERE incident_id = @A);
SET @new_station = (SELECT TOP 1 station_id FROM police_stations WHERE station_id <> @old_station ORDER BY station_id);
SET @audits_before = (SELECT COUNT(*) FROM audit_logs WHERE action = 'CORRECT_STATION');

-- 1. correct the station while opening the case (supplying valid cognizable section 3 = PPC 379)
EXEC dbo.sp_review_incident @A, 'Case Opened', 21, NULL, NULL, @c OUTPUT, @new_station, '3';
INSERT @r VALUES ('Incident station is corrected', CAST((SELECT station_id FROM incidents WHERE incident_id = @A) AS VARCHAR(20)),
  CASE WHEN (SELECT station_id FROM incidents WHERE incident_id = @A) = @new_station THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('The case takes the corrected station (via its Original incident)',
  CAST((SELECT i.station_id FROM case_incidents ci JOIN incidents i ON i.incident_id = ci.incident_id WHERE ci.case_id = @c AND ci.link_type = 'Original') AS VARCHAR(20)),
  CASE WHEN (SELECT i.station_id FROM case_incidents ci JOIN incidents i ON i.incident_id = ci.incident_id WHERE ci.case_id = @c AND ci.link_type = 'Original') = @new_station THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('The correction is audited (CORRECT_STATION)',
  CAST((SELECT COUNT(*) FROM audit_logs WHERE action = 'CORRECT_STATION') - @audits_before AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM audit_logs WHERE action = 'CORRECT_STATION') = @audits_before + 1 THEN 'PASS' ELSE 'FAIL' END);

-- 2. leaving @station_id out changes nothing
EXEC dbo.sp_review_incident @B, 'Case Opened', 21, NULL, NULL, @c2 OUTPUT, NULL, '3';
INSERT @r VALUES ('Without @station_id the station is unchanged', CAST((SELECT station_id FROM incidents WHERE incident_id = @B) AS VARCHAR(20)),
  CASE WHEN (SELECT station_id FROM incidents WHERE incident_id = @B) = @old_station THEN 'PASS' ELSE 'FAIL' END);

-- 3. a station that does not exist is rejected (runs last: the procedure rolls back when it rejects)
DECLARE @C3 INT;
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 9;
SET @C3 = SCOPE_IDENTITY();
BEGIN TRY
  EXEC dbo.sp_review_incident @C3, 'No Investigation Required', 21, 'x', NULL, NULL, 9999;
  SET @msg = 'no error';
END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('A station that does not exist is rejected', @msg,
  CASE WHEN @msg = 'The station does not exist.' THEN 'PASS' ELSE 'FAIL' END);

IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SELECT * FROM @r ORDER BY n;
GO
