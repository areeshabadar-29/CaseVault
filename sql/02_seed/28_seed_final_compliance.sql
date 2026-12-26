-- 28_seed_final_compliance.sql (Final Compliance, Barki Circle Reconciliation, Holidays & Multi-Prosecutor Seed)
-- Idempotent seed & migration patch safe for both fresh builds and existing CaseVault databases.
--   1. Seeds Pakistan / Punjab statutory gazetted holidays (2026-2027) for Art. 18A working-day calculations
--   2. Sets deadline_unit on Art. 18A Standing Boards (Tier 1 & 2 = 7 Working Days; Tier 3 = 30 Calendar Days)
--   3. Reconciles South Cantt Police Station -> Barki Circle (Cantt Division) per Lahore Police 2024-25 Report
--      (reconciling against older Punjab Police Directory listings that used Sarwar Road / generic Cantt Circle)
--   4. Detaches Public Prosecutors from police command reporting lines and seeds a 3rd division prosecutor (ADPP Cantt)
--   5. Backfills judicial_dispositions from any existing cases with court_case_no / judgment_date
SET QUOTED_IDENTIFIER ON;
GO

-- =====================================================================
-- 1. PAKISTAN / PUNJAB GAZETTED PUBLIC HOLIDAYS (2026 - 2027)
-- =====================================================================
INSERT INTO dbo.public_holidays (holiday_date, holiday_name, province, is_active)
SELECT v.d, v.nm, 'Punjab', 1
FROM (VALUES
  ('2026-02-05', 'Kashmir Solidarity Day'),
  ('2026-03-23', 'Pakistan Day'),
  ('2026-05-01', 'Labour Day'),
  ('2026-08-14', 'Independence Day'),
  ('2026-11-09', 'Iqbal Day'),
  ('2026-12-25', 'Quaid-e-Azam Day'),
  ('2027-02-05', 'Kashmir Solidarity Day'),
  ('2027-03-23', 'Pakistan Day'),
  ('2027-05-01', 'Labour Day'),
  ('2027-08-14', 'Independence Day'),
  ('2027-11-09', 'Iqbal Day'),
  ('2027-12-25', 'Quaid-e-Azam Day')
) AS v(d, nm)
WHERE NOT EXISTS (SELECT 1 FROM dbo.public_holidays ph WHERE ph.holiday_date = v.d);
GO

-- =====================================================================
-- 2. ARTICLE 18A STANDING BOARDS DEADLINE UNIT
--    Police Order 2002 Art. 18A (Punjab Amendment Act XXI of 2013):
--      Tier 1 & Tier 2: 7 Working Days (excluding Sat/Sun + gazetted holidays)
--      Tier 3 (PPO/IGP): 30 Calendar Days ("within thirty days")
-- =====================================================================
UPDATE dbo.transfer_standing_boards SET deadline_unit = 'Working Days'  WHERE board_tier IN (1, 2);
UPDATE dbo.transfer_standing_boards SET deadline_unit = 'Calendar Days' WHERE board_tier = 3;
GO

-- =====================================================================
-- 3. LAHORE JURISDICTION RECONCILIATION: SOUTH CANTT PS -> BARKI CIRCLE
--    Source: Lahore Police Annual Report 2024-25 (Cantt Division circle grouping)
--    Reconciled against older punjabpolice.gov.pk/LahoreDirectory pages listing
--    Sarwar Road / generic Cantt Circle. Existing sdpo.cantt / dsp.inv.cantt logins
--    are preserved for backward compatibility while targeting Barki Circle (id = 2).
-- =====================================================================
UPDATE dbo.sub_divisions
SET sub_division_name   = 'Barki Circle',
    division_id         = 1,
    area_sq_km          = 262.00,
    sdpo_office_address = 'SDPO Barki Circle Office, Barki Road / Cantt Division, Lahore'
WHERE sub_division_id = 2;

UPDATE dbo.officers
SET office_location = 'SDPO Barki Circle Office, Barki Road / Cantt Division, Lahore'
WHERE officer_id = 15;

UPDATE dbo.officers
SET office_location = 'Circle Investigation Office, Barki Circle, Cantt Division, Lahore'
WHERE officer_id = 67;

-- Add a Cantonment-side Police Post (Chauki) under South Cantt PS (station 8)
INSERT INTO dbo.police_posts (station_id, post_name, incharge_officer_id, address, latitude, longitude)
SELECT 8, 'Nadirabad / Walton Police Post (Chauki)', 43, 'Walton Road near Nadirabad, South Cantt, Lahore', 31.503400, 74.384900
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.police_posts WHERE station_id = 8 AND post_name = 'Nadirabad / Walton Police Post (Chauki)'
);
GO

-- =====================================================================
-- 4. PUBLIC PROSECUTION SERVICE SEPARATION + 3RD DIVISION PROSECUTOR (ADPP CANTT)
--    Public Prosecutors belong to the independent Punjab Criminal Prosecution Service
--    (PCPSA 2006), NOT the Police Department command chain.
--    Note: user_accounts.officer_id retains the shared authentication identity key
--    internally; reports_to_officer_id is set NULL and v_officer_directory excludes
--    branch = 'Prosecution' so prosecutors never appear as police ranks or station staff.
-- =====================================================================
UPDATE dbo.officers
SET reports_to_officer_id = NULL,
    wing                  = 'Support'
WHERE branch = 'Prosecution';

SET IDENTITY_INSERT dbo.officers ON;
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 83)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch, wing, office_location)
  VALUES (83, 8, 6, NULL, 'ADPP Salman Qureshi', 'PP-LHR-003', 'Active', 'Prosecution', 'Support', 'Office of the District Public Prosecutor, Cantt Courts, Lahore');
SET IDENTITY_INSERT dbo.officers OFF;

IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 83 AND designation_id = 20 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (83, 20, 1, 1, '2026-01-17', 1, 9, 'Assistant District Public Prosecutor (ADPP), Cantt Courts Lahore (Cantt Division)');

SET IDENTITY_INSERT dbo.prosecutors ON;
IF NOT EXISTS (SELECT 1 FROM dbo.prosecutors WHERE prosecutor_id = 3)
  INSERT INTO dbo.prosecutors (prosecutor_id, officer_id, full_name, prosecutor_rank, office_name, district_id, division_id, court_id, bar_license_no)
  VALUES (3, 83, 'ADPP Salman Qureshi', 'ADPP', 'Office of the District Public Prosecutor, Cantt Courts, Lahore', 1, 1, 1, 'PB-BAR-2017-5108');
SET IDENTITY_INSERT dbo.prosecutors OFF;

-- Demo account for Cantt Division ADPP (synthetic demo account; password: Pass@1234)
DECLARE @ph VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', 'Pass@1234'), 2);
IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = 'adpp.cantt')
  INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, is_active)
  VALUES (83, 10, 'adpp.cantt', @ph, 1);

-- Add prosecution.reassign permission (enforced for DDPP/DPP/PG senior prosecutors in sp_reassign_prosecutor)
IF NOT EXISTS (SELECT 1 FROM dbo.permissions WHERE code = 'prosecution.reassign')
  INSERT INTO dbo.permissions (code, description)
  VALUES ('prosecution.reassign', 'Senior Public Prosecutor (DDPP/DPP/PG) authorized reassignment of a scrutiny file to another in-scope prosecutor');

INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM dbo.designations d CROSS JOIN dbo.permissions p
WHERE d.short_code = 'PROSECUTOR' AND p.code = 'prosecution.reassign'
  AND NOT EXISTS (
    SELECT 1 FROM dbo.designation_permissions dp
    WHERE dp.designation_id = d.designation_id AND dp.permission_id = p.permission_id
  );
GO

-- =====================================================================
-- 5. BACKFILL JUDICIAL DISPOSITIONS FROM EXISTING DISPOSED CASES (IF ANY)
-- =====================================================================
INSERT INTO dbo.judicial_dispositions
  (case_id, participant_id, disposition_scope, disposition_status, court_id, court_case_no, order_date, judgment_summary, recorded_by)
SELECT c.case_id, NULL, 'Case', cs.status_name, c.judicial_court_id, c.court_case_no,
       COALESCE(c.judgment_date, CAST(c.closed_at AS DATE), CAST(SYSDATETIME() AS DATE)),
       COALESCE(NULLIF(LTRIM(RTRIM(c.judgment_summary)), ''), CONCAT('Backfilled judicial order for ', cs.status_name)),
       COALESCE(c.sho_officer_id, 1)
FROM dbo.cases c
JOIN dbo.case_statuses cs ON cs.status_id = c.status_id
WHERE c.status_id IN (23, 24, 25, 26, 27)
  AND c.judicial_court_id IS NOT NULL
  AND c.court_case_no IS NOT NULL
  AND LEN(LTRIM(RTRIM(c.court_case_no))) >= 3
  AND NOT EXISTS (SELECT 1 FROM dbo.judicial_dispositions jd WHERE jd.case_id = c.case_id AND jd.disposition_scope = 'Case');
GO
