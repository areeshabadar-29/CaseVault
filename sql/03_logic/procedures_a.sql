-- sp_write_audit: writes one row to audit_logs. Called by every procedure and trigger that changes data (H5).
CREATE OR ALTER PROCEDURE dbo.sp_write_audit
  @user_id    INT,           -- NULL for system actions
  @action     VARCHAR(50),
  @table_name VARCHAR(128),
  @record_id  INT
AS
BEGIN
  SET NOCOUNT ON;

  IF @action IS NULL OR LEN(LTRIM(RTRIM(@action))) = 0
     OR @table_name IS NULL OR LEN(LTRIM(RTRIM(@table_name))) = 0
     OR @record_id IS NULL
    THROW 50001, 'sp_write_audit: action, table_name and record_id are required.', 1;

  INSERT INTO audit_logs (user_id, action, table_name, record_id)
  VALUES (@user_id, @action, @table_name, @record_id);
END;
GO

-- sp_start_leave_cover: registers leave and gives each open case a Temporary Cover assignment (rule U32).
-- Needs B's sp_assign_officer(case, officer, type, start, end, assigned_by).
CREATE OR ALTER PROCEDURE dbo.sp_start_leave_cover
  @officer_id       INT,
  @from_date        DATE,
  @to_date          DATE,
  @cover_officer_id INT,
  @approved_by      INT,                 -- must be a supervisor
  @reason           VARCHAR(255) = 'Leave',
  @covered_count    INT OUTPUT           -- OUT parameter: how many cases got cover
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @covered_count = 0;

  BEGIN TRY
    IF dbo.fn_is_supervisor(@approved_by) = 0
      THROW 50010, 'Only a supervisor can register leave.', 1;
    IF @from_date > @to_date
      THROW 50011, 'Leave start date is after the end date.', 1;
    IF @officer_id = @cover_officer_id
      THROW 50012, 'An officer cannot cover their own leave.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @cover_officer_id AND duty_status = 'Active')
      THROW 50013, 'The cover officer must be Active.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50014, 'The officer going on leave must be Active.', 1;

    BEGIN TRANSACTION;

    INSERT INTO officer_leaves (officer_id, approved_by, from_date, to_date, reason)
    VALUES (@officer_id, @approved_by, @from_date, @to_date, @reason);
    DECLARE @leave_id INT = SCOPE_IDENTITY();

    UPDATE officers SET duty_status = 'On Leave' WHERE officer_id = @officer_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @approved_by);
    DECLARE @case_id INT;

    -- Cursor over the leaver's open cases (their own Primary or Support assignments, not cover duty)
    DECLARE case_cur CURSOR LOCAL FAST_FORWARD FOR
      SELECT DISTINCT c.case_id
      FROM case_assignments ca
      JOIN cases c          ON c.case_id = ca.case_id
      JOIN case_statuses cs ON cs.status_id = c.status_id
      WHERE ca.officer_id = @officer_id
        AND ca.assignment_type IN ('Primary','Support')
        AND (ca.end_date IS NULL OR ca.end_date >= @from_date)
        AND cs.status_name <> 'Closed';

    OPEN case_cur;
    FETCH NEXT FROM case_cur INTO @case_id;
    WHILE @@FETCH_STATUS = 0
    BEGIN
      EXEC dbo.sp_assign_officer @case_id, @cover_officer_id, 'Temporary Cover', @from_date, @to_date, @approved_by;

      -- link the new cover row to the leave (case_assignments.leave_id)
      UPDATE case_assignments SET leave_id = @leave_id
      WHERE case_id = @case_id AND officer_id = @cover_officer_id
        AND assignment_type = 'Temporary Cover' AND leave_id IS NULL;

      SET @covered_count += 1;
      FETCH NEXT FROM case_cur INTO @case_id;
    END
    CLOSE case_cur;
    DEALLOCATE case_cur;

    EXEC dbo.sp_write_audit @user_id, 'LEAVE_STARTED', 'officer_leaves', @leave_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_end_leave: early return or normal end. Ends cover assignments and sets the officer Active (rule U36).
CREATE OR ALTER PROCEDURE dbo.sp_end_leave
  @officer_id  INT,
  @approved_by INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF dbo.fn_is_supervisor(@approved_by) = 0
      THROW 50020, 'Only a supervisor can end leave.', 1;

    DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @leave_id INT = (
      SELECT TOP 1 leave_id FROM officer_leaves
      WHERE officer_id = @officer_id AND from_date <= @today AND to_date >= @today
      ORDER BY from_date DESC);

    IF @leave_id IS NULL
      THROW 50021, 'No current leave found for this officer.', 1;

    BEGIN TRANSACTION;

    -- end the cover (never delete: history stays)
    UPDATE case_assignments
    SET end_date = CASE WHEN start_date > @today THEN start_date ELSE @today END
    WHERE leave_id = @leave_id AND (end_date IS NULL OR end_date > @today);

    UPDATE officer_leaves SET to_date = @today WHERE leave_id = @leave_id AND to_date > @today;
    UPDATE officers SET duty_status = 'Active' WHERE officer_id = @officer_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @approved_by);
    EXEC dbo.sp_write_audit @user_id, 'LEAVE_ENDED', 'officer_leaves', @leave_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO