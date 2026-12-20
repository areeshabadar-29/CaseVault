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