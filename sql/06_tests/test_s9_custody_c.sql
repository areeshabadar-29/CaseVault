-- test_s9_custody_c.sql 
-- S9: evidence transferred by someone who is not the holder, and evidence deleted. Both must be rejected.
-- The script also checks the other custody rules (receiver, final disposition, authorization, collecting
-- rules) and the statement rules (U46 only an assigned officer records a statement, U47 never edited).
--
-- Needs: a database built from build_all.sql (all seeds and all logic files).
-- Seed facts used: evidence 7 (case 4) is In Custody and held by officer 6; evidence 5 (case 3) is Sent to Court;
--   officer 8 is Retired; officer 4 is On Leave; officer 2 is Primary on case 1; officer 5 is SP Operations
--   who is not on case 1; participant 1 is the complainant of case 1.
--
-- EXPECTED: every row of the result grid shows PASS and the last grid says "0 FAIL".
-- Every check is a rejection except one valid statement (E4), so the script can be run again;
-- each run adds one more statement.

SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (
  step      INT IDENTITY(1,1),
  test_name VARCHAR(150) NOT NULL,
  expected  VARCHAR(80)  NOT NULL,
  actual    VARCHAR(80)  NOT NULL,
  result AS (CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END)
);

DECLARE @transfers_before  INT = (SELECT COUNT(*) FROM evidence_transfers);
DECLARE @evidence_before   INT = (SELECT COUNT(*) FROM evidence);
DECLARE @statements_before INT = (SELECT COUNT(*) FROM statements);
DECLARE @holder7_before    INT = (SELECT current_holder_id FROM evidence WHERE evidence_id = 7);
DECLARE @tid INT, @sid INT, @eid INT;

-- ===== A. transfer by someone who is not the holder (the S9 rule) =====
BEGIN TRY
  EXEC dbo.sp_transfer_evidence 7, 3, 7, NULL, 'S9: sender is not the holder', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('A1 procedure: sender is not the holder', 'error 50315', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('A1 procedure: sender is not the holder', 'error 50315', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, reason)
  VALUES (7, 3, 7, NULL, 'S9: direct insert by a non-holder');
  INSERT #r (test_name, expected, actual) VALUES ('A2 trigger: direct INSERT by a non-holder', 'error 50341', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('A2 trigger: direct INSERT by a non-holder', 'error 50341', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== B. the other transfer rules =====
BEGIN TRY
  EXEC dbo.sp_transfer_evidence 7, 6, 8, NULL, 'S9: receiver is Retired', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('B1 procedure: receiver is not Active', 'error 50316', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B1 procedure: receiver is not Active', 'error 50316', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, reason)
  VALUES (7, 6, 8, NULL, 'S9: direct insert to a Retired officer');
  INSERT #r (test_name, expected, actual) VALUES ('B2 trigger: direct INSERT to a receiver who is not Active', 'error 50342', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B2 trigger: direct INSERT to a receiver who is not Active', 'error 50342', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_transfer_evidence 7, 6, 6, NULL, 'S9: to themselves', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('B3 procedure: transfer to oneself', 'error 50312', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B3 procedure: transfer to oneself', 'error 50312', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, reason)
  VALUES (7, 6, 6, NULL, 'S9: direct insert to themselves');
  INSERT #r (test_name, expected, actual) VALUES ('B4 CHECK: direct INSERT to oneself', 'error 547', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B4 CHECK: direct INSERT to oneself', 'error 547', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_transfer_evidence 5, 6, 7, NULL, 'S9: evidence already sent to court', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('B5 procedure: final disposition', 'error 50314', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B5 procedure: final disposition', 'error 50314', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, reason)
  VALUES (5, 6, 7, NULL, 'S9: direct insert on finished evidence');
  INSERT #r (test_name, expected, actual) VALUES ('B6 trigger: direct INSERT on evidence with a final disposition', 'error 50345', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B6 trigger: direct INSERT on evidence with a final disposition', 'error 50345', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_transfer_evidence 7, 6, 7, 2, 'S9: authorized by an IO without SHO/SP authority', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('B7 procedure: authorized_by is not SHO/SP', 'error 50317', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B7 procedure: authorized_by is not SHO/SP', 'error 50317', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, reason)
  VALUES (7, 6, 7, 2, 'S9: direct insert authorized by an IO without SHO/SP authority');
  INSERT #r (test_name, expected, actual) VALUES ('B8 trigger: direct INSERT authorized by non-command officer', 'error 50343', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B8 trigger: direct INSERT authorized by non-command officer', 'error 50343', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_transfer_evidence 7, 6, 7, NULL, '   ', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('B9 procedure: blank reason', 'error 50311', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B9 procedure: blank reason', 'error 50311', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_transfer_evidence 999, 6, 7, NULL, 'S9: unknown evidence', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('B10 procedure: unknown evidence', 'error 50313', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B10 procedure: unknown evidence', 'error 50313', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== C. deleting or editing evidence, transfers and statements (the other half of S9) =====
BEGIN TRY
  DELETE FROM evidence WHERE evidence_id = 7;
  INSERT #r (test_name, expected, actual) VALUES ('C1 DELETE on evidence', 'error 50346', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C1 DELETE on evidence', 'error 50346', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  DELETE FROM evidence_transfers WHERE transfer_id = 1;
  INSERT #r (test_name, expected, actual) VALUES ('C2 DELETE on evidence_transfers', 'error 50347', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C2 DELETE on evidence_transfers', 'error 50347', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  DELETE FROM statements WHERE statement_id = 1;
  INSERT #r (test_name, expected, actual) VALUES ('C3 DELETE on statements', 'error 50348', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C3 DELETE on statements', 'error 50348', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  UPDATE evidence_transfers SET reason = 'edited' WHERE transfer_id = 1;
  INSERT #r (test_name, expected, actual) VALUES ('C4 UPDATE on evidence_transfers', 'error 50349', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C4 UPDATE on evidence_transfers', 'error 50349', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  UPDATE statements SET statement_text = 'edited' WHERE statement_id = 1;
  INSERT #r (test_name, expected, actual) VALUES ('C5 UPDATE on statements (U47)', 'error 50350', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C5 UPDATE on statements (U47)', 'error 50350', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- changing the holder by hand, without a recorded transfer, is rejected (any error counts as rejected)
BEGIN TRY
  EXEC ('UPDATE evidence SET current_holder_id = 9 WHERE evidence_id = 7');   -- own batch: the guard trigger rolls back
  INSERT #r (test_name, expected, actual) VALUES ('C6 manual change of current_holder_id', 'rejected', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C6 manual change of current_holder_id', 'rejected', 'rejected');
END CATCH;

-- ===== D. collecting evidence =====
BEGIN TRY
  EXEC dbo.sp_add_evidence 1, 5, 1, 'S9: collected by an officer who is not on the case', @eid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('D1 collector is not assigned to the case', 'error 50304', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('D1 collector is not assigned to the case', 'error 50304', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_add_evidence 7, 4, 4, 'S9: collected by an officer on leave', @eid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('D2 collector is On Leave', 'error 50303', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('D2 collector is On Leave', 'error 50303', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_add_evidence 1, 2, 1, '   ', @eid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('D3 blank description', 'error 50301', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('D3 blank description', 'error 50301', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_add_evidence 999, 2, 1, 'S9: unknown case', @eid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('D4 unknown case', 'error 50302', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('D4 unknown case', 'error 50302', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== E. statements (U46, U47) =====
BEGIN TRY
  EXEC dbo.sp_record_statement 1, 5, N'S9: recorded by an officer who is not on the case', @sid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('E1 U46: officer not assigned to the case', 'error 50324', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('E1 U46: officer not assigned to the case', 'error 50324', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_record_statement 1, 2, N'   ', @sid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('E2 empty statement', 'error 50321', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('E2 empty statement', 'error 50321', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_record_statement 999, 2, N'S9: unknown participant', @sid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('E3 unknown participant', 'error 50322', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('E3 unknown participant', 'error 50322', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- E4 is the only valid action: a correction to an earlier statement is a NEW statement (U47)
BEGIN TRY
  EXEC dbo.sp_record_statement 1, 2, N'S9 correction: the shutter was forced at about 9:30 pm, not 9 pm.', @sid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('E4 U47: a correction is recorded as a new statement', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('E4 U47: a correction is recorded as a new statement', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== F. nothing changed except the one new statement =====
INSERT #r (test_name, expected, actual)
VALUES ('F1 evidence_transfers has the same number of rows', CAST(@transfers_before AS VARCHAR(10)),
        CAST((SELECT COUNT(*) FROM evidence_transfers) AS VARCHAR(10)));
INSERT #r (test_name, expected, actual)
VALUES ('F2 evidence has the same number of rows', CAST(@evidence_before AS VARCHAR(10)),
        CAST((SELECT COUNT(*) FROM evidence) AS VARCHAR(10)));
INSERT #r (test_name, expected, actual)
VALUES ('F3 evidence 7 is still held by the same officer', CAST(@holder7_before AS VARCHAR(10)),
        CAST((SELECT current_holder_id FROM evidence WHERE evidence_id = 7) AS VARCHAR(10)));
INSERT #r (test_name, expected, actual)
VALUES ('F4 statements has exactly one new row', CAST(@statements_before + 1 AS VARCHAR(10)),
        CAST((SELECT COUNT(*) FROM statements) AS VARCHAR(10)));

-- ---------- Result ----------
SELECT step, test_name, expected, actual, result FROM #r ORDER BY step;
SELECT CONCAT(SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END), ' FAIL of ', COUNT(*), ' checks') AS summary FROM #r;
DROP TABLE #r;