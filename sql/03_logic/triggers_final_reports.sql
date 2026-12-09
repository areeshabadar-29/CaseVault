-- triggers_final_reports.sql  (Phase 6 & Phase 10)
CREATE OR ALTER TRIGGER dbo.trg_final_reports_rules ON dbo.final_reports
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50320: the content of a report, and a forward/check/approve/decision once made, cannot be edited
  IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.report_id = i.report_id
             WHERE i.case_id <> d.case_id OR i.report_type <> d.report_type OR i.prepared_by <> d.prepared_by
                OR i.prepared_at <> d.prepared_at OR i.summary <> d.summary
                OR (d.forwarded_at IS NOT NULL AND (i.forwarded_by <> d.forwarded_by OR i.forwarded_at <> d.forwarded_at))
                OR (d.checked_at IS NOT NULL AND (i.checked_by <> d.checked_by OR i.checked_at <> d.checked_at))
                OR (d.approved_at IS NOT NULL AND (i.approved_by <> d.approved_by OR i.approved_at <> d.approved_at))
                OR (d.magistrate_decision <> 'Pending' AND i.magistrate_decision <> d.magistrate_decision))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50320, 'A final report cannot be changed once recorded. Only SHO forwarding, SDPO review, SP approval, Magistrate decision and superseding are allowed.', 1;
  END
  -- 50321: a report is reviewed by an Active SDPO (rank DSP or above) or SP with finalreport.review permission
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.checked_by IS NOT NULL
               AND dbo.fn_officer_can(i.checked_by, 'finalreport.review') = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50321, 'A final report must be reviewed by an Active SDPO (rank DSP or above) or SP with finalreport.review permission.', 1;
  END
END;
GO
