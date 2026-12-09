-- 34_bail_links_teams.sql  (Phase 10, Member B)
-- New tables for the Pakistani investigation lifecycle:
--   bail_records: court bail applications & recorded court outcomes (separate from case status; system never grants bail)
--   case_links:   related cases (same gang, same pattern, IO coordination); separate FIRs are never merged
--   case_teams:   specialized teams / JITs on High or Critical priority cases (requires SHO + SP approval)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Bail records (only court outcomes are recorded; bail is allowed to be recorded for any offence including murder)
IF OBJECT_ID('dbo.bail_records', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.bail_records (
    bail_id          INT IDENTITY(1,1) PRIMARY KEY,
    case_id          INT          NOT NULL,
    participant_id   INT          NOT NULL,
    role_in_case     VARCHAR(20)  NOT NULL CONSTRAINT df_bail_role DEFAULT 'Suspect',
    bail_type        VARCHAR(20)  NOT NULL,
    court_id         INT          NOT NULL,
    application_date DATE         NOT NULL,
    decision         VARCHAR(20)  NOT NULL CONSTRAINT df_bail_decision DEFAULT 'Pending',
    decided_on       DATE         NULL,
    conditions_note  VARCHAR(500) NULL,
    recorded_by      INT          NOT NULL,
    recorded_at      DATETIME2(0) NOT NULL CONSTRAINT df_bail_recorded_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_bail_role     CHECK (role_in_case = 'Suspect'),
    CONSTRAINT chk_bail_type     CHECK (bail_type IN ('Pre-arrest', 'Post-arrest')),
    CONSTRAINT chk_bail_decision CHECK (decision IN ('Pending', 'Granted', 'Rejected')),
    CONSTRAINT chk_bail_decided  CHECK (
      (decision = 'Pending' AND decided_on IS NULL)
      OR (decision <> 'Pending' AND decided_on IS NOT NULL AND decided_on >= application_date)),
    CONSTRAINT fk_bail_case      FOREIGN KEY (case_id) REFERENCES dbo.cases (case_id) ON DELETE NO ACTION,
    CONSTRAINT fk_bail_suspect   FOREIGN KEY (participant_id, role_in_case)
      REFERENCES dbo.case_participants (participant_id, role_in_case) ON DELETE NO ACTION,
    CONSTRAINT fk_bail_court     FOREIGN KEY (court_id) REFERENCES dbo.courts (court_id) ON DELETE NO ACTION,
    CONSTRAINT fk_bail_officer   FOREIGN KEY (recorded_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_bail_records_case' AND object_id = OBJECT_ID('dbo.bail_records'))
  CREATE INDEX ix_bail_records_case ON dbo.bail_records (case_id, participant_id);
GO

-- 2. Case links (related cases for same gang, same pattern, IO coordination; FIRs are never merged)
IF OBJECT_ID('dbo.case_links', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.case_links (
    link_id           INT IDENTITY(1,1) PRIMARY KEY,
    case_id_1         INT          NOT NULL,
    case_id_2         INT          NOT NULL,
    link_type         VARCHAR(40)  NOT NULL,
    coordination_note VARCHAR(500) NOT NULL,
    linked_by         INT          NOT NULL,
    approved_by       INT          NULL,
    status            VARCHAR(20)  NOT NULL CONSTRAINT df_case_links_status DEFAULT 'Active',
    linked_at         DATETIME2(0) NOT NULL CONSTRAINT df_case_links_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_case_links_order  CHECK (case_id_1 < case_id_2),
    CONSTRAINT chk_case_links_type   CHECK (link_type IN ('Same Gang', 'Same Pattern', 'Same Suspect', 'Same Weapon', 'IO Coordination', 'Related Offence')),
    CONSTRAINT chk_case_links_status CHECK (status IN ('Active', 'Confirmed', 'Disproved')),
    CONSTRAINT chk_case_links_note   CHECK (LEN(LTRIM(RTRIM(coordination_note))) > 0),
    CONSTRAINT uq_case_links_pair    UNIQUE (case_id_1, case_id_2, link_type),
    CONSTRAINT fk_case_links_c1      FOREIGN KEY (case_id_1) REFERENCES dbo.cases (case_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_links_c2      FOREIGN KEY (case_id_2) REFERENCES dbo.cases (case_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_links_by      FOREIGN KEY (linked_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_links_app     FOREIGN KEY (approved_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

-- 3. Case teams / JITs (for High or Critical priority cases; requires SHO + SP-level approval)
IF OBJECT_ID('dbo.case_teams', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.case_teams (
    team_member_id  INT IDENTITY(1,1) PRIMARY KEY,
    case_id         INT          NOT NULL,
    officer_id      INT          NOT NULL,
    team_role       VARCHAR(40)  NOT NULL,
    team_type       VARCHAR(20)  NOT NULL CONSTRAINT df_case_teams_type DEFAULT 'Specialized Team',
    sho_approved_by INT          NOT NULL,
    sp_approved_by  INT          NOT NULL,
    formed_at       DATETIME2(0) NOT NULL CONSTRAINT df_case_teams_formed DEFAULT SYSDATETIME(),
    ended_at        DATETIME2(0) NULL,
    is_current      BIT          NOT NULL CONSTRAINT df_case_teams_current DEFAULT 1,
    note            VARCHAR(300) NULL,
    CONSTRAINT chk_case_teams_type   CHECK (team_type IN ('Specialized Team', 'JIT')),
    CONSTRAINT chk_case_teams_role   CHECK (LEN(LTRIM(RTRIM(team_role))) > 0),
    CONSTRAINT chk_case_teams_diff   CHECK (sho_approved_by <> sp_approved_by),
    CONSTRAINT chk_case_teams_dates  CHECK (
      (is_current = 1 AND ended_at IS NULL)
      OR (is_current = 0 AND ended_at IS NOT NULL AND ended_at >= formed_at)),
    CONSTRAINT fk_case_teams_case    FOREIGN KEY (case_id) REFERENCES dbo.cases (case_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_teams_officer FOREIGN KEY (officer_id) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_teams_sho     FOREIGN KEY (sho_approved_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_teams_sp      FOREIGN KEY (sp_approved_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ux_case_teams_active_member' AND object_id = OBJECT_ID('dbo.case_teams'))
  CREATE UNIQUE INDEX ux_case_teams_active_member
    ON dbo.case_teams (case_id, officer_id) WHERE is_current = 1;
GO
