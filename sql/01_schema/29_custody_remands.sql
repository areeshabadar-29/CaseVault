-- 29_custody_remands.sql  (Phase 5)
-- A magistrate's order that lets the police keep a suspect longer (physical remand, CrPC s.167).
-- One row per order. The total for one custody is at most 15 days (checked by a trigger).
-- court_id can be added here in Phase 8; until then the magistrate is written as text.
CREATE TABLE custody_remands (
  remand_id    INT IDENTITY(1,1) PRIMARY KEY,
  custody_id   INT          NOT NULL,
  remand_from  DATETIME2(0) NOT NULL,
  days_granted INT          NOT NULL,
  remand_until AS DATEADD(DAY, days_granted, remand_from) PERSISTED,
  magistrate   VARCHAR(100) NULL,
  order_note   VARCHAR(300) NULL,
  recorded_by  INT          NOT NULL,
  recorded_at  DATETIME2(0) NOT NULL CONSTRAINT df_remands_recorded_at DEFAULT SYSDATETIME(),
  CONSTRAINT chk_remands_days CHECK (days_granted BETWEEN 1 AND 15),
  CONSTRAINT fk_remands_custody FOREIGN KEY (custody_id) REFERENCES custody_records (custody_id) ON DELETE NO ACTION,
  CONSTRAINT fk_remands_officer FOREIGN KEY (recorded_by) REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
CREATE INDEX ix_remands_custody ON custody_remands (custody_id);
GO
