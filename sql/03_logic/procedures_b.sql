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
