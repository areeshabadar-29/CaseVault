-- 32_pakistan_police_structure.sql  (Phase 10, Member B)
-- Idempotent schema extensions for the Pakistani (Punjab) district police hierarchy:
--   ranks (short_code, is_gazetted)
--   districts -> sub_divisions (circles, headed by SDPO) -> police_stations (headed by SHO)
--   officers.branch (Investigation vs Operations)
--   designations & officer_designations (separate from rank; full history with is_current, never deleted)
--   crime_categories severity metadata (for IO minimum rank enforcement)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Extend ranks with short_code and is_gazetted (DSP and above)
IF COL_LENGTH('dbo.ranks', 'short_code') IS NULL
  ALTER TABLE dbo.ranks ADD short_code VARCHAR(15) NULL;
GO
IF COL_LENGTH('dbo.ranks', 'is_gazetted') IS NULL
  ALTER TABLE dbo.ranks ADD is_gazetted BIT NOT NULL CONSTRAINT df_ranks_is_gazetted DEFAULT 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ux_ranks_short_code' AND object_id = OBJECT_ID('dbo.ranks'))
  CREATE UNIQUE INDEX ux_ranks_short_code ON dbo.ranks (short_code) WHERE short_code IS NOT NULL;
GO

-- 2. Districts (e.g. Lahore District, Punjab)
IF OBJECT_ID('dbo.districts', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.districts (
    district_id       INT IDENTITY(1,1) PRIMARY KEY,
    district_name     VARCHAR(100) NOT NULL,
    province          VARCHAR(50)  NOT NULL CONSTRAINT df_districts_province DEFAULT 'Punjab',
    headquarters_city VARCHAR(100) NOT NULL,
    cpo_officer_id    INT NULL,
    CONSTRAINT uq_districts_name UNIQUE (district_name),
    CONSTRAINT fk_districts_cpo FOREIGN KEY (cpo_officer_id)
      REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

-- 3. Sub-divisions / Circles (headed by an SDPO of rank DSP or above)
IF OBJECT_ID('dbo.sub_divisions', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.sub_divisions (
    sub_division_id   INT IDENTITY(1,1) PRIMARY KEY,
    district_id       INT NOT NULL,
    sub_division_name VARCHAR(100) NOT NULL,
    sdpo_officer_id   INT NULL,
    CONSTRAINT uq_sub_divisions_name UNIQUE (district_id, sub_division_name),
    CONSTRAINT fk_sub_divisions_district FOREIGN KEY (district_id)
      REFERENCES dbo.districts (district_id) ON DELETE NO ACTION,
    CONSTRAINT fk_sub_divisions_sdpo FOREIGN KEY (sdpo_officer_id)
      REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

-- 4. Link police_stations to sub_divisions and current SHO
IF COL_LENGTH('dbo.police_stations', 'sub_division_id') IS NULL
  ALTER TABLE dbo.police_stations ADD sub_division_id INT NULL
    CONSTRAINT fk_police_stations_sub_division REFERENCES dbo.sub_divisions (sub_division_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.police_stations', 'sho_officer_id') IS NULL
  ALTER TABLE dbo.police_stations ADD sho_officer_id INT NULL
    CONSTRAINT fk_police_stations_sho REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO

-- 5. Mark officers with a branch (each station has an Investigation branch and an Operations branch)
IF COL_LENGTH('dbo.officers', 'branch') IS NULL
  ALTER TABLE dbo.officers ADD branch VARCHAR(20) NOT NULL
    CONSTRAINT df_officers_branch DEFAULT 'Operations'
    CONSTRAINT chk_officers_branch CHECK (branch IN ('Investigation', 'Operations', 'Command', 'Administration'));
GO

-- 6. Master list of designations (post held, separate from rank)
IF OBJECT_ID('dbo.designations', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.designations (
    designation_id   INT IDENTITY(1,1) PRIMARY KEY,
    designation_name VARCHAR(60)  NOT NULL,
    short_code       VARCHAR(20)  NOT NULL,
    scope_level      VARCHAR(20)  NOT NULL,
    min_rank_level   TINYINT      NULL,
    description      VARCHAR(255) NULL,
    CONSTRAINT uq_designations_name UNIQUE (designation_name),
    CONSTRAINT uq_designations_code UNIQUE (short_code),
    CONSTRAINT chk_designations_scope CHECK (scope_level IN ('Station', 'Sub-Division', 'District', 'System'))
  );
END;
GO

-- 7. Officer designation history (kept with is_current; rows are never deleted)
IF OBJECT_ID('dbo.officer_designations', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.officer_designations (
    officer_designation_id INT IDENTITY(1,1) PRIMARY KEY,
    officer_id             INT  NOT NULL,
    designation_id         INT  NOT NULL,
    station_id             INT  NULL,
    sub_division_id        INT  NULL,
    district_id            INT  NULL,
    from_date              DATE NOT NULL CONSTRAINT df_officer_designations_from DEFAULT CAST(SYSDATETIME() AS DATE),
    to_date                DATE NULL,
    is_current             BIT  NOT NULL CONSTRAINT df_officer_designations_current DEFAULT 1,
    assigned_by            INT  NULL,
    note                   VARCHAR(300) NULL,
    CONSTRAINT chk_officer_designations_dates CHECK (
      (is_current = 1 AND to_date IS NULL)
      OR (is_current = 0 AND to_date IS NOT NULL AND to_date >= from_date)),
    CONSTRAINT fk_officer_designations_officer FOREIGN KEY (officer_id)
      REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_officer_designations_designation FOREIGN KEY (designation_id)
      REFERENCES dbo.designations (designation_id) ON DELETE NO ACTION,
    CONSTRAINT fk_officer_designations_station FOREIGN KEY (station_id)
      REFERENCES dbo.police_stations (station_id) ON DELETE NO ACTION,
    CONSTRAINT fk_officer_designations_sub_div FOREIGN KEY (sub_division_id)
      REFERENCES dbo.sub_divisions (sub_division_id) ON DELETE NO ACTION,
    CONSTRAINT fk_officer_designations_district FOREIGN KEY (district_id)
      REFERENCES dbo.districts (district_id) ON DELETE NO ACTION,
    CONSTRAINT fk_officer_designations_assigned_by FOREIGN KEY (assigned_by)
      REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ux_officer_designations_one_current' AND object_id = OBJECT_ID('dbo.officer_designations'))
  CREATE UNIQUE INDEX ux_officer_designations_one_current
    ON dbo.officer_designations (officer_id) WHERE is_current = 1;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_officer_designations_lookup' AND object_id = OBJECT_ID('dbo.officer_designations'))
  CREATE INDEX ix_officer_designations_lookup
    ON dbo.officer_designations (designation_id, is_current, station_id, sub_division_id, district_id);
GO

-- 8. Crime category seriousness metadata (controls IO rank requirement & default case priority)
IF COL_LENGTH('dbo.crime_categories', 'is_serious') IS NULL
  ALTER TABLE dbo.crime_categories ADD is_serious BIT NOT NULL CONSTRAINT df_crime_categories_serious DEFAULT 0;
GO
IF COL_LENGTH('dbo.crime_categories', 'min_io_rank_level') IS NULL
  ALTER TABLE dbo.crime_categories ADD min_io_rank_level TINYINT NOT NULL CONSTRAINT df_crime_categories_min_io DEFAULT 3;
GO
