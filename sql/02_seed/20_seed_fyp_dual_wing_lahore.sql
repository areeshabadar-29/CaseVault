-- 20_seed_fyp_dual_wing_lahore.sql (FYP Phase 1 — Dual-Wing Police Order 2002 & 6 Real Lahore Divisions)
-- Idempotent seed populating:
--   - Rank typical_office & ASP (CSS/PSP BPS-17) equivalence across all 11 ranks
--   - Punjab Province (CPO Punjab, Mall Road, Lahore) headed by IGP Punjab
--   - Lahore District (1,772 km^2) with DIG Operations & DIG Investigation wings
--   - All 6 Real Lahore Police Divisions (Cantt, Model Town, City, Iqbal Town, Civil Lines, Saddar)
--   - 6 SDPO Circle Offices with real office addresses + DSP Operations & DSP Investigation
--   - Exact real Lahore GPS coordinates (lat/lng), area_sq_km, and In-Charge Investigation on all 10 stations
--   - 5 new designations (IC_INV, DSP_INV, DIG_OPS, DIG_INV, IGP) + RBAC permission mappings + demo logins (Pass@1234)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Enrich all 11 ranks with real Punjab Police workplace & equivalent titles
UPDATE dbo.ranks SET equivalent_title = 'Beat / Front Desk / Guard',     typical_office = 'Police Station (Thana) / Beat Post'      WHERE rank_id = 1;
UPDATE dbo.ranks SET equivalent_title = 'Moharrir / Lock-Up / Shift DO', typical_office = 'Police Station (Thana)'                  WHERE rank_id = 2;
UPDATE dbo.ranks SET equivalent_title = 'General Crime IO (Min Rank)',   typical_office = 'Police Station (Investigation Wing)'     WHERE rank_id = 3;
UPDATE dbo.ranks SET equivalent_title = 'Serious Crime IO / Small SHO',  typical_office = 'Police Station (Thana)'                  WHERE rank_id = 4;
UPDATE dbo.ranks SET equivalent_title = 'SHO (Ops) / I/C Investigation', typical_office = 'Police Station (Thana)'                  WHERE rank_id = 5;
UPDATE dbo.ranks SET equivalent_title = 'ASP (CSS/PSP BPS-17) / SDPO',   typical_office = 'SDPO Circle Office (2-4 Stations)'       WHERE rank_id = 6;
UPDATE dbo.ranks SET equivalent_title = 'SP Operations / SP Inv / DPO',  typical_office = 'Division SP Office / DPO HQ'             WHERE rank_id = 7;
UPDATE dbo.ranks SET equivalent_title = 'SSP Operations / SSP Inv / CTO',typical_office = 'CCPO Headquarters / Large District HQ'   WHERE rank_id = 8;
UPDATE dbo.ranks SET equivalent_title = 'DIG Ops / DIG Inv / RPO',       typical_office = 'CCPO HQ Lahore / RPO Office'             WHERE rank_id = 9;
UPDATE dbo.ranks SET equivalent_title = 'CCPO Lahore / Addl IG Wing',    typical_office = 'CPO Punjab / CCPO HQ Lahore'             WHERE rank_id = 10;
UPDATE dbo.ranks SET equivalent_title = 'IGP / PPO (Provincial Chief)',  typical_office = 'Central Police Office (CPO Punjab)'      WHERE rank_id = 11;
GO

-- 2. Seed Punjab Province (CPO Punjab)
SET IDENTITY_INSERT dbo.provinces ON;
IF NOT EXISTS (SELECT 1 FROM dbo.provinces WHERE province_id = 1)
  INSERT INTO dbo.provinces (province_id, province_name, capital_city, cpo_address)
  VALUES (1, 'Punjab', 'Lahore', 'Central Police Office (CPO Punjab), Mall Road, Lahore');
SET IDENTITY_INSERT dbo.provinces OFF;
GO

-- 3. Seed 7 new executive & dual-wing officers (officer_ids 60..66)
SET IDENTITY_INSERT dbo.officers ON;
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 60)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (60, 1, 11, NULL, 'Dr. Usman Anwar', 'PB-IG-0001', 'Active', 'Command', 'Executive', 'Central Police Office (CPO Punjab), Mall Road, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 61)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (61, 1, 9, 60, 'Muhammad Faisal Kamran', 'LHR-DIG-01', 'Active', 'Operations', 'Operations', 'CCPO Headquarters (Operations Wing), Mall Road, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 62)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (62, 1, 9, 60, 'Zeeshan Asghar', 'LHR-DIG-02', 'Active', 'Investigation', 'Investigation', 'Investigation Headquarters, Qila Gujjar Singh, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 63)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (63, 2, 6, 5, 'DSP Kashif Mehmood', 'LHR-DSP-I1', 'Active', 'Investigation', 'Investigation', 'SDPO Circle Investigation Office, C-Block Model Town');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 64)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (64, 1, 5, 63, 'Inspector Adeel Akram', 'GB-INV-01', 'Active', 'Investigation', 'Investigation', 'Gulberg Police Station (Investigation Wing)');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 65)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (65, 10, 7, 61, 'SP Shahzad Nadeem', 'LHR-SP-03', 'Active', 'Operations', 'Operations', 'Saddar Division SP Office, Township, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 66)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (66, 10, 6, 65, 'DSP Awais Raza', 'LHR-DSP-05', 'Active', 'Operations', 'Operations', 'SDPO Circle Office, College Road, Township, Lahore');
SET IDENTITY_INSERT dbo.officers OFF;
GO

-- Link IGP to Punjab Province and DIG Ops/Inv + exact 1,772 km^2 area to Lahore District
UPDATE dbo.provinces SET igp_officer_id = 60 WHERE province_id = 1;
UPDATE dbo.districts
SET province_id        = 1,
    area_sq_km         = 1772.00,
    population_est     = 13000000,
    hq_address         = 'Capital City Police Office (CCPO HQ), Mall Road, Lahore',
    dig_ops_officer_id = 61,
    dig_inv_officer_id = 62
WHERE district_id = 1;
GO

-- 4. Seed all 6 REAL Lahore Police Divisions (total area = 1,772.00 km^2)
-- Officer 56 = SP Tahir Abbas (SP Operations), Officer 65 = SP Shahzad Nadeem (SP Operations Saddar), Officer 5 = Imran Sheikh (SP Investigation)
SET IDENTITY_INSERT dbo.police_divisions ON;
IF NOT EXISTS (SELECT 1 FROM dbo.police_divisions WHERE division_id = 1)
  INSERT INTO dbo.police_divisions (division_id, district_id, division_name, area_sq_km, population_est, division_hq_address, sp_ops_officer_id, sp_inv_officer_id)
  VALUES (1, 1, 'Cantt Division',       512.00, 1850000, 'SP Office Cantt Division, Sarwar Road, Lahore Cantt',         56, 5);
IF NOT EXISTS (SELECT 1 FROM dbo.police_divisions WHERE division_id = 2)
  INSERT INTO dbo.police_divisions (division_id, district_id, division_name, area_sq_km, population_est, division_hq_address, sp_ops_officer_id, sp_inv_officer_id)
  VALUES (2, 1, 'Model Town Division',  275.00, 2150000, 'SP Office Model Town Division, Link Road, Model Town',        56, 5);
IF NOT EXISTS (SELECT 1 FROM dbo.police_divisions WHERE division_id = 3)
  INSERT INTO dbo.police_divisions (division_id, district_id, division_name, area_sq_km, population_est, division_hq_address, sp_ops_officer_id, sp_inv_officer_id)
  VALUES (3, 1, 'City Division',        105.00, 2600000, 'SP Office City Division, Lower Mall, Islampura, Lahore',      56, 5);
IF NOT EXISTS (SELECT 1 FROM dbo.police_divisions WHERE division_id = 4)
  INSERT INTO dbo.police_divisions (division_id, district_id, division_name, area_sq_km, population_est, division_hq_address, sp_ops_officer_id, sp_inv_officer_id)
  VALUES (4, 1, 'Iqbal Town Division',  142.00, 1950000, 'SP Office Iqbal Town Division, Main Blvd, Allama Iqbal Town', 65, 5);
IF NOT EXISTS (SELECT 1 FROM dbo.police_divisions WHERE division_id = 5)
  INSERT INTO dbo.police_divisions (division_id, district_id, division_name, area_sq_km, population_est, division_hq_address, sp_ops_officer_id, sp_inv_officer_id)
  VALUES (5, 1, 'Civil Lines Division', 118.00, 1450000, 'SP Office Civil Lines Division, Qila Gujjar Singh, Lahore',   65, 5);
IF NOT EXISTS (SELECT 1 FROM dbo.police_divisions WHERE division_id = 6)
  INSERT INTO dbo.police_divisions (division_id, district_id, division_name, area_sq_km, population_est, division_hq_address, sp_ops_officer_id, sp_inv_officer_id)
  VALUES (6, 1, 'Saddar Division',      620.00, 2800000, 'SP Office Saddar Division, College Road, Township, Lahore',   65, 5);
SET IDENTITY_INSERT dbo.police_divisions OFF;
UPDATE dbo.police_divisions SET sp_ops_officer_id = 56 WHERE division_id IN (1, 2, 3) AND sp_ops_officer_id <> 56;
GO

-- 5. Add Circles 5 & 6 so ALL 6 Lahore Divisions have active SDPO Circle Offices + update existing Circles 1..4
SET IDENTITY_INSERT dbo.sub_divisions ON;
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 5)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name, sdpo_officer_id, division_id, sdpo_office_address, dsp_inv_officer_id, area_sq_km)
  VALUES (5, 1, 'Civil Lines & Shalimar Circle', 17, 5, 'SDPO Circle Office, GT Road near Shalimar Gardens, Lahore', 63, 118.00);
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 6)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name, sdpo_officer_id, division_id, sdpo_office_address, dsp_inv_officer_id, area_sq_km)
  VALUES (6, 1, 'Saddar & Township Circle', 66, 6, 'SDPO Circle Office, Sector B-1, College Road, Township, Lahore', 63, 620.00);
SET IDENTITY_INSERT dbo.sub_divisions OFF;

UPDATE dbo.sub_divisions SET division_id = 2, area_sq_km = 275.00, dsp_inv_officer_id = 63, sdpo_office_address = 'SDPO Circle Office, C-Block Commercial, Model Town, Lahore' WHERE sub_division_id = 1;
UPDATE dbo.sub_divisions SET division_id = 1, area_sq_km = 512.00, dsp_inv_officer_id = 63, sdpo_office_address = 'SDPO Circle Office, Sarwar Road, Lahore Cantonment'         WHERE sub_division_id = 2;
UPDATE dbo.sub_divisions SET division_id = 3, area_sq_km = 105.00, dsp_inv_officer_id = 63, sdpo_office_address = 'SDPO Circle Office, Lower Mall Road, Anarkali, Lahore'      WHERE sub_division_id = 3;
UPDATE dbo.sub_divisions SET division_id = 4, area_sq_km = 142.00, dsp_inv_officer_id = 63, sdpo_office_address = 'SDPO Circle Office, Moon Market, Allama Iqbal Town, Lahore' WHERE sub_division_id = 4;
GO

-- 6. Map Shalimar (7) to Civil Lines Circle (5) and Johar Town (5) + Township (10) to Saddar Circle (6)
--    Keep Circle 2 (Gulberg=1, Defence=4, Cantt=8) untouched for full backward compatibility with sdpo.cantt & Phase 10/11 tests!
UPDATE dbo.police_stations SET sub_division_id = 5 WHERE station_id = 7;
UPDATE dbo.police_stations SET sub_division_id = 6 WHERE station_id IN (5, 10);

-- Exact real Lahore Police Station GPS coordinates, area_sq_km, and In-Charge Investigation
UPDATE dbo.police_stations SET latitude = 31.511200, longitude = 74.344100, area_sq_km = 18.50,  ic_inv_officer_id = 64 WHERE station_id = 1;  -- Gulberg
UPDATE dbo.police_stations SET latitude = 31.483900, longitude = 74.325700, area_sq_km = 24.00,  ic_inv_officer_id = 6  WHERE station_id = 2;  -- Model Town
UPDATE dbo.police_stations SET latitude = 31.565600, longitude = 74.314100, area_sq_km = 9.50,   ic_inv_officer_id = 12 WHERE station_id = 3;  -- Anarkali
UPDATE dbo.police_stations SET latitude = 31.471800, longitude = 74.376200, area_sq_km = 42.00,  ic_inv_officer_id = 26 WHERE station_id = 4;  -- Defence (DHA)
UPDATE dbo.police_stations SET latitude = 31.469700, longitude = 74.272800, area_sq_km = 38.00,  ic_inv_officer_id = 29 WHERE station_id = 5;  -- Johar Town
UPDATE dbo.police_stations SET latitude = 31.512400, longitude = 74.284500, area_sq_km = 21.00,  ic_inv_officer_id = 32 WHERE station_id = 6;  -- Iqbal Town
UPDATE dbo.police_stations SET latitude = 31.585800, longitude = 74.381900, area_sq_km = 28.50,  ic_inv_officer_id = 35 WHERE station_id = 7;  -- Shalimar
UPDATE dbo.police_stations SET latitude = 31.531800, longitude = 74.389200, area_sq_km = 56.00,  ic_inv_officer_id = 38 WHERE station_id = 8;  -- Cantt
UPDATE dbo.police_stations SET latitude = 31.592500, longitude = 74.309500, area_sq_km = 16.50,  ic_inv_officer_id = 41 WHERE station_id = 9;  -- Ravi Road
UPDATE dbo.police_stations SET latitude = 31.452100, longitude = 74.301600, area_sq_km = 44.00,  ic_inv_officer_id = 44 WHERE station_id = 10; -- Township
GO

-- 7. Populate wing & realistic physical office_location across all existing officers
UPDATE o
SET o.wing = CASE
      WHEN o.branch = 'Investigation' THEN 'Investigation'
      WHEN o.branch = 'Operations'    THEN 'Operations'
      WHEN o.branch = 'Command'       THEN 'Executive'
      ELSE 'Support' END,
    o.office_location = COALESCE(o.office_location,
      CASE
        WHEN rk.rank_level >= 11 THEN 'Central Police Office (CPO Punjab), Mall Road, Lahore'
        WHEN rk.rank_level >= 8  THEN 'Capital City Police Office (CCPO HQ), Mall Road, Lahore'
        WHEN rk.rank_level = 7   THEN 'Lahore Division SP Office (' + o.branch + ' Wing)'
        WHEN rk.rank_level = 6   THEN COALESCE(sd.sdpo_office_address, 'SDPO Circle Office, Lahore')
        ELSE ps.station_name + ' (' + o.branch + ' Wing)'
      END)
FROM dbo.officers o
JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
JOIN dbo.police_stations ps ON ps.station_id = o.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id;
GO

-- 8. Seed 5 new Police Order 2002 dual-wing & executive designations (15..19)
SET IDENTITY_INSERT dbo.designations ON;
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 15)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (15, 'In-Charge Investigation', 'IC_INV', 'Station', 4, 'Heads the Investigation Wing inside a police station; assigns IOs and forwards challans');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 16)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (16, 'DSP Investigation', 'DSP_INV', 'Sub-Division', 6, 'Investigation Circle DSP reviewing case diaries, challans and IO performance across the circle');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 17)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (17, 'DIG Operations', 'DIG_OPS', 'District', 9, 'Deputy Inspector General commanding the Operations Wing across all 6 Lahore Divisions');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 18)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (18, 'DIG Investigation', 'DIG_INV', 'District', 9, 'Deputy Inspector General commanding the Investigation Wing across all 6 Lahore Divisions');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 19)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (19, 'IGP Punjab (PPO)', 'IGP', 'Province', 11, 'Inspector General of Police Punjab at CPO: provincial command oversight, wing analytics & audit');
SET IDENTITY_INSERT dbo.designations OFF;
GO

-- 9. Map RBAC permissions for the 5 new designations
DECLARE @dp TABLE (dcode VARCHAR(20), pcode VARCHAR(60));
INSERT INTO @dp VALUES
  -- In-Charge Investigation (Station Investigation Wing head)
  ('IC_INV','case.assign'),('IC_INV','case.reassign'),('IC_INV','case.status'),('IC_INV','case.close'),
  ('IC_INV','finalreport.forward'),('IC_INV','workload.view'),('IC_INV','station.read'),('IC_INV','fir.view'),
  ('IC_INV','analytics.station'),('IC_INV','hotspots.station'),('IC_INV','summons.approve'),('IC_INV','bail.record'),
  -- DSP Investigation (Circle Investigation Wing)
  ('DSP_INV','subdivision.read'),('DSP_INV','finalreport.review'),('DSP_INV','case.reassign'),
  ('DSP_INV','workload.view'),('DSP_INV','fir.view'),('DSP_INV','analytics.subdivision'),('DSP_INV','hotspots.subdivision'),
  -- DIG Operations (Lahore Operations Wing Chief — Executive oversight)
  ('DIG_OPS','district.read'),('DIG_OPS','analytics.district'),('DIG_OPS','hotspots.district'),
  ('DIG_OPS','workload.view'),('DIG_OPS','fir.view'),('DIG_OPS','audit.view'),
  -- DIG Investigation (Lahore Investigation Wing Chief — Approves challans & JITs)
  ('DIG_INV','district.read'),('DIG_INV','finalreport.review'),('DIG_INV','finalreport.approve'),
  ('DIG_INV','case.reassign'),('DIG_INV','team.create'),('DIG_INV','analytics.district'),
  ('DIG_INV','hotspots.district'),('DIG_INV','workload.view'),('DIG_INV','fir.view'),('DIG_INV','audit.view'),
  -- IGP Punjab (Provincial Chief — Read-Only Executive Oversight)
  ('IGP','district.read'),('IGP','analytics.district'),('IGP','hotspots.district'),
  ('IGP','workload.view'),('IGP','fir.view'),('IGP','audit.view');

INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM @dp m
JOIN dbo.designations d ON d.short_code = m.dcode
JOIN dbo.permissions p  ON p.code = m.pcode
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.designation_permissions x
  WHERE x.designation_id = d.designation_id AND x.permission_id = p.permission_id
);
GO

-- 10. Assign current designations to new officers 60..66
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 60 AND designation_id = 19 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, district_id, province_id, from_date, is_current, assigned_by, note)
  VALUES (60, 19, 1, 1, '2026-01-01', 1, 9, 'Inspector General of Police Punjab (CPO Lahore)');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 61 AND designation_id = 17 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, district_id, province_id, from_date, is_current, assigned_by, note)
  VALUES (61, 17, 1, 1, '2026-01-01', 1, 9, 'DIG Operations Wing, Lahore Capital City Police');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 62 AND designation_id = 18 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, district_id, province_id, from_date, is_current, assigned_by, note)
  VALUES (62, 18, 1, 1, '2026-01-01', 1, 9, 'DIG Investigation Wing, Lahore Capital City Police');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 63 AND designation_id = 16 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (63, 16, 1, 2, 1, '2026-01-01', 1, 9, 'DSP Investigation, Model Town Circle');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 64 AND designation_id = 15 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (64, 15, 1, 2, 1, 1, '2026-01-01', 1, 9, 'In-Charge Investigation Wing, Gulberg Police Station');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 65 AND designation_id = 7 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (65, 7, 6, 1, '2026-01-01', 1, 9, 'SP Operations, Saddar Division Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 66 AND designation_id = 5 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (66, 5, 6, 6, 1, '2026-01-01', 1, 9, 'SDPO Saddar & Township Circle');
GO

-- 11. Seed demo user accounts for the new executive & dual-wing roles (password: Pass@1234)
DECLARE @ph VARCHAR(255) = '1D95A4C6D681EDE5B18C89B21CEB46BFEA7B8E4D8F824107615A2EE297493710';
SET IDENTITY_INSERT dbo.user_accounts ON;
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'igp.punjab')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (40, 60, 9, 'igp.punjab',        @ph, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'dig.ops.lahore')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (41, 61, 9, 'dig.ops.lahore',    @ph, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'dig.inv.lahore')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (42, 62, 8, 'dig.inv.lahore',    @ph, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'dsp.inv.modeltown')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (43, 63, 7, 'dsp.inv.modeltown', @ph, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'ic.inv.gulberg')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (44, 64, 2, 'ic.inv.gulberg',    @ph, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'sp.ops.saddar')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (45, 65, 8, 'sp.ops.saddar',     @ph, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'sdpo.saddar')
  INSERT INTO dbo.user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES (46, 66, 7, 'sdpo.saddar',       @ph, 1);
SET IDENTITY_INSERT dbo.user_accounts OFF;
GO
