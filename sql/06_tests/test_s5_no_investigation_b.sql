-- =====================================================================
-- S5  Incident needs no investigation                         (owner: B, must pass)
-- EXPECTED RESULT (taskbook): no case is created; the incident is kept with its reason, reviewer and time;
--                             when it is reviewed again later, a case can be created.
-- Every step below must show PASS. Rolled back at the end. Run it in the casevault database.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, step VARCHAR(100), actual VARCHAR(100), result VARCHAR(4));
DECLARE @N INT, @cases_before INT, @c INT;

BEGIN TRANSACTION;
SET @cases_before = (SELECT COUNT(*) FROM cases);

INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 9;
SET @N = SCOPE_IDENTITY();

EXEC dbo.sp_review_incident @N, 'No Investigation Required', 21, 'Minor matter, no evidence to follow up';

INSERT @r VALUES ('Incident is No Investigation Required (status 5)',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = @N) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = @N) = 5 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Reason, reviewer and time are kept',
  CAST((SELECT reviewed_by FROM incidents WHERE incident_id = @N) AS VARCHAR(20)),
  CASE WHEN (SELECT reviewed_by FROM incidents WHERE incident_id = @N) = 21
        AND (SELECT reviewed_at FROM incidents WHERE incident_id = @N) IS NOT NULL
        AND (SELECT review_reason FROM incidents WHERE incident_id = @N) = 'Minor matter, no evidence to follow up' THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('No case was created',
  CAST((SELECT COUNT(*) FROM cases) - @cases_before AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM cases) = @cases_before
        AND NOT EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = @N) THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('The incident is kept, not deleted',
  CAST((SELECT COUNT(*) FROM incidents WHERE incident_id = @N) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM incidents WHERE incident_id = @N) THEN 'PASS' ELSE 'FAIL' END);

-- reviewed again later: a case can now be created (requires cognizable section under CrPC s.154)
EXEC dbo.sp_review_incident @N, 'Case Opened', 21, 'New information arrived', NULL, @c OUTPUT, NULL, '1';
INSERT @r VALUES ('Reviewed again: a case is created (Open Unassigned, status 1)',
  CAST((SELECT status_id FROM cases WHERE case_id = @c) AS VARCHAR(20)),
  CASE WHEN @c IS NOT NULL AND (SELECT status_id FROM cases WHERE case_id = @c) = 1 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('The incident is now Case Opened (status 3) and linked as Original',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = @N) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = @N) = 3
        AND EXISTS (SELECT 1 FROM case_incidents WHERE case_id = @c AND incident_id = @N AND link_type = 'Original') THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;
SELECT * FROM @r ORDER BY n;
GO
