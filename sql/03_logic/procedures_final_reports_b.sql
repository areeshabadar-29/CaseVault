-- procedures_final_reports_b.sql  (Phase 6, Phase 10 & Phase 1 Permissions)
-- sp_prepare_final_report: the Investigation Officer writes the s.173 conclusion of the case.
-- sp_forward_final_report (in procedures_pakistan_b.sql): In-Charge Investigation forwards it to DSP Investigation.
-- sp_check_final_report: DSP Investigation / SP Investigation (a different officer) reviews it.
-- sp_record_magistrate_decision: records what the Magistrate decided (system never decides).
CREATE OR ALTER PROCEDURE dbo.sp_prepare_final_report
  @case_id     INT,
  @report_type VARCHAR(50),                 -- Challan, Cancellation, Cancellation Recommended, Untraced, Insufficient Evidence, Insufficient Evidence Against a Suspect
  @prepared_by INT,
  @summary     VARCHAR(1000),
  @report_id   INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @report_id = NULL;
  BEGIN TRY
    IF @report_type IS NULL OR @report_type NOT IN (
         'Challan', 'Cancellation', 'Cancellation Recommended', 'Untraced',
         'Insufficient Evidence', 'Insufficient Evidence Against a Suspect')
      THROW 50303, 'Report type must be Challan, Cancellation, Cancellation Recommended, Untraced, Insufficient Evidence or Insufficient Evidence Against a Suspect.', 1;
    IF @summary IS NULL OR LEN(LTRIM(RTRIM(@summary))) = 0
      THROW 50304, 'A summary of the findings is required.', 1;

    BEGIN TRANSACTION;
    DECLARE @status INT;
    SELECT @status = status_id FROM cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id;
    IF @status IS NULL
      THROW 50305, 'The case does not exist.', 1;
    IF @status NOT IN (3, 4, 6, 11, 12, 13, 14, 15, 16, 17, 18, 19)
      THROW 50306, 'A final report can only be prepared while the case is Under Investigation, On Hold or Reopened (or in active investigation progress).', 1;
    IF dbo.fn_officer_can(@prepared_by, 'finalreport.prepare') = 0
       OR dbo.fn_has_active_assignment(@prepared_by, @case_id) = 0
      THROW 50307, 'Only an Active Investigation Officer assigned to this case (with finalreport.prepare permission) can prepare a final report.', 1;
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
    VALUES (@case_id, @prepared_by, NULL, NULL, CONCAT('Final report (', @report_type, ') prepared by IO for In-Charge Investigation forwarding and DSP Investigation review.'));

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

-- sp_check_final_report: an Active DSP Investigation / SP Investigation (or DIG Investigation, a different officer) reviews the final report.
CREATE OR ALTER PROCEDURE dbo.sp_check_final_report
  @report_id  INT,
  @checked_by INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @case_id INT, @prep_by INT, @fwd_by INT, @prepared_at DATETIME2(0), @checked_at DATETIME2(0);
    SELECT @case_id = case_id, @prep_by = prepared_by, @fwd_by = forwarded_by,
           @prepared_at = prepared_at, @checked_at = checked_at
    FROM final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    IF @checked_at IS NOT NULL THROW 50311, 'This final report has already been checked.', 1;
    IF @checked_by = @prep_by
      THROW 50313, 'The report must be reviewed by a different officer than the one who prepared it.', 1;
    IF @fwd_by IS NOT NULL AND @checked_by = @fwd_by
      THROW 50359, 'The DSP Investigation / SP Investigation reviewing a final report must be a different officer than the In-Charge Investigation who forwarded it.', 1;
    IF dbo.fn_officer_can(@checked_by, 'finalreport.review') = 0
      THROW 50312, 'A final report must be reviewed by an Active DSP Investigation / SP Investigation (or DIG Investigation) with finalreport.review permission.', 1;
    IF dbo.fn_officer_can_in_station(@checked_by, 'finalreport.review', dbo.fn_case_station_id(@case_id)) = 0
      THROW 50361, 'Scope denied: DSP Investigation / SP Investigation can only review final reports within their own jurisdiction.', 1;

    DECLARE @now DATETIME2(0) = SYSDATETIME();
    UPDATE final_reports
    SET checked_by = @checked_by,
        checked_at = CASE WHEN @now < @prepared_at THEN @prepared_at ELSE @now END
    WHERE report_id = @report_id;

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @checked_by, NULL, NULL, 'Final report reviewed by DSP Investigation / SP Investigation.');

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

-- sp_record_magistrate_decision: record what the Magistrate decided (never decided by the application).
CREATE OR ALTER PROCEDURE dbo.sp_record_magistrate_decision
  @report_id   INT,
  @decision    VARCHAR(10),                 -- Accepted or Rejected
  @recorded_by INT,
  @decided_on  DATE = NULL,                 -- default: today
  @note        VARCHAR(300) = NULL,
  @court_id    INT = NULL                   -- the Magistrate's court (optional)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Accepted', 'Rejected')
      THROW 50314, 'The decision must be Accepted or Rejected.', 1;
    IF @court_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;
    IF dbo.fn_officer_can(@recorded_by, 'finalreport.forward') = 0
       AND dbo.fn_officer_can(@recorded_by, 'finalreport.review') = 0
       AND dbo.fn_officer_can(@recorded_by, 'finalreport.approve') = 0
      THROW 50317, 'Only an Active In-Charge Investigation, DSP Investigation, SP Investigation, or DIG Investigation can record the Magistrate''s decision.', 1;
    SET @decided_on = ISNULL(@decided_on, CAST(SYSDATETIME() AS DATE));

    BEGIN TRANSACTION;
    DECLARE @case_id INT, @checked_at DATETIME2(0), @current VARCHAR(10);
    SELECT @case_id = case_id, @checked_at = checked_at, @current = magistrate_decision
    FROM final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    DECLARE @mag_st INT = dbo.fn_case_station_id(@case_id);
    IF dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.forward', @mag_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.review', @mag_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.approve', @mag_st) = 0
      THROW 50361, 'Scope denied: cannot record a Magistrate decision outside your station or sub-division.', 1;
    IF @checked_at IS NULL THROW 50315, 'The final report must be checked first.', 1;
    IF @current <> 'Pending' THROW 50316, 'The Magistrate''s decision is already recorded.', 1;
    IF @decided_on < CAST(@checked_at AS DATE) OR @decided_on > CAST(SYSDATETIME() AS DATE)
      THROW 50318, 'The decision date cannot be before the check or in the future.', 1;

    UPDATE final_reports
    SET magistrate_decision = @decision, decided_on = @decided_on, decision_note = @note, court_id = @court_id
    WHERE report_id = @report_id;

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @recorded_by, NULL, NULL,
            CASE WHEN @decision = 'Accepted' THEN 'The Magistrate accepted the final report.'
                 ELSE 'The Magistrate rejected the final report. The investigation continues.' END);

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
