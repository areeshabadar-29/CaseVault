-- procedures_fyp_b.sql (FYP Member B — Stored Procedures)
-- Error code range reserved for Member B: 50400 - 50449
--   Task B1 (Citizen E-Tag & CNIC Tracker): 50400 - 50409
SET QUOTED_IDENTIFIER ON;
GO

-- B1.1: Issue a unique printable Complaint E-Tag + one-time 6-digit PIN for an incident.
-- Called right after Front Desk / Duty Officer files an incident.
-- Stores ONLY the SHA-256 hash of the PIN; returns plaintext etag_code + 6-digit PIN once.
CREATE OR ALTER PROCEDURE dbo.sp_issue_complaint_etag
  @incident_id INT,
  @issued_by   INT,
  @etag_code   VARCHAR(30) = NULL OUTPUT,
  @pin         VARCHAR(6)  = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @etag_code = NULL;
  SET @pin = NULL;

  BEGIN TRY
    DECLARE @station_id INT, @station_name VARCHAR(100), @reported_at DATETIME2(0), @reported_by INT;
    SELECT @station_id = i.station_id,
           @station_name = ps.station_name,
           @reported_at = i.reported_at,
           @reported_by = i.reported_by
    FROM dbo.incidents i
    JOIN dbo.police_stations ps ON ps.station_id = i.station_id
    WHERE i.incident_id = @incident_id;

    IF @station_id IS NULL
      THROW 50401, 'Incident does not exist; cannot issue Complaint E-Tag.', 1;

    -- Must be an Active officer with complaint intake / review / register permission in this station
    IF dbo.fn_officer_can_in_station(@issued_by, 'incident.report', @station_id) = 0
       AND dbo.fn_officer_can_in_station(@issued_by, 'incident.review', @station_id) = 0
       AND dbo.fn_officer_can_in_station(@issued_by, 'register.daily', @station_id) = 0
      THROW 50402, 'Permission denied: only an authorized Front Desk Officer, Duty Officer, Muharrir, or SHO at the station can issue a Complaint E-Tag.', 1;

    IF EXISTS (SELECT 1 FROM dbo.complaint_etags WHERE incident_id = @incident_id)
      THROW 50403, 'A Complaint E-Tag has already been issued for this incident.', 1;

    DECLARE @stn_code VARCHAR(10) = CASE @station_id
      WHEN 1  THEN 'GLB'
      WHEN 2  THEN 'MDT'
      WHEN 3  THEN 'ANR'
      WHEN 4  THEN 'DHA'
      WHEN 5  THEN 'JHT'
      WHEN 6  THEN 'IQB'
      WHEN 7  THEN 'SHL'
      WHEN 8  THEN 'CNT'
      WHEN 9  THEN 'RVR'
      WHEN 10 THEN 'TWP'
      ELSE UPPER(LEFT(REPLACE(ISNULL(@station_name, 'STN'), ' ', ''), 3))
    END;

    SET @etag_code = CONCAT(
      'LHR-', @stn_code, '-', YEAR(@reported_at), '-',
      RIGHT('000000' + CAST(@incident_id AS VARCHAR(10)), 6)
    );

    -- Cryptographically random 6-digit PIN (100000..999999)
    DECLARE @rand_num INT = ABS(CAST(CAST(CRYPT_GEN_RANDOM(4) AS INT) AS BIGINT)) % 900000;
    SET @pin = RIGHT('000000' + CAST(100000 + @rand_num AS VARCHAR(10)), 6);

    -- Salted PIN hash: SHA2_256(etag_code + pin)
    DECLARE @pin_hash VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', CONCAT(@etag_code, @pin)), 2);
    DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
    DECLARE @etag_id INT;

    BEGIN TRANSACTION;
      INSERT INTO dbo.complaint_etags (incident_id, etag_code, pin_hash, issued_at, issued_by)
      VALUES (@incident_id, @etag_code, @pin_hash, @now, @issued_by);
      SET @etag_id = SCOPE_IDENTITY();

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @issued_by);
      EXEC dbo.sp_write_audit @uid, 'ISSUE_ETAG', 'complaint_etags', @etag_id;
    COMMIT TRANSACTION;

    -- Return the printable E-Tag receipt and one-time PIN
    SELECT @etag_id AS etag_id,
           @incident_id AS incident_id,
           @etag_code AS etag_code,
           @pin AS pin,
           @now AS issued_at;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- B1.2: Read-only citizen complaint tracker lookup (hardened in Phase 2).
-- Accepts ONLY Complaint E-Tag + 6-digit receipt PIN (CNIC last-4 path removed).
-- Enforces 5-failure lockout for 15 minutes (returns 0 rows = same generic error as wrong PIN).
-- Resets failed_attempts on success and lazily upgrades legacy SHA2_256(pin) hashes to SHA2_256(etag_code + pin).
CREATE OR ALTER PROCEDURE dbo.sp_track_citizen_etag
  @etag_code VARCHAR(30),
  @pin       VARCHAR(30)
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @clean_etag VARCHAR(30) = UPPER(LTRIM(RTRIM(ISNULL(@etag_code, ''))));
  DECLARE @clean_pin  VARCHAR(30) = LTRIM(RTRIM(ISNULL(@pin, '')));
  DECLARE @now        DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));

  IF LEN(@clean_etag) = 0 OR LEN(@clean_pin) = 0
  BEGIN
    SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no, case_status
    FROM dbo.v_citizen_case_tracker;
    RETURN;
  END;

  DECLARE @etag_id INT = NULL, @stored_hash VARCHAR(255) = NULL,
          @fails TINYINT = 0, @locked_until DATETIME2(0) = NULL;

  SELECT @etag_id = ce.etag_id,
         @stored_hash = ce.pin_hash,
         @fails = ce.failed_attempts,
         @locked_until = ce.locked_until
  FROM dbo.complaint_etags ce
  WHERE ce.etag_code = @clean_etag;

  -- Nonexistent E-Tag OR currently locked -> return 0 rows (identical generic error as wrong PIN)
  IF @etag_id IS NULL OR (@locked_until IS NOT NULL AND @locked_until > @now)
  BEGIN
    SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no, case_status
    FROM dbo.v_citizen_case_tracker;
    RETURN;
  END;

  DECLARE @is_6digits BIT = CASE WHEN LEN(@clean_pin) = 6 AND @clean_pin NOT LIKE '%[^0-9]%' THEN 1 ELSE 0 END;
  DECLARE @new_hash VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', CONCAT(@clean_etag, @clean_pin)), 2);
  DECLARE @old_hash VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @clean_pin), 2);

  IF @is_6digits = 1 AND (@stored_hash = @new_hash OR @stored_hash = @old_hash)
  BEGIN
    -- Success: reset failed counter/lock and lazily upgrade legacy unsalted hash to SHA2_256(etag_code + pin)
    UPDATE dbo.complaint_etags
    SET failed_attempts = 0,
        locked_until = NULL,
        pin_hash = CASE WHEN pin_hash <> @new_hash THEN @new_hash ELSE pin_hash END
    WHERE etag_id = @etag_id;

    SELECT etag_code,
           station_name,
           filing_date,
           incident_status,
           fir_no,
           case_status
    FROM dbo.v_citizen_case_tracker
    WHERE etag_code = @clean_etag;
    RETURN;
  END;

  -- Failed attempt: if a prior lock already expired, restart failure counter at 1; otherwise increment.
  DECLARE @next_fails TINYINT = CASE
    WHEN @locked_until IS NOT NULL AND @locked_until <= @now THEN 1
    WHEN @fails >= 250 THEN 5
    ELSE @fails + 1
  END;

  UPDATE dbo.complaint_etags
  SET failed_attempts = @next_fails,
      locked_until = CASE WHEN @next_fails >= 5 THEN DATEADD(MINUTE, 15, @now) ELSE NULL END
  WHERE etag_id = @etag_id;

  SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no, case_status
  FROM dbo.v_citizen_case_tracker;
END;
GO

-- =====================================================================
-- Task B2 (Error Range 50410 - 50419, 50615 - 50618): Article 18A Police Order 2002
-- (Punjab Amendment Act XXI of 2013 — Capital City District Lahore Standing Boards)
--   Tier 1: District Standing Board (SP Chair + 2 DSPs)         -> Competent Authority: DIG Investigation (7 working days)
--   Tier 2: Regional / Capital Standing Board (SP Chair + 2 SPs)-> Competent Authority: CCPO Lahore (RPO powers, 7 working days)
--   Tier 3: Provincial Standing Review Board (DIG Chair + 2 SP+)-> Competent Authority: IGP Punjab / PPO (30 days)
-- Escalation reflects previous application decision (Approved OR Rejected), NOT merely approved count.
-- Incoming IO rank MUST be equal to or higher than previous Primary IO rank.
-- =====================================================================

-- B2.1: Request a Change of Investigation under Police Order 2002 Article 18A
CREATE OR ALTER PROCEDURE dbo.sp_request_investigation_transfer
  @case_id            INT,
  @requested_by_party VARCHAR(20),
  @reason             VARCHAR(500),
  @requested_by       INT,
  @to_officer_id      INT = NULL,
  @transfer_id        INT = NULL OUTPUT,
  @transfer_number    TINYINT = NULL OUTPUT,
  @board_level        VARCHAR(40) = NULL OUTPUT,
  @filed_date         DATE = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @transfer_id = NULL;
  SET @transfer_number = NULL;
  SET @board_level = NULL;
  DECLARE @outer_tx INT = @@TRANCOUNT, @saved BIT = 0;

  BEGIN TRY
    IF @requested_by_party IS NULL OR @requested_by_party NOT IN ('Complainant', 'Accused', 'Officer')
      THROW 50410, 'requested_by_party must be Complainant, Accused, or Officer.', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) < 5
      THROW 50410, 'A written reason (at least 5 characters) is required for an Article 18A Change of Investigation request.', 1;

    DECLARE @req_status VARCHAR(20), @req_rank TINYINT;
    SELECT @req_status = o.duty_status, @req_rank = rk.rank_level
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    WHERE o.officer_id = @requested_by;

    IF @req_status IS NULL OR @req_status <> 'Active'
      THROW 50416, 'Permission denied: only an Active police officer can log an Article 18A transfer request.', 1;

    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF @case_st IS NULL
      THROW 50410, 'Case does not exist.', 1;

    IF dbo.fn_officer_can_in_station(@requested_by, 'case.assign', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@requested_by, 'case.reassign', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@requested_by, 'case.status', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@requested_by, 'finalreport.forward', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@requested_by, 'finalreport.review', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@requested_by, 'finalreport.approve', @case_st) = 0
       AND NOT (
         dbo.fn_officer_can(@requested_by, 'case.update_diary') = 1
         AND EXISTS (
           SELECT 1 FROM dbo.case_assignments ca
           WHERE ca.case_id = @case_id AND ca.officer_id = @requested_by
             AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE))
         )
       )
      THROW 50416, 'Permission denied: you do not have operational case authority to file an Article 18A Change of Investigation request on this case.', 1;

      IF @outer_tx = 0 BEGIN TRANSACTION; ELSE BEGIN SAVE TRANSACTION sp_art18a_req; SET @saved = 1; END
      DECLARE @case_status_id INT;
      SELECT @case_status_id = status_id
      FROM dbo.cases WITH (UPDLOCK, HOLDLOCK)
      WHERE case_id = @case_id;

      IF @case_status_id IS NULL
        THROW 50410, 'Case does not exist.', 1;
      IF @case_status_id IN (5, 24, 25, 26, 27)
        THROW 50410, 'Cannot request a Change of Investigation on a Closed or judicially disposed case. Reopen the case first.', 1;

      IF EXISTS (SELECT 1 FROM dbo.investigation_transfers WHERE case_id = @case_id AND status = 'Pending')
        THROW 50412, 'An Article 18A Change of Investigation application is already Pending for this case.', 1;

      -- Escalation reflects PREVIOUS APPLICATION DECISIONS (both Approved and Rejected escalate to the next statutory tier!)
      DECLARE @prev_tid INT = NULL, @prev_tier TINYINT = 0;
      SELECT TOP 1 @prev_tid = transfer_id, @prev_tier = transfer_number
      FROM dbo.investigation_transfers
      WHERE case_id = @case_id AND status IN ('Approved', 'Rejected')
      ORDER BY transfer_number DESC, transfer_id DESC;

      IF @prev_tier >= 3
        THROW 50411, 'All 3 statutory Article 18A review tiers (District, Regional/Capital, Provincial Standing Review Board) have been exhausted; no further change of investigation application is permitted.', 1;

      SET @transfer_number = CAST(@prev_tier + 1 AS TINYINT);

      DECLARE @board_id INT, @comp_role VARCHAR(30), @stat_days TINYINT, @deadline_unit VARCHAR(15);
      SELECT TOP 1
             @board_id      = board_id,
             @comp_role     = competent_authority_role,
             @stat_days     = statutory_days,
             @deadline_unit = deadline_unit
      FROM dbo.transfer_standing_boards
      WHERE board_tier = @transfer_number AND is_active = 1
      ORDER BY board_id;

      IF @board_id IS NULL
        THROW 50617, 'No active Article 18A Standing Board is configured for this review tier.', 1;

      SET @board_level = CASE @transfer_number
        WHEN 1 THEN 'District Standing Board'
        WHEN 2 THEN 'Regional Standing Board'
        ELSE 'Standing Review Board'
      END;

      -- Detect current active Primary IO & their rank level (Art. 18A requires incoming IO rank >= outgoing IO rank)
      DECLARE @from_officer_id INT = NULL, @from_rank TINYINT = NULL;
      SELECT TOP 1 @from_officer_id = a.officer_id, @from_rank = rk.rank_level
      FROM dbo.case_assignments a
      JOIN dbo.officers o ON o.officer_id = a.officer_id
      JOIN dbo.ranks rk   ON rk.rank_id = o.rank_id
      WHERE a.case_id = @case_id AND a.assignment_type = 'Primary' AND a.end_date IS NULL
      ORDER BY a.assignment_id DESC;

      IF @to_officer_id IS NOT NULL
      BEGIN
        DECLARE @prop_rank TINYINT = NULL, @prop_status VARCHAR(20) = NULL,
                @prop_branch VARCHAR(30) = NULL, @prop_wing VARCHAR(20) = NULL;
        SELECT @prop_rank = rk.rank_level, @prop_status = o.duty_status,
               @prop_branch = o.branch, @prop_wing = o.wing
        FROM dbo.officers o JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
        WHERE o.officer_id = @to_officer_id;

        IF @prop_status IS NULL OR @prop_status <> 'Active'
          THROW 50415, 'Proposed incoming Investigation Officer must exist and be Active.', 1;
        IF ISNULL(@prop_branch, '') <> 'Investigation' AND ISNULL(@prop_wing, '') <> 'Investigation'
          THROW 50618, 'Police Order 2002 Art. 18A / Art. 18 violation: the proposed incoming officer must belong to the Investigation Wing.', 1;
        IF @from_officer_id IS NOT NULL AND @to_officer_id = @from_officer_id
          THROW 50410, 'Proposed incoming IO must be different from the current Primary IO.', 1;
        IF @from_rank IS NOT NULL AND @prop_rank < @from_rank
          THROW 50616, 'Police Order 2002 Art. 18A violation: the proposed incoming Investigation Officer cannot be lower in rank than the current Primary IO.', 1;
      END;

      DECLARE @eff_filed_date DATE = ISNULL(@filed_date, CAST(SYSDATETIME() AS DATE));
      IF @eff_filed_date > CAST(SYSDATETIME() AS DATE)
        THROW 50410, 'Article 18A application filing date cannot be in the future.', 1;

      -- Tiers 1 & 2 use statutory 7 WORKING DAYS (skipping weekends & active public holidays); Tier 3 uses 30 calendar days
      DECLARE @due_date DATE = CASE
        WHEN ISNULL(@deadline_unit, 'Working Days') = 'Working Days'
          THEN dbo.fn_add_working_days(@eff_filed_date, ISNULL(@stat_days, 7))
        ELSE DATEADD(DAY, ISNULL(@stat_days, 30), @eff_filed_date)
      END;

      INSERT INTO dbo.investigation_transfers (
        case_id, transfer_number, board_level, board_id, previous_transfer_id, due_by_date,
        competent_authority_role, previous_io_rank_level, requested_by_party, reason,
        from_officer_id, to_officer_id, status, requested_by
      )
      VALUES (
        @case_id, @transfer_number, @board_level, @board_id, @prev_tid, @due_date,
        ISNULL(@comp_role, CASE @transfer_number WHEN 1 THEN 'DIG_INV' WHEN 2 THEN 'CPO' ELSE 'IGP' END),
        @from_rank, @requested_by_party, LTRIM(RTRIM(@reason)),
        @from_officer_id, @to_officer_id, 'Pending', @requested_by
      );
      SET @transfer_id = SCOPE_IDENTITY();

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @requested_by);
      EXEC dbo.sp_write_audit @uid, 'REQUEST_INV_TRANSFER', 'investigation_transfers', @transfer_id;
    IF @outer_tx = 0 COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @outer_tx = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    ELSE IF @saved = 1 AND XACT_STATE() = 1 ROLLBACK TRANSACTION sp_art18a_req;
    THROW;
  END CATCH
END;
GO

-- B2.2: Standing Board Recommendation (3-member board deliberates & recommends BEFORE Competent Authority issues final order)
CREATE OR ALTER PROCEDURE dbo.sp_record_board_recommendation
  @transfer_id         INT,
  @recommendation      VARCHAR(25),   -- 'Recommend Approve' or 'Recommend Reject'
  @recommended_by      INT,
  @recommendation_note VARCHAR(500)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  DECLARE @outer_tx INT = @@TRANCOUNT, @saved BIT = 0;

  BEGIN TRY
    IF @recommendation IS NULL OR @recommendation NOT IN ('Recommend Approve', 'Recommend Reject')
      THROW 50615, 'Board recommendation must be Recommend Approve or Recommend Reject.', 1;
    IF @recommendation_note IS NULL OR LEN(LTRIM(RTRIM(@recommendation_note))) < 5
      THROW 50615, 'Written Standing Board findings (at least 5 characters) are required.', 1;

    DECLARE @rec_status VARCHAR(20), @rec_name VARCHAR(100);
    SELECT @rec_status = duty_status, @rec_name = full_name FROM dbo.officers WHERE officer_id = @recommended_by;
    IF @rec_status IS NULL OR @rec_status <> 'Active'
      THROW 50615, 'Only an Active Standing Board member or Chairperson can record a board recommendation.', 1;

    IF @outer_tx = 0 BEGIN TRANSACTION; ELSE BEGIN SAVE TRANSACTION sp_art18a_rec; SET @saved = 1; END
      DECLARE @case_id INT, @cur_status VARCHAR(20), @board_id INT, @tnum TINYINT,
              @req_by INT, @from_io INT, @to_io INT, @existing_rec VARCHAR(25);
      SELECT @case_id = case_id, @cur_status = status, @board_id = board_id, @tnum = transfer_number,
             @req_by = requested_by, @from_io = from_officer_id, @to_io = to_officer_id,
             @existing_rec = board_recommendation
      FROM dbo.investigation_transfers WITH (UPDLOCK, HOLDLOCK)
      WHERE transfer_id = @transfer_id;

      IF @case_id IS NULL
        THROW 50412, 'Article 18A transfer application does not exist.', 1;
      IF @cur_status <> 'Pending'
        THROW 50412, 'This Article 18A transfer application has already been decided.', 1;
      IF @existing_rec IS NOT NULL
        THROW 50615, 'The Standing Board recommendation has already been recorded for this application.', 1;

      -- Must be a sitting member/chairperson of an ACTIVE Standing Board with active quorum
      DECLARE @b_active BIT = NULL, @b_chair INT = NULL, @b_m1 INT = NULL, @b_m2 INT = NULL, @b_comp VARCHAR(30) = NULL;
      SELECT @b_active = b.is_active,
             @b_chair  = b.chairperson_officer_id,
             @b_m1     = b.member_1_officer_id,
             @b_m2     = b.member_2_officer_id,
             @b_comp   = b.competent_authority_role
      FROM dbo.transfer_standing_boards b
      WHERE b.board_id = @board_id;

      IF @b_active IS NULL OR @b_active = 0
        THROW 50617, 'Standing Board is inactive or unconfigured; reconstitute an active board before recording a recommendation.', 1;

      IF @recommended_by NOT IN (@b_chair, @b_m1, @b_m2)
        THROW 50615, 'Authority denied: only the Chairperson or a sitting member of the designated Article 18A Standing Board can record the board recommendation.', 1;

      DECLARE @active_board_members INT = (
        SELECT COUNT(*) FROM dbo.officers
        WHERE officer_id IN (@b_chair, @b_m1, @b_m2) AND duty_status = 'Active'
      );
      IF @active_board_members < 2 OR NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @b_chair AND duty_status = 'Active')
        THROW 50617, 'Standing Board lacks active quorum (Chairperson and at least 2 sitting members must be Active).', 1;

      -- Conflict of interest / separation of duties check (board recommender cannot also hold the final Competent Authority role for this tier)
      IF @recommended_by = @req_by OR @recommended_by = @from_io OR @recommended_by = @to_io
         OR EXISTS (
           SELECT 1 FROM dbo.officer_designations od
           JOIN dbo.designations d ON d.designation_id = od.designation_id
           WHERE od.officer_id = @recommended_by AND od.is_current = 1 AND d.short_code = @b_comp
         )
        THROW 50413, 'Conflict of interest: a Standing Board member cannot deliberate on an application where they are the requester, outgoing IO, incoming IO, or final Competent Authority.', 1;

      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
      UPDATE dbo.investigation_transfers
      SET board_recommendation      = @recommendation,
          board_recommendation_note = LTRIM(RTRIM(@recommendation_note)),
          board_recommended_by      = @recommended_by,
          board_recommended_at      = @now
      WHERE transfer_id = @transfer_id;

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @recommended_by, NULL, NULL,
              CONCAT('Art. 18A Tier-', @tnum, ' Standing Board recorded recommendation (', @recommendation, ') via ', @rec_name, ': ', LEFT(LTRIM(RTRIM(@recommendation_note)), 300)));

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recommended_by);
      EXEC dbo.sp_write_audit @uid, 'BOARD_RECOMMEND_TRANSFER', 'investigation_transfers', @transfer_id;
    IF @outer_tx = 0 COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @outer_tx = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    ELSE IF @saved = 1 AND XACT_STATE() = 1 ROLLBACK TRANSACTION sp_art18a_rec;
    THROW;
  END CATCH
END;
GO

-- B2.3: Competent Final Authority Speaking Order on an Article 18A Change of Investigation application.
-- Requires Standing Board recommendation first, authentic Capital City Lahore Competent Authority
-- (Tier 1: DIG_INV; Tier 2: CCPO / CPO; Tier 3: IGP), no self-approval, and incoming IO rank >= outgoing IO rank.
CREATE OR ALTER PROCEDURE dbo.sp_decide_investigation_transfer
  @transfer_id   INT,
  @decision      VARCHAR(20),
  @decided_by    INT,
  @decision_note VARCHAR(500),
  @to_officer_id INT = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  DECLARE @outer_tx INT = @@TRANCOUNT, @saved BIT = 0;

  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Approved', 'Rejected')
      THROW 50410, 'Final speaking order decision must be Approved or Rejected.', 1;
    IF @decision_note IS NULL OR LEN(LTRIM(RTRIM(@decision_note))) < 3
      THROW 50410, 'A written speaking order note is required under Article 18A.', 1;

    DECLARE @dec_rank TINYINT, @dec_status VARCHAR(20), @dec_name VARCHAR(100);
    SELECT @dec_rank = rk.rank_level, @dec_status = o.duty_status, @dec_name = o.full_name
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    WHERE o.officer_id = @decided_by;

    IF @dec_status IS NULL OR @dec_status <> 'Active'
      THROW 50414, 'Permission denied: deciding Competent Authority officer must be Active.', 1;

    IF @outer_tx = 0 BEGIN TRANSACTION; ELSE BEGIN SAVE TRANSACTION sp_art18a_dec; SET @saved = 1; END
      DECLARE @case_id INT, @tnum TINYINT, @board VARCHAR(40), @cur_status VARCHAR(20),
              @req_by INT, @from_io INT, @existing_to_io INT, @board_rec VARCHAR(25),
              @board_rec_by INT, @comp_role VARCHAR(30), @prev_io_rank TINYINT;

      SELECT @case_id = case_id,
             @tnum = transfer_number,
             @board = board_level,
             @cur_status = status,
             @req_by = requested_by,
             @from_io = from_officer_id,
             @existing_to_io = to_officer_id,
             @board_rec = board_recommendation,
             @board_rec_by = board_recommended_by,
             @comp_role = competent_authority_role,
             @prev_io_rank = previous_io_rank_level
      FROM dbo.investigation_transfers WITH (UPDLOCK, HOLDLOCK)
      WHERE transfer_id = @transfer_id;

      IF @case_id IS NULL
        THROW 50412, 'Article 18A transfer application does not exist.', 1;
      IF @cur_status <> 'Pending'
        THROW 50412, 'This Article 18A transfer application has already been decided.', 1;

      -- Standing Board recommendation MUST precede final Competent Authority speaking order!
      IF @board_rec IS NULL
        THROW 50615, 'Standing Board recommendation required: the 3-member Article 18A Standing Board must record its written recommendation before the Competent Authority issues a final decision.', 1;

      DECLARE @case_status_id INT;
      SELECT @case_status_id = status_id
      FROM dbo.cases WITH (UPDLOCK, HOLDLOCK)
      WHERE case_id = @case_id;

      IF @case_status_id IN (5, 24, 25, 26, 27) AND @decision = 'Approved'
        THROW 50410, 'Cannot approve a Change of Investigation on a Closed or judicially disposed case.', 1;

      -- Authentic Capital City District Lahore Competent Authority verification (Police Order 2002 Art. 18A)
      --   Tier 1: DIG Investigation (Head of District Investigation Branch)
      --   Tier 2: CCPO Lahore (CPO exercising RPO powers in Capital City District)
      --   Tier 3: IGP Punjab / PPO (rank 11)
      DECLARE @has_auth BIT = 0;
      IF @tnum = 1
      BEGIN
        IF EXISTS (
          SELECT 1 FROM dbo.officer_designations od
          JOIN dbo.designations d ON d.designation_id = od.designation_id
          WHERE od.officer_id = @decided_by AND od.is_current = 1 AND d.short_code = 'DIG_INV'
        )
          SET @has_auth = 1;
      END
      ELSE IF @tnum = 2
      BEGIN
        IF EXISTS (
          SELECT 1 FROM dbo.officer_designations od
          JOIN dbo.designations d ON d.designation_id = od.designation_id
          WHERE od.officer_id = @decided_by AND od.is_current = 1 AND d.short_code = 'CPO'
        )
          SET @has_auth = 1;
      END
      ELSE IF @tnum = 3
      BEGIN
        IF @dec_rank = 11 AND EXISTS (
          SELECT 1 FROM dbo.officer_designations od
          JOIN dbo.designations d ON d.designation_id = od.designation_id
          WHERE od.officer_id = @decided_by AND od.is_current = 1 AND d.short_code = 'IGP'
        )
          SET @has_auth = 1;
      END;

      IF @has_auth = 0
        THROW 50414, 'Competent Authority denied under Police Order 2002 Art. 18A (Lahore Capital City): Tier 1 requires DIG Investigation (Head of Investigation Branch), Tier 2 requires CCPO Lahore (RPO powers), and Tier 3 requires IGP Punjab (PPO).', 1;

      DECLARE @final_to_io INT = COALESCE(@to_officer_id, @existing_to_io);

      -- Separation of duties / self-approval guard (error 50413)
      IF @decided_by = @req_by
         OR (@board_rec_by IS NOT NULL AND @decided_by = @board_rec_by)
         OR (@from_io IS NOT NULL AND @decided_by = @from_io)
         OR (@final_to_io IS NOT NULL AND @decided_by = @final_to_io)
        THROW 50413, 'Self-approval is prohibited under Article 18A: the Competent Authority cannot be the requester, board recommender, outgoing IO, or incoming IO.', 1;

      DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));

      IF @decision = 'Approved'
      BEGIN
        IF @final_to_io IS NULL
          THROW 50410, 'An incoming Primary Investigation Officer (to_officer_id) must be specified to approve a Change of Investigation.', 1;

        DECLARE @live_primary_io INT = NULL, @live_primary_rank TINYINT = NULL;
        SELECT TOP 1 @live_primary_io = a.officer_id, @live_primary_rank = rk.rank_level
        FROM dbo.case_assignments a
        JOIN dbo.officers o ON o.officer_id = a.officer_id
        JOIN dbo.ranks rk   ON rk.rank_id = o.rank_id
        WHERE a.case_id = @case_id AND a.assignment_type = 'Primary' AND a.end_date IS NULL
        ORDER BY a.assignment_id DESC;

        IF @live_primary_io IS NOT NULL AND @final_to_io = @live_primary_io
          THROW 50410, 'Incoming Investigation Officer is already the current active Primary IO on this case.', 1;

        DECLARE @to_rank TINYINT, @to_status VARCHAR(20), @to_name VARCHAR(100),
                @to_branch VARCHAR(30), @to_wing VARCHAR(20);
        SELECT @to_rank = rk.rank_level, @to_status = o.duty_status, @to_name = o.full_name,
               @to_branch = o.branch, @to_wing = o.wing
        FROM dbo.officers o
        JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
        WHERE o.officer_id = @final_to_io;

        IF @to_status IS NULL OR @to_status <> 'Active'
          THROW 50415, 'Incoming Primary IO must exist and have Active duty status.', 1;

        IF ISNULL(@to_branch, '') <> 'Investigation' AND ISNULL(@to_wing, '') <> 'Investigation'
          THROW 50618, 'Police Order 2002 Art. 18A / Art. 18 violation: the incoming Primary IO must belong to the Investigation Wing.', 1;

        IF @to_rank < 3
          THROW 50415, 'Incoming Investigation Officer must hold rank ASI (level 3) or above.', 1;

        -- Statutory Art. 18A rank-floor check: incoming IO must NOT be junior to the outgoing IO
        DECLARE @min_prev_rank TINYINT = COALESCE(@live_primary_rank, @prev_io_rank);
        IF @min_prev_rank IS NOT NULL AND @to_rank < @min_prev_rank
          THROW 50616, 'Police Order 2002 Art. 18A violation: the incoming Investigation Officer must be of equal or higher rank than the previous Primary IO.', 1;

        DECLARE @cat_name VARCHAR(100), @is_serious BIT = 0, @has_murder_sec BIT = 0;
        SELECT TOP 1 @cat_name = cc.category_name, @is_serious = cc.is_serious
        FROM dbo.case_incidents ci
        JOIN dbo.incidents i ON i.incident_id = ci.incident_id
        JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
        WHERE ci.case_id = @case_id AND ci.link_type = 'Original';

        IF EXISTS (
          SELECT 1
          FROM dbo.case_incidents ci
          JOIN dbo.firs f ON f.incident_id = ci.incident_id
          JOIN dbo.fir_sections fs ON fs.fir_id = f.fir_id
          JOIN dbo.legal_sections ls ON ls.section_id = fs.section_id
          WHERE ci.case_id = @case_id AND ls.law = 'PPC' AND ls.section_no = '302'
        )
          SET @has_murder_sec = 1;

        IF (@is_serious = 1 OR @has_murder_sec = 1) AND @to_rank < 4
          THROW 50415, 'Serious offences (Murder, Kidnapping, Terrorism, Sexual Offence) require an incoming Primary IO of rank Sub-Inspector (SI) or above.', 1;

        IF (@cat_name = 'Murder' OR @has_murder_sec = 1) AND @to_rank < 5
           AND NOT EXISTS (
             SELECT 1
             FROM dbo.case_teams ct
             JOIN dbo.officers tmo ON tmo.officer_id = ct.officer_id
             JOIN dbo.ranks tmr ON tmr.rank_id = tmo.rank_id
             WHERE ct.case_id = @case_id AND ct.is_current = 1 AND tmr.rank_level >= 5
           )
          THROW 50415, 'Murder cases (PPC 302) require an incoming Primary IO of rank Inspector (level 5) or above, or an approved Inspector+ JIT.', 1;

        UPDATE dbo.case_assignments
        SET end_date = CASE WHEN start_date > @today THEN start_date ELSE @today END
        WHERE case_id = @case_id AND assignment_type = 'Primary' AND end_date IS NULL;

        UPDATE dbo.case_assignments
        SET end_date = CASE WHEN start_date > @today THEN start_date ELSE @today END
        WHERE case_id = @case_id AND officer_id = @final_to_io AND end_date IS NULL;

        INSERT INTO dbo.case_assignments (case_id, officer_id, assigned_by, leave_id, assignment_type, start_date, end_date)
        VALUES (@case_id, @final_to_io, @decided_by, NULL, 'Primary', @today, NULL);

        IF @case_status_id IN (1, 9)
        BEGIN
          DECLARE @next_st INT = CASE WHEN @case_status_id = 1 THEN 2 ELSE 10 END;
          UPDATE dbo.cases SET status_id = @next_st WHERE case_id = @case_id;
        END;

        UPDATE dbo.investigation_transfers
        SET status          = 'Approved',
            from_officer_id = COALESCE(@live_primary_io, @from_io),
            to_officer_id   = @final_to_io,
            decided_by      = @decided_by,
            decided_at      = @now,
            decision_note   = LTRIM(RTRIM(@decision_note))
        WHERE transfer_id = @transfer_id;

        INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
        VALUES (
          @case_id,
          @decided_by,
          CASE WHEN @case_status_id IN (1, 9) THEN @case_status_id ELSE NULL END,
          CASE WHEN @case_status_id = 1 THEN 2 WHEN @case_status_id = 9 THEN 10 ELSE NULL END,
          CONCAT('Art. 18A Tier-', @tnum, ' APPROVED by ', @dec_name, ' (after ', @board, ' ', @board_rec, '): Primary IO transferred to ', @to_name, '. Speaking Order: ', LEFT(LTRIM(RTRIM(@decision_note)), 220))
        );
      END
      ELSE
      BEGIN
        UPDATE dbo.investigation_transfers
        SET status        = 'Rejected',
            decided_by    = @decided_by,
            decided_at    = @now,
            decision_note = LTRIM(RTRIM(@decision_note))
        WHERE transfer_id = @transfer_id;

        INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
        VALUES (
          @case_id,
          @decided_by,
          NULL,
          NULL,
          CONCAT('Art. 18A Tier-', @tnum, ' REJECTED by ', @dec_name, ' (after ', @board, ' ', @board_rec, '). Speaking Order: ', LEFT(LTRIM(RTRIM(@decision_note)), 250))
        );
      END;

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @decided_by);
      EXEC dbo.sp_write_audit @uid, 'DECIDE_INV_TRANSFER', 'investigation_transfers', @transfer_id;
    IF @outer_tx = 0 COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @outer_tx = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    ELSE IF @saved = 1 AND XACT_STATE() = 1 ROLLBACK TRANSACTION sp_art18a_dec;
    THROW;
  END CATCH
END;
GO
