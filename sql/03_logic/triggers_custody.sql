-- triggers_custody.sql  (Phase 5 & Final Pakistan Compliance — CrPC s.61 & s.167)
CREATE OR ALTER TRIGGER dbo.trg_custody_rules ON dbo.custody_records
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50250: a new custody record is made by an assigned IO (arrest.record), Custody Duty Officer (custody.record_entry), or SHO (custody.supervise)
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.case_participants cp ON cp.participant_id = i.participant_id
             WHERE NOT EXISTS (SELECT 1 FROM deleted d WHERE d.custody_id = i.custody_id)
               AND NOT (dbo.fn_officer_can(i.arrested_by, 'arrest.record') = 1 AND dbo.fn_has_active_assignment(i.arrested_by, cp.case_id) = 1)
               AND dbo.fn_officer_can_in_station(i.arrested_by, 'custody.record_entry', i.station_id) = 0
               AND dbo.fn_officer_can_in_station(i.arrested_by, 'custody.supervise', i.station_id) = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50250, 'Only a station SHO, Custody Duty Officer, or an officer assigned to the case (arrest.record) can record a custody.', 1;
  END;
  -- 50251: once custody has ended the record is final
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status <> 'In Custody')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50251, 'A custody record that has ended cannot be changed.', 1;
  END;
  -- 50611: transfer to judicial custody MUST specify receiving prison and judicial warrant reference
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.status = 'Sent to Judicial Custody'
               AND (i.judicial_prison_name IS NULL OR LEN(LTRIM(RTRIM(i.judicial_prison_name))) < 3
                    OR i.jail_warrant_no IS NULL OR LEN(LTRIM(RTRIM(i.jail_warrant_no))) < 3))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50611, 'Transfer to judicial custody requires both judicial_prison_name and jail_warrant_no (CrPC s.167).', 1;
  END;
END;
GO

-- A Magistrate's remand order: requires court/Magistrate + court_order_no, only while in custody, <=15 days total, immutable.
CREATE OR ALTER TRIGGER dbo.trg_custody_remands_rules ON dbo.custody_remands
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50270: a remand order cannot be changed after it is recorded
  IF EXISTS (SELECT 1 FROM deleted)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50270, 'A remand order cannot be changed once it is recorded.', 1;
  END;
  -- 50610: every remand order MUST identify the authorizing Magistrate/court AND carry a verified court_order_no
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE (i.court_id IS NULL AND (i.magistrate IS NULL OR LEN(LTRIM(RTRIM(i.magistrate))) = 0))
                OR i.court_order_no IS NULL OR LEN(LTRIM(RTRIM(i.court_order_no))) < 3)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50610, 'Remand order requires an authorizing Judicial Magistrate/Court AND a verified court_order_no (CrPC s.167). Police cannot grant remand.', 1;
  END;
  -- 50271: remand only applies while the suspect is in custody
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.custody_records c ON c.custody_id = i.custody_id
             WHERE c.status <> 'In Custody')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50271, 'Remand can only be recorded while the suspect is in custody.', 1;
  END;
  -- 50272: at most 15 days of physical remand in total (CrPC s.167)
  IF EXISTS (SELECT 1 FROM dbo.custody_remands r
             WHERE r.custody_id IN (SELECT custody_id FROM inserted)
             GROUP BY r.custody_id HAVING SUM(r.days_granted) > 15)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50272, 'Physical remand cannot be more than 15 days in total (CrPC section 167).', 1;
  END;
END;
GO
