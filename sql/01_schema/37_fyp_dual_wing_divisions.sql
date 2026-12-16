-- 37_fyp_dual_wing_divisions.sql (FYP Phase 1 — Police Order 2002 Dual-Wing & 6-Division Lahore Hierarchy)
-- Extends CaseVault's territorial & command schema idempotently without breaking any existing tables/IDs:
--   Province (IGP Punjab / CPO)
--     -> District (CCPO Lahore, 1,772 km^2; DIG Operations & DIG Investigation)
--       -> 6 Real Lahore Police Divisions (SP Operations & SP Investigation, area_sq_km, population_est)
--         -> SDPO Circles / Sub-Divisions (DSP/ASP Operations & DSP Investigation, SDPO Circle Office address)
--           -> Police Stations / Thanas (SHO Operations & In-Charge Investigation, area_sq_km, GPS lat/lng)
--   Also adds wing & office_location on officers, and typical_office / equivalent_title on ranks.
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Enrich ranks with typical workplace & equivalent title (e.g., ASP CSS/PSP BPS-17 alongside DSP)
IF COL_LENGTH('dbo.ranks', 'equivalent_title') IS NULL
  ALTER TABLE dbo.ranks ADD equivalent_title VARCHAR(60) NULL;
GO
IF COL_LENGTH('dbo.ranks', 'typical_office') IS NULL
  ALTER TABLE dbo.ranks ADD typical_office VARCHAR(100) NULL;
GO

-- 2. Provinces (top provincial oversight tier: CPO Punjab headed by IGP / PPO)
IF OBJECT_ID('dbo.provinces', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.provinces (
    province_id    INT IDENTITY(1,1) PRIMARY KEY,
    province_name  VARCHAR(60)  NOT NULL UNIQUE,
    capital_city   VARCHAR(80)  NOT NULL,
    cpo_address    VARCHAR(255) NOT NULL,
    igp_officer_id INT NULL REFERENCES dbo.officers(officer_id)
  );
END;
GO

-- 3. Extend districts with province link, area_sq_km, population_est, HQ address, DIG Ops & DIG Inv
IF COL_LENGTH('dbo.districts', 'province_id') IS NULL
  ALTER TABLE dbo.districts ADD province_id INT NULL
    CONSTRAINT fk_districts_province REFERENCES dbo.provinces(province_id);
GO
IF COL_LENGTH('dbo.districts', 'area_sq_km') IS NULL
  ALTER TABLE dbo.districts ADD area_sq_km DECIMAL(8,2) NULL;
GO
IF COL_LENGTH('dbo.districts', 'population_est') IS NULL
  ALTER TABLE dbo.districts ADD population_est INT NULL;
GO
IF COL_LENGTH('dbo.districts', 'hq_address') IS NULL
  ALTER TABLE dbo.districts ADD hq_address VARCHAR(255) NULL;
GO
IF COL_LENGTH('dbo.districts', 'dig_ops_officer_id') IS NULL
  ALTER TABLE dbo.districts ADD dig_ops_officer_id INT NULL
    CONSTRAINT fk_districts_dig_ops REFERENCES dbo.officers(officer_id);
GO
IF COL_LENGTH('dbo.districts', 'dig_inv_officer_id') IS NULL
  ALTER TABLE dbo.districts ADD dig_inv_officer_id INT NULL
    CONSTRAINT fk_districts_dig_inv REFERENCES dbo.officers(officer_id);
GO

-- 4. Police Divisions (6 real Lahore Divisions: City, Cantt, Civil Lines, Model Town, Iqbal Town, Saddar)
IF OBJECT_ID('dbo.police_divisions', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.police_divisions (
    division_id         INT IDENTITY(1,1) PRIMARY KEY,
    district_id         INT          NOT NULL REFERENCES dbo.districts(district_id),
    division_name       VARCHAR(100) NOT NULL,
    area_sq_km          DECIMAL(8,2) NOT NULL CONSTRAINT chk_division_area CHECK (area_sq_km > 0),
    population_est      INT          NULL,
    division_hq_address VARCHAR(255) NOT NULL,
    sp_ops_officer_id   INT          NULL REFERENCES dbo.officers(officer_id),
    sp_inv_officer_id   INT          NULL REFERENCES dbo.officers(officer_id),
    CONSTRAINT uq_police_divisions_name UNIQUE (district_id, division_name)
  );
END;
GO

-- 5. Extend sub_divisions (SDPO Circles) with division_id, SDPO Circle Office address, DSP Investigation, area_sq_km
IF COL_LENGTH('dbo.sub_divisions', 'division_id') IS NULL
  ALTER TABLE dbo.sub_divisions ADD division_id INT NULL
    CONSTRAINT fk_sub_divisions_division REFERENCES dbo.police_divisions(division_id);
GO
IF COL_LENGTH('dbo.sub_divisions', 'sdpo_office_address') IS NULL
  ALTER TABLE dbo.sub_divisions ADD sdpo_office_address VARCHAR(255) NULL;
GO
IF COL_LENGTH('dbo.sub_divisions', 'dsp_inv_officer_id') IS NULL
  ALTER TABLE dbo.sub_divisions ADD dsp_inv_officer_id INT NULL
    CONSTRAINT fk_sub_divisions_dsp_inv REFERENCES dbo.officers(officer_id);
GO
IF COL_LENGTH('dbo.sub_divisions', 'area_sq_km') IS NULL
  ALTER TABLE dbo.sub_divisions ADD area_sq_km DECIMAL(8,2) NULL;
GO

-- 6. Extend police_stations with In-Charge Investigation (I/C Inv), area_sq_km, and GPS coordinates for Leaflet map
IF COL_LENGTH('dbo.police_stations', 'ic_inv_officer_id') IS NULL
  ALTER TABLE dbo.police_stations ADD ic_inv_officer_id INT NULL
    CONSTRAINT fk_police_stations_ic_inv REFERENCES dbo.officers(officer_id);
GO
IF COL_LENGTH('dbo.police_stations', 'area_sq_km') IS NULL
  ALTER TABLE dbo.police_stations ADD area_sq_km DECIMAL(8,2) NULL;
GO
IF COL_LENGTH('dbo.police_stations', 'latitude') IS NULL
  ALTER TABLE dbo.police_stations ADD latitude DECIMAL(9,6) NULL;
GO
IF COL_LENGTH('dbo.police_stations', 'longitude') IS NULL
  ALTER TABLE dbo.police_stations ADD longitude DECIMAL(9,6) NULL;
GO

-- 7. Extend officers with functional wing (Police Order 2002 Art. 18) and physical workplace (office_location)
IF COL_LENGTH('dbo.officers', 'wing') IS NULL
  ALTER TABLE dbo.officers ADD wing VARCHAR(20) NOT NULL
    CONSTRAINT df_officers_wing DEFAULT 'Operations'
    CONSTRAINT chk_officers_wing CHECK (wing IN ('Operations', 'Investigation', 'Executive', 'Support'));
GO
IF COL_LENGTH('dbo.officers', 'office_location') IS NULL
  ALTER TABLE dbo.officers ADD office_location VARCHAR(120) NULL;
GO

-- 8. Extend designations scope check to support 'Division' and 'Province' executive designations
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_designations_scope' AND parent_object_id = OBJECT_ID('dbo.designations'))
BEGIN
  ALTER TABLE dbo.designations DROP CONSTRAINT chk_designations_scope;
  ALTER TABLE dbo.designations ADD CONSTRAINT chk_designations_scope
    CHECK (scope_level IN ('Station', 'Sub-Division', 'Division', 'District', 'Province', 'System'));
END;
GO

IF COL_LENGTH('dbo.officer_designations', 'division_id') IS NULL
  ALTER TABLE dbo.officer_designations ADD division_id INT NULL
    CONSTRAINT fk_officer_designations_division REFERENCES dbo.police_divisions(division_id);
GO
IF COL_LENGTH('dbo.officer_designations', 'province_id') IS NULL
  ALTER TABLE dbo.officer_designations ADD province_id INT NULL
    CONSTRAINT fk_officer_designations_province REFERENCES dbo.provinces(province_id);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_sub_divisions_division' AND object_id = OBJECT_ID('dbo.sub_divisions'))
  CREATE NONCLUSTERED INDEX ix_sub_divisions_division ON dbo.sub_divisions (division_id);
GO
