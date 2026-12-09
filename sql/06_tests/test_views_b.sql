-- =====================================================================
-- TEST: Member B views
-- EXPECTED RESULT: every row shows PASS. Run in the casevault database.
-- Seed facts: 8 cases, case 3 is Closed, case 8 is Open Unassigned (no assignments),
-- every case has an Original incident, incident 10 is a duplicate of 9.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), actual VARCHAR(100), result VARCHAR(4));

INSERT @r VALUES ('v_open_cases_by_station: no Closed rows',
  CAST((SELECT COUNT(*) FROM v_open_cases_by_station WHERE status_name = 'Closed') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_open_cases_by_station WHERE status_name = 'Closed') = 0 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_open_cases_by_station: counts add up to total open cases',
  CAST((SELECT SUM(open_cases) FROM v_open_cases_by_station) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(open_cases) FROM v_open_cases_by_station) = (SELECT COUNT(*) FROM cases WHERE status_id <> 5) THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_unassigned_cases: case 8 is listed',
  CAST((SELECT COUNT(*) FROM v_unassigned_cases WHERE case_id = 8) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_unassigned_cases WHERE case_id = 8) = 1 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_unassigned_cases: closed case 3 and assigned case 1 are not listed',
  CAST((SELECT COUNT(*) FROM v_unassigned_cases WHERE case_id IN (1, 3)) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_unassigned_cases WHERE case_id IN (1, 3)) = 0 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_case_timeline: every case has a "Case opened" event',
  CAST((SELECT COUNT(DISTINCT case_id) FROM v_case_timeline WHERE event_type = 'Case opened') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(DISTINCT case_id) FROM v_case_timeline WHERE event_type = 'Case opened') = (SELECT COUNT(*) FROM cases) THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_case_timeline: closed case 3 has a "Case closed" event',
  CAST((SELECT COUNT(*) FROM v_case_timeline WHERE case_id = 3 AND event_type = 'Case closed') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_case_timeline WHERE case_id = 3 AND event_type = 'Case closed') = 1 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_case_timeline: case 1 shows all its updates (count matches the table)',
  CAST((SELECT COUNT(*) FROM v_case_timeline WHERE case_id = 1 AND event_type = 'Update') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_case_timeline WHERE case_id = 1 AND event_type = 'Update')
          = (SELECT COUNT(*) FROM investigation_updates WHERE case_id = 1) THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_similar_incident_candidates: decided pair 9 and 10 is not suggested',
  CAST((SELECT COUNT(*) FROM v_similar_incident_candidates WHERE incident_1 = 9 AND incident_2 = 10) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_similar_incident_candidates WHERE incident_1 = 9 AND incident_2 = 10) = 0 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('v_similar_incident_candidates: each pair listed once (smaller id first)',
  CAST((SELECT COUNT(*) FROM v_similar_incident_candidates WHERE incident_1 >= incident_2) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM v_similar_incident_candidates WHERE incident_1 >= incident_2) = 0 THEN 'PASS' ELSE 'FAIL' END);

SELECT * FROM @r ORDER BY n;

-- Look at the data (no pass/fail, for your own checking and for the viva):
SELECT * FROM v_open_cases_by_station ORDER BY station_name, status_name;
SELECT * FROM v_unassigned_cases ORDER BY days_waiting DESC;
SELECT * FROM v_case_timeline WHERE case_id = 1 ORDER BY event_time;
SELECT * FROM v_similar_incident_candidates ORDER BY incident_1, incident_2;
