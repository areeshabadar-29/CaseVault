-- triggers_phase1_permissions.sql (Phase 1 — Wing-to-Post Enforcement Trigger)
-- Refuses assigning an Investigation post to an Operations wing officer, and refuses
-- assigning an Operations post to an Investigation wing officer.
-- Executive and Support wing officers are not restricted.
-- Error code: 50501
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER dbo.trg_officer_designations_wing_match
ON dbo.officer_designations
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  IF EXISTS (
    SELECT 1
    FROM inserted i
    JOIN dbo.officers o     ON o.officer_id = i.officer_id
    JOIN dbo.designations d ON d.designation_id = i.designation_id
    WHERE i.is_current = 1
      AND (
        (d.short_code IN ('IO', 'IC_INV', 'DSP_INV', 'SP_INV', 'DIG_INV') AND o.wing = 'Operations')
        OR (d.short_code IN ('SHO', 'SDPO', 'SP_OPS', 'DIG_OPS', 'DO', 'DUTY', 'FDO', 'BEAT', 'MOHARRIR', 'CDO') AND o.wing = 'Investigation')
      )
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50501, 'Wing mismatch: an Operations wing officer cannot hold an Investigation post, and an Investigation wing officer cannot hold an Operations post.', 1;
  END;
END;
GO
