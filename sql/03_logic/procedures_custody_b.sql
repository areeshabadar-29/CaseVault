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
    IF @arrested_at > CAST(SYSDATETIME() AS DATETIME2(0))
      THROW 50257, 'The arrest time cannot be in the future.', 1;
    IF NOT (dbo.fn_officer_can(@arrested_by, 'arrest.record') = 1 AND dbo.fn_has_active_assignment(@arrested_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@arrested_by, 'custody.record_entry', @station_id) = 0
       AND dbo.fn_officer_can_in_station(@arrested_by, 'custody.supervise', @station_id) = 0
      THROW 50250, 'Only a station SHO, Custody Duty Officer, or an officer assigned to the case (arrest.record) can record a custody.', 1;

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM custody_records WITH (UPDLOCK, HOLDLOCK)
               WHERE participant_id = @participant_id AND status = 'In Custody')
      THROW 50258, 'This suspect is already in custody. End that custody first.', 1;

    INSERT INTO custody_records (participant_id, arrested_by, station_id, arrested_at, grounds)
    VALUES (@participant_id, @arrested_by, @station_id, @arrested_at, LTRIM(RTRIM(@grounds)));
    SET @custody_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @arrested_by);
    DECLARE @cur_status INT = (SELECT status_id FROM cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
    IF @cur_status IN (2, 3, 10, 11, 12)
    BEGIN
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @user_id;
      UPDATE cases SET status_id = 13 WHERE case_id = @case_id;
      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @arrested_by, @cur_status, 13, 'Suspect arrested and booked into station custody (24-hour s.61 clock started).');
    END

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
    DECLARE @status VARCHAR(30), @must DATETIME2(0), @case_id INT, @st_id INT;
    SELECT @status = c.status, @must = c.must_release_by, @case_id = cp.case_id, @st_id = c.station_id
    FROM custody_records c WITH (UPDLOCK, HOLDLOCK)
    JOIN case_participants cp ON cp.participant_id = c.participant_id
    WHERE c.custody_id = @custody_id;

    IF @status IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50265, 'This custody has already ended. Remand cannot be added.', 1;
    IF NOT (dbo.fn_officer_can(@recorded_by, 'remand.apply') = 1 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@recorded_by, 'custody.supervise', @st_id) = 0
      THROW 50263, 'Only an assigned IO (remand.apply) or station SHO (custody.supervise) can record a Magistrate remand order.', 1;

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
    IF @ended_at > CAST(SYSDATETIME() AS DATETIME2(0))
      THROW 50257, 'The end time cannot be in the future.', 1;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(30), @arrested DATETIME2(0), @case_id INT, @st_id INT;
    SELECT @status = c.status, @arrested = c.arrested_at, @case_id = cp.case_id, @st_id = c.station_id
    FROM custody_records c WITH (UPDLOCK, HOLDLOCK)
    JOIN case_participants cp ON cp.participant_id = c.participant_id
    WHERE c.custody_id = @custody_id;

    IF @status IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50261, 'This custody has already ended.', 1;
    IF @ended_at < @arrested THROW 50262, 'The custody cannot end before it began.', 1;
    IF NOT (dbo.fn_officer_can(@ended_by, 'arrest.record') = 1 AND dbo.fn_has_active_assignment(@ended_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@ended_by, 'custody.record_exit', @st_id) = 0
       AND dbo.fn_officer_can_in_station(@ended_by, 'custody.supervise', @st_id) = 0
      THROW 50263, 'Only an assigned IO (arrest.record), station Custody Duty Officer (custody.record_exit), or SHO (custody.supervise) can end a custody.', 1;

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
