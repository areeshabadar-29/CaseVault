-- =====================================================================
-- test_phase3_schema.sql  (Phase 3 — Statement Type & Challan Deadline Verification)
-- Verifies:
--   Item 9:  statements.statement_type CHECK & default ('Witness-161'),
--            sp_record_statement accepts Witness-161/Suspect-161/Complainant-161/Confession-164,
--            rejects invalid statement_type (50510) and rejects Confession-164 without magistrate/court (50511),
--            accepts Confession-164 with court_id or magistrate_name and sets section_ref = 'CrPC s.164'.
--   Item 10: dbo.system_settings holds challan_days = 14 (not hard-coded),
--            cases.challan_due_at backfilled for all existing FIR cases & auto-set by trigger on new FIR,
--            v_system_flags emits OVERDUE_CHALLAN (action_designation = 'In-charge Investigation')
--            strictly AFTER the due date (NOT before, NOT on the due date, NOT when Challan submitted or Closed).
-- Every mutating check rolls back its transaction so seed data stays untouched.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(140), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @err INT, @msg VARCHAR(400), @sid INT, @inc INT, @cid INT, @fr INT;

-- =====================================================================
-- ITEM 9: Statement type (CrPC s.161 & s.164)
-- =====================================================================

-- 9.1 statements.statement_type defaults to 'Witness-161' on s.161 statements and rejects invalid values via CHECK constraint
SELECT @n = COUNT(*) FROM dbo.statements WHERE statement_id <= 10 AND statement_type = 'Witness-161';
SELECT @n2 = COUNT(*) FROM dbo.statements WHERE statement_id <= 10;
SET @err = 0;
BEGIN TRANSACTION;
  BEGIN TRY
    EXEC dbo.sp_record_statement 1, 2, N'Invalid type test', @sid OUTPUT, 'Informal-999';
  END TRY
  BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('9.1 Original s.161 statements default to Witness-161 and invalid statement_type is refused (50510)',
  CASE WHEN @n = @n2 AND @n > 0 AND @err = 50510 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('default_rows=', @n, '/', @n2, ', bad_type_err=', @err));

-- 9.2 sp_record_statement records Witness-161, Suspect-161, Complainant-161 with section_ref = 'CrPC s.161'
DECLARE @s_wit INT, @s_sus INT, @s_cmp INT, @ok_161 INT = 0;
BEGIN TRANSACTION;
  EXEC dbo.sp_record_statement 1, 2, N'Witness saw two riders fleeing.', @s_wit OUTPUT, 'Witness-161';
  EXEC dbo.sp_record_statement 1, 2, N'Suspect questioned during remand.', @s_sus OUTPUT, 'Suspect-161';
  EXEC dbo.sp_record_statement 1, 2, N'Complainant confirmed stolen phone IMEI.', @s_cmp OUTPUT, 'Complainant-161';
  SELECT @ok_161 = COUNT(*)
  FROM dbo.v_statements_s161
  WHERE statement_id IN (@s_wit, @s_sus, @s_cmp)
    AND section_ref = 'CrPC s.161'
    AND statement_type IN ('Witness-161', 'Suspect-161', 'Complainant-161');
ROLLBACK TRANSACTION;
INSERT @r VALUES ('9.2 sp_record_statement accepts Witness-161, Suspect-161, Complainant-161 (CrPC s.161)',
  CASE WHEN @ok_161 = 3 THEN 'PASS' ELSE 'FAIL' END, CONCAT('recorded=', @ok_161, '/3'));

-- 9.3 NEGATIVE: Confession-164 without magistrate_name or court_id is rejected (50511) AND table CHECK blocks direct insert (547)
DECLARE @e_proc164 INT = 0, @e_tbl164 INT = 0;
BEGIN TRANSACTION;
  BEGIN TRY
    EXEC dbo.sp_record_statement 1, 2, N'Confession without magistrate', @sid OUTPUT, 'Confession-164', NULL, NULL;
  END TRY
  BEGIN CATCH SET @e_proc164 = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
  BEGIN TRY
    INSERT INTO dbo.statements (participant_id, recorded_by, statement_text, statement_type, court_id, magistrate_name)
    VALUES (1, 2, N'Direct bypass confession', 'Confession-164', NULL, '   ');
  END TRY
  BEGIN CATCH SET @e_tbl164 = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES ('9.3 NEGATIVE: Confession-164 refused without magistrate/court in proc (50511) and table CHECK (547)',
  CASE WHEN @e_proc164 = 50511 AND @e_tbl164 = 547 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('proc_err=', @e_proc164, ', table_chk_err=', @e_tbl164));

-- 9.4 POSITIVE: Confession-164 succeeds with court_id OR magistrate_name and sets section_ref = 'CrPC s.164'
DECLARE @s_c1 INT, @s_c2 INT, @ok_164 INT = 0;
BEGIN TRANSACTION;
  EXEC dbo.sp_record_statement 1, 2, N'Confession recorded before Judicial Magistrate.', @s_c1 OUTPUT, 'Confession-164', 1, NULL;
  EXEC dbo.sp_record_statement 1, 2, N'Voluntary confession before Magistrate Iqbal.', @s_c2 OUTPUT, 'Confession-164', NULL, 'Magistrate Tariq Iqbal';
  SELECT @ok_164 = COUNT(*)
  FROM dbo.v_statements_s161
  WHERE statement_id IN (@s_c1, @s_c2)
    AND statement_type = 'Confession-164'
    AND section_ref = 'CrPC s.164'
    AND (court_id IS NOT NULL OR magistrate_name IS NOT NULL);
ROLLBACK TRANSACTION;
INSERT @r VALUES ('9.4 POSITIVE: Confession-164 succeeds when court_id or magistrate_name is supplied (CrPC s.164)',
  CASE WHEN @ok_164 = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT('recorded_164=', @ok_164, '/2'));

-- =====================================================================
-- ITEM 10: Configurable challan_days, challan_due_at trigger + backfill, OVERDUE_CHALLAN flag
-- =====================================================================

-- 10.1 system_settings holds challan_days = 14 and fn_get_setting_int reads it dynamically
DECLARE @cfg_days INT = dbo.fn_get_setting_int('challan_days', -1);
DECLARE @dyn_days INT = 0;
BEGIN TRANSACTION;
  UPDATE dbo.system_settings SET setting_value = '21' WHERE setting_key = 'challan_days';
  SET @dyn_days = dbo.fn_get_setting_int('challan_days', -1);
ROLLBACK TRANSACTION;
INSERT @r VALUES ('10.1 system_settings stores challan_days = 14 and fn_get_setting_int reads changes dynamically',
  CASE WHEN @cfg_days = 14 AND @dyn_days = 21 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('default=', @cfg_days, ', updated=', @dyn_days));

-- 10.2 Backfill: every existing case with an Original FIR has challan_due_at = registered_at + 14 days
SELECT @n = COUNT(*)
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.firs f            ON f.incident_id = ci.incident_id
WHERE c.challan_due_at IS NULL
   OR c.challan_due_at <> DATEADD(DAY, 14, f.registered_at);
SELECT @n2 = COUNT(*)
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.firs f            ON f.incident_id = ci.incident_id;
INSERT @r VALUES ('10.2 Backfill: all existing FIR cases have challan_due_at = registered_at + challan_days (0 missing)',
  CASE WHEN @n = 0 AND @n2 > 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('checked=', @n2, ', mismatches=', @n));

-- 10.3 Trigger sets challan_due_at automatically when a new FIR is registered via sp_review_incident (uses system_settings)
DECLARE @due_val DATETIME2(0), @fir_reg DATETIME2(0);
DECLARE @now DATETIME2(0) = DATEADD(MINUTE, -10, CAST(SYSDATETIME() AS DATETIME2(0)));
BEGIN TRANSACTION;
  EXEC dbo.sp_report_incident 1, 1, 'Trigger challan test address', @now, 20, 'Usman Tariq', NULL, @inc OUTPUT;
  EXEC dbo.sp_review_incident @inc, 'Case Opened', 1, 'Cognizable theft', NULL, @cid OUTPUT, NULL, '1';
  SELECT @due_val = c.challan_due_at, @fir_reg = f.registered_at
  FROM dbo.cases c
  JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN dbo.firs f            ON f.incident_id = ci.incident_id
  WHERE c.case_id = @cid;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('10.3 Trigger automatically sets cases.challan_due_at = FIR registered_at + challan_days on new FIR',
  CASE WHEN @due_val IS NOT NULL AND @due_val = DATEADD(DAY, 14, @fir_reg) THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('registered=', CONVERT(VARCHAR(19), @fir_reg, 120), ', due=', CONVERT(VARCHAR(19), @due_val, 120)));

-- 10.4 OVERDUE_CHALLAN boundary tests: BEFORE due date (not flagged), ON due date (not flagged), AFTER due date (flagged)
DECLARE @f_before INT = 0, @f_on INT = 0, @f_after INT = 0, @f_desig VARCHAR(40) = NULL,
        @f_after_draft INT = 0, @f_after_filed INT = 0, @p3rev INT;
BEGIN TRANSACTION;
  -- Use open Case 1 (Station 1 Gulberg -> IC Inv 64, DSP Inv 73, SP Inv 5, ADPP 1/78)
  -- (a) Before due date (+3 days) -> NOT flagged
  UPDATE dbo.cases SET challan_due_at = DATEADD(DAY, 3, SYSDATETIME()) WHERE case_id = 1;
  SELECT @f_before = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = 1;

  -- (b) On due date (today) -> NOT flagged yet
  UPDATE dbo.cases SET challan_due_at = CAST(SYSDATETIME() AS DATETIME2(0)) WHERE case_id = 1;
  SELECT @f_on = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = 1;

  -- (c) After due date (-1 day) -> FLAGGED with action_designation = 'In-charge Investigation'
  UPDATE dbo.cases SET challan_due_at = DATEADD(DAY, -1, SYSDATETIME()) WHERE case_id = 1;
  SELECT @f_after = COUNT(*), @f_desig = MAX(action_designation)
  FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = 1;

  -- (d) Merely drafting a Challan does NOT clear OVERDUE_CHALLAN (CrPC s.173 requires court filing!)
  EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan prepared; awaiting review and filing.', @fr OUTPUT;
  SELECT @f_after_draft = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = 1;

  -- (e) Completing Police Approval -> Public Prosecutor Scrutiny -> Court Filing DOES clear OVERDUE_CHALLAN!
  EXEC dbo.sp_forward_final_report @fr, 64;
  EXEC dbo.sp_check_final_report @fr, 73;
  EXEC dbo.sp_approve_final_report @fr, 5;
  EXEC dbo.sp_submit_to_prosecution @fr, 1, 5, @p3rev OUTPUT;
  EXEC dbo.sp_prosecutor_review_report @p3rev, 'Accepted for Filing', 78, NULL, 'Verified for SLA test';
  EXEC dbo.sp_file_report_in_court @fr, 78, 1, 'DPP-P3-SLA';
  SELECT @f_after_filed = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = 1;
ROLLBACK TRANSACTION;

INSERT @r VALUES ('10.4 OVERDUE_CHALLAN boundary: BEFORE due date = 0 flags, ON due date = 0 flags',
  CASE WHEN @f_before = 0 AND @f_on = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('before=', @f_before, ', on_due=', @f_on));

INSERT @r VALUES ('10.5 OVERDUE_CHALLAN boundary: AFTER due date = 1 flag (action_designation = In-charge Investigation)',
  CASE WHEN @f_after = 1 AND @f_desig = 'In-charge Investigation' THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('after=', @f_after, ', action_designation=', ISNULL(@f_desig, 'NULL')));

INSERT @r VALUES ('10.6 Drafting Challan keeps OVERDUE_CHALLAN active; actual Court Filing via Public Prosecutor clears it (0 flags)',
  CASE WHEN @f_after_draft = 1 AND @f_after_filed = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('after_draft=', @f_after_draft, ', after_court_filing=', @f_after_filed));

SELECT n, test_name, result, detail FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
