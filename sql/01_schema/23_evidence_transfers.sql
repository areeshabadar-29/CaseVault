-- 23_evidence_transfers.sql  (level 5)  Owner: Member C
-- One row per handover = the chain of custody. Never updated or deleted.
-- authorized_by is filled when a supervisor approves a handover because the
-- holder was on leave.
CREATE TABLE evidence_transfers (
  transfer_id     INT AUTO_INCREMENT PRIMARY KEY,
  evidence_id     INT NOT NULL,
  from_officer_id INT NOT NULL,
  to_officer_id   INT NOT NULL,
  authorized_by   INT NULL,
  transferred_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  reason          VARCHAR(255) NOT NULL,
  CONSTRAINT chk_evidence_transfers_different CHECK (from_officer_id <> to_officer_id),
  CONSTRAINT fk_evidence_transfers_evidence FOREIGN KEY (evidence_id)
    REFERENCES evidence (evidence_id) ON DELETE RESTRICT,
  CONSTRAINT fk_evidence_transfers_from FOREIGN KEY (from_officer_id)
    REFERENCES officers (officer_id) ON DELETE RESTRICT,
  CONSTRAINT fk_evidence_transfers_to FOREIGN KEY (to_officer_id)
    REFERENCES officers (officer_id) ON DELETE RESTRICT,
  CONSTRAINT fk_evidence_transfers_authorizer FOREIGN KEY (authorized_by)
    REFERENCES officers (officer_id) ON DELETE RESTRICT
) ENGINE=InnoDB;
