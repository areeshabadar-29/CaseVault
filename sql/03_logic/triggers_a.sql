-- trg_audit_logs_block_update: audit rows can never be changed.
CREATE OR ALTER TRIGGER dbo.trg_audit_logs_block_update
ON audit_logs
INSTEAD OF UPDATE
AS
BEGIN
  THROW 50002, 'audit_logs is append-only: UPDATE is not allowed.', 1;
END;
GO

-- trg_audit_logs_block_delete: audit rows can never be removed.
CREATE OR ALTER TRIGGER dbo.trg_audit_logs_block_delete
ON audit_logs
INSTEAD OF DELETE
AS
BEGIN
  THROW 50003, 'audit_logs is append-only: DELETE is not allowed.', 1;
END;
GO