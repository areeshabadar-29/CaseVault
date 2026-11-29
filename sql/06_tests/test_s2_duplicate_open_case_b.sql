-- =====================================================================
-- S2  Duplicate report, original already has a case          (owner: B, must pass)
-- EXPECTED RESULT (taskbook): the report is linked to the same case in case_incidents; the investigators
--                             get an update note; no new case is created.
-- Every step below must show PASS. Rolled back at the end. Run it in the casevault database.
-- Uses: incident 1 and its case 1 (an open case).
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, step VARCHAR(100), actual VARCHAR(100), result VARCHAR(4));
DECLARE @D INT, @cases_before INT, @status_before INT, @notes_before INT;

BEGIN TRANSACTION;
SET @cases_before  = (SELECT COUNT(*) FROM cases);
SET @status_before = (SELECT status_id FROM cases WHERE case_id = 1);
SET @notes_before  = (SELECT COUNT(*) FROM investigation_updates WHERE case_id = 1);

INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 1, reported_at) FROM incidents WHERE incident_id = 1;
SET @D = SCOPE_IDENTITY();

EXEC dbo.sp_mark_duplicate @D, 1, 1, 'Second report of the same event';

INSERT @r VALUES ('New report is Duplicate of incident 1',
  CAST((SELECT duplicate_of_incident_id FROM incidents WHERE incident_id = @D) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = @D) = 4
        AND (SELECT duplicate_of_incident_id FROM incidents WHERE incident_id = @D) = 1 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Linked to case 1 as a Duplicate Report in case_incidents',
  CAST((SELECT COUNT(*) FROM case_incidents WHERE case_id = 1 AND incident_id = @D AND link_type = 'Duplicate Report') AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM case_incidents WHERE case_id = 1 AND incident_id = @D AND link_type = 'Duplicate Report') THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Investigators get an update note on case 1',
  CAST((SELECT COUNT(*) FROM investigation_updates WHERE case_id = 1) - @notes_before AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM investigation_updates WHERE case_id = 1) = @notes_before + 1
        AND EXISTS (SELECT 1 FROM investigation_updates WHERE case_id = 1 AND update_note LIKE CONCAT('Duplicate report ', @D, ' linked%'))
       THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('No new case was created',
  CAST((SELECT COUNT(*) FROM cases) - @cases_before AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM cases) = @cases_before THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Case 1 status is unchanged',
  CAST((SELECT status_id FROM cases WHERE case_id = 1) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 1) = @status_before THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;
SELECT * FROM @r ORDER BY n;
GO
