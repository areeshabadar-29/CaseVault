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
