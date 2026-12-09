#!/bin/bash
# apply_phase5.sh - run from the CaseVault folder. Safe to run twice.
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }

cat > sql/01_schema/28_custody_records.sql <<'EOF'
-- 28_custody_records.sql  (Phase 5)
-- A suspect held by the police. Police may hold a person for 24 hours (CrPC s.61); after that the suspect must be
-- released or produced before a magistrate, who may grant physical remand (custody_remands, at most 15 days in
-- total, CrPC s.167), send the suspect to judicial custody, or release on bail.
-- must_release_by is the first deadline: arrested_at + 24 hours. Remands move the deadline later.
-- Rows are never deleted: a suspect can be held more than once, each time is a new row.
CREATE TABLE custody_records (
  custody_id      INT IDENTITY(1,1) PRIMARY KEY,
  participant_id  INT          NOT NULL,
  role_in_case    VARCHAR(20)  NOT NULL CONSTRAINT df_custody_role DEFAULT 'Suspect',
  arrested_by     INT          NOT NULL,
  station_id      INT          NOT NULL,
  arrested_at     DATETIME2(0) NOT NULL CONSTRAINT df_custody_arrested_at DEFAULT SYSDATETIME(),
  must_release_by AS DATEADD(HOUR, 24, arrested_at) PERSISTED,
  grounds         VARCHAR(300) NOT NULL,
  status          VARCHAR(30)  NOT NULL CONSTRAINT df_custody_status DEFAULT 'In Custody',
  ended_at        DATETIME2(0) NULL,
  ended_by        INT          NULL,
  end_note        VARCHAR(300) NULL,
  CONSTRAINT chk_custody_role   CHECK (role_in_case = 'Suspect'),
  CONSTRAINT chk_custody_status CHECK (status IN ('In Custody', 'Released', 'Sent to Judicial Custody')),
  CONSTRAINT chk_custody_grounds CHECK (LEN(LTRIM(RTRIM(grounds))) > 0),
  -- an open record has no end; a finished record has a time and an officer, and does not end before it began
  CONSTRAINT chk_custody_end CHECK (
    (status = 'In Custody' AND ended_at IS NULL AND ended_by IS NULL)
    OR (status <> 'In Custody' AND ended_at IS NOT NULL AND ended_by IS NOT NULL AND ended_at >= arrested_at)),
  CONSTRAINT fk_custody_suspect FOREIGN KEY (participant_id, role_in_case)
    REFERENCES case_participants (participant_id, role_in_case) ON DELETE NO ACTION,
  CONSTRAINT fk_custody_arrested_by FOREIGN KEY (arrested_by) REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_custody_ended_by    FOREIGN KEY (ended_by)    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_custody_station     FOREIGN KEY (station_id)  REFERENCES police_stations (station_id) ON DELETE NO ACTION
);
GO
-- a suspect can be in custody only once at a time
CREATE UNIQUE INDEX ux_custody_one_active ON custody_records (participant_id) WHERE status = 'In Custody';
GO
EOF

cat > sql/01_schema/29_custody_remands.sql <<'EOF'
-- 29_custody_remands.sql  (Phase 5)
-- A magistrate's order that lets the police keep a suspect longer (physical remand, CrPC s.167).
-- One row per order. The total for one custody is at most 15 days (checked by a trigger).
-- court_id can be added here in Phase 8; until then the magistrate is written as text.
CREATE TABLE custody_remands (
  remand_id    INT IDENTITY(1,1) PRIMARY KEY,
  custody_id   INT          NOT NULL,
  remand_from  DATETIME2(0) NOT NULL,
  days_granted INT          NOT NULL,
  remand_until AS DATEADD(DAY, days_granted, remand_from) PERSISTED,
  magistrate   VARCHAR(100) NULL,
  order_note   VARCHAR(300) NULL,
  recorded_by  INT          NOT NULL,
  recorded_at  DATETIME2(0) NOT NULL CONSTRAINT df_remands_recorded_at DEFAULT SYSDATETIME(),
  CONSTRAINT chk_remands_days CHECK (days_granted BETWEEN 1 AND 15),
  CONSTRAINT fk_remands_custody FOREIGN KEY (custody_id) REFERENCES custody_records (custody_id) ON DELETE NO ACTION,
  CONSTRAINT fk_remands_officer FOREIGN KEY (recorded_by) REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
CREATE INDEX ix_remands_custody ON custody_remands (custody_id);
GO
EOF

cat > sql/02_seed/14_seed_custody.sql <<'EOF'
-- 14_seed_custody.sql  (Phase 5)
-- Participant 3: held 8 hours and released.
-- Participant 8: held, a magistrate granted 5 days of physical remand, then sent to judicial custody.
-- Participant 6: in custody now (arrested 5 hours before the database was built).
INSERT INTO custody_records (participant_id, arrested_by, station_id, arrested_at, grounds, status, ended_at, ended_by, end_note) VALUES
 (3, 1, 1, '2026-11-19T10:00:00', 'Arrested on suspicion of the theft',          'Released',                 '2026-11-19T18:00:00', 1, 'Released, no evidence yet'),
 (8, 1, 2, '2026-11-22T09:00:00', 'Arrested on suspicion of the robbery',         'Sent to Judicial Custody', '2026-11-27T12:00:00', 1, 'Remand over; magistrate sent the suspect to jail'),
 (6, 1, 1, DATEADD(HOUR, -5, SYSDATETIME()), 'Held for questioning about the incident', 'In Custody',         NULL,                  NULL, NULL);
GO
-- the remand of custody 2: starts when the first 24 hours end (23 Nov 09:00), 5 days, until 28 Nov 09:00
INSERT INTO custody_remands (custody_id, remand_from, days_granted, magistrate, order_note, recorded_by) VALUES
 (2, '2026-11-23T09:00:00', 5, 'Area Magistrate', 'Physical remand granted, investigation needs the suspect', 1);
GO
EOF

cat > sql/03_logic/triggers_custody.sql <<'EOF'
-- triggers_custody.sql  (Phase 5)
CREATE OR ALTER TRIGGER dbo.trg_custody_rules ON dbo.custody_records
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50250: a new custody record is made by an SHO or senior command officer or an officer assigned to the case
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.case_participants cp ON cp.participant_id = i.participant_id
             WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.custody_id = i.custody_id)
               AND dbo.fn_is_sho_or_above(i.arrested_by) = 0
               AND dbo.fn_has_active_assignment(i.arrested_by, cp.case_id) = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50250, 'Only an SHO or senior command officer or an officer assigned to the case can record a custody.', 1;
  END
  -- 50251: once custody has ended the record is final
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status <> 'In Custody')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50251, 'A custody record that has ended cannot be changed.', 1;
  END
END;
GO

-- A magistrate's remand order: only while the suspect is in custody, 15 days in total, never edited.
CREATE OR ALTER TRIGGER dbo.trg_custody_remands_rules ON dbo.custody_remands
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50270: a remand order cannot be changed after it is recorded
  IF EXISTS (SELECT 1 FROM deleted)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50270, 'A remand order cannot be changed once it is recorded.', 1;
  END
  -- 50271: remand only applies while the suspect is in custody
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.custody_records c ON c.custody_id = i.custody_id
             WHERE c.status <> 'In Custody')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50271, 'Remand can only be recorded while the suspect is in custody.', 1;
  END
  -- 50272: at most 15 days of physical remand in total (CrPC s.167)
  IF EXISTS (SELECT 1 FROM dbo.custody_remands r
             WHERE r.custody_id IN (SELECT custody_id FROM inserted)
             GROUP BY r.custody_id HAVING SUM(r.days_granted) > 15)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50272, 'Physical remand cannot be more than 15 days in total (CrPC section 167).', 1;
  END
END;
GO
EOF

cat > sql/03_logic/procedures_custody_b.sql <<'EOF'
-- procedures_custody_b.sql  (Phase 5)
-- sp_start_custody: a suspect is taken into custody at a station.
CREATE OR ALTER PROCEDURE dbo.sp_start_custody
  @participant_id INT,
  @arrested_by    INT,
  @grounds        VARCHAR(300),
  @station_id     INT,
  @arrested_at    DATETIME2(0) = NULL,      -- default: now (past times are allowed to record a late entry)
  @custody_id     INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @custody_id = NULL;
  BEGIN TRY
    DECLARE @role VARCHAR(20), @case_id INT;
    SELECT @role = role_in_case, @case_id = case_id FROM case_participants WHERE participant_id = @participant_id;
    IF @case_id IS NULL
      THROW 50252, 'The case participant does not exist.', 1;
    IF @role <> 'Suspect'
      THROW 50253, 'Only a suspect can be taken into custody. This participant is not a suspect.', 1;
    IF @grounds IS NULL OR LEN(LTRIM(RTRIM(@grounds))) = 0
      THROW 50254, 'The grounds for custody are required.', 1;
    IF NOT EXISTS (SELECT 1 FROM police_stations WHERE station_id = @station_id)
      THROW 50255, 'The station does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @arrested_by)
      THROW 50256, 'The officer does not exist.', 1;
    SET @arrested_at = ISNULL(@arrested_at, SYSDATETIME());
    IF @arrested_at > SYSDATETIME()
      THROW 50257, 'The arrest time cannot be in the future.', 1;
    IF dbo.fn_is_sho_or_above(@arrested_by) = 0 AND dbo.fn_has_active_assignment(@arrested_by, @case_id) = 0
      THROW 50250, 'Only an SHO or senior command officer or an officer assigned to the case can record a custody.', 1;

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM custody_records WITH (UPDLOCK, HOLDLOCK)
               WHERE participant_id = @participant_id AND status = 'In Custody')
      THROW 50258, 'This suspect is already in custody. End that custody first.', 1;

    INSERT INTO custody_records (participant_id, arrested_by, station_id, arrested_at, grounds)
    VALUES (@participant_id, @arrested_by, @station_id, @arrested_at, LTRIM(RTRIM(@grounds)));
    SET @custody_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @arrested_by);
    EXEC dbo.sp_write_audit @user_id, 'START_CUSTODY', 'custody_records', @custody_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_grant_remand: a magistrate let the police keep the suspect longer (physical remand, up to 15 days in total).
-- The remand starts when the current deadline ends (or now, if the deadline has already passed).
CREATE OR ALTER PROCEDURE dbo.sp_grant_remand
  @custody_id  INT,
  @days        INT,
  @recorded_by INT,
  @magistrate  VARCHAR(100) = NULL,
  @order_note  VARCHAR(300) = NULL,
  @remand_id   INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @remand_id = NULL;
  BEGIN TRY
    IF @days IS NULL OR @days NOT BETWEEN 1 AND 15
      THROW 50264, 'Remand days must be between 1 and 15.', 1;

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

    INSERT INTO custody_remands (custody_id, remand_from, days_granted, magistrate, order_note, recorded_by)
    VALUES (@custody_id, @from, @days, @magistrate, @order_note, @recorded_by);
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

-- sp_end_custody: the suspect is released (this includes bail) or sent to judicial custody (jail).
-- A late ending (after the deadline) is still recorded; v_custody_status shows it.
CREATE OR ALTER PROCEDURE dbo.sp_end_custody
  @custody_id INT,
  @outcome    VARCHAR(30),                  -- Released or Sent to Judicial Custody
  @ended_by   INT,
  @ended_at   DATETIME2(0) = NULL,          -- default: now
  @note       VARCHAR(300) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @outcome IS NULL OR @outcome NOT IN ('Released', 'Sent to Judicial Custody')
      THROW 50259, 'Outcome must be Released or Sent to Judicial Custody.', 1;
    SET @ended_at = ISNULL(@ended_at, SYSDATETIME());
    IF @ended_at > SYSDATETIME()
      THROW 50257, 'The end time cannot be in the future.', 1;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(30), @arrested DATETIME2(0), @case_id INT;
    SELECT @status = c.status, @arrested = c.arrested_at, @case_id = cp.case_id
    FROM custody_records c WITH (UPDLOCK, HOLDLOCK)
    JOIN case_participants cp ON cp.participant_id = c.participant_id
    WHERE c.custody_id = @custody_id;

    IF @status IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50261, 'This custody has already ended.', 1;
    IF @ended_at < @arrested THROW 50262, 'The custody cannot end before it began.', 1;
    IF dbo.fn_is_sho_or_above(@ended_by) = 0 AND dbo.fn_has_active_assignment(@ended_by, @case_id) = 0
      THROW 50263, 'Only an SHO or senior command officer or an officer assigned to the case can end a custody.', 1;

    UPDATE custody_records
    SET status = @outcome, ended_at = @ended_at, ended_by = @ended_by, end_note = @note
    WHERE custody_id = @custody_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @ended_by);
    EXEC dbo.sp_write_audit @user_id, 'END_CUSTODY', 'custody_records', @custody_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
EOF

cat > sql/03_logic/views_custody_b.sql <<'EOF'
-- views_custody_b.sql  (Phase 5)
-- Every custody with its deadline. The deadline is arrested time + 24 hours, or the end of the last remand.
-- The system flags a late custody; it never hides it.
CREATE OR ALTER VIEW dbo.v_custody_status
AS
SELECT x.custody_id, x.participant_id, x.case_id, x.person_id, x.station_name,
       x.arrested_at, x.must_release_by, x.remand_days, x.current_deadline, x.status, x.ended_at,
       CAST(DATEDIFF(MINUTE, x.arrested_at, COALESCE(x.ended_at, SYSDATETIME())) / 60.0 AS DECIMAL(7,1)) AS hours_held,
       CASE WHEN x.status = 'In Custody'
            THEN CAST(DATEDIFF(MINUTE, SYSDATETIME(), x.current_deadline) / 60.0 AS DECIMAL(7,1)) END AS hours_left,
       CASE WHEN x.status = 'In Custody' AND SYSDATETIME() > x.current_deadline THEN 'OVERDUE: release, produce or get remand now'
            WHEN x.status = 'In Custody' AND x.remand_days > 0
                 THEN CONCAT('Under remand until ', CONVERT(VARCHAR(16), x.current_deadline, 120))
            WHEN x.status = 'In Custody' THEN 'Within 24 hours'
            WHEN x.ended_at > x.current_deadline THEN 'Ended after the deadline'
            ELSE 'Ended in time' END AS deadline_state
FROM (SELECT c.custody_id, c.participant_id, cp.case_id, cp.person_id, ps.station_name,
             c.arrested_at, c.must_release_by, c.status, c.ended_at,
             ISNULL(rm.total_days, 0) AS remand_days,
             CASE WHEN rm.last_until IS NOT NULL AND rm.last_until > c.must_release_by
                  THEN rm.last_until ELSE c.must_release_by END AS current_deadline
      FROM dbo.custody_records c
      JOIN dbo.case_participants cp ON cp.participant_id = c.participant_id
      JOIN dbo.police_stations ps ON ps.station_id = c.station_id
      OUTER APPLY (SELECT SUM(r.days_granted) AS total_days, MAX(r.remand_until) AS last_until
                   FROM dbo.custody_remands r WHERE r.custody_id = c.custody_id) rm) x;
GO
EOF

cat > sql/06_tests/test_phase5_custody_b.sql <<'EOF'
-- test_phase5_custody_b.sql : run on casevault after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @c INT, @rm INT, @msg VARCHAR(400), @st VARCHAR(60), @h DECIMAL(7,1);
DECLARE @ago30 DATETIME2(0) = DATEADD(HOUR, -30, SYSDATETIME());

SELECT @n = COUNT(*) FROM custody_records;
SELECT @n2 = COUNT(*) FROM custody_remands;
INSERT @r (test, result, detail) VALUES ('1 Three custody records and one remand order are seeded', CASE WHEN @n = 3 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' custodies, ', @n2, ' remands'));

SELECT @n = COUNT(*) FROM custody_records WHERE status = 'In Custody';
INSERT @r (test, result, detail) VALUES ('2 One suspect is in custody now', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM custody_records WHERE must_release_by <> DATEADD(HOUR, 24, arrested_at);
INSERT @r (test, result, detail) VALUES ('3 The first deadline is always arrested time plus 24 hours', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' wrong'));

SELECT @st = deadline_state FROM v_custody_status WHERE participant_id = 3;
INSERT @r (test, result, detail) VALUES ('4 Participant 3 (held 8 hours, released) ended in time', CASE WHEN @st = 'Ended in time' THEN 'PASS' ELSE 'FAIL' END, @st);

SELECT @st = deadline_state, @n = remand_days FROM v_custody_status WHERE participant_id = 8;
INSERT @r (test, result, detail) VALUES ('5 Participant 8 had 5 days of remand and ended inside it', CASE WHEN @st = 'Ended in time' AND @n = 5 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', remand days ', @n));

-- new custody now: within 24 hours
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
SELECT @st = deadline_state, @h = hours_left FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 A new custody is within 24 hours, about 24 hours left', CASE WHEN @st = 'Within 24 hours' AND @h BETWEEN 23.0 AND 24.0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', left ', @h));

-- held 30 hours, no remand: overdue
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago30, @c OUTPUT;
SELECT @st = deadline_state FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 Held 30 hours with no remand shows OVERDUE', CASE WHEN @st LIKE 'OVERDUE%' THEN 'PASS' ELSE 'FAIL' END, @st);

-- held 30 hours, a magistrate grants 7 days: no longer overdue
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago30, @c OUTPUT;
EXEC dbo.sp_grant_remand @c, 7, 1, 'Area Magistrate', 'Investigation needs the suspect', @rm OUTPUT;
SELECT @st = deadline_state, @n = remand_days, @h = hours_left FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 After a 7-day remand the custody is under remand, not overdue', CASE WHEN @st LIKE 'Under remand until%' AND @n = 7 AND @h > 160 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', hours left ', @h));

-- two remands add up to exactly 15, a third day is refused
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
EXEC dbo.sp_grant_remand @c, 7, 1;
EXEC dbo.sp_grant_remand @c, 8, 1;
SELECT @n = remand_days FROM v_custody_status WHERE custody_id = @c;
BEGIN TRY EXEC dbo.sp_grant_remand @c, 1, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 Remand can reach 15 days but not more', CASE WHEN @n = 15 AND @msg LIKE '%15 days%' THEN 'PASS' ELSE 'FAIL' END, CONCAT('total ', @n, '; ', @msg));

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
BEGIN TRY EXEC dbo.sp_grant_remand @c, 16, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 A remand of 16 days is rejected', CASE WHEN @msg LIKE '%between 1 and 15%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_grant_remand 1, 3, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 Remand on a custody that already ended is rejected', CASE WHEN @msg LIKE '%already ended%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE custody_remands SET days_granted = 2 WHERE remand_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 A recorded remand order cannot be edited', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- held 30 hours then released: flagged as late
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago30, @c OUTPUT;
EXEC dbo.sp_end_custody @c, 'Released', 1, NULL, 'Released late';
SELECT @st = deadline_state FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 Released after 30 hours with no remand is recorded and flagged', CASE WHEN @st = 'Ended after the deadline' THEN 'PASS' ELSE 'FAIL' END, @st);

-- sent to judicial custody
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
EXEC dbo.sp_end_custody @c, 'Sent to Judicial Custody', 1;
SELECT @st = status FROM custody_records WHERE custody_id = @c;
SELECT @n = COUNT(*) FROM custody_records WHERE custody_id = @c AND ended_at IS NOT NULL AND ended_by = 1;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('14 Sent to Judicial Custody ends the police custody with time and officer', CASE WHEN @st = 'Sent to Judicial Custody' AND @n = 1 THEN 'PASS' ELSE 'FAIL' END, @st);

-- ended much earlier than 24 hours is fine
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, DATEADD(HOUR, -3, SYSDATETIME()), @c OUTPUT;
EXEC dbo.sp_end_custody @c, 'Released', 1, DATEADD(HOUR, -2, SYSDATETIME());
SELECT @st = deadline_state, @h = hours_held FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('15 A suspect released after 1 hour is fine (custody can be shorter than a night)', CASE WHEN @st = 'Ended in time' AND @h = 1.0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', hours ', @h));

-- rejections
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 6, 1, 'x', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('16 A suspect already in custody cannot be taken in again', CASE WHEN @msg LIKE '%already in custody%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 1, 1, 'x', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('17 A complainant cannot be taken into custody', CASE WHEN @msg LIKE '%not a suspect%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 3, 1, 'x', 1, '2999-01-01', @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('18 An arrest time in the future is rejected', CASE WHEN @msg LIKE '%future%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 3, 1, '   ', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('19 Custody without grounds is rejected', CASE WHEN @msg LIKE '%grounds%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_end_custody 1, 'Released', 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('20 A custody that has ended cannot be ended again', CASE WHEN @msg LIKE '%already ended%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again', 1, @ago30, @c OUTPUT;
BEGIN TRY EXEC dbo.sp_end_custody @c, 'Released', 1, '2000-01-01'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('21 A custody cannot end before it began', CASE WHEN @msg LIKE '%before it began%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE custody_records SET end_note = 'changed' WHERE custody_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('22 Changing an ended custody directly is blocked by the trigger', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- who may record a custody
DECLARE @case3 INT = (SELECT case_id FROM case_participants WHERE participant_id = 3);
DECLARE @x INT = (SELECT TOP 1 officer_id FROM officers
                  WHERE dbo.fn_is_sho_or_above(officer_id) = 0 AND dbo.fn_has_active_assignment(officer_id, @case3) = 0
                  ORDER BY officer_id);
IF @x IS NULL
  INSERT @r (test, result, detail) VALUES ('23 An outsider cannot record a custody', 'SKIP', 'no such officer in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_start_custody 3, @x, 'x', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('23 An officer who is not an SHO or senior command officer and not assigned cannot record a custody', CASE WHEN @msg LIKE '%SHO / SP or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);

  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY INSERT INTO custody_records (participant_id, arrested_by, station_id, grounds) VALUES (3, @x, 1, 'x'); END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('24 The trigger blocks the same thing on a direct insert', CASE WHEN @msg LIKE '%SHO / SP or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
EOF

grep -q 28_custody_records build_all.sql   || sed -i 's|^:r sql/01_schema/27_summons.sql|&\n:r sql/01_schema/28_custody_records.sql|' build_all.sql
grep -q 29_custody_remands build_all.sql   || sed -i 's|^:r sql/01_schema/28_custody_records.sql|&\n:r sql/01_schema/29_custody_remands.sql|' build_all.sql
grep -q 14_seed_custody build_all.sql      || sed -i 's|^:r sql/02_seed/13_seed_summons.sql|&\n:r sql/02_seed/14_seed_custody.sql|' build_all.sql
grep -q triggers_custody build_all.sql     || sed -i 's|^:r sql/03_logic/triggers_summons.sql|&\n:r sql/03_logic/triggers_custody.sql|' build_all.sql
grep -q procedures_custody_b build_all.sql || sed -i 's|^:r sql/03_logic/procedures_summons_b.sql|&\n:r sql/03_logic/procedures_custody_b.sql|' build_all.sql
grep -q views_custody_b build_all.sql      || sed -i 's|^:r sql/03_logic/views_summons_b.sql|&\n:r sql/03_logic/views_custody_b.sql|' build_all.sql
echo; echo "Done. build_all.sql now contains:"; grep -n -E "custody" build_all.sql
