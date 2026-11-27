-- Audit every case status change (AFTER UPDATE). user_id comes from SESSION_CONTEXT if the caller set it.
CREATE OR ALTER TRIGGER dbo.trg_cases_audit_status
ON cases
AFTER UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT UPDATE(status_id) RETURN;

  INSERT INTO audit_logs (user_id, action, table_name, record_id)
  SELECT TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT), 'STATUS_CHANGE', 'cases', i.case_id
  FROM inserted i
  JOIN deleted d ON d.case_id = i.case_id
  WHERE i.status_id <> d.status_id;
END;
GO

-- Audit every evidence transfer (AFTER INSERT)
CREATE OR ALTER TRIGGER dbo.trg_evidence_transfers_audit
ON evidence_transfers
AFTER INSERT
AS
BEGIN
  SET NOCOUNT ON;
  INSERT INTO audit_logs (user_id, action, table_name, record_id)
  SELECT TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT), 'EVIDENCE_TRANSFER', 'evidence_transfers', i.transfer_id
  FROM inserted i;
END;
GO