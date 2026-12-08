-- triggers_final_reports.sql  (Phase 6)
CREATE OR ALTER TRIGGER dbo.trg_final_reports_rules ON dbo.final_reports
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50320: the content of a report, and a check or decision once made, cannot be edited
  IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.report_id = i.report_id
             WHERE i.case_id <> d.case_id OR i.report_type <> d.report_type OR i.prepared_by <> d.prepared_by
                OR i.prepared_at <> d.prepared_at OR i.summary <> d.summary
                OR (d.checked_at IS NOT NULL AND (i.checked_by <> d.checked_by OR i.checked_at <> d.checked_at))
                OR (d.magistrate_decision <> 'Pending' AND i.magistrate_decision <> d.magistrate_decision))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50320, 'A final report cannot be changed once recorded. Only the check, the magistrate decision and superseding are allowed.', 1;
  END
  -- 50321: a report is checked by an Active supervisor of rank Inspector or above
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.checked_by IS NOT NULL
               AND (dbo.fn_is_supervisor(i.checked_by) = 0
                    OR NOT EXISTS (SELECT 1 FROM dbo.officers o JOIN dbo.ranks r ON r.rank_id = o.rank_id
                                   WHERE o.officer_id = i.checked_by
                                     AND r.rank_level >= (SELECT rank_level FROM dbo.ranks WHERE rank_id = 5))))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50321, 'A final report must be checked by a supervisor of rank Inspector or above.', 1;
  END
END;
GO
