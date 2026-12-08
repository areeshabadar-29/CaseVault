-- triggers_courts.sql  (Phase 8)
CREATE OR ALTER TRIGGER dbo.trg_court_hearings_rules ON dbo.court_hearings
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50331: a hearing that has been held, adjourned or cancelled is final
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status <> 'Scheduled')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50331, 'A hearing that already has an outcome cannot be changed.', 1;
  END
  -- 50332: the court's decision on a hearing, the case and the date of a hearing cannot be moved
  IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.hearing_id = i.hearing_id
             WHERE i.case_id <> d.case_id OR i.court_id <> d.court_id OR i.hearing_date <> d.hearing_date)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50332, 'The case, court and date of a hearing cannot be changed. Adjourn it to a new date instead.', 1;
  END
END;
GO
