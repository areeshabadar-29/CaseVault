#!/bin/bash
# apply_phase4.sh - run from the CaseVault folder. Safe to run twice.
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }

cat > sql/01_schema/27_summons.sql <<'EOF'
-- 27_summons.sql  (Phase 4)
-- A summons calls a case participant (complainant, victim, witness or suspect) to appear at the station.
-- A person can be called many times. Rows are never deleted; the outcome is recorded on the row.
CREATE TABLE summons (
  summons_id     INT IDENTITY(1,1) PRIMARY KEY,
  participant_id INT          NOT NULL,
  issued_by      INT          NOT NULL,
  issued_on      DATE         NOT NULL CONSTRAINT df_summons_issued_on DEFAULT CAST(SYSDATETIME() AS DATE),
  appear_by      DATE         NOT NULL,
  reason         VARCHAR(300) NOT NULL,
  status         VARCHAR(20)  NOT NULL CONSTRAINT df_summons_status DEFAULT 'Issued',
  appeared_on    DATE         NULL,
  note           VARCHAR(300) NULL,
  CONSTRAINT chk_summons_status CHECK (status IN ('Issued', 'Appeared', 'Did Not Appear', 'Cancelled')),
  CONSTRAINT chk_summons_dates  CHECK (appear_by >= issued_on),
  CONSTRAINT chk_summons_reason CHECK (LEN(LTRIM(RTRIM(reason))) > 0),
  -- a date of appearance exists exactly when the person appeared
  CONSTRAINT chk_summons_appeared CHECK (
    (status = 'Appeared' AND appeared_on IS NOT NULL AND appeared_on >= issued_on)
    OR (status <> 'Appeared' AND appeared_on IS NULL)),
  CONSTRAINT fk_summons_participants FOREIGN KEY (participant_id)
    REFERENCES case_participants (participant_id) ON DELETE NO ACTION,
  CONSTRAINT fk_summons_officers FOREIGN KEY (issued_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
CREATE INDEX ix_summons_participant ON summons (participant_id);
GO
EOF

cat > sql/02_seed/13_seed_summons.sql <<'EOF'
-- 13_seed_summons.sql  (Phase 4)
-- Participant 3 (suspect, case 1): called three times, did not come twice, came the third time.
-- Participant 5 (witness, case 2): called once, came.   Participant 6 (suspect, case 2): called once, waiting.
INSERT INTO summons (participant_id, issued_by, issued_on, appear_by, reason, status, appeared_on, note) VALUES
 (3, 1, '2026-11-10', '2026-11-12', 'To record statement under section 161',      'Did Not Appear', NULL,         'No reply from the suspect'),
 (3, 1, '2026-11-14', '2026-11-16', 'Second notice: record statement',            'Did Not Appear', NULL,         'Family said he was out of town'),
 (3, 1, '2026-11-18', '2026-11-20', 'Third notice: record statement',             'Appeared',       '2026-11-20', 'Statement recorded'),
 (5, 1, '2026-11-12', '2026-11-14', 'To record witness statement',                'Appeared',       '2026-11-14', NULL),
 (6, 1, '2026-11-20', '2026-11-23', 'Questioning about the incident',             'Issued',         NULL,         NULL);
GO
EOF

cat > sql/03_logic/triggers_summons.sql <<'EOF'
-- triggers_summons.sql  (Phase 4)
CREATE OR ALTER TRIGGER dbo.trg_summons_rules ON dbo.summons
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50230: a new summons is issued by an SHO or senior command officer or by an officer assigned to the case
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.case_participants cp ON cp.participant_id = i.participant_id
             WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.summons_id = i.summons_id)
               AND dbo.fn_is_sho_or_above(i.issued_by) = 0
               AND dbo.fn_has_active_assignment(i.issued_by, cp.case_id) = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50230, 'Only an SHO or senior command officer or an officer assigned to the case can issue a summons.', 1;
  END
  -- 50231: once a summons has an outcome it is final
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status <> 'Issued')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50231, 'A summons that already has an outcome cannot be changed.', 1;
  END
END;
GO
EOF

cat > sql/03_logic/procedures_summons_b.sql <<'EOF'
-- procedures_summons_b.sql  (Phase 4)
-- sp_issue_summons: call a case participant to appear.
CREATE OR ALTER PROCEDURE dbo.sp_issue_summons
  @participant_id INT,
  @issued_by      INT,
  @appear_by      DATE,
  @reason         VARCHAR(300),
  @issued_on      DATE = NULL,              -- default: today
  @summons_id     INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @summons_id = NULL;
  BEGIN TRY
    DECLARE @case_id INT = (SELECT case_id FROM case_participants WHERE participant_id = @participant_id);
    IF @case_id IS NULL
      THROW 50234, 'The case participant does not exist.', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0
      THROW 50235, 'A reason is required for a summons.', 1;
    SET @issued_on = ISNULL(@issued_on, CAST(SYSDATETIME() AS DATE));
    IF @appear_by IS NULL OR @appear_by < @issued_on
      THROW 50236, 'The appear-by date cannot be before the issue date.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @issued_by)
      THROW 50237, 'The officer does not exist.', 1;
    IF dbo.fn_is_sho_or_above(@issued_by) = 0 AND dbo.fn_has_active_assignment(@issued_by, @case_id) = 0
      THROW 50230, 'Only an SHO or senior command officer or an officer assigned to the case can issue a summons.', 1;

    BEGIN TRANSACTION;
    INSERT INTO summons (participant_id, issued_by, issued_on, appear_by, reason)
    VALUES (@participant_id, @issued_by, @issued_on, @appear_by, LTRIM(RTRIM(@reason)));
    SET @summons_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @issued_by);
    EXEC dbo.sp_write_audit @user_id, 'ISSUE_SUMMONS', 'summons', @summons_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_record_summons_outcome: write down what happened. Allowed once per summons.
CREATE OR ALTER PROCEDURE dbo.sp_record_summons_outcome
  @summons_id  INT,
  @outcome     VARCHAR(20),                 -- Appeared, Did Not Appear or Cancelled
  @recorded_by INT,
  @appeared_on DATE = NULL,                 -- required when the person appeared
  @note        VARCHAR(300) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @outcome IS NULL OR @outcome NOT IN ('Appeared', 'Did Not Appear', 'Cancelled')
      THROW 50238, 'Outcome must be Appeared, Did Not Appear or Cancelled.', 1;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(20), @case_id INT;
    SELECT @status = s.status, @case_id = cp.case_id
    FROM summons s WITH (UPDLOCK, HOLDLOCK)
    JOIN case_participants cp ON cp.participant_id = s.participant_id
    WHERE s.summons_id = @summons_id;

    IF @status IS NULL THROW 50239, 'The summons does not exist.', 1;
    IF @status <> 'Issued' THROW 50240, 'This summons already has an outcome.', 1;
    IF dbo.fn_is_sho_or_above(@recorded_by) = 0 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 0
      THROW 50241, 'Only an SHO or senior command officer or an officer assigned to the case can record the outcome.', 1;
    IF @outcome = 'Appeared' AND @appeared_on IS NULL
      THROW 50242, 'A date of appearance is required when the person appeared.', 1;

    UPDATE summons
    SET status = @outcome,
        appeared_on = CASE WHEN @outcome = 'Appeared' THEN @appeared_on ELSE NULL END,
        note = ISNULL(@note, note)
    WHERE summons_id = @summons_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'SUMMONS_OUTCOME', 'summons', @summons_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
EOF

cat > sql/03_logic/views_summons_b.sql <<'EOF'
-- views_summons_b.sql  (Phase 4)
-- How many times each case participant has been called. A cancelled summons does not count as a call.
CREATE OR ALTER VIEW dbo.v_summons_count
AS
SELECT cp.participant_id,
       cp.case_id,
       cp.person_id,
       cp.role_in_case,
       COUNT(CASE WHEN s.status <> 'Cancelled' THEN 1 END)  AS times_called,
       COUNT(CASE WHEN s.status = 'Appeared' THEN 1 END)    AS times_appeared,
       COUNT(CASE WHEN s.status = 'Did Not Appear' THEN 1 END) AS times_not_appeared,
       COUNT(CASE WHEN s.status = 'Issued' THEN 1 END)      AS waiting,
       MAX(s.issued_on)                                     AS last_summons_on
FROM dbo.case_participants cp
JOIN dbo.summons s ON s.participant_id = cp.participant_id
GROUP BY cp.participant_id, cp.case_id, cp.person_id, cp.role_in_case;
GO
EOF

cat > sql/06_tests/test_phase4_summons_b.sql <<'EOF'
-- test_phase4_summons_b.sql : run on casevault after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @n3 INT, @s INT, @msg VARCHAR(400), @st VARCHAR(20);
DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @soon DATE = DATEADD(DAY, 3, @today);

-- seed checks
SELECT @n = COUNT(*) FROM summons;
INSERT @r (test, result, detail) VALUES ('1 Five summons are seeded', CASE WHEN @n = 5 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = times_called, @n2 = times_appeared, @n3 = times_not_appeared FROM v_summons_count WHERE participant_id = 3;
INSERT @r (test, result, detail) VALUES ('2 Participant 3: called 3 times, came once, missed twice', CASE WHEN @n = 3 AND @n2 = 1 AND @n3 = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @n2, ' / ', @n3));

SELECT @n = times_called, @n2 = times_appeared, @n3 = times_not_appeared FROM v_summons_count WHERE participant_id = 5;
INSERT @r (test, result, detail) VALUES ('3 Participant 5: called once, came', CASE WHEN @n = 1 AND @n2 = 1 AND @n3 = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @n2, ' / ', @n3));

-- issue a summons
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
SELECT @n = times_called FROM v_summons_count WHERE participant_id = 6;
SELECT @st = status FROM summons WHERE summons_id = @s;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('4 Issuing a summons makes the participant called 2 times, status Issued', CASE WHEN @n = 2 AND @st = 'Issued' THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @st));

-- cancelled does not count
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
EXEC dbo.sp_record_summons_outcome @s, 'Cancelled', 1, NULL, 'Issued by mistake';
SELECT @n = times_called FROM v_summons_count WHERE participant_id = 6;
SELECT @st = status FROM summons WHERE summons_id = @s;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 A cancelled summons does not count as a call', CASE WHEN @n = 1 AND @st = 'Cancelled' THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @st));

-- did not appear
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
EXEC dbo.sp_record_summons_outcome @s, 'Did Not Appear', 1;
SELECT @n = times_called, @n2 = times_not_appeared FROM v_summons_count WHERE participant_id = 6;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 Did Not Appear is counted', CASE WHEN @n = 2 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @n2));

-- appeared
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
EXEC dbo.sp_record_summons_outcome @s, 'Appeared', 1, @today;
SELECT @n = times_appeared FROM v_summons_count WHERE participant_id = 6;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 Appeared is counted', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('appeared ', @n));

-- rejections
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_summons_outcome 1, 'Appeared', 1, @today; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 A summons with an outcome cannot get a second outcome', CASE WHEN @msg LIKE '%already has an outcome%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_issue_summons 6, 1, '2026-01-01', 'x', '2026-02-01', @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 Appear-by date before the issue date is rejected', CASE WHEN @msg LIKE '%cannot be before%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_issue_summons 6, 1, @soon, '   ', NULL, @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 A summons without a reason is rejected', CASE WHEN @msg LIKE '%reason is required%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_issue_summons 9999, 1, @soon, 'x', NULL, @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 An unknown participant is rejected', CASE WHEN @msg LIKE '%does not exist%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
BEGIN TRY EXEC dbo.sp_record_summons_outcome @s, 'Appeared', 1, NULL; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 Appeared without a date is rejected', CASE WHEN @msg LIKE '%date of appearance%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE summons SET status = 'Appeared', appeared_on = @today WHERE summons_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 Changing a finished summons directly is blocked by the trigger', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- who may issue
DECLARE @case6 INT = (SELECT case_id FROM case_participants WHERE participant_id = 6);
DECLARE @x INT = (SELECT TOP 1 officer_id FROM officers
                  WHERE dbo.fn_is_sho_or_above(officer_id) = 0 AND dbo.fn_has_active_assignment(officer_id, @case6) = 0
                  ORDER BY officer_id);
IF @x IS NULL
  INSERT @r (test, result, detail) VALUES ('14 An outsider cannot issue a summons', 'SKIP', 'no such officer in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_issue_summons 6, @x, @soon, 'x', NULL, @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('14 An officer who is not an SHO or senior command officer and not assigned cannot issue', CASE WHEN @msg LIKE '%SHO / SP or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);

  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY INSERT INTO summons (participant_id, issued_by, appear_by, reason) VALUES (6, @x, @soon, 'x'); END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('15 The trigger blocks the same thing on a direct insert', CASE WHEN @msg LIKE '%SHO / SP or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

DECLARE @ao INT, @ac INT, @ap INT;
SELECT TOP 1 @ao = a.officer_id, @ac = a.case_id
FROM case_assignments a
WHERE a.end_date IS NULL AND dbo.fn_is_sho_or_above(a.officer_id) = 0
  AND EXISTS (SELECT 1 FROM case_participants p WHERE p.case_id = a.case_id)
ORDER BY a.assignment_id;
SELECT TOP 1 @ap = participant_id FROM case_participants WHERE case_id = @ac ORDER BY participant_id;
IF @ao IS NULL
  INSERT @r (test, result, detail) VALUES ('16 An assigned officer can issue a summons', 'SKIP', 'no assigned IO without SHO authority officer in the seed');
ELSE
BEGIN
  SET @s = NULL;
  BEGIN TRANSACTION;
  EXEC dbo.sp_issue_summons @ap, @ao, @soon, 'Assigned officer calls the witness', NULL, @s OUTPUT;
  SELECT @n = COUNT(*) FROM summons WHERE summons_id = @s;
  ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('16 An assigned officer can issue a summons', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows ', @n));
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
EOF

# build_all.sql: add the new files in the right order (safe to run twice)
grep -q 27_summons build_all.sql        || sed -i 's|^:r sql/01_schema/26_fir_sections.sql|&\n:r sql/01_schema/27_summons.sql|' build_all.sql
grep -q 13_seed_summons build_all.sql   || sed -i 's|^:r sql/02_seed/12_seed_firs.sql|&\n:r sql/02_seed/13_seed_summons.sql|' build_all.sql
grep -q triggers_summons build_all.sql  || sed -i 's|^:r sql/03_logic/triggers_firs.sql|&\n:r sql/03_logic/triggers_summons.sql|' build_all.sql
grep -q procedures_summons_b build_all.sql || sed -i 's|^:r sql/03_logic/procedures_b.sql|&\n:r sql/03_logic/procedures_summons_b.sql|' build_all.sql
grep -q views_summons_b build_all.sql   || sed -i 's|^:r sql/03_logic/views_fir_b.sql|&\n:r sql/03_logic/views_summons_b.sql|' build_all.sql
echo; echo "Done. build_all.sql now contains:"; grep -n -E "summons" build_all.sql
