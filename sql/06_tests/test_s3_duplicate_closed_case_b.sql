-- =====================================================================
-- S3  Duplicate report, original's case already closed       (owner: B, must pass)
-- EXPECTED RESULT (taskbook): the report is attached and flagged; the SHO decides whether to reopen.
-- The case is NOT reopened automatically. A flag (an update note saying "consider reopening") is left on
-- the case, and only an SHO, SDPO, or SP can then reopen it.
-- Every step below must show PASS. Rolled back at the end. Run it in the casevault database.
-- Uses: incident 3 and its case 3 (Closed).
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, step VARCHAR(100), actual VARCHAR(100), result VARCHAR(4));
DECLARE @D INT;

BEGIN TRANSACTION;

INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 1, reported_at) FROM incidents WHERE incident_id = 3;
SET @D = SCOPE_IDENTITY();

EXEC dbo.sp_mark_duplicate @D, 3, 21, 'Complainant came back with the same report';

INSERT @r VALUES ('Report is attached to the closed case 3',
  CAST((SELECT COUNT(*) FROM case_incidents WHERE case_id = 3 AND incident_id = @D) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM case_incidents WHERE case_id = 3 AND incident_id = @D AND link_type = 'Duplicate Report') THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('It is flagged: the case has a "consider reopening" note',
  CAST((SELECT COUNT(*) FROM investigation_updates WHERE case_id = 3 AND update_note LIKE CONCAT('Duplicate report ', @D, '%consider reopening%')) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM investigation_updates WHERE case_id = 3 AND update_note LIKE CONCAT('Duplicate report ', @D, '%consider reopening%')) THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('The case is still Closed (nothing was reopened automatically)',
  CAST((SELECT status_id FROM cases WHERE case_id = 3) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 3) = 5 THEN 'PASS' ELSE 'FAIL' END);

-- the SHO Model Town (Station 2, officer 21) decides to reopen
EXEC dbo.sp_change_case_status 3, 'Reopened', 21, 'Duplicate report shows the complainant has new information';
INSERT @r VALUES ('SP reopens the case (status 6)',
  CAST((SELECT status_id FROM cases WHERE case_id = 3) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 3) = 6 THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;
SELECT * FROM @r ORDER BY n;
GO
