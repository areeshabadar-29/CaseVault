-- triggers_fyp_c.sql  (Member C, FYP phase). Error codes 50450 - 50499.
CREATE OR ALTER TRIGGER dbo.trg_pfsa_no_delete
ON dbo.pfsa_lab_requests
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50455, 'PFSA lab requests can never be deleted. Update the status instead.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_pfsa_final_report_locked
ON dbo.pfsa_lab_requests
AFTER UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (SELECT 1 FROM deleted d JOIN inserted i ON i.pfsa_request_id = d.pfsa_request_id
             WHERE d.status = 'Report Received'
               AND (i.status <> d.status
                    OR ISNULL(i.pfsa_report_no, '') <> ISNULL(d.pfsa_report_no, '')
                    OR ISNULL(i.result_summary, '') <> ISNULL(d.result_summary, '')))
    THROW 50454, 'A finalised PFSA report cannot be changed or overwritten.', 1;
END;
GO

GO
-- ===== C2: warrants and PO records are never deleted =====
CREATE OR ALTER TRIGGER dbo.trg_warrants_no_delete ON dbo.arrest_warrants INSTEAD OF DELETE
AS BEGIN
  SET NOCOUNT ON;
  THROW 50460, 'Arrest warrants cannot be deleted; change the status instead (Executed / Recalled / Expired).', 1;
END;
GO
CREATE OR ALTER TRIGGER dbo.trg_po_no_delete ON dbo.proclaimed_offenders INSTEAD OF DELETE
AS BEGIN
  SET NOCOUNT ON;
  THROW 50460, 'Proclaimed-offender records cannot be deleted; change po_status instead.', 1;
END;
GO

GO
CREATE OR ALTER TRIGGER dbo.trg_integrity_logs_immutable ON dbo.attachment_integrity_logs INSTEAD OF UPDATE, DELETE
AS BEGIN
  SET NOCOUNT ON;
  THROW 50470, 'Integrity check logs are append-only and cannot be changed or deleted.', 1;
END;
GO