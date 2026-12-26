-- procedures_custody_b.sql  (Phase 5 & Final Pakistan Compliance — CrPC s.61 & s.167)
-- sp_start_custody: suspect booked into station lock-up; syncs suspect_details.custody_state.
-- sp_grant_remand: records Magistrate physical/judicial remand order; REQUIRES Magistrate/court + court_order_no (<= 15d physical).
-- sp_end_custody: suspect released (with release_type) or transferred to judicial custody (prison + jail warrant); syncs suspect_details.
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_start_custody
  @participant_id         INT,
  @arrested_by            INT,
  @grounds                VARCHAR(300),
  @station_id             INT,
  @arrested_at            DATETIME2(0) = NULL,
  @custody_id             INT = NULL OUTPUT,
  @lockup_register_no     VARCHAR(40)  = NULL,
  @delay_exception_reason VARCHAR(400) = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @custody_id = NULL;
  BEGIN TRY
    DECLARE @role VARCHAR(20), @case_id INT;
    SELECT @role = role_in_case, @case_id = case_id FROM dbo.case_participants WHERE participant_id = @participant_id;
    IF @case_id IS NULL
      THROW 50252, 'The case participant does not exist.', 1;
    IF @role <> 'Suspect'
      THROW 50253, 'Only a suspect can be taken into custody. This participant is not a suspect.', 1;
    IF @grounds IS NULL OR LEN(LTRIM(RTRIM(@grounds))) = 0
      THROW 50254, 'The grounds for custody are required.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = @station_id)
      THROW 50255, 'The station does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @arrested_by)
      THROW 50256, 'The officer does not exist.', 1;
    SET @arrested_at = ISNULL(@arrested_at, SYSDATETIME());
    IF @arrested_at > CAST(SYSDATETIME() AS DATETIME2(0))
      THROW 50257, 'The arrest time cannot be in the future.', 1;
    IF NOT (dbo.fn_officer_can(@arrested_by, 'arrest.record') = 1 AND dbo.fn_has_active_assignment(@arrested_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@arrested_by, 'custody.record_entry', @station_id) = 0
       AND dbo.fn_officer_can_in_station(@arrested_by, 'custody.supervise', @station_id) = 0
      THROW 50250, 'Only a station SHO, Custody Duty Officer, or an officer assigned to the case (arrest.record) can record a custody.', 1;

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM dbo.custody_records WITH (UPDLOCK, HOLDLOCK)
               WHERE participant_id = @participant_id AND status = 'In Custody')
      THROW 50258, 'This suspect is already in custody. End that custody first.', 1;

    DECLARE @clean_reg VARCHAR(40) = NULLIF(LTRIM(RTRIM(@lockup_register_no)), '');
    INSERT INTO dbo.custody_records
      (participant_id, arrested_by, station_id, arrested_at, grounds, lockup_register_no, delay_exception_reason)
    VALUES
      (@participant_id, @arrested_by, @station_id, @arrested_at, LTRIM(RTRIM(@grounds)),
       @clean_reg, NULLIF(LTRIM(RTRIM(@delay_exception_reason)), ''));
    SET @custody_id = SCOPE_IDENTITY();

    IF @clean_reg IS NULL
      UPDATE dbo.custody_records
      SET lockup_register_no = CONCAT('LKUP-', @station_id, '-', YEAR(@arrested_at), '-', RIGHT('0000' + CAST(@custody_id AS VARCHAR(8)), 4))
      WHERE custody_id = @custody_id;

    -- Sync individual suspect custody state without corrupting other suspects on the case
    UPDATE dbo.suspect_details
    SET custody_state  = 'Police Custody',
        suspect_status = 'Arrested'
    WHERE participant_id = @participant_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @arrested_by);
    DECLARE @cur_status INT = (SELECT status_id FROM dbo.cases WITH (UPDLOCK, HOLDLOCK) WHERE case_id = @case_id);
    IF @cur_status IN (2, 3, 10, 11, 12)
    BEGIN
      EXEC sys.sp_set_session_context @key = N'user_id', @value = @user_id;
      UPDATE dbo.cases SET status_id = 13 WHERE case_id = @case_id;
      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @arrested_by, @cur_status, 13, 'Suspect arrested and booked into station custody (24-hour CrPC s.61 clock started).');
    END;

    EXEC dbo.sp_write_audit @user_id, 'START_CUSTODY', 'custody_records', @custody_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_grant_remand: records a Magistrate's physical remand order (CrPC s.167, <= 15 days total).
-- Police officers can NEVER grant themselves remand: court/Magistrate AND court_order_no are mandatory!
CREATE OR ALTER PROCEDURE dbo.sp_grant_remand
  @custody_id     INT,
  @days           INT,
  @recorded_by    INT,
  @magistrate     VARCHAR(100) = NULL,
  @order_note     VARCHAR(300) = NULL,
  @remand_id      INT = NULL OUTPUT,
  @court_id       INT = NULL,
  @court_order_no VARCHAR(60) = NULL,
  @order_date     DATE = NULL,
  @remand_type    VARCHAR(25) = 'Physical Remand'
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @remand_id = NULL;
  BEGIN TRY
    IF @days IS NULL OR @days NOT BETWEEN 1 AND 15
      THROW 50264, 'Remand days must be between 1 and 15.', 1;
    SET @remand_type = ISNULL(NULLIF(LTRIM(RTRIM(@remand_type)), ''), 'Physical Remand');
    IF @remand_type NOT IN ('Physical Remand', 'Judicial Remand')
      THROW 50610, 'Remand type must be Physical Remand or Judicial Remand.', 1;
    IF @court_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;

    DECLARE @clean_mag VARCHAR(100) = NULLIF(LTRIM(RTRIM(@magistrate)), '');
    DECLARE @clean_ord VARCHAR(60)  = NULLIF(LTRIM(RTRIM(@court_order_no)), '');
    IF @court_id IS NULL AND @clean_mag IS NULL
      THROW 50610, 'Remand order denied: police cannot grant remand. Identify the authorizing Judicial Magistrate or Court.', 1;
    IF @clean_ord IS NULL OR LEN(@clean_ord) < 3
      THROW 50610, 'Remand order denied: a verified Magistrate court_order_no (at least 3 characters) is required under CrPC s.167.', 1;

    SET @order_date = ISNULL(@order_date, CAST(SYSDATETIME() AS DATE));
    IF @order_date > CAST(SYSDATETIME() AS DATE)
      THROW 50610, 'Remand authorization order_date cannot be in the future.', 1;

    -- Distinguish Physical Remand (police custody <= 15d) from Judicial Custody Transfer (prison + jail warrant via sp_end_custody)
    IF @remand_type = 'Judicial Remand'
      THROW 50611, 'Judicial custody transfers must be recorded via sp_end_custody with outcome Sent to Judicial Custody, receiving prison name, and jail warrant number.', 1;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(30), @arrested_at DATETIME2(0), @must DATETIME2(0), @case_id INT, @st_id INT, @existing_breach BIT;
    SELECT @status = c.status, @arrested_at = c.arrested_at, @must = c.must_release_by,
           @case_id = cp.case_id, @st_id = c.station_id, @existing_breach = c.had_24h_breach
    FROM dbo.custody_records c WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.case_participants cp ON cp.participant_id = c.participant_id
    WHERE c.custody_id = @custody_id;

    IF @status IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50265, 'This custody has already ended. Remand cannot be added.', 1;
    IF @order_date < CAST(@arrested_at AS DATE)
      THROW 50610, 'Remand authorization order_date cannot precede the date of arrest.', 1;
    IF NOT (dbo.fn_officer_can(@recorded_by, 'remand.apply') = 1 AND dbo.fn_has_active_assignment(@recorded_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@recorded_by, 'custody.supervise', @st_id) = 0
      THROW 50263, 'Only an assigned IO (remand.apply) or station SHO (custody.supervise) can record a Magistrate remand order.', 1;

    DECLARE @total INT, @last_until DATETIME2(0);
    SELECT @total = ISNULL(SUM(days_granted), 0), @last_until = MAX(remand_until)
    FROM dbo.custody_remands WHERE custody_id = @custody_id;
    IF @total + @days > 15
      THROW 50266, 'Physical remand cannot be more than 15 days in total (CrPC section 167).', 1;

    DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
    DECLARE @deadline DATETIME2(0) = CASE WHEN @last_until IS NOT NULL AND @last_until > @must THEN @last_until ELSE @must END;
    DECLARE @was_overdue BIT = CASE WHEN @now > @deadline THEN 1 ELSE 0 END;
    DECLARE @overdue_hrs DECIMAL(7,1) = CASE WHEN @now > @deadline THEN CAST(DATEDIFF(MINUTE, @deadline, @now) / 60.0 AS DECIMAL(7,1)) ELSE NULL END;
    DECLARE @from DATETIME2(0) = CASE WHEN @deadline < @now THEN @now ELSE @deadline END;

    INSERT INTO dbo.custody_remands
      (custody_id, remand_from, days_granted, magistrate, court_id, court_order_no, order_date, remand_type, order_note, recorded_by, was_overdue_before_order, overdue_hours_at_order)
    VALUES
      (@custody_id, @from, @days, @clean_mag, @court_id, @clean_ord, @order_date, @remand_type, @order_note, @recorded_by, @was_overdue, @overdue_hrs);
    SET @remand_id = SCOPE_IDENTITY();

    -- Recording a late remand order MUST NEVER silently erase a prior overdue 24-hour / remand custody breach!
    IF @was_overdue = 1 AND @existing_breach = 0
    BEGIN
      UPDATE dbo.custody_records
      SET had_24h_breach    = 1,
          breach_hours      = @overdue_hrs,
          breach_flagged_at = @now
      WHERE custody_id = @custody_id;

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @recorded_by, NULL, NULL,
              CONCAT('AUDIT WARNING (CrPC s.61/167): Remand order ', @clean_ord, ' was recorded ', @overdue_hrs, 'h AFTER custody deadline; overdue custody breach permanently preserved in audit history.'));
    END;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @recorded_by);
    EXEC dbo.sp_write_audit @user_id, 'GRANT_REMAND', 'custody_remands', @remand_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_end_custody: suspect is released (bond/bail/discharge) or sent to judicial custody (jail warrant + prison).
CREATE OR ALTER PROCEDURE dbo.sp_end_custody
  @custody_id           INT,
  @outcome              VARCHAR(30),                  -- Released or Sent to Judicial Custody
  @ended_by             INT,
  @ended_at             DATETIME2(0) = NULL,
  @note                 VARCHAR(300) = NULL,
  @judicial_prison_name VARCHAR(150) = NULL,
  @jail_warrant_no      VARCHAR(60)  = NULL,
  @release_type         VARCHAR(40)  = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @outcome IS NULL OR @outcome NOT IN ('Released', 'Sent to Judicial Custody')
      THROW 50259, 'Outcome must be Released or Sent to Judicial Custody.', 1;
    SET @ended_at = ISNULL(@ended_at, SYSDATETIME());
    IF @ended_at > CAST(SYSDATETIME() AS DATETIME2(0))
      THROW 50257, 'The end time cannot be in the future.', 1;

    DECLARE @clean_rel    VARCHAR(40)  = NULLIF(LTRIM(RTRIM(@release_type)), '');
    DECLARE @clean_prison VARCHAR(150) = NULLIF(LTRIM(RTRIM(@judicial_prison_name)), '');
    DECLARE @clean_warr   VARCHAR(60)  = NULLIF(LTRIM(RTRIM(@jail_warrant_no)), '');

    IF @outcome = 'Sent to Judicial Custody'
    BEGIN
      IF @clean_prison IS NULL OR LEN(@clean_prison) < 3
        THROW 50611, 'Transfer to judicial custody requires identifying the receiving prison or jail (judicial_prison_name).', 1;
      IF @clean_warr IS NULL OR LEN(@clean_warr) < 3
        THROW 50611, 'Transfer to judicial custody requires a valid judicial custody warrant / court order reference (jail_warrant_no).', 1;
    END;

    IF @clean_rel IS NULL
      SET @clean_rel = CASE WHEN @outcome = 'Sent to Judicial Custody' THEN 'Judicial Custody Transfer' ELSE 'Other Lawful Release' END;

    BEGIN TRANSACTION;
    DECLARE @status VARCHAR(30), @arrested DATETIME2(0), @must DATETIME2(0), @case_id INT, @st_id INT, @part_id INT, @had_breach BIT;
    SELECT @status = c.status, @arrested = c.arrested_at, @must = c.must_release_by,
           @case_id = cp.case_id, @st_id = c.station_id, @part_id = c.participant_id, @had_breach = c.had_24h_breach
    FROM dbo.custody_records c WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.case_participants cp ON cp.participant_id = c.participant_id
    WHERE c.custody_id = @custody_id;

    IF @status IS NULL THROW 50260, 'The custody record does not exist.', 1;
    IF @status <> 'In Custody' THROW 50261, 'This custody has already ended.', 1;
    IF @ended_at < @arrested THROW 50262, 'The custody cannot end before it began.', 1;
    IF NOT (dbo.fn_officer_can(@ended_by, 'arrest.record') = 1 AND dbo.fn_has_active_assignment(@ended_by, @case_id) = 1)
       AND dbo.fn_officer_can_in_station(@ended_by, 'custody.record_exit', @st_id) = 0
       AND dbo.fn_officer_can_in_station(@ended_by, 'custody.supervise', @st_id) = 0
      THROW 50263, 'Only an assigned IO (arrest.record), station Custody Duty Officer (custody.record_exit), or SHO (custody.supervise) can end a custody.', 1;

    DECLARE @last_rem DATETIME2(0) = (SELECT MAX(remand_until) FROM dbo.custody_remands WHERE custody_id = @custody_id);
    DECLARE @eff_dl   DATETIME2(0) = CASE WHEN @last_rem IS NOT NULL AND @last_rem > @must THEN @last_rem ELSE @must END;
    DECLARE @late_end BIT = CASE WHEN @ended_at > @eff_dl THEN 1 ELSE 0 END;
    DECLARE @late_hrs DECIMAL(7,1) = CASE WHEN @ended_at > @eff_dl THEN CAST(DATEDIFF(MINUTE, @eff_dl, @ended_at) / 60.0 AS DECIMAL(7,1)) ELSE NULL END;

    UPDATE dbo.custody_records
    SET status = @outcome,
        ended_at = @ended_at,
        ended_by = @ended_by,
        end_note = @note,
        judicial_prison_name = CASE WHEN @outcome = 'Sent to Judicial Custody' THEN @clean_prison ELSE judicial_prison_name END,
        jail_warrant_no      = CASE WHEN @outcome = 'Sent to Judicial Custody' THEN @clean_warr   ELSE jail_warrant_no END,
        release_type         = @clean_rel,
        had_24h_breach       = CASE WHEN @had_breach = 1 OR @late_end = 1 THEN 1 ELSE 0 END,
        breach_hours         = CASE WHEN @had_breach = 1 THEN breach_hours WHEN @late_end = 1 THEN @late_hrs ELSE NULL END,
        breach_flagged_at    = CASE WHEN @had_breach = 1 THEN breach_flagged_at WHEN @late_end = 1 THEN CAST(SYSDATETIME() AS DATETIME2(0)) ELSE NULL END
    WHERE custody_id = @custody_id;

    -- Sync individual suspect custody_state on suspect_details
    UPDATE dbo.suspect_details
    SET custody_state  = CASE WHEN @outcome = 'Sent to Judicial Custody' THEN 'Judicial Custody' ELSE 'Released' END,
        suspect_status = CASE WHEN @outcome = 'Released' THEN 'Released' ELSE suspect_status END
    WHERE participant_id = @part_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @ended_by);
    EXEC dbo.sp_write_audit @user_id, 'END_CUSTODY', 'custody_records', @custody_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
