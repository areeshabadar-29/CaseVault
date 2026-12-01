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

