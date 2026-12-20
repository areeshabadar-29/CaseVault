-- 19_seed_roles_permissions.sql  (Phase 11, Member B)
-- Idempotent seed for:
--   - All 14 Punjab Police positions (designations) with exact minimum ranks (Punjab Police Rules 1934, ch. 22)
--   - Master permissions table and exact designation_permissions matrix
--   - Realistic ranks matching positions (tariq.mahmood = Inspector SHO Gulberg; ayesha.khan = SI IO; imran.sheikh = SP Investigation)
--   - Dual-position Head Constable (Front Desk Officer + Station Clerk / Moharrir)
--   - Demo accounts for every position (password: Pass@1234)
--   - Live operational seed data for every dashboard (today's incidents, urgent flags, beat reports, property register, handover notes, final report queues)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Align existing designations (1..9) and add new Punjab Police positions (10..14)
UPDATE dbo.designations
SET designation_name = 'Station Clerk / Moharrir', short_code = 'MOHARRIR', scope_level = 'Station', min_rank_level = 2,
    description = 'Maintains Daily Diary (Roznamcha s.155), FIR register entries after SHO approval, and police/case property records'
WHERE designation_id = 1;

UPDATE dbo.designations
SET min_rank_level = 1, description = 'Shift Duty Officer: records complaints, flags urgent incidents to SHO, maintains shift handover notes'
WHERE designation_id = 2;

UPDATE dbo.designations
SET min_rank_level = 4, description = 'Station House Officer (normally Inspector, min SI): reviews incidents, registers FIRs, assigns IOs, forwards final reports, oversees station'
WHERE designation_id = 3;

UPDATE dbo.designations
SET min_rank_level = 3, description = 'Investigation Officer (min ASI; SI+ for serious crimes; Inspector+/JIT for Murder): investigates assigned cases only'
WHERE designation_id = 4;

SET IDENTITY_INSERT dbo.designations ON;
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 10)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (10, 'Front Desk Officer', 'FDO', 'Station', 1, 'Constable or Head Constable receiving citizen complaints and tracking their own reported complaints');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 11)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (11, 'Custody Duty Officer', 'CDO', 'Station', 2, 'Head Constable or above managing lock-up entry, exit, Magistrate production, and 24h/15d custody clocks');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 12)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (12, 'Beat Officer', 'BEAT', 'Station', 1, 'Constable or above recording field patrol notes and viewing hotspots/analytics for assigned beat area');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 13)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (13, 'Evidence Custodian', 'EC', 'Station', 2, 'Malkhana Evidence Custodian handling physical exhibits, custody transfers, and dispositions');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 14)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (14, 'Auditor', 'AUDIT', 'District', NULL, 'Read-only district oversight across records and immutable audit logs');
SET IDENTITY_INSERT dbo.designations OFF;
GO

-- 2. Seed master permissions table (idempotent)
INSERT INTO dbo.permissions (code, description)
SELECT v.code, v.description
FROM (VALUES
  ('incident.report',        'Record a new citizen complaint at the front desk / shift desk'),
  ('incident.view_own',      'View own reported complaints and their live status'),
  ('incident.view_today',    'View today''s station incidents by hour'),
  ('incident.forward_urgent','Mark an incident urgent and notify the SHO'),
  ('shift.handover',         'Record and review Duty Officer shift handover notes'),
  ('register.daily',         'Record Daily Diary (Roznamcha) and CrPC s.155 non-cognizable entries'),
  ('fir.record_register',    'Enter approved FIR details into the station FIR register book'),
  ('fir.view',               'View the FIR register'),
  ('property.record',        'Record police and case property items in Register No. XIX'),
  ('incident.review',        'Review reported complaints (open case, duplicate, s.155, invalid)'),
  ('fir.register',           'Authorize and register an FIR under CrPC s.154'),
  ('case.assign',            'Assign an Investigation Officer to a case'),
  ('case.reassign',          'Reassign an Investigation Officer across station, sub-division, or district'),
  ('case.status',            'Update case workflow status at command level'),
  ('case.close',             'Close or reopen a case after a recorded final outcome'),
  ('summons.approve',        'Approve and oversee station summons'),
  ('finalreport.forward',    'Forward an IO''s s.173 final report to the SDPO for review'),
  ('custody.supervise',      'Oversee lock-up custody, deadlines, and Magistrate orders'),
  ('workload.view',          'View officer caseload and workload distribution'),
  ('station.read',           'Read access across all operational records of own police station'),
  ('case.update_diary',      'Write investigation diary updates on assigned cases'),
  ('statement.record',       'Record CrPC s.161 statements on assigned cases'),
  ('evidence.collect',       'Collect physical evidence on assigned cases'),
  ('summons.issue',          'Issue summons and record outcomes on assigned cases'),
  ('suspect.identify',       'Identify and link suspects on assigned cases'),
  ('arrest.record',          'Record arrest of a suspect on assigned cases'),
  ('remand.apply',           'Apply for and record Magistrate physical remand on assigned cases'),
  ('finalreport.prepare',    'Prepare s.173 final report (Challan, Untraced, Cancellation Recommended) on assigned cases'),
  ('hearing.record',         'Schedule court hearings and record court outcomes on assigned cases'),
  ('bail.record',            'Record court bail applications and court bail decisions on assigned cases'),
  ('case.link',              'Link related cases for IO coordination without merging FIRs'),
  ('custody.record_entry',   'Record suspect lock-up entry in custody register'),
  ('custody.record_exit',    'Record suspect lock-up release or transfer to judicial custody'),
  ('custody.record_production','Record suspect production before a Magistrate (24h rule)'),
  ('custody.view_board',     'View lock-up custody board with 24-hour and 15-day clocks'),
  ('beat.report',            'Record Beat Officer field patrol notes for an area'),
  ('hotspots.area',          'View crime hotspots for own beat area'),
  ('analytics.area',         'View crime analytics for own beat area'),
  ('evidence.custody',       'Handle evidence chain of custody transfers and dispositions'),
  ('subdivision.read',       'Read access across every police station in own sub-division (circle)'),
  ('finalreport.review',     'Second-level SDPO (DSP+) review of SHO-forwarded final reports'),
  ('analytics.station',      'View crime analytics for own police station'),
  ('hotspots.station',       'View crime hotspots for own police station'),
  ('analytics.subdivision',  'View crime analytics across own sub-division'),
  ('hotspots.subdivision',   'View crime hotspots across own sub-division'),
  ('district.read',          'Read access across the entire district'),
  ('finalreport.approve',    'SP-level final approval of SDPO-reviewed final reports'),
  ('team.create',            'Constitute a Specialized Team or JIT for High/Critical priority cases'),
  ('analytics.district',     'View district-wide crime analytics'),
  ('hotspots.district',      'View district-wide crime hotspots'),
  ('audit.view',             'Read-only access to the immutable audit log'),
  ('admin.officers',         'Manage officer directory records'),
  ('admin.ranks',            'Manage police ranks reference data'),
  ('admin.designations',     'Assign and end officer designations with history'),
  ('admin.stations',         'Manage police stations'),
  ('admin.subdivisions',     'Manage sub-divisions / circles'),
  ('admin.users',            'Manage system user accounts')
) AS v(code, description)
WHERE NOT EXISTS (SELECT 1 FROM dbo.permissions p WHERE p.code = v.code);
GO

-- 3. Seed EXACT permission matrix into designation_permissions (idempotent)
;WITH matrix(desig_code, perm_code) AS (
  -- Front Desk Officer (Constable or HC)
  SELECT 'FDO', 'incident.report' UNION ALL
  SELECT 'FDO', 'incident.view_own' UNION ALL

  -- Station Clerk / Moharrir (HC or above)
  SELECT 'MOHARRIR', 'register.daily' UNION ALL
  SELECT 'MOHARRIR', 'fir.record_register' UNION ALL
  SELECT 'MOHARRIR', 'property.record' UNION ALL
  SELECT 'MOHARRIR', 'fir.view' UNION ALL

  -- Duty Officer (Constable or above, per shift) - CANNOT register FIR
  SELECT 'DO', 'incident.report' UNION ALL
  SELECT 'DO', 'incident.forward_urgent' UNION ALL
  SELECT 'DO', 'incident.view_today' UNION ALL
  SELECT 'DO', 'shift.handover' UNION ALL

  -- SHO (SI or above, normally Inspector) - keeps case.assign/reassign as override; IC_INV owns finalreport.forward
  SELECT 'SHO', 'incident.review' UNION ALL
  SELECT 'SHO', 'fir.register' UNION ALL
  SELECT 'SHO', 'case.assign' UNION ALL
  SELECT 'SHO', 'case.reassign' UNION ALL
  SELECT 'SHO', 'case.status' UNION ALL
  SELECT 'SHO', 'case.close' UNION ALL
  SELECT 'SHO', 'summons.approve' UNION ALL
  SELECT 'SHO', 'custody.supervise' UNION ALL
  SELECT 'SHO', 'workload.view' UNION ALL
  SELECT 'SHO', 'station.read' UNION ALL
  SELECT 'SHO', 'fir.view' UNION ALL
  SELECT 'SHO', 'analytics.station' UNION ALL
  SELECT 'SHO', 'hotspots.station' UNION ALL
  SELECT 'SHO', 'case.link' UNION ALL
  SELECT 'SHO', 'bail.record' UNION ALL

  -- Investigation Officer (ASI+; SI+ serious; Inspector+/JIT Murder) - only on assigned cases
  SELECT 'IO', 'case.update_diary' UNION ALL
  SELECT 'IO', 'statement.record' UNION ALL
  SELECT 'IO', 'evidence.collect' UNION ALL
  SELECT 'IO', 'summons.issue' UNION ALL
  SELECT 'IO', 'suspect.identify' UNION ALL
  SELECT 'IO', 'arrest.record' UNION ALL
  SELECT 'IO', 'remand.apply' UNION ALL
  SELECT 'IO', 'finalreport.prepare' UNION ALL
  SELECT 'IO', 'hearing.record' UNION ALL
  SELECT 'IO', 'bail.record' UNION ALL
  SELECT 'IO', 'case.link' UNION ALL

  -- Custody Duty Officer (HC or above) - lock-up ONLY, nothing else
  SELECT 'CDO', 'custody.record_entry' UNION ALL
  SELECT 'CDO', 'custody.record_exit' UNION ALL
  SELECT 'CDO', 'custody.record_production' UNION ALL
  SELECT 'CDO', 'custody.view_board' UNION ALL

  -- Beat Officer (Constable or above) - own area ONLY, cannot touch cases
  SELECT 'BEAT', 'beat.report' UNION ALL
  SELECT 'BEAT', 'hotspots.area' UNION ALL
  SELECT 'BEAT', 'analytics.area' UNION ALL

  -- Evidence Custodian (existing Member C procedures only)
  SELECT 'EC', 'evidence.custody' UNION ALL

  -- SDPO (DSP) - Operations Wing sub-division command (case summaries only; no investigation actions)
  SELECT 'SDPO', 'subdivision.read' UNION ALL
  SELECT 'SDPO', 'workload.view' UNION ALL
  SELECT 'SDPO', 'fir.view' UNION ALL
  SELECT 'SDPO', 'analytics.subdivision' UNION ALL
  SELECT 'SDPO', 'hotspots.subdivision' UNION ALL

  -- SP Investigation (SP) - Investigation Wing command: finalreport.review, finalreport.approve, case.reassign, case.close, team.create
  SELECT 'SP_INV', 'district.read' UNION ALL
  SELECT 'SP_INV', 'subdivision.read' UNION ALL
  SELECT 'SP_INV', 'finalreport.review' UNION ALL
  SELECT 'SP_INV', 'finalreport.approve' UNION ALL
  SELECT 'SP_INV', 'case.reassign' UNION ALL
  SELECT 'SP_INV', 'case.close' UNION ALL
  SELECT 'SP_INV', 'team.create' UNION ALL
  SELECT 'SP_INV', 'workload.view' UNION ALL
  SELECT 'SP_INV', 'fir.view' UNION ALL
  SELECT 'SP_INV', 'analytics.district' UNION ALL
  SELECT 'SP_INV', 'hotspots.district' UNION ALL

  -- SP Operations (SP) - Operations Wing command (case summaries only; no investigation actions)
  SELECT 'SP_OPS', 'district.read' UNION ALL
  SELECT 'SP_OPS', 'subdivision.read' UNION ALL
  SELECT 'SP_OPS', 'workload.view' UNION ALL
  SELECT 'SP_OPS', 'fir.view' UNION ALL
  SELECT 'SP_OPS', 'analytics.district' UNION ALL
  SELECT 'SP_OPS', 'hotspots.district' UNION ALL

  -- DPO / CPO (DIG/SSP) - district-wide read-only oversight
  SELECT 'CPO', 'district.read' UNION ALL
  SELECT 'CPO', 'analytics.district' UNION ALL
  SELECT 'CPO', 'hotspots.district' UNION ALL
  SELECT 'CPO', 'workload.view' UNION ALL
  SELECT 'CPO', 'audit.view' UNION ALL
  SELECT 'CPO', 'fir.view' UNION ALL

  -- Administrator - system administration only, no case actions
  SELECT 'ADMIN', 'admin.officers' UNION ALL
  SELECT 'ADMIN', 'admin.ranks' UNION ALL
  SELECT 'ADMIN', 'admin.designations' UNION ALL
  SELECT 'ADMIN', 'admin.stations' UNION ALL
  SELECT 'ADMIN', 'admin.subdivisions' UNION ALL
  SELECT 'ADMIN', 'admin.users' UNION ALL
  SELECT 'ADMIN', 'audit.view' UNION ALL

  -- Auditor - read-only everywhere including audit log
  SELECT 'AUDIT', 'district.read' UNION ALL
  SELECT 'AUDIT', 'audit.view' UNION ALL
  SELECT 'AUDIT', 'fir.view' UNION ALL
  SELECT 'AUDIT', 'analytics.district' UNION ALL
  SELECT 'AUDIT', 'hotspots.district' UNION ALL
  SELECT 'AUDIT', 'workload.view'
)
INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM matrix m
JOIN dbo.designations d ON d.short_code = m.desig_code
JOIN dbo.permissions  p ON p.code = m.perm_code
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.designation_permissions dp
  WHERE dp.designation_id = d.designation_id AND dp.permission_id = p.permission_id);

-- Idempotent cleanup: ensure Operations command & SHO do not retain revoked investigation permissions on re-runs
DELETE dp
FROM dbo.designation_permissions dp
JOIN dbo.designations d ON d.designation_id = dp.designation_id
JOIN dbo.permissions  p ON p.permission_id  = dp.permission_id
WHERE (d.short_code = 'SDPO'   AND p.code IN ('finalreport.review', 'case.reassign', 'case.close'))
   OR (d.short_code = 'SP_OPS' AND p.code IN ('finalreport.review', 'finalreport.approve', 'team.create', 'case.reassign', 'case.close'))
   OR (d.short_code = 'SHO'    AND p.code IN ('finalreport.forward'));
GO

-- 4. Fix ranks to fit real Punjab Police positions (an SHO is an Inspector, NOT an SP!)
-- Step 4a: Update chain of command first so no rank violation occurs when lowering officer 1 to Inspector (5) and officer 2 to SI (4)
UPDATE dbo.officers SET reports_to_officer_id = 16 WHERE officer_id IN (9, 11); -- Inspectors Admin/Auditor report to SDPO City (DSP 6 > 5)
UPDATE dbo.officers SET reports_to_officer_id = 15 WHERE officer_id = 1;        -- Tariq Mahmood (SHO Gulberg) reports to SDPO Cantt (DSP 6 > 5)
UPDATE dbo.officers SET rank_id = 4, reports_to_officer_id = 1 WHERE officer_id = 2; -- Ayesha Khan: SI (4), IO Gulberg -> reports to SHO Tariq (5)
UPDATE dbo.officers SET reports_to_officer_id = 1 WHERE officer_id IN (3, 4);   -- Bilal (SI 4) & Hina (SI 4) -> report to SHO Tariq (5)
UPDATE dbo.officers SET rank_id = 5, branch = 'Operations' WHERE officer_id = 1; -- Tariq Mahmood: Inspector (5), SHO Gulberg!
UPDATE dbo.officers SET branch = 'Investigation' WHERE officer_id = 5;          -- Imran Sheikh: SP (7), SP Investigation!
UPDATE dbo.officers SET branch = 'Investigation', reports_to_officer_id = 15 WHERE officer_id = 18; -- Inspector Kashif Nawaz: Senior Inspector IO at Gulberg
UPDATE dbo.officers SET reports_to_officer_id = 1 WHERE officer_id = 19;        -- HC Muhammad Irfan reports to SHO Tariq (5)
GO

-- Step 4b: Add additional realistic Gulberg / Lahore officers (53..56) for Duty Officer, Custody Duty Officer, Beat Officer, SP Operations
SET IDENTITY_INSERT dbo.officers ON;
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 53)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch)
  VALUES (53, 1, 2, 1, 'HC Kamran Saeed',        'GB-1008', 'Active', 'Operations');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 54)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch)
  VALUES (54, 1, 2, 1, 'HC Javed Iqbal',         'GB-1009', 'Active', 'Operations');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 55)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch)
  VALUES (55, 1, 1, 1, 'Constable Salman Tariq', 'GB-1010', 'Active', 'Operations');
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 56)
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch)
  VALUES (56, 2, 7, 13,'SP Tahir Abbas',         'LHR-SP-02','Active','Operations');
SET IDENTITY_INSERT dbo.officers OFF;
GO

-- Step 4c: Make Tariq Mahmood (officer 1, Inspector) the current SHO of Station 1 (Gulberg)
UPDATE dbo.police_stations SET sho_officer_id = 1 WHERE station_id = 1;
UPDATE dbo.cases SET sho_officer_id = 1 WHERE sho_officer_id = 18;
UPDATE dbo.station_postings SET to_date = '2026-01-16' WHERE station_id = 1 AND post = 'SHO' AND officer_id = 18 AND to_date IS NULL;
IF NOT EXISTS (SELECT 1 FROM dbo.station_postings WHERE station_id = 1 AND post = 'SHO' AND officer_id = 1 AND to_date IS NULL)
  INSERT INTO dbo.station_postings (officer_id, station_id, post, from_date, to_date) VALUES (1, 1, 'SHO', '2026-01-17', NULL);

-- Update seeded final reports 1 and 2 (and any others checked by officer 1) to be reviewed by a real SDPO (DSP)
UPDATE dbo.final_reports SET checked_by = 14 WHERE case_id = 3 AND checked_by = 1;
UPDATE dbo.final_reports SET checked_by = 16 WHERE case_id = 5 AND checked_by = 1;
UPDATE dbo.final_reports SET checked_by = 15 WHERE checked_by = 1;

-- Update seeded case_teams SP approval from officer 1 (now Inspector SHO) to officer 5 (SP Investigation)
UPDATE dbo.case_teams SET sp_approved_by = 5 WHERE sp_approved_by = 1;
UPDATE dbo.case_teams SET sho_approved_by = 1 WHERE sho_approved_by = 18 AND case_id IN (
  SELECT ci.case_id FROM dbo.case_incidents ci JOIN dbo.incidents i ON i.incident_id = ci.incident_id WHERE i.station_id = 1);
GO

-- 5. Align current officer_designations to exact Punjab Police positions (preserve history, never delete!)
-- Officer 1 (Tariq Mahmood): archive prior SP Investigation row, assign SHO of Gulberg (Station 1)
IF EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 1 AND designation_id = 6 AND is_current = 1)
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE officer_id = 1 AND designation_id = 6 AND is_current = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 1 AND designation_id = 3 AND is_current = 1)
BEGIN
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE station_id = 1 AND designation_id = 3 AND is_current = 1;
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (1, 3, 1, 2, 1, '2026-01-17', 1, 15, 'Inspector Tariq Mahmood posted as SHO Gulberg Police Station');
END;

-- Officer 18 (Inspector Kashif Nawaz): Senior Inspector IO at Gulberg
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 18 AND designation_id = 4 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (18, 4, 1, 2, 1, '2026-01-17', 1, 15, 'Senior Inspector Investigation Officer, Gulberg');

-- Officer 5 (Imran Sheikh): SP Investigation (archive SP Operations if current)
IF EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 5 AND designation_id = 7 AND is_current = 1)
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE officer_id = 5 AND designation_id = 7 AND is_current = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 5 AND designation_id = 6 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (5, 6, NULL, NULL, 1, '2026-01-17', 1, 13, 'SP Investigation Lahore');

-- Officer 56 (SP Tahir Abbas): SP Operations
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 56 AND designation_id = 7 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (56, 7, NULL, NULL, 1, '2026-01-17', 1, 13, 'SP Operations Lahore');

-- Officer 3 (Bilal Ahmed): Evidence Custodian at Gulberg
IF EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 3 AND designation_id = 4 AND is_current = 1)
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE officer_id = 3 AND designation_id = 4 AND is_current = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 3 AND designation_id = 13 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (3, 13, 1, 2, 1, '2026-01-17', 1, 1, 'Evidence Custodian (Malkhana), Gulberg');

-- Officer 11 (Zainab Iqbal): Auditor (district-wide read-only)
IF EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 11 AND designation_id = 4 AND is_current = 1)
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE officer_id = 11 AND designation_id = 4 AND is_current = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 11 AND designation_id = 14 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (11, 14, NULL, NULL, 1, '2026-01-17', 1, 13, 'District Auditor, Lahore');

-- Officer 20 (Constable Rizwan Ali): Front Desk Officer ONLY (archive old Moharrir row since Moharrir requires HC+)
IF EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 20 AND designation_id = 1 AND is_current = 1)
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE officer_id = 20 AND designation_id = 1 AND is_current = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 20 AND designation_id = 10 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (20, 10, 1, 2, 1, '2026-01-17', 1, 1, 'Front Desk Constable, Gulberg');

-- Officer 40 (Constable Naeem Akhtar, Shalimar): Front Desk Officer (Constable rank = 1)
IF EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 40 AND designation_id = 1 AND is_current = 1)
  UPDATE dbo.officer_designations SET is_current = 0, to_date = '2026-01-16' WHERE officer_id = 40 AND designation_id = 1 AND is_current = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 40 AND designation_id = 10 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (40, 10, 7, 4, 1, '2026-01-17', 1, 37, 'Front Desk Constable, Shalimar');

-- Officer 19 (HC Muhammad Irfan, Gulberg): DUAL POSITION — Front Desk Officer (10) AND Station Clerk / Moharrir (1)!
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 19 AND designation_id = 10 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (19, 10, 1, 2, 1, '2026-01-17', 1, 1, 'Dual duty: Front Desk Officer + Station Clerk / Moharrir, Gulberg');

-- Officers 53, 54, 55: Duty Officer, Custody Duty Officer, Beat Officer (Area 1 = Gulberg)
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 53 AND designation_id = 2 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (53, 2, 1, 2, 1, '2026-01-17', 1, 1, 'Shift Duty Officer, Gulberg');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 54 AND designation_id = 11 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, is_current, assigned_by, note)
  VALUES (54, 11, 1, 2, 1, '2026-01-17', 1, 1, 'Custody (Lock-Up) Duty Officer, Gulberg');
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations WHERE officer_id = 55 AND designation_id = 12 AND is_current = 1)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, area_id, from_date, is_current, assigned_by, note)
  VALUES (55, 12, 1, 2, 1, 1, '2026-01-17', 1, 1, 'Beat Officer assigned to Beat Area 1 (Gulberg)');
GO

-- 6. Align demo user_accounts (all password Pass@1234)
-- Keep existing accounts working & match exact requested demo roster
UPDATE dbo.user_accounts SET role_id = 2 WHERE username = 'tariq.mahmood'; -- SHO Gulberg (Inspector)
UPDATE dbo.user_accounts SET role_id = 8 WHERE username = 'imran.sheikh';  -- SP Investigation (SP)
UPDATE dbo.user_accounts SET role_id = 3 WHERE username = 'ayesha.khan';   -- IO Gulberg (SI)
UPDATE dbo.user_accounts SET role_id = 4 WHERE username = 'bilal.ahmed';   -- Evidence Custodian (SI)
UPDATE dbo.user_accounts SET role_id = 1 WHERE username = 'nadia.hussain'; -- Administrator
UPDATE dbo.user_accounts SET role_id = 5 WHERE username = 'zainab.iqbal';  -- Auditor
UPDATE dbo.user_accounts SET role_id = 3 WHERE username = 'sho.gulberg';   -- Officer 18 is now Senior Inspector IO at Gulberg

DECLARE @pw VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', 'Pass@1234'), 2);
INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, is_active)
SELECT v.officer_id, v.role_id, v.username, @pw, 1
FROM (VALUES
  (20, 6, 'fdo.gulberg'),       -- Constable: Front Desk Officer
  (19, 6, 'clerk.gulberg'),     -- Head Constable: Front Desk + Station Clerk / Moharrir (dual position!)
  (53, 6, 'do.gulberg'),        -- Head Constable: Duty Officer
  (54, 6, 'custody.gulberg'),   -- Head Constable: Custody Duty Officer
  (55, 6, 'beat.gulberg'),      -- Constable: Beat Officer (Gulberg area)
  (56, 8, 'sp.operations')      -- SP: SP Operations
) AS v(officer_id, role_id, username)
WHERE NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua WHERE ua.username = v.username);
GO

-- 7. Seed rich live operational data so EVERY position dashboard looks alive
-- 7a. Today's incidents at Gulberg (for Duty Officer today-by-hour, Front Desk own complaints, SHO pending review)
IF NOT EXISTS (SELECT 1 FROM dbo.incidents WHERE CAST(reported_at AS DATE) = CAST(SYSDATETIME() AS DATE) AND station_id = 1)
BEGIN
  DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
  INSERT INTO dbo.incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at, complaint_summary, is_cognizable, is_urgent, urgent_marked_by, urgent_note, urgent_marked_at) VALUES
  (1, 1,  1, 1, 20, 1, DATEADD(HOUR, -3, @now), DATEADD(HOUR, -2, @now), 'Mobile phone snatched outside Liberty Market parking lot.', 1, 0, NULL, NULL, NULL),
  (2, 2,  1, 1, 19, 3, DATEADD(HOUR, -2, @now), DATEADD(HOUR, -1, @now), 'Armed motorcycle snatching reported near MM Alam Road restaurant.', 1, 1, 53, 'Armed suspects fled toward Main Boulevard; SHO attention requested immediately.', DATEADD(MINUTE, -45, @now)),
  (6, 29, 1, 1, 53, 6, DATEADD(HOUR, -4, @now), DATEADD(HOUR, -3, @now), 'Honda CD-70 stolen from Hafeez Centre basement parking.', 1, 1, 53, 'CCTV footage still live on shop DVR; urgent IO dispatch advised.', DATEADD(HOUR, -2, @now)),
  (3, 4,  1, 1, 20, 7, DATEADD(HOUR, -5, @now), DATEADD(HOUR, -4, @now), 'Shopkeeper dispute escalated into scuffle at Garden Town Block B.', 0, 0, NULL, NULL, NULL);
END;
GO

-- 7b. Mark early Gulberg FIRs as entered in the FIR Register Book, leaving newer ones awaiting Station Clerk entry
UPDATE dbo.firs
SET register_recorded_by = 19,
    register_recorded_at = DATEADD(HOUR, 1, registered_at),
    register_book_no = CONCAT('FIR-REG-GB-', fir_year, '-', RIGHT('000' + CAST(fir_no AS VARCHAR(4)), 3))
WHERE station_id = 1 AND fir_no <= 2 AND register_recorded_by IS NULL;
GO

-- 7c. Beat Officer field reports (Gulberg & other Lahore areas)
IF NOT EXISTS (SELECT 1 FROM dbo.beat_reports)
BEGIN
  DECLARE @td DATE = CAST(SYSDATETIME() AS DATE);
  INSERT INTO dbo.beat_reports (area_id, station_id, officer_id, report_date, patrol_summary, risk_level) VALUES
  (1, 1, 55, @td,               'Evening foot patrol around Liberty Market and Main Boulevard; lighting dim near rear parking.', 'High'),
  (1, 1, 55, DATEADD(DAY,-1,@td),'Met shopkeepers association on MM Alam Road; two private guards deployed after 20:00.', 'Medium'),
  (1, 1, 55, DATEADD(DAY,-3,@td),'Checked CCTV coverage at Hafeez Centre entry gates; 3 cameras operational.', 'Low'),
  (2, 1, 55, DATEADD(DAY,-4,@td),'Routine morning patrol in Garden Town Block B commercial lane; all calm.', 'Low'),
  (3, 2, 22, DATEADD(DAY,-2,@td),'Patrolled Link Road Market Model Town during rush hours; motorcycle parking checked.', 'Medium'),
  (6, 4, 28, DATEADD(DAY,-1,@td),'Night patrol Y-Block DHA Phase 3 commercial; suspicious unregistered bike logged.', 'High');
END;
GO

-- 7d. Station Clerk / Moharrir police & case property records (Register No. XIX)
IF NOT EXISTS (SELECT 1 FROM dbo.case_property_records)
BEGIN
  INSERT INTO dbo.case_property_records (station_id, case_id, item_description, quantity, property_type, malkhana_no, recorded_by, status) VALUES
  (1, 1,    'Sealed CCTV DVR hard drive (1TB Western Digital) from Liberty Market', 1, 'Case Property',    'MK-GB-2026-001', 19, 'In Malkhana'),
  (1, 1,    'Iron pry bar recovered from shop shutter entrance',                    1, 'Case Property',    'MK-GB-2026-002', 19, 'In Malkhana'),
  (1, 2,    'Recovered wallet and damaged mobile phone (Samsung A34)',              2, 'Stolen Recovered', 'MK-GB-2026-003', 19, 'Produced in Court'),
  (1, NULL, 'Unclaimed Honda 125 motorcycle found parked outside Gulberg III park', 1, 'Unclaimed',        'MK-GB-2026-004', 19, 'In Malkhana'),
  (1, NULL, 'Station wireless handheld sets (Motorola VHF) issued to beat patrol',  4, 'Police Store',     'MK-GB-2026-005', 19, 'In Malkhana'),
  (2, 3,    'Window latch exhibit with lifted latent prints',                       1, 'Case Property',    'MK-MT-2026-001', 22, 'Produced in Court'),
  (2, 4,    'Shop CCTV USB backup of Link Road assault',                            1, 'Case Property',    'MK-MT-2026-002', 22, 'In Malkhana'),
  (4, NULL, 'Recovered gold ring awaiting owner verification',                      1, 'Stolen Recovered', 'MK-DF-2026-001', 28, 'In Malkhana');
END;
GO

-- 7e. Duty Officer shift handover notes
IF NOT EXISTS (SELECT 1 FROM dbo.duty_handover_notes)
BEGIN
  INSERT INTO dbo.duty_handover_notes (station_id, shift_name, officer_id, note) VALUES
  (1, 'Morning', 53, 'Handed over 1 suspect in Gulberg lock-up (Case 2, within 24h window). 2 urgent complaints flagged for SHO Tariq Mahmood.'),
  (1, 'Evening', 53, 'Increased mobile patrol requested near MM Alam Road and Hafeez Centre between 19:00 and 23:00.'),
  (1, 'Night',   53, 'All station arms and wireless sets tallied with Moharrir HC Muhammad Irfan; no pending lock-up medical issues.'),
  (3, 'Morning', 24, 'Routine bazaar duty deployed at Anarkali food street; 1 non-cognizable quarrel referred to Daily Register.');
END;
GO

-- 7f. Seed final report queue items on Lahore seeded cases (case_id > 8) so SHO, SDPO, and SP dashboards all have live queues
-- without disturbing legacy cases 1..8 used by earlier tests.
DECLARE @c_sho INT, @c_sdpo INT, @c_sp INT, @io_sho INT, @io_sdpo INT, @io_sp INT;

-- 1) Waiting SHO Gulberg forward (station 1, open case > 8)
SELECT TOP 1 @c_sho = c.case_id, @io_sho = ca.officer_id
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i ON i.incident_id = ci.incident_id
JOIN dbo.case_assignments ca ON ca.case_id = c.case_id AND ca.assignment_type = 'Primary' AND ca.end_date IS NULL
WHERE c.case_id > 8 AND i.station_id = 1 AND c.status_id <> 5
  AND NOT EXISTS (SELECT 1 FROM dbo.final_reports fr WHERE fr.case_id = c.case_id AND fr.is_current = 1)
ORDER BY c.case_id;

IF @c_sho IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = @c_sho AND is_current = 1)
  INSERT INTO dbo.final_reports (case_id, report_type, prepared_by, prepared_at, summary, is_current)
  VALUES (@c_sho, 'Untraced', @io_sho, DATEADD(HOUR, -10, SYSDATETIME()),
          'IO completed scene inquiry and witness statements; submitted s.173 report awaiting SHO Gulberg forwarding.', 1);

-- 2) Forwarded by SHO Gulberg, waiting SDPO Cantt review (station 1, different open case > 8)
SELECT TOP 1 @c_sdpo = c.case_id, @io_sdpo = ca.officer_id
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i ON i.incident_id = ci.incident_id
JOIN dbo.case_assignments ca ON ca.case_id = c.case_id AND ca.assignment_type = 'Primary' AND ca.end_date IS NULL
WHERE c.case_id > 8 AND c.case_id <> ISNULL(@c_sho, -1) AND i.station_id = 1 AND c.status_id <> 5
  AND NOT EXISTS (SELECT 1 FROM dbo.final_reports fr WHERE fr.case_id = c.case_id AND fr.is_current = 1)
ORDER BY c.case_id;

IF @c_sdpo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = @c_sdpo AND is_current = 1)
  INSERT INTO dbo.final_reports (case_id, report_type, prepared_by, prepared_at, summary, forwarded_by, forwarded_at, is_current)
  VALUES (@c_sdpo, 'Cancellation Recommended', @io_sdpo, DATEADD(HOUR, -18, SYSDATETIME()),
          'Inquiry found dispute civil in nature; forwarded by SHO Gulberg to SDPO Cantt Circle for DSP review.',
          1, DATEADD(HOUR, -6, SYSDATETIME()), 1);

-- 3) Reviewed by SDPO Cantt, waiting SP Investigation / SP Operations final approval
SELECT TOP 1 @c_sp = c.case_id, @io_sp = ca.officer_id
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i ON i.incident_id = ci.incident_id
JOIN dbo.case_assignments ca ON ca.case_id = c.case_id AND ca.assignment_type = 'Primary' AND ca.end_date IS NULL
WHERE c.case_id > 8 AND c.case_id NOT IN (ISNULL(@c_sho, -1), ISNULL(@c_sdpo, -1)) AND i.station_id = 1 AND c.status_id <> 5
  AND NOT EXISTS (SELECT 1 FROM dbo.final_reports fr WHERE fr.case_id = c.case_id AND fr.is_current = 1)
ORDER BY c.case_id;

IF @c_sp IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = @c_sp AND is_current = 1)
  INSERT INTO dbo.final_reports (case_id, report_type, prepared_by, prepared_at, summary, forwarded_by, forwarded_at, checked_by, checked_at, is_current)
  VALUES (@c_sp, 'Untraced', @io_sp, DATEADD(HOUR, -30, SYSDATETIME()),
          'Investigation file verified by SDPO Cantt Circle; submitted for SP district approval prior to Magistrate filing.',
          1, DATEADD(HOUR, -20, SYSDATETIME()), 15, DATEADD(HOUR, -8, SYSDATETIME()), 1);
GO
