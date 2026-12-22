-- 22_seed_phase1_wing_officers.sql (Phase 1 — Strict Dual-Wing Separation & Beat Area Coverage)
-- Idempotent seed adding:
--   1. Wing alignment fix for existing retired IO (officer 8) so every seeded officer matches their wing.
--   2. Circle-level DSP Investigation officers for Cantt & City circles (officers 67, 68) and
--      Station-level In-Charge Investigation officers for Model Town & Anarkali (officers 69, 70)
--      so every circle/station tested across Phases 6-13 has genuine Investigation Wing officers.
--   3. Second Beat Officer in Station 1 (officer 71, Beat Area 2 = Garden Town) so two Beat Officers
--      in the same station with different beat areas can be verified cleanly.
--   4. Align seeded final_reports forwarder/reviewer IDs to the Investigation Wing chain.
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Fix wing on retired IO (officer 8, Farhan Qureshi) so no seeded officer violates the wing-match rule
UPDATE dbo.officers
SET branch = 'Investigation', wing = 'Investigation'
WHERE officer_id = 8 AND wing <> 'Investigation';
GO

-- 2. Seed Investigation Wing circle/station command officers (67..70) + second Beat Officer (71)
SET IDENTITY_INSERT dbo.officers ON;
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 67)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (67, 1, 6, 5, 'DSP Tariq Javed', 'LHR-DSP-I2', 'Active', 'Investigation', 'Investigation', 'SDPO Circle Investigation Office, Sarwar Road, Lahore Cantt');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 68)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (68, 3, 6, 5, 'DSP Sohail Qureshi', 'LHR-DSP-I3', 'Active', 'Investigation', 'Investigation', 'SDPO Circle Investigation Office, Lower Mall, Anarkali, Lahore');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 69)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (69, 2, 5, 63, 'Inspector Usman Ghani', 'MT-INV-01', 'Active', 'Investigation', 'Investigation', 'Model Town Police Station (Investigation Wing)');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 70)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (70, 3, 5, 68, 'Inspector Faisal Mehmood', 'AN-INV-01', 'Active', 'Investigation', 'Investigation', 'Anarkali Police Station (Investigation Wing)');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 71)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (71, 1, 1, 1, 'Constable Bilal Waheed', 'GB-1011', 'Active', 'Operations', 'Operations', 'Gulberg Police Station (Garden Town Beat Post)');
SET IDENTITY_INSERT dbo.officers OFF;
GO

-- Link new DSP Investigation & In-Charge Investigation heads to their circles/stations
UPDATE dbo.sub_divisions   SET dsp_inv_officer_id = 67 WHERE sub_division_id = 2; -- Cantt & Defence Circle
UPDATE dbo.sub_divisions   SET dsp_inv_officer_id = 68 WHERE sub_division_id = 3; -- City & Civil Lines Circle
UPDATE dbo.police_stations SET ic_inv_officer_id  = 69 WHERE station_id = 2;      -- Model Town PS
UPDATE dbo.police_stations SET ic_inv_officer_id  = 70 WHERE station_id = 3;      -- Anarkali PS
GO

-- 3. Assign current designations for officers 67..71
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 67 AND designation_id = 16 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (67, 16, 2, 1, 1, '2026-01-17', 1, 9, 'DSP Investigation, Cantt & Defence Circle');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 68 AND designation_id = 16 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (68, 16, 3, 3, 1, '2026-01-17', 1, 9, 'DSP Investigation, City & Civil Lines Circle');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 69 AND designation_id = 15 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (69, 15, 2, 1, 2, 1, '2026-01-17', 1, 9, 'In-Charge Investigation Wing, Model Town Police Station');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 70 AND designation_id = 15 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (70, 15, 3, 3, 3, 1, '2026-01-17', 1, 9, 'In-Charge Investigation Wing, Anarkali Police Station');

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 71 AND designation_id = 12 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, division_id, district_id, area_id, from_date, is_current, assigned_by, note)
  VALUES (71, 12, 1, 2, 1, 1, 2, '2026-01-17', 1, 1, 'Beat Officer assigned to Beat Area 2 (Garden Town)');
GO

-- 4. Seed demo user accounts for the new officers (password: Pass@1234)
DECLARE @ph VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', 'Pass@1234'), 2);
INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, is_active)
SELECT v.officer_id, v.role_id, v.username, @ph, 1
FROM (VALUES
  (67, 7, 'dsp.inv.cantt'),
  (68, 7, 'dsp.inv.city'),
  (69, 2, 'ic.inv.modeltown'),
  (70, 2, 'ic.inv.anarkali'),
  (71, 6, 'beat.gardentown')
) AS v(officer_id, role_id, username)
WHERE NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua WHERE ua.username = v.username);
GO

-- 5. Seed a Garden Town (Area 2) beat report authored by officer 71 so two beat officers in Gulberg PS have distinct reports
IF NOT EXISTS (SELECT 1 FROM dbo.beat_reports WHERE officer_id = 71 AND area_id = 2)
BEGIN
  INSERT INTO dbo.beat_reports (area_id, station_id, officer_id, report_date, patrol_summary, risk_level)
  VALUES (2, 1, 71, CAST(SYSDATETIME() AS DATE), 'Evening patrol across Garden Town Block B & Barkat Market; street lighting verified.', 'Medium');
END;
GO

-- 6. Align seeded final_reports forwarder & reviewer to the Investigation Wing chain
--    (IC_INV forwards, DSP_INV reviews — never Operations SHO or SDPO)
UPDATE dbo.final_reports SET forwarded_by = 64 WHERE forwarded_by = 1;
UPDATE dbo.final_reports SET checked_by   = 63 WHERE checked_by = 14;
UPDATE dbo.final_reports SET checked_by   = 67 WHERE checked_by = 15;
UPDATE dbo.final_reports SET checked_by   = 68 WHERE checked_by = 16;
GO

-- 7. Ensure Investigation Wing command (DSP_INV, SP_INV, DIG_INV) retain case.reassign, finalreport.review
--    (SP_INV retains case.close; SP_INV / DIG_INV retain finalreport.approve & team.create; DSP_INV / DIG_INV cannot close cases per FR-15)
INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM (VALUES
  ('DSP_INV', 'case.reassign'),
  ('DSP_INV', 'finalreport.review'),
  ('DIG_INV', 'case.reassign'),
  ('DIG_INV', 'finalreport.review'),
  ('DIG_INV', 'finalreport.approve'),
  ('DIG_INV', 'team.create'),
  ('SP_INV',  'case.close'),
  ('SP_INV',  'case.reassign'),
  ('SP_INV',  'finalreport.review'),
  ('SP_INV',  'finalreport.approve'),
  ('SP_INV',  'team.create')
) AS m(dcode, pcode)
JOIN dbo.designations d ON d.short_code = m.dcode
JOIN dbo.permissions p  ON p.code = m.pcode
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.designation_permissions x
  WHERE x.designation_id = d.designation_id AND x.permission_id = p.permission_id
);
GO
