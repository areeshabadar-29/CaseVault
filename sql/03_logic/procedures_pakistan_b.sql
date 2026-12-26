-- procedures_pakistan_b.sql  (Phase 10, Member B)
-- New stored procedures for Pakistani police procedure:
--   sp_record_complaint           (Reporting Officer / Muharrir or Duty Officer records complaint & draft sections)
--   sp_forward_final_report       (In-Charge Investigation forwards IO's s.173 final report to DSP Investigation for review)
--   sp_record_bail_application    (Record Pre-arrest / Post-arrest bail petition filed in court)
--   sp_record_bail_decision       (Record court's bail outcome; system never grants bail)
--   sp_link_cases_coordination    (Record related cases in case_links for IO coordination; never merges FIRs)
--   sp_create_case_team_member    (Form Specialized Team / JIT on High/Critical case with SHO + SP approval)
--   sp_assign_officer_designation (Change officer designation while preserving full is_current history)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. sp_record_complaint: Reporting Officer / Muharrir or Duty Officer records a complaint
-- Classification (cognizable vs non-cognizable) is derived strictly from the legal sections, never from title.
CREATE OR ALTER PROCEDURE dbo.sp_record_complaint
  @category_id       INT,
  @location_id       INT,
  @station_id        INT,
  @reported_by       INT,
  @complainant_id    INT = NULL,
  @occurred_at       DATETIME2(0),
  @complaint_summary VARCHAR(1000) = NULL,
  @section_ids       VARCHAR(200)  = NULL,
  @incident_id       INT = NULL OUTPUT,
  @is_cognizable     BIT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @incident_id = NULL;
  SET @is_cognizable = NULL;

  BEGIN TRY
    IF dbo.fn_officer_can(@reported_by, 'incident.report') = 0
      THROW 50352, 'Permission denied: only an Active Front Desk Officer or Duty Officer with incident.report permission can record a complaint.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.crime_categories WHERE category_id = @category_id)
      THROW 50352, 'The crime category does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.locations WHERE location_id = @location_id)
      THROW 50352, 'The location does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = @station_id)
      THROW 50352, 'The police station does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@reported_by, 'incident.report', @station_id) = 0
      THROW 50361, 'Scope denied: cannot record a complaint for another police station.', 1;
    IF @occurred_at IS NULL OR @occurred_at > CAST(SYSDATETIME() AS DATETIME2(0))
      THROW 50352, 'The occurrence time is required and cannot be in the future.', 1;

    IF @section_ids IS NOT NULL AND LEN(LTRIM(RTRIM(@section_ids))) > 0
    BEGIN
      IF EXISTS (
        SELECT 1 FROM STRING_SPLIT(@section_ids, ',') s
        WHERE TRY_CAST(LTRIM(RTRIM(s.value)) AS INT) IS NULL
           OR NOT EXISTS (SELECT 1 FROM dbo.legal_sections l WHERE l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)))
        THROW 50221, 'One of the legal section ids does not exist.', 1;

      SELECT @is_cognizable = CASE WHEN MAX(CAST(l.is_cognizable AS INT)) = 1 THEN 1 ELSE 0 END
      FROM STRING_SPLIT(@section_ids, ',') s
      JOIN dbo.legal_sections l ON l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT);
    END

    BEGIN TRANSACTION;

    INSERT INTO dbo.incidents (
      category_id, location_id, station_id, incident_status_id, reported_by,
      complainant_id, occurred_at, reported_at, complaint_summary, is_cognizable
    )
    VALUES (
      @category_id, @location_id, @station_id, 1, @reported_by,
      @complainant_id, @occurred_at, SYSDATETIME(), @complaint_summary, @is_cognizable
    );
    SET @incident_id = SCOPE_IDENTITY();

    IF @section_ids IS NOT NULL AND LEN(LTRIM(RTRIM(@section_ids))) > 0
      INSERT INTO dbo.incident_sections (incident_id, section_id)
      SELECT DISTINCT @incident_id, TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
      FROM STRING_SPLIT(@section_ids, ',') s;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @reported_by);
    EXEC dbo.sp_write_audit @user_id, 'RECORD_COMPLAINT', 'incidents', @incident_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 2. sp_forward_final_report: In-Charge Investigation forwards IO's s.173 report to DSP Investigation for review
CREATE OR ALTER PROCEDURE dbo.sp_forward_final_report
  @report_id    INT,
  @forwarded_by INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @case_id INT, @prep_by INT, @prep_at DATETIME2(0), @fwd_at DATETIME2(0), @chk_at DATETIME2(0);
    SELECT @case_id = case_id, @prep_by = prepared_by, @prep_at = prepared_at,
           @fwd_at = forwarded_at, @chk_at = checked_at
    FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK)
    WHERE report_id = @report_id;

    IF @case_id IS NULL
      THROW 50310, 'The final report does not exist.', 1;
    IF @fwd_at IS NOT NULL
      THROW 50358, 'This final report has already been forwarded by In-Charge Investigation.', 1;
    IF @chk_at IS NOT NULL
      THROW 50311, 'This final report has already been reviewed by DSP Investigation / SP Investigation.', 1;
    IF @forwarded_by = @prep_by
      THROW 50358, 'An officer cannot forward their own final report.', 1;
    IF dbo.fn_officer_can(@forwarded_by, 'finalreport.forward') = 0
      THROW 50358, 'Only an Active In-Charge Investigation with finalreport.forward permission can forward a final report to DSP Investigation.', 1;
    IF dbo.fn_officer_can_in_station(@forwarded_by, 'finalreport.forward', dbo.fn_case_station_id(@case_id)) = 0
      THROW 50361, 'Scope denied: In-Charge Investigation can only forward final reports for cases at their own station.', 1;

    DECLARE @now DATETIME2(0) = SYSDATETIME();
    UPDATE dbo.final_reports
    SET forwarded_by = @forwarded_by,
        forwarded_at = CASE WHEN @now < @prep_at THEN @prep_at ELSE @now END
    WHERE report_id = @report_id;

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @forwarded_by, NULL, NULL, 'Final report forwarded by In-Charge Investigation to DSP Investigation for review.');

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @forwarded_by);
    EXEC dbo.sp_write_audit @user_id, 'FORWARD_FINAL_REPORT', 'final_reports', @report_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 3. sp_record_bail_application: logs a Pre-arrest or Post-arrest bail petition (court decides, never the app)
CREATE OR ALTER PROCEDURE dbo.sp_record_bail_application
  @case_id          INT,
  @participant_id   INT,
  @bail_type        VARCHAR(20),
  @court_id         INT,
  @application_date DATE = NULL,
  @recorded_by      INT,
  @conditions_note  VARCHAR(500) = NULL,
  @bail_id          INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @bail_id = NULL;

  BEGIN TRY
    IF @bail_type IS NULL OR @bail_type NOT IN ('Pre-arrest', 'Post-arrest')
      THROW 50374, 'Bail type must be Pre-arrest or Post-arrest.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.cases WHERE case_id = @case_id)
      THROW 50371, 'Case does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.case_participants WHERE participant_id = @participant_id AND case_id = @case_id AND role_in_case = 'Suspect')
      THROW 50371, 'The accused must be a Suspect participant of this case.', 1;
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF NOT (dbo.fn_officer_can(@recorded_by, 'bail.record') = 1 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@recorded_by, 'bail.record', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.review', @case_st) = 0
      THROW 50372, 'Only an in-scope SHO, In-Charge Investigation, DSP Investigation, SP Investigation, or an IO assigned to the case with bail.record permission can record a bail application.', 1;

    SET @application_date = ISNULL(@application_date, CAST(SYSDATETIME() AS DATE));

    BEGIN TRANSACTION;
    INSERT INTO dbo.bail_records (case_id, participant_id, bail_type, court_id, application_date, decision, conditions_note, recorded_by)
    VALUES (@case_id, @participant_id, @bail_type, @court_id, @application_date, 'Pending', @conditions_note, @recorded_by);
    SET @bail_id = SCOPE_IDENTITY();

    -- Track pending bail on the individual suspect (never modifies whole-case status)
    UPDATE dbo.suspect_details
    SET bail_state = 'Pending'
    WHERE participant_id = @participant_id AND bail_state = 'None';

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @recorded_by, NULL, NULL, CONCAT(@bail_type, ' bail application recorded (awaiting court decision).'));

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'RECORD_BAIL_APPLICATION', 'bail_records', @bail_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 4. sp_record_bail_decision: records the court's bail outcome (Granted or Rejected). Allowed even for Murder.
-- Syncs individual suspect_details.bail_state without changing whole-case status.
CREATE OR ALTER PROCEDURE dbo.sp_record_bail_decision
  @bail_id         INT,
  @decision        VARCHAR(20),
  @recorded_by     INT,
  @decided_on      DATE = NULL,
  @conditions_note VARCHAR(500) = NULL,
  @court_order_no  VARCHAR(60)  = NULL,
  @surety_amount   DECIMAL(14,2) = NULL,
  @judge_name      VARCHAR(120) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @decision IS NULL OR @decision NOT IN ('Granted', 'Rejected')
      THROW 50374, 'Court bail decision must be Granted or Rejected.', 1;
    IF @surety_amount IS NOT NULL AND @surety_amount < 0
      THROW 50374, 'Surety bond amount cannot be negative.', 1;

    BEGIN TRANSACTION;
    DECLARE @case_id INT, @part_id INT, @current VARCHAR(20), @app_date DATE, @bail_type VARCHAR(20);
    SELECT @case_id = case_id, @part_id = participant_id, @current = decision,
           @app_date = application_date, @bail_type = bail_type
    FROM dbo.bail_records WITH (UPDLOCK, HOLDLOCK)
    WHERE bail_id = @bail_id;

    IF @case_id IS NULL
      THROW 50371, 'Bail record does not exist.', 1;
    IF @current <> 'Pending'
      THROW 50370, 'This bail record already has a recorded court decision and cannot be changed.', 1;
    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);
    IF NOT (dbo.fn_officer_can(@recorded_by, 'bail.record') = 1 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@recorded_by, 'bail.record', @case_st) = 0
       AND dbo.fn_officer_can_in_station(@recorded_by, 'finalreport.review', @case_st) = 0
      THROW 50372, 'Only an in-scope SHO, In-Charge Investigation, DSP Investigation, SP Investigation, or an IO assigned to the case with bail.record permission can record a court bail decision.', 1;

    SET @decided_on = ISNULL(@decided_on, CAST(SYSDATETIME() AS DATE));
    IF @decided_on < @app_date
      THROW 50374, 'Court decision date cannot be before the bail application date.', 1;
    IF @decided_on > CAST(SYSDATETIME() AS DATE)
      THROW 50374, 'Court bail decision date cannot be in the future.', 1;

    DECLARE @clean_ord VARCHAR(60) = NULLIF(LTRIM(RTRIM(@court_order_no)), '');
    IF @clean_ord IS NULL OR LEN(@clean_ord) < 3
      THROW 50621, 'A valid non-empty court_order_no (at least 3 characters) is required when recording a court bail decision.', 1;

    UPDATE dbo.bail_records
    SET decision = @decision,
        decided_on = @decided_on,
        conditions_note = COALESCE(NULLIF(LTRIM(RTRIM(@conditions_note)), ''), conditions_note),
        court_order_no  = @clean_ord,
        surety_amount   = COALESCE(@surety_amount, surety_amount),
        judge_name      = COALESCE(NULLIF(LTRIM(RTRIM(@judge_name)), ''), judge_name),
        bail_bond_verified_at = CASE WHEN @decision = 'Granted' THEN SYSDATETIME() ELSE bail_bond_verified_at END
    WHERE bail_id = @bail_id;

    -- Update ONLY this individual suspect's bail_state (never modifies whole-case status or other suspects)
    UPDATE dbo.suspect_details
    SET bail_state = CASE
          WHEN @decision = 'Granted' AND @bail_type = 'Pre-arrest'  THEN 'Pre-arrest Granted'
          WHEN @decision = 'Granted' AND @bail_type = 'Post-arrest' THEN 'Post-arrest Granted'
          ELSE 'Rejected'
        END
    WHERE participant_id = @part_id;

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @recorded_by, NULL, NULL,
            CONCAT('Court outcome recorded for ', @bail_type, ' bail #', @bail_id, ': ', @decision,
                   CASE WHEN @court_order_no IS NOT NULL THEN ' (Order ' + @court_order_no + ')' ELSE '' END,
                   '. ', ISNULL(@conditions_note, '')));

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'RECORD_BAIL_DECISION', 'bail_records', @bail_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 5. sp_link_cases_coordination: links two related cases in case_links (separate FIRs are never merged)
CREATE OR ALTER PROCEDURE dbo.sp_link_cases_coordination
  @case_id_1         INT,
  @case_id_2         INT,
  @link_type         VARCHAR(40),
  @coordination_note VARCHAR(500),
  @linked_by         INT,
  @approved_by       INT = NULL,
  @status            VARCHAR(20) = 'Active',
  @link_id           INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @link_id = NULL;

  BEGIN TRY
    IF @case_id_1 = @case_id_2
      THROW 50381, 'A case cannot be linked to itself.', 1;
    IF @link_type IS NULL OR @link_type NOT IN ('Same Gang', 'Same Pattern', 'Same Suspect', 'Same Weapon', 'IO Coordination', 'Related Offence')
      THROW 50381, 'Invalid link type. Use Same Gang, Same Pattern, Same Suspect, Same Weapon, IO Coordination, or Related Offence.', 1;
    IF @status IS NULL OR @status NOT IN ('Active', 'Confirmed', 'Disproved')
      THROW 50381, 'Status must be Active, Confirmed, or Disproved.', 1;
    IF @coordination_note IS NULL OR LEN(LTRIM(RTRIM(@coordination_note))) = 0
      THROW 50381, 'A coordination note is required.', 1;
    DECLARE @c1_st INT = dbo.fn_case_station_id(@case_id_1);
    DECLARE @c2_st INT = dbo.fn_case_station_id(@case_id_2);
    IF NOT (dbo.fn_officer_can(@linked_by, 'case.link') = 1
            AND (dbo.fn_has_active_assignment(@linked_by, @case_id_1) = 1
                 OR dbo.fn_has_active_assignment(@linked_by, @case_id_2) = 1))
       AND dbo.fn_officer_can_in_station(@linked_by, 'case.status', @c1_st) = 0
       AND dbo.fn_officer_can_in_station(@linked_by, 'case.status', @c2_st) = 0
       AND dbo.fn_officer_can_in_station(@linked_by, 'case.reassign', @c1_st) = 0
       AND dbo.fn_officer_can_in_station(@linked_by, 'case.reassign', @c2_st) = 0
      THROW 50382, 'Only an IO assigned to one of these cases (case.link) or an in-scope In-Charge Investigation, SHO, DSP Investigation, or SP Investigation can link related cases.', 1;
    IF @status IN ('Confirmed', 'Disproved')
       AND (@approved_by IS NULL
            OR (dbo.fn_officer_can(@approved_by, 'case.status') = 0 AND dbo.fn_officer_can(@approved_by, 'case.reassign') = 0))
      THROW 50383, 'Confirming or disproving a case link requires Active In-Charge Investigation, SHO, DSP Investigation, or SP Investigation approval.', 1;

    DECLARE @lo INT = CASE WHEN @case_id_1 < @case_id_2 THEN @case_id_1 ELSE @case_id_2 END;
    DECLARE @hi INT = CASE WHEN @case_id_1 < @case_id_2 THEN @case_id_2 ELSE @case_id_1 END;

    BEGIN TRANSACTION;
    IF (SELECT COUNT(*) FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id IN (@lo, @hi)) <> 2
      THROW 50381, 'One of the cases does not exist.', 1;

    SELECT @link_id = link_id FROM dbo.case_links WHERE case_id_1 = @lo AND case_id_2 = @hi AND link_type = @link_type;
    IF @link_id IS NULL
    BEGIN
      INSERT INTO dbo.case_links (case_id_1, case_id_2, link_type, coordination_note, linked_by, approved_by, status)
      VALUES (@lo, @hi, @link_type, LTRIM(RTRIM(@coordination_note)), @linked_by, @approved_by, @status);
      SET @link_id = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
      UPDATE dbo.case_links
      SET status = @status,
          approved_by = COALESCE(@approved_by, approved_by),
          coordination_note = LTRIM(RTRIM(@coordination_note))
      WHERE link_id = @link_id;
    END

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    SELECT c, @linked_by, NULL, NULL,
           CONCAT('Case linked with Case ', CASE WHEN c = @lo THEN @hi ELSE @lo END, ' (', @link_type, ', ', @status, ' - FIRs kept separate). ', @coordination_note)
    FROM (VALUES (@lo), (@hi)) AS v(c);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = COALESCE(@approved_by, @linked_by));
    EXEC dbo.sp_write_audit @user_id, 'LINK_CASE_COORDINATION', 'case_links', @link_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 6. sp_create_case_team_member: adds officer to Specialized Team / JIT on High or Critical case (SHO + SP approval required)
CREATE OR ALTER PROCEDURE dbo.sp_create_case_team_member
  @case_id         INT,
  @officer_id      INT,
  @team_role       VARCHAR(40),
  @team_type       VARCHAR(20) = 'Specialized Team',
  @sho_approved_by INT,
  @sp_approved_by  INT,
  @note            VARCHAR(300) = NULL,
  @team_member_id  INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @team_member_id = NULL;

  BEGIN TRY
    IF @team_type IS NULL OR @team_type NOT IN ('Specialized Team', 'JIT')
      THROW 50375, 'Team type must be Specialized Team or JIT.', 1;
    IF @team_role IS NULL OR LEN(LTRIM(RTRIM(@team_role))) = 0
      THROW 50375, 'Team role is required.', 1;
    IF @sho_approved_by = @sp_approved_by
      THROW 50378, 'A Specialized Team or JIT requires separate SHO and SP-level approvals.', 1;
    DECLARE @team_st INT = dbo.fn_case_station_id(@case_id);
    IF dbo.fn_officer_can_in_station(@sho_approved_by, 'case.assign', @team_st) = 0
       AND dbo.fn_officer_can_in_station(@sho_approved_by, 'case.reassign', @team_st) = 0
      THROW 50376, 'Station-level approval must come from an Active in-scope In-Charge Investigation or SHO with case.assign permission.', 1;
    IF dbo.fn_officer_can_in_station(@sp_approved_by, 'team.create', @team_st) = 0
      THROW 50377, 'SP Investigation / DIG Investigation approval (team.create permission) is required to constitute a Specialized Team or JIT.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50379, 'Only an Active officer can be added to a case team or JIT.', 1;

    BEGIN TRANSACTION;
    DECLARE @prio VARCHAR(20);
    SELECT @prio = priority FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id;
    IF @prio IS NULL
      THROW 50375, 'Case does not exist.', 1;
    IF @prio NOT IN ('High', 'Critical')
      THROW 50375, 'A Specialized Team or JIT can only be constituted for High or Critical priority cases.', 1;

    INSERT INTO dbo.case_teams (case_id, officer_id, team_role, team_type, sho_approved_by, sp_approved_by, note)
    VALUES (@case_id, @officer_id, LTRIM(RTRIM(@team_role)), @team_type, @sho_approved_by, @sp_approved_by, @note);
    SET @team_member_id = SCOPE_IDENTITY();

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @sp_approved_by, NULL, NULL,
            CONCAT(@team_type, ' member added (officer #', @officer_id, ', role: ', @team_role, ') with SHO and SP approval.'));

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @sp_approved_by);
    EXEC dbo.sp_write_audit @user_id, 'CREATE_CASE_TEAM', 'case_teams', @team_member_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 7. sp_assign_officer_designation: assigns a new designation while preserving full history (is_current = 0).
-- Supports @keep_existing = 1 so one officer can hold multiple simultaneous positions (e.g., Front Desk + Moharrir).
CREATE OR ALTER PROCEDURE dbo.sp_assign_officer_designation
  @officer_id             INT,
  @designation_id         INT,
  @station_id             INT = NULL,
  @sub_division_id        INT = NULL,
  @district_id            INT = 1,
  @assigned_by            INT,
  @note                   VARCHAR(300) = NULL,
  @officer_designation_id INT = NULL OUTPUT,
  @keep_existing          BIT = 0,
  @area_id                INT = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @officer_designation_id = NULL;

  BEGIN TRY
    IF dbo.fn_officer_can(@assigned_by, 'admin.designations') = 0
      THROW 50360, 'Permission denied: only an Active Administrator with admin.designations permission can assign designations.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id)
      THROW 50386, 'Officer does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = @designation_id)
      THROW 50386, 'Designation does not exist.', 1;

    DECLARE @min_rank TINYINT, @desig_name VARCHAR(60), @off_rank TINYINT;
    SELECT @min_rank = min_rank_level, @desig_name = designation_name FROM dbo.designations WHERE designation_id = @designation_id;
    SELECT @off_rank = r.rank_level FROM dbo.officers o JOIN dbo.ranks r ON r.rank_id = o.rank_id WHERE o.officer_id = @officer_id;

    IF @min_rank IS NOT NULL AND @off_rank < @min_rank
      THROW 50386, 'Officer rank does not meet the minimum rank requirement for this designation.', 1;

    DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);

    BEGIN TRANSACTION;
    -- End previous current designation(s) unless adding a second simultaneous position (@keep_existing = 1)
    IF ISNULL(@keep_existing, 0) = 0
      UPDATE dbo.officer_designations
      SET is_current = 0,
          to_date = CASE WHEN from_date > @today THEN from_date ELSE @today END
      WHERE officer_id = @officer_id AND is_current = 1;
    ELSE
      -- Never duplicate the exact same active designation for the same officer
      UPDATE dbo.officer_designations
      SET is_current = 0,
          to_date = CASE WHEN from_date > @today THEN from_date ELSE @today END
      WHERE officer_id = @officer_id AND designation_id = @designation_id AND is_current = 1;

    -- If assigning SHO for a station, close the outgoing SHO's current SHO designation
    IF @desig_name = 'SHO' AND @station_id IS NOT NULL
    BEGIN
      UPDATE dbo.officer_designations
      SET is_current = 0, to_date = CASE WHEN from_date > @today THEN from_date ELSE @today END
      WHERE designation_id = @designation_id AND station_id = @station_id AND is_current = 1;

      UPDATE dbo.police_stations SET sho_officer_id = @officer_id WHERE station_id = @station_id;
    END

    -- If assigning SDPO for a sub-division, close the outgoing SDPO's current SDPO designation
    IF @desig_name = 'SDPO' AND @sub_division_id IS NOT NULL
    BEGIN
      UPDATE dbo.officer_designations
      SET is_current = 0, to_date = CASE WHEN from_date > @today THEN from_date ELSE @today END
      WHERE designation_id = @designation_id AND sub_division_id = @sub_division_id AND is_current = 1;

      UPDATE dbo.sub_divisions SET sdpo_officer_id = @officer_id WHERE sub_division_id = @sub_division_id;
    END

    INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, area_id, from_date, is_current, assigned_by, note)
    VALUES (@officer_id, @designation_id, @station_id, @sub_division_id, @district_id, @area_id, @today, 1, @assigned_by, @note);
    SET @officer_designation_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @assigned_by);
    EXEC dbo.sp_write_audit @user_id, 'ASSIGN_DESIGNATION', 'officer_designations', @officer_designation_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
