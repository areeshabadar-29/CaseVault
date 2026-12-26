-- procedures_roles_b.sql  (Phase 11, Member B)
-- Position-specific stored procedures backed by dbo.fn_officer_can / dbo.fn_officer_can_in_station.
-- New error codes start at 50360.
SET QUOTED_IDENTIFIER ON;
GO

-- 1. sp_report_incident: Front Desk Officer / Duty Officer records a new citizen complaint in one transaction
CREATE OR ALTER PROCEDURE dbo.sp_report_incident
  @category_id      INT,
  @area_id          INT,
  @address          VARCHAR(255),
  @occurred_at      DATETIME2(0),
  @reported_by      INT,
  @complainant_name VARCHAR(100) = NULL,
  @national_id      VARCHAR(20)  = NULL,
  @incident_id      INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @incident_id = NULL;

  BEGIN TRY
    IF dbo.fn_officer_can(@reported_by, 'incident.report') = 0
      THROW 50360, 'Permission denied: only an Active Front Desk Officer or Duty Officer with incident.report permission can report an incident.', 1;

    DECLARE @station_id INT = (SELECT station_id FROM dbo.areas WHERE area_id = @area_id);
    IF @station_id IS NULL
      THROW 50366, 'The selected area does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@reported_by, 'incident.report', @station_id) = 0
      THROW 50361, 'Scope denied: you cannot report an incident for an area outside your own police station.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.crime_categories WHERE category_id = @category_id)
      THROW 50366, 'The crime category does not exist.', 1;
    IF @address IS NULL OR LEN(LTRIM(RTRIM(@address))) = 0
      THROW 50366, 'An address or location description is required.', 1;

    DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
    IF @occurred_at IS NULL OR @occurred_at > @now
      THROW 50366, 'Occurrence time is required and cannot be in the future.', 1;

    DECLARE @clean_name VARCHAR(100) = NULLIF(LTRIM(RTRIM(@complainant_name)), '');
    DECLARE @clean_nid  VARCHAR(20)  = NULLIF(LTRIM(RTRIM(@national_id)), '');

    BEGIN TRANSACTION;

    -- Reuse person with same national_id, or insert a new person, or allow anonymous (NULL)
    DECLARE @complainant_id INT = NULL;
    IF @clean_nid IS NOT NULL
    BEGIN
      SELECT @complainant_id = person_id FROM dbo.persons WHERE national_id = @clean_nid;
      IF @complainant_id IS NULL
      BEGIN
        IF @clean_name IS NULL
          THROW 50366, 'Complainant full name is required when a CNIC / national_id is provided for a new person.', 1;
        INSERT INTO dbo.persons (full_name, national_id, is_placeholder)
        VALUES (@clean_name, @clean_nid, 0);
        SET @complainant_id = SCOPE_IDENTITY();
      END
    END
    ELSE IF @clean_name IS NOT NULL
    BEGIN
      INSERT INTO dbo.persons (full_name, national_id, is_placeholder)
      VALUES (@clean_name, NULL, 0);
      SET @complainant_id = SCOPE_IDENTITY();
    END

    -- Copy approximate area coordinates if available so the incident plots on Lahore hotspots
    DECLARE @lat DECIMAL(9,6) = NULL, @lng DECIMAL(9,6) = NULL;
    SELECT TOP 1 @lat = latitude, @lng = longitude
    FROM dbo.locations WHERE area_id = @area_id AND latitude IS NOT NULL ORDER BY location_id;

    INSERT INTO dbo.locations (area_id, address, latitude, longitude)
    VALUES (@area_id, LTRIM(RTRIM(@address)), @lat, @lng);
    DECLARE @location_id INT = SCOPE_IDENTITY();

    INSERT INTO dbo.incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
    VALUES (@category_id, @location_id, @station_id, 1, @reported_by, @complainant_id, @occurred_at, @now);
    SET @incident_id = SCOPE_IDENTITY();

    IF @complainant_id IS NOT NULL
      INSERT INTO dbo.incident_participants (incident_id, person_id, role_in_incident)
      VALUES (@incident_id, @complainant_id, 'Complainant');

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @reported_by);
    EXEC dbo.sp_write_audit @user_id, 'REPORT_INCIDENT', 'incidents', @incident_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 2. sp_forward_urgent_incident: Duty Officer marks an incident urgent and notifies the SHO
CREATE OR ALTER PROCEDURE dbo.sp_forward_urgent_incident
  @incident_id INT,
  @officer_id  INT,
  @note        VARCHAR(300)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'incident.forward_urgent') = 0
      THROW 50360, 'Permission denied: only an Active Duty Officer with incident.forward_urgent permission can mark an incident urgent.', 1;
    IF @note IS NULL OR LEN(LTRIM(RTRIM(@note))) = 0
      THROW 50367, 'A note explaining the urgency for the SHO is required.', 1;

    DECLARE @st INT, @ist INT;
    SELECT @st = station_id, @ist = incident_status_id FROM dbo.incidents WHERE incident_id = @incident_id;
    IF @st IS NULL THROW 50367, 'Incident does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'incident.forward_urgent', @st) = 0
      THROW 50361, 'Scope denied: Duty Officer can only flag urgent incidents at their own station.', 1;
    IF @ist NOT IN (1, 2)
      THROW 50367, 'Only Reported or Under Review incidents can be forwarded as urgent to the SHO.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.incidents
    SET is_urgent = 1, urgent_marked_by = @officer_id, urgent_note = LTRIM(RTRIM(@note)), urgent_marked_at = SYSDATETIME()
    WHERE incident_id = @incident_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'FORWARD_URGENT_INCIDENT', 'incidents', @incident_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 3. sp_record_fir_in_register: Station Clerk / Moharrir enters SHO-approved FIR in the FIR register book
CREATE OR ALTER PROCEDURE dbo.sp_record_fir_in_register
  @fir_id           INT,
  @officer_id       INT,
  @register_book_no VARCHAR(30)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'fir.record_register') = 0
      THROW 50360, 'Permission denied: only an Active Station Clerk / Moharrir (Head Constable or above) with fir.record_register permission can enter FIRs in the register book.', 1;
    IF @register_book_no IS NULL OR LEN(LTRIM(RTRIM(@register_book_no))) = 0
      THROW 50368, 'A register book entry number is required.', 1;

    DECLARE @st INT, @already DATETIME2(0);
    SELECT @st = station_id, @already = register_recorded_at FROM dbo.firs WHERE fir_id = @fir_id;
    IF @st IS NULL THROW 50368, 'FIR does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'fir.record_register', @st) = 0
      THROW 50361, 'Scope denied: Station Clerk can only record FIR register entries for their own station.', 1;
    IF @already IS NOT NULL THROW 50368, 'This FIR has already been entered in the FIR register book.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.firs
    SET register_recorded_by = @officer_id, register_recorded_at = SYSDATETIME(), register_book_no = LTRIM(RTRIM(@register_book_no))
    WHERE fir_id = @fir_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'FIR_RECORD_REGISTER', 'firs', @fir_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 4. sp_record_daily_register_entry: Station Clerk / Moharrir records a Daily Diary / s.155 non-cognizable entry
CREATE OR ALTER PROCEDURE dbo.sp_record_daily_register_entry
  @category_id INT,
  @area_id     INT,
  @address     VARCHAR(255),
  @occurred_at DATETIME2(0),
  @officer_id  INT,
  @reason      VARCHAR(500),
  @incident_id INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @incident_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'register.daily') = 0
      THROW 50360, 'Permission denied: only an Active Station Clerk / Moharrir with register.daily permission can record daily diary (s.155) entries.', 1;
    DECLARE @st INT = (SELECT station_id FROM dbo.areas WHERE area_id = @area_id);
    IF @st IS NULL THROW 50366, 'Area does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'register.daily', @st) = 0
      THROW 50361, 'Scope denied: Station Clerk can only record daily register entries for their own station.', 1;
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0
      THROW 50366, 'A reason / summary is required for a daily register entry.', 1;
    IF @address IS NULL OR LEN(LTRIM(RTRIM(@address))) = 0
      THROW 50366, 'An address is required.', 1;

    DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
    IF @occurred_at IS NULL OR @occurred_at > @now
      THROW 50366, 'Occurrence time is required and cannot be in the future.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.locations (area_id, address) VALUES (@area_id, LTRIM(RTRIM(@address)));
    DECLARE @loc INT = SCOPE_IDENTITY();

    INSERT INTO dbo.incidents (category_id, location_id, station_id, incident_status_id, reported_by, reviewed_by, reviewed_at,
                               occurred_at, reported_at, review_reason, is_cognizable, referred_to_magistrate, referred_court_id)
    VALUES (@category_id, @loc, @st, 5, @officer_id, @officer_id, @now, @occurred_at, @now, LTRIM(RTRIM(@reason)), 0, 1, 1);
    SET @incident_id = SCOPE_IDENTITY();

    UPDATE dbo.incidents SET daily_register_no = CONCAT('DD-', YEAR(@now), '-', @incident_id) WHERE incident_id = @incident_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'DAILY_REGISTER_ENTRY', 'incidents', @incident_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 5. sp_record_property: Station Clerk / Moharrir records police or case property in Register No. XIX
CREATE OR ALTER PROCEDURE dbo.sp_record_property
  @station_id       INT,
  @case_id          INT = NULL,
  @item_description VARCHAR(400),
  @quantity         INT = 1,
  @property_type    VARCHAR(30) = 'Case Property',
  @malkhana_no      VARCHAR(40),
  @recorded_by      INT,
  @property_id      INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @property_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@recorded_by, 'property.record') = 0
      THROW 50360, 'Permission denied: only an Active Station Clerk / Moharrir with property.record permission can record property.', 1;
    IF dbo.fn_officer_can_in_station(@recorded_by, 'property.record', @station_id) = 0
      THROW 50361, 'Scope denied: Station Clerk can only record property for their own station.', 1;
    IF @item_description IS NULL OR LEN(LTRIM(RTRIM(@item_description))) = 0
      THROW 50366, 'Item description is required.', 1;
    IF @malkhana_no IS NULL OR LEN(LTRIM(RTRIM(@malkhana_no))) = 0
      THROW 50366, 'Malkhana register number is required.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.case_property_records (station_id, case_id, item_description, quantity, property_type, malkhana_no, recorded_by)
    VALUES (@station_id, @case_id, LTRIM(RTRIM(@item_description)), ISNULL(@quantity, 1), ISNULL(@property_type, 'Case Property'), LTRIM(RTRIM(@malkhana_no)), @recorded_by);
    SET @property_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'RECORD_PROPERTY', 'case_property_records', @property_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 6. sp_record_duty_handover: Duty Officer writes a shift handover note
CREATE OR ALTER PROCEDURE dbo.sp_record_duty_handover
  @station_id  INT,
  @shift_name  VARCHAR(20),
  @officer_id  INT,
  @note        VARCHAR(1000),
  @handover_id INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @handover_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'shift.handover') = 0
      THROW 50360, 'Permission denied: only an Active Duty Officer with shift.handover permission can record handover notes.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'shift.handover', @station_id) = 0
      THROW 50361, 'Scope denied: Duty Officer can only record shift handovers for their own station.', 1;
    IF @note IS NULL OR LEN(LTRIM(RTRIM(@note))) = 0
      THROW 50367, 'Handover note text is required.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.duty_handover_notes (station_id, shift_name, officer_id, note)
    VALUES (@station_id, @shift_name, @officer_id, LTRIM(RTRIM(@note)));
    SET @handover_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'DUTY_HANDOVER', 'duty_handover_notes', @handover_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 7. sp_record_beat_report: Beat Officer records patrol field notes for their beat area
CREATE OR ALTER PROCEDURE dbo.sp_record_beat_report
  @area_id        INT,
  @officer_id     INT,
  @patrol_summary VARCHAR(1000),
  @risk_level     VARCHAR(15) = 'Low',
  @report_id      INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @report_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'beat.report') = 0
      THROW 50360, 'Permission denied: only an Active Beat Officer with beat.report permission can submit beat field notes.', 1;

    DECLARE @st INT = (SELECT station_id FROM dbo.areas WHERE area_id = @area_id);
    IF @st IS NULL THROW 50366, 'Area does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'beat.report', @st) = 0
      THROW 50361, 'Scope denied: Beat Officer cannot report outside their station.', 1;

    DECLARE @assigned_area INT = (
      SELECT TOP 1 od.area_id FROM dbo.officer_designations od
      JOIN dbo.designations d ON d.designation_id = od.designation_id
      WHERE od.officer_id = @officer_id AND od.is_current = 1 AND d.short_code = 'BEAT');
    IF @assigned_area IS NULL OR @assigned_area <> @area_id
      THROW 50361, 'Scope denied: Beat Officer can only submit field reports for their assigned beat area.', 1;

    IF @patrol_summary IS NULL OR LEN(LTRIM(RTRIM(@patrol_summary))) = 0
      THROW 50366, 'Patrol summary is required.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.beat_reports (area_id, station_id, officer_id, patrol_summary, risk_level)
    VALUES (@area_id, @st, @officer_id, LTRIM(RTRIM(@patrol_summary)), ISNULL(@risk_level, 'Low'));
    SET @report_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'BEAT_REPORT', 'beat_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 8. sp_add_case_diary_update: IO writes a case diary update (ONLY on cases assigned to them!)
CREATE OR ALTER PROCEDURE dbo.sp_add_case_diary_update
  @case_id     INT,
  @officer_id  INT,
  @update_note VARCHAR(1000),
  @update_id   INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @update_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'case.update_diary') = 0
      THROW 50360, 'Permission denied: only an Active Investigation Officer with case.update_diary permission can write case diary updates.', 1;
    IF dbo.fn_has_active_assignment(@officer_id, @case_id) = 0
      THROW 50364, 'Assignment required: an Investigation Officer can only update the case diary on cases assigned to them.', 1;
    IF @update_note IS NULL OR LEN(LTRIM(RTRIM(@update_note))) = 0
      THROW 50366, 'Diary update note is required.', 1;

    BEGIN TRANSACTION;
    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    DECLARE @cur_status INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
    DECLARE @old_st INT = NULL, @new_st INT = NULL;
    IF @cur_status IN (2, 10)
    BEGIN
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @user_id;
      UPDATE dbo.cases SET status_id = 11 WHERE case_id = @case_id;
      SET @old_st = @cur_status;
      SET @new_st = 11;
    END

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @officer_id, @old_st, @new_st, LTRIM(RTRIM(@update_note)));
    SET @update_id = SCOPE_IDENTITY();

    EXEC dbo.sp_write_audit @user_id, 'CASE_DIARY_UPDATE', 'investigation_updates', @update_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 9. sp_identify_suspect: IO identifies and adds a suspect to an assigned case
CREATE OR ALTER PROCEDURE dbo.sp_identify_suspect
  @case_id        INT,
  @officer_id     INT,
  @full_name      VARCHAR(100),
  @national_id    VARCHAR(20) = NULL,
  @alias          VARCHAR(100) = NULL,
  @participant_id INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @participant_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'suspect.identify') = 0
      THROW 50360, 'Permission denied: only an Active Investigation Officer with suspect.identify permission can identify suspects.', 1;
    IF dbo.fn_has_active_assignment(@officer_id, @case_id) = 0
      THROW 50364, 'Assignment required: an Investigation Officer can only identify suspects on cases assigned to them.', 1;
    IF @full_name IS NULL OR LEN(LTRIM(RTRIM(@full_name))) = 0
      THROW 50366, 'Suspect full name is required.', 1;

    DECLARE @clean_nid VARCHAR(20) = NULLIF(LTRIM(RTRIM(@national_id)), '');
    DECLARE @person_id INT = NULL;

    BEGIN TRANSACTION;
    IF @clean_nid IS NOT NULL
      SELECT @person_id = person_id FROM dbo.persons WHERE national_id = @clean_nid;
    IF @person_id IS NULL
    BEGIN
      INSERT INTO dbo.persons (full_name, national_id, is_placeholder) VALUES (LTRIM(RTRIM(@full_name)), @clean_nid, 0);
      SET @person_id = SCOPE_IDENTITY();
    END

    SELECT @participant_id = participant_id FROM dbo.case_participants
    WHERE case_id = @case_id AND person_id = @person_id AND role_in_case = 'Suspect';
    IF @participant_id IS NULL
    BEGIN
      INSERT INTO dbo.case_participants (case_id, person_id, role_in_case) VALUES (@case_id, @person_id, 'Suspect');
      SET @participant_id = SCOPE_IDENTITY();
      INSERT INTO dbo.suspect_details (participant_id, role_in_case, alias, suspect_status)
      VALUES (@participant_id, 'Suspect', NULLIF(LTRIM(RTRIM(@alias)), ''), 'Suspected');
    END

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    DECLARE @cur_status INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
    DECLARE @old_st INT = NULL, @new_st INT = NULL;
    IF @cur_status IN (2, 3, 10, 11)
    BEGIN
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @user_id;
      UPDATE dbo.cases SET status_id = 12 WHERE case_id = @case_id;
      SET @old_st = @cur_status;
      SET @new_st = 12;
    END

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @officer_id, @old_st, @new_st, CONCAT('Suspect identified: ', LTRIM(RTRIM(@full_name)), '.'));

    EXEC dbo.sp_write_audit @user_id, 'IDENTIFY_SUSPECT', 'case_participants', @participant_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 10. sp_record_custody_production: Custody Duty Officer (or SHO overseeing lock-up) records Magistrate production within 24h
-- Permanently flags had_24h_breach if produced after must_release_by (late production is never silently erased).
CREATE OR ALTER PROCEDURE dbo.sp_record_custody_production
  @custody_id      INT,
  @officer_id      INT,
  @court_id        INT,
  @production_note VARCHAR(300) = NULL,
  @produced_at     DATETIME2(0) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_officer_can(@officer_id, 'custody.record_production') = 0
       AND dbo.fn_officer_can(@officer_id, 'custody.supervise') = 0
      THROW 50360, 'Permission denied: only an Active Custody Duty Officer or SHO can record Magistrate production.', 1;

    DECLARE @st INT, @status VARCHAR(30), @arrested DATETIME2(0), @must DATETIME2(0), @had_breach BIT;
    SELECT @st = station_id, @status = status, @arrested = arrested_at, @must = must_release_by, @had_breach = had_24h_breach
    FROM dbo.custody_records WHERE custody_id = @custody_id;
    IF @st IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50261, 'This custody has already ended.', 1;
    IF dbo.fn_officer_can_in_station(@officer_id, 'custody.record_production', @st) = 0
       AND dbo.fn_officer_can_in_station(@officer_id, 'custody.supervise', @st) = 0
      THROW 50361, 'Scope denied: cannot record production for a custody outside your station.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;

    DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
    DECLARE @prod_ts DATETIME2(0) = ISNULL(@produced_at, @now);
    IF @prod_ts > @now
      THROW 50257, 'Magistrate production time cannot be in the future.', 1;
    IF @prod_ts < @arrested
      THROW 50262, 'Magistrate production time cannot precede the arrest time.', 1;

    DECLARE @is_late BIT = CASE WHEN @prod_ts > @must AND NOT EXISTS (SELECT 1 FROM dbo.custody_remands WHERE custody_id = @custody_id) THEN 1 ELSE 0 END;
    DECLARE @late_hrs DECIMAL(7,1) = CASE WHEN @is_late = 1 THEN CAST(DATEDIFF(MINUTE, @must, @prod_ts) / 60.0 AS DECIMAL(7,1)) ELSE NULL END;

    BEGIN TRANSACTION;
    UPDATE dbo.custody_records
    SET produced_before_magistrate_at = @prod_ts,
        produced_by = @officer_id,
        production_court_id = @court_id,
        production_note = @production_note,
        had_24h_breach    = CASE WHEN @had_breach = 1 OR @is_late = 1 THEN 1 ELSE 0 END,
        breach_hours      = CASE WHEN @had_breach = 1 THEN breach_hours WHEN @is_late = 1 THEN @late_hrs ELSE NULL END,
        breach_flagged_at = CASE WHEN @had_breach = 1 THEN breach_flagged_at WHEN @is_late = 1 THEN @now ELSE NULL END
    WHERE custody_id = @custody_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'CUSTODY_PRODUCTION', 'custody_records', @custody_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 11. sp_approve_final_report: SP Investigation / DIG Investigation final approval after DSP Investigation review
CREATE OR ALTER PROCEDURE dbo.sp_approve_final_report
  @report_id   INT,
  @approved_by INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_officer_can(@approved_by, 'finalreport.approve') = 0
      THROW 50360, 'Permission denied: only an Active SP Investigation / DIG Investigation with finalreport.approve permission can give final district approval.', 1;

    BEGIN TRANSACTION;
    DECLARE @case_id INT, @prep INT, @fwd INT, @chk INT, @chk_at DATETIME2(0), @app_at DATETIME2(0);
    SELECT @case_id = case_id, @prep = prepared_by, @fwd = forwarded_by, @chk = checked_by,
           @chk_at = checked_at, @app_at = approved_at
    FROM dbo.final_reports WITH (UPDLOCK, HOLDLOCK) WHERE report_id = @report_id;

    IF @case_id IS NULL THROW 50310, 'The final report does not exist.', 1;
    IF dbo.fn_officer_can_in_station(@approved_by, 'finalreport.approve', dbo.fn_case_station_id(@case_id)) = 0
      THROW 50361, 'Scope denied: officer is outside this case''s district scope.', 1;
    IF @chk_at IS NULL THROW 50369, 'The final report must be reviewed by DSP Investigation / SP Investigation before final approval.', 1;
    IF @app_at IS NOT NULL THROW 50369, 'This final report has already been approved by SP Investigation / DIG Investigation.', 1;
    IF @approved_by IN (@prep, ISNULL(@fwd, -1), ISNULL(@chk, -1))
      THROW 50369, 'An officer cannot approve a final report they prepared, forwarded, or reviewed.', 1;

    DECLARE @now DATETIME2(0) = SYSDATETIME();
    UPDATE dbo.final_reports
    SET approved_by = @approved_by,
        approved_at = CASE WHEN @now < @chk_at THEN @chk_at ELSE @now END
    WHERE report_id = @report_id;

    INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
    VALUES (@case_id, @approved_by, NULL, NULL, 'Final report approved by SP Investigation / DIG Investigation.');

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @approved_by);
    EXEC dbo.sp_write_audit @user_id, 'APPROVE_FINAL_REPORT', 'final_reports', @report_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 12. sp_end_officer_designation: Administrator ends a designation with to_date (history preserved, never deleted)
CREATE OR ALTER PROCEDURE dbo.sp_end_officer_designation
  @officer_designation_id INT,
  @ended_by               INT,
  @to_date                DATE = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_officer_can(@ended_by, 'admin.designations') = 0
      THROW 50360, 'Permission denied: only an Active Administrator with admin.designations permission can end officer designations.', 1;

    DECLARE @from DATE, @curr BIT;
    SELECT @from = from_date, @curr = is_current FROM dbo.officer_designations WHERE officer_designation_id = @officer_designation_id;
    IF @curr IS NULL THROW 50399, 'Officer designation record does not exist.', 1;
    IF @curr = 0 THROW 50399, 'This designation has already ended.', 1;

    DECLARE @end DATE = ISNULL(@to_date, CAST(SYSDATETIME() AS DATE));
    IF @end < @from SET @end = @from;

    BEGIN TRANSACTION;
    UPDATE dbo.officer_designations SET is_current = 0, to_date = @end WHERE officer_designation_id = @officer_designation_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @ended_by);
    EXEC dbo.sp_write_audit @user_id, 'END_DESIGNATION', 'officer_designations', @officer_designation_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- 13. sp_officer_permissions: returns all active permission codes and active positions for an officer
CREATE OR ALTER PROCEDURE dbo.sp_officer_permissions
  @officer_id INT
AS
BEGIN
  SET NOCOUNT ON;
  SELECT DISTINCT p.code, p.description
  FROM dbo.officers o
  JOIN dbo.ranks rk                   ON rk.rank_id = o.rank_id
  JOIN dbo.officer_designations od    ON od.officer_id = o.officer_id AND od.is_current = 1
  JOIN dbo.designations d             ON d.designation_id = od.designation_id
  JOIN dbo.designation_permissions dp ON dp.designation_id = d.designation_id
  JOIN dbo.permissions p              ON p.permission_id = dp.permission_id
  WHERE o.officer_id = @officer_id
    AND o.duty_status = 'Active'
    AND (d.min_rank_level IS NULL OR rk.rank_level >= d.min_rank_level)
  ORDER BY p.code;
END;
GO
