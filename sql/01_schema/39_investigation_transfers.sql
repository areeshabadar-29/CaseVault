-- 39_investigation_transfers.sql (FYP Member B — Task B2: Article 18-A Police Order 2002)
-- Tracks Change of Investigation requests & Standing Board decisions:
--   1st Transfer -> SP Investigation (District Standing Board, rank >= 7)
--   2nd Transfer -> DIG Investigation (Regional / Capital Board, rank >= 9)
--   3rd Transfer -> IGP (Provincial Standing Board, rank = 11)
-- Maximum 3 transfers per case. Records are immutable once decided and never deleted.
-- Idempotent: safe to re-run via build_all.sql anytime.
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.investigation_transfers', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.investigation_transfers (
    transfer_id        INT IDENTITY(1,1) PRIMARY KEY,
    case_id            INT          NOT NULL,
    transfer_number    TINYINT      NOT NULL,
    board_level        VARCHAR(40)  NOT NULL,
    requested_by_party VARCHAR(20)  NOT NULL,
    reason             VARCHAR(500) NOT NULL,
    from_officer_id    INT          NULL,
    to_officer_id      INT          NULL,
    status             VARCHAR(20)  NOT NULL CONSTRAINT df_inv_transfers_status DEFAULT 'Pending',
    requested_by       INT          NOT NULL,
    requested_at       DATETIME2(0) NOT NULL CONSTRAINT df_inv_transfers_req_at DEFAULT SYSDATETIME(),
    decided_by         INT          NULL,
    decided_at         DATETIME2(0) NULL,
    decision_note      VARCHAR(500) NULL,
    CONSTRAINT chk_inv_transfers_num    CHECK (transfer_number IN (1, 2, 3)),
    CONSTRAINT chk_inv_transfers_board  CHECK (board_level IN ('SP Investigation', 'DIG Investigation', 'IGP')),
    CONSTRAINT chk_inv_transfers_party  CHECK (requested_by_party IN ('Complainant', 'Accused', 'Officer')),
    CONSTRAINT chk_inv_transfers_status CHECK (status IN ('Pending', 'Approved', 'Rejected')),
    CONSTRAINT chk_inv_transfers_reason CHECK (LEN(LTRIM(RTRIM(reason))) > 0),
    CONSTRAINT chk_inv_transfers_decide_pair CHECK (
      (status = 'Pending' AND decided_by IS NULL AND decided_at IS NULL)
      OR (status IN ('Approved', 'Rejected') AND decided_by IS NOT NULL AND decided_at IS NOT NULL)
    ),
    CONSTRAINT chk_inv_transfers_diff_io CHECK (
      from_officer_id IS NULL OR to_officer_id IS NULL OR from_officer_id <> to_officer_id
    ),
    CONSTRAINT fk_inv_transfers_case  FOREIGN KEY (case_id)         REFERENCES dbo.cases (case_id)       ON DELETE NO ACTION,
    CONSTRAINT fk_inv_transfers_from  FOREIGN KEY (from_officer_id) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_inv_transfers_to    FOREIGN KEY (to_officer_id)   REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_inv_transfers_reqby FOREIGN KEY (requested_by)    REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_inv_transfers_decby FOREIGN KEY (decided_by)      REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'uq_inv_transfers_one_pending' AND object_id = OBJECT_ID('dbo.investigation_transfers'))
  CREATE UNIQUE NONCLUSTERED INDEX uq_inv_transfers_one_pending
    ON dbo.investigation_transfers (case_id)
    WHERE status = 'Pending';
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_inv_transfers_case' AND object_id = OBJECT_ID('dbo.investigation_transfers'))
  CREATE NONCLUSTERED INDEX ix_inv_transfers_case
    ON dbo.investigation_transfers (case_id, transfer_number);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_inv_transfers_status_board' AND object_id = OBJECT_ID('dbo.investigation_transfers'))
  CREATE NONCLUSTERED INDEX ix_inv_transfers_status_board
    ON dbo.investigation_transfers (status, board_level);
GO
