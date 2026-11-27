-- 23_evidence_transfers.sql  
CREATE TABLE evidence_transfers (
  transfer_id     INT IDENTITY(1,1) PRIMARY KEY,
  evidence_id     INT          NOT NULL,
  from_officer_id INT          NOT NULL,
  to_officer_id   INT          NOT NULL,
  authorized_by   INT          NULL,
  transferred_at  DATETIME2    NOT NULL CONSTRAINT df_evidence_transfers_transferred_at DEFAULT SYSDATETIME(),
  reason          VARCHAR(255) NOT NULL,
  CONSTRAINT chk_evidence_transfers_different CHECK (from_officer_id <> to_officer_id),
  CONSTRAINT fk_evidence_transfers_evidence FOREIGN KEY (evidence_id)
    REFERENCES evidence (evidence_id) ON DELETE NO ACTION,
  CONSTRAINT fk_evidence_transfers_from FOREIGN KEY (from_officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_evidence_transfers_to FOREIGN KEY (to_officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_evidence_transfers_authorizer FOREIGN KEY (authorized_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO