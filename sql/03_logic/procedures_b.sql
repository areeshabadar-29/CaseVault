-- =====================================================================
-- procedures_b.sql  (Member B, extended in Phase 10 for Pakistani police authority)
-- Needs from A: dbo.fn_is_sho_or_above, dbo.sp_write_audit
-- =====================================================================

-- sp_assign_officer: gives an officer a Primary, Support or Temporary Cover assignment on a case.
-- Rules handled:
--   U14  only an SHO, SDPO, or senior command officer assigns (fn_is_sho_or_above)
--   U24  only an Active officer can be assigned
--   Phase 10 IO rank rules:
--     * Constable (1) and Head Constable (2) cannot be Primary IO (must be ASI >= 3) [50355]
--     * Serious categories (Murder, Kidnapping, Terrorism, Sexual Offence) require SI >= 4 [50356]
--     * Murder (PPC 302) cannot have an SI as sole IO: needs Inspector >= 5 or approved JIT/team with Inspector+ [50357]
--   U23  a new Primary replaces the old one: old assignment is ENDED (never deleted), all in one transaction
--   U29  concurrent command actions: the case row is locked
--   Open Unassigned (1) -> Open Assigned (2), and FIR Registered (9) -> Investigation Assigned (10)
CREATE OR ALTER PROCEDURE dbo.sp_assign_officer
  @case_id         INT,
  @officer_id      INT,
  @assignment_type VARCHAR(20),
  @start_date      DATE = NULL,
  @end_date        DATE = NULL,
  @assigned_by     INT,
  @leave_id        INT  = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
    SET @start_date = ISNULL(@start_date, @today);

    IF @assignment_type IS NULL OR @assignment_type NOT IN ('Primary', 'Support', 'Temporary Cover')
      THROW 50100, 'Assignment type must be Primary, Support or Temporary Cover.', 1;
    IF @end_date IS NOT NULL AND @end_date < @start_date
      THROW 50101, 'End date cannot be before the start date.', 1;
    IF dbo.fn_officer_can(@assigned_by, 'case.assign') = 0
       AND dbo.fn_officer_can(@assigned_by, 'case.reassign') = 0
      THROW 50102, 'Only an Active In-Charge Investigation, SHO, DSP Investigation, or SP Investigation with case.assign or case.reassign permission can assign officers to a case.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id)
      THROW 50103, 'Officer does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50104, 'Only an Active officer can be assigned (this officer is on leave, suspended or inactive).', 1;

    DECLARE @off_rank TINYINT = (
      SELECT r.rank_level FROM officers o JOIN ranks r ON r.rank_id = o.rank_id WHERE o.officer_id = @officer_id);

    -- Any Investigation Officer assignment (Primary, Support, or Temporary Cover) must be ASI (level 3) or above
    IF @off_rank < 3
      THROW 50355, 'An Investigation Officer must be an ASI or above; Constables and Head Constables cannot be assigned to investigate a case.', 1;

    BEGIN TRANSACTION;

    -- lock the case row (U29)
    DECLARE @status_id INT;
    SELECT @status_id = status_id
    FROM cases WITH (UPDLOCK, HOLDLOCK)
    WHERE case_id = @case_id;

    IF @status_id IS NULL
      THROW 50105, 'Case does not exist.', 1;
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF dbo.fn_officer_can_in_station(@assigned_by, 'case.assign', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@assigned_by, 'case.reassign', @case_st) = 0
      THROW 50361, 'Scope denied: you cannot assign officers to a case outside your station or sub-division.', 1;
    IF @status_id = 5
      THROW 50106, 'Case is Closed. Reopen it before assigning officers.', 1;

    -- Category-based rank rules for Primary IO
    IF @assignment_type = 'Primary'
    BEGIN
      DECLARE @cat_name VARCHAR(100), @is_serious BIT = 0, @has_murder_sec BIT = 0;
      SELECT TOP 1 @cat_name = cc.category_name, @is_serious = cc.is_serious
      FROM case_incidents ci
      JOIN incidents i ON i.incident_id = ci.incident_id
      JOIN crime_categories cc ON cc.category_id = i.category_id
      WHERE ci.case_id = @case_id AND ci.link_type = 'Original';

      IF EXISTS (
        SELECT 1
        FROM case_incidents ci
        JOIN firs f ON f.incident_id = ci.incident_id
        JOIN fir_sections fs ON fs.fir_id = f.fir_id
        JOIN legal_sections ls ON ls.section_id = fs.section_id
        WHERE ci.case_id = @case_id AND ls.law = 'PPC' AND ls.section_no = '302')
        SET @has_murder_sec = 1;

      -- Serious categories (Murder, Kidnapping, Terrorism, Sexual Offence) require SI (level 4) or above
      IF (@is_serious = 1 OR @has_murder_sec = 1) AND @off_rank < 4
        THROW 50356, 'Serious offences (Murder, Kidnapping, Terrorism, Sexual Offence) require a Primary IO of rank Sub-Inspector (SI) or above.', 1;

      -- Murder cannot have an SI as sole IO: needs Inspector (level 5) or above, or an approved JIT/team with Inspector+
      IF (@cat_name = 'Murder' OR @has_murder_sec = 1) AND @off_rank < 5
         AND NOT EXISTS (
           SELECT 1
           FROM case_teams ct
           JOIN officers tmo ON tmo.officer_id = ct.officer_id
           JOIN ranks tmr ON tmr.rank_id = tmo.rank_id
           WHERE ct.case_id = @case_id AND ct.is_current = 1 AND tmr.rank_level >= 5)
        THROW 50357, 'A Sub-Inspector cannot be the sole Investigation Officer on a Murder case. Assign an Inspector or above, or constitute an approved JIT/Specialized Team.', 1;
    END

    -- same officer twice on one case
    IF EXISTS (SELECT 1 FROM case_assignments
               WHERE case_id = @case_id AND officer_id = @officer_id AND end_date IS NULL)
      THROW 50107, 'This officer already has an active assignment on this case.', 1;

    -- leave link for Temporary Cover
    IF @assignment_type = 'Temporary Cover'
    BEGIN
      IF @leave_id IS NULL
        SELECT TOP 1 @leave_id = l.leave_id
        FROM officer_leaves l
        JOIN case_assignments ca ON ca.officer_id = l.officer_id
                                AND ca.case_id = @case_id
                                AND ca.end_date IS NULL
                                AND ca.assignment_type IN ('Primary', 'Support')
        WHERE @start_date BETWEEN l.from_date AND l.to_date
        ORDER BY l.from_date DESC;

      IF @leave_id IS NULL
        THROW 50108, 'Temporary Cover needs a leave: no officer on this case is on leave for that date.', 1;
      IF NOT EXISTS (SELECT 1 FROM officer_leaves WHERE leave_id = @leave_id)
        THROW 50109, 'Leave record does not exist.', 1;
    END
    ELSE IF @leave_id IS NOT NULL
      THROW 50110, 'Only Temporary Cover can be linked to a leave.', 1;

    -- U23: a new Primary replaces the current one (end it, do not delete)
    IF @assignment_type = 'Primary'
    BEGIN
      UPDATE case_assignments
      SET end_date = CASE WHEN start_date > @start_date THEN start_date ELSE @start_date END
      WHERE case_id = @case_id AND assignment_type = 'Primary' AND end_date IS NULL;
    END

    INSERT INTO case_assignments (case_id, officer_id, assigned_by, leave_id, assignment_type, start_date, end_date)
    VALUES (@case_id, @officer_id, @assigned_by, @leave_id, @assignment_type, @start_date, @end_date);
    DECLARE @assignment_id INT = SCOPE_IDENTITY();

    -- first Primary moves Open Unassigned (1) -> Open Assigned (2), or FIR Registered (9) -> Investigation Assigned (10)
    IF @assignment_type = 'Primary' AND @status_id IN (1, 9)
    BEGIN
      DECLARE @target_status INT = CASE WHEN @status_id = 1 THEN 2 ELSE 10 END;
      UPDATE cases SET status_id = @target_status WHERE case_id = @case_id;
      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @assigned_by, @status_id, @target_status, 'Primary Investigation Officer assigned.');
    END

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @assigned_by);
    EXEC dbo.sp_write_audit @user_id, 'ASSIGN_OFFICER', 'case_assignments', @assignment_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- =====================================================================
-- sp_mark_duplicate: marks an incident as a duplicate of an ORIGINAL incident.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_mark_duplicate
  @incident_id          INT,
  @original_incident_id INT,
  @reviewed_by          INT,
  @reason               VARCHAR(500)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF dbo.fn_officer_can(@reviewed_by, 'incident.review') = 0
      THROW 50120, 'Only an Active SHO with incident.review permission can mark an incident as a duplicate.', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0
      THROW 50121, 'A reason is required when marking a duplicate.', 1;
    IF @incident_id = @original_incident_id
      THROW 50122, 'An incident cannot be a duplicate of itself.', 1;

    BEGIN TRANSACTION;

    DECLARE @status INT, @orig_status INT, @orig_dup_of INT, @inc_st INT;

    SELECT @status = incident_status_id, @inc_st = station_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @incident_id;
    SELECT @orig_status = incident_status_id, @orig_dup_of = duplicate_of_incident_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @original_incident_id;

    IF @status IS NULL          THROW 50123, 'The incident does not exist.', 1;
    IF @orig_status IS NULL     THROW 50124, 'The original incident does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@reviewed_by, 'incident.review', @inc_st) = 0
      THROW 50361, 'Scope denied: SHO can only mark duplicates for incidents at their own station.', 1;
    IF @status = 3 OR EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = @incident_id)
      THROW 50125, 'This incident already has its own case, so it cannot be marked as a duplicate.', 1;
    IF @status = 4
      THROW 50126, 'This incident is already a duplicate. Review it again to reverse that first.', 1;
    IF @status = 6
      THROW 50127, 'Invalid reports are final and cannot be changed.', 1;
    IF @orig_dup_of IS NOT NULL OR @orig_status = 4
      THROW 50128, 'The original is itself a duplicate. Point to the real original instead (no duplicate chains).', 1;
    IF @orig_status = 6
      THROW 50129, 'The original report is Invalid, so nothing can be a duplicate of it.', 1;

    DECLARE @case_id INT, @case_status INT;
    SELECT TOP 1 @case_id = ci.case_id
    FROM case_incidents ci WHERE ci.incident_id = @original_incident_id
    ORDER BY CASE ci.link_type WHEN 'Original' THEN 0 ELSE 1 END;

    UPDATE incidents
    SET incident_status_id = 4,
        duplicate_of_incident_id = @original_incident_id,
        reviewed_by = @reviewed_by,
        reviewed_at = SYSDATETIME(),
        review_reason = @reason
    WHERE incident_id = @incident_id;

    IF @case_id IS NULL
    BEGIN
      IF @orig_status = 1
        UPDATE incidents SET incident_status_id = 2 WHERE incident_id = @original_incident_id;
    END
    ELSE
    BEGIN
      SELECT @case_status = status_id FROM cases WITH (UPDLOCK) WHERE case_id = @case_id;

      INSERT INTO case_incidents (case_id, incident_id, link_type)
      VALUES (@case_id, @incident_id, 'Duplicate Report');

      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @reviewed_by, NULL, NULL,
        CASE WHEN @case_status = 5
             THEN CONCAT('Duplicate report ', @incident_id, ' received after closure; SHO should consider reopening. ', @reason)
             ELSE CONCAT('Duplicate report ', @incident_id, ' linked to this case. ', @reason) END);
    END

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @reviewed_by);
    EXEC dbo.sp_write_audit @user_id, 'MARK_DUPLICATE', 'incidents', @incident_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- =====================================================================
-- sp_review_incident: the SHO's decision on an incident / complaint.
-- @outcome: 'Case Opened', 'Duplicate', 'No Investigation Required', 'Non-Cognizable (s.155)', 'Invalid'
-- Cognizable classification comes strictly from the legal sections, never from the complaint title.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_review_incident
  @incident_id              INT,
  @outcome                  VARCHAR(30),
  @reviewed_by              INT,
  @reason                   VARCHAR(500) = NULL,
  @duplicate_of_incident_id INT = NULL,
  @case_id                  INT = NULL OUTPUT,
  @station_id               INT = NULL,
  @section_ids              VARCHAR(200) = NULL,
  @fir_narrative            VARCHAR(1000) = NULL,
  @delay_reason             VARCHAR(500) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @case_id = NULL;

  BEGIN TRY
    IF dbo.fn_officer_can(@reviewed_by, 'incident.review') = 0
      THROW 50140, 'Only an Active SHO with incident.review permission can review an incident and authorize FIR registration.', 1;
    IF @outcome = 'Case Opened' AND dbo.fn_officer_can(@reviewed_by, 'fir.register') = 0
      THROW 50360, 'Permission denied: fir.register permission is required to register an FIR.', 1;
    IF @outcome IS NULL OR @outcome NOT IN ('Case Opened', 'Duplicate', 'No Investigation Required', 'Non-Cognizable (s.155)', 'Invalid')
      THROW 50141, 'Outcome must be Case Opened, Duplicate, No Investigation Required, Non-Cognizable (s.155) or Invalid.', 1;
    IF @outcome <> 'Case Opened' AND (@reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0)
      THROW 50142, 'A reason is required for this outcome.', 1;
    IF @outcome = 'Duplicate' AND @duplicate_of_incident_id IS NULL
      THROW 50143, 'Say which incident this is a duplicate of.', 1;

    -- Check legal sections before changing anything (classification strictly from legal sections, never complaint title)
    DECLARE @clean_secs VARCHAR(200) = NULLIF(LTRIM(RTRIM(@section_ids)), '');
    IF @clean_secs IS NOT NULL
    BEGIN
      IF @outcome <> 'Case Opened'
        THROW 50225, 'Legal sections can only be given when the outcome is Case Opened.', 1;
      IF EXISTS (SELECT 1 FROM STRING_SPLIT(@clean_secs, ',') s
                 WHERE TRY_CAST(LTRIM(RTRIM(s.value)) AS INT) IS NULL
                    OR NOT EXISTS (SELECT 1 FROM legal_sections l
                                   WHERE l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)))
        THROW 50221, 'One of the legal section ids does not exist.', 1;
      IF NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@clean_secs, ',') s
                     JOIN legal_sections l ON l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
                     WHERE l.is_cognizable = 1)
        THROW 50222, 'Every section given is non-cognizable. Police cannot register an FIR for these without a Magistrate''s order. Record it in the daily register (s.155) instead.', 1;
    END
    ELSE IF @outcome = 'Case Opened'
    BEGIN
      IF NOT EXISTS (SELECT 1 FROM dbo.incident_sections WHERE incident_id = @incident_id)
        THROW 50601, 'At least one cognizable legal section (CrPC Second Schedule) must be attached before registering an FIR under CrPC s.154.', 1;
      IF NOT EXISTS (SELECT 1 FROM dbo.incident_sections ins
                     JOIN dbo.legal_sections l ON l.section_id = ins.section_id
                     WHERE ins.incident_id = @incident_id AND l.is_cognizable = 1)
        THROW 50222, 'Every section attached to this complaint is non-cognizable. Record it in the daily register under CrPC s.155 and refer to the Magistrate instead.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @status INT, @dup_of INT, @orig_inc_st INT;
    SELECT @status = incident_status_id, @dup_of = duplicate_of_incident_id, @orig_inc_st = station_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @incident_id;

    IF @status IS NULL THROW 50144, 'The incident does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@reviewed_by, 'incident.review', @orig_inc_st) = 0
      THROW 50361, 'Scope denied: SHO can only review incidents belonging to their own police station.', 1;
    IF @status = 6     THROW 50145, 'Invalid reports are final and cannot be reviewed again.', 1;
    IF @status = 3 OR EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = @incident_id AND link_type = 'Original')
      THROW 50146, 'This incident already has a case. Manage it through the case.', 1;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @reviewed_by);

    -- U11: SHO may correct the station during review
    IF @station_id IS NOT NULL
    BEGIN
      IF NOT EXISTS (SELECT 1 FROM police_stations WHERE station_id = @station_id)
        THROW 50148, 'The station does not exist.', 1;
      IF @station_id <> (SELECT station_id FROM incidents WHERE incident_id = @incident_id)
      BEGIN
        UPDATE incidents SET station_id = @station_id WHERE incident_id = @incident_id;
        EXEC dbo.sp_write_audit @user_id, 'CORRECT_STATION', 'incidents', @incident_id;
      END
    END

    -- U5: reverse an earlier (mistaken) duplicate decision
    IF @status = 4
    BEGIN
      IF @outcome = 'Duplicate' AND @duplicate_of_incident_id = @dup_of
        THROW 50147, 'It is already marked as a duplicate of that incident.', 1;

      DECLARE @old_case INT = (SELECT TOP 1 case_id FROM case_incidents
                               WHERE incident_id = @incident_id AND link_type = 'Duplicate Report');
      IF @old_case IS NOT NULL
      BEGIN
        DELETE FROM case_incidents WHERE incident_id = @incident_id AND link_type = 'Duplicate Report';
        INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
        VALUES (@old_case, @reviewed_by, NULL, NULL,
                CONCAT('Report ', @incident_id, ' was wrongly marked a duplicate and has been unlinked from this case.'));
      END
      UPDATE incidents SET duplicate_of_incident_id = NULL, incident_status_id = 2
      WHERE incident_id = @incident_id;
      EXEC dbo.sp_write_audit @user_id, 'REVERSE_DUPLICATE', 'incidents', @incident_id;
      SET @status = 2;
    END

    IF @outcome = 'Duplicate'
    BEGIN
      EXEC dbo.sp_mark_duplicate @incident_id, @duplicate_of_incident_id, @reviewed_by, @reason;
    END
    ELSE IF @outcome = 'Case Opened'
    BEGIN
      DECLARE @inc_station INT, @inc_cat INT, @sho_id INT, @prio VARCHAR(20);
      SELECT @inc_station = station_id, @inc_cat = category_id FROM incidents WHERE incident_id = @incident_id;
      SELECT @sho_id = sho_officer_id FROM police_stations WHERE station_id = @inc_station;
      SET @prio = CASE WHEN @inc_cat IN (7, 9) THEN 'Critical' WHEN @inc_cat IN (2, 8, 10) THEN 'High' ELSE 'Normal' END;

      INSERT INTO cases (status_id, created_by, priority, sho_officer_id)
      VALUES (1, @reviewed_by, @prio, COALESCE(@sho_id, @reviewed_by));
      SET @case_id = SCOPE_IDENTITY();

      INSERT INTO case_incidents (case_id, incident_id, link_type) VALUES (@case_id, @incident_id, 'Original');

      INSERT INTO case_incidents (case_id, incident_id, link_type)
      SELECT @case_id, d.incident_id, 'Duplicate Report'
      FROM incidents d
      WHERE d.duplicate_of_incident_id = @incident_id
        AND NOT EXISTS (SELECT 1 FROM case_incidents x WHERE x.incident_id = d.incident_id);

      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @reviewed_by, NULL, 1, CONCAT('Case opened and FIR registered under SHO authority from incident ', @incident_id, '.'));

      UPDATE incidents
      SET incident_status_id = 3, reviewed_by = @reviewed_by, reviewed_at = SYSDATETIME(),
          review_reason = @reason, is_cognizable = 1
      WHERE incident_id = @incident_id;

      DECLARE @fir_station INT, @fir_by INT, @fir_reported DATETIME2(0), @fir_time DATETIME2(0),
              @fir_no INT, @fir_id INT;
      SELECT @fir_station = station_id, @fir_by = reported_by, @fir_reported = reported_at
      FROM incidents WHERE incident_id = @incident_id;

      IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @fir_by AND station_id = @fir_station)
      BEGIN
        IF EXISTS (SELECT 1 FROM officers WHERE officer_id = @reviewed_by AND station_id = @fir_station)
          SET @fir_by = @reviewed_by;
        ELSE
          SET @fir_by = (SELECT TOP 1 officer_id FROM officers
                         WHERE station_id = @fir_station ORDER BY rank_id DESC, officer_id);
      END
      IF @fir_by IS NULL
        THROW 50224, 'The station has no officer who can register the FIR.', 1;

      SET @fir_time = CASE WHEN SYSDATETIME() < @fir_reported THEN @fir_reported ELSE SYSDATETIME() END;

      SELECT @fir_no = ISNULL(MAX(fir_no), 0) + 1
      FROM firs WITH (UPDLOCK, HOLDLOCK)
      WHERE station_id = @fir_station AND fir_year = YEAR(@fir_time);

      DECLARE @clean_delay VARCHAR(500) = NULLIF(LTRIM(RTRIM(@delay_reason)), '');
      INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative, delay_reason)
      VALUES (@fir_station, @incident_id, @fir_by, @fir_no, @fir_time,
              ISNULL(NULLIF(LTRIM(RTRIM(@fir_narrative)), ''),
                     CONCAT('FIR registered under CrPC s.154 on review of incident ', @incident_id, '.')),
              @clean_delay);
      SET @fir_id = SCOPE_IDENTITY();

      IF @clean_secs IS NOT NULL
        INSERT INTO fir_sections (fir_id, section_id)
        SELECT DISTINCT @fir_id, TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
        FROM STRING_SPLIT(@clean_secs, ',') s;
      ELSE
        INSERT INTO fir_sections (fir_id, section_id)
        SELECT DISTINCT @fir_id, section_id FROM dbo.incident_sections WHERE incident_id = @incident_id;

      EXEC dbo.sp_write_audit @user_id, 'OPEN_CASE', 'cases', @case_id;
      EXEC dbo.sp_write_audit @user_id, 'REGISTER_FIR', 'firs', @fir_id;
    END
    ELSE
    BEGIN
      -- 'No Investigation Required' / 'Non-Cognizable (s.155)' goes to the daily register (v_daily_register)
      DECLARE @is_daily BIT = CASE WHEN @outcome IN ('No Investigation Required', 'Non-Cognizable (s.155)') THEN 1 ELSE 0 END;
      UPDATE incidents
      SET incident_status_id = CASE WHEN @is_daily = 1 THEN 5 ELSE 6 END,
          reviewed_by = @reviewed_by, reviewed_at = SYSDATETIME(), review_reason = @reason,
          is_cognizable = CASE WHEN @outcome = 'Non-Cognizable (s.155)' THEN 0 ELSE is_cognizable END,
          referred_to_magistrate = CASE WHEN @is_daily = 1 THEN 1 ELSE referred_to_magistrate END,
          referred_court_id = CASE WHEN @is_daily = 1 THEN COALESCE(referred_court_id, 1) ELSE referred_court_id END,
          daily_register_no = CASE WHEN @is_daily = 1 THEN COALESCE(daily_register_no, CONCAT('DD-', YEAR(SYSDATETIME()), '-', @incident_id)) ELSE daily_register_no END
      WHERE incident_id = @incident_id;

      EXEC dbo.sp_write_audit @user_id, 'REVIEW_INCIDENT', 'incidents', @incident_id;
    END

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- Phase 3: add a legal section to an existing FIR
CREATE OR ALTER PROCEDURE dbo.sp_add_fir_section
  @fir_id     INT,
  @section_id INT,
  @officer_id INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'fir.register') = 0
      THROW 50226, 'Only an Active SHO with fir.register permission can add a section to an FIR.', 1;
    DECLARE @fir_st INT = (SELECT station_id FROM firs WHERE fir_id = @fir_id);
    IF @fir_st IS NULL
      THROW 50227, 'The FIR does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'fir.register', @fir_st) = 0
      THROW 50361, 'Scope denied: SHO can only amend sections on FIRs at their own police station.', 1;
    IF NOT EXISTS (SELECT 1 FROM legal_sections WHERE section_id = @section_id)
      THROW 50221, 'The legal section does not exist.', 1;
    IF EXISTS (SELECT 1 FROM fir_sections WHERE fir_id = @fir_id AND section_id = @section_id)
      THROW 50223, 'This section is already on the FIR.', 1;

    INSERT INTO fir_sections (fir_id, section_id) VALUES (@fir_id, @section_id);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'ADD_FIR_SECTION', 'firs', @fir_id;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- =====================================================================
-- sp_link_related_cases: records that two cases are related (same suspect, same method, ...).
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_link_related_cases
  @case_id_1          INT,
  @case_id_2          INT,
  @relationship_type  VARCHAR(30),
  @relationship_status VARCHAR(20),
  @identified_by      INT,
  @approved_by        INT = NULL,
  @reason             VARCHAR(500)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @case_id_1 = @case_id_2
      THROW 50160, 'A case cannot be related to itself.', 1;
    IF @relationship_status NOT IN ('Suspected', 'Confirmed', 'Disproved')
      THROW 50161, 'Status must be Suspected, Confirmed or Disproved.', 1;
    IF @relationship_type IS NULL OR LEN(LTRIM(RTRIM(@relationship_type))) = 0
      THROW 50162, 'Say what kind of relationship this is (for example Same Suspect).', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0
      THROW 50163, 'A reason is required.', 1;
    IF dbo.fn_officer_can(@identified_by, 'case.link') = 0
       AND dbo.fn_officer_can(@identified_by, 'case.status') = 0
       AND dbo.fn_officer_can(@identified_by, 'case.reassign') = 0
      THROW 50164, 'Only an Active officer with case.link permission (IO, In-Charge Investigation, SHO, DSP Investigation, or SP Investigation) can raise a relationship.', 1;
    IF @relationship_status IN ('Confirmed', 'Disproved')
       AND (@approved_by IS NULL
            OR (dbo.fn_officer_can(@approved_by, 'case.status') = 0 AND dbo.fn_officer_can(@approved_by, 'case.reassign') = 0))
      THROW 50165, 'Confirming or disproving a relationship needs an Active In-Charge Investigation, SHO, DSP Investigation, or SP Investigation.', 1;

    DECLARE @lo INT = (SELECT LEAST(@case_id_1, @case_id_2));
    DECLARE @hi INT = (SELECT GREATEST(@case_id_1, @case_id_2));

    BEGIN TRANSACTION;

    DECLARE @found INT = 0;
    SELECT @found = COUNT(*) FROM (
      SELECT TOP 2 case_id FROM cases WITH (UPDLOCK, HOLDLOCK)
      WHERE case_id IN (@lo, @hi) ORDER BY case_id) x;
    IF @found <> 2
      THROW 50166, 'One of the cases does not exist.', 1;

    DECLARE @rel_id INT, @old_status VARCHAR(20);
    SELECT @rel_id = relationship_id, @old_status = relationship_status
    FROM case_relationships
    WHERE case_id_1 = @lo AND case_id_2 = @hi AND relationship_type = @relationship_type;

    IF @rel_id IS NULL
    BEGIN
      INSERT INTO case_relationships
        (case_id_1, case_id_2, identified_by, approved_by, relationship_type, relationship_status, reason)
      VALUES (@lo, @hi, @identified_by,
              CASE WHEN @relationship_status = 'Suspected' THEN NULL ELSE @approved_by END,
              @relationship_type, @relationship_status, @reason);
      SET @rel_id = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
      IF @old_status = @relationship_status
        THROW 50167, 'This relationship already has that status.', 1;
      IF @old_status = 'Confirmed'
        THROW 50168, 'A confirmed relationship cannot be changed back.', 1;
      IF @old_status = 'Disproved'
         AND dbo.fn_officer_can(ISNULL(@approved_by, -1), 'case.status') = 0
         AND dbo.fn_officer_can(ISNULL(@approved_by, -1), 'case.reassign') = 0
        THROW 50169, 'Only an Active In-Charge Investigation, SHO, DSP Investigation, or SP Investigation can revisit a disproved relationship.', 1;

      UPDATE case_relationships
      SET relationship_status = @relationship_status,
          approved_by = CASE WHEN @relationship_status = 'Suspected' THEN NULL ELSE @approved_by END,
          reason = @reason
      WHERE relationship_id = @rel_id;
    END

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    SELECT c, @identified_by, NULL, NULL,
           CONCAT('Related to case ', CASE WHEN c = @lo THEN @hi ELSE @lo END, ' (',
                  @relationship_type, ', ', @relationship_status, '). ', @reason)
    FROM (VALUES (@lo), (@hi)) AS v(c);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts
                            WHERE officer_id = ISNULL(@approved_by, @identified_by));
    EXEC dbo.sp_write_audit @user_id, 'LINK_CASES', 'case_relationships', @rel_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- =====================================================================
-- sp_change_case_status: moves a case along its life cycle (supports both legacy 1..6 and Pakistani 7..19 statuses).
-- Only SHO, SDPO, SP or DPO/CPO can close or reopen a case, and only after a recorded final outcome.
-- Cancellation / Untraced recommendations require Magistrate acceptance before closing.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_change_case_status
  @case_id         INT,
  @new_status      VARCHAR(40),
  @changed_by      INT,
  @note            VARCHAR(1000),
  @closure_outcome VARCHAR(30) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @note IS NULL OR LEN(LTRIM(RTRIM(@note))) = 0
      THROW 50180, 'A note explaining the change is required.', 1;

    DECLARE @new_id INT = (SELECT status_id FROM case_statuses WHERE status_name = @new_status);
    IF @new_id IS NULL
      THROW 50181, 'Unknown case status.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @changed_by AND duty_status = 'Active')
      THROW 50182, 'Only an Active officer can change a case status.', 1;

    BEGIN TRANSACTION;

    DECLARE @old_id INT;
    SELECT @old_id = status_id FROM cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id;

    IF @old_id IS NULL
      THROW 50183, 'Case does not exist.', 1;
    IF @old_id = @new_id
      THROW 50184, 'The case already has that status.', 1;

    -- Separate whole-case status from individual suspect bail status
    IF @new_id IN (15, 16)
      THROW 50620, 'Case status cannot be set to Bail Granted or Bail Rejected. Record bail outcomes per individual suspect in bail_records.', 1;

    -- Separate police status transitions from prosecution- and court-controlled workflow stages
    IF @new_id IN (20, 21, 22, 23, 24, 25, 26, 27)
      THROW 50621, 'Prosecution and judicial outcomes (Under Prosecution Scrutiny, Returned by Prosecutor, Challan Filed in Court, Under Trial, Cancelled by Magistrate, Acquitted, Convicted, Disposed by Court) cannot be selected as ordinary police status changes. Use the statutory prosecution, court-filing, or judicial-disposition workflow.', 1;

    -- Allowed transitions (legacy 1..6 + Pakistani police stages; Closed(5)/terminal court statuses can ONLY move to Reopened(6))
    DECLARE @allowed BIT = 0;
    IF @old_id IN (5, 24, 25, 26, 27) AND @new_id = 6 SET @allowed = 1;
    ELSE IF @old_id = 1 AND @new_id IN (5, 9) SET @allowed = 1;
    ELSE IF @old_id = 2 AND @new_id IN (3, 4, 5, 11) SET @allowed = 1;
    ELSE IF @old_id = 3 AND @new_id IN (4, 5, 11, 12, 13, 14, 17, 18, 19) SET @allowed = 1;
    ELSE IF @old_id = 4 AND @new_id IN (3, 5, 11, 12, 13, 14, 17, 18, 19) SET @allowed = 1;
    ELSE IF @old_id = 6 AND @new_id IN (3, 4, 5, 10, 11, 12, 13, 14, 17, 18, 19) SET @allowed = 1;
    ELSE IF @old_id = 7 AND @new_id IN (8, 5) SET @allowed = 1;
    ELSE IF @old_id = 8 AND @new_id IN (9, 5) SET @allowed = 1;
    ELSE IF @old_id = 9 AND @new_id IN (10, 5) SET @allowed = 1;
    ELSE IF @old_id = 10 AND @new_id IN (11, 3, 4, 5) SET @allowed = 1;
    ELSE IF @old_id IN (11, 12, 13, 14, 15, 16) AND @new_id IN (4, 5, 11, 12, 13, 14, 17, 18, 19) SET @allowed = 1;
    ELSE IF @old_id IN (17, 20, 21, 22, 23) AND @new_id IN (11, 14, 18, 19, 23, 5) SET @allowed = 1;
    ELSE IF @old_id = 18 AND @new_id IN (6, 11, 5) SET @allowed = 1; -- Untraced stays reopenable on new evidence
    ELSE IF @old_id = 19 AND @new_id IN (11, 5) SET @allowed = 1;

    IF @allowed = 0
      THROW 50185, 'That status change is not allowed from the current status.', 1;

    -- Who may perform the transition (enforced via fn_officer_can_in_station)
    DECLARE @chg_st INT = dbo.fn_case_station_id(@case_id);
    IF @new_id IN (5, 6)
    BEGIN
      IF dbo.fn_officer_can(@changed_by, 'case.close') = 0
        THROW 50186, 'Only an Active SHO or SP Investigation with case.close permission can close or reopen a case.', 1;
      IF dbo.fn_officer_can_in_station(@changed_by, 'case.close', @chg_st) = 0
        THROW 50361, 'Scope denied: you cannot close or reopen a case outside your station or sub-division.', 1;
    END
    ELSE
    BEGIN
      IF dbo.fn_officer_can_in_station(@changed_by, 'case.status', @chg_st) = 0
         AND NOT (dbo.fn_officer_can(@changed_by, 'case.update_diary') = 1 AND dbo.fn_has_active_assignment(@changed_by, @case_id) = 1)
        THROW 50187, 'Only an in-scope SHO (case.status) or an IO assigned to this case (case.update_diary) can make this change.', 1;
    END

    IF @new_id IN (3, 11) AND NOT EXISTS (SELECT 1 FROM case_assignments
                                          WHERE case_id = @case_id AND assignment_type = 'Primary' AND end_date IS NULL)
      THROW 50188, 'The case needs an active Primary Investigation Officer before investigation can proceed.', 1;

    IF @new_id <> 5 AND @closure_outcome IS NOT NULL
      THROW 50189, 'A closure outcome only applies when closing a case.', 1;

    IF @new_id = 5
    BEGIN
      IF @closure_outcome IS NULL OR @closure_outcome NOT IN ('Solved', 'Unsolved', 'Withdrawn', 'Insufficient Evidence')
        THROW 50190, 'Closing needs an outcome: Solved, Unsolved, Withdrawn or Insufficient Evidence.', 1;
      IF NOT EXISTS (SELECT 1 FROM investigation_updates WHERE case_id = @case_id)
        THROW 50191, 'Case cannot be closed: it has no investigation updates.', 1;
      IF dbo.fn_case_has_open_evidence(@case_id) = 1
        THROW 50192, 'Case cannot be closed: some evidence has no final disposition.', 1;
      IF NOT EXISTS (SELECT 1 FROM final_reports
                     WHERE case_id = @case_id AND is_current = 1
                       AND approved_at IS NOT NULL
                       AND court_submitted_at IS NOT NULL
                       AND prosecution_status = 'Filed in Court'
                       AND magistrate_decision <> 'Rejected')
        THROW 50301, 'Case cannot be closed: it requires an SP/DIG-approved s.173 final report scrutinized by the Public Prosecutor and formally filed in court.', 1;

      -- Cancellation / Untraced / Insufficient Evidence reports require a recorded Magistrate Acceptance before closing
      IF (@old_id IN (18, 19)
          OR EXISTS (SELECT 1 FROM final_reports
                     WHERE case_id = @case_id AND is_current = 1
                       AND report_type IN ('Cancellation', 'Cancellation Recommended', 'Untraced', 'Insufficient Evidence', 'Insufficient Evidence Against a Suspect')))
         AND NOT EXISTS (SELECT 1 FROM final_reports
                         WHERE case_id = @case_id AND is_current = 1 AND magistrate_decision = 'Accepted')
        THROW 50365, 'Cancellation, Untraced, or Insufficient Evidence closure requires a recorded Magistrate Acceptance order first.', 1;

      IF EXISTS (SELECT 1 FROM custody_records c JOIN case_participants p ON p.participant_id = c.participant_id
                 WHERE p.case_id = @case_id AND c.status = 'In Custody')
        THROW 50302, 'Case cannot be closed: a suspect is still in custody.', 1;

      -- close: end every active assignment (never deleted)
      UPDATE case_assignments
      SET end_date = CASE WHEN start_date > CAST(SYSDATETIME() AS DATE) THEN start_date
                          ELSE CAST(SYSDATETIME() AS DATE) END
      WHERE case_id = @case_id AND end_date IS NULL;
    END

    -- Reopening makes the old final report history; a new one is needed before closing again
    IF @new_id = 6
      UPDATE final_reports SET is_current = 0 WHERE case_id = @case_id AND is_current = 1;

    UPDATE cases
    SET status_id = @new_id,
        closed_at = CASE WHEN @new_id = 5 THEN SYSDATETIME() WHEN @new_id = 6 THEN NULL ELSE closed_at END,
        closure_outcome = CASE WHEN @new_id = 5 THEN @closure_outcome WHEN @new_id = 6 THEN NULL ELSE closure_outcome END
    WHERE case_id = @case_id;

    INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @changed_by, @old_id, @new_id, @note);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @changed_by);
    EXEC dbo.sp_write_audit @user_id, 'CHANGE_CASE_STATUS', 'cases', @case_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
