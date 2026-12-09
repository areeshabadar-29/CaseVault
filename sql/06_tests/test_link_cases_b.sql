-- =====================================================================
-- TEST: sp_link_related_cases          (Member B)
-- EXPECTED RESULT: every row shows PASS.
-- Run in the casevault database.
-- Seed facts: relationships (1,7) Same Suspect Confirmed; (1,2) Similar Method Suspected.
-- SPs = officers 1 and 5; officer 4 is On Leave.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), actual VARCHAR(200), result VARCHAR(4));
DECLARE @msg VARCHAR(200);

-- ---------- error tests ----------
BEGIN TRY EXEC dbo.sp_link_related_cases 3, 3, 'Same Suspect', 'Suspected', 2, NULL, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Case related to itself rejected', @msg, CASE WHEN @msg LIKE 'A case cannot be related%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_link_related_cases 3, 4, 'Same Suspect', 'Suspected', 4, NULL, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Officer on leave cannot raise a link', @msg, CASE WHEN @msg LIKE 'Only an Active officer%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_link_related_cases 3, 4, 'Same Suspect', 'Confirmed', 2, NULL, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Confirmed without approver rejected', @msg, CASE WHEN @msg LIKE 'Confirming or disproving%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_link_related_cases 3, 4, 'Same Suspect', 'Confirmed', 2, 3, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Confirmed by IO without SHO/SP authority rejected', @msg, CASE WHEN @msg LIKE 'Confirming or disproving%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_link_related_cases 3, 999, 'Same Suspect', 'Suspected', 2, NULL, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Missing case rejected', @msg, CASE WHEN @msg LIKE 'One of the cases does not exist%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_link_related_cases 7, 1, 'Same Suspect', 'Suspected', 2, NULL, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Confirmed link cannot go back to Suspected', @msg, CASE WHEN @msg LIKE 'A confirmed relationship cannot%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_link_related_cases 2, 1, 'Similar Method', 'Suspected', 2, NULL, 'x'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Same status twice rejected', @msg, CASE WHEN @msg LIKE 'This relationship already has%' THEN 'PASS' ELSE 'FAIL' END);

-- ---------- success tests (rolled back) ----------
BEGIN TRANSACTION;

EXEC dbo.sp_link_related_cases 5, 4, 'Same Location', 'Suspected', 2, NULL, 'Both near the market';
INSERT @r VALUES ('New link stored smaller id first (4,5)',
  (SELECT CONCAT(case_id_1, ',', case_id_2) FROM case_relationships WHERE relationship_type = 'Same Location'),
  CASE WHEN EXISTS (SELECT 1 FROM case_relationships WHERE relationship_type = 'Same Location' AND case_id_1 = 4 AND case_id_2 = 5) THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_link_related_cases 2, 1, 'Similar Method', 'Confirmed', 2, 1, 'Same entry method confirmed';   -- reverse order, same pair
INSERT @r VALUES ('Reverse order finds the existing link and confirms it (no duplicate row)',
  CAST((SELECT COUNT(*) FROM case_relationships) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM case_relationships) = 3
        AND (SELECT relationship_status FROM case_relationships WHERE case_id_1 = 1 AND case_id_2 = 2) = 'Confirmed'
       THEN 'PASS' ELSE 'FAIL' END);
-- 3 rows = 2 seed + the new Same Location one

INSERT @r VALUES ('Both cases got a note',
  CAST((SELECT COUNT(*) FROM investigation_updates WHERE update_note LIKE 'Related to case%') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM investigation_updates WHERE update_note LIKE 'Related to case%') = 4 THEN 'PASS' ELSE 'FAIL' END);

INSERT @r VALUES ('Audit rows written',
  CAST((SELECT COUNT(*) FROM audit_logs WHERE action = 'LINK_CASES') AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM audit_logs WHERE action = 'LINK_CASES') >= 2 THEN 'PASS' ELSE 'FAIL' END);

ROLLBACK TRANSACTION;

SELECT * FROM @r ORDER BY n;
