-- =====================================================================
-- TEST: Member B triggers
-- EXPECTED RESULT: every row shows PASS. Run in the casevault database.
-- Seed facts: incident 10 = duplicate of 9; 9 has a duplicate (10); 14 = No Investigation Required;
-- case 3 = Closed, case 8 = Open Unassigned, case 1 = Under Investigation; officer 4 = On Leave.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), actual VARCHAR(200), result VARCHAR(4));
DECLARE @msg VARCHAR(200);

-- ---------- Trigger 1a: duplicate chain ----------
BEGIN TRY UPDATE incidents SET duplicate_of_incident_id = 10, incident_status_id = 4 WHERE incident_id = 14; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Duplicate of a duplicate refused (U4)', @msg, CASE WHEN @msg LIKE 'An incident cannot be a duplicate of another duplicate%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY UPDATE incidents SET duplicate_of_incident_id = 13, incident_status_id = 4 WHERE incident_id = 9; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Incident that has duplicates cannot become a duplicate', @msg, CASE WHEN @msg LIKE 'Other incidents are duplicates of this one%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY UPDATE incidents SET incident_status_id = 4 WHERE incident_id = 14; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Status Duplicate without a link refused', @msg, CASE WHEN @msg LIKE 'Status Duplicate and the duplicate-of link%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- Trigger 1b: no case for a duplicate ----------
BEGIN TRY
  BEGIN TRANSACTION;
  INSERT INTO cases (status_id, created_by) VALUES (1, 1);
  INSERT INTO case_incidents (case_id, incident_id, link_type) VALUES (SCOPE_IDENTITY(), 10, 'Original');
  SET @msg = 'no error';
END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('Own case for a duplicate incident refused (U15)', @msg, CASE WHEN @msg LIKE 'A duplicate incident cannot have its own case%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY INSERT INTO case_incidents (case_id, incident_id, link_type) VALUES (8, 14, 'Duplicate Report'); SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Duplicate Report link for a non-duplicate refused', @msg, CASE WHEN @msg LIKE 'Only an incident marked as a duplicate%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- Trigger 2: status jump ----------
BEGIN TRY UPDATE cases SET status_id = 3 WHERE case_id = 8; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Open Unassigned -> Under Investigation refused (U25)', @msg, CASE WHEN @msg LIKE 'Illegal case status change%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY UPDATE cases SET status_id = 4 WHERE case_id = 3; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Closed -> On Hold refused (U25)', @msg, CASE WHEN @msg LIKE 'Illegal case status change%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- Trigger 3: non-Active officer ----------
BEGIN TRY INSERT INTO case_assignments (case_id, officer_id, assigned_by, assignment_type, start_date) VALUES (8, 4, 1, 'Support', CAST(SYSDATETIME() AS DATE)); SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Assignment to an officer on leave refused (U24)', @msg, CASE WHEN @msg LIKE 'Only an Active officer%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- things that must still work (rolled back) ----------
BEGIN TRANSACTION;

UPDATE cases SET status_id = 4 WHERE case_id = 1;      -- Under Investigation -> On Hold
INSERT @r VALUES ('Legal status change still works',
  CAST((SELECT status_id FROM cases WHERE case_id = 1) AS VARCHAR(20)),
  CASE WHEN (SELECT status_id FROM cases WHERE case_id = 1) = 4 THEN 'PASS' ELSE 'FAIL' END);

INSERT INTO case_assignments (case_id, officer_id, assigned_by, assignment_type, start_date)
VALUES (8, 6, 1, 'Support', CAST(SYSDATETIME() AS DATE));
INSERT @r VALUES ('Assignment to an Active officer still works',
  CAST((SELECT COUNT(*) FROM case_assignments WHERE case_id = 8 AND officer_id = 6) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM case_assignments WHERE case_id = 8 AND officer_id = 6) THEN 'PASS' ELSE 'FAIL' END);

UPDATE case_assignments SET end_date = CAST(SYSDATETIME() AS DATE) WHERE case_id = 7 AND officer_id = 4;
INSERT @r VALUES ('Ending an old assignment of an officer on leave is allowed',
  CAST((SELECT COUNT(*) FROM case_assignments WHERE case_id = 7 AND officer_id = 4 AND end_date IS NOT NULL) AS VARCHAR(20)),
  CASE WHEN EXISTS (SELECT 1 FROM case_assignments WHERE case_id = 7 AND officer_id = 4 AND end_date IS NOT NULL) THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;

SELECT * FROM @r ORDER BY n;
