-- Member C triggers. SQL Server has no BEFORE triggers: INSTEAD OF fires first and either
-- throws or performs the action itself, which is the same effect.
-- Error numbers 50341-50350 belong to Member C.

-- 1. BEFORE INSERT equivalent: validate every handover, then insert it.
--    Rejects a sender who is not the current holder, a receiver who is not Active,
--    an authorized_by who is not an SHO/command officer, a holder who is not Active without SHO/command authorization,
--    and evidence that already has a final disposition.
CREATE OR ALTER TRIGGER dbo.trg_evidence_transfers_validate
ON evidence_transfers
INSTEAD OF INSERT
AS
BEGIN
  SET NOCOUNT ON;

  IF EXISTS (SELECT 1 FROM inserted i JOIN evidence e ON e.evidence_id = i.evidence_id
             WHERE i.from_officer_id <> e.current_holder_id)
    THROW 50341, 'Transfer rejected: the sender is not the current holder of this evidence.', 1;

  IF EXISTS (SELECT 1 FROM inserted i JOIN officers o ON o.officer_id = i.to_officer_id
             WHERE o.duty_status <> 'Active')
    THROW 50342, 'Transfer rejected: the receiving officer is not Active.', 1;

  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.authorized_by IS NOT NULL AND dbo.fn_is_sho_or_above(i.authorized_by) = 0)
    THROW 50343, 'Transfer rejected: authorized_by is not an Active SHO or senior command officer.', 1;

  IF EXISTS (SELECT 1 FROM inserted i
             JOIN evidence e ON e.evidence_id = i.evidence_id
             JOIN officers h ON h.officer_id = e.current_holder_id
             WHERE h.duty_status <> 'Active' AND i.authorized_by IS NULL)
    THROW 50344, 'Transfer rejected: the holder is not Active, so an SHO or senior command officer must authorize it.', 1;

  IF EXISTS (SELECT 1 FROM inserted i JOIN evidence e ON e.evidence_id = i.evidence_id
             WHERE e.disposition_status IN ('Returned','Sent to Court','Destroyed'))
    THROW 50345, 'Transfer rejected: this evidence already has a final disposition.', 1;

  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, transferred_at, reason)
  SELECT evidence_id, from_officer_id, to_officer_id, authorized_by, COALESCE(transferred_at, SYSDATETIME()), reason
  FROM inserted;
END;
GO

-- 2. AFTER INSERT: the receiver of the newest transfer becomes the current holder.
CREATE OR ALTER TRIGGER dbo.trg_evidence_transfers_set_holder
ON evidence_transfers
AFTER INSERT
AS
BEGIN
  SET NOCOUNT ON;

  UPDATE e
  SET current_holder_id = x.to_officer_id
  FROM evidence e
  JOIN (SELECT i.evidence_id, i.to_officer_id,
               ROW_NUMBER() OVER (PARTITION BY i.evidence_id ORDER BY i.transfer_id DESC) AS rn
        FROM inserted i) x ON x.evidence_id = e.evidence_id AND x.rn = 1;
END;
GO

-- 3. BEFORE DELETE equivalent: nothing in the chain of custody is ever deleted.
CREATE OR ALTER TRIGGER dbo.trg_evidence_block_delete
ON evidence
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50346, 'evidence cannot be deleted. Change its disposition instead.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_evidence_transfers_block_delete
ON evidence_transfers
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50347, 'evidence_transfers cannot be deleted: it is the chain of custody.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_statements_block_delete
ON statements
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50348, 'statements cannot be deleted. Add a new statement to correct one (U47).', 1;
END;
GO

-- 4. Extra: transfers and statements are never edited either (U47). A correction is a new row.
CREATE OR ALTER TRIGGER dbo.trg_evidence_transfers_block_update
ON evidence_transfers
INSTEAD OF UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50349, 'evidence_transfers cannot be updated: add a new transfer instead.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_statements_block_update
ON statements
INSTEAD OF UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50350, 'statements cannot be updated. Add a new statement to correct one (U47).', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_evidence_holder_guard
ON evidence
AFTER UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF UPDATE(current_holder_id)
     AND EXISTS (SELECT 1
                 FROM inserted i
                 JOIN deleted d ON d.evidence_id = i.evidence_id
                 WHERE i.current_holder_id <> d.current_holder_id
                   AND i.current_holder_id <> ISNULL((SELECT TOP 1 t.to_officer_id
                                                      FROM evidence_transfers t
                                                      WHERE t.evidence_id = i.evidence_id
                                                      ORDER BY t.transfer_id DESC), -1))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50351, 'The current holder can only change through a recorded transfer.', 1;
  END
END;
GO