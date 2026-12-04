-- 27_summons.sql  (Phase 4)
-- A summons calls a case participant (complainant, victim, witness or suspect) to appear at the station.
-- A person can be called many times. Rows are never deleted; the outcome is recorded on the row.
CREATE TABLE summons (
  summons_id     INT IDENTITY(1,1) PRIMARY KEY,
  participant_id INT          NOT NULL,
  issued_by      INT          NOT NULL,
  issued_on      DATE         NOT NULL CONSTRAINT df_summons_issued_on DEFAULT CAST(SYSDATETIME() AS DATE),
  appear_by      DATE         NOT NULL,
  reason         VARCHAR(300) NOT NULL,
  status         VARCHAR(20)  NOT NULL CONSTRAINT df_summons_status DEFAULT 'Issued',
  appeared_on    DATE         NULL,
  note           VARCHAR(300) NULL,
  CONSTRAINT chk_summons_status CHECK (status IN ('Issued', 'Appeared', 'Did Not Appear', 'Cancelled')),
  CONSTRAINT chk_summons_dates  CHECK (appear_by >= issued_on),
  CONSTRAINT chk_summons_reason CHECK (LEN(LTRIM(RTRIM(reason))) > 0),
  -- a date of appearance exists exactly when the person appeared
  CONSTRAINT chk_summons_appeared CHECK (
    (status = 'Appeared' AND appeared_on IS NOT NULL AND appeared_on >= issued_on)
    OR (status <> 'Appeared' AND appeared_on IS NULL)),
  CONSTRAINT fk_summons_participants FOREIGN KEY (participant_id)
    REFERENCES case_participants (participant_id) ON DELETE NO ACTION,
  CONSTRAINT fk_summons_officers FOREIGN KEY (issued_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
CREATE INDEX ix_summons_participant ON summons (participant_id);
GO
