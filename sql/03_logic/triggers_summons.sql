-- triggers_summons.sql  (Phase 4)
CREATE OR ALTER TRIGGER dbo.trg_summons_rules ON dbo.summons
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50230: a new summons is issued by an in-scope SHO (summons.approve) or an IO assigned to the case (summons.issue)
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.case_participants cp ON cp.participant_id = i.participant_id
             WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.summons_id = i.summons_id)
               AND dbo.fn_officer_can_in_station(i.issued_by, 'summons.approve', dbo.fn_case_station_id(cp.case_id)) = 0
               AND NOT (dbo.fn_officer_can(i.issued_by, 'summons.issue') = 1 AND dbo.fn_has_active_assignment(i.issued_by, cp.case_id) = 1))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50230, 'Only an in-scope SHO (summons.approve) or an officer assigned to the case (summons.issue) can issue a summons.', 1;
  END
  -- 50231: once a summons has an outcome it is final
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status <> 'Issued')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50231, 'A summons that already has an outcome cannot be changed.', 1;
  END
END;
GO
