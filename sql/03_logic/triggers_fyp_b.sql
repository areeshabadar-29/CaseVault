-- triggers_fyp_b.sql (FYP Member B — Protective Triggers)
-- Enforces CaseVault's non-negotiable append-only police record rule (no DELETE).
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER dbo.tr_complaint_etags_no_delete
ON dbo.complaint_etags
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50409, 'Deletion denied: Complaint E-Tag receipts are permanent police records and cannot be deleted.', 1;
END;
GO

-- Task B2: Article 18-A Transfer Records — append-only (never DELETE; never alter a decided board order)
CREATE OR ALTER TRIGGER dbo.tr_investigation_transfers_no_delete
ON dbo.investigation_transfers
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50419, 'Deletion denied: Article 18-A Change of Investigation records are permanent police records and cannot be deleted.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.tr_investigation_transfers_immutable
ON dbo.investigation_transfers
AFTER UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status IN ('Approved', 'Rejected'))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50418, 'A finalized Article 18-A Standing Board transfer decision cannot be modified.', 1;
  END;
END;
GO
