-- =====================================================================
-- TEST: sp_review_incident + sp_mark_duplicate        (Member B)
-- EXPECTED RESULT: every row shows PASS.
-- Seed facts used: SPs = officers 1 and 5; incidents 1-8 have cases 1-8;
-- 9 = Under Review, no case; 10 = duplicate of 9; 11 = duplicate of 1; 12 = duplicate of 3 (closed case);
-- 13, 14 = No Investigation Required; 15 = Invalid.
-- =====================================================================
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), actual VARCHAR(200), result VARCHAR(4));
DECLARE @msg VARCHAR(200), @c INT;

-- ---------- error tests (nothing changes; incidents 9,15 = Station 2 SHO 21; incident 14 = Station 3 SHO 23; incident 1,2 = Station 1 SHO 1) ----------
BEGIN TRY EXEC dbo.sp_review_incident 9, 'Invalid', 2, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Review by IO without SHO authority rejected (U14)', @msg, CASE WHEN @msg LIKE 'Only an Active SHO%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_review_incident 9, 'Invalid', 21, NULL; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Invalid without reason rejected', @msg, CASE WHEN @msg LIKE 'A reason is required%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_review_incident 9, 'Maybe', 21, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Unknown outcome rejected', @msg, CASE WHEN @msg LIKE 'Outcome must be%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_review_incident 15, 'Case Opened', 21, NULL, NULL, NULL, NULL, '1'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Invalid report is final', @msg, CASE WHEN @msg LIKE 'Invalid reports are final%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_review_incident 1, 'Invalid', 1, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Incident with a case cannot be reviewed again', @msg, CASE WHEN @msg LIKE 'This incident already has a case%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_review_incident 9, 'Duplicate', 21, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Duplicate without original rejected', @msg, CASE WHEN @msg LIKE 'Say which incident%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_mark_duplicate 14, 14, 23, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Duplicate of itself rejected', @msg, CASE WHEN @msg LIKE 'An incident cannot be a duplicate of itself%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_mark_duplicate 14, 10, 23, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Duplicate of a duplicate rejected (U4)', @msg, CASE WHEN @msg LIKE 'The original is itself a duplicate%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_mark_duplicate 2, 9, 1, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Incident with its own case cannot be duplicate (U15)', @msg, CASE WHEN @msg LIKE '%already has its own case%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_mark_duplicate 14, 15, 23, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Duplicate of an Invalid original rejected', @msg, CASE WHEN @msg LIKE 'The original report is Invalid%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_mark_duplicate 14, 9, 2, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('mark_duplicate by IO without SHO authority rejected', @msg, CASE WHEN @msg LIKE 'Only an Active SHO%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- success tests (rolled back at the end) ----------
BEGIN TRANSACTION;

-- situation 1: original (9) has no case yet (incident 14 belongs to Station 3 -> SHO Anarkali 23)
EXEC dbo.sp_mark_duplicate 14, 9, 23, 'Same complainant, same event';
INSERT @r VALUES ('Situation 1: incident 14 becomes Duplicate (status 4)',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = 14) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = 14) = 4 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Situation 1: no link row, original has no case yet',
  CAST((SELECT COUNT(*) FROM case_incidents WHERE incident_id = 14) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM case_incidents WHERE incident_id = 14) = 0 THEN 'PASS' ELSE 'FAIL' END);

-- situation 3: original's case is closed (case 3); incident 13 is Station 1 -> SHO Gulberg 1
EXEC dbo.sp_mark_duplicate 13, 3, 1, 'Complainant came back';
INSERT @r VALUES ('Situation 3: linked to closed case 3 with a reopen note',
  CAST((SELECT COUNT(*) FROM investigation_updates WHERE case_id = 3 AND update_note LIKE '%consider reopening%') AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM case_incidents WHERE case_id = 3 AND incident_id = 13)
        AND EXISTS (SELECT 1 FROM investigation_updates WHERE case_id = 3 AND update_note LIKE '%consider reopening%')
       THEN 'PASS' ELSE 'FAIL' END);

-- case opened from 9 (Station 2 -> SHO Model Town 21): its earlier duplicates (10 and 14) join the new case
EXEC dbo.sp_review_incident 9, 'Case Opened', 21, NULL, NULL, @c OUTPUT, NULL, '1';
INSERT @r VALUES ('Case Opened: new case is Open Unassigned (status 1)',
  CAST((SELECT status_id FROM cases WHERE case_id = @c) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = @c) = 1 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Case Opened: original + 2 duplicates linked (3 rows)',
  CAST((SELECT COUNT(*) FROM case_incidents WHERE case_id = @c) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM case_incidents WHERE case_id = @c) = 3 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Case Opened: incident 9 is status 3',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = 9) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = 9) = 3 THEN 'PASS' ELSE 'FAIL' END);

-- U5: 11 was marked duplicate of 1; reverse it, then mark again
EXEC dbo.sp_review_incident 11, 'No Investigation Required', 1, 'Marked duplicate by mistake';
INSERT @r VALUES ('Reverse duplicate (U5): link removed, status 5',
  CAST((SELECT incident_status_id FROM incidents WHERE incident_id = 11) AS VARCHAR(20)),
  CASE WHEN (SELECT incident_status_id FROM incidents WHERE incident_id = 11) = 5
        AND NOT EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = 11)
        AND (SELECT duplicate_of_incident_id FROM incidents WHERE incident_id = 11) IS NULL
       THEN 'PASS' ELSE 'FAIL' END);

-- situation 2 + U7 re-review: 11 (No Investigation Required) is marked a duplicate of 1 (open case)
EXEC dbo.sp_mark_duplicate 11, 1, 1, 'On second look it is the same event';
INSERT @r VALUES ('Situation 2: linked to open case 1 (U7 re-review allowed)',
  CAST((SELECT COUNT(*) FROM case_incidents WHERE case_id = 1 AND incident_id = 11) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM case_incidents WHERE case_id = 1 AND incident_id = 11 AND link_type = 'Duplicate Report') THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('Audit rows written', 
  CAST((SELECT COUNT(*) FROM audit_logs WHERE action IN ('MARK_DUPLICATE','OPEN_CASE','REVIEW_INCIDENT','REVERSE_DUPLICATE')) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM audit_logs WHERE action IN ('MARK_DUPLICATE','OPEN_CASE','REVIEW_INCIDENT','REVERSE_DUPLICATE')) >= 5 THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;

SELECT * FROM @r ORDER BY n;
