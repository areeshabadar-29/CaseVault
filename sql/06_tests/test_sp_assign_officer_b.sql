-- =====================================================================
-- TEST: sp_assign_officer          (Member B)
-- EXPECTED RESULT: every row shows PASS. Error tests first (nothing changes),
-- then success tests inside a transaction that is rolled back at the end.
-- Seed facts used: SPs = officers 1 and 5; officer 4 is On Leave;
-- case 3 is Closed; case 8 is Open Unassigned with no assignments;
-- case 1 has officer 2 Primary, officer 3 Support; case 7 has officer 4 (on leave) Primary.
-- =====================================================================
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(80), expected VARCHAR(60), actual VARCHAR(200), result VARCHAR(4));
DECLARE @msg VARCHAR(200);

-- ---------- error tests (Cases 3 & 8 = Station 2 -> SHO Model Town 21; Case 1 & 7 = Station 1 -> SHO Gulberg 1) ----------
BEGIN TRY EXEC dbo.sp_assign_officer 8, 6, 'Primary', NULL, NULL, 2; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('IO without SHO/IC_INV authority rejected (U14)', 'Only an Active In-Charge...', @msg, CASE WHEN @msg LIKE 'Only an Active In-Charge Investigation, SHO, DSP Investigation%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 8, 4, 'Primary', NULL, NULL, 21; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Officer on leave rejected (U24)', 'Only an Active officer...', @msg, CASE WHEN @msg LIKE 'Only an Active officer%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 3, 6, 'Primary', NULL, NULL, 21; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Closed case rejected', 'Case is Closed...', @msg, CASE WHEN @msg LIKE 'Case is Closed%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 999, 6, 'Primary', NULL, NULL, 21; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Missing case rejected', 'Case does not exist.', @msg, CASE WHEN @msg LIKE 'Case does not exist%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 1, 2, 'Support', NULL, NULL, 1; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Same officer twice rejected', 'already has an active assignment', @msg, CASE WHEN @msg LIKE '%already has an active assignment%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 8, 6, 'Boss', NULL, NULL, 21; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Bad type rejected', 'Assignment type must be...', @msg, CASE WHEN @msg LIKE 'Assignment type must be%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 8, 6, 'Support', '2026-12-10', '2026-12-01', 21; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('End before start rejected', 'End date cannot be...', @msg, CASE WHEN @msg LIKE 'End date cannot be%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_assign_officer 8, 6, 'Temporary Cover', NULL, NULL, 21; SET @msg = 'no error'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Cover without any leave rejected', 'Temporary Cover needs a leave', @msg, CASE WHEN @msg LIKE 'Temporary Cover needs a leave%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- success tests (rolled back at the end) ----------
BEGIN TRANSACTION;

EXEC dbo.sp_assign_officer 8, 6, 'Primary', NULL, NULL, 21;
INSERT @r VALUES ('Primary on unassigned case -> status Open Assigned', '2',
   CAST((SELECT status_id FROM cases WHERE case_id = 8) AS VARCHAR(20)),
   CASE WHEN (SELECT status_id FROM cases WHERE case_id = 8) = 2 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Status change logged in investigation_updates', '1',
   CAST((SELECT COUNT(*) FROM investigation_updates WHERE case_id = 8 AND old_status_id = 1 AND new_status_id = 2) AS VARCHAR(20)),
   CASE WHEN (SELECT COUNT(*) FROM investigation_updates WHERE case_id = 8 AND old_status_id = 1 AND new_status_id = 2) = 1 THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_assign_officer 8, 7, 'Support', NULL, NULL, 21;
INSERT @r VALUES ('Support added, case still has 1 active Primary', '1',
   CAST((SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND assignment_type = 'Primary' AND end_date IS NULL) AS VARCHAR(20)),
   CASE WHEN (SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND assignment_type = 'Primary' AND end_date IS NULL) = 1 THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_assign_officer 8, 12, 'Primary', NULL, NULL, 5;   -- replace investigator (U23)
INSERT @r VALUES ('Replace Primary: old one ended, not deleted (U23)', '2 rows, 1 ended',
   CAST((SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND assignment_type = 'Primary') AS VARCHAR(20)) + ' rows, ' +
   CAST((SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND assignment_type = 'Primary' AND end_date IS NOT NULL) AS VARCHAR(20)) + ' ended',
   CASE WHEN (SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND assignment_type = 'Primary') = 2
         AND (SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND assignment_type = 'Primary' AND end_date IS NOT NULL) = 1
        THEN 'PASS' ELSE 'FAIL' END);

DECLARE @p7lv DATE = (SELECT from_date FROM officer_leaves WHERE leave_id = 1); EXEC dbo.sp_assign_officer 7, 6, 'Temporary Cover', @p7lv, NULL, 1;   -- leave looked up automatically
INSERT @r VALUES ('Temporary Cover finds the leave by itself', 'leave_id not null',
   ISNULL(CAST((SELECT TOP 1 leave_id FROM case_assignments WHERE case_id = 7 AND officer_id = 6) AS VARCHAR(20)), 'NULL'),
   CASE WHEN (SELECT TOP 1 leave_id FROM case_assignments WHERE case_id = 7 AND officer_id = 6) IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('Audit row written', '>= 1',
   CAST((SELECT COUNT(*) FROM audit_logs WHERE action = 'ASSIGN_OFFICER') AS VARCHAR(20)),
   CASE WHEN (SELECT COUNT(*) FROM audit_logs WHERE action = 'ASSIGN_OFFICER') >= 1 THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;

SELECT * FROM @r ORDER BY n;
