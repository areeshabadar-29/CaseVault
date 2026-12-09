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
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF NOT (dbo.fn_officer_can(@scheduled_by, 'hearing.record') = 1 AND dbo.fn_has_active_assignment(@scheduled_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@scheduled_by, 'case.status', @case_st) = 0
      THROW 50336, 'Only an assigned IO (hearing.record) or in-scope SHO (case.status) can schedule a hearing.', 1;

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
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF NOT (dbo.fn_officer_can(@recorded_by, 'hearing.record') = 1 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@recorded_by, 'case.status', @case_st) = 0
      THROW 50343, 'Only an assigned IO (hearing.record) or in-scope SHO (case.status) can record a hearing outcome.', 1;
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
