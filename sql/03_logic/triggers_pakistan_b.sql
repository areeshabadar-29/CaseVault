-- triggers_pakistan_b.sql  (Phase 10, Member B)
-- Table-level enforcement triggers for Pakistani police authority rules, immutability, and history preservation.
-- Error numbers start at 50350.
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Never delete an FIR (CrPC s.154)
CREATE OR ALTER TRIGGER dbo.trg_firs_block_delete
ON dbo.firs
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50351, 'An FIR can never be deleted (CrPC s.154). Record a Cancellation or Untraced final report instead.', 1;
END;
GO

-- 2. Never delete officer designation history (keep with is_current = 0)
CREATE OR ALTER TRIGGER dbo.trg_officer_designations_block_delete
ON dbo.officer_designations
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50350, 'Officer designation history cannot be deleted. End the designation with is_current = 0 instead.', 1;
END;
GO

-- 3. Enforce rank minimum and single current SHO / SDPO on officer_designations
CREATE OR ALTER TRIGGER dbo.trg_officer_designations_rules
ON dbo.officer_designations
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1
    FROM inserted i
    JOIN dbo.officers o ON o.officer_id = i.officer_id
    JOIN dbo.ranks r ON r.rank_id = o.rank_id
    JOIN dbo.designations d ON d.designation_id = i.designation_id
    WHERE i.is_current = 1 AND d.min_rank_level IS NOT NULL AND r.rank_level < d.min_rank_level
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50386, 'Officer rank is below the minimum rank required for this designation.', 1;
  END

  IF EXISTS (
    SELECT od.station_id
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE d.designation_name = 'SHO' AND od.is_current = 1 AND od.station_id IS NOT NULL
    GROUP BY od.station_id HAVING COUNT(*) > 1
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50387, 'A police station can have only one current SHO.', 1;
  END

  IF EXISTS (
    SELECT od.sub_division_id
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE d.designation_name = 'SDPO' AND od.is_current = 1 AND od.sub_division_id IS NOT NULL
    GROUP BY od.sub_division_id HAVING COUNT(*) > 1
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50388, 'A sub-division can have only one current SDPO.', 1;
  END
END;
GO

-- 4. Bail records: never delete; cannot alter a recorded court decision; accused must belong to case
CREATE OR ALTER TRIGGER dbo.trg_bail_records_block_delete
ON dbo.bail_records
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50373, 'Bail court records cannot be deleted.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_bail_records_rules
ON dbo.bail_records
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.decision <> 'Pending')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50370, 'A recorded court bail decision cannot be modified.', 1;
  END

  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN dbo.case_participants cp ON cp.participant_id = i.participant_id
    WHERE cp.case_id <> i.case_id
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50371, 'The accused participant does not belong to the specified case.', 1;
  END
END;
GO

-- 5. Case teams / JIT: never delete; High/Critical priority only; requires SHO + SP approval
CREATE OR ALTER TRIGGER dbo.trg_case_teams_block_delete
ON dbo.case_teams
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50380, 'Case team / JIT records cannot be deleted. Mark is_current = 0 with ended_at instead.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_case_teams_rules
ON dbo.case_teams
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN dbo.cases c ON c.case_id = i.case_id
    WHERE c.priority NOT IN ('High', 'Critical')
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50375, 'A Specialized Team or JIT requires a High or Critical priority case.', 1;
  END

  IF EXISTS (SELECT 1 FROM inserted i
             WHERE dbo.fn_officer_can_in_station(i.sho_approved_by, 'case.assign', dbo.fn_case_station_id(i.case_id)) = 0
               AND dbo.fn_officer_can_in_station(i.sho_approved_by, 'case.reassign', dbo.fn_case_station_id(i.case_id)) = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50376, 'SHO approval must be granted by an Active in-scope SHO with case.assign permission.', 1;
  END

  IF EXISTS (SELECT 1 FROM inserted i
             WHERE dbo.fn_officer_can_in_station(i.sp_approved_by, 'team.create', dbo.fn_case_station_id(i.case_id)) = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50377, 'SP-level approval (team.create permission, rank SP or above) is required for a Specialized Team or JIT.', 1;
  END

  IF EXISTS (
    SELECT 1 FROM inserted i
    LEFT JOIN deleted d ON d.team_member_id = i.team_member_id
    JOIN dbo.officers o ON o.officer_id = i.officer_id
    WHERE (d.team_member_id IS NULL OR d.officer_id <> i.officer_id) AND o.duty_status <> 'Active'
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50379, 'Only an Active officer can be assigned to a Specialized Team or JIT.', 1;
  END
END;
GO

-- 6. Case links: never delete
CREATE OR ALTER TRIGGER dbo.trg_case_links_block_delete
ON dbo.case_links
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50384, 'Case coordination links cannot be deleted. Update status to Disproved instead.', 1;
END;
GO
