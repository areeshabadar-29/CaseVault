-- procedures_prosecution_b.sql (Public Prosecutor Scrutiny, Reassignment & Multi-Suspect Judicial Dispositions)
-- Implements Punjab Criminal Prosecution Service Act, 2006 (s.9(4), s.9(5), s.9(6), s.10)
-- and strictly separates individual suspect judicial outcomes from whole-case disposal.
-- Error code range: 50600 - 50649
SET QUOTED_IDENTIFIER ON;
GO

-- 1. sp_submit_to_prosecution: Investigation Wing submits an approved s.173 report to an in-jurisdiction Public Prosecutor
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

    DECLARE @pros_name VARCHAR(120), @pros_dist INT, @pros_div INT;
    SELECT @pros_name = full_name, @pros_dist = district_id, @pros_div = division_id
    FROM dbo.prosecutors
    WHERE prosecutor_id = @prosecutor_id AND is_active = 1;

    IF @pros_name IS NULL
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

      DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
      IF dbo.fn_officer_can_in_station(@submitted_by, 'prosecution.submit', @case_st) = 0
        THROW 50361, 'Scope denied: cannot submit a report outside your investigation jurisdiction.', 1;

      -- Enforce Prosecutor district & division jurisdiction against the case's station
      DECLARE @case_dist INT, @case_div INT;
      SELECT @case_dist = sd.district_id, @case_div = sd.division_id
      FROM dbo.police_stations ps
      LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE ps.station_id = @case_st;

      IF (@case_dist IS NOT NULL AND @pros_dist <> @case_dist)
         OR (@pros_div IS NOT NULL AND @case_div IS NOT NULL AND @pros_div <> @case_div)
        THROW 50607, 'Scope denied: the selected Public Prosecutor does not have district/division jurisdiction over this case.', 1;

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

-- 2. sp_prosecutor_review_report: Assigned Public Prosecutor scrutinizes report -> Returned for Correction OR Accepted for Filing
-- Enforces assigned prosecutor ownership (no silent takeover!) and PCPSA 2006 s.9(6) interim-report delay scrutiny.
CREATE OR ALTER PROCEDURE dbo.sp_prosecutor_review_report
  @review_id                INT,
  @decision                 VARCHAR(30),       -- 'Returned for Correction' or 'Accepted for Filing'
  @reviewed_by_officer_id   INT,
  @deficiencies_note        VARCHAR(1000) = NULL,
  @review_remarks           VARCHAR(1000) = NULL,
  @interim_delay_assessment VARCHAR(45)   = NULL, -- PCPSA 2006 s.9(6): 'Compelling - Postpone Trial' | 'Not Compelling - Commence Trial'
  @interim_delay_reasons    VARCHAR(1000) = NULL,
  @court_trial_request      VARCHAR(300)  = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Returned for Correction', 'Accepted for Filing')
      THROW 50604, 'Prosecutor scrutiny decision must be Returned for Correction or Accepted for Filing.', 1;

    IF dbo.fn_officer_can(@reviewed_by_officer_id, 'prosecution.review') = 0
      THROW 50604, 'Permission denied: only an Active Public Prosecutor (ADPP/DDPP/DPP) with prosecution.review permission can scrutinize police reports.', 1;

    DECLARE @pros_id INT, @pros_name VARCHAR(120), @pros_dist INT, @pros_div INT;
    SELECT TOP 1 @pros_id = prosecutor_id, @pros_name = full_name, @pros_dist = district_id, @pros_div = division_id
    FROM dbo.prosecutors
    WHERE officer_id = @reviewed_by_officer_id AND is_active = 1;

    IF @pros_id IS NULL
      THROW 50604, 'No active Public Prosecutor profile is linked to this account.', 1;

    DECLARE @clean_def VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@deficiencies_note)), '');
    DECLARE @clean_rem VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@review_remarks)), '');
    DECLARE @clean_ida VARCHAR(45)   = NULLIF(LTRIM(RTRIM(@interim_delay_assessment)), '');
    DECLARE @clean_idr VARCHAR(1000) = NULLIF(LTRIM(RTRIM(@interim_delay_reasons)), '');
    DECLARE @clean_ctr VARCHAR(300)  = NULLIF(LTRIM(RTRIM(@court_trial_request)), '');

    IF @decision = 'Returned for Correction' AND (@clean_def IS NULL OR LEN(@clean_def) < 5)
      THROW 50604, 'Written deficiencies (at least 5 characters) are required when returning a police report for correction under PCPSA 2006 s.9(5).', 1;

    IF @clean_ida IS NOT NULL AND @clean_ida NOT IN ('Compelling - Postpone Trial', 'Not Compelling - Commence Trial')
      THROW 50604, 'PCPSA 2006 s.9(6) interim_delay_assessment must be Compelling - Postpone Trial or Not Compelling - Commence Trial.', 1;

    BEGIN TRANSACTION;
      DECLARE @report_id INT, @case_id INT, @cur_status VARCHAR(30), @sub_by INT,
              @sub_at DATETIME2(0), @cycle_no INT, @assigned_pros_id INT;
      SELECT @report_id = report_id,
             @case_id = case_id,
             @cur_status = status,
             @sub_by = submitted_by,
             @sub_at = submitted_at,
             @cycle_no = cycle_no,
             @assigned_pros_id = prosecutor_id
      FROM dbo.prosecution_reviews WITH (UPDLOCK, HOLDLOCK)
      WHERE review_id = @review_id;

      IF @report_id IS NULL
        THROW 50604, 'Prosecution review record does not exist.', 1;
      IF @cur_status <> 'Under Scrutiny'
        THROW 50604, 'This prosecution scrutiny cycle has already been completed.', 1;
      IF @reviewed_by_officer_id = @sub_by
        THROW 50604, 'Separation of duties violation: the submitting officer cannot act as Public Prosecutor on the same report.', 1;

      -- Assigned prosecutor ownership guard: another prosecutor CANNOT silently hijack this review!
      IF @assigned_pros_id <> @pros_id
        THROW 50607, 'Assignment denied: this report is assigned to another Public Prosecutor. An authorized senior prosecutor (DDPP/DPP) must formally reassign it via sp_reassign_prosecutor first.', 1;

      -- Jurisdiction check
      DECLARE @case_st INT = dbo.fn_case_station_id(@case_id), @case_dist INT, @case_div INT;
      SELECT @case_dist = sd.district_id, @case_div = sd.division_id
      FROM dbo.police_stations ps
      LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE ps.station_id = @case_st;

      IF (@case_dist IS NOT NULL AND @pros_dist <> @case_dist)
         OR (@pros_div IS NOT NULL AND @case_div IS NOT NULL AND @pros_div <> @case_div)
        THROW 50607, 'Scope denied: this case is outside your Public Prosecutor district/division jurisdiction.', 1;

      DECLARE @rep_stage VARCHAR(20) = (SELECT report_stage FROM dbo.final_reports WHERE report_id = @report_id);

      -- PCPSA 2006 s.9(6): Interim police report scrutiny MUST evaluate whether reasons for delay are compelling
      IF @rep_stage = 'Interim' AND @decision = 'Accepted for Filing'
      BEGIN
        IF @clean_ida IS NULL
          THROW 50604, 'PCPSA 2006 s.9(6) requires evaluating reasons for investigation delay on an Interim report (set interim_delay_assessment to Compelling - Postpone Trial or Not Compelling - Commence Trial).', 1;
        IF @clean_idr IS NULL OR LEN(@clean_idr) < 5
          THROW 50604, 'PCPSA 2006 s.9(6) requires documenting the written assessment of delay reasons for an Interim report.', 1;
        IF @clean_ctr IS NULL
          SET @clean_ctr = CASE @clean_ida
            WHEN 'Compelling - Postpone Trial'     THEN 'Request Court to postpone trial pending completion of remaining investigation (PCPSA 2006 s.9(6)).'
            ELSE                                        'Reasons for delay not compelling; request Court to commence trial on available evidence (PCPSA 2006 s.9(6)).'
          END;
      END;

      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
      DECLARE @rev_ts DATETIME2(0) = CASE WHEN @now < @sub_at THEN @sub_at ELSE @now END;

      UPDATE dbo.prosecution_reviews
      SET status                   = @decision,
          reviewed_at              = @rev_ts,
          deficiencies_note        = CASE WHEN @decision = 'Returned for Correction' THEN @clean_def ELSE deficiencies_note END,
          review_remarks           = COALESCE(@clean_rem, review_remarks),
          interim_delay_assessment = COALESCE(@clean_ida, interim_delay_assessment),
          interim_delay_reasons    = COALESCE(@clean_idr, interim_delay_reasons),
          court_trial_request      = COALESCE(@clean_ctr, court_trial_request)
      WHERE review_id = @review_id;

      UPDATE dbo.final_reports
      SET prosecution_status      = @decision,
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
                   WHEN @rep_stage = 'Interim'
                   THEN CONCAT('Public Prosecutor (', @pros_name, ') ACCEPTED Interim report #', @report_id, ' under PCPSA 2006 s.9(6) [', @clean_ida, ']: ', LEFT(COALESCE(@clean_ctr, @clean_rem, ''), 250))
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

-- 2b. sp_reassign_prosecutor: Explicit, audited reassignment of a prosecution review by a Senior Prosecutor (DDPP/DPP/PG)
CREATE OR ALTER PROCEDURE dbo.sp_reassign_prosecutor
  @review_id        INT,
  @new_prosecutor_id INT,
  @reassigned_by    INT,
  @reason           VARCHAR(500),
  @reassignment_id  INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @reassignment_id = NULL;

  BEGIN TRY
    DECLARE @clean_reason VARCHAR(500) = NULLIF(LTRIM(RTRIM(@reason)), '');
    IF @clean_reason IS NULL OR LEN(@clean_reason) < 5
      THROW 50607, 'A written reason (at least 5 characters) is required for prosecutor reassignment.', 1;

    IF dbo.fn_officer_can(@reassigned_by, 'prosecution.reassign') = 0
      THROW 50607, 'Permission denied: only an Active Senior Public Prosecutor (DDPP/DPP/PG) with prosecution.reassign permission can reassign a scrutiny file.', 1;

    DECLARE @actor_rank VARCHAR(60), @actor_name VARCHAR(120), @actor_dist INT;
    SELECT TOP 1 @actor_rank = prosecutor_rank, @actor_name = full_name, @actor_dist = district_id
    FROM dbo.prosecutors
    WHERE officer_id = @reassigned_by AND is_active = 1;

    IF @actor_rank IS NULL OR @actor_rank NOT IN ('DDPP', 'DPP', 'Additional Prosecutor General', 'Prosecutor General')
      THROW 50607, 'Authority denied: only a senior Public Prosecutor (DDPP, DPP, Additional Prosecutor General, or Prosecutor General) can reassign a report between prosecutors.', 1;

    DECLARE @new_name VARCHAR(120), @new_dist INT, @new_div INT;
    SELECT @new_name = full_name, @new_dist = district_id, @new_div = division_id
    FROM dbo.prosecutors
    WHERE prosecutor_id = @new_prosecutor_id AND is_active = 1;

    IF @new_name IS NULL
      THROW 50604, 'The target Public Prosecutor does not exist or is inactive.', 1;

    BEGIN TRANSACTION;
      DECLARE @report_id INT, @case_id INT, @cur_status VARCHAR(30), @old_pros_id INT;
      SELECT @report_id = report_id,
             @case_id = case_id,
             @cur_status = status,
             @old_pros_id = prosecutor_id
      FROM dbo.prosecution_reviews WITH (UPDLOCK, HOLDLOCK)
      WHERE review_id = @review_id;

      IF @report_id IS NULL
        THROW 50604, 'Prosecution review record does not exist.', 1;
      IF @cur_status NOT IN ('Under Scrutiny', 'Accepted for Filing')
        THROW 50608, 'Only a review currently Under Scrutiny or Accepted for Filing (prior to court filing) can be reassigned.', 1;
      IF @old_pros_id = @new_prosecutor_id
        THROW 50607, 'The report is already assigned to that Public Prosecutor.', 1;

      DECLARE @case_st INT = dbo.fn_case_station_id(@case_id), @case_dist INT, @case_div INT;
      SELECT @case_dist = sd.district_id, @case_div = sd.division_id
      FROM dbo.police_stations ps
      LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE ps.station_id = @case_st;

      IF (@case_dist IS NOT NULL AND @actor_dist <> @case_dist)
        THROW 50607, 'Scope denied: cannot reassign a prosecution review outside your district.', 1;
      IF (@case_dist IS NOT NULL AND @new_dist <> @case_dist)
         OR (@new_div IS NOT NULL AND @case_div IS NOT NULL AND @new_div <> @case_div)
        THROW 50607, 'Scope denied: target Public Prosecutor does not have district/division jurisdiction over this case.', 1;

      DECLARE @old_name VARCHAR(120) = (SELECT full_name FROM dbo.prosecutors WHERE prosecutor_id = @old_pros_id);

      UPDATE dbo.prosecution_reviews
      SET prosecutor_id = @new_prosecutor_id
      WHERE review_id = @review_id;

      UPDATE dbo.final_reports
      SET prosecutor_id = @new_prosecutor_id
      WHERE report_id = @report_id;

      INSERT INTO dbo.prosecution_reassignments
        (review_id, report_id, from_prosecutor_id, to_prosecutor_id, reassigned_by, reason)
      VALUES
        (@review_id, @report_id, @old_pros_id, @new_prosecutor_id, @reassigned_by, @clean_reason);
      SET @reassignment_id = SCOPE_IDENTITY();

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @reassigned_by, NULL, NULL,
              CONCAT('Prosecution file reassigned by ', @actor_name, ' from ', @old_name, ' to ', @new_name, ': ', LEFT(@clean_reason, 300)));

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @reassigned_by);
      EXEC dbo.sp_write_audit @uid, 'REASSIGN_PROSECUTOR', 'prosecution_reassignments', @reassignment_id;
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
      DECLARE @target_dist INT, @target_div INT;
      SELECT @target_dist = district_id, @target_div = division_id
      FROM dbo.prosecutors
      WHERE prosecutor_id = @target_pros AND is_active = 1;

      IF @target_dist IS NULL
        THROW 50604, 'An active Public Prosecutor must be specified for resubmission.', 1;

      DECLARE @case_dist INT, @case_div INT;
      SELECT @case_dist = sd.district_id, @case_div = sd.division_id
      FROM dbo.police_stations ps
      LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE ps.station_id = @case_st;

      IF (@case_dist IS NOT NULL AND @target_dist <> @case_dist)
         OR (@target_div IS NOT NULL AND @case_div IS NOT NULL AND @target_div <> @case_div)
        THROW 50607, 'Scope denied: target Public Prosecutor for resubmission is outside this case''s district/division jurisdiction.', 1;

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

-- 4. sp_file_report_in_court: Assigned Public Prosecutor formally files an Accepted report in the competent court (PCPSA 2006 s.9(4))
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

    DECLARE @pros_id INT, @pros_name VARCHAR(120), @pros_dist INT, @pros_div INT;
    SELECT TOP 1 @pros_id = prosecutor_id, @pros_name = full_name, @pros_dist = district_id, @pros_div = division_id
    FROM dbo.prosecutors
    WHERE officer_id = @filed_by_officer_id AND is_active = 1;
    IF @pros_id IS NULL
      THROW 50605, 'No active Public Prosecutor profile is linked to this account.', 1;

    DECLARE @court_name VARCHAR(120), @court_city VARCHAR(80);
    SELECT @court_name = court_name, @court_city = city FROM dbo.courts WHERE court_id = @court_id;
    IF @court_name IS NULL
      THROW 50330, 'The court does not exist.', 1;

    DECLARE @clean_fno VARCHAR(60) = NULLIF(LTRIM(RTRIM(@court_filing_no)), '');
    IF @clean_fno IS NULL OR LEN(@clean_fno) < 3
      THROW 50605, 'A court filing / institution number is required when filing a report in court.', 1;

    BEGIN TRANSACTION;
      DECLARE @case_id INT, @pros_status VARCHAR(30), @report_type VARCHAR(50),
              @approved_at DATETIME2(0), @rev_at DATETIME2(0), @assigned_pros INT;
      SELECT @case_id = case_id,
             @pros_status = prosecution_status,
             @report_type = report_type,
             @approved_at = approved_at,
             @rev_at = prosecution_reviewed_at,
             @assigned_pros = prosecutor_id
      FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK)
      WHERE report_id = @report_id;

      IF @case_id IS NULL
        THROW 50310, 'The final report does not exist.', 1;
      IF @approved_at IS NULL
        THROW 50605, 'Internal SP/DIG Investigation approval is required prior to court filing.', 1;
      IF @pros_status <> 'Accepted for Filing'
        THROW 50605, 'Only a report Accepted for Filing by the Public Prosecutor can be filed in court.', 1;

      -- Assigned prosecutor ownership guard (no silent takeover)
      IF @assigned_pros IS NOT NULL AND @assigned_pros <> @pros_id
        THROW 50607, 'Assignment denied: only the assigned Public Prosecutor can file this accepted report in court (or have a senior prosecutor formally reassign it first).', 1;

      -- Competent court jurisdiction check (court city must match district HQ city when configured)
      DECLARE @case_st INT = dbo.fn_case_station_id(@case_id), @case_dist INT, @case_div INT, @hq_city VARCHAR(80);
      SELECT @case_dist = sd.district_id, @case_div = sd.division_id, @hq_city = dt.headquarters_city
      FROM dbo.police_stations ps
      LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      LEFT JOIN dbo.districts dt     ON dt.district_id = sd.district_id
      WHERE ps.station_id = @case_st;

      IF (@case_dist IS NOT NULL AND @pros_dist <> @case_dist)
         OR (@pros_div IS NOT NULL AND @case_div IS NOT NULL AND @pros_div <> @case_div)
        THROW 50607, 'Scope denied: this case is outside your Public Prosecutor jurisdiction.', 1;

      IF @hq_city IS NOT NULL AND @court_city IS NOT NULL AND LOWER(LTRIM(RTRIM(@hq_city))) <> LOWER(LTRIM(RTRIM(@court_city)))
        THROW 50605, 'Competent court mismatch: filing court city does not match the case''s district judicial jurisdiction.', 1;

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

-- 5. sp_record_judicial_disposition: Records certified court trial / disposal outcomes.
-- STRICT MULTI-SUSPECT SEPARATION:
--   * When @participant_id IS NOT NULL -> records ONLY that individual suspect's judicial order & outcome
--     in dbo.judicial_dispositions + dbo.suspect_details. NEVER closes the whole case or ends case_assignments
--     while other suspects remain pending! (Only closes whole case if @close_case = 1 AND all suspects are disposed.)
--   * When @participant_id IS NULL -> records whole-case judicial status/disposal. Whole-case terminal disposal
--     ('Acquitted', 'Convicted', 'Disposed by Court') requires NO unresolved suspects on a multi-suspect case
--     and NO contradictory verdicts (mixed verdicts must use 'Disposed by Court').
CREATE OR ALTER PROCEDURE dbo.sp_record_judicial_disposition
  @case_id            INT,
  @disposition_status VARCHAR(40), -- 'Under Trial', 'Cancelled by Magistrate', 'Acquitted', 'Convicted', 'Disposed by Court'
  @recorded_by        INT,
  @court_id           INT,
  @court_case_no      VARCHAR(60),
  @judgment_date      DATE = NULL,
  @judgment_summary   VARCHAR(1000),
  @participant_id     INT = NULL,
  @suspect_outcome    VARCHAR(35) = NULL,
  @close_case         BIT = 0,
  @disposition_id     INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @disposition_id = NULL;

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
      THROW 50621, 'A certified court case / order number (at least 3 characters) is required to record a judicial disposition.', 1;
    IF @clean_sum IS NULL OR LEN(@clean_sum) < 5
      THROW 50621, 'A summary of the judicial order or judgment (at least 5 characters) is required.', 1;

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
      DECLARE @rep_id INT, @rep_type VARCHAR(50), @court_sub DATETIME2(0), @mag_dec VARCHAR(10), @filing_court_id INT;
      SELECT TOP 1 @rep_id = report_id, @rep_type = report_type, @court_sub = court_submitted_at,
                   @mag_dec = magistrate_decision, @filing_court_id = court_id
      FROM dbo.final_reports
      WHERE case_id = @case_id AND is_current = 1
      ORDER BY report_id DESC;

      IF @rep_id IS NULL OR @court_sub IS NULL
        THROW 50622, 'A judicial disposition can only be recorded after the s.173 final report has been scrutinized by the Public Prosecutor and formally filed in court.', 1;

      IF @judgment_date < CAST(@court_sub AS DATE)
        THROW 50623, 'Order or judgment date cannot precede the date the report was filed in court.', 1;

      IF @disposition_status <> 'Under Trial' AND @mag_dec <> 'Accepted'
        THROW 50622, 'Terminal court dispositions (Cancelled by Magistrate, Acquitted, Convicted, Disposed by Court) require the Magistrate''s acceptance of the filed report to be recorded first.', 1;

      IF @disposition_status = 'Cancelled by Magistrate'
         AND @rep_type NOT IN ('Cancellation', 'Cancellation Recommended')
        THROW 50622, 'Cancelled by Magistrate requires a filed and accepted Cancellation report.', 1;

      IF @old_st IN (24, 25, 26, 27) AND @disposition_status = 'Under Trial'
        THROW 50624, 'Contradictory transition blocked: a judicially disposed case cannot move back to Under Trial without reopening.', 1;

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @uid;

      -- =================================================================
      -- BRANCH A: INDIVIDUAL SUSPECT JUDICIAL OUTCOME (@participant_id IS NOT NULL)
      -- Never closes the whole case or terminates assignments while other suspects remain pending!
      -- =================================================================
      IF @participant_id IS NOT NULL
      BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.case_participants WHERE participant_id = @participant_id AND case_id = @case_id AND role_in_case = 'Suspect')
          THROW 50621, 'The specified participant is not a suspect on this case.', 1;

        DECLARE @eff_out VARCHAR(35) = COALESCE(NULLIF(LTRIM(RTRIM(@suspect_outcome)), ''),
          CASE @disposition_status
            WHEN 'Under Trial'             THEN 'Pending Trial'
            WHEN 'Cancelled by Magistrate' THEN 'Discharged'
            WHEN 'Acquitted'               THEN 'Acquitted'
            WHEN 'Convicted'               THEN 'Convicted'
            ELSE 'Proceedings Dropped'
          END);

        IF @eff_out NOT IN ('Pending Trial', 'Discharged', 'Acquitted', 'Convicted', 'Compounded', 'Proceedings Dropped')
          THROW 50624, 'Invalid individual suspect judicial outcome.', 1;

        DECLARE @cur_sus_out VARCHAR(35);
        SELECT @cur_sus_out = judicial_outcome
        FROM dbo.suspect_details WITH (UPDLOCK, HOLDLOCK)
        WHERE participant_id = @participant_id;

        -- Reject contradictory transitions on a suspect who already has a terminal judicial verdict (unless case was Reopened)
        IF @cur_sus_out IN ('Acquitted', 'Convicted', 'Discharged', 'Compounded', 'Proceedings Dropped') AND @old_st <> 6
          THROW 50624, 'Contradictory judicial outcome blocked: a final verdict is already recorded for this suspect. Reopen the case on appellate/remand order before recording a new order.', 1;

        -- Cannot record a terminal verdict for THIS suspect while THIS suspect is still in police lock-up custody
        IF @eff_out <> 'Pending Trial'
           AND EXISTS (SELECT 1 FROM dbo.custody_records WHERE participant_id = @participant_id AND status = 'In Custody')
          THROW 50302, 'A terminal judicial outcome cannot be recorded for a suspect while they are still held in police lock-up custody.', 1;

        INSERT INTO dbo.judicial_dispositions
          (case_id, participant_id, disposition_scope, disposition_status, court_id, court_case_no, order_date, judgment_summary, recorded_by)
        VALUES
          (@case_id, @participant_id, 'Suspect', @eff_out, @court_id, @clean_cno, @judgment_date, @clean_sum, @recorded_by);
        SET @disposition_id = SCOPE_IDENTITY();

        UPDATE dbo.suspect_details
        SET judicial_outcome    = @eff_out,
            judicial_order_no   = @clean_cno,
            judicial_decided_on = @judgment_date,
            suspect_status      = CASE
              WHEN @eff_out IN ('Acquitted', 'Discharged', 'Compounded', 'Proceedings Dropped') THEN 'Cleared'
              WHEN @eff_out IN ('Convicted', 'Pending Trial') THEN 'Charged'
              ELSE suspect_status END
        WHERE participant_id = @participant_id;

        DECLARE @sus_name VARCHAR(100) = (
          SELECT p.full_name FROM dbo.case_participants cp JOIN dbo.persons p ON p.person_id = cp.person_id
          WHERE cp.participant_id = @participant_id
        );

        -- Keep case live ('Under Trial') if not already Under Trial or terminal; NEVER close whole case while others remain pending!
        DECLARE @remaining_open INT = (
          SELECT COUNT(*)
          FROM dbo.case_participants cp
          LEFT JOIN dbo.suspect_details sd ON sd.participant_id = cp.participant_id
          WHERE cp.case_id = @case_id AND cp.role_in_case = 'Suspect'
            AND ISNULL(sd.judicial_outcome, 'Pending Trial') NOT IN ('Acquitted', 'Convicted', 'Discharged', 'Compounded', 'Proceedings Dropped')
        );

        IF @old_st NOT IN (5, 23, 24, 25, 26, 27)
        BEGIN
          UPDATE dbo.cases
          SET status_id = 23,
              court_case_no = COALESCE(court_case_no, @clean_cno),
              judicial_court_id = COALESCE(judicial_court_id, @court_id)
          WHERE case_id = @case_id;
        END;

        INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
        VALUES (@case_id, @recorded_by,
                CASE WHEN @old_st NOT IN (5, 23, 24, 25, 26, 27) THEN @old_st ELSE NULL END,
                CASE WHEN @old_st NOT IN (5, 23, 24, 25, 26, 27) THEN 23 ELSE NULL END,
                CONCAT('Certified individual judicial outcome recorded for suspect ', @sus_name, ' (', @eff_out, ', Court Ref: ', @clean_cno, '; remaining pending suspects: ', @remaining_open, '): ', LEFT(@clean_sum, 260)));

        -- Only close the whole case if caller EXPLICITLY asked (@close_case = 1) AND zero suspects remain pending!
        IF ISNULL(@close_case, 0) = 1 AND @disposition_status <> 'Under Trial'
        BEGIN
          IF @remaining_open > 0
            THROW 50624, 'Whole-case disposal blocked: one or more other suspects on this case still have pending trial proceedings.', 1;
          IF EXISTS (SELECT 1 FROM dbo.custody_records c JOIN dbo.case_participants p ON p.participant_id = c.participant_id
                     WHERE p.case_id = @case_id AND c.status = 'In Custody')
            THROW 50302, 'Whole-case disposal cannot be recorded while any suspect is still in police lock-up custody.', 1;

          DECLARE @case_disp_st INT = (SELECT status_id FROM dbo.case_statuses WHERE status_name = @disposition_status);
          UPDATE dbo.cases
          SET status_id         = @case_disp_st,
              court_case_no     = @clean_cno,
              judicial_court_id = @court_id,
              judgment_date     = @judgment_date,
              judgment_summary  = @clean_sum,
              closed_at         = COALESCE(closed_at, SYSDATETIME()),
              closure_outcome   = @disposition_status
          WHERE case_id = @case_id;

          UPDATE dbo.case_assignments
          SET end_date = CASE WHEN start_date > CAST(SYSDATETIME() AS DATE) THEN start_date ELSE CAST(SYSDATETIME() AS DATE) END
          WHERE case_id = @case_id AND end_date IS NULL;

          INSERT INTO dbo.judicial_dispositions
            (case_id, participant_id, disposition_scope, disposition_status, court_id, court_case_no, order_date, judgment_summary, recorded_by)
          VALUES
            (@case_id, NULL, 'Case', @disposition_status, @court_id, @clean_cno, @judgment_date, @clean_sum, @recorded_by);
        END;

        EXEC dbo.sp_write_audit @uid, 'SUSPECT_JUDICIAL_DISPOSITION', 'judicial_dispositions', @disposition_id;
        COMMIT TRANSACTION;
        RETURN;
      END;

      -- =================================================================
      -- BRANCH B: WHOLE-CASE JUDICIAL STATUS / DISPOSAL (@participant_id IS NULL)
      -- =================================================================
      DECLARE @new_st INT = (SELECT status_id FROM dbo.case_statuses WHERE status_name = @disposition_status);
      DECLARE @is_terminal BIT = CASE WHEN @disposition_status = 'Under Trial' THEN 0 ELSE 1 END;

      IF @is_terminal = 1
      BEGIN
        IF @old_st IN (24, 25, 26, 27)
          THROW 50624, 'Contradictory judicial disposition blocked: this case already has a recorded terminal judicial disposal.', 1;

        IF EXISTS (SELECT 1 FROM dbo.custody_records c JOIN dbo.case_participants p ON p.participant_id = c.participant_id
                   WHERE p.case_id = @case_id AND c.status = 'In Custody')
          THROW 50302, 'Terminal judicial disposition cannot be recorded while a suspect is still in police lock-up custody.', 1;

        DECLARE @total_sus INT = (SELECT COUNT(*) FROM dbo.case_participants WHERE case_id = @case_id AND role_in_case = 'Suspect');
        DECLARE @open_sus  INT = (
          SELECT COUNT(*)
          FROM dbo.case_participants cp
          LEFT JOIN dbo.suspect_details sd ON sd.participant_id = cp.participant_id
          WHERE cp.case_id = @case_id AND cp.role_in_case = 'Suspect'
            AND ISNULL(sd.judicial_outcome, 'Pending Trial') NOT IN ('Acquitted', 'Convicted', 'Discharged', 'Compounded', 'Proceedings Dropped')
        );

        -- Multi-suspect safeguard: for Acquitted / Convicted / Disposed by Court on multi-suspect cases,
        -- every suspect MUST have an individual recorded judicial outcome before closing the whole case!
        IF @disposition_status <> 'Cancelled by Magistrate' AND @total_sus > 1 AND @open_sus > 0
          THROW 50624, 'Multi-suspect safeguard: whole-case disposal cannot be recorded while one or more suspects still have pending proceedings. Record each suspect''s individual judicial verdict first.', 1;

        -- Reject contradictory whole-case verdict vs individual suspect verdicts (e.g., mixed verdicts must use 'Disposed by Court')
        IF @disposition_status = 'Acquitted'
           AND EXISTS (SELECT 1 FROM dbo.suspect_details sd JOIN dbo.case_participants cp ON cp.participant_id = sd.participant_id
                       WHERE cp.case_id = @case_id AND sd.judicial_outcome = 'Convicted')
          THROW 50624, 'Contradictory whole-case verdict: at least one suspect was Convicted. Use Disposed by Court for mixed-verdict cases.', 1;

        IF @disposition_status = 'Convicted'
           AND EXISTS (SELECT 1 FROM dbo.suspect_details sd JOIN dbo.case_participants cp ON cp.participant_id = sd.participant_id
                       WHERE cp.case_id = @case_id AND sd.judicial_outcome IN ('Acquitted', 'Discharged'))
          THROW 50624, 'Contradictory whole-case verdict: at least one suspect was Acquitted or Discharged. Use Disposed by Court for mixed-verdict cases.', 1;
      END;

      INSERT INTO dbo.judicial_dispositions
        (case_id, participant_id, disposition_scope, disposition_status, court_id, court_case_no, order_date, judgment_summary, recorded_by)
      VALUES
        (@case_id, NULL, 'Case', @disposition_status, @court_id, @clean_cno, @judgment_date, @clean_sum, @recorded_by);
      SET @disposition_id = SCOPE_IDENTITY();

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
      BEGIN
        UPDATE dbo.case_assignments
        SET end_date = CASE WHEN start_date > CAST(SYSDATETIME() AS DATE) THEN start_date ELSE CAST(SYSDATETIME() AS DATE) END
        WHERE case_id = @case_id AND end_date IS NULL;

        -- For Cancelled by Magistrate (whole FIR cancelled) or single-suspect uniform judgment, sync any still-pending suspect(s)
        UPDATE sd
        SET sd.judicial_outcome = CASE @disposition_status
              WHEN 'Cancelled by Magistrate' THEN 'Discharged'
              WHEN 'Acquitted'               THEN 'Acquitted'
              WHEN 'Convicted'               THEN 'Convicted'
              ELSE 'Proceedings Dropped'
            END,
            sd.judicial_order_no   = COALESCE(sd.judicial_order_no, @clean_cno),
            sd.judicial_decided_on = COALESCE(sd.judicial_decided_on, @judgment_date),
            sd.suspect_status = CASE WHEN @disposition_status = 'Convicted' THEN 'Charged' ELSE 'Cleared' END
        FROM dbo.suspect_details sd
        JOIN dbo.case_participants cp ON cp.participant_id = sd.participant_id
        WHERE cp.case_id = @case_id
          AND ISNULL(sd.judicial_outcome, 'Pending Trial') = 'Pending Trial';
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
              CONCAT('Certified case-level court outcome recorded (', @disposition_status, ', Court Case No: ', @clean_cno, '): ', LEFT(@clean_sum, 350)));

      EXEC dbo.sp_write_audit @uid, 'JUDICIAL_DISPOSITION', 'judicial_dispositions', @disposition_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
