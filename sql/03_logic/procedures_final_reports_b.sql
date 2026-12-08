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
    IF dbo.fn_is_supervisor(@prepared_by) = 0 AND dbo.fn_has_active_assignment(@prepared_by, @case_id) = 0
      THROW 50307, 'Only a supervisor or an officer assigned to the case can prepare a final report.', 1;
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
    IF dbo.fn_is_supervisor(@checked_by) = 0
       OR NOT EXISTS (SELECT 1 FROM officers o JOIN ranks r ON r.rank_id = o.rank_id
                      WHERE o.officer_id = @checked_by AND o.duty_status = 'Active'
                        AND r.rank_level >= (SELECT rank_level FROM ranks WHERE rank_id = 5))
      THROW 50312, 'A final report must be checked by an Active supervisor of rank Inspector or above.', 1;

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
    IF dbo.fn_is_supervisor(@recorded_by) = 0
      THROW 50317, 'Only a supervisor can record the magistrate''s decision.', 1;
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
