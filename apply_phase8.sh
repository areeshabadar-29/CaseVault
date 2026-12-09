#!/bin/bash
# apply_phase8.sh - run from the CaseVault folder. Safe to run twice.
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }
[ -f sql/03_logic/procedures_custody_b.sql ] || { echo "Phase 5 files not found"; exit 1; }
[ -f sql/03_logic/procedures_final_reports_b.sql ] || { echo "Phase 6 files not found"; exit 1; }

cat > sql/01_schema/31_courts.sql <<'EOF'
-- 31_courts.sql  (Phase 8)
-- Courts and their hearings. A hearing belongs to a case and a court. When a hearing is adjourned,
-- the next hearing is a new row that points back at the old one (nothing is overwritten).
-- court_id is added (optional) to final_reports and custody_remands: the court of the magistrate's decision.
CREATE TABLE courts (
  court_id   INT IDENTITY(1,1) PRIMARY KEY,
  court_name VARCHAR(100) NOT NULL,
  court_type VARCHAR(20)  NOT NULL,
  city       VARCHAR(50)  NOT NULL,
  CONSTRAINT chk_courts_type CHECK (court_type IN ('Magistrate', 'Sessions', 'High Court')),
  CONSTRAINT uq_courts_name UNIQUE (court_name)
);
GO

CREATE TABLE court_hearings (
  hearing_id          INT IDENTITY(1,1) PRIMARY KEY,
  case_id             INT           NOT NULL,
  court_id            INT           NOT NULL,
  hearing_date        DATE          NOT NULL,
  purpose             VARCHAR(20)   NOT NULL,
  status              VARCHAR(20)   NOT NULL CONSTRAINT df_hearings_status DEFAULT 'Scheduled',
  outcome_note        VARCHAR(300)  NULL,
  scheduled_by        INT           NOT NULL,
  previous_hearing_id INT           NULL,
  created_at          DATETIME2(0)  NOT NULL CONSTRAINT df_hearings_created_at DEFAULT SYSDATETIME(),
  CONSTRAINT chk_hearings_purpose CHECK (purpose IN ('Remand', 'Bail', 'Final Report', 'Trial', 'Judgment', 'Other')),
  CONSTRAINT chk_hearings_status  CHECK (status IN ('Scheduled', 'Held', 'Adjourned', 'Cancelled')),
  -- a hearing that is no longer Scheduled has a note saying what happened
  CONSTRAINT chk_hearings_note CHECK (status = 'Scheduled' OR (outcome_note IS NOT NULL AND LEN(LTRIM(RTRIM(outcome_note))) > 0)),
  CONSTRAINT fk_hearings_cases   FOREIGN KEY (case_id)      REFERENCES cases (case_id)       ON DELETE NO ACTION,
  CONSTRAINT fk_hearings_courts  FOREIGN KEY (court_id)     REFERENCES courts (court_id)     ON DELETE NO ACTION,
  CONSTRAINT fk_hearings_officer FOREIGN KEY (scheduled_by) REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_hearings_previous FOREIGN KEY (previous_hearing_id) REFERENCES court_hearings (hearing_id) ON DELETE NO ACTION
);
GO
CREATE INDEX ix_hearings_case ON court_hearings (case_id, hearing_date);
GO

ALTER TABLE final_reports   ADD court_id INT NULL CONSTRAINT fk_final_reports_courts   REFERENCES courts (court_id);
GO
ALTER TABLE custody_remands ADD court_id INT NULL CONSTRAINT fk_custody_remands_courts REFERENCES courts (court_id);
GO
EOF

cat > sql/02_seed/16_seed_courts.sql <<'EOF'
-- 16_seed_courts.sql  (Phase 8)
-- 3 courts. Hearings: case 3 had a remand hearing and the final-report hearing (both held);
-- case 1 has a bail hearing coming up (7 days after the build date).
INSERT INTO courts (court_name, court_type, city) VALUES
 ('Judicial Magistrate Court, Lahore', 'Magistrate', 'Lahore'),
 ('District and Sessions Court, Lahore', 'Sessions',   'Lahore'),
 ('Lahore High Court',                  'High Court', 'Lahore');
GO
INSERT INTO court_hearings (case_id, court_id, hearing_date, purpose, status, outcome_note, scheduled_by) VALUES
 (3, 1, '2026-11-23', 'Remand',       'Held',      'Physical remand of 5 days granted',   1),
 (3, 1, '2026-11-06', 'Final Report', 'Held',      'Untraced report accepted',            1),
 (1, 2, DATEADD(DAY, 7, CAST(SYSDATETIME() AS DATE)), 'Bail', 'Scheduled', NULL,        1);
GO
-- link the earlier decisions to the court
UPDATE custody_remands SET court_id = 1 WHERE remand_id = 1;
UPDATE final_reports   SET court_id = 1 WHERE report_id IN (1, 2);
GO
EOF

cat > sql/03_logic/triggers_courts.sql <<'EOF'
-- triggers_courts.sql  (Phase 8)
CREATE OR ALTER TRIGGER dbo.trg_court_hearings_rules ON dbo.court_hearings
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50331: a hearing that has been held, adjourned or cancelled is final
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status <> 'Scheduled')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50331, 'A hearing that already has an outcome cannot be changed.', 1;
  END
  -- 50332: the court's decision on a hearing, the case and the date of a hearing cannot be moved
  IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.hearing_id = i.hearing_id
             WHERE i.case_id <> d.case_id OR i.court_id <> d.court_id OR i.hearing_date <> d.hearing_date)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50332, 'The case, court and date of a hearing cannot be changed. Adjourn it to a new date instead.', 1;
  END
END;
GO
EOF

cat > sql/03_logic/procedures_courts_b.sql <<'EOF'
-- procedures_courts_b.sql  (Phase 8)
-- sp_schedule_hearing: a hearing is fixed for a case in a court.
CREATE OR ALTER PROCEDURE dbo.sp_schedule_hearing
  @case_id      INT,
  @court_id     INT,
  @hearing_date DATE,
  @purpose      VARCHAR(20),               -- Remand, Bail, Final Report, Trial, Judgment or Other
  @scheduled_by INT,
  @hearing_id   INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @hearing_id = NULL;
  BEGIN TRY
    IF @purpose IS NULL OR @purpose NOT IN ('Remand', 'Bail', 'Final Report', 'Trial', 'Judgment', 'Other')
      THROW 50333, 'Purpose must be Remand, Bail, Final Report, Trial, Judgment or Other.', 1;
    IF @hearing_date IS NULL OR @hearing_date < CAST(SYSDATETIME() AS DATE)
      THROW 50334, 'A hearing cannot be scheduled in the past.', 1;
    IF NOT EXISTS (SELECT 1 FROM cases WHERE case_id = @case_id)
      THROW 50335, 'The case does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;
    IF dbo.fn_is_sho_or_above(@scheduled_by) = 0 AND dbo.fn_has_active_assignment(@scheduled_by, @case_id) = 0
      THROW 50336, 'Only an SHO or senior command officer or an officer assigned to the case can schedule a hearing.', 1;

    BEGIN TRANSACTION;
    INSERT INTO court_hearings (case_id, court_id, hearing_date, purpose, scheduled_by)
    VALUES (@case_id, @court_id, @hearing_date, @purpose, @scheduled_by);
    SET @hearing_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @scheduled_by);
    EXEC dbo.sp_write_audit @user_id, 'SCHEDULE_HEARING', 'court_hearings', @hearing_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_record_hearing_outcome: Held, Adjourned (needs the next date; a new hearing is created) or Cancelled.
CREATE OR ALTER PROCEDURE dbo.sp_record_hearing_outcome
  @hearing_id    INT,
  @outcome       VARCHAR(20),              -- Held, Adjourned or Cancelled
  @recorded_by   INT,
  @note          VARCHAR(300),
  @next_date     DATE = NULL,              -- required when Adjourned
  @next_hearing_id INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @next_hearing_id = NULL;
  BEGIN TRY
    IF @outcome IS NULL OR @outcome NOT IN ('Held', 'Adjourned', 'Cancelled')
      THROW 50337, 'Outcome must be Held, Adjourned or Cancelled.', 1;
    IF @note IS NULL OR LEN(LTRIM(RTRIM(@note))) = 0
      THROW 50338, 'A note on what happened is required.', 1;
    IF @outcome = 'Adjourned' AND @next_date IS NULL
      THROW 50339, 'An adjourned hearing needs the next hearing date.', 1;
    IF @outcome <> 'Adjourned' AND @next_date IS NOT NULL
      THROW 50340, 'A next date only applies when the hearing is adjourned.', 1;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(20), @case_id INT, @court_id INT, @date DATE, @purpose VARCHAR(20);
    SELECT @status = status, @case_id = case_id, @court_id = court_id, @date = hearing_date, @purpose = purpose
    FROM court_hearings WITH (UPDLOCK, HOLDLOCK) WHERE hearing_id = @hearing_id;

    IF @status IS NULL THROW 50341, 'The hearing does not exist.', 1;
    IF @status <> 'Scheduled' THROW 50342, 'This hearing already has an outcome.', 1;
    IF dbo.fn_is_sho_or_above(@recorded_by) = 0 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 0
      THROW 50343, 'Only an SHO or senior command officer or an officer assigned to the case can record a hearing outcome.', 1;
    IF @outcome IN ('Held', 'Adjourned') AND @date > CAST(SYSDATETIME() AS DATE)
      THROW 50344, 'A hearing in the future cannot be held or adjourned yet.', 1;
    IF @outcome = 'Adjourned' AND @next_date <= @date
      THROW 50345, 'The next hearing must be after this one.', 1;

    UPDATE court_hearings SET status = @outcome, outcome_note = LTRIM(RTRIM(@note)) WHERE hearing_id = @hearing_id;

    IF @outcome = 'Adjourned'
    BEGIN
      INSERT INTO court_hearings (case_id, court_id, hearing_date, purpose, scheduled_by, previous_hearing_id)
      VALUES (@case_id, @court_id, @next_date, @purpose, @recorded_by, @hearing_id);
      SET @next_hearing_id = SCOPE_IDENTITY();
    END

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'HEARING_OUTCOME', 'court_hearings', @hearing_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
EOF

cat > sql/03_logic/views_courts_b.sql <<'EOF'
-- views_courts_b.sql  (Phase 8)
-- Court calendar: every hearing with its court, and how many days away it is.
CREATE OR ALTER VIEW dbo.v_court_calendar
AS
SELECT h.hearing_id, h.case_id, c.court_name, c.court_type, h.hearing_date, h.purpose, h.status,
       CASE WHEN h.status = 'Scheduled' THEN DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), h.hearing_date) END AS days_until,
       h.previous_hearing_id, h.outcome_note
FROM dbo.court_hearings h
JOIN dbo.courts c ON c.court_id = h.court_id;
GO
EOF

# ---- Phase 5/6 procedures learn the court (optional parameter, same position for old callers) ----
cat > /tmp/p8_grant.txt <<'EOF'
CREATE OR ALTER PROCEDURE dbo.sp_grant_remand
  @custody_id  INT,
  @days        INT,
  @recorded_by INT,
  @magistrate  VARCHAR(100) = NULL,
  @order_note  VARCHAR(300) = NULL,
  @remand_id   INT = NULL OUTPUT,
  @court_id    INT = NULL                   -- the magistrate's court (optional)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @remand_id = NULL;
  BEGIN TRY
    IF @days IS NULL OR @days NOT BETWEEN 1 AND 15
      THROW 50264, 'Remand days must be between 1 and 15.', 1;
    IF @court_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(30), @must DATETIME2(0), @case_id INT;
    SELECT @status = c.status, @must = c.must_release_by, @case_id = cp.case_id
    FROM custody_records c WITH (UPDLOCK, HOLDLOCK)
    JOIN case_participants cp ON cp.participant_id = c.participant_id
    WHERE c.custody_id = @custody_id;

    IF @status IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50265, 'This custody has already ended. Remand cannot be added.', 1;
    IF dbo.fn_is_sho_or_above(@recorded_by) = 0 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 0
      THROW 50263, 'Only an SHO or senior command officer or an officer assigned to the case can record a remand.', 1;

    DECLARE @total INT, @last_until DATETIME2(0);
    SELECT @total = ISNULL(SUM(days_granted), 0), @last_until = MAX(remand_until)
    FROM custody_remands WHERE custody_id = @custody_id;
    IF @total + @days > 15
      THROW 50266, 'Physical remand cannot be more than 15 days in total (CrPC section 167).', 1;

    DECLARE @deadline DATETIME2(0) = CASE WHEN @last_until IS NOT NULL AND @last_until > @must THEN @last_until ELSE @must END;
    DECLARE @from DATETIME2(0) = CASE WHEN @deadline < SYSDATETIME() THEN SYSDATETIME() ELSE @deadline END;

    INSERT INTO custody_remands (custody_id, remand_from, days_granted, magistrate, court_id, order_note, recorded_by)
    VALUES (@custody_id, @from, @days, @magistrate, @court_id, @order_note, @recorded_by);
    SET @remand_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'GRANT_REMAND', 'custody_remands', @remand_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
EOF
cat > /tmp/p8_decision.txt <<'EOF'
CREATE OR ALTER PROCEDURE dbo.sp_record_magistrate_decision
  @report_id   INT,
  @decision    VARCHAR(10),                 -- Accepted or Rejected
  @recorded_by INT,
  @decided_on  DATE = NULL,                 -- default: today
  @note        VARCHAR(300) = NULL,
  @court_id    INT = NULL                   -- the magistrate's court (optional)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Accepted', 'Rejected')
      THROW 50314, 'The decision must be Accepted or Rejected.', 1;
    IF @court_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;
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
    SET magistrate_decision = @decision, decided_on = @decided_on, decision_note = @note, court_id = @court_id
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
replace_proc() {   # file, procedure name, new text file
  awk -v name="$2" -v f="$3" '
    index($0, "CREATE OR ALTER PROCEDURE dbo." name) == 1 { while ((getline l < f) > 0) print l; skip = 1 }
    skip && /^GO/ { skip = 0; next }
    !skip { print }' "$1" > "$1.new" && mv "$1.new" "$1"
}
if grep -q "50330" sql/03_logic/procedures_custody_b.sql; then echo "procedures_custody_b.sql already updated - skipping"; else
  replace_proc sql/03_logic/procedures_custody_b.sql sp_grant_remand /tmp/p8_grant.txt; echo "sp_grant_remand updated"; fi
if grep -q "50330" sql/03_logic/procedures_final_reports_b.sql; then echo "procedures_final_reports_b.sql already updated - skipping"; else
  replace_proc sql/03_logic/procedures_final_reports_b.sql sp_record_magistrate_decision /tmp/p8_decision.txt; echo "sp_record_magistrate_decision updated"; fi
grep -c "court_id" sql/03_logic/procedures_custody_b.sql | sed 's/^/court_id mentions in procedures_custody_b.sql (expect 4): /'
grep -c "court_id" sql/03_logic/procedures_final_reports_b.sql | sed 's/^/court_id mentions in procedures_final_reports_b.sql (expect 3): /'

cat > sql/06_tests/test_phase8_court_b.sql <<'EOF'
-- test_phase8_court_b.sql : run on casevault right after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @h INT, @h2 INT, @f INT, @rm INT, @c INT, @msg VARCHAR(400), @st VARCHAR(40);
DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @soon DATE = DATEADD(DAY, 5, CAST(SYSDATETIME() AS DATE));
DECLARE @later DATE = DATEADD(DAY, 12, CAST(SYSDATETIME() AS DATE));
DECLARE @past DATE = DATEADD(DAY, -3, CAST(SYSDATETIME() AS DATE));

SELECT @n = COUNT(*) FROM courts;
SELECT @n2 = COUNT(*) FROM court_hearings;
INSERT @r (test, result, detail) VALUES ('1 Three courts and three hearings are seeded', CASE WHEN @n = 3 AND @n2 = 3 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' courts, ', @n2, ' hearings'));

SELECT @n = COUNT(*) FROM custody_remands WHERE court_id IS NOT NULL;
SELECT @n2 = COUNT(*) FROM final_reports WHERE court_id IS NOT NULL;
INSERT @r (test, result, detail) VALUES ('2 The seeded remand and final reports know their court', CASE WHEN @n = 1 AND @n2 = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' remand, ', @n2, ' reports'));

SELECT @n = days_until FROM v_court_calendar WHERE status = 'Scheduled' AND case_id = 1;
INSERT @r (test, result, detail) VALUES ('3 The court calendar shows the coming bail hearing 7 days away', CASE WHEN @n = 7 THEN 'PASS' ELSE 'FAIL' END, CONCAT('days_until ', @n));

-- schedule
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Trial', 1, @h OUTPUT;
SELECT @st = status FROM court_hearings WHERE hearing_id = @h;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('4 A hearing can be scheduled for a case', CASE WHEN @st = 'Scheduled' THEN 'PASS' ELSE 'FAIL' END, @st);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 1, @past, 'Trial', 1, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 A hearing in the past cannot be scheduled', CASE WHEN @msg LIKE '%in the past%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 9999, @soon, 'Trial', 1, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 An unknown court is rejected', CASE WHEN @msg LIKE '%court does not exist%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Party', 1, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 An unknown purpose is rejected', CASE WHEN @msg LIKE '%Purpose must be%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- outcomes
-- a hearing dated today can be held at once
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @today, 'Bail', 1, @h OUTPUT;
EXEC dbo.sp_record_hearing_outcome @h, 'Held', 1, 'Bail granted';
SELECT @st = status FROM court_hearings WHERE hearing_id = @h;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 A hearing can be recorded as held', CASE WHEN @st = 'Held' THEN 'PASS' ELSE 'FAIL' END, @st);

-- adjourned: a new hearing is created that points back
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @today, 'Trial', 1, @h OUTPUT;
EXEC dbo.sp_record_hearing_outcome @h, 'Adjourned', 1, 'Witness absent', @soon, @h2 OUTPUT;
SELECT @n = COUNT(*) FROM court_hearings WHERE hearing_id = @h2 AND previous_hearing_id = @h AND status = 'Scheduled' AND hearing_date = @soon;
SELECT @st = status FROM court_hearings WHERE hearing_id = @h;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 An adjourned hearing creates the next one, pointing back', CASE WHEN @n = 1 AND @st = 'Adjourned' THEN 'PASS' ELSE 'FAIL' END, CONCAT('next rows ', @n, ', old status ', @st));

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @today, 'Trial', 1, @h OUTPUT;
BEGIN TRY EXEC dbo.sp_record_hearing_outcome @h, 'Adjourned', 1, 'Witness absent'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 Adjourning needs the next date', CASE WHEN @msg LIKE '%next hearing date%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Trial', 1, @h OUTPUT;
BEGIN TRY EXEC dbo.sp_record_hearing_outcome @h, 'Held', 1, 'Too early'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 A hearing in the future cannot be held yet', CASE WHEN @msg LIKE '%future%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_hearing_outcome 1, 'Held', 1, 'again'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 A hearing with an outcome cannot get another one', CASE WHEN @msg LIKE '%already has an outcome%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE court_hearings SET outcome_note = 'changed' WHERE hearing_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 A finished hearing cannot be edited directly', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE court_hearings SET hearing_date = DATEADD(DAY, 30, hearing_date) WHERE status = 'Scheduled'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('14 The date of a scheduled hearing cannot be moved directly', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- the court is stored with a magistrate's decision and a remand
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
EXEC dbo.sp_grant_remand @c, 3, 1, 'Area Magistrate', 'Needed for inquiry', @rm OUTPUT, 1;
SELECT @n = COUNT(*) FROM custody_remands WHERE remand_id = @rm AND court_id = 1;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('15 A remand stores the court that ordered it', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows ', @n));

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
BEGIN TRY EXEC dbo.sp_grant_remand @c, 3, 1, 'Area Magistrate', 'x', @rm OUTPUT, 9999; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('16 A remand with an unknown court is rejected', CASE WHEN @msg LIKE '%court does not exist%' THEN 'PASS' ELSE 'FAIL' END, @msg);

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 5, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 1;
EXEC dbo.sp_record_magistrate_decision @f, 'Accepted', 1, NULL, 'Accepted', 1;
SELECT @n = COUNT(*) FROM final_reports WHERE report_id = @f AND court_id = 1;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('17 A magistrate decision stores the court', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows ', @n));

-- who may schedule
DECLARE @x INT = (SELECT TOP 1 officer_id FROM officers
                  WHERE dbo.fn_is_sho_or_above(officer_id) = 0 AND dbo.fn_has_active_assignment(officer_id, 6) = 0
                  ORDER BY officer_id);
IF @x IS NULL
  INSERT @r (test, result, detail) VALUES ('18 An outsider cannot schedule a hearing', 'SKIP', 'no such officer in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Trial', @x, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('18 An officer who is not an SHO or senior command officer and not assigned cannot schedule', CASE WHEN @msg LIKE '%SHO / SP or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
EOF

# ---- build_all.sql ----
grep -q 31_courts build_all.sql        || sed -i 's|^:r sql/01_schema/30_final_reports.sql|&\n:r sql/01_schema/31_courts.sql|' build_all.sql
grep -q 16_seed_courts build_all.sql   || sed -i 's|^:r sql/02_seed/15_seed_final_reports.sql|&\n:r sql/02_seed/16_seed_courts.sql|' build_all.sql
grep -q triggers_courts build_all.sql  || sed -i 's|^:r sql/03_logic/triggers_final_reports.sql|&\n:r sql/03_logic/triggers_courts.sql|' build_all.sql
grep -q procedures_courts_b build_all.sql || sed -i 's|^:r sql/03_logic/procedures_final_reports_b.sql|&\n:r sql/03_logic/procedures_courts_b.sql|' build_all.sql
grep -q views_courts_b build_all.sql   || sed -i 's|^:r sql/03_logic/views_final_reports_b.sql|&\n:r sql/03_logic/views_courts_b.sql|' build_all.sql
echo; echo "Done. build_all.sql now contains:"; grep -n -E "court" build_all.sql
