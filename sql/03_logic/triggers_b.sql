-- =====================================================================
-- triggers_b.sql  (Member B)
-- The procedures already check these rules; the triggers make the TABLES refuse bad data
-- even when someone writes with a plain INSERT / UPDATE. They load after the seed data,
-- so they guard new changes only.
-- SQL Server has no BEFORE triggers: each one is an AFTER trigger that rolls back and throws.
-- =====================================================================

-- ---------------------------------------------------------------------
-- TRIGGER 1a: incidents - no duplicate-of-duplicate chain (U4)
--   * the original must not itself be a duplicate
--   * an incident that other incidents point to cannot become a duplicate
--   * status Duplicate (4) and duplicate_of_incident_id must go together
-- ---------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_incidents_duplicate_rules
ON incidents
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT (UPDATE(duplicate_of_incident_id) OR UPDATE(incident_status_id)) RETURN;

  IF EXISTS (SELECT 1 FROM inserted i
             JOIN incidents o ON o.incident_id = i.duplicate_of_incident_id
             WHERE o.duplicate_of_incident_id IS NOT NULL OR o.incident_status_id = 4)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50200, 'An incident cannot be a duplicate of another duplicate. Point to the real original.', 1;
  END

  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.duplicate_of_incident_id IS NOT NULL
               AND EXISTS (SELECT 1 FROM incidents d WHERE d.duplicate_of_incident_id = i.incident_id))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50201, 'Other incidents are duplicates of this one, so it cannot become a duplicate itself.', 1;
  END

  IF EXISTS (SELECT 1 FROM inserted i
             WHERE (i.incident_status_id = 4 AND i.duplicate_of_incident_id IS NULL)
                OR (i.incident_status_id <> 4 AND i.duplicate_of_incident_id IS NOT NULL))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50202, 'Status Duplicate and the duplicate-of link must be set together.', 1;
  END
END;
GO

-- ---------------------------------------------------------------------
-- TRIGGER 1b: case_incidents - no case for a duplicate incident (U15)
--   * an 'Original' link is refused for an incident that is a duplicate
--   * a 'Duplicate Report' link is refused for an incident that is not a duplicate
-- ---------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_case_incidents_no_case_for_duplicate
ON case_incidents
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  IF EXISTS (SELECT 1 FROM inserted ci
             JOIN incidents inc ON inc.incident_id = ci.incident_id
             WHERE ci.link_type = 'Original'
               AND (inc.duplicate_of_incident_id IS NOT NULL OR inc.incident_status_id = 4))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50203, 'A duplicate incident cannot have its own case. Link it to the original''s case instead.', 1;
  END

  IF EXISTS (SELECT 1 FROM inserted ci
             JOIN incidents inc ON inc.incident_id = ci.incident_id
             WHERE ci.link_type = 'Duplicate Report' AND inc.duplicate_of_incident_id IS NULL)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50204, 'Only an incident marked as a duplicate can be linked to a case as a Duplicate Report.', 1;
  END
END;
GO

-- ---------------------------------------------------------------------
-- TRIGGER 2: cases - no illegal status jump (U25)
-- Same list of moves as sp_change_case_status, plus Open Unassigned -> Open Assigned
-- (which sp_assign_officer performs).
-- ---------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_cases_status_transition
ON cases
AFTER UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT UPDATE(status_id) RETURN;

  IF EXISTS (
    SELECT 1
    FROM inserted i
    JOIN deleted d ON d.case_id = i.case_id
    WHERE i.status_id <> d.status_id
      AND NOT (
        (d.status_id IN (5, 24, 25, 26, 27) AND i.status_id = 6)
        OR (d.status_id = 1 AND i.status_id IN (2, 5, 9))
        OR (d.status_id = 2 AND i.status_id IN (3, 4, 5, 11, 12, 13))
        OR (d.status_id = 3 AND i.status_id IN (4, 5, 11, 12, 13, 14, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27))
        OR (d.status_id = 4 AND i.status_id IN (3, 5, 11, 12, 13, 14, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27))
        OR (d.status_id = 6 AND i.status_id IN (3, 4, 5, 10, 11, 12, 13, 14, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27))
        OR (d.status_id = 7 AND i.status_id IN (8, 5))
        OR (d.status_id = 8 AND i.status_id IN (9, 5))
        OR (d.status_id = 9 AND i.status_id IN (10, 5))
        OR (d.status_id = 10 AND i.status_id IN (11, 12, 13, 3, 4, 5))
        OR (d.status_id IN (11, 12, 13, 14, 15, 16) AND i.status_id IN (4, 5, 11, 12, 13, 14, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27))
        OR (d.status_id IN (17, 20, 21, 22, 23) AND i.status_id IN (11, 14, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 5))
        OR (d.status_id = 18 AND i.status_id IN (6, 11, 20, 21, 22, 24, 27, 5))
        OR (d.status_id = 19 AND i.status_id IN (11, 20, 21, 22, 24, 27, 5))
      ))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50210, 'Illegal case status change. For example a closed case can only be reopened.', 1;
  END
END;
GO

-- ---------------------------------------------------------------------
-- TRIGGER 3: case_assignments - no assignment to a non-Active officer (U24)
-- Checks new rows, and rows where the officer is changed. Ending an old assignment
-- (changing end_date) is always allowed, even if the officer is now on leave.
-- ---------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_case_assignments_active_officer
ON case_assignments
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  IF EXISTS (
    SELECT 1
    FROM inserted i
    LEFT JOIN deleted d ON d.assignment_id = i.assignment_id
    JOIN officers o ON o.officer_id = i.officer_id
    WHERE (d.assignment_id IS NULL OR d.officer_id <> i.officer_id)
      AND o.duty_status <> 'Active')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50220, 'Only an Active officer can be assigned to a case.', 1;
  END
END;
GO
