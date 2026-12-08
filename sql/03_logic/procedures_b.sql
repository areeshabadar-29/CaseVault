-- =====================================================================
-- procedures_b.sql  (Member B)
-- Needs from A: dbo.fn_is_supervisor, dbo.sp_write_audit
-- =====================================================================

-- sp_assign_officer: gives an officer a Primary, Support or Temporary Cover assignment on a case.
-- Argument order matches A's note: (case, officer, type, start, end, assigned_by) + optional leave_id.
-- Rules handled:
--   U14  only a supervisor assigns (fn_is_supervisor)
--   U24  only an Active officer can be assigned
--   U23  a new Primary replaces the old one: old assignment is ENDED (never deleted), all in one transaction
--   U29  two supervisors at once: the case row is locked, the second waits, then sees the first result
--   U35  cover from another station is allowed (no station check)
--   closed cases cannot get new assignments (reopen first with sp_change_case_status)
--   Open Unassigned -> Open Assigned automatically when a Primary is assigned (and an update row is written)
CREATE OR ALTER PROCEDURE dbo.sp_assign_officer
  @case_id         INT,
  @officer_id      INT,
  @assignment_type VARCHAR(20),
  @start_date      DATE = NULL,          -- default: today
  @end_date        DATE = NULL,          -- NULL = until further notice
  @assigned_by     INT,                  -- must be a supervisor
  @leave_id        INT  = NULL           -- Temporary Cover only; looked up automatically if left NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
    SET @start_date = ISNULL(@start_date, @today);

    -- ---- checks that need no locking ----
    IF @assignment_type IS NULL OR @assignment_type NOT IN ('Primary', 'Support', 'Temporary Cover')
      THROW 50100, 'Assignment type must be Primary, Support or Temporary Cover.', 1;
    IF @end_date IS NOT NULL AND @end_date < @start_date
      THROW 50101, 'End date cannot be before the start date.', 1;
    IF dbo.fn_is_supervisor(@assigned_by) = 0
      THROW 50102, 'Only a supervisor can assign officers to a case.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id)
      THROW 50103, 'Officer does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50104, 'Only an Active officer can be assigned (this officer is on leave, suspended or inactive).', 1;
    -- Phase 6: a Primary investigator must be a Sub-Inspector or above (rank id 4)
    IF @assignment_type = 'Primary' AND NOT EXISTS (
         SELECT 1 FROM officers o JOIN ranks r ON r.rank_id = o.rank_id
         WHERE o.officer_id = @officer_id
           AND r.rank_level >= (SELECT rank_level FROM ranks WHERE rank_id = 4))
      THROW 50300, 'A Primary investigator must be a Sub-Inspector or above.', 1;

    BEGIN TRANSACTION;

    -- ---- lock the case row (U29) ----
    DECLARE @status_id INT;
    SELECT @status_id = status_id
    FROM cases WITH (UPDLOCK, HOLDLOCK)
    WHERE case_id = @case_id;

    IF @status_id IS NULL
      THROW 50105, 'Case does not exist.', 1;
    IF @status_id = 5
      THROW 50106, 'Case is Closed. Reopen it before assigning officers.', 1;

    -- same officer twice on one case
    IF EXISTS (SELECT 1 FROM case_assignments
               WHERE case_id = @case_id AND officer_id = @officer_id AND end_date IS NULL)
      THROW 50107, 'This officer already has an active assignment on this case.', 1;

    -- ---- leave link for Temporary Cover ----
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

    -- ---- U23: a new Primary replaces the current one (end it, do not delete) ----
    IF @assignment_type = 'Primary'
    BEGIN
      UPDATE case_assignments
      SET end_date = CASE WHEN start_date > @start_date THEN start_date ELSE @start_date END
      WHERE case_id = @case_id AND assignment_type = 'Primary' AND end_date IS NULL;
    END

    INSERT INTO case_assignments (case_id, officer_id, assigned_by, leave_id, assignment_type, start_date, end_date)
    VALUES (@case_id, @officer_id, @assigned_by, @leave_id, @assignment_type, @start_date, @end_date);
    DECLARE @assignment_id INT = SCOPE_IDENTITY();

    -- ---- first Primary moves the case Open Unassigned (1) -> Open Assigned (2) ----
    IF @assignment_type = 'Primary' AND @status_id = 1
    BEGIN
      UPDATE cases SET status_id = 2 WHERE case_id = @case_id;
      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @assigned_by, 1, 2, 'Primary investigator assigned.');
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
-- Rules handled:
--   U4   original must not itself be a duplicate (no chains)
--   U15  an incident that already has its own case cannot become a duplicate
--   U14  only a supervisor decides
--   situation 1: original has no case yet  -> only the incident is marked, original moves to Under Review
--   situation 2: original has an open case -> duplicate is linked to that case ('Duplicate Report') + note
--   situation 3: original's case is Closed -> still linked, note tells the supervisor to consider reopening
--   U11  duplicates from another station are allowed
--   Nothing is deleted. Needs a reason.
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
    IF dbo.fn_is_supervisor(@reviewed_by) = 0
      THROW 50120, 'Only a supervisor can mark an incident as a duplicate.', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0
      THROW 50121, 'A reason is required when marking a duplicate.', 1;
    IF @incident_id = @original_incident_id
      THROW 50122, 'An incident cannot be a duplicate of itself.', 1;

    BEGIN TRANSACTION;

    DECLARE @status INT, @orig_status INT, @orig_dup_of INT;

    SELECT @status = incident_status_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @incident_id;
    SELECT @orig_status = incident_status_id, @orig_dup_of = duplicate_of_incident_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @original_incident_id;

    IF @status IS NULL          THROW 50123, 'The incident does not exist.', 1;
    IF @orig_status IS NULL     THROW 50124, 'The original incident does not exist.', 1;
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

    -- the original's case (if any)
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
      -- situation 1: no case yet; make sure someone still decides on the original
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
             THEN CONCAT('Duplicate report ', @incident_id, ' received after closure; supervisor should consider reopening. ', @reason)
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
-- sp_review_incident: the supervisor's decision on an incident.
-- @outcome: 'Case Opened', 'Duplicate', 'No Investigation Required', 'Invalid'
-- Rules handled:
--   U14  supervisor only        U7   a "No Investigation Required" incident can be re-reviewed later
--   U5   a mistaken Duplicate can be reversed by reviewing it again (link removed, audited, note left on the case)
--   Invalid is final. An incident that already has a case cannot be reviewed again.
--   Reason is required for every outcome except Case Opened.
--   Case Opened: creates the case (Open Unassigned) at the incident's station and also links any
--                incidents already marked as duplicates of this one.
--   Duplicate:   needs @duplicate_of_incident_id and is handed to sp_mark_duplicate.
--   U11:         optional @station_id corrects the incident's station (audited CORRECT_STATION) before the decision is applied.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_review_incident
  @incident_id              INT,
  @outcome                  VARCHAR(30),
  @reviewed_by              INT,
  @reason                   VARCHAR(500) = NULL,
  @duplicate_of_incident_id INT = NULL,
  @case_id                  INT = NULL OUTPUT,     -- the new case when the outcome is Case Opened
  @station_id               INT = NULL,            -- U11: optional, corrects the incident's station during review
  @section_ids              VARCHAR(200) = NULL,   -- Phase 3: legal section ids for the FIR, e.g. '1,5' (Case Opened only)
  @fir_narrative            VARCHAR(1000) = NULL   -- Phase 3: FIR text; a default sentence is used if empty
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @case_id = NULL;

  BEGIN TRY
    IF dbo.fn_is_supervisor(@reviewed_by) = 0
      THROW 50140, 'Only a supervisor can review an incident.', 1;
    IF @outcome IS NULL OR @outcome NOT IN ('Case Opened', 'Duplicate', 'No Investigation Required', 'Invalid')
      THROW 50141, 'Outcome must be Case Opened, Duplicate, No Investigation Required or Invalid.', 1;
    IF @outcome <> 'Case Opened' AND (@reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0)
      THROW 50142, 'A reason is required for this outcome.', 1;
    IF @outcome = 'Duplicate' AND @duplicate_of_incident_id IS NULL
      THROW 50143, 'Say which incident this is a duplicate of.', 1;

    -- Phase 3: check the FIR sections before anything is changed
    IF @section_ids IS NOT NULL
    BEGIN
      IF @outcome <> 'Case Opened'
        THROW 50225, 'Legal sections can only be given when the outcome is Case Opened.', 1;
      IF EXISTS (SELECT 1 FROM STRING_SPLIT(@section_ids, ',') s
                 WHERE TRY_CAST(LTRIM(RTRIM(s.value)) AS INT) IS NULL
                    OR NOT EXISTS (SELECT 1 FROM legal_sections l
                                   WHERE l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)))
        THROW 50221, 'One of the legal section ids does not exist.', 1;
      IF NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@section_ids, ',') s
                     JOIN legal_sections l ON l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
                     WHERE l.is_cognizable = 1)
        THROW 50222, 'Every section given is non-cognizable. Police cannot register an FIR for these without a magistrate''s order. Record it in the daily register instead.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @status INT, @dup_of INT;
    SELECT @status = incident_status_id, @dup_of = duplicate_of_incident_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @incident_id;

    IF @status IS NULL THROW 50144, 'The incident does not exist.', 1;
    IF @status = 6     THROW 50145, 'Invalid reports are final and cannot be reviewed again.', 1;
    IF @status = 3 OR EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = @incident_id AND link_type = 'Original')
      THROW 50146, 'This incident already has a case. Manage it through the case.', 1;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @reviewed_by);

    -- U11: the supervisor may correct the station during review (the case takes its station from this incident)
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
      INSERT INTO cases (status_id, created_by) VALUES (1, @reviewed_by);
      SET @case_id = SCOPE_IDENTITY();

      INSERT INTO case_incidents (case_id, incident_id, link_type) VALUES (@case_id, @incident_id, 'Original');

      -- incidents earlier marked as duplicates of this one now join the case
      INSERT INTO case_incidents (case_id, incident_id, link_type)
      SELECT @case_id, d.incident_id, 'Duplicate Report'
      FROM incidents d
      WHERE d.duplicate_of_incident_id = @incident_id
        AND NOT EXISTS (SELECT 1 FROM case_incidents x WHERE x.incident_id = d.incident_id);

      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @reviewed_by, NULL, 1, CONCAT('Case opened from incident ', @incident_id, '.'));

      UPDATE incidents
      SET incident_status_id = 3, reviewed_by = @reviewed_by, reviewed_at = SYSDATETIME(),
          review_reason = @reason
      WHERE incident_id = @incident_id;

      -- Phase 3: register the FIR (the incident must already be 'Case Opened', see trg_firs_rules)
      DECLARE @fir_station INT, @fir_by INT, @fir_reported DATETIME2(0), @fir_time DATETIME2(0),
              @fir_no INT, @fir_id INT;
      SELECT @fir_station = station_id, @fir_by = reported_by, @fir_reported = reported_at
      FROM incidents WHERE incident_id = @incident_id;

      -- the FIR is registered by an officer of the incident's station:
      -- the officer who took the report, else the reviewer, else the most senior officer of that station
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

      -- next FIR number of this station in this year (locked so two reviews cannot take the same number)
      SELECT @fir_no = ISNULL(MAX(fir_no), 0) + 1
      FROM firs WITH (UPDLOCK, HOLDLOCK)
      WHERE station_id = @fir_station AND fir_year = YEAR(@fir_time);

      INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
      VALUES (@fir_station, @incident_id, @fir_by, @fir_no, @fir_time,
              ISNULL(NULLIF(LTRIM(RTRIM(@fir_narrative)), ''),
                     CONCAT('FIR registered on review of incident ', @incident_id, '.')));
      SET @fir_id = SCOPE_IDENTITY();

      IF @section_ids IS NOT NULL
        INSERT INTO fir_sections (fir_id, section_id)
        SELECT DISTINCT @fir_id, TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
        FROM STRING_SPLIT(@section_ids, ',') s;

      EXEC dbo.sp_write_audit @user_id, 'OPEN_CASE', 'cases', @case_id;
      EXEC dbo.sp_write_audit @user_id, 'REGISTER_FIR', 'firs', @fir_id;
    END
    ELSE
    BEGIN
      -- 'No Investigation Required' is the daily-register entry (see v_daily_register)
      UPDATE incidents
      SET incident_status_id = CASE @outcome WHEN 'No Investigation Required' THEN 5 ELSE 6 END,
          reviewed_by = @reviewed_by, reviewed_at = SYSDATETIME(), review_reason = @reason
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

-- Phase 3: add a legal section to an existing FIR (sections are often added later in real life)
CREATE OR ALTER PROCEDURE dbo.sp_add_fir_section
  @fir_id     INT,
  @section_id INT,
  @officer_id INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_is_supervisor(@officer_id) = 0
      THROW 50226, 'Only a supervisor can add a section to an FIR.', 1;
    IF NOT EXISTS (SELECT 1 FROM firs WHERE fir_id = @fir_id)
      THROW 50227, 'The FIR does not exist.', 1;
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
-- Rules handled:
--   the pair is stored once, smaller id first (LEAST / GREATEST), so (7,1) and (1,7) are the same link
--   Suspected: any Active officer can raise it
--   Confirmed / Disproved: need a supervisor in @approved_by (U14)
--   calling it again for the same pair + type UPDATES that link (Suspected -> Confirmed / Disproved)
--   Confirmed cannot go back to Suspected; Disproved can only be revisited by a supervisor
--   nothing is deleted; both cases get a note and the change is audited
--   both case rows are locked in id order, so two supervisors cannot deadlock (U29)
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
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @identified_by AND duty_status = 'Active')
      THROW 50164, 'Only an Active officer can raise a relationship.', 1;
    IF @relationship_status IN ('Confirmed', 'Disproved')
       AND (@approved_by IS NULL OR dbo.fn_is_supervisor(@approved_by) = 0)
      THROW 50165, 'Confirming or disproving a relationship needs a supervisor.', 1;

    DECLARE @lo INT = (SELECT LEAST(@case_id_1, @case_id_2));
    DECLARE @hi INT = (SELECT GREATEST(@case_id_1, @case_id_2));

    BEGIN TRANSACTION;

    -- lock both cases, smaller id first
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
      IF @old_status = 'Disproved' AND dbo.fn_is_supervisor(ISNULL(@approved_by, -1)) = 0
        THROW 50169, 'Only a supervisor can revisit a disproved relationship.', 1;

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
-- sp_change_case_status: moves a case along its life cycle.
-- Allowed moves (anything else is rejected, U25):
--   Open Unassigned -> Closed          (e.g. complainant withdraws, U28)
--   Open Assigned   -> Under Investigation | On Hold | Closed
--   Under Investigation -> On Hold | Closed
--   On Hold         -> Under Investigation | Closed
--   Closed          -> Reopened        (needs a reason and a supervisor, U26)
--   Reopened        -> Under Investigation | On Hold | Closed
--   Open Unassigned -> Open Assigned happens only through sp_assign_officer.
-- Who: Closed and Reopened = supervisor only. Under Investigation / On Hold = a supervisor OR an
--      officer with an active assignment on the case (fn_has_active_assignment, H6).
-- Closing (U27) needs: at least one investigation update, every evidence item with a final
--      disposition (fn_case_has_open_evidence, H7), and a closure outcome. Active assignments are ended.
-- Every change needs a note; the case row is locked (U29); the change is logged and audited.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_change_case_status
  @case_id         INT,
  @new_status      VARCHAR(30),
  @changed_by      INT,
  @note            VARCHAR(1000),
  @closure_outcome VARCHAR(30) = NULL      -- Solved, Unsolved, Withdrawn or Insufficient Evidence (only when closing)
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
    IF NOT EXISTS (SELECT 1 FROM (VALUES (1,5),(2,3),(2,4),(2,5),(3,4),(3,5),(4,3),(4,5),(5,6),(6,3),(6,4),(6,5)) t(f, t)
                   WHERE f = @old_id AND t = @new_id)
      THROW 50185, 'That status change is not allowed from the current status.', 1;

    -- who may do it
    IF @new_id IN (5, 6)
    BEGIN
      IF dbo.fn_is_supervisor(@changed_by) = 0
        THROW 50186, 'Only a supervisor can close or reopen a case.', 1;
    END
    ELSE IF dbo.fn_is_supervisor(@changed_by) = 0 AND dbo.fn_has_active_assignment(@changed_by, @case_id) = 0
      THROW 50187, 'Only a supervisor or an officer assigned to this case can make this change.', 1;

    IF @new_id = 3 AND NOT EXISTS (SELECT 1 FROM case_assignments
                                   WHERE case_id = @case_id AND assignment_type = 'Primary' AND end_date IS NULL)
      THROW 50188, 'The case needs an active Primary investigator before it can be Under Investigation.', 1;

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
      -- Phase 6: a case closes only after a checked final report, and with nobody still in custody
      IF NOT EXISTS (SELECT 1 FROM final_reports
                     WHERE case_id = @case_id AND is_current = 1 AND checked_at IS NOT NULL
                       AND magistrate_decision <> 'Rejected')
        THROW 50301, 'Case cannot be closed: it needs a final report that a senior officer has checked.', 1;
      IF EXISTS (SELECT 1 FROM custody_records c JOIN case_participants p ON p.participant_id = c.participant_id
                 WHERE p.case_id = @case_id AND c.status = 'In Custody')
        THROW 50302, 'Case cannot be closed: a suspect is still in custody.', 1;

      -- close: end every active assignment (never deleted)
      UPDATE case_assignments
      SET end_date = CASE WHEN start_date > CAST(SYSDATETIME() AS DATE) THEN start_date
                          ELSE CAST(SYSDATETIME() AS DATE) END
      WHERE case_id = @case_id AND end_date IS NULL;
    END

    -- Phase 6: reopening makes the old final report history; a new one is needed before closing again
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
