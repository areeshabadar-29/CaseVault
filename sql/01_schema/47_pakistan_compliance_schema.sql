-- 47_pakistan_compliance_schema.sql (Final Pakistan Police & Criminal Justice Compliance Schema)
-- Idempotent T-SQL schema migration adding:
--   1. Distinct ASP & DSP ranks (drops uq_ranks_level so ASP and DSP share rank_level 6 / BPS-17) + ranks.cadre
--   2. Capital City / RPO metadata & representative station count on districts; police_posts (Chaukis); additional charge flag
--   3. Public Prosecutor workflow (Punjab Criminal Prosecution Service Act, 2006 s.9 & s.10):
--        prosecutors, prosecution_reviews, and final_reports prosecution / court-filing / stage columns
--   4. CrPC Second Schedule legal_sections metadata (is_compoundable, schedule_note) + FIR delay acknowledgement
--   5. Custody, Arrest, Remand & Bail compliance (CrPC s.61 & s.167):
--        lock-up register, delay exception, prison/jail warrant, release type, remand court_order_no/order_date/remand_type,
--        bail court_order_no/surety_amount/judge_name/bail_bond_verified_at
--   6. Police Order 2002 Art. 18A Capital City Lahore Transfer Standing Boards:
--        transfer_standing_boards + board recommendation, escalation link, due date, and rank floor on investigation_transfers
--   7. Separation of individual suspect status (suspect_details: custody_state, bail_state, judicial_outcome) from case status
--   8. Judicial case disposition fields on cases (court_case_no, judicial_court_id, judgment_date, judgment_summary)
--   9. CrPC s.161 vs s.164 authority separation on statements (recorded_by_authority, magistrate_order_ref, logged_by_officer_id)
SET QUOTED_IDENTIFIER ON;
GO

-- =====================================================================
-- 1. RANKS: allow distinct ASP & DSP at rank_level 6 (BPS-17) + cadre
-- =====================================================================
IF EXISTS (SELECT 1 FROM sys.key_constraints WHERE name = 'uq_ranks_level' AND parent_object_id = OBJECT_ID('dbo.ranks'))
  ALTER TABLE dbo.ranks DROP CONSTRAINT uq_ranks_level;
GO
IF COL_LENGTH('dbo.ranks', 'cadre') IS NULL
  ALTER TABLE dbo.ranks ADD cadre VARCHAR(50) NULL;
GO

-- Allow 'Prosecution' branch for Public Prosecution Department staff linked to user_accounts
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_officers_branch' AND parent_object_id = OBJECT_ID('dbo.officers'))
BEGIN
  ALTER TABLE dbo.officers DROP CONSTRAINT chk_officers_branch;
  ALTER TABLE dbo.officers ADD CONSTRAINT chk_officers_branch
    CHECK (branch IN ('Investigation', 'Operations', 'Command', 'Administration', 'Prosecution'));
END;
GO

-- =====================================================================
-- 2. HIERARCHY: districts metadata, additional charge, police_posts (Chaukis)
-- =====================================================================
IF COL_LENGTH('dbo.districts', 'is_capital_city') IS NULL
  ALTER TABLE dbo.districts ADD is_capital_city BIT NOT NULL CONSTRAINT df_districts_capital DEFAULT 0;
GO
IF COL_LENGTH('dbo.districts', 'regional_office_name') IS NULL
  ALTER TABLE dbo.districts ADD regional_office_name VARCHAR(150) NULL;
GO
IF COL_LENGTH('dbo.districts', 'total_stations_in_district') IS NULL
  ALTER TABLE dbo.districts ADD total_stations_in_district INT NULL;
GO

IF COL_LENGTH('dbo.officer_designations', 'is_additional_charge') IS NULL
  ALTER TABLE dbo.officer_designations ADD is_additional_charge BIT NOT NULL CONSTRAINT df_od_addl_charge DEFAULT 0;
GO

IF OBJECT_ID('dbo.police_posts', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.police_posts (
    post_id             INT IDENTITY(1,1) PRIMARY KEY,
    station_id          INT           NOT NULL,
    post_name           VARCHAR(120)  NOT NULL,
    incharge_officer_id INT           NULL,
    address             VARCHAR(255)  NOT NULL,
    latitude            DECIMAL(9,6)  NULL,
    longitude           DECIMAL(9,6)  NULL,
    is_active           BIT           NOT NULL CONSTRAINT df_police_posts_active DEFAULT 1,
    CONSTRAINT uq_police_posts_name UNIQUE (station_id, post_name),
    CONSTRAINT fk_police_posts_station  FOREIGN KEY (station_id)          REFERENCES dbo.police_stations (station_id) ON DELETE NO ACTION,
    CONSTRAINT fk_police_posts_incharge FOREIGN KEY (incharge_officer_id) REFERENCES dbo.officers (officer_id)       ON DELETE NO ACTION
  );
END;
GO

-- =====================================================================
-- 3. PUBLIC PROSECUTOR WORKFLOW (PCPSA 2006 s.9 & s.10)
-- =====================================================================
IF OBJECT_ID('dbo.prosecutors', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.prosecutors (
    prosecutor_id   INT IDENTITY(1,1) PRIMARY KEY,
    officer_id      INT           NULL,
    full_name       VARCHAR(120)  NOT NULL,
    prosecutor_rank VARCHAR(60)   NOT NULL,
    office_name     VARCHAR(150)  NOT NULL,
    district_id     INT           NOT NULL,
    division_id     INT           NULL,
    court_id        INT           NULL,
    bar_license_no  VARCHAR(50)   NULL,
    is_active       BIT           NOT NULL CONSTRAINT df_prosecutors_active DEFAULT 1,
    created_at      DATETIME2(0)  NOT NULL CONSTRAINT df_prosecutors_created DEFAULT SYSDATETIME(),
    CONSTRAINT chk_prosecutors_rank CHECK (
      prosecutor_rank IN ('ADPP', 'DDPP', 'DPP', 'Additional Prosecutor General', 'Prosecutor General')
    ),
    CONSTRAINT fk_prosecutors_officer  FOREIGN KEY (officer_id)  REFERENCES dbo.officers (officer_id)          ON DELETE NO ACTION,
    CONSTRAINT fk_prosecutors_district FOREIGN KEY (district_id) REFERENCES dbo.districts (district_id)        ON DELETE NO ACTION,
    CONSTRAINT fk_prosecutors_division FOREIGN KEY (division_id) REFERENCES dbo.police_divisions (division_id) ON DELETE NO ACTION,
    CONSTRAINT fk_prosecutors_court    FOREIGN KEY (court_id)    REFERENCES dbo.courts (court_id)              ON DELETE NO ACTION
  );
END;
GO

IF OBJECT_ID('dbo.prosecution_reviews', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.prosecution_reviews (
    review_id              INT IDENTITY(1,1) PRIMARY KEY,
    report_id              INT            NOT NULL,
    case_id                INT            NOT NULL,
    cycle_no               INT            NOT NULL CONSTRAINT df_pros_rev_cycle DEFAULT 1,
    prosecutor_id          INT            NOT NULL,
    submitted_by           INT            NOT NULL,
    submitted_at           DATETIME2(0)   NOT NULL CONSTRAINT df_pros_rev_sub_at DEFAULT SYSDATETIME(),
    scrutiny_due_at        AS DATEADD(DAY, 3, submitted_at) PERSISTED,
    status                 VARCHAR(30)    NOT NULL CONSTRAINT df_pros_rev_status DEFAULT 'Under Scrutiny',
    reviewed_at            DATETIME2(0)   NULL,
    deficiencies_note      VARCHAR(1000)  NULL,
    correction_note        VARCHAR(1000)  NULL,
    review_remarks         VARCHAR(1000)  NULL,
    court_id               INT            NULL,
    court_filing_no        VARCHAR(60)    NULL,
    filed_in_court_at      DATETIME2(0)   NULL,
    filed_by_prosecutor_id INT            NULL,
    CONSTRAINT uq_pros_rev_report_cycle UNIQUE (report_id, cycle_no),
    CONSTRAINT chk_pros_rev_cycle  CHECK (cycle_no >= 1),
    CONSTRAINT chk_pros_rev_status CHECK (
      status IN ('Under Scrutiny', 'Returned for Correction', 'Accepted for Filing', 'Filed in Court')
    ),
    CONSTRAINT chk_pros_rev_defects CHECK (
      status <> 'Returned for Correction'
      OR (deficiencies_note IS NOT NULL AND LEN(LTRIM(RTRIM(deficiencies_note))) >= 5 AND reviewed_at IS NOT NULL)
    ),
    CONSTRAINT chk_pros_rev_filed CHECK (
      status <> 'Filed in Court'
      OR (filed_in_court_at IS NOT NULL AND court_id IS NOT NULL AND court_filing_no IS NOT NULL AND LEN(LTRIM(RTRIM(court_filing_no))) > 0)
    ),
    CONSTRAINT fk_pros_rev_report    FOREIGN KEY (report_id)              REFERENCES dbo.final_reports (report_id) ON DELETE NO ACTION,
    CONSTRAINT fk_pros_rev_case      FOREIGN KEY (case_id)                REFERENCES dbo.cases (case_id)           ON DELETE NO ACTION,
    CONSTRAINT fk_pros_rev_pros      FOREIGN KEY (prosecutor_id)          REFERENCES dbo.prosecutors (prosecutor_id) ON DELETE NO ACTION,
    CONSTRAINT fk_pros_rev_sub_by    FOREIGN KEY (submitted_by)           REFERENCES dbo.officers (officer_id)     ON DELETE NO ACTION,
    CONSTRAINT fk_pros_rev_court     FOREIGN KEY (court_id)               REFERENCES dbo.courts (court_id)         ON DELETE NO ACTION,
    CONSTRAINT fk_pros_rev_filed_by  FOREIGN KEY (filed_by_prosecutor_id) REFERENCES dbo.prosecutors (prosecutor_id) ON DELETE NO ACTION
  );
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ux_pros_rev_one_open' AND object_id = OBJECT_ID('dbo.prosecution_reviews'))
  CREATE UNIQUE INDEX ux_pros_rev_one_open
    ON dbo.prosecution_reviews (report_id)
    WHERE status = 'Under Scrutiny';
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_pros_rev_case' AND object_id = OBJECT_ID('dbo.prosecution_reviews'))
  CREATE INDEX ix_pros_rev_case ON dbo.prosecution_reviews (case_id, cycle_no);
GO

-- Extend final_reports for Interim/Complete/Supplementary stages, prosecution scrutiny & actual court filing
IF COL_LENGTH('dbo.final_reports', 'report_stage') IS NULL
  ALTER TABLE dbo.final_reports ADD report_stage VARCHAR(20) NOT NULL
    CONSTRAINT df_final_reports_stage DEFAULT 'Complete'
    CONSTRAINT chk_final_reports_stage CHECK (report_stage IN ('Complete', 'Interim', 'Supplementary'));
GO
IF COL_LENGTH('dbo.final_reports', 'prosecutor_id') IS NULL
  ALTER TABLE dbo.final_reports ADD prosecutor_id INT NULL
    CONSTRAINT fk_final_reports_prosecutor FOREIGN KEY REFERENCES dbo.prosecutors (prosecutor_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.final_reports', 'submitted_to_prosecution_at') IS NULL
  ALTER TABLE dbo.final_reports ADD submitted_to_prosecution_at DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.final_reports', 'prosecution_status') IS NULL
  ALTER TABLE dbo.final_reports ADD prosecution_status VARCHAR(30) NOT NULL
    CONSTRAINT df_final_reports_pros_status DEFAULT 'Not Submitted'
    CONSTRAINT chk_final_reports_pros_status CHECK (
      prosecution_status IN ('Not Submitted', 'Under Scrutiny', 'Returned for Correction', 'Accepted for Filing', 'Filed in Court')
    );
GO
IF COL_LENGTH('dbo.final_reports', 'prosecution_reviewed_at') IS NULL
  ALTER TABLE dbo.final_reports ADD prosecution_reviewed_at DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.final_reports', 'court_submitted_at') IS NULL
  ALTER TABLE dbo.final_reports ADD court_submitted_at DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.final_reports', 'court_filing_no') IS NULL
  ALTER TABLE dbo.final_reports ADD court_filing_no VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.final_reports', 'judicial_order_no') IS NULL
  ALTER TABLE dbo.final_reports ADD judicial_order_no VARCHAR(80) NULL;
GO

-- =====================================================================
-- 4. CrPC SECOND SCHEDULE METADATA ON legal_sections & FIR DELAY AUDIT
-- =====================================================================
IF COL_LENGTH('dbo.legal_sections', 'is_compoundable') IS NULL
  ALTER TABLE dbo.legal_sections ADD is_compoundable BIT NOT NULL CONSTRAINT df_ls_compoundable DEFAULT 0;
GO
IF COL_LENGTH('dbo.legal_sections', 'schedule_note') IS NULL
  ALTER TABLE dbo.legal_sections ADD schedule_note VARCHAR(300) NULL;
GO
IF COL_LENGTH('dbo.firs', 'delay_acknowledged_by') IS NULL
  ALTER TABLE dbo.firs ADD delay_acknowledged_by INT NULL
    CONSTRAINT fk_firs_delay_ack FOREIGN KEY REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.firs', 'delay_acknowledged_at') IS NULL
  ALTER TABLE dbo.firs ADD delay_acknowledged_at DATETIME2(0) NULL;
GO

-- =====================================================================
-- 5. CUSTODY, REMAND & BAIL COMPLIANCE (CrPC s.61, s.167, s.496-498)
-- =====================================================================
IF COL_LENGTH('dbo.custody_records', 'lockup_register_no') IS NULL
  ALTER TABLE dbo.custody_records ADD lockup_register_no VARCHAR(40) NULL;
GO
IF COL_LENGTH('dbo.custody_records', 'delay_exception_reason') IS NULL
  ALTER TABLE dbo.custody_records ADD delay_exception_reason VARCHAR(400) NULL;
GO
IF COL_LENGTH('dbo.custody_records', 'judicial_prison_name') IS NULL
  ALTER TABLE dbo.custody_records ADD judicial_prison_name VARCHAR(150) NULL;
GO
IF COL_LENGTH('dbo.custody_records', 'jail_warrant_no') IS NULL
  ALTER TABLE dbo.custody_records ADD jail_warrant_no VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.custody_records', 'release_type') IS NULL
  ALTER TABLE dbo.custody_records ADD release_type VARCHAR(40) NULL
    CONSTRAINT chk_custody_release_type CHECK (
      release_type IS NULL OR release_type IN (
        'Personal Bond s.169', 'Court Bail', 'Discharge by Magistrate', 'Judicial Custody Transfer', 'Other Lawful Release'
      )
    );
GO

IF COL_LENGTH('dbo.custody_remands', 'court_order_no') IS NULL
  ALTER TABLE dbo.custody_remands ADD court_order_no VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.custody_remands', 'order_date') IS NULL
  ALTER TABLE dbo.custody_remands ADD order_date DATE NULL;
GO
IF COL_LENGTH('dbo.custody_remands', 'remand_type') IS NULL
  ALTER TABLE dbo.custody_remands ADD remand_type VARCHAR(25) NOT NULL
    CONSTRAINT df_remands_type DEFAULT 'Physical Remand'
    CONSTRAINT chk_remands_type CHECK (remand_type IN ('Physical Remand', 'Judicial Remand'));
GO

IF COL_LENGTH('dbo.bail_records', 'court_order_no') IS NULL
  ALTER TABLE dbo.bail_records ADD court_order_no VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.bail_records', 'surety_amount') IS NULL
  ALTER TABLE dbo.bail_records ADD surety_amount DECIMAL(14,2) NULL
    CONSTRAINT chk_bail_surety_nonneg CHECK (surety_amount IS NULL OR surety_amount >= 0);
GO
IF COL_LENGTH('dbo.bail_records', 'judge_name') IS NULL
  ALTER TABLE dbo.bail_records ADD judge_name VARCHAR(120) NULL;
GO
IF COL_LENGTH('dbo.bail_records', 'bail_bond_verified_at') IS NULL
  ALTER TABLE dbo.bail_records ADD bail_bond_verified_at DATETIME2(0) NULL;
GO

-- =====================================================================
-- 6. ARTICLE 18A STANDING BOARDS (Police Order 2002, Punjab Amendment)
-- =====================================================================
IF OBJECT_ID('dbo.transfer_standing_boards', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.transfer_standing_boards (
    board_id                  INT IDENTITY(1,1) PRIMARY KEY,
    board_tier                TINYINT      NOT NULL,
    board_name                VARCHAR(120) NOT NULL,
    district_id               INT          NOT NULL,
    chairperson_officer_id    INT          NOT NULL,
    member_1_officer_id       INT          NOT NULL,
    member_2_officer_id       INT          NOT NULL,
    competent_authority_role  VARCHAR(30)  NOT NULL,
    competent_authority_title VARCHAR(140) NOT NULL,
    statutory_days            TINYINT      NOT NULL,
    legal_reference           VARCHAR(200) NOT NULL,
    is_active                 BIT          NOT NULL CONSTRAINT df_tsb_active DEFAULT 1,
    CONSTRAINT uq_tsb_district_tier UNIQUE (district_id, board_tier),
    CONSTRAINT chk_tsb_tier CHECK (board_tier IN (1, 2, 3)),
    CONSTRAINT chk_tsb_days CHECK (statutory_days BETWEEN 1 AND 60),
    CONSTRAINT chk_tsb_distinct_members CHECK (
      chairperson_officer_id <> member_1_officer_id
      AND chairperson_officer_id <> member_2_officer_id
      AND member_1_officer_id <> member_2_officer_id
    ),
    CONSTRAINT fk_tsb_district FOREIGN KEY (district_id)            REFERENCES dbo.districts (district_id) ON DELETE NO ACTION,
    CONSTRAINT fk_tsb_chair    FOREIGN KEY (chairperson_officer_id) REFERENCES dbo.officers (officer_id)   ON DELETE NO ACTION,
    CONSTRAINT fk_tsb_m1       FOREIGN KEY (member_1_officer_id)    REFERENCES dbo.officers (officer_id)   ON DELETE NO ACTION,
    CONSTRAINT fk_tsb_m2       FOREIGN KEY (member_2_officer_id)    REFERENCES dbo.officers (officer_id)   ON DELETE NO ACTION
  );
END;
GO

-- Widen board_level constraint on investigation_transfers to allow Capital City Lahore Standing Board names
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_inv_transfers_board' AND parent_object_id = OBJECT_ID('dbo.investigation_transfers'))
BEGIN
  ALTER TABLE dbo.investigation_transfers DROP CONSTRAINT chk_inv_transfers_board;
  ALTER TABLE dbo.investigation_transfers ADD CONSTRAINT chk_inv_transfers_board CHECK (
    board_level IN (
      'District Standing Board', 'Regional Standing Board', 'Standing Review Board',
      'SP Investigation', 'DIG Investigation', 'IGP'
    )
  );
END;
GO

IF COL_LENGTH('dbo.investigation_transfers', 'board_id') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD board_id INT NULL
    CONSTRAINT fk_inv_transfers_board FOREIGN KEY REFERENCES dbo.transfer_standing_boards (board_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'previous_transfer_id') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD previous_transfer_id INT NULL
    CONSTRAINT fk_inv_transfers_prev FOREIGN KEY REFERENCES dbo.investigation_transfers (transfer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'due_by_date') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD due_by_date DATE NULL;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'board_recommendation') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD board_recommendation VARCHAR(25) NULL
    CONSTRAINT chk_inv_transfers_rec CHECK (
      board_recommendation IS NULL OR board_recommendation IN ('Recommend Approve', 'Recommend Reject')
    );
GO
IF COL_LENGTH('dbo.investigation_transfers', 'board_recommendation_note') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD board_recommendation_note VARCHAR(500) NULL;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'board_recommended_by') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD board_recommended_by INT NULL
    CONSTRAINT fk_inv_transfers_rec_by FOREIGN KEY REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'board_recommended_at') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD board_recommended_at DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'competent_authority_role') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD competent_authority_role VARCHAR(30) NULL;
GO
IF COL_LENGTH('dbo.investigation_transfers', 'previous_io_rank_level') IS NULL
  ALTER TABLE dbo.investigation_transfers ADD previous_io_rank_level TINYINT NULL;
GO

-- =====================================================================
-- 7. SEPARATE INDIVIDUAL SUSPECT STATUS FROM CASE STATUS
-- =====================================================================
IF COL_LENGTH('dbo.suspect_details', 'custody_state') IS NULL
  ALTER TABLE dbo.suspect_details ADD custody_state VARCHAR(30) NOT NULL
    CONSTRAINT df_suspect_custody_state DEFAULT 'Not Arrested'
    CONSTRAINT chk_suspect_custody_state CHECK (
      custody_state IN ('Not Arrested', 'Police Custody', 'Judicial Custody', 'Released', 'Absconding / PO')
    );
GO
IF COL_LENGTH('dbo.suspect_details', 'bail_state') IS NULL
  ALTER TABLE dbo.suspect_details ADD bail_state VARCHAR(25) NOT NULL
    CONSTRAINT df_suspect_bail_state DEFAULT 'None'
    CONSTRAINT chk_suspect_bail_state CHECK (
      bail_state IN ('None', 'Pending', 'Pre-arrest Granted', 'Post-arrest Granted', 'Rejected')
    );
GO
IF COL_LENGTH('dbo.suspect_details', 'judicial_outcome') IS NULL
  ALTER TABLE dbo.suspect_details ADD judicial_outcome VARCHAR(35) NULL
    CONSTRAINT chk_suspect_judicial_outcome CHECK (
      judicial_outcome IS NULL OR judicial_outcome IN (
        'Pending Trial', 'Discharged', 'Acquitted', 'Convicted', 'Compounded', 'Proceedings Dropped'
      )
    );
GO
IF COL_LENGTH('dbo.suspect_details', 'judicial_order_no') IS NULL
  ALTER TABLE dbo.suspect_details ADD judicial_order_no VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.suspect_details', 'judicial_decided_on') IS NULL
  ALTER TABLE dbo.suspect_details ADD judicial_decided_on DATE NULL;
GO

-- =====================================================================
-- 8. JUDICIAL CASE DISPOSITION FIELDS ON cases
-- =====================================================================
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.cases') AND name = 'closure_outcome' AND max_length < 45)
  ALTER TABLE dbo.cases ALTER COLUMN closure_outcome VARCHAR(45) NULL;
GO
IF COL_LENGTH('dbo.cases', 'court_case_no') IS NULL
  ALTER TABLE dbo.cases ADD court_case_no VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.cases', 'judicial_court_id') IS NULL
  ALTER TABLE dbo.cases ADD judicial_court_id INT NULL
    CONSTRAINT fk_cases_judicial_court FOREIGN KEY REFERENCES dbo.courts (court_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.cases', 'judgment_date') IS NULL
  ALTER TABLE dbo.cases ADD judgment_date DATE NULL;
GO
IF COL_LENGTH('dbo.cases', 'judgment_summary') IS NULL
  ALTER TABLE dbo.cases ADD judgment_summary VARCHAR(1000) NULL;
GO

-- =====================================================================
-- 9. CrPC s.161 vs s.164 AUTHORITY SEPARATION ON statements
-- =====================================================================
IF COL_LENGTH('dbo.statements', 'recorded_by_authority') IS NULL
  ALTER TABLE dbo.statements ADD recorded_by_authority VARCHAR(40) NOT NULL
    CONSTRAINT df_statements_rec_auth DEFAULT 'Police IO (CrPC s.161)'
    CONSTRAINT chk_statements_rec_auth CHECK (
      recorded_by_authority IN ('Police IO (CrPC s.161)', 'Judicial Magistrate (CrPC s.164)')
    );
GO
IF COL_LENGTH('dbo.statements', 'magistrate_order_ref') IS NULL
  ALTER TABLE dbo.statements ADD magistrate_order_ref VARCHAR(80) NULL;
GO
IF COL_LENGTH('dbo.statements', 'logged_by_officer_id') IS NULL
  ALTER TABLE dbo.statements ADD logged_by_officer_id INT NULL
    CONSTRAINT fk_statements_logged_by FOREIGN KEY REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
