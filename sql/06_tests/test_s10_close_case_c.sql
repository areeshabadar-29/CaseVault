-- test_s10_close_case_c.sql
-- S10: closing a case while evidence is still held is rejected until every item has a disposition;
-- then the close succeeds. (U27, uses B's sp_change_case_status and C's fn_case_has_open_evidence.)
--
-- Needs: a database built from build_all.sql (all seeds and all logic files).
-- Seed facts used: case 6 is Under Investigation with 4 investigation updates, officer 11 is its Primary
--   and officer 12 a Support officer. Evidence 10 (case 6) is In Lab and held by officer 11; evidence 11
--   (case 6) is already Sent to Court. Officer 1 is SP Investigation, officer 12 is an IO.
--
-- EXPECTED: every row of the result grid shows PASS and the last grid says "0 FAIL of 16 checks".
-- RUN ONCE PER BUILD: it closes case 6. Rebuild (build_all.sql) before running it again.

SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (
  step      INT IDENTITY(1,1),
  test_name VARCHAR(150) NOT NULL,
  expected  VARCHAR(80)  NOT NULL,
  actual    VARCHAR(80)  NOT NULL,
  result AS (CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END)
);

DECLARE @closed_id INT = (SELECT status_id FROM case_statuses WHERE status_name = 'Closed');

-- ===== A. closing is rejected while evidence is open =====
INSERT #r (test_name, expected, actual)
VALUES ('A1 case 6 holds open evidence', '1', CAST(dbo.fn_case_has_open_evidence(6) AS VARCHAR(80)));

BEGIN TRY
  EXEC dbo.sp_change_case_status 6, 'Closed', 23, 'S10: try to close with open evidence', 'Solved';
  INSERT #r (test_name, expected, actual) VALUES ('A2 SHO closes with open evidence', 'error 50192', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('A2 SHO closes with open evidence', 'error 50192', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

INSERT #r (test_name, expected, actual)
SELECT 'A3 case 6 is still Under Investigation', 'Under Investigation', cs.status_name
FROM cases c JOIN case_statuses cs ON cs.status_id = c.status_id WHERE c.case_id = 6;

BEGIN TRY
  EXEC dbo.sp_change_case_status 6, 'Closed', 12, 'S10: not an SHO/SP', 'Solved';
  INSERT #r (test_name, expected, actual) VALUES ('A4 IO closes the case without SHO/SP authority', 'error 50186', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('A4 IO closes the case without SHO/SP authority', 'error 50186', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== B. the holder gives the last open item its final disposition =====
BEGIN TRY
  EXEC dbo.sp_set_evidence_disposition 10, 'Returned', 11;
  INSERT #r (test_name, expected, actual) VALUES ('B1 holder marks evidence 10 Returned', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('B1 holder marks evidence 10 Returned', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

INSERT #r (test_name, expected, actual)
SELECT 'B2 evidence 10 is Returned', 'Returned', disposition_status FROM evidence WHERE evidence_id = 10;
INSERT #r (test_name, expected, actual)
VALUES ('B3 case 6 holds no open evidence any more', '0', CAST(dbo.fn_case_has_open_evidence(6) AS VARCHAR(80)));

-- ===== C. now the close succeeds (after full 7-stage s.173 + Public Prosecutor filing + Magistrate Accepted) =====
BEGIN TRY
  DECLARE @p6fr INT, @p6rev INT;
  EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @p6fr OUTPUT;
  EXEC dbo.sp_forward_final_report @p6fr, 70;
  EXEC dbo.sp_check_final_report @p6fr, 68;
  EXEC dbo.sp_approve_final_report @p6fr, 62;
  EXEC dbo.sp_submit_to_prosecution @p6fr, 1, 62, @p6rev OUTPUT;
  EXEC dbo.sp_prosecutor_review_report @p6rev, 'Accepted for Filing', 78, NULL, 'Untraced report scrutinized under PCPSA s.9';
  EXEC dbo.sp_file_report_in_court @p6fr, 78, 1, 'DPP-S10-C6';
  EXEC dbo.sp_record_magistrate_decision @p6fr, 'Accepted', 70, NULL, 'Magistrate accepted untraced report', 1, 'JM-S10-C6';
  EXEC dbo.sp_change_case_status 6, 'Closed', 23, 'S10: all evidence has a disposition, case solved', 'Solved';
  INSERT #r (test_name, expected, actual) VALUES ('C1 SHO New Anarkali closes case 6', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('C1 SHO New Anarkali closes case 6', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

INSERT #r (test_name, expected, actual)
SELECT 'C2 case 6 is Closed', 'Closed', cs.status_name
FROM cases c JOIN case_statuses cs ON cs.status_id = c.status_id WHERE c.case_id = 6;
INSERT #r (test_name, expected, actual)
SELECT 'C3 closure outcome is Solved', 'Solved', ISNULL(closure_outcome, 'empty') FROM cases WHERE case_id = 6;
INSERT #r (test_name, expected, actual)
SELECT 'C4 closed_at is filled in', 'set', CASE WHEN closed_at IS NOT NULL THEN 'set' ELSE 'empty' END FROM cases WHERE case_id = 6;
INSERT #r (test_name, expected, actual)
VALUES ('C5 no active assignment is left on case 6', '0',
        CAST((SELECT COUNT(*) FROM case_assignments WHERE case_id = 6 AND end_date IS NULL) AS VARCHAR(10)));
INSERT #r (test_name, expected, actual)
VALUES ('C6 the closing update was recorded', '1',
        CAST((SELECT COUNT(*) FROM investigation_updates WHERE case_id = 6 AND new_status_id = @closed_id) AS VARCHAR(10)));
INSERT #r (test_name, expected, actual)
VALUES ('C7 the audit log has CHANGE_CASE_STATUS for case 6', '1',
        CAST((SELECT COUNT(*) FROM audit_logs WHERE action = 'CHANGE_CASE_STATUS' AND table_name = 'cases' AND record_id = 6) AS VARCHAR(10)));

-- ===== D. nothing was lost =====
INSERT #r (test_name, expected, actual)
VALUES ('D1 evidence of case 6 is still all there', '2',
        CAST((SELECT COUNT(*) FROM evidence WHERE case_id = 6) AS VARCHAR(10)));

BEGIN TRY
  EXEC dbo.sp_change_case_status 6, 'Closed', 23, 'S10: close again', 'Solved';
  INSERT #r (test_name, expected, actual) VALUES ('D2 closing a closed case again', 'error 50184', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('D2 closing a closed case again', 'error 50184', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ---------- Result ----------
SELECT step, test_name, expected, actual, result FROM #r ORDER BY step;
SELECT CONCAT(SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END), ' FAIL of ', COUNT(*), ' checks') AS summary FROM #r;
DROP TABLE #r;
