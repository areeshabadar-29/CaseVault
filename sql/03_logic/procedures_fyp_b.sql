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
    SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no,
                 case_status, assigned_io_name, assigned_io_rank, next_court_hearing_date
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
    SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no,
                 case_status, assigned_io_name, assigned_io_rank, next_court_hearing_date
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
           case_status,
           assigned_io_name,
           assigned_io_rank,
           next_court_hearing_date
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

  SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no,
               case_status, assigned_io_name, assigned_io_rank, next_court_hearing_date
  FROM dbo.v_citizen_case_tracker;
END;
GO

-- =====================================================================
-- Task B2 (Error Range 50410 - 50419): Article 18-A Police Order 2002
-- Change of Investigation Standing Board
-- =====================================================================

-- B2.1: Request a Change of Investigation under Police Order 2002 Article 18-A.
-- Auto-computes transfer_number (1/2/3), blocks > 3 transfers with error 50411,
-- and maps required Standing Board level:
--   1 -> SP Investigation (District Standing Board)
--   2 -> DIG Investigation (Regional / Capital Board)
--   3 -> IGP (Provincial Standing Board)
CREATE OR ALTER PROCEDURE dbo.sp_request_investigation_transfer
  @case_id            INT,
  @requested_by_party VARCHAR(20),
  @reason             VARCHAR(500),
  @requested_by       INT,
  @to_officer_id      INT = NULL,
  @transfer_id        INT = NULL OUTPUT,
  @transfer_number    TINYINT = NULL OUTPUT,
  @board_level        VARCHAR(40) = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @transfer_id = NULL;
  SET @transfer_number = NULL;
  SET @board_level = NULL;

  BEGIN TRY
    IF @requested_by_party IS NULL OR @requested_by_party NOT IN ('Complainant', 'Accused', 'Officer')
      THROW 50410, 'requested_by_party must be Complainant, Accused, or Officer.', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) < 5
      THROW 50410, 'A written reason (at least 5 characters) is required for an Article 18-A Change of Investigation request.', 1;

    -- Requester must be an Active operational/command officer with case authority (not read-only Auditor/CPO/FDO/Beat)
    DECLARE @req_status VARCHAR(20), @req_rank TINYINT;
    SELECT @req_status = o.duty_status, @req_rank = rk.rank_level
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    WHERE o.officer_id = @requested_by;

    IF @req_status IS NULL OR @req_status <> 'Active'
      THROW 50416, 'Permission denied: only an Active police officer can log an Article 18-A transfer request.', 1;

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
      THROW 50416, 'Permission denied: you do not have operational case authority to file an Article 18-A Change of Investigation request on this case.', 1;

    BEGIN TRANSACTION;
      DECLARE @case_status_id INT;
      SELECT @case_status_id = status_id
      FROM dbo.cases WITH (UPDLOCK, HOLDLOCK)
      WHERE case_id = @case_id;

      IF @case_status_id IS NULL
        THROW 50410, 'Case does not exist.', 1;
      IF @case_status_id = 5
        THROW 50410, 'Cannot request a Change of Investigation on a Closed case. Reopen the case first.', 1;

      IF EXISTS (SELECT 1 FROM dbo.investigation_transfers WHERE case_id = @case_id AND status = 'Pending')
        THROW 50412, 'An Article 18-A Change of Investigation request is already Pending for this case.', 1;

      DECLARE @approved_cnt INT = (
        SELECT COUNT(*) FROM dbo.investigation_transfers
        WHERE case_id = @case_id AND status = 'Approved'
      );

      IF @approved_cnt >= 3
        THROW 50411, 'Maximum of 3 investigation transfers reached under Police Order 2002 Article 18-A; no further change of investigation is permitted.', 1;

      SET @transfer_number = CAST(@approved_cnt + 1 AS TINYINT);
      SET @board_level = CASE @transfer_number
        WHEN 1 THEN 'SP Investigation'
        WHEN 2 THEN 'DIG Investigation'
        ELSE 'IGP'
      END;

      -- Detect current active Primary IO (if assigned)
      DECLARE @from_officer_id INT = (
        SELECT TOP 1 a.officer_id
        FROM dbo.case_assignments a
        WHERE a.case_id = @case_id AND a.assignment_type = 'Primary' AND a.end_date IS NULL
        ORDER BY a.assignment_id DESC
      );

      IF @to_officer_id IS NOT NULL
      BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @to_officer_id AND duty_status = 'Active')
          THROW 50415, 'Proposed incoming Investigation Officer must exist and be Active.', 1;
        IF @from_officer_id IS NOT NULL AND @to_officer_id = @from_officer_id
          THROW 50410, 'Proposed incoming IO must be different from the current Primary IO.', 1;
      END;

      INSERT INTO dbo.investigation_transfers (
        case_id, transfer_number, board_level, requested_by_party, reason,
        from_officer_id, to_officer_id, status, requested_by
      )
      VALUES (
        @case_id, @transfer_number, @board_level, @requested_by_party, LTRIM(RTRIM(@reason)),
        @from_officer_id, @to_officer_id, 'Pending', @requested_by
      );
      SET @transfer_id = SCOPE_IDENTITY();

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @requested_by);
      EXEC dbo.sp_write_audit @uid, 'REQUEST_INV_TRANSFER', 'investigation_transfers', @transfer_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- B2.2: Standing Board Decision on an Article 18-A Change of Investigation request.
-- Enforces:
--   - Authority via fn_officer_can + rank level:
--       1st transfer (SP Investigation):  rank >= 7 (SP+) and case.reassign/finalreport.approve
--       2nd transfer (DIG Investigation): rank >= 9 (DIG+) and case.reassign/finalreport.approve
--       3rd transfer (IGP):               rank = 11 (IG) and district.read
--   - Blocks self-approval with error 50413 (decider cannot be requester, outgoing IO, or incoming IO)
--   - On Approved: atomically closes old Primary IO assignment (end_date = CAST(SYSDATETIME() AS DATE)),
--     validates Murder/serious-offence rank rules, inserts new Primary IO assignment, logs diary update + audit_logs.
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

  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Approved', 'Rejected')
      THROW 50410, 'Board decision must be Approved or Rejected.', 1;
    IF @decision_note IS NULL OR LEN(LTRIM(RTRIM(@decision_note))) < 3
      THROW 50410, 'A written board decision note is required.', 1;

    DECLARE @dec_rank TINYINT, @dec_status VARCHAR(20), @dec_name VARCHAR(100);
    SELECT @dec_rank = rk.rank_level, @dec_status = o.duty_status, @dec_name = o.full_name
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    WHERE o.officer_id = @decided_by;

    IF @dec_status IS NULL OR @dec_status <> 'Active'
      THROW 50414, 'Permission denied: deciding board officer must be Active.', 1;

    BEGIN TRANSACTION;
      DECLARE @case_id INT, @tnum TINYINT, @board VARCHAR(40), @cur_status VARCHAR(20),
              @req_by INT, @from_io INT, @existing_to_io INT;

      SELECT @case_id = case_id,
             @tnum = transfer_number,
             @board = board_level,
             @cur_status = status,
             @req_by = requested_by,
             @from_io = from_officer_id,
             @existing_to_io = to_officer_id
      FROM dbo.investigation_transfers WITH (UPDLOCK, HOLDLOCK)
      WHERE transfer_id = @transfer_id;

      IF @case_id IS NULL
        THROW 50412, 'Article 18-A transfer request does not exist.', 1;
      IF @cur_status <> 'Pending'
        THROW 50412, 'This Article 18-A transfer request has already been decided.', 1;

      -- Lock parent case row to prevent concurrent assignment races
      DECLARE @case_status_id INT;
      SELECT @case_status_id = status_id
      FROM dbo.cases WITH (UPDLOCK, HOLDLOCK)
      WHERE case_id = @case_id;

      IF @case_status_id = 5 AND @decision = 'Approved'
        THROW 50410, 'Cannot approve a Change of Investigation on a Closed case.', 1;

      -- Authority check via fn_officer_can + rank level per Police Order 2002 Art. 18-A
      DECLARE @has_board_perm BIT = 0;
      IF @tnum = 1
      BEGIN
        IF @dec_rank >= 7
           AND (dbo.fn_officer_can(@decided_by, 'case.reassign') = 1
                OR dbo.fn_officer_can(@decided_by, 'finalreport.approve') = 1)
          SET @has_board_perm = 1;
      END
      ELSE IF @tnum = 2
      BEGIN
        IF @dec_rank >= 9
           AND (dbo.fn_officer_can(@decided_by, 'case.reassign') = 1
                OR dbo.fn_officer_can(@decided_by, 'finalreport.approve') = 1)
          SET @has_board_perm = 1;
      END
      ELSE IF @tnum = 3
      BEGIN
        IF @dec_rank = 11
           AND dbo.fn_officer_can(@decided_by, 'district.read') = 1
          SET @has_board_perm = 1;
      END;

      IF @has_board_perm = 0
        THROW 50414, 'Board authority denied: 1st transfer requires SP Investigation (rank >= 7), 2nd requires DIG Investigation (rank >= 9), and 3rd requires IGP Provincial Board (rank = 11).', 1;

      DECLARE @final_to_io INT = COALESCE(@to_officer_id, @existing_to_io);

      -- Self-approval guard (error 50413)
      IF @decided_by = @req_by
         OR (@from_io IS NOT NULL AND @decided_by = @from_io)
         OR (@final_to_io IS NOT NULL AND @decided_by = @final_to_io)
        THROW 50413, 'Self-approval is prohibited under Article 18-A: the deciding officer cannot be the requester, outgoing IO, or incoming IO.', 1;

      DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
      DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));

      IF @decision = 'Approved'
      BEGIN
        IF @final_to_io IS NULL
          THROW 50410, 'An incoming Primary Investigation Officer (to_officer_id) must be specified to approve a Change of Investigation.', 1;

        -- Refresh current active Primary IO in case it changed before decision
        DECLARE @live_primary_io INT = (
          SELECT TOP 1 a.officer_id
          FROM dbo.case_assignments a
          WHERE a.case_id = @case_id AND a.assignment_type = 'Primary' AND a.end_date IS NULL
          ORDER BY a.assignment_id DESC
        );
        IF @live_primary_io IS NOT NULL AND @final_to_io = @live_primary_io
          THROW 50410, 'Incoming Investigation Officer is already the current active Primary IO on this case.', 1;

        DECLARE @to_rank TINYINT, @to_status VARCHAR(20), @to_name VARCHAR(100);
        SELECT @to_rank = rk.rank_level, @to_status = o.duty_status, @to_name = o.full_name
        FROM dbo.officers o
        JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
        WHERE o.officer_id = @final_to_io;

        IF @to_status IS NULL OR @to_status <> 'Active'
          THROW 50415, 'Incoming Primary IO must exist and have Active duty status.', 1;

        -- Enforce Pakistani Investigation Officer & Murder / serious-offence rank rules
        IF @to_rank < 3
          THROW 50415, 'Incoming Investigation Officer must hold rank ASI (level 3) or above.', 1;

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

        -- Atomically close old active Primary IO assignment (never DELETE)
        UPDATE dbo.case_assignments
        SET end_date = CASE WHEN start_date > @today THEN start_date ELSE @today END
        WHERE case_id = @case_id AND assignment_type = 'Primary' AND end_date IS NULL;

        -- If incoming officer held an active Support/Temporary Cover assignment on this case, close it cleanly first
        UPDATE dbo.case_assignments
        SET end_date = CASE WHEN start_date > @today THEN start_date ELSE @today END
        WHERE case_id = @case_id AND officer_id = @final_to_io AND end_date IS NULL;

        -- Insert new Primary IO assignment
        INSERT INTO dbo.case_assignments (case_id, officer_id, assigned_by, leave_id, assignment_type, start_date, end_date)
        VALUES (@case_id, @final_to_io, @decided_by, NULL, 'Primary', @today, NULL);

        -- Move unassigned case status to assigned if applicable
        IF @case_status_id IN (1, 9)
        BEGIN
          DECLARE @next_st INT = CASE WHEN @case_status_id = 1 THEN 2 ELSE 10 END;
          UPDATE dbo.cases SET status_id = @next_st WHERE case_id = @case_id;
        END;

        UPDATE dbo.investigation_transfers
        SET status        = 'Approved',
            from_officer_id = COALESCE(@live_primary_io, @from_io),
            to_officer_id = @final_to_io,
            decided_by    = @decided_by,
            decided_at    = @now,
            decision_note = LTRIM(RTRIM(@decision_note))
        WHERE transfer_id = @transfer_id;

        INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
        VALUES (
          @case_id,
          @decided_by,
          CASE WHEN @case_status_id IN (1, 9) THEN @case_status_id ELSE NULL END,
          CASE WHEN @case_status_id = 1 THEN 2 WHEN @case_status_id = 9 THEN 10 ELSE NULL END,
          CONCAT('Art. 18-A Transfer #', @tnum, ' APPROVED by ', @board, ' Board (', @dec_name, '): Primary IO transferred to ', @to_name, '. Note: ', LEFT(LTRIM(RTRIM(@decision_note)), 250))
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
      END;

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @decided_by);
      EXEC dbo.sp_write_audit @uid, 'DECIDE_INV_TRANSFER', 'investigation_transfers', @transfer_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
