-- procedures_prosecution_b.sql (Public Prosecutor Scrutiny & Judicial Disposition Procedures)
-- Implements Punjab Criminal Prosecution Service Act, 2006 (s.9 & s.10) and judicial case disposition separation.
-- Error code range: 50600 - 50649
SET QUOTED_IDENTIFIER ON;
GO

-- 1. sp_submit_to_prosecution: Investigation Wing submits an approved s.173 report to the Public Prosecutor
CREATE OR ALTER PROCEDURE dbo.sp_submit_to_prosecution
  @report_id     INT,
  @prosecutor_id INT,
  @submitted_by  INT,
  @review_id     INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @review_id = NULL;

  BEGIN TRY
    IF dbo.fn_officer_can(@submitted_by, 'prosecution.submit') = 0
      THROW 50603, 'Permission denied: only an Active Investigation Wing officer (In-Charge Investigation, DSP Investigation, SP Investigation, or DIG Investigation) with prosecution.submit permission can submit a report to the Public Prosecutor.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.prosecutors WHERE prosecutor_id = @prosecutor_id AND is_active = 1)
      THROW 50604, 'The selected Public Prosecutor does not exist or is inactive.', 1;

    BEGIN TRANSACTION;
      DECLARE @case_id INT, @approved_at DATETIME2(0), @pros_status VARCHAR(30), @mag_dec VARCHAR(10), @is_curr BIT;
      SELECT @case_id = case_id,
             @approved_at = approved_at,
             @pros_status = prosecution_status,
             @mag_dec = magistrate_decision,
             @is_curr = is_current
      FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK)
      WHERE report_id = @report_id;

      IF @case_id IS NULL
        THROW 50310, 'The final report does not exist.', 1;
      IF @is_curr = 0
        THROW 50603, 'Historical superseded reports cannot be submitted to prosecution.', 1;
      IF dbo.fn_officer_can_in_station(@submitted_by, 'prosecution.submit', dbo.fn_case_station_id(@case_id)) = 0
        THROW 50361, 'Scope denied: cannot submit a report outside your investigation jurisdiction.', 1;
      IF @approved_at IS NULL
        THROW 50603, 'The final report must receive SP Investigation or DIG Investigation approval before submission to the Public Prosecutor.', 1;
      IF @pros_status IN ('Under Scrutiny', 'Accepted for Filing', 'Filed in Court')
        THROW 50603, 'This final report has already been submitted to the Public Prosecutor.', 1;
      IF @pros_status = 'Returned for Correction'
        THROW 50603, 'This report was returned by the Public Prosecutor for correction. Use sp_resubmit_to_prosecution with a correction note.', 1;
      IF @mag_dec <> 'Pending'
        THROW 50316, 'A judicial decision is already recorded for this report.', 1;

      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
      DECLARE @submit_ts DATETIME2(0) = CASE WHEN @now < @approved_at THEN @approved_at ELSE @now END;
      DECLARE @next_cycle INT = ISNULL((SELECT MAX(cycle_no) FROM dbo.prosecution_reviews WHERE report_id = @report_id), 0) + 1;

      INSERT INTO dbo.prosecution_reviews (report_id, case_id, cycle_no, prosecutor_id, submitted_by, submitted_at, status)
      VALUES (@report_id, @case_id, @next_cycle, @prosecutor_id, @submitted_by, @submit_ts, 'Under Scrutiny');
      SET @review_id = SCOPE_IDENTITY();

      UPDATE dbo.final_reports
      SET prosecutor_id = @prosecutor_id,
          submitted_to_prosecution_at = @submit_ts,
          prosecution_status = 'Under Scrutiny'
      WHERE report_id = @report_id;

      DECLARE @old_st INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @submitted_by);
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @uid;

      IF @old_st <> 5
        UPDATE dbo.cases SET status_id = 20 WHERE case_id = @case_id;

      DECLARE @pros_name VARCHAR(120) = (SELECT full_name FROM dbo.prosecutors WHERE prosecutor_id = @prosecutor_id);
      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @submitted_by, @old_st, CASE WHEN @old_st <> 5 THEN 20 ELSE NULL END,
              CONCAT('Approved s.173 report #', @report_id, ' submitted to ', @pros_name, ' for 3-day statutory scrutiny under PCPSA 2006 s.9 (Cycle #', @next_cycle, ').'));

      EXEC dbo.sp_write_audit @uid, 'SUBMIT_TO_PROSECUTION', 'prosecution_reviews', @review_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 2. sp_prosecutor_review_report: Public Prosecutor scrutinizes report -> Returned for Correction OR Accepted for Filing
CREATE OR ALTER PROCEDURE dbo.sp_prosecutor_review_report
  @review_id             INT,
  @decision              VARCHAR(30),       -- 'Returned for Correction' or 'Accepted for Filing'
  @reviewed_by_officer_id INT,
  @deficiencies_note     VARCHAR(1000) = NULL,
  @review_remarks        VARCHAR(1000) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Returned for Correction', 'Accepted for Filing')
      THROW 50604, 'Prosecutor scrutiny decision must be Returned for Correction or Accepted for Filing.', 1;

    IF dbo.fn_officer_can(@reviewed_by_officer_id, 'prosecution.review') = 0
      THROW 50604, 'Permission denied: only an Active Public Prosecutor (ADPP/DDPP/DPP) with prosecution.review permission can scrutinize police reports.', 1;

    DECLARE @pros_id INT, @pros_name VARCHAR(120);
    SELECT TOP 1 @pros_id = prosecutor_id, @pros_name = full_name
    FROM dbo.prosecutors
    WHERE officer_id = @reviewed_by_officer_id AND is_active = 1;

    IF @pros_id IS NULL
      THROW 50604, 'No active Public Prosecutor profile is linked to this officer account.', 1;

    DECLARE @clean_def VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@deficiencies_note)), '');
    DECLARE @clean_rem VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@review_remarks)), '');

    IF @decision = 'Returned for Correction' AND (@clean_def IS NULL OR LEN(@clean_def) < 5)
      THROW 50604, 'Written deficiencies (at least 5 characters) are required when returning a police report for correction under PCPSA 2006 s.9(5).', 1;

    BEGIN TRANSACTION;
      DECLARE @report_id INT, @case_id INT, @cur_status VARCHAR(30), @sub_by INT, @sub_at DATETIME2(0), @cycle_no INT;
      SELECT @report_id = report_id,
             @case_id = case_id,
             @cur_status = status,
             @sub_by = submitted_by,
             @sub_at = submitted_at,
             @cycle_no = cycle_no
      FROM dbo.prosecution_reviews WITH (UPDLOCK, HOLDLOCK)
      WHERE review_id = @review_id;

      IF @report_id IS NULL
        THROW 50604, 'Prosecution review record does not exist.', 1;
      IF @cur_status <> 'Under Scrutiny'
        THROW 50604, 'This prosecution scrutiny cycle has already been completed.', 1;
      IF @reviewed_by_officer_id = @sub_by
        THROW 50604, 'Separation of duties violation: the submitting officer cannot act as Public Prosecutor on the same report.', 1;

      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
      DECLARE @rev_ts DATETIME2(0) = CASE WHEN @now < @sub_at THEN @sub_at ELSE @now END;

      UPDATE dbo.prosecution_reviews
      SET status = @decision,
          prosecutor_id = @pros_id,
          reviewed_at = @rev_ts,
          deficiencies_note = CASE WHEN @decision = 'Returned for Correction' THEN @clean_def ELSE deficiencies_note END,
          review_remarks = COALESCE(@clean_rem, review_remarks)
      WHERE review_id = @review_id;

      UPDATE dbo.final_reports
      SET prosecutor_id = @pros_id,
          prosecution_status = @decision,
          prosecution_reviewed_at = @rev_ts
      WHERE report_id = @report_id;

      DECLARE @old_st INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @reviewed_by_officer_id);
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @uid;

      IF @decision = 'Returned for Correction' AND @old_st <> 5
        UPDATE dbo.cases SET status_id = 21 WHERE case_id = @case_id;

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @reviewed_by_officer_id,
              CASE WHEN @decision = 'Returned for Correction' AND @old_st <> 5 THEN @old_st ELSE NULL END,
              CASE WHEN @decision = 'Returned for Correction' AND @old_st <> 5 THEN 21 ELSE NULL END,
              CASE WHEN @decision = 'Returned for Correction'
                   THEN CONCAT('Public Prosecutor (', @pros_name, ') RETURNED report #', @report_id, ' (Cycle #', @cycle_no, ') for correction: ', LEFT(@clean_def, 350))
                   ELSE CONCAT('Public Prosecutor (', @pros_name, ') ACCEPTED report #', @report_id, ' (Cycle #', @cycle_no, ') for filing in competent court. ', ISNULL(LEFT(@clean_rem, 250), ''))
              END);

      DECLARE @aud_action VARCHAR(40) = CASE WHEN @decision = 'Returned for Correction' THEN 'PROSECUTION_RETURN' ELSE 'PROSECUTION_ACCEPT' END;
      EXEC dbo.sp_write_audit @uid, @aud_action, 'prosecution_reviews', @review_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 3. sp_resubmit_to_prosecution: Resubmits a returned report with written correction notes (creates new scrutiny cycle)
CREATE OR ALTER PROCEDURE dbo.sp_resubmit_to_prosecution
  @report_id       INT,
  @submitted_by    INT,
  @correction_note VARCHAR(1000),
  @prosecutor_id   INT = NULL,
  @review_id       INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @review_id = NULL;

  BEGIN TRY
    DECLARE @clean_corr VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@correction_note)), '');
    IF @clean_corr IS NULL OR LEN(@clean_corr) < 5
      THROW 50603, 'A written correction note (at least 5 characters) explaining how prosecutor defects were addressed is required.', 1;

    BEGIN TRANSACTION;
      DECLARE @case_id INT, @pros_status VARCHAR(30), @prev_pros INT, @approved_at DATETIME2(0);
      SELECT @case_id = case_id,
             @pros_status = prosecution_status,
             @prev_pros = prosecutor_id,
             @approved_at = approved_at
      FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK)
      WHERE report_id = @report_id;

      IF @case_id IS NULL
        THROW 50310, 'The final report does not exist.', 1;

      DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
      IF dbo.fn_officer_can_in_station(@submitted_by, 'prosecution.submit', @case_st) = 0
         AND NOT (dbo.fn_officer_can(@submitted_by, 'finalreport.prepare') = 1 AND dbo.fn_has_active_assignment(@submitted_by, @case_id) = 1)
        THROW 50603, 'Permission denied: only the assigned IO or an in-scope Investigation Wing command officer can resubmit a returned report.', 1;

      IF @pros_status <> 'Returned for Correction'
        THROW 50603, 'Only a report currently Returned for Correction by the Public Prosecutor can be resubmitted.', 1;

      DECLARE @target_pros INT = COALESCE(@prosecutor_id, @prev_pros);
      IF @target_pros IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.prosecutors WHERE prosecutor_id = @target_pros AND is_active = 1)
        THROW 50604, 'An active Public Prosecutor must be specified for resubmission.', 1;

      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
      DECLARE @next_cycle INT = ISNULL((SELECT MAX(cycle_no) FROM dbo.prosecution_reviews WHERE report_id = @report_id), 0) + 1;

      INSERT INTO dbo.prosecution_reviews
        (report_id, case_id, cycle_no, prosecutor_id, submitted_by, submitted_at, status, correction_note)
      VALUES
        (@report_id, @case_id, @next_cycle, @target_pros, @submitted_by, @now, 'Under Scrutiny', @clean_corr);
      SET @review_id = SCOPE_IDENTITY();

      UPDATE dbo.final_reports
      SET prosecutor_id = @target_pros,
          submitted_to_prosecution_at = @now,
          prosecution_status = 'Under Scrutiny'
      WHERE report_id = @report_id;

      DECLARE @old_st INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @submitted_by);
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @uid;

      IF @old_st <> 5
        UPDATE dbo.cases SET status_id = 20 WHERE case_id = @case_id;

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @submitted_by, @old_st, CASE WHEN @old_st <> 5 THEN 20 ELSE NULL END,
              CONCAT('Report #', @report_id, ' resubmitted to Public Prosecutor (Cycle #', @next_cycle, ') after addressing deficiencies: ', LEFT(@clean_corr, 350)));

      EXEC dbo.sp_write_audit @uid, 'RESUBMIT_TO_PROSECUTION', 'prosecution_reviews', @review_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 4. sp_file_report_in_court: Public Prosecutor formally files an Accepted report in the competent court (PCPSA 2006 s.9(4))
CREATE OR ALTER PROCEDURE dbo.sp_file_report_in_court
  @report_id            INT,
  @filed_by_officer_id  INT,
  @court_id             INT,
  @court_filing_no      VARCHAR(60),
  @filing_note          VARCHAR(500) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF dbo.fn_officer_can(@filed_by_officer_id, 'prosecution.file_court') = 0
      THROW 50605, 'Permission denied: only an Active Public Prosecutor with prosecution.file_court permission can formally file a scrutinized report in court.', 1;

    DECLARE @pros_id INT, @pros_name VARCHAR(120);
    SELECT TOP 1 @pros_id = prosecutor_id, @pros_name = full_name
    FROM dbo.prosecutors
    WHERE officer_id = @filed_by_officer_id AND is_active = 1;
    IF @pros_id IS NULL
      THROW 50605, 'No active Public Prosecutor profile is linked to this account.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;

    DECLARE @clean_fno VARCHAR(60) = NULLIF(LTRIM(RTRIM(@court_filing_no)), '');
    IF @clean_fno IS NULL OR LEN(@clean_fno) < 3
      THROW 50605, 'A court filing / institution number is required when filing a report in court.', 1;

    BEGIN TRANSACTION;
      DECLARE @case_id INT, @pros_status VARCHAR(30), @report_type VARCHAR(50), @approved_at DATETIME2(0), @rev_at DATETIME2(0);
      SELECT @case_id = case_id,
             @pros_status = prosecution_status,
             @report_type = report_type,
             @approved_at = approved_at,
             @rev_at = prosecution_reviewed_at
      FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK)
      WHERE report_id = @report_id;

      IF @case_id IS NULL
        THROW 50310, 'The final report does not exist.', 1;
      IF @approved_at IS NULL
        THROW 50605, 'Internal SP/DIG Investigation approval is required prior to court filing.', 1;
      IF @pros_status <> 'Accepted for Filing'
        THROW 50605, 'Only a report Accepted for Filing by the Public Prosecutor can be filed in court.', 1;

      DECLARE @rev_id INT = (
        SELECT TOP 1 review_id FROM dbo.prosecution_reviews WITH (UPDLOCK, HOLDLOCK)
        WHERE report_id = @report_id AND status = 'Accepted for Filing'
        ORDER BY cycle_no DESC
      );
      IF @rev_id IS NULL
        THROW 50605, 'No accepted prosecution scrutiny record was found for this report.', 1;

      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
      DECLARE @file_ts DATETIME2(0) = CASE WHEN @rev_at IS NOT NULL AND @now < @rev_at THEN @rev_at ELSE @now END;

      UPDATE dbo.prosecution_reviews
      SET status = 'Filed in Court',
          court_id = @court_id,
          court_filing_no = @clean_fno,
          filed_in_court_at = @file_ts,
          filed_by_prosecutor_id = @pros_id,
          review_remarks = COALESCE(NULLIF(LTRIM(RTRIM(@filing_note)), ''), review_remarks)
      WHERE review_id = @rev_id;

      UPDATE dbo.final_reports
      SET prosecution_status = 'Filed in Court',
          court_submitted_at = @file_ts,
          court_filing_no = @clean_fno,
          court_id = @court_id
      WHERE report_id = @report_id;

      DECLARE @old_st INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
      DECLARE @target_st INT = CASE
        WHEN @report_type = 'Challan' THEN 22
        WHEN @report_type = 'Untraced' THEN 18
        WHEN @report_type IN ('Cancellation', 'Cancellation Recommended') THEN 19
        ELSE 14
      END;

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @filed_by_officer_id);
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @uid;

      IF @old_st <> 5
        UPDATE dbo.cases SET status_id = @target_st, judicial_court_id = COALESCE(judicial_court_id, @court_id) WHERE case_id = @case_id;

      DECLARE @court_name VARCHAR(120) = (SELECT court_name FROM dbo.courts WHERE court_id = @court_id);
      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @filed_by_officer_id,
              CASE WHEN @old_st <> 5 THEN @old_st ELSE NULL END,
              CASE WHEN @old_st <> 5 THEN @target_st ELSE NULL END,
              CONCAT('Public Prosecutor (', @pros_name, ') filed ', @report_type, ' report #', @report_id, ' in ', @court_name, ' (Filing No: ', @clean_fno, ').'));

      EXEC dbo.sp_write_audit @uid, 'FILE_REPORT_IN_COURT', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 5. sp_record_judicial_disposition: Records certified court trial / disposal outcomes separately from police statuses
CREATE OR ALTER PROCEDURE dbo.sp_record_judicial_disposition
  @case_id            INT,
  @disposition_status VARCHAR(40), -- 'Under Trial', 'Cancelled by Magistrate', 'Acquitted', 'Convicted', 'Disposed by Court'
  @recorded_by        INT,
  @court_id           INT,
  @court_case_no      VARCHAR(60),
  @judgment_date      DATE = NULL,
  @judgment_summary   VARCHAR(1000),
  @participant_id     INT = NULL,
  @suspect_outcome    VARCHAR(35) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @disposition_status IS NULL OR @disposition_status NOT IN (
         'Under Trial', 'Cancelled by Magistrate', 'Acquitted', 'Convicted', 'Disposed by Court')
      THROW 50621, 'Judicial disposition must be Under Trial, Cancelled by Magistrate, Acquitted, Convicted, or Disposed by Court.', 1;

    IF dbo.fn_officer_can(@recorded_by, 'case.judicial_dispose') = 0
      THROW 50621, 'Permission denied: only an Active Public Prosecutor or authorized Investigation/Station command officer with case.judicial_dispose permission can record a certified judicial disposition.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;

    DECLARE @clean_cno VARCHAR(60) = NULLIF(LTRIM(RTRIM(@court_case_no)), '');
    DECLARE @clean_sum VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@judgment_summary)), '');
    IF @clean_cno IS NULL OR LEN(@clean_cno) < 3
      THROW 50621, 'A certified court case / order number is required to record a judicial disposition.', 1;
    IF @clean_sum IS NULL OR LEN(@clean_sum) < 5
      THROW 50621, 'A summary of the judicial order or judgment is required.', 1;

    SET @judgment_date = ISNULL(@judgment_date, CAST(SYSDATETIME() AS DATE));
    IF @judgment_date > CAST(SYSDATETIME() AS DATE)
      THROW 50621, 'Judgment or court order date cannot be in the future.', 1;

    BEGIN TRANSACTION;
      DECLARE @old_st INT;
      SELECT @old_st = status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id;
      IF @old_st IS NULL
        THROW 50183, 'Case does not exist.', 1;

      DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
      IF dbo.fn_officer_can_in_station(@recorded_by, 'case.judicial_dispose', @case_st) = 0
        THROW 50361, 'Scope denied: cannot record a judicial disposition outside your jurisdiction.', 1;

      -- Must have a current final report filed in court (and Magistrate-accepted for terminal dispositions)
      DECLARE @rep_id INT, @rep_type VARCHAR(50), @court_sub DATETIME2(0), @mag_dec VARCHAR(10);
      SELECT TOP 1 @rep_id = report_id, @rep_type = report_type, @court_sub = court_submitted_at, @mag_dec = magistrate_decision
      FROM dbo.final_reports
      WHERE case_id = @case_id AND is_current = 1
      ORDER BY report_id DESC;

      IF @rep_id IS NULL OR @court_sub IS NULL
        THROW 50622, 'A judicial disposition can only be recorded after the s.173 final report has been scrutinized by the Public Prosecutor and formally filed in court.', 1;

      IF @disposition_status <> 'Under Trial' AND @mag_dec <> 'Accepted'
        THROW 50622, 'Terminal court dispositions (Cancelled by Magistrate, Acquitted, Convicted, Disposed by Court) require the Magistrate''s acceptance of the filed report to be recorded first.', 1;

      IF @disposition_status = 'Cancelled by Magistrate'
         AND @rep_type NOT IN ('Cancellation', 'Cancellation Recommended')
        THROW 50622, 'Cancelled by Magistrate requires a filed and accepted Cancellation report.', 1;

      DECLARE @new_st INT = (SELECT status_id FROM dbo.case_statuses WHERE status_name = @disposition_status);
      DECLARE @is_terminal BIT = CASE WHEN @disposition_status = 'Under Trial' THEN 0 ELSE 1 END;

      IF @is_terminal = 1
      BEGIN
        IF EXISTS (SELECT 1 FROM dbo.custody_records c JOIN dbo.case_participants p ON p.participant_id = c.participant_id
                   WHERE p.case_id = @case_id AND c.status = 'In Custody')
          THROW 50302, 'Terminal judicial disposition cannot be recorded while a suspect is still in police lock-up custody.', 1;
      END;

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @uid;

      UPDATE dbo.cases
      SET status_id         = @new_st,
          court_case_no     = @clean_cno,
          judicial_court_id = @court_id,
          judgment_date     = @judgment_date,
          judgment_summary  = @clean_sum,
          closed_at         = CASE WHEN @is_terminal = 1 THEN COALESCE(closed_at, SYSDATETIME()) ELSE closed_at END,
          closure_outcome   = CASE WHEN @is_terminal = 1 THEN @disposition_status ELSE closure_outcome END
      WHERE case_id = @case_id;

      IF @is_terminal = 1
        UPDATE dbo.case_assignments
        SET end_date = CASE WHEN start_date > CAST(SYSDATETIME() AS DATE) THEN start_date ELSE CAST(SYSDATETIME() AS DATE) END
        WHERE case_id = @case_id AND end_date IS NULL;

      -- Update individual suspect judicial outcome if specified (or default Pending Trial on Under Trial)
      IF @participant_id IS NOT NULL
      BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.case_participants WHERE participant_id = @participant_id AND case_id = @case_id AND role_in_case = 'Suspect')
          THROW 50621, 'The specified participant is not a suspect on this case.', 1;

        DECLARE @eff_out VARCHAR(35) = COALESCE(@suspect_outcome,
          CASE @disposition_status
            WHEN 'Under Trial'             THEN 'Pending Trial'
            WHEN 'Cancelled by Magistrate' THEN 'Discharged'
            WHEN 'Acquitted'               THEN 'Acquitted'
            WHEN 'Convicted'               THEN 'Convicted'
            ELSE 'Proceedings Dropped'
          END);

        UPDATE dbo.suspect_details
        SET judicial_outcome    = @eff_out,
            judicial_order_no   = @clean_cno,
            judicial_decided_on = @judgment_date,
            suspect_status      = CASE
              WHEN @eff_out IN ('Acquitted', 'Discharged', 'Proceedings Dropped') THEN 'Cleared'
              WHEN @eff_out IN ('Convicted', 'Pending Trial') THEN 'Charged'
              ELSE suspect_status END
        WHERE participant_id = @participant_id;
      END
      ELSE IF @disposition_status = 'Under Trial'
      BEGIN
        UPDATE sd
        SET sd.judicial_outcome = COALESCE(sd.judicial_outcome, 'Pending Trial'),
            sd.judicial_order_no = COALESCE(sd.judicial_order_no, @clean_cno)
        FROM dbo.suspect_details sd
        JOIN dbo.case_participants cp ON cp.participant_id = sd.participant_id
        WHERE cp.case_id = @case_id;
      END;

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @recorded_by, @old_st, @new_st,
              CONCAT('Certified court outcome recorded (', @disposition_status, ', Court Case No: ', @clean_cno, '): ', LEFT(@clean_sum, 350)));

      EXEC dbo.sp_write_audit @uid, 'JUDICIAL_DISPOSITION', 'cases', @case_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
