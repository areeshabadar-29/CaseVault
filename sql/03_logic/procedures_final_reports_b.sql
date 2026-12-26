-- procedures_final_reports_b.sql  (Phase 6, Phase 10, Phase 1 Permissions & Final Pakistan Compliance)
-- Strict 7-stage s.173 CrPC + PCPSA 2006 pipeline (no stage can be skipped):
--   1. sp_prepare_final_report       (Assigned IO prepares Complete / Interim / Supplementary report)
--   2. sp_forward_final_report       (In-Charge Investigation forwards to DSP Investigation)
--   3. sp_check_final_report         (DSP Investigation / SP Investigation reviews — MUST require forwarded_at!)
--   4. sp_approve_final_report       (SP Investigation / DIG Investigation approves — MUST require checked_at!)
--   5. sp_submit_to_prosecution + sp_prosecutor_review_report (Public Prosecutor scrutiny — PCPSA 2006 s.9)
--   6. sp_file_report_in_court       (Public Prosecutor formally files accepted report in competent court)
--   7. sp_record_magistrate_decision (Records judicial order — MUST require approved_at AND court_submitted_at!)
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_prepare_final_report
  @case_id      INT,
  @report_type  VARCHAR(50),                 -- Challan, Cancellation, Cancellation Recommended, Untraced, Insufficient Evidence, Insufficient Evidence Against a Suspect
  @prepared_by  INT,
  @summary      VARCHAR(1000),
  @report_id    INT = NULL OUTPUT,
  @report_stage VARCHAR(20) = 'Complete'     -- Complete, Interim, Supplementary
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
    SET @report_stage = ISNULL(NULLIF(LTRIM(RTRIM(@report_stage)), ''), 'Complete');
    IF @report_stage NOT IN ('Complete', 'Interim', 'Supplementary')
      THROW 50303, 'Report stage must be Complete, Interim, or Supplementary.', 1;
    IF @summary IS NULL OR LEN(LTRIM(RTRIM(@summary))) = 0
      THROW 50304, 'A summary of the findings is required.', 1;

    BEGIN TRANSACTION;
    DECLARE @status INT;
    SELECT @status = status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id;
    IF @status IS NULL
      THROW 50305, 'The case does not exist.', 1;
    IF @status NOT IN (3, 4, 6, 11, 12, 13, 14, 17, 18, 19, 21, 22, 23)
      THROW 50306, 'A final report can only be prepared while the case is in active investigation, On Hold, Reopened, Returned by Prosecutor, or filing a Supplementary report.', 1;
    IF dbo.fn_officer_can(@prepared_by, 'finalreport.prepare') = 0
       OR dbo.fn_has_active_assignment(@prepared_by, @case_id) = 0
      THROW 50307, 'Only an Active Investigation Officer assigned to this case (with finalreport.prepare permission) can prepare a final report.', 1;

    -- Allow superseding an already filed Interim report with a Complete/Supplementary report (preserves history with is_current = 0!)
    DECLARE @existing_id INT = NULL, @existing_stage VARCHAR(20) = NULL, @existing_pros VARCHAR(30) = NULL;
    SELECT TOP 1 @existing_id = report_id, @existing_stage = report_stage, @existing_pros = prosecution_status
    FROM dbo.final_reports
    WHERE case_id = @case_id AND is_current = 1 AND magistrate_decision <> 'Rejected'
    ORDER BY report_id DESC;

    IF @existing_id IS NOT NULL
    BEGIN
      IF (@existing_stage = 'Interim' AND @report_stage IN ('Complete', 'Supplementary') AND @existing_pros = 'Filed in Court')
         OR (@report_stage = 'Supplementary' AND @existing_pros = 'Filed in Court')
      BEGIN
        UPDATE dbo.final_reports SET is_current = 0 WHERE report_id = @existing_id;
      END
      ELSE
        THROW 50308, 'This case already has an active final report. Complete its pipeline or wait for its decision first.', 1;
    END;

    IF @report_type = 'Challan' AND NOT EXISTS (SELECT 1 FROM dbo.case_participants
                                                WHERE case_id = @case_id AND role_in_case = 'Suspect')
      THROW 50309, 'A challan needs at least one suspect on the case.', 1;

    INSERT INTO dbo.final_reports (case_id, report_type, report_stage, prepared_by, summary)
    VALUES (@case_id, @report_type, @report_stage, @prepared_by, LTRIM(RTRIM(@summary)));
    SET @report_id = SCOPE_IDENTITY();

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @prepared_by, NULL, NULL,
            CONCAT(@report_stage, ' s.173 report (', @report_type, ') prepared by IO for In-Charge Investigation forwarding.'));

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @prepared_by);
    EXEC dbo.sp_write_audit @user_id, 'PREPARE_FINAL_REPORT', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_check_final_report: an Active DSP Investigation / SP Investigation (or DIG Investigation) reviews AFTER In-Charge Investigation forwards it.
CREATE OR ALTER PROCEDURE dbo.sp_check_final_report
  @report_id  INT,
  @checked_by INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @case_id INT, @prep_by INT, @fwd_by INT, @fwd_at DATETIME2(0), @prepared_at DATETIME2(0), @checked_at DATETIME2(0);
    SELECT @case_id = case_id, @prep_by = prepared_by, @fwd_by = forwarded_by, @fwd_at = forwarded_at,
           @prepared_at = prepared_at, @checked_at = checked_at
    FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    IF @fwd_at IS NULL
      THROW 50602, 'Workflow bypass blocked: the final report must be forwarded by In-Charge Investigation before DSP/SP Investigation review.', 1;
    IF @checked_at IS NOT NULL THROW 50311, 'This final report has already been reviewed.', 1;
    IF @checked_by = @prep_by
      THROW 50313, 'The report must be reviewed by a different officer than the one who prepared it.', 1;
    IF @fwd_by IS NOT NULL AND @checked_by = @fwd_by
      THROW 50359, 'The DSP Investigation / SP Investigation reviewing a final report must be a different officer than the In-Charge Investigation who forwarded it.', 1;
    IF dbo.fn_officer_can(@checked_by, 'finalreport.review') = 0
      THROW 50312, 'A final report must be reviewed by an Active DSP Investigation / SP Investigation (or DIG Investigation) with finalreport.review permission.', 1;
    IF dbo.fn_officer_can_in_station(@checked_by, 'finalreport.review', dbo.fn_case_station_id(@case_id)) = 0
      THROW 50361, 'Scope denied: DSP Investigation / SP Investigation can only review final reports within their own jurisdiction.', 1;

    DECLARE @now DATETIME2(0) = SYSDATETIME();
    DECLARE @min_ts DATETIME2(0) = CASE WHEN @fwd_at > @prepared_at THEN @fwd_at ELSE @prepared_at END;
    UPDATE dbo.final_reports
    SET checked_by = @checked_by,
        checked_at = CASE WHEN @now < @min_ts THEN @min_ts ELSE @now END
    WHERE report_id = @report_id;

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @checked_by, NULL, NULL, 'Final report reviewed by DSP Investigation / SP Investigation; ready for SP/DIG Investigation final approval.');

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @checked_by);
    EXEC dbo.sp_write_audit @user_id, 'CHECK_FINAL_REPORT', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_record_magistrate_decision: record what the Magistrate decided (system never decides).
-- Strictly requires full police approval AND Public Prosecutor scrutiny + formal court filing first!
CREATE OR ALTER PROCEDURE dbo.sp_record_magistrate_decision
  @report_id         INT,
  @decision          VARCHAR(10),                 -- Accepted or Rejected
  @recorded_by       INT,
  @decided_on        DATE = NULL,                 -- default: today
  @note              VARCHAR(300) = NULL,
  @court_id          INT = NULL,                  -- defaults to filing court_id if already set
  @judicial_order_no VARCHAR(80) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Accepted', 'Rejected')
      THROW 50314, 'The decision must be Accepted or Rejected.', 1;
    IF @court_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;
    IF dbo.fn_officer_can(@recorded_by, 'finalreport.forward') = 0
       AND dbo.fn_officer_can(@recorded_by, 'finalreport.review') = 0
       AND dbo.fn_officer_can(@recorded_by, 'finalreport.approve') = 0
       AND dbo.fn_officer_can(@recorded_by, 'prosecution.file_court') = 0
      THROW 50317, 'Only an Active Public Prosecutor, In-Charge Investigation, DSP Investigation, SP Investigation, or DIG Investigation can record the Magistrate''s decision.', 1;
    SET @decided_on = ISNULL(@decided_on, CAST(SYSDATETIME() AS DATE));

    BEGIN TRANSACTION;
    DECLARE @case_id INT, @checked_at DATETIME2(0), @approved_at DATETIME2(0),
            @court_sub DATETIME2(0), @pros_status VARCHAR(30), @existing_court INT, @current VARCHAR(10);
    SELECT @case_id = case_id,
           @checked_at = checked_at,
           @approved_at = approved_at,
           @court_sub = court_submitted_at,
           @pros_status = prosecution_status,
           @existing_court = court_id,
           @current = magistrate_decision
    FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    DECLARE @mag_st INT = dbo.fn_case_station_id(@case_id);
    IF dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.forward', @mag_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.review', @mag_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.approve', @mag_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'prosecution.file_court', @mag_st) = 0
      THROW 50361, 'Scope denied: cannot record a Magistrate decision outside your jurisdiction.', 1;

    IF @checked_at IS NULL
      THROW 50315, 'The final report must be reviewed by DSP Investigation / SP Investigation first.', 1;
    IF @approved_at IS NULL
      THROW 50606, 'Workflow bypass blocked: SP Investigation / DIG Investigation final approval is required before recording a Magistrate decision.', 1;
    IF @court_sub IS NULL OR @pros_status <> 'Filed in Court'
      THROW 50606, 'Workflow bypass blocked: the report must be scrutinized by the Public Prosecutor and formally filed in court before recording a Magistrate decision.', 1;
    IF @current <> 'Pending'
      THROW 50316, 'The Magistrate''s decision is already recorded.', 1;

    -- Mandatory certified court order reference & competent court consistency (Section 2.2)
    DECLARE @clean_ord VARCHAR(80) = NULLIF(LTRIM(RTRIM(@judicial_order_no)), '');
    IF @clean_ord IS NULL OR LEN(@clean_ord) < 3
      THROW 50621, 'A valid non-empty judicial_order_no (at least 3 characters) is mandatory when recording a Magistrate decision.', 1;

    DECLARE @eff_court INT = COALESCE(@court_id, @existing_court);
    IF @eff_court IS NULL
      THROW 50330, 'A competent court must be identified when recording a Magistrate decision.', 1;
    IF @existing_court IS NOT NULL AND @court_id IS NOT NULL AND @court_id <> @existing_court
      THROW 50623, 'Court mismatch: the Magistrate decision court must match the competent court where the report was filed.', 1;

    IF @decided_on < CAST(@court_sub AS DATE) OR @decided_on > CAST(SYSDATETIME() AS DATE)
      THROW 50318, 'The decision date cannot be before court filing or in the future.', 1;

    UPDATE dbo.final_reports
    SET magistrate_decision = @decision,
        decided_on = @decided_on,
        decision_note = @note,
        court_id = @eff_court,
        judicial_order_no = @clean_ord
    WHERE report_id = @report_id;

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @recorded_by, NULL, NULL,
            CASE WHEN @decision = 'Accepted'
                 THEN CONCAT('Certified Magistrate order recorded: Final report #', @report_id, ' ACCEPTED (Order Ref: ', @clean_ord, ').')
                 ELSE CONCAT('Certified Magistrate order recorded: Final report #', @report_id, ' REJECTED — further investigation ordered (Order Ref: ', @clean_ord, ').')
            END);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'MAGISTRATE_DECISION', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
