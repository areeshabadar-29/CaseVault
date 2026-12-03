-- triggers_firs.sql  (Phase 2)
-- Rules for an FIR. Each failure rolls back and raises an error.
CREATE OR ALTER TRIGGER dbo.trg_firs_rules ON dbo.firs
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50210: only an incident whose case was opened can have an FIR
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.incidents n ON n.incident_id = i.incident_id
             JOIN dbo.incident_statuses s ON s.incident_status_id = n.incident_status_id
             WHERE s.status_name <> 'Case Opened')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50210, 'An FIR can only be registered for an incident whose case was opened.', 1;
  END
  -- 50211: the FIR belongs to the station that handles the incident
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.incidents n ON n.incident_id = i.incident_id
             WHERE n.station_id <> i.station_id)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50211, 'The FIR must belong to the station that handles the incident.', 1;
  END
  -- 50212: not before the incident was reported
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.incidents n ON n.incident_id = i.incident_id
             WHERE i.registered_at < n.reported_at)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50212, 'An FIR cannot be registered before the incident was reported.', 1;
  END
  -- 50213: registered by an officer of the same station
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.officers o ON o.officer_id = i.registered_by
             WHERE o.station_id <> i.station_id)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50213, 'The FIR must be registered by an officer of the same station.', 1;
  END
END;
GO
