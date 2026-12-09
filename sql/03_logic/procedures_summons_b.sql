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
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF NOT (dbo.fn_officer_can(@issued_by, 'summons.issue') = 1 AND dbo.fn_has_active_assignment(@issued_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@issued_by, 'summons.approve', @case_st) = 0
      THROW 50230, 'Only an in-scope SHO (summons.approve) or an officer assigned to the case (summons.issue) can issue a summons.', 1;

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
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF NOT (dbo.fn_officer_can(@recorded_by, 'summons.issue') = 1 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@recorded_by, 'summons.approve', @case_st) = 0
      THROW 50241, 'Only an in-scope SHO (summons.approve) or an officer assigned to the case (summons.issue) can record the outcome.', 1;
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
