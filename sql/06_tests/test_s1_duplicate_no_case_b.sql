-- =====================================================================
-- S1  Duplicate report, original has no case yet            (owner: B, must pass)
-- EXPECTED RESULT (taskbook): the second incident is marked Duplicate and points at the original;
--                             no new case is created.
-- Story: the same person reports the same incident again the next day.
-- Every step below must show PASS. The script works inside a transaction that is rolled back,
-- so the seed data is unchanged. Run it in the casevault database.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, step VARCHAR(100), actual VARCHAR(100), result VARCHAR(4));
DECLARE @O INT, @D INT, @cases_before INT;

BEGIN TRANSACTION;
SET @cases_before = (SELECT COUNT(*) FROM cases);

-- the original report, and the same complainant's report of the same event one day later (copies of incident 9)
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 9;
SET @O = SCOPE_IDENTITY();
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 1, reported_at) FROM incidents WHERE incident_id = 9;
SET @D = SCOPE_IDENTITY();

INSERT @r VALUES ('The system flags the pair as similar (only a suggestion)',
  CAST((SELECT COUNT(*) FROM v_similar_incident_candidates WHERE incident_1 = @O AND incident_2 = @D) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM v_similar_incident_candidates WHERE incident_1 = @O AND incident_2 = @D) THEN 'PASS' ELSE 'FAIL' END);

-- the SHO Model Town (Station 2, officer 21) decides
EXEC dbo.sp_mark_duplicate @D, @O, 21, 'Same complainant reported the same incident the next day';

INSERT @r VALUES ('Second incident is Duplicate (status 4)',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = @D) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = @D) = 4 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('It points at the original',
  CAST((SELECT duplicate_of_incident_id FROM incidents WHERE incident_id = @D) AS VARCHAR(20)),
  CASE WHEN (SELECT duplicate_of_incident_id FROM incidents WHERE incident_id = @D) = @O THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('No new case was created',
  CAST((SELECT COUNT(*) FROM cases) - @cases_before AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM cases) = @cases_before THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('The duplicate has no case link',
  CAST((SELECT COUNT(*) FROM case_incidents WHERE incident_id = @D) AS VARCHAR(20)),
  CASE WHEN NOT EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = @D) THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Reviewer and reason recorded',
  CAST((SELECT reviewed_by FROM incidents WHERE incident_id = @D) AS VARCHAR(20)),
  CASE WHEN (SELECT reviewed_by FROM incidents WHERE incident_id = @D) = 21
        AND (SELECT review_reason FROM incidents WHERE incident_id = @D) IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Original still needs a decision (Under Review, status 2)',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = @O) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = @O) = 2 THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;
SELECT * FROM @r ORDER BY n;
GO
