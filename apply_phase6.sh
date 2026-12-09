#!/bin/bash
# apply_phase6.sh - run from the CaseVault folder. Safe to run twice.
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }
[ -f sql/03_logic/procedures_b.sql ] || { echo "procedures_b.sql not found"; exit 1; }

cat > sql/01_schema/30_final_reports.sql <<'EOF'
-- 30_final_reports.sql  (Phase 6)
-- The police conclusion of an investigation (CrPC s.173):
--   Challan      = enough evidence, the accused is sent to court
--   Cancellation = no offence or a false case
--   Untraced     = the offender could not be found
-- A senior officer checks it, then the magistrate decides. A reopened case makes the old report history
-- (is_current = 0); nothing is deleted. A case has only one live report at a time; a rejected report
-- does not count, so the police can submit a new one.
CREATE TABLE final_reports (
  report_id          INT IDENTITY(1,1) PRIMARY KEY,
  case_id            INT           NOT NULL,
  report_type        VARCHAR(20)   NOT NULL,
  prepared_by        INT           NOT NULL,
  prepared_at        DATETIME2(0)  NOT NULL CONSTRAINT df_final_reports_prepared_at DEFAULT SYSDATETIME(),
  summary            VARCHAR(1000) NOT NULL,
  checked_by         INT           NULL,
  checked_at         DATETIME2(0)  NULL,
  magistrate_decision VARCHAR(10)  NOT NULL CONSTRAINT df_final_reports_decision DEFAULT 'Pending',
  decided_on         DATE          NULL,
  decision_note      VARCHAR(300)  NULL,
  is_current         BIT           NOT NULL CONSTRAINT df_final_reports_current DEFAULT 1,
  CONSTRAINT chk_final_reports_type    CHECK (report_type IN ('Challan', 'Cancellation', 'Untraced')),
  CONSTRAINT chk_final_reports_summary CHECK (LEN(LTRIM(RTRIM(summary))) > 0),
  CONSTRAINT chk_final_reports_decision CHECK (magistrate_decision IN ('Pending', 'Accepted', 'Rejected')),
  -- checked by a different officer, and not before it was prepared
  CONSTRAINT chk_final_reports_checked CHECK (
    (checked_by IS NULL AND checked_at IS NULL)
    OR (checked_by IS NOT NULL AND checked_at IS NOT NULL AND checked_by <> prepared_by AND checked_at >= prepared_at)),
  -- the magistrate decides only after the check
  CONSTRAINT chk_final_reports_decided CHECK (
    (magistrate_decision = 'Pending' AND decided_on IS NULL)
    OR (magistrate_decision <> 'Pending' AND decided_on IS NOT NULL AND checked_at IS NOT NULL)),
  CONSTRAINT fk_final_reports_cases   FOREIGN KEY (case_id)     REFERENCES cases (case_id)       ON DELETE NO ACTION,
  CONSTRAINT fk_final_reports_prep    FOREIGN KEY (prepared_by) REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_final_reports_checker FOREIGN KEY (checked_by)  REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
-- one live (not rejected, not history) report per case
CREATE UNIQUE INDEX ux_final_reports_one_live ON final_reports (case_id)
  WHERE is_current = 1 AND magistrate_decision <> 'Rejected';
GO
EOF

cat > sql/02_seed/15_seed_final_reports.sql <<'EOF'
-- 15_seed_final_reports.sql  (Phase 6)
-- Case 3 is Closed (Unsolved): its untraced report was checked and accepted by the magistrate.
-- Case 5 was closed on 30 Oct and reopened on 22 Nov: its old report is history (is_current = 0).
INSERT INTO final_reports (case_id, report_type, prepared_by, prepared_at, summary, checked_by, checked_at, magistrate_decision, decided_on, decision_note, is_current) VALUES
 (3, 'Untraced',     5, '2026-11-05T10:00:00', 'The offender could not be traced after full inquiry.',
     1, '2026-11-05T15:00:00', 'Accepted', '2026-11-06', 'Magistrate accepted the untraced report.', 1),
 (5, 'Cancellation', 5, '2026-10-29T10:00:00', 'On inquiry no offence was made out.',
     1, '2026-10-29T16:00:00', 'Accepted', '2026-10-30', 'Magistrate accepted the cancellation report.', 0);
GO
EOF

cat > sql/03_logic/triggers_final_reports.sql <<'EOF'
-- triggers_final_reports.sql  (Phase 6)
CREATE OR ALTER TRIGGER dbo.trg_final_reports_rules ON dbo.final_reports
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50320: the content of a report, and a check or decision once made, cannot be edited
  IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.report_id = i.report_id
             WHERE i.case_id <> d.case_id OR i.report_type <> d.report_type OR i.prepared_by <> d.prepared_by
                OR i.prepared_at <> d.prepared_at OR i.summary <> d.summary
                OR (d.checked_at IS NOT NULL AND (i.checked_by <> d.checked_by OR i.checked_at <> d.checked_at))
                OR (d.magistrate_decision <> 'Pending' AND i.magistrate_decision <> d.magistrate_decision))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50320, 'A final report cannot be changed once recorded. Only the check, the magistrate decision and superseding are allowed.', 1;
  END
  -- 50321: a report is checked by an Active SHO / SP of rank Inspector or above
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.checked_by IS NOT NULL
               AND (dbo.fn_is_sho_or_above(i.checked_by) = 0
                    OR NOT EXISTS (SELECT 1 FROM dbo.officers o JOIN dbo.ranks r ON r.rank_id = o.rank_id
                                   WHERE o.officer_id = i.checked_by
                                     AND r.rank_level >= (SELECT rank_level FROM dbo.ranks WHERE rank_id = 5))))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50321, 'A final report must be checked by an SHO or senior command officer of rank Inspector or above.', 1;
  END
END;
GO
EOF

cat > sql/03_logic/procedures_final_reports_b.sql <<'EOF'
-- procedures_final_reports_b.sql  (Phase 6)
-- sp_prepare_final_report: the investigating side writes the conclusion of the case.
CREATE OR ALTER PROCEDURE dbo.sp_prepare_final_report
  @case_id     INT,
  @report_type VARCHAR(20),                 -- Challan, Cancellation or Untraced
  @prepared_by INT,
  @summary     VARCHAR(1000),
  @report_id   INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @report_id = NULL;
  BEGIN TRY
    IF @report_type IS NULL OR @report_type NOT IN ('Challan', 'Cancellation', 'Untraced')
      THROW 50303, 'Report type must be Challan, Cancellation or Untraced.', 1;
    IF @summary IS NULL OR LEN(LTRIM(RTRIM(@summary))) = 0
      THROW 50304, 'A summary of the findings is required.', 1;

    BEGIN TRANSACTION;
    DECLARE @status INT;
    SELECT @status = status_id FROM cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id;
    IF @status IS NULL
      THROW 50305, 'The case does not exist.', 1;
    IF @status NOT IN (3, 4, 6)
      THROW 50306, 'A final report can only be prepared while the case is Under Investigation, On Hold or Reopened.', 1;
    IF dbo.fn_is_sho_or_above(@prepared_by) = 0 AND dbo.fn_has_active_assignment(@prepared_by, @case_id) = 0
      THROW 50307, 'Only an SHO or senior command officer or an officer assigned to the case can prepare a final report.', 1;
    IF EXISTS (SELECT 1 FROM final_reports
               WHERE case_id = @case_id AND is_current = 1 AND magistrate_decision <> 'Rejected')
      THROW 50308, 'This case already has a final report. Wait for its decision first.', 1;
    IF @report_type = 'Challan' AND NOT EXISTS (SELECT 1 FROM case_participants
                                                WHERE case_id = @case_id AND role_in_case = 'Suspect')
      THROW 50309, 'A challan needs at least one suspect on the case.', 1;

    INSERT INTO final_reports (case_id, report_type, prepared_by, summary)
    VALUES (@case_id, @report_type, @prepared_by, LTRIM(RTRIM(@summary)));
    SET @report_id = SCOPE_IDENTITY();

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @prepared_by, NULL, NULL, CONCAT('Final report (', @report_type, ') prepared and sent for checking.'));

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @prepared_by);
    EXEC dbo.sp_write_audit @user_id, 'PREPARE_FINAL_REPORT', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_check_final_report: a senior officer (Inspector or above, a different person) checks the report.
CREATE OR ALTER PROCEDURE dbo.sp_check_final_report
  @report_id  INT,
  @checked_by INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @case_id INT, @prep_by INT, @prepared_at DATETIME2(0), @checked_at DATETIME2(0);
    SELECT @case_id = case_id, @prep_by = prepared_by, @prepared_at = prepared_at, @checked_at = checked_at
    FROM final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    IF @checked_at IS NOT NULL THROW 50311, 'This final report has already been checked.', 1;
    IF @checked_by = @prep_by
      THROW 50313, 'The report must be checked by a different officer than the one who prepared it.', 1;
    IF dbo.fn_is_sho_or_above(@checked_by) = 0
       OR NOT EXISTS (SELECT 1 FROM officers o JOIN ranks r ON r.rank_id = o.rank_id
                      WHERE o.officer_id = @checked_by AND o.duty_status = 'Active'
                        AND r.rank_level >= (SELECT rank_level FROM ranks WHERE rank_id = 5))
      THROW 50312, 'A final report must be checked by an Active SHO / SP of rank Inspector or above.', 1;

    DECLARE @now DATETIME2(0) = SYSDATETIME();
    UPDATE final_reports
    SET checked_by = @checked_by,
        checked_at = CASE WHEN @now < @prepared_at THEN @prepared_at ELSE @now END
    WHERE report_id = @report_id;

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @checked_by, NULL, NULL, 'Final report checked.');

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @checked_by);
    EXEC dbo.sp_write_audit @user_id, 'CHECK_FINAL_REPORT', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_record_magistrate_decision: write down what the magistrate decided. (Court details come later.)
CREATE OR ALTER PROCEDURE dbo.sp_record_magistrate_decision
  @report_id   INT,
  @decision    VARCHAR(10),                 -- Accepted or Rejected
  @recorded_by INT,
  @decided_on  DATE = NULL,                 -- default: today
  @note        VARCHAR(300) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Accepted', 'Rejected')
      THROW 50314, 'The decision must be Accepted or Rejected.', 1;
    IF dbo.fn_is_sho_or_above(@recorded_by) = 0
      THROW 50317, 'Only an SHO or senior command officer can record the magistrate''s decision.', 1;
    SET @decided_on = ISNULL(@decided_on, CAST(SYSDATETIME() AS DATE));

    BEGIN TRANSACTION;
    DECLARE @case_id INT, @checked_at DATETIME2(0), @current VARCHAR(10);
    SELECT @case_id = case_id, @checked_at = checked_at, @current = magistrate_decision
    FROM final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    IF @checked_at IS NULL THROW 50315, 'The final report must be checked first.', 1;
    IF @current <> 'Pending' THROW 50316, 'The magistrate''s decision is already recorded.', 1;
    IF @decided_on < CAST(@checked_at AS DATE) OR @decided_on > CAST(SYSDATETIME() AS DATE)
      THROW 50318, 'The decision date cannot be before the check or in the future.', 1;

    UPDATE final_reports
    SET magistrate_decision = @decision, decided_on = @decided_on, decision_note = @note
    WHERE report_id = @report_id;

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @recorded_by, NULL, NULL,
            CASE WHEN @decision = 'Accepted' THEN 'The magistrate accepted the final report.'
                 ELSE 'The magistrate rejected the final report. The investigation continues.' END);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'MAGISTRATE_DECISION', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
EOF

cat > sql/03_logic/views_final_reports_b.sql <<'EOF'
-- views_final_reports_b.sql  (Phase 6)
-- Every final report with where it stands.
CREATE OR ALTER VIEW dbo.v_final_reports
AS
SELECT f.report_id, f.case_id, f.report_type, f.prepared_by, f.prepared_at, f.checked_by, f.checked_at,
       f.magistrate_decision, f.decided_on, f.is_current,
       CASE WHEN f.is_current = 0 THEN 'History (case was reopened)'
            WHEN f.checked_at IS NULL THEN 'Waiting for check'
            WHEN f.magistrate_decision = 'Pending' THEN 'Checked, waiting for the magistrate'
            WHEN f.magistrate_decision = 'Accepted' THEN 'Accepted by the magistrate'
            ELSE 'Rejected by the magistrate' END AS report_state,
       f.summary
FROM dbo.final_reports f;
GO
EOF

# ---- patch sp_assign_officer and sp_change_case_status in procedures_b.sql (once) ----
if grep -q "50300" sql/03_logic/procedures_b.sql; then
  echo "procedures_b.sql already patched - skipping"
else
cat > /tmp/p6_assign.txt <<'EOF'
    -- Phase 6: a Primary investigator must be a Sub-Inspector or above (rank id 4)
    IF @assignment_type = 'Primary' AND NOT EXISTS (
         SELECT 1 FROM officers o JOIN ranks r ON r.rank_id = o.rank_id
         WHERE o.officer_id = @officer_id
           AND r.rank_level >= (SELECT rank_level FROM ranks WHERE rank_id = 4))
      THROW 50300, 'A Primary investigator must be a Sub-Inspector or above.', 1;
EOF
cat > /tmp/p6_close.txt <<'EOF'
      -- Phase 6: a case closes only after a checked final report, and with nobody still in custody
      IF NOT EXISTS (SELECT 1 FROM final_reports
                     WHERE case_id = @case_id AND is_current = 1 AND checked_at IS NOT NULL
                       AND magistrate_decision <> 'Rejected')
        THROW 50301, 'Case cannot be closed: it needs a final report that a senior officer has checked.', 1;
      IF EXISTS (SELECT 1 FROM custody_records c JOIN case_participants p ON p.participant_id = c.participant_id
                 WHERE p.case_id = @case_id AND c.status = 'In Custody')
        THROW 50302, 'Case cannot be closed: a suspect is still in custody.', 1;
EOF
cat > /tmp/p6_reopen.txt <<'EOF'
    -- Phase 6: reopening makes the old final report history; a new one is needed before closing again
    IF @new_id = 6
      UPDATE final_reports SET is_current = 0 WHERE case_id = @case_id AND is_current = 1;

EOF
cp sql/03_logic/procedures_b.sql /tmp/procedures_b.bak
awk -v fa=/tmp/p6_assign.txt -v fc=/tmp/p6_close.txt -v fr=/tmp/p6_reopen.txt '
  /CREATE OR ALTER PROCEDURE dbo.sp_assign_officer/      { cur = "assign" }
  /CREATE OR ALTER PROCEDURE dbo.sp_change_case_status/  { cur = "change" }
  /^GO/ { cur = "" }
  cur == "change" && !r_done && $0 ~ /^    UPDATE cases[ \t\r]*$/ { while ((getline l < fr) > 0) print l; r_done = 1 }
  { print }
  cur == "assign" && !a_done && /THROW 50104,/ { while ((getline l < fa) > 0) print l; a_done = 1 }
  cur == "change" && !c_done && /THROW 50192,/ { while ((getline l < fc) > 0) print l; c_done = 1 }
  END { if (!a_done || !c_done || !r_done) print "PATCH-INCOMPLETE" > "/dev/stderr" }
' /tmp/procedures_b.bak > sql/03_logic/procedures_b.sql
grep -c "50300\|50301\|50302\|is_current = 0" sql/03_logic/procedures_b.sql | sed 's/^/patched marks in procedures_b.sql (expect 4): /'
echo "procedures_b.sql patched"
fi

# ---- the two existing tests that close a case now prepare and check a final report first ----
patch_test() {   # file, exact line start, snippet
  if grep -q "p6fr" "$1"; then echo "$1 already patched - skipping"; return; fi
  awk -v pat="$2" -v snip="$3" 'index($0, pat) == 1 && !done { print snip; done = 1 } { print } END { if (!done) print "NO-MATCH" > "/dev/stderr" }' "$1" > "$1.new" && mv "$1.new" "$1"
  echo "patched $1"
}
patch_test sql/06_tests/test_change_status_b.sql "EXEC dbo.sp_change_case_status 3, 'Closed', 1, 'Nothing further found', 'Unsolved';" \
"DECLARE @p6fr INT; EXEC dbo.sp_prepare_final_report 3, 'Untraced', 5, 'Offender could not be traced.', @p6fr OUTPUT; EXEC dbo.sp_check_final_report @p6fr, 1;"
patch_test sql/06_tests/test_s10_close_case_c.sql "  EXEC dbo.sp_change_case_status 6, 'Closed', 1, 'S10: all evidence has a disposition, case solved', 'Solved';" \
"  DECLARE @p6fr INT; EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @p6fr OUTPUT; EXEC dbo.sp_check_final_report @p6fr, 1;"

cat > sql/06_tests/test_phase6_final_reports_b.sql <<'EOF'
-- test_phase6_final_reports_b.sql : run on casevault right after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @f INT, @f2 INT, @msg VARCHAR(400), @st VARCHAR(60), @cc INT;

-- seed
SELECT @n = COUNT(*) FROM final_reports;
INSERT @r (test, result, detail) VALUES ('1 Two final reports are seeded (case 3 live, case 5 history)', CASE WHEN @n = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM cases c WHERE c.status_id = 5
  AND NOT EXISTS (SELECT 1 FROM final_reports f WHERE f.case_id = c.case_id AND f.is_current = 1
                  AND f.checked_at IS NOT NULL AND f.magistrate_decision <> 'Rejected');
INSERT @r (test, result, detail) VALUES ('2 Every Closed case has a checked final report', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' closed cases without one'));

-- rank rule for the Primary investigator (officer 8 is an ASI; made Active only inside the test)
SET @msg = 'no error';
BEGIN TRANSACTION;
UPDATE officers SET duty_status = 'Active' WHERE officer_id = 8;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 8, 'Primary', NULL, NULL, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('3 An ASI cannot be the Primary investigator', CASE WHEN @msg LIKE '%Sub-Inspector or above%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
UPDATE officers SET duty_status = 'Active' WHERE officer_id = 8;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 8, 'Support', NULL, NULL, 1; SET @msg = 'assigned'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('4 The same ASI can be a Support officer', CASE WHEN @msg = 'assigned' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- prepare and check
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
SELECT @st = report_state FROM v_final_reports WHERE report_id = @f;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 A new report waits for checking', CASE WHEN @st = 'Waiting for check' THEN 'PASS' ELSE 'FAIL' END, @st);

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 1;
SELECT @st = report_state FROM v_final_reports WHERE report_id = @f;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 After the check it waits for the magistrate', CASE WHEN @st LIKE 'Checked, waiting%' THEN 'PASS' ELSE 'FAIL' END, @st);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_prepare_final_report 6, 'Cancellation', 5, 'Second report', @f2 OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 A second live report for the same case is rejected', CASE WHEN @msg LIKE '%already has a final report%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_prepare_final_report 8, 'Untraced', 5, 'x', @f OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 A case that is Open Unassigned cannot get a final report', CASE WHEN @msg LIKE '%Under Investigation, On Hold or Reopened%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_prepare_final_report 6, 'Maybe', 5, 'x', @f OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 An unknown report type is rejected', CASE WHEN @msg LIKE '%Challan, Cancellation or Untraced%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, '   ', @f OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 A report without a summary is rejected', CASE WHEN @msg LIKE '%summary%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 5; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 The preparer cannot check their own report', CASE WHEN @msg LIKE '%different officer%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 12; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 A Sub-Inspector cannot check a final report', CASE WHEN @msg LIKE '%Inspector or above%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 1;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 A report cannot be checked twice', CASE WHEN @msg LIKE '%already been checked%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- magistrate decision
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_record_magistrate_decision @f, 'Accepted', 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('14 The magistrate decides only after the check', CASE WHEN @msg LIKE '%checked first%' THEN 'PASS' ELSE 'FAIL' END, @msg);

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 1;
EXEC dbo.sp_record_magistrate_decision @f, 'Accepted', 1;
SELECT @st = report_state FROM v_final_reports WHERE report_id = @f;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('15 Accepted decision is recorded', CASE WHEN @st = 'Accepted by the magistrate' THEN 'PASS' ELSE 'FAIL' END, @st);

-- a rejected report lets the police submit a new one
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 1;
EXEC dbo.sp_record_magistrate_decision @f, 'Rejected', 1, NULL, 'More inquiry needed';
EXEC dbo.sp_prepare_final_report 6, 'Cancellation', 5, 'New report after more inquiry.', @f2 OUTPUT;
SELECT @n = COUNT(*) FROM final_reports WHERE case_id = 6;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('16 After a rejection a new report can be submitted', CASE WHEN @n = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' reports on case 6'));

-- editing a recorded report is blocked
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE final_reports SET summary = 'changed' WHERE case_id = 3 AND is_current = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('17 A recorded report cannot be edited', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- closing a case
-- a case with no open evidence, no one in custody, in a state where it can close
SELECT TOP 1 @cc = c.case_id FROM cases c
WHERE c.status_id IN (3, 4) AND dbo.fn_case_has_open_evidence(c.case_id) = 0
  AND EXISTS (SELECT 1 FROM investigation_updates u WHERE u.case_id = c.case_id)
  AND NOT EXISTS (SELECT 1 FROM custody_records k JOIN case_participants p ON p.participant_id = k.participant_id
                  WHERE p.case_id = c.case_id AND k.status = 'In Custody')
  AND NOT EXISTS (SELECT 1 FROM final_reports f WHERE f.case_id = c.case_id AND f.is_current = 1)
ORDER BY c.case_id;

IF @cc IS NULL
BEGIN
  INSERT @r (test, result, detail) VALUES ('18 Closing without a checked report is refused', 'SKIP', 'no suitable case in the seed');
  INSERT @r (test, result, detail) VALUES ('19 Closing with a checked report works', 'SKIP', 'no suitable case in the seed');
END
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_change_case_status @cc, 'Closed', 1, 'Try to close', 'Unsolved'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('18 Closing without a checked report is refused', CASE WHEN @msg LIKE '%needs a final report%' THEN 'PASS' ELSE 'FAIL' END, @msg);

  BEGIN TRANSACTION;
  EXEC dbo.sp_prepare_final_report @cc, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
  EXEC dbo.sp_check_final_report @f, 1;
  EXEC dbo.sp_change_case_status @cc, 'Closed', 1, 'Closed after the final report', 'Unsolved';
  SELECT @st = cs.status_name FROM cases c JOIN case_statuses cs ON cs.status_id = c.status_id WHERE c.case_id = @cc;
  ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('19 Closing with a checked report works', CASE WHEN @st = 'Closed' THEN 'PASS' ELSE 'FAIL' END, @st);
END

-- reopening makes the old report history
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_change_case_status 3, 'Reopened', 1, 'New lead found';
SELECT @n = COUNT(*) FROM final_reports WHERE case_id = 3 AND is_current = 1;
BEGIN TRY EXEC dbo.sp_change_case_status 3, 'Closed', 1, 'Close again', 'Unsolved'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('20 A reopened case needs a new final report before it can close again', CASE WHEN @n = 0 AND @msg LIKE '%needs a final report%' THEN 'PASS' ELSE 'FAIL' END, CONCAT('live reports ', @n, '; ', @msg));

-- a suspect in custody blocks closing (case 2: participant 6 is in custody in the seed)
IF dbo.fn_case_has_open_evidence(2) = 1 OR NOT EXISTS (SELECT 1 FROM cases WHERE case_id = 2 AND status_id IN (3, 4))
   OR NOT EXISTS (SELECT 1 FROM investigation_updates WHERE case_id = 2)
  INSERT @r (test, result, detail) VALUES ('21 A suspect in custody blocks closing the case', 'SKIP', 'case 2 cannot reach that check in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  EXEC dbo.sp_prepare_final_report 2, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
  EXEC dbo.sp_check_final_report @f, 1;
  BEGIN TRY EXEC dbo.sp_change_case_status 2, 'Closed', 1, 'Close with suspect in custody', 'Unsolved'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('21 A suspect in custody blocks closing the case', CASE WHEN @msg LIKE '%still in custody%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
EOF

# ---- build_all.sql ----
grep -q 30_final_reports build_all.sql        || sed -i 's|^:r sql/01_schema/29_custody_remands.sql|&\n:r sql/01_schema/30_final_reports.sql|' build_all.sql
grep -q 15_seed_final_reports build_all.sql   || sed -i 's|^:r sql/02_seed/14_seed_custody.sql|&\n:r sql/02_seed/15_seed_final_reports.sql|' build_all.sql
grep -q triggers_final_reports build_all.sql  || sed -i 's|^:r sql/03_logic/triggers_custody.sql|&\n:r sql/03_logic/triggers_final_reports.sql|' build_all.sql
grep -q procedures_final_reports_b build_all.sql || sed -i 's|^:r sql/03_logic/procedures_custody_b.sql|&\n:r sql/03_logic/procedures_final_reports_b.sql|' build_all.sql
grep -q views_final_reports_b build_all.sql   || sed -i 's|^:r sql/03_logic/views_custody_b.sql|&\n:r sql/03_logic/views_final_reports_b.sql|' build_all.sql
echo; echo "Done. build_all.sql now contains:"; grep -n -E "final_reports" build_all.sql
