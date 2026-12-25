-- 27_seed_pakistan_compliance.sql (Final Pakistan Police & Criminal Justice Compliance Seed)
-- Idempotent seed & migration patch safe for both fresh builds and existing CaseVault databases.
-- Covers:
--   1. Punjab Police BPS pay scales (Constable=7, HC=9, ASI=11, SI=14, Insp=16, ASP/DSP=17..IG=22) + distinct ASP rank
--   2. Official Punjab Police Lahore Directory mappings (10 circles, 11 representative stations out of 84 total in Lahore):
--        Model Town Div: Gulberg PS (Gulberg Circle), Model Town PS (Model Town Circle)
--        Cantt Div:      Defence Area (A) PS (Defence Circle), South Cantt PS (Cantt Circle)
--        City Div:       New Anarkali PS (Islampura Circle), Ravi Road PS (Shafiqabad Circle)
--        Iqbal Town Div: Iqbal Town PS (Muslim Town Circle)
--        Civil Lines Div:Shalimar PS (Gujjarpura Circle), Old Anarkali PS (Mozang Circle)
--        Saddar Div:     Johar Town PS & Township PS (Township Circle)
--   3. Police Posts (Chaukis) & Lahore Capital City / RPO metadata
--   4. Aligned synthetic officers, ASP SDPO, Circle DSPs Investigation, Division SPs, Old Anarkali staffing, and Public Prosecutors
--   5. CrPC Second Schedule corrections (PPC 420 Bailable, PPC 337-A(i) Non-Cognizable vs 337-A(ii) Cognizable, PPC 489-F, 506-II, 395, 365-A)
--   6. Case statuses 20..27 (Prosecution Scrutiny, Court Filing, Trial, Judicial Dispositions)
--   7. Public Prosecutor designation, role, permissions, prosecutor records, and demo accounts (Pass@1234)
--   8. Authentic Capital City Lahore Article 18A Transfer Standing Boards (District / Regional-Capital / Provincial)
--   9. Backfill of seeded final_reports, prosecution_reviews, custody_records, custody_remands, bail_records, statements, and suspect_details
SET QUOTED_IDENTIFIER ON;
GO

-- =====================================================================
-- 1. PUNJAB POLICE RANKS, CORRECTED BPS PAY SCALES & DISTINCT ASP RANK
-- =====================================================================
UPDATE dbo.ranks SET bps_scale = 7,  cadre = 'Constabulary (Lower Subordinate)'   WHERE rank_id = 1;
UPDATE dbo.ranks SET bps_scale = 9,  cadre = 'Constabulary (Lower Subordinate)'   WHERE rank_id = 2;
UPDATE dbo.ranks SET bps_scale = 11, cadre = 'Upper Subordinate'                  WHERE rank_id = 3;
UPDATE dbo.ranks SET bps_scale = 14, cadre = 'Upper Subordinate'                  WHERE rank_id = 4;
UPDATE dbo.ranks SET bps_scale = 16, cadre = 'Upper Subordinate (Gazetted-Eq)'    WHERE rank_id = 5;
UPDATE dbo.ranks SET bps_scale = 17, cadre = 'Provincial Gazetted (Police)',
                     equivalent_title = 'SDPO / DSP Investigation (Promoted/PPSC)',
                     typical_office   = 'SDPO Circle Office / Investigation Circle' WHERE rank_id = 6;
UPDATE dbo.ranks SET bps_scale = 18, cadre = 'PSP / Provincial Gazetted'          WHERE rank_id = 7;
UPDATE dbo.ranks SET bps_scale = 19, cadre = 'PSP Gazetted'                       WHERE rank_id = 8;
UPDATE dbo.ranks SET bps_scale = 20, cadre = 'PSP Gazetted'                       WHERE rank_id = 9;
UPDATE dbo.ranks SET bps_scale = 21, cadre = 'PSP Gazetted'                       WHERE rank_id = 10;
UPDATE dbo.ranks SET bps_scale = 22, cadre = 'PSP Gazetted (PPO)'                 WHERE rank_id = 11;

SET IDENTITY_INSERT dbo.ranks ON;
IF NOT EXISTS (SELECT 1 FROM dbo.ranks WHERE rank_id = 12)
  INSERT INTO dbo.ranks (rank_id, rank_name, rank_level, bps_scale, short_code, is_gazetted, equivalent_title, typical_office, cadre)
  VALUES (12, 'Assistant Superintendent of Police', 6, 17, 'ASP', 1,
          'SDPO (CSS / PSP Direct Entry BPS-17, Equivalent to DSP)',
          'SDPO Circle Office (2-4 Police Stations)',
          'PSP / CSS Gazetted');
SET IDENTITY_INSERT dbo.ranks OFF;
GO

-- =====================================================================
-- 2. LAHORE CAPITAL CITY METADATA & OFFICIAL DIRECTORY MAPPINGS
-- =====================================================================
UPDATE dbo.districts
SET is_capital_city            = 1,
    regional_office_name       = 'CCPO Lahore (Capital City Police Officer exercising RPO powers under Art. 2(iii) Police Order 2002)',
    total_stations_in_district = 84
WHERE district_id = 1;
GO

-- Rename Circles 1..6 to real Lahore Police Directory Circle names and link to correct Divisions
UPDATE dbo.sub_divisions
SET sub_division_name   = 'Model Town Circle',
    division_id         = 2,
    area_sq_km          = 145.00,
    sdpo_office_address = 'SDPO Model Town Circle Office, C-Block Commercial, Model Town, Lahore'
WHERE sub_division_id = 1;

UPDATE dbo.sub_divisions
SET sub_division_name   = 'Cantt Circle',
    division_id         = 1,
    area_sq_km          = 262.00,
    sdpo_office_address = 'SDPO Cantt Circle Office, Sarwar Road, Lahore Cantonment'
WHERE sub_division_id = 2;

UPDATE dbo.sub_divisions
SET sub_division_name   = 'Islampura Circle',
    division_id         = 3,
    area_sq_km          = 55.00,
    sdpo_office_address = 'SDPO Islampura Circle Office, Lower Mall Road, Lahore'
WHERE sub_division_id = 3;

UPDATE dbo.sub_divisions
SET sub_division_name   = 'Muslim Town Circle',
    division_id         = 4,
    area_sq_km          = 142.00,
    sdpo_office_address = 'SDPO Muslim Town Circle Office, Wahdat Road / Moon Market, Allama Iqbal Town, Lahore'
WHERE sub_division_id = 4;

UPDATE dbo.sub_divisions
SET sub_division_name   = 'Gujjarpura Circle',
    division_id         = 5,
    area_sq_km          = 78.00,
    sdpo_office_address = 'SDPO Gujjarpura Circle Office, GT Road near Shalimar Gardens, Lahore'
WHERE sub_division_id = 5;

UPDATE dbo.sub_divisions
SET sub_division_name   = 'Township Circle',
    division_id         = 6,
    area_sq_km          = 620.00,
    sdpo_office_address = 'SDPO Township Circle Office, Sector B-1, College Road, Township, Lahore'
WHERE sub_division_id = 6;

-- Add authentic Lahore Circles 7..10 (Gulberg, Defence, Shafiqabad, Mozang)
SET IDENTITY_INSERT dbo.sub_divisions ON;
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 7)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name, division_id, sdpo_office_address, area_sq_km)
  VALUES (7, 1, 'Gulberg Circle', 2, 'SDPO Gulberg Circle Office, Main Boulevard Gulberg III, Lahore', 130.00);
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 8)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name, division_id, sdpo_office_address, area_sq_km)
  VALUES (8, 1, 'Defence Circle', 1, 'SDPO Defence Circle Office, Y-Block Commercial, DHA Phase 3, Lahore', 250.00);
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 9)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name, division_id, sdpo_office_address, area_sq_km)
  VALUES (9, 1, 'Shafiqabad Circle', 3, 'SDPO Shafiqabad Circle Office, Ravi Road near Azadi Chowk, Lahore', 50.00);
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 10)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name, division_id, sdpo_office_address, area_sq_km)
  VALUES (10, 1, 'Mozang Circle', 5, 'SDPO Mozang Circle Office, Ferozepur Road / Mozang Chungi, Lahore', 40.00);
SET IDENTITY_INSERT dbo.sub_divisions OFF;
GO

-- Correct Lahore Police Station names & circle assignments per official Punjab Police Lahore Directory
--   Station 1:  Gulberg PS          -> Gulberg Circle (7),     Model Town Division (2)
--   Station 2:  Model Town PS       -> Model Town Circle (1),  Model Town Division (2)
--   Station 3:  New Anarkali PS     -> Islampura Circle (3),   City Division (3)
--   Station 4:  Defence Area (A) PS -> Defence Circle (8),     Cantt Division (1)
--   Station 5:  Johar Town PS       -> Township Circle (6),    Saddar Division (6)
--   Station 6:  Iqbal Town PS       -> Muslim Town Circle (4), Iqbal Town Division (4)
--   Station 7:  Shalimar PS         -> Gujjarpura Circle (5),  Civil Lines Division (5)
--   Station 8:  South Cantt PS      -> Cantt Circle (2),       Cantt Division (1)
--   Station 9:  Ravi Road PS        -> Shafiqabad Circle (9),  City Division (3)
--   Station 10: Township PS         -> Township Circle (6),    Saddar Division (6)
--   Station 11: Old Anarkali PS     -> Mozang Circle (10),     Civil Lines Division (5)
UPDATE dbo.police_stations SET sub_division_id = 7                                           WHERE station_id = 1;
UPDATE dbo.police_stations SET sub_division_id = 1                                           WHERE station_id = 2;
UPDATE dbo.police_stations SET sub_division_id = 3, station_name = 'New Anarkali Police Station' WHERE station_id = 3;
UPDATE dbo.police_stations SET sub_division_id = 8, station_name = 'Defence Area (A) Police Station' WHERE station_id = 4;
UPDATE dbo.police_stations SET sub_division_id = 6                                           WHERE station_id = 5;
UPDATE dbo.police_stations SET sub_division_id = 4                                           WHERE station_id = 6;
UPDATE dbo.police_stations SET sub_division_id = 5                                           WHERE station_id = 7;
UPDATE dbo.police_stations SET sub_division_id = 2, station_name = 'South Cantt Police Station' WHERE station_id = 8;
UPDATE dbo.police_stations SET sub_division_id = 9                                           WHERE station_id = 9;
UPDATE dbo.police_stations SET sub_division_id = 6                                           WHERE station_id = 10;

SET IDENTITY_INSERT dbo.police_stations ON;
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 11)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id, area_sq_km, latitude, longitude)
  VALUES (11, 'Old Anarkali Police Station', 'The Mall / Old Anarkali Bazaar, near Jain Mandir, Lahore', '042-37352011', 10, 6.20, 31.561200, 74.312500);
SET IDENTITY_INSERT dbo.police_stations OFF;

-- Ensure Area 4 (Township) maps to Township PS (10) and add Old Anarkali area (station 11)
IF NOT EXISTS (SELECT 1 FROM dbo.areas WHERE area_name = 'Old Anarkali')
  INSERT INTO dbo.areas (area_name, station_id) VALUES ('Old Anarkali', 11);
GO

-- =====================================================================
-- 3. SEED ALIGNED SYNTHETIC OFFICERS (72..82), PROSECUTORS & CIRCLE POSTS
--    (All officer and prosecutor names in this dataset are synthetic demo entries.)
-- =====================================================================
SET IDENTITY_INSERT dbo.officers ON;
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 72)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (72, 1, 12, 56, 'ASP Hira Salman', 'LHR-ASP-01', 'Active', 'Operations', 'Operations', 'SDPO Gulberg Circle Office, Main Boulevard Gulberg III, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 73)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (73, 1, 6, 5, 'DSP Tariq Mehmood Bhatti', 'LHR-DSP-I4', 'Active', 'Investigation', 'Investigation', 'Circle Investigation Office, Gulberg Circle, Model Town Division');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 74)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (74, 8, 7, 62, 'SP Asim Raza', 'LHR-SP-I2', 'Active', 'Investigation', 'Investigation', 'SP Investigation Office, Cantt Division, Sarwar Road, Lahore Cantt');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 75)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (75, 11, 5, 17, 'Inspector Kamran Akram', 'OA-1101', 'Active', 'Operations', 'Operations', 'Old Anarkali Police Station (Operations Wing)');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 76)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (76, 11, 4, 68, 'SI Sadia Parveen', 'OA-1102', 'Active', 'Investigation', 'Investigation', 'Old Anarkali Police Station (Investigation Wing)');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 77)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (77, 11, 2, 75, 'HC Mazhar Ali', 'OA-1103', 'Active', 'Operations', 'Operations', 'Old Anarkali Police Station (Moharrir Desk)');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 78)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (78, 2, 6, 13, 'ADPP Kamran Ali', 'PP-LHR-001', 'Active', 'Prosecution', 'Support', 'Office of the District Public Prosecutor, Model Town Courts, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 79)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (79, 1, 7, 13, 'DDPP Sadia Rasheed', 'PP-LHR-002', 'Active', 'Prosecution', 'Support', 'Office of the District Public Prosecutor, Sessions Court, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 80)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (80, 8, 7, 61, 'SP Asif Javed', 'LHR-SP-04', 'Active', 'Operations', 'Operations', 'SP Operations Office, Cantt Division, Sarwar Road, Lahore Cantt');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 81)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (81, 4, 6, 80, 'DSP Waqar Ahmad', 'LHR-SDPO-06', 'Active', 'Operations', 'Operations', 'SDPO Defence Circle Office, Y-Block Commercial, DHA Phase 3, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 82)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (82, 9, 6, 56, 'DSP Farooq Azam', 'LHR-SDPO-07', 'Active', 'Operations', 'Operations', 'SDPO Shafiqabad Circle Office, Ravi Road, Lahore');
SET IDENTITY_INSERT dbo.officers OFF;
GO

-- Wire divisions, circles, stations & chain of command accurately
-- Cantt Division (1): SP Ops = 80 (SP Asif Javed), SP Inv = 74 (SP Asim Raza)
-- Model Town Division (2): SP Ops = 56 (SP Tahir Abbas), SP Inv = 5 (SP Imran Sheikh — station_id 2 = Model Town PS!)
UPDATE dbo.police_divisions SET sp_ops_officer_id = 80, sp_inv_officer_id = 74 WHERE division_id = 1;
UPDATE dbo.police_divisions SET sp_ops_officer_id = 56, sp_inv_officer_id = 5  WHERE division_id = 2;
UPDATE dbo.police_divisions SET sp_ops_officer_id = 56, sp_inv_officer_id = 5  WHERE division_id = 3;
UPDATE dbo.police_divisions SET sp_ops_officer_id = 65, sp_inv_officer_id = 74 WHERE division_id = 4;
UPDATE dbo.police_divisions SET sp_ops_officer_id = 65, sp_inv_officer_id = 74 WHERE division_id = 5;
UPDATE dbo.police_divisions SET sp_ops_officer_id = 65, sp_inv_officer_id = 5  WHERE division_id = 6;

-- Circle SDPOs (Operations) & DSPs Investigation
UPDATE dbo.sub_divisions SET sdpo_officer_id = 14, dsp_inv_officer_id = 63 WHERE sub_division_id = 1; -- Model Town Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 15, dsp_inv_officer_id = 67 WHERE sub_division_id = 2; -- Cantt Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 16, dsp_inv_officer_id = 68 WHERE sub_division_id = 3; -- Islampura Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 17, dsp_inv_officer_id = 63 WHERE sub_division_id = 4; -- Muslim Town Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 17, dsp_inv_officer_id = 68 WHERE sub_division_id = 5; -- Gujjarpura Circle (additional charge)
UPDATE dbo.sub_divisions SET sdpo_officer_id = 66, dsp_inv_officer_id = 63 WHERE sub_division_id = 6; -- Township Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 72, dsp_inv_officer_id = 73 WHERE sub_division_id = 7; -- Gulberg Circle (ASP Hira Salman / DSP Tariq Mehmood Bhatti)
UPDATE dbo.sub_divisions SET sdpo_officer_id = 81, dsp_inv_officer_id = 67 WHERE sub_division_id = 8; -- Defence Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 82, dsp_inv_officer_id = 68 WHERE sub_division_id = 9; -- Shafiqabad Circle
UPDATE dbo.sub_divisions SET sdpo_officer_id = 17, dsp_inv_officer_id = 68 WHERE sub_division_id = 10;-- Mozang Circle (Old Anarkali)

-- Fix stations 4..11 In-Charge Investigation postings (must be distinct SI/Inspector from Investigation Wing, never Operations SHO or HC/ASI!)
UPDATE dbo.police_stations SET ic_inv_officer_id = 26 WHERE station_id = 4;  -- SI Hamza Gillani (Defence Area A)
UPDATE dbo.police_stations SET ic_inv_officer_id = 30 WHERE station_id = 5;  -- SI Adeel Shoukat (Johar Town)
UPDATE dbo.police_stations SET ic_inv_officer_id = 34 WHERE station_id = 6;  -- SI Faisal Nadeem (Iqbal Town)
UPDATE dbo.police_stations SET ic_inv_officer_id = 38 WHERE station_id = 7;  -- SI Shakeel Ahmed (Shalimar)
UPDATE dbo.police_stations SET ic_inv_officer_id = 42 WHERE station_id = 8;  -- SI Yasir Arafat (South Cantt)
UPDATE dbo.police_stations SET ic_inv_officer_id = 46 WHERE station_id = 9;  -- SI Waqas Bhatti (Ravi Road)
UPDATE dbo.police_stations SET ic_inv_officer_id = 50 WHERE station_id = 10; -- SI Danish Raza (Township)
UPDATE dbo.police_stations SET sho_officer_id = 75, ic_inv_officer_id = 76 WHERE station_id = 11; -- Old Anarkali

-- Align reporting lines for Gulberg & Cantt officers
UPDATE dbo.officers SET reports_to_officer_id = 72 WHERE officer_id = 1;  -- SHO Gulberg reports to ASP Hira Salman (SDPO Gulberg Circle)
UPDATE dbo.officers SET reports_to_officer_id = 73 WHERE officer_id = 64; -- IC Inv Gulberg reports to DSP Inv Gulberg
UPDATE dbo.officers SET station_id = 8, office_location = 'SDPO Cantt Circle Office, Sarwar Road, Lahore Cantonment' WHERE officer_id = 15;
UPDATE dbo.officers SET station_id = 8, office_location = 'Circle Investigation Office, Cantt Circle, Sarwar Road, Lahore Cantt' WHERE officer_id = 67;
UPDATE dbo.officers SET reports_to_officer_id = 74 WHERE officer_id = 67;
UPDATE dbo.officers SET reports_to_officer_id = 81 WHERE officer_id = 25;
UPDATE dbo.officers SET reports_to_officer_id = 82 WHERE officer_id = 45;
GO

-- =====================================================================
-- 4. POLICE POSTS (CHAUKIS) UNDER REPRESENTATIVE LAHORE STATIONS
-- =====================================================================
INSERT INTO dbo.police_posts (station_id, post_name, incharge_officer_id, address, latitude, longitude)
SELECT v.station_id, v.post_name, v.incharge_officer_id, v.address, v.lat, v.lng
FROM (VALUES
  (1,  'Liberty Market Police Post (Chauki)',    55, 'Liberty Roundabout, Main Boulevard Gulberg III, Lahore', 31.510500, 74.343900),
  (1,  'Barkat Market Police Post (Chauki)',     71, 'Barkat Market Commercial Area, New Garden Town, Lahore', 31.499800, 74.322800),
  (2,  'Model Town Link Road Police Post',       22, 'Link Road Commercial Belt, Model Town, Lahore',          31.484100, 74.324900),
  (4,  'DHA Phase-5 Commercial Police Post',     28, 'Sector K Commercial, DHA Phase 5, Lahore',               31.464800, 74.407100),
  (11, 'Jain Mandir / Mall Road Police Post',    77, 'Near Jain Mandir Chowk, Old Anarkali, Lahore',           31.560800, 74.312200)
) AS v(station_id, post_name, incharge_officer_id, address, lat, lng)
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.police_posts pp WHERE pp.station_id = v.station_id AND pp.post_name = v.post_name
);
GO

-- =====================================================================
-- 5. REALIGN officer_designations TO OFFICIAL LAHORE CIRCLES & DIVISIONS
-- =====================================================================
-- Realign SP Investigation (officer 5, Imran Sheikh) to Model Town Division (2 — covers Gulberg + Model Town!)
UPDATE od
SET od.division_id = 2,
    od.note = 'SP Investigation, Model Town Division (Gulberg & Model Town Circles)'
FROM dbo.officer_designations od
JOIN dbo.designations d ON d.designation_id = od.designation_id
WHERE od.officer_id = 5 AND d.short_code = 'SP_INV' AND od.is_current = 1;

-- Realign all station-scoped active postings to match each station's true sub_division_id & division_id
UPDATE od
SET od.sub_division_id = ps.sub_division_id,
    od.division_id     = sd.division_id
FROM dbo.officer_designations od
JOIN dbo.designations d      ON d.designation_id = od.designation_id
JOIN dbo.officers o          ON o.officer_id = od.officer_id
JOIN dbo.police_stations ps  ON ps.station_id = COALESCE(od.station_id, o.station_id)
JOIN dbo.sub_divisions sd    ON sd.sub_division_id = ps.sub_division_id
WHERE od.is_current = 1
  AND d.scope_level = 'Station';

-- Realign sub-division active postings to their circle's true division_id
UPDATE od
SET od.division_id = sd.division_id
FROM dbo.officer_designations od
JOIN dbo.designations d   ON d.designation_id = od.designation_id
JOIN dbo.sub_divisions sd ON sd.sub_division_id = od.sub_division_id
WHERE od.is_current = 1
  AND d.scope_level = 'Sub-Division';

-- Ensure new officers 72..77, 80..82 have accurate current designations
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 72 AND designation_id = 5 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (72, 5, 7, 2, 1, '2026-01-17', 1, 9, 'SDPO Gulberg Circle (ASP, Model Town Division)');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 73 AND designation_id = 16 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (73, 16, 7, 2, 1, '2026-01-17', 1, 9, 'DSP Investigation, Gulberg Circle (Model Town Division)');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 74 AND designation_id = 6 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (74, 6, 1, 1, '2026-01-17', 1, 9, 'SP Investigation, Cantt Division (Cantt & Defence Circles)');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 75 AND designation_id = 3 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (75, 3, 11, 10, 5, 1, '2026-01-17', 1, 9, 'SHO Old Anarkali Police Station (Mozang Circle, Civil Lines Division)');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 76 AND designation_id = 4 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (76, 4, 11, 10, 5, 1, '2026-01-17', 1, 75, 'Investigation Officer, Old Anarkali Police Station');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 76 AND designation_id = 15 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, is_additional_charge, assigned_by, note)
  VALUES (76, 15, 11, 10, 5, 1, '2026-01-17', 1, 1, 9, 'Acting In-Charge Investigation (Additional Charge), Old Anarkali PS');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 77 AND designation_id = 1 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (77, 1, 11, 10, 5, 1, '2026-01-17', 1, 75, 'Station Clerk / Moharrir, Old Anarkali Police Station');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 80 AND designation_id = 7 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (80, 7, 1, 1, '2026-01-17', 1, 9, 'SP Operations, Cantt Division');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 81 AND designation_id = 5 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (81, 5, 8, 1, 1, '2026-01-17', 1, 9, 'SDPO Defence Circle (Cantt Division)');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 82 AND designation_id = 5 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (82, 5, 9, 3, 1, '2026-01-17', 1, 9, 'SDPO Shafiqabad Circle (City Division)');

-- Acting In-Charge Investigation (Additional Charge) designations for Stations 5..10 Investigation SIs
INSERT INTO dbo.officer_designations
  (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, is_additional_charge, assigned_by, note)
SELECT v.oid, 15, ps.station_id, ps.sub_division_id, sd.division_id, 1, '2026-01-17', 1, 1, 9,
       CONCAT('Acting In-Charge Investigation (Additional Charge), ', ps.station_name)
FROM (VALUES (30, 5), (34, 6), (38, 7), (42, 8), (46, 9), (50, 10)) AS v(oid, stid)
JOIN dbo.police_stations ps ON ps.station_id = v.stid
JOIN dbo.sub_divisions sd   ON sd.sub_division_id = ps.sub_division_id
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.officer_designations od
  WHERE od.officer_id = v.oid AND od.designation_id = 15 AND od.is_current = 1
);

-- Station posting record for Old Anarkali SHO
IF NOT EXISTS (SELECT 1 FROM dbo.station_postings WHERE station_id = 11 AND post = 'SHO' AND to_date IS NULL)
  INSERT INTO dbo.station_postings (officer_id, station_id, post, from_date, to_date)
  VALUES (75, 11, 'SHO', '2026-01-17', NULL);
GO

-- =====================================================================
-- 6. PUBLIC PROSECUTOR DESIGNATION, ROLE, PERMISSIONS & PROSECUTOR RECORDS
-- =====================================================================
SET IDENTITY_INSERT dbo.roles ON;
IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = 10)
  INSERT INTO dbo.roles (role_id, role_name, description)
  VALUES (10, 'Public Prosecutor', 'Punjab Criminal Prosecution Service (ADPP/DDPP/DPP): scrutinizes police reports under PCPSA 2006 s.9 and files accepted reports in court');
SET IDENTITY_INSERT dbo.roles OFF;

SET IDENTITY_INSERT dbo.designations ON;
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 20)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (20, 'Public Prosecutor', 'PROSECUTOR', 'District', NULL,
          'Punjab Criminal Prosecution Service (ADPP / DDPP / DPP): independent statutory scrutiny of s.173 reports before court filing');
SET IDENTITY_INSERT dbo.designations OFF;

INSERT INTO dbo.permissions (code, description)
SELECT v.code, v.description
FROM (VALUES
  ('prosecution.submit',     'Submit an approved s.173 police report to the Public Prosecutor for statutory scrutiny (PCPSA 2006 s.9)'),
  ('prosecution.review',     'Public Prosecutor scrutiny: return a police report for correction or accept it for court filing'),
  ('prosecution.file_court', 'Public Prosecutor formal filing of an accepted police report in the competent court'),
  ('case.judicial_dispose',  'Record a certified judicial outcome (Acquittal, Conviction, Cancellation, Court Disposal) with court order reference')
) AS v(code, description)
WHERE NOT EXISTS (SELECT 1 FROM dbo.permissions p WHERE p.code = v.code);

INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM (VALUES
  -- Police Investigation Wing can submit approved reports to prosecution & record certified court dispositions
  ('IC_INV',     'prosecution.submit'),
  ('DSP_INV',    'prosecution.submit'),
  ('SP_INV',     'prosecution.submit'),
  ('DIG_INV',    'prosecution.submit'),
  ('IC_INV',     'case.judicial_dispose'),
  ('DSP_INV',    'case.judicial_dispose'),
  ('SP_INV',     'case.judicial_dispose'),
  ('DIG_INV',    'case.judicial_dispose'),
  ('SHO',        'case.judicial_dispose'),
  -- Public Prosecutor (independent from police command; reviews & files in court, never alters police investigation)
  ('PROSECUTOR', 'prosecution.review'),
  ('PROSECUTOR', 'prosecution.file_court'),
  ('PROSECUTOR', 'case.judicial_dispose'),
  ('PROSECUTOR', 'district.read'),
  ('PROSECUTOR', 'fir.view')
) AS m(dcode, pcode)
JOIN dbo.designations d ON d.short_code = m.dcode
JOIN dbo.permissions  p ON p.code = m.pcode
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.designation_permissions x
  WHERE x.designation_id = d.designation_id AND x.permission_id = p.permission_id
);

-- Assign PROSECUTOR designation to officers 78 & 79
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 78 AND designation_id = 20 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (78, 20, 2, 1, '2026-01-17', 1, 9, 'Assistant District Public Prosecutor (ADPP), Model Town Courts Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 79 AND designation_id = 20 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (79, 20, 1, '2026-01-17', 1, 9, 'Deputy District Public Prosecutor (DDPP), Sessions Courts Lahore');

-- Seed dbo.prosecutors records
SET IDENTITY_INSERT dbo.prosecutors ON;
IF NOT EXISTS (SELECT 1 FROM dbo.prosecutors WHERE prosecutor_id = 1)
  INSERT INTO dbo.prosecutors (prosecutor_id, officer_id, full_name, prosecutor_rank, office_name, district_id, division_id, court_id, bar_license_no)
  VALUES (1, 78, 'ADPP Kamran Ali', 'ADPP', 'Office of the District Public Prosecutor, Model Town Courts, Lahore', 1, 2, 1, 'PB-BAR-2016-4412');
IF NOT EXISTS (SELECT 1 FROM dbo.prosecutors WHERE prosecutor_id = 2)
  INSERT INTO dbo.prosecutors (prosecutor_id, officer_id, full_name, prosecutor_rank, office_name, district_id, division_id, court_id, bar_license_no)
  VALUES (2, 79, 'DDPP Sadia Rasheed', 'DDPP', 'Office of the District Public Prosecutor, Sessions Court, Lahore', 1, NULL, 2, 'PB-BAR-2011-1890');
SET IDENTITY_INSERT dbo.prosecutors OFF;

-- Demo user accounts for new roles (synthetic training accounts; password: Pass@1234)
DECLARE @ph VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', 'Pass@1234'), 2);
INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, is_active)
SELECT v.officer_id, v.role_id, v.username, @ph, 1
FROM (VALUES
  (72, 7,  'sdpo.gulberg'),
  (73, 7,  'dsp.inv.gulberg'),
  (74, 8,  'sp.inv.cantt'),
  (75, 2,  'sho.oldanarkali'),
  (78, 10, 'adpp.lahore'),
  (79, 10, 'ddpp.lahore'),
  (80, 8,  'sp.ops.cantt'),
  (81, 7,  'sdpo.defence'),
  (82, 7,  'sdpo.shafiqabad')
) AS v(officer_id, role_id, username)
WHERE NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua WHERE ua.username = v.username);
GO

-- =====================================================================
-- 7. CrPC SECOND SCHEDULE LEGAL SECTIONS ACCURACY
-- =====================================================================
-- PPC 420 is Cognizable & BAILABLE under CrPC Second Schedule!
UPDATE dbo.legal_sections
SET is_cognizable   = 1,
    is_bailable     = 1,
    is_compoundable = 1,
    schedule_note   = 'CrPC Second Schedule: Cognizable, Bailable, Compoundable with court permission.'
WHERE law = 'PPC' AND section_no = '420';

-- Split generic PPC 337-A into accurate 337-A(i) (non-cognizable, bailable) & 337-A(ii) (cognizable, non-bailable)
UPDATE dbo.legal_sections
SET section_no      = '337-A(i)',
    offence_title   = 'Shajjah-i-khafifah (hurt on head/face not exposing bone)',
    is_cognizable   = 0,
    is_bailable     = 1,
    is_compoundable = 1,
    schedule_note   = 'CrPC Second Schedule: Non-cognizable (s.155 Roznamcha), Bailable, Compoundable.'
WHERE section_id = 12 AND section_no = '337-A';

UPDATE dbo.legal_sections SET is_compoundable = 1, schedule_note = 'CrPC Sch. II: Cognizable, Non-bailable (bail still legally possible via court under CrPC s.497/498); compoundable (Qisas/Diyat).' WHERE law = 'PPC' AND section_no = '302';
UPDATE dbo.legal_sections SET is_compoundable = 1, schedule_note = 'CrPC Sch. II: Cognizable, Non-bailable (bail decided only by court under s.497/498); compoundable.' WHERE law = 'PPC' AND section_no = '324';
UPDATE dbo.legal_sections SET is_compoundable = 0, schedule_note = 'CrPC Sch. II: Cognizable, Non-bailable (court may grant bail under s.497).' WHERE law = 'PPC' AND section_no IN ('379', '380', '381-A', '392', '457', '365', '376');
UPDATE dbo.legal_sections SET is_compoundable = 1, schedule_note = 'CrPC Sch. II: Non-cognizable (enter in Daily Register s.155 & refer to Magistrate), Bailable.' WHERE law = 'PPC' AND section_no IN ('504', '506', '323');
UPDATE dbo.legal_sections SET is_compoundable = 0, schedule_note = 'Anti-Terrorism Act 1997: Cognizable, Non-bailable (ATC jurisdiction; bail decided solely by court).' WHERE section_no = 'ATA-7';
UPDATE dbo.legal_sections SET is_compoundable = 0, schedule_note = 'CrPC Second Schedule: Cognizable, Non-bailable (armed robbery/dacoity with deadly weapon).' WHERE law = 'PPC' AND section_no = '397';
UPDATE dbo.legal_sections SET is_compoundable = 1, schedule_note = 'CrPC Second Schedule (as amended): Cognizable, Non-bailable (court bail possible under s.497), Compoundable.' WHERE law = 'PPC' AND section_no = '489-F';

IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '337-A(ii)')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable, is_compoundable, schedule_note)
  VALUES ('PPC', '337-A(ii)', 'Shajjah-i-mudihah (hurt on head/face exposing bone)', 1, 0, 1,
          'CrPC Second Schedule: Cognizable, Non-bailable (court bail possible under s.497), Compoundable.');
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '489-F')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable, is_compoundable, schedule_note)
  VALUES ('PPC', '489-F', 'Dishonestly issuing a cheque for repayment of loan or fulfilment of obligation', 1, 0, 1,
          'CrPC Second Schedule (as amended): Cognizable, Non-bailable (court bail possible under s.497), Compoundable.');
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '506-II')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable, is_compoundable, schedule_note)
  VALUES ('PPC', '506-II', 'Criminal intimidation (threat to cause death or grievous hurt)', 1, 0, 0,
          'CrPC Second Schedule: Cognizable (Part II aggravated threat), Non-bailable.');
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '395')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable, is_compoundable, schedule_note)
  VALUES ('PPC', '395', 'Punishment for dacoity (five or more persons conjointly)', 1, 0, 0,
          'CrPC Second Schedule: Cognizable, Non-bailable (Sessions Court triable).');
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '365-A')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable, is_compoundable, schedule_note)
  VALUES ('PPC', '365-A', 'Kidnapping or abducting for extorting property, valuable security or ransom', 1, 0, 0,
          'CrPC Second Schedule / ATA: Cognizable, Non-bailable.');
GO

-- Ensure all newly added PPC sections have English & Roman-Urdu AI section-suggestion keywords
DECLARE @new_kw TABLE (law VARCHAR(20), section_no VARCHAR(20), term VARCHAR(80), lang VARCHAR(20), wt DECIMAL(4,2));
INSERT INTO @new_kw (law, section_no, term, lang, wt) VALUES
  ('PPC', '337-A(ii)', 'shajjah mudihah',   'Roman-Urdu', 4.80),
  ('PPC', '337-A(ii)', 'head bone exposed', 'English',    4.80),
  ('PPC', '337-A(ii)', 'skull injury',      'English',    4.50),
  ('PPC', '337-A(ii)', 'sar phat gaya',     'Roman-Urdu', 4.40),
  ('PPC', '337-A(ii)', 'grievous head hurt','English',    4.20),
  ('PPC', '506-II',    'death threat',      'English',    4.80),
  ('PPC', '506-II',    'jaan se marne ki dhamki', 'Roman-Urdu', 4.90),
  ('PPC', '506-II',    'threatened to kill','English',    4.60),
  ('PPC', '506-II',    'criminal intimidation', 'English', 4.00),
  ('PPC', '395',       'dacoity',           'English',    4.90),
  ('PPC', '395',       'daketi',            'Roman-Urdu', 4.90),
  ('PPC', '395',       'five armed men',    'English',    4.50),
  ('PPC', '395',       'gang robbery',      'English',    4.60),
  ('PPC', '365-A',     'ransom',            'English',    5.00),
  ('PPC', '365-A',     'taawan',            'Roman-Urdu', 4.90),
  ('PPC', '365-A',     'kidnapping for ransom', 'English', 5.00),
  ('PPC', '365-A',     'aghwa baraye taawan',   'Roman-Urdu', 5.00);

INSERT INTO dbo.legal_section_keywords (section_id, keyword_term, language_tag, weight)
SELECT ls.section_id, k.term, k.lang, k.wt
FROM @new_kw k
JOIN dbo.legal_sections ls ON ls.law = k.law AND ls.section_no = k.section_no
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.legal_section_keywords existing
  WHERE existing.section_id = ls.section_id AND existing.keyword_term = k.term
);
GO

-- =====================================================================
-- 8. CASE STATUSES 20..27 (PROSECUTION SCRUTINY & JUDICIAL DISPOSITIONS)
-- =====================================================================
SET IDENTITY_INSERT dbo.case_statuses ON;
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 20) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (20, 'Under Prosecution Scrutiny');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 21) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (21, 'Returned by Prosecutor');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 22) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (22, 'Challan Filed in Court');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 23) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (23, 'Under Trial');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 24) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (24, 'Cancelled by Magistrate');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 25) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (25, 'Acquitted');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 26) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (26, 'Convicted');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 27) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (27, 'Disposed by Court');
SET IDENTITY_INSERT dbo.case_statuses OFF;
GO

-- =====================================================================
-- 9. AUTHENTIC CAPITAL CITY LAHORE ARTICLE 18A STANDING BOARDS
-- =====================================================================
SET IDENTITY_INSERT dbo.transfer_standing_boards ON;
IF NOT EXISTS (SELECT 1 FROM dbo.transfer_standing_boards WHERE board_id = 1)
  INSERT INTO dbo.transfer_standing_boards
    (board_id, board_tier, board_name, district_id, chairperson_officer_id, member_1_officer_id, member_2_officer_id,
     competent_authority_role, competent_authority_title, statutory_days, legal_reference)
  VALUES
    (1, 1, 'District Standing Board (Lahore)', 1, 5, 73, 63,
     'DIG_INV', 'Head of District Investigation Branch (DIG Investigation Lahore)', 7,
     'Police Order 2002 Art. 18A(2) (Punjab Amendment Act XXI of 2013): SP Chair + 2 DSPs; decision by Head of District Investigation within 7 working days');

IF NOT EXISTS (SELECT 1 FROM dbo.transfer_standing_boards WHERE board_id = 2)
  INSERT INTO dbo.transfer_standing_boards
    (board_id, board_tier, board_name, district_id, chairperson_officer_id, member_1_officer_id, member_2_officer_id,
     competent_authority_role, competent_authority_title, statutory_days, legal_reference)
  VALUES
    (2, 2, 'Regional / Capital Standing Board (Lahore)', 1, 74, 56, 65,
     'CPO', 'CCPO Lahore (Capital City Police Officer exercising RPO powers)', 7,
     'Police Order 2002 Art. 18A(3) & Art. 2(iii): SP/SSP Chair + 2 SPs; decision by CCPO/RPO within 7 working days');

IF NOT EXISTS (SELECT 1 FROM dbo.transfer_standing_boards WHERE board_id = 3)
  INSERT INTO dbo.transfer_standing_boards
    (board_id, board_tier, board_name, district_id, chairperson_officer_id, member_1_officer_id, member_2_officer_id,
     competent_authority_role, competent_authority_title, statutory_days, legal_reference)
  VALUES
    (3, 3, 'Provincial Standing Review Board (CPO Punjab)', 1, 61, 5, 80,
     'IGP', 'Inspector General of Police Punjab (PPO)', 30,
     'Police Order 2002 Art. 18A(4)-(5): DIG Chair + 2 SP+ members; final speaking order by IGP/PPO within 30 days');
SET IDENTITY_INSERT dbo.transfer_standing_boards OFF;
GO

-- =====================================================================
-- 10. BACKFILL SEEDED RECORDS SO 100% OF EXISTING DATA MEETS FULL COMPLIANCE
-- =====================================================================
-- 10a. Align Gulberg Case 7 DSP review to Gulberg Circle's DSP Inv (73)
UPDATE dbo.final_reports SET checked_by = 73 WHERE case_id = 7 AND checked_by = 67;

-- 10b. Backfill legacy accepted final_reports (Cases 3, 5, 14) with complete 7-stage audit chain
--      (Forwarded -> Reviewed -> Approved -> Prosecutor Scrutiny -> Filed in Court -> Magistrate Accepted)
UPDATE fr
SET fr.forwarded_by = COALESCE(fr.forwarded_by, CASE fr.case_id WHEN 3 THEN 69 WHEN 5 THEN 70 ELSE 64 END),
    fr.forwarded_at = COALESCE(fr.forwarded_at, DATEADD(HOUR, 2, fr.prepared_at)),
    fr.approved_by  = COALESCE(fr.approved_by, 62),
    fr.approved_at  = COALESCE(fr.approved_at, DATEADD(HOUR, 2, fr.checked_at)),
    fr.prosecutor_id = COALESCE(fr.prosecutor_id, 1),
    fr.submitted_to_prosecution_at = COALESCE(fr.submitted_to_prosecution_at, DATEADD(HOUR, 3, COALESCE(fr.approved_at, DATEADD(HOUR, 2, fr.checked_at)))),
    fr.prosecution_status = 'Filed in Court',
    fr.prosecution_reviewed_at = COALESCE(fr.prosecution_reviewed_at, DATEADD(HOUR, 10, COALESCE(fr.approved_at, DATEADD(HOUR, 2, fr.checked_at)))),
    fr.court_submitted_at = COALESCE(fr.court_submitted_at, CAST(fr.decided_on AS DATETIME2(0))),
    fr.court_filing_no = COALESCE(fr.court_filing_no, CONCAT('DPP-LHR-2026-', RIGHT('0000' + CAST(fr.report_id AS VARCHAR(10)), 4))),
    fr.judicial_order_no = COALESCE(fr.judicial_order_no, CONCAT('JM-LHR-2026-', RIGHT('0000' + CAST(fr.report_id AS VARCHAR(10)), 4)))
FROM dbo.final_reports fr
WHERE fr.magistrate_decision <> 'Pending';

-- Insert corresponding prosecution_reviews rows for legacy filed reports (Cases 3, 5, 14)
INSERT INTO dbo.prosecution_reviews
  (report_id, case_id, cycle_no, prosecutor_id, submitted_by, submitted_at, status, reviewed_at,
   review_remarks, court_id, court_filing_no, filed_in_court_at, filed_by_prosecutor_id)
SELECT fr.report_id, fr.case_id, 1, COALESCE(fr.prosecutor_id, 1), COALESCE(fr.approved_by, 62),
       COALESCE(fr.submitted_to_prosecution_at, fr.approved_at),
       'Filed in Court',
       COALESCE(fr.prosecution_reviewed_at, fr.court_submitted_at),
       'Scrutinized under PCPSA 2006 s.9; legal sections, witness s.161 statements, and recovery memos verified.',
       COALESCE(fr.court_id, 1),
       fr.court_filing_no,
       fr.court_submitted_at,
       COALESCE(fr.prosecutor_id, 1)
FROM dbo.final_reports fr
WHERE fr.prosecution_status = 'Filed in Court'
  AND NOT EXISTS (SELECT 1 FROM dbo.prosecution_reviews pr WHERE pr.report_id = fr.report_id);

-- Also seed ONE live Case (first open case >= 25 without a final report) awaiting Public Prosecutor scrutiny so ADPP dashboard is alive immediately!
DECLARE @pros_demo_case INT = (
  SELECT TOP 1 c.case_id
  FROM dbo.cases c
  WHERE c.case_id >= 25 AND c.status_id NOT IN (1, 5)
    AND NOT EXISTS (SELECT 1 FROM dbo.final_reports fr WHERE fr.case_id = c.case_id)
  ORDER BY c.case_id
);
IF @pros_demo_case IS NOT NULL
BEGIN
  INSERT INTO dbo.final_reports
    (case_id, report_type, report_stage, summary, prepared_by, prepared_at,
     forwarded_by, forwarded_at, checked_by, checked_at, approved_by, approved_at,
     prosecutor_id, submitted_to_prosecution_at, prosecution_status, magistrate_decision, is_current)
  VALUES
    (@pros_demo_case, 'Challan', 'Complete',
     'Complete Challan under CrPC s.173 vetted by In-Charge Investigation, DSP Investigation, and SP Investigation; submitted to ADPP Lahore for 3-day statutory scrutiny under PCPSA 2006 s.9.',
     6, '2026-12-16T09:00:00',
     69, '2026-12-16T14:00:00',
     63, '2026-12-17T11:00:00',
     5,  '2026-12-18T10:00:00',
     1,  '2026-12-18T12:00:00', 'Under Scrutiny', 'Pending', 1);

  DECLARE @r_demo INT = SCOPE_IDENTITY();
  INSERT INTO dbo.prosecution_reviews
    (report_id, case_id, cycle_no, prosecutor_id, submitted_by, submitted_at, status)
  VALUES
    (@r_demo, @pros_demo_case, 1, 1, 5, '2026-12-18T12:00:00', 'Under Scrutiny');

  UPDATE dbo.cases SET status_id = 20 WHERE case_id = @pros_demo_case;
END;

-- 10c. Backfill custody_remands court_order_no, order_date, court_id on seeded remands
UPDATE dbo.custody_remands
SET court_id       = COALESCE(court_id, 1),
    magistrate     = COALESCE(magistrate, 'Area Judicial Magistrate Lahore'),
    court_order_no = COALESCE(court_order_no, CONCAT('REM-JM-', YEAR(remand_from), '-', RIGHT('0000' + CAST(remand_id AS VARCHAR(10)), 4))),
    order_date     = COALESCE(order_date, CAST(remand_from AS DATE))
WHERE court_order_no IS NULL OR order_date IS NULL;

-- 10d. Backfill custody_records lock-up & prison references on seeded records
UPDATE dbo.custody_records
SET lockup_register_no   = COALESCE(lockup_register_no, CONCAT('LKUP-', station_id, '-', YEAR(arrested_at), '-', RIGHT('000' + CAST(custody_id AS VARCHAR(6)), 3))),
    judicial_prison_name = CASE WHEN status = 'Sent to Judicial Custody' THEN COALESCE(judicial_prison_name, 'District Jail (Camp Jail), Lahore') ELSE judicial_prison_name END,
    jail_warrant_no      = CASE WHEN status = 'Sent to Judicial Custody' THEN COALESCE(jail_warrant_no, CONCAT('JW-LHR-', custody_id)) ELSE jail_warrant_no END,
    release_type         = CASE WHEN status = 'Sent to Judicial Custody' THEN COALESCE(release_type, 'Judicial Custody Transfer')
                                WHEN status = 'Released'                 THEN COALESCE(release_type, 'Personal Bond s.169')
                                ELSE release_type END
WHERE lockup_register_no IS NULL;

-- 10e. Backfill bail_records order references on seeded rows
UPDATE dbo.bail_records
SET court_order_no = COALESCE(court_order_no, CONCAT('BAIL-LHR-', YEAR(application_date), '-', RIGHT('000' + CAST(bail_id AS VARCHAR(6)), 3))),
    judge_name     = COALESCE(judge_name, CASE WHEN court_id = 2 THEN 'Additional Sessions Judge Lahore' ELSE 'Judicial Magistrate Section 30 Lahore' END),
    surety_amount  = CASE WHEN decision = 'Granted' THEN COALESCE(surety_amount, 100000.00) ELSE surety_amount END
WHERE court_order_no IS NULL AND decision <> 'Pending';

-- 10f. Backfill statements s.161 vs s.164 authority columns
UPDATE dbo.statements
SET logged_by_officer_id  = COALESCE(logged_by_officer_id, recorded_by),
    recorded_by_authority = CASE WHEN statement_type = 'Confession-164' THEN 'Judicial Magistrate (CrPC s.164)' ELSE 'Police IO (CrPC s.161)' END,
    magistrate_order_ref  = CASE WHEN statement_type = 'Confession-164' THEN COALESCE(magistrate_order_ref, CONCAT('S164-JM-', YEAR(recorded_at), '-', statement_id)) ELSE magistrate_order_ref END;

-- 10g. Sync per-suspect custody_state & bail_state on suspect_details from live custody_records & bail_records
UPDATE sd
SET sd.custody_state = COALESCE(
      (SELECT TOP 1 CASE cr.status
                      WHEN 'In Custody'               THEN 'Police Custody'
                      WHEN 'Sent to Judicial Custody' THEN 'Judicial Custody'
                      WHEN 'Released'                 THEN 'Released'
                      ELSE 'Not Arrested'
                    END
       FROM dbo.custody_records cr
       WHERE cr.participant_id = sd.participant_id
       ORDER BY cr.custody_id DESC),
      CASE WHEN sd.suspect_status = 'Arrested' THEN 'Police Custody' ELSE 'Not Arrested' END),
    sd.bail_state = COALESCE(
      (SELECT TOP 1 CASE
                      WHEN b.decision = 'Granted' AND b.bail_type = 'Pre-arrest'  THEN 'Pre-arrest Granted'
                      WHEN b.decision = 'Granted' AND b.bail_type = 'Post-arrest' THEN 'Post-arrest Granted'
                      WHEN b.decision = 'Rejected' THEN 'Rejected'
                      ELSE 'Pending'
                    END
       FROM dbo.bail_records b
       WHERE b.participant_id = sd.participant_id
       ORDER BY b.bail_id DESC),
      'None')
FROM dbo.suspect_details sd;

-- Backfill any seeded investigation_transfers rows with authentic Standing Board metadata
UPDATE t
SET t.board_id = b.board_id,
    t.board_level = CASE t.transfer_number WHEN 1 THEN 'District Standing Board' WHEN 2 THEN 'Regional Standing Board' ELSE 'Standing Review Board' END,
    t.competent_authority_role = b.competent_authority_role,
    t.due_by_date = COALESCE(t.due_by_date, DATEADD(DAY, b.statutory_days, CAST(t.requested_at AS DATE)))
FROM dbo.investigation_transfers t
JOIN dbo.transfer_standing_boards b ON b.board_tier = t.transfer_number
WHERE t.board_id IS NULL OR t.board_level IN ('SP Investigation', 'DIG Investigation', 'IGP');
GO
