-- 35_roles_permissions_matrix.sql  (Phase 11, Member B)
-- Data-driven RBAC permission matrix (Punjab Police Rules 1934, ch. 22):
--   - Allows one officer to hold multiple distinct current designations
--   - Adds permissions and designation_permissions tables
--   - Adds station operational tables: beat_reports, case_property_records, duty_handover_notes
--   - Extends incidents (urgent flag), firs (Moharrir register book entry), custody_records (Magistrate production),
--     and final_reports (SP approval after SDPO review)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Allow an officer to hold multiple distinct current positions (e.g. Front Desk + Station Clerk)
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ux_officer_designations_one_current' AND object_id = OBJECT_ID('dbo.officer_designations'))
  DROP INDEX ux_officer_designations_one_current ON dbo.officer_designations;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ux_officer_designations_one_current_per_post' AND object_id = OBJECT_ID('dbo.officer_designations'))
  CREATE UNIQUE INDEX ux_officer_designations_one_current_per_post
    ON dbo.officer_designations (officer_id, designation_id) WHERE is_current = 1;
GO

-- Optional beat area for Beat Officers
IF COL_LENGTH('dbo.officer_designations', 'area_id') IS NULL
  ALTER TABLE dbo.officer_designations ADD area_id INT NULL
    CONSTRAINT fk_officer_designations_area REFERENCES dbo.areas (area_id) ON DELETE NO ACTION;
GO

-- 2. Master permissions table
IF OBJECT_ID('dbo.permissions', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.permissions (
    permission_id INT IDENTITY(1,1) PRIMARY KEY,
    code          VARCHAR(60)  NOT NULL,
    description   VARCHAR(255) NOT NULL,
    CONSTRAINT uq_permissions_code UNIQUE (code)
  );
END;
GO

-- 3. Designation-to-permission mapping (single source of truth for DB, API, and UI)
IF OBJECT_ID('dbo.designation_permissions', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.designation_permissions (
    designation_id INT NOT NULL,
    permission_id  INT NOT NULL,
    CONSTRAINT pk_designation_permissions PRIMARY KEY (designation_id, permission_id),
    CONSTRAINT fk_desig_perms_desig FOREIGN KEY (designation_id)
      REFERENCES dbo.designations (designation_id) ON DELETE NO ACTION,
    CONSTRAINT fk_desig_perms_perm FOREIGN KEY (permission_id)
      REFERENCES dbo.permissions (permission_id) ON DELETE NO ACTION
  );
END;
GO

-- 4. Beat Officer field reports
IF OBJECT_ID('dbo.beat_reports', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.beat_reports (
    report_id      INT IDENTITY(1,1) PRIMARY KEY,
    area_id        INT          NOT NULL,
    station_id     INT          NOT NULL,
    officer_id     INT          NOT NULL,
    report_date    DATE         NOT NULL CONSTRAINT df_beat_reports_date DEFAULT CAST(SYSDATETIME() AS DATE),
    patrol_summary VARCHAR(1000) NOT NULL,
    risk_level     VARCHAR(15)  NOT NULL CONSTRAINT df_beat_reports_risk DEFAULT 'Low',
    created_at     DATETIME2(0) NOT NULL CONSTRAINT df_beat_reports_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_beat_reports_risk CHECK (risk_level IN ('Low', 'Medium', 'High')),
    CONSTRAINT chk_beat_reports_text CHECK (LEN(LTRIM(RTRIM(patrol_summary))) > 0),
    CONSTRAINT fk_beat_reports_area    FOREIGN KEY (area_id)    REFERENCES dbo.areas (area_id) ON DELETE NO ACTION,
    CONSTRAINT fk_beat_reports_station FOREIGN KEY (station_id) REFERENCES dbo.police_stations (station_id) ON DELETE NO ACTION,
    CONSTRAINT fk_beat_reports_officer FOREIGN KEY (officer_id) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

-- 5. Station Clerk / Moharrir police & case property register (Register No. XIX)
IF OBJECT_ID('dbo.case_property_records', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.case_property_records (
    property_id      INT IDENTITY(1,1) PRIMARY KEY,
    station_id       INT          NOT NULL,
    case_id          INT          NULL,
    item_description VARCHAR(400) NOT NULL,
    quantity         INT          NOT NULL CONSTRAINT df_case_prop_qty DEFAULT 1,
    property_type    VARCHAR(30)  NOT NULL CONSTRAINT df_case_prop_type DEFAULT 'Case Property',
    malkhana_no      VARCHAR(40)  NOT NULL,
    recorded_by      INT          NOT NULL,
    recorded_at      DATETIME2(0) NOT NULL CONSTRAINT df_case_prop_at DEFAULT SYSDATETIME(),
    status           VARCHAR(30)  NOT NULL CONSTRAINT df_case_prop_status DEFAULT 'In Malkhana',
    CONSTRAINT chk_case_prop_qty    CHECK (quantity > 0),
    CONSTRAINT chk_case_prop_type   CHECK (property_type IN ('Case Property', 'Stolen Recovered', 'Police Store', 'Unclaimed')),
    CONSTRAINT chk_case_prop_status CHECK (status IN ('In Malkhana', 'Produced in Court', 'Returned', 'Disposed')),
    CONSTRAINT chk_case_prop_desc   CHECK (LEN(LTRIM(RTRIM(item_description))) > 0),
    CONSTRAINT fk_case_prop_station FOREIGN KEY (station_id)  REFERENCES dbo.police_stations (station_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_prop_case    FOREIGN KEY (case_id)     REFERENCES dbo.cases (case_id) ON DELETE NO ACTION,
    CONSTRAINT fk_case_prop_officer FOREIGN KEY (recorded_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

-- 6. Duty Officer shift handover notes
IF OBJECT_ID('dbo.duty_handover_notes', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.duty_handover_notes (
    handover_id INT IDENTITY(1,1) PRIMARY KEY,
    station_id  INT          NOT NULL,
    shift_name  VARCHAR(20)  NOT NULL,
    officer_id  INT          NOT NULL,
    note        VARCHAR(1000) NOT NULL,
    created_at  DATETIME2(0) NOT NULL CONSTRAINT df_duty_handover_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_duty_handover_shift CHECK (shift_name IN ('Morning', 'Evening', 'Night')),
    CONSTRAINT chk_duty_handover_note  CHECK (LEN(LTRIM(RTRIM(note))) > 0),
    CONSTRAINT fk_duty_handover_station FOREIGN KEY (station_id) REFERENCES dbo.police_stations (station_id) ON DELETE NO ACTION,
    CONSTRAINT fk_duty_handover_officer FOREIGN KEY (officer_id) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

-- 7. Extend incidents for Duty Officer urgent flagging
IF COL_LENGTH('dbo.incidents', 'is_urgent') IS NULL
  ALTER TABLE dbo.incidents ADD is_urgent BIT NOT NULL CONSTRAINT df_incidents_urgent DEFAULT 0;
GO
IF COL_LENGTH('dbo.incidents', 'urgent_marked_by') IS NULL
  ALTER TABLE dbo.incidents ADD urgent_marked_by INT NULL
    CONSTRAINT fk_incidents_urgent_by REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.incidents', 'urgent_note') IS NULL
  ALTER TABLE dbo.incidents ADD urgent_note VARCHAR(300) NULL;
GO
IF COL_LENGTH('dbo.incidents', 'urgent_marked_at') IS NULL
  ALTER TABLE dbo.incidents ADD urgent_marked_at DATETIME2(0) NULL;
GO

-- 8. Extend firs for Moharrir FIR register book entry after SHO approval
IF COL_LENGTH('dbo.firs', 'register_recorded_by') IS NULL
  ALTER TABLE dbo.firs ADD register_recorded_by INT NULL
    CONSTRAINT fk_firs_reg_by REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.firs', 'register_recorded_at') IS NULL
  ALTER TABLE dbo.firs ADD register_recorded_at DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.firs', 'register_book_no') IS NULL
  ALTER TABLE dbo.firs ADD register_book_no VARCHAR(30) NULL;
GO

-- 9. Extend custody_records for Custody Duty Officer Magistrate production recording
IF COL_LENGTH('dbo.custody_records', 'produced_before_magistrate_at') IS NULL
  ALTER TABLE dbo.custody_records ADD produced_before_magistrate_at DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.custody_records', 'produced_by') IS NULL
  ALTER TABLE dbo.custody_records ADD produced_by INT NULL
    CONSTRAINT fk_custody_prod_by REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.custody_records', 'production_court_id') IS NULL
  ALTER TABLE dbo.custody_records ADD production_court_id INT NULL
    CONSTRAINT fk_custody_prod_court REFERENCES dbo.courts (court_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.custody_records', 'production_note') IS NULL
  ALTER TABLE dbo.custody_records ADD production_note VARCHAR(300) NULL;
GO

-- 10. Extend final_reports for SP approval after SDPO review
IF COL_LENGTH('dbo.final_reports', 'approved_by') IS NULL
  ALTER TABLE dbo.final_reports ADD approved_by INT NULL
    CONSTRAINT fk_final_reports_approved_by REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.final_reports', 'approved_at') IS NULL
  ALTER TABLE dbo.final_reports ADD approved_at DATETIME2(0) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_final_reports_approved' AND parent_object_id = OBJECT_ID('dbo.final_reports'))
  ALTER TABLE dbo.final_reports ADD CONSTRAINT chk_final_reports_approved CHECK (
    (approved_by IS NULL AND approved_at IS NULL)
    OR (approved_by IS NOT NULL AND approved_at IS NOT NULL AND approved_by <> prepared_by AND checked_at IS NOT NULL AND approved_at >= checked_at));
GO
