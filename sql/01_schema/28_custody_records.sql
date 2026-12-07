-- 28_custody_records.sql  (Phase 5)
-- A suspect held by the police. Police may hold a person for 24 hours (CrPC s.61); after that the suspect must be
-- released or produced before a magistrate, who may grant physical remand (custody_remands, at most 15 days in
-- total, CrPC s.167), send the suspect to judicial custody, or release on bail.
-- must_release_by is the first deadline: arrested_at + 24 hours. Remands move the deadline later.
-- Rows are never deleted: a suspect can be held more than once, each time is a new row.
CREATE TABLE custody_records (
  custody_id      INT IDENTITY(1,1) PRIMARY KEY,
  participant_id  INT          NOT NULL,
  role_in_case    VARCHAR(20)  NOT NULL CONSTRAINT df_custody_role DEFAULT 'Suspect',
  arrested_by     INT          NOT NULL,
  station_id      INT          NOT NULL,
  arrested_at     DATETIME2(0) NOT NULL CONSTRAINT df_custody_arrested_at DEFAULT SYSDATETIME(),
  must_release_by AS DATEADD(HOUR, 24, arrested_at) PERSISTED,
  grounds         VARCHAR(300) NOT NULL,
  status          VARCHAR(30)  NOT NULL CONSTRAINT df_custody_status DEFAULT 'In Custody',
  ended_at        DATETIME2(0) NULL,
  ended_by        INT          NULL,
  end_note        VARCHAR(300) NULL,
  CONSTRAINT chk_custody_role   CHECK (role_in_case = 'Suspect'),
  CONSTRAINT chk_custody_status CHECK (status IN ('In Custody', 'Released', 'Sent to Judicial Custody')),
  CONSTRAINT chk_custody_grounds CHECK (LEN(LTRIM(RTRIM(grounds))) > 0),
  -- an open record has no end; a finished record has a time and an officer, and does not end before it began
  CONSTRAINT chk_custody_end CHECK (
    (status = 'In Custody' AND ended_at IS NULL AND ended_by IS NULL)
    OR (status <> 'In Custody' AND ended_at IS NOT NULL AND ended_by IS NOT NULL AND ended_at >= arrested_at)),
  CONSTRAINT fk_custody_suspect FOREIGN KEY (participant_id, role_in_case)
    REFERENCES case_participants (participant_id, role_in_case) ON DELETE NO ACTION,
  CONSTRAINT fk_custody_arrested_by FOREIGN KEY (arrested_by) REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_custody_ended_by    FOREIGN KEY (ended_by)    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_custody_station     FOREIGN KEY (station_id)  REFERENCES police_stations (station_id) ON DELETE NO ACTION
);
GO
-- a suspect can be in custody only once at a time
CREATE UNIQUE INDEX ux_custody_one_active ON custody_records (participant_id) WHERE status = 'In Custody';
GO
