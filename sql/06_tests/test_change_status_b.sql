-- =====================================================================
-- TEST: sp_change_case_status          (Member B)
-- EXPECTED RESULT: every row shows PASS. Run in the casevault database.
-- Seed facts: case 1 Under Investigation (officer 2 Primary, 3 Support); case 3 Closed;
-- case 4 On Hold (officer 6 Primary); case 8 Open Unassigned; SPs = officers 1 and 5.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), actual VARCHAR(200), result VARCHAR(4));
DECLARE @msg VARCHAR(200);

-- ---------- error tests ----------
BEGIN TRY EXEC dbo.sp_change_case_status 1, 'On Hold', 2, NULL; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Note is required', @msg, CASE WHEN @msg LIKE 'A note explaining%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Flying', 2, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Unknown status rejected', @msg, CASE WHEN @msg LIKE 'Unknown case status%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Under Investigation', 2, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Same status rejected', @msg, CASE WHEN @msg LIKE 'The case already has that status%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 8, 'Under Investigation', 1, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Illegal jump Open Unassigned -> Under Investigation (U25)', @msg, CASE WHEN @msg LIKE 'That status change is not allowed%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 3, 'On Hold', 1, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Closed case cannot jump to On Hold (U25)', @msg, CASE WHEN @msg LIKE 'That status change is not allowed%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 3, 'Reopened', 6, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Reopen by non-SHO/SP rejected (U26)', @msg, CASE WHEN @msg LIKE 'Only an Active SHO or SP Investigation%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 1, 'On Hold', 10, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Officer not assigned to the case rejected', @msg, CASE WHEN @msg LIKE 'Only an in-scope SHO%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Closed', 1, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Closing without outcome rejected', @msg, CASE WHEN @msg LIKE 'Closing needs an outcome%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 1, 'On Hold', 2, 'x', 'Solved'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Outcome given when not closing rejected', @msg, CASE WHEN @msg LIKE 'A closure outcome only applies%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Closed', 1, 'x', 'Solved'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Closing with open evidence rejected (U27)', @msg, CASE WHEN @msg LIKE 'Case cannot be closed: some evidence%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- success tests (rolled back) ----------
BEGIN TRANSACTION;

EXEC dbo.sp_change_case_status 1, 'On Hold', 2, 'Waiting for lab results';
INSERT @r VALUES ('Assigned officer puts case 1 On Hold',
  CAST((SELECT status_id FROM cases WHERE case_id = 1) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 1) = 4 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('Change logged with old and new status',
  CAST((SELECT COUNT(*) FROM investigation_updates WHERE case_id = 1 AND old_status_id = 3 AND new_status_id = 4) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM investigation_updates WHERE case_id = 1 AND old_status_id = 3 AND new_status_id = 4) = 1 THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_change_case_status 4, 'Under Investigation', 6, 'Lab results received';
INSERT @r VALUES ('Case 4 On Hold -> Under Investigation',
  CAST((SELECT status_id FROM cases WHERE case_id = 4) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 4) = 3 THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_change_case_status 3, 'Reopened', 21, 'New witness came forward';
INSERT @r VALUES ('SHO Model Town reopens closed case 3: closed_at and outcome cleared',
  CAST((SELECT status_id FROM cases WHERE case_id = 3) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 3) = 6
        AND (SELECT closed_at FROM cases WHERE case_id = 3) IS NULL
        AND (SELECT closure_outcome FROM cases WHERE case_id = 3) IS NULL THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_assign_officer 3, 6, 'Primary', NULL, NULL, 21;
DECLARE @p6fr INT, @p6rev INT;
EXEC dbo.sp_prepare_final_report 3, 'Untraced', 6, 'Offender could not be traced.', @p6fr OUTPUT;
EXEC dbo.sp_forward_final_report @p6fr, 69;
EXEC dbo.sp_check_final_report @p6fr, 63;
EXEC dbo.sp_approve_final_report @p6fr, 5;
EXEC dbo.sp_submit_to_prosecution @p6fr, 1, 5, @p6rev OUTPUT;
EXEC dbo.sp_prosecutor_review_report @p6rev, 'Accepted for Filing', 78, NULL, 'Verified untraced report';
EXEC dbo.sp_file_report_in_court @p6fr, 78, 1, 'DPP-CS-C3';
EXEC dbo.sp_record_magistrate_decision @p6fr, 'Accepted', 69, NULL, 'Magistrate accepted untraced report', 1, 'JM-CS-C3';
EXEC dbo.sp_change_case_status 3, 'Closed', 21, 'Nothing further found', 'Unsolved';
INSERT @r VALUES ('SP closes case 3 again with an outcome',
  CAST((SELECT status_id FROM cases WHERE case_id = 3) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 3) = 5
        AND (SELECT closed_at FROM cases WHERE case_id = 3) IS NOT NULL
        AND (SELECT closure_outcome FROM cases WHERE case_id = 3) = 'Unsolved' THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('Audit rows written',
  CAST((SELECT COUNT(*) FROM audit_logs WHERE action = 'CHANGE_CASE_STATUS') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM audit_logs WHERE action = 'CHANGE_CASE_STATUS') >= 4 THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;

SELECT * FROM @r ORDER BY n;
