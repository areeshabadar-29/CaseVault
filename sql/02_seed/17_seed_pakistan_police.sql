-- 17_seed_pakistan_police.sql  (Phase 10, Member B)
-- Idempotent seed for the Pakistani (Punjab) district police structure (Lahore District):
--   - Extends ranks 1..11 with short_code & is_gazetted
--   - Updates roles (SHO replaces Station Commander; adds Reporting Officer, SDPO, SP, DPO/CPO)
--   - Adds serious crime categories & additional PPC / ATA legal sections
--   - Adds full Pakistani case statuses alongside existing IDs 1..6
--   - Seeds Lahore District -> 4 Sub-Divisions -> 10 Police Stations -> 52 Officers (3-5 per station + circle/district command)
--   - Seeds 9 Designations + Officer Designation history (is_current) + Station Postings (1 current SHO per station)
--   - Seeds real Lahore Areas & Locations with accurate latitude / longitude
--   - Seeds user accounts for every role (demo password: Pass@1234)
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Populate short_code and is_gazetted on existing 11 ranks (keep existing rank_ids 1..11)
UPDATE dbo.ranks SET short_code = 'CONST',   is_gazetted = 0 WHERE rank_id = 1;
UPDATE dbo.ranks SET short_code = 'HC',      is_gazetted = 0 WHERE rank_id = 2;
UPDATE dbo.ranks SET short_code = 'ASI',     is_gazetted = 0 WHERE rank_id = 3;
UPDATE dbo.ranks SET short_code = 'SI',      is_gazetted = 0 WHERE rank_id = 4;
UPDATE dbo.ranks SET short_code = 'INSP',    is_gazetted = 0 WHERE rank_id = 5;
UPDATE dbo.ranks SET short_code = 'DSP',     is_gazetted = 1 WHERE rank_id = 6;
UPDATE dbo.ranks SET short_code = 'SP',      is_gazetted = 1 WHERE rank_id = 7;
UPDATE dbo.ranks SET short_code = 'SSP',     is_gazetted = 1 WHERE rank_id = 8;
UPDATE dbo.ranks SET short_code = 'DIG',     is_gazetted = 1 WHERE rank_id = 9;
UPDATE dbo.ranks SET short_code = 'ADDL_IG', is_gazetted = 1 WHERE rank_id = 10;
UPDATE dbo.ranks SET short_code = 'IG',      is_gazetted = 1 WHERE rank_id = 11;
GO

-- 2. Update existing roles & add Pakistani police app roles
UPDATE dbo.roles SET role_name = 'Administrator', description = 'Manages accounts, stations, ranks and designations' WHERE role_id = 1;
UPDATE dbo.roles SET role_name = 'SHO',           description = 'Station House Officer: oversees FIR registration, assigns IOs, forwards final reports and manages own station' WHERE role_id = 2;
UPDATE dbo.roles SET description = 'Conducts assigned investigations, s.161 statements, evidence collection, arrests and prepares final reports' WHERE role_id = 3;
UPDATE dbo.roles SET description = 'Handles evidence custody, chain of transfers and dispositions' WHERE role_id = 4;
UPDATE dbo.roles SET description = 'Read-only oversight access across district records and audit trail' WHERE role_id = 5;

SET IDENTITY_INSERT dbo.roles ON;
IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = 6)
  INSERT INTO dbo.roles (role_id, role_name, description) VALUES (6, 'Reporting Officer', 'Muharrir / Duty Officer: records complaints, daily register entries and drafts FIRs');
IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = 7)
  INSERT INTO dbo.roles (role_id, role_name, description) VALUES (7, 'SDPO', 'DSP heading a sub-division (circle): views circle stations, reviews final reports and can close cases');
IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = 8)
  INSERT INTO dbo.roles (role_id, role_name, description) VALUES (8, 'SP', 'SP Investigation / Operations: district-wide visibility, approves JITs/case teams and reviews final reports');
IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = 9)
  INSERT INTO dbo.roles (role_id, role_name, description) VALUES (9, 'DPO/CPO', 'District / City Police Officer (CCPO Lahore): district-wide command oversight, analytics and hotspots');
SET IDENTITY_INSERT dbo.roles OFF;
GO

-- 3. Crime categories: update existing 1..6 and add serious categories 7..10
UPDATE dbo.crime_categories SET is_serious = 0, min_io_rank_level = 3 WHERE category_id BETWEEN 1 AND 6;
SET IDENTITY_INSERT dbo.crime_categories ON;
IF NOT EXISTS (SELECT 1 FROM dbo.crime_categories WHERE category_id = 7)
  INSERT INTO dbo.crime_categories (category_id, category_name, description, is_serious, min_io_rank_level)
  VALUES (7, 'Murder', 'Intentional homicide (Qatl-e-amd, PPC 302); requires Inspector+ or approved JIT', 1, 5);
IF NOT EXISTS (SELECT 1 FROM dbo.crime_categories WHERE category_id = 8)
  INSERT INTO dbo.crime_categories (category_id, category_name, description, is_serious, min_io_rank_level)
  VALUES (8, 'Kidnapping', 'Kidnapping or abduction (PPC 365); requires SI or above', 1, 4);
IF NOT EXISTS (SELECT 1 FROM dbo.crime_categories WHERE category_id = 9)
  INSERT INTO dbo.crime_categories (category_id, category_name, description, is_serious, min_io_rank_level)
  VALUES (9, 'Terrorism', 'Acts of terrorism under Anti-Terrorism Act; requires SI or above / JIT', 1, 4);
IF NOT EXISTS (SELECT 1 FROM dbo.crime_categories WHERE category_id = 10)
  INSERT INTO dbo.crime_categories (category_id, category_name, description, is_serious, min_io_rank_level)
  VALUES (10, 'Sexual Offence', 'Serious sexual offence (PPC 376); requires SI or above', 1, 4);
SET IDENTITY_INSERT dbo.crime_categories OFF;
GO

-- 4. Additional Pakistani legal sections (keep existing 1..8)
SET IDENTITY_INSERT dbo.legal_sections ON;
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 9)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (9, 'PPC', '365', 'Kidnapping or abducting with intent to wrongfully confine', 1, 0);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 10)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (10, 'PPC', '376', 'Punishment for rape / serious sexual offence', 1, 0);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 11)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (11, 'Other', 'ATA-7', 'Act of terrorism (Anti-Terrorism Act s.7)', 1, 0);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 12)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (12, 'PPC', '337-A', 'Shajjah / physical hurt during assault', 1, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 13)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (13, 'PPC', '380', 'Theft in dwelling house or shop', 1, 0);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 14)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (14, 'PPC', '506', 'Criminal intimidation (simple, non-cognizable)', 0, 1);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE section_id = 15)
  INSERT INTO dbo.legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES (15, 'PPC', '323', 'Voluntarily causing simple hurt (non-cognizable)', 0, 1);
SET IDENTITY_INSERT dbo.legal_sections OFF;
GO

-- 5. Case statuses: keep existing 1..6 (5 = Closed) and add all 13 Pakistani workflow statuses
SET IDENTITY_INSERT dbo.case_statuses ON;
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 7)  INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (7,  'Complaint Submitted');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 8)  INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (8,  'Under Initial Review');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 9)  INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (9,  'FIR Registered');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 10) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (10, 'Investigation Assigned');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 11) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (11, 'Investigation In Progress');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 12) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (12, 'Suspect Identified');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 13) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (13, 'Arrested');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 14) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (14, 'Awaiting Court Proceedings');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 15) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (15, 'Bail Granted');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 16) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (16, 'Bail Rejected');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 17) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (17, 'Challan Submitted');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 18) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (18, 'Untraced');
IF NOT EXISTS (SELECT 1 FROM dbo.case_statuses WHERE status_id = 19) INSERT INTO dbo.case_statuses (status_id, status_name) VALUES (19, 'Cancellation Recommended');
SET IDENTITY_INSERT dbo.case_statuses OFF;
GO

-- 6. Seed Lahore District and 4 Sub-Divisions (Circles)
SET IDENTITY_INSERT dbo.districts ON;
IF NOT EXISTS (SELECT 1 FROM dbo.districts WHERE district_id = 1)
  INSERT INTO dbo.districts (district_id, district_name, province, headquarters_city)
  VALUES (1, 'Lahore', 'Punjab', 'Lahore');
SET IDENTITY_INSERT dbo.districts OFF;
GO

SET IDENTITY_INSERT dbo.sub_divisions ON;
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 1)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name) VALUES (1, 1, 'Model Town Circle');
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 2)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name) VALUES (2, 1, 'Cantt & Defence Circle');
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 3)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name) VALUES (3, 1, 'City & Civil Lines Circle');
IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = 4)
  INSERT INTO dbo.sub_divisions (sub_division_id, district_id, sub_division_name) VALUES (4, 1, 'Iqbal Town & Shalimar Circle');
SET IDENTITY_INSERT dbo.sub_divisions OFF;
GO

-- 7. Seed remaining 7 Lahore Police Stations (10 total: Gulberg, Model Town, Anarkali + 7 new)
SET IDENTITY_INSERT dbo.police_stations ON;
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 4)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (4, 'Defence Police Station', 'Y-Block Commercial, DHA Phase 3, Lahore', '042-35742004', 2);
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 5)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (5, 'Johar Town Police Station', 'Block G-1, Main Boulevard Johar Town, Lahore', '042-35312005', 1);
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 6)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (6, 'Iqbal Town Police Station', 'Main Boulevard, Allama Iqbal Town, Lahore', '042-37802006', 4);
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 7)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (7, 'Shalimar Police Station', 'GT Road, near Shalimar Gardens, Lahore', '042-36542007', 4);
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 8)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (8, 'Cantt Police Station', 'Sarwar Road, Lahore Cantonment', '042-36672008', 2);
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 9)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (9, 'Ravi Road Police Station', 'Main Ravi Road, near Timber Market, Lahore', '042-37722009', 3);
IF NOT EXISTS (SELECT 1 FROM dbo.police_stations WHERE station_id = 10)
  INSERT INTO dbo.police_stations (station_id, station_name, address, phone, sub_division_id)
  VALUES (10, 'Township Police Station', 'Sector B-1, College Road, Township, Lahore', '042-35112010', 1);
SET IDENTITY_INSERT dbo.police_stations OFF;

UPDATE dbo.police_stations SET sub_division_id = 2 WHERE station_id = 1; -- Gulberg
UPDATE dbo.police_stations SET sub_division_id = 1 WHERE station_id = 2; -- Model Town
UPDATE dbo.police_stations SET sub_division_id = 3 WHERE station_id = 3; -- Anarkali
GO

-- 8. Seed Master Designations (post held, separate from rank)
SET IDENTITY_INSERT dbo.designations ON;
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 1)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (1, 'Reporting Officer / Muharrir', 'RO', 'Station', 1, 'Records initial complaints, daily diary entries (s.155) and drafts FIRs');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 2)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (2, 'Duty Officer', 'DO', 'Station', 3, 'Superintends shift desk operations, records complaints and drafts FIRs');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 3)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (3, 'SHO', 'SHO', 'Station', 4, 'Station House Officer in charge of the police station (thana)');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 4)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (4, 'Investigation Officer', 'IO', 'Station', 3, 'Conducts investigation, s.161 statements, evidence, arrests and challan preparation');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 5)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (5, 'SDPO', 'SDPO', 'Sub-Division', 6, 'Sub-Divisional Police Officer (DSP) commanding a sub-division / circle');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 6)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (6, 'SP Investigation', 'SP_INV', 'District', 7, 'Superintendent of Police overseeing district criminal investigations and JITs');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 7)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (7, 'SP Operations', 'SP_OPS', 'District', 7, 'Superintendent of Police overseeing district operations and stations');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 8)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (8, 'DPO/CPO', 'CPO', 'District', 8, 'District / City Police Officer (CCPO in Lahore) commanding the district');
IF NOT EXISTS (SELECT 1 FROM dbo.designations WHERE designation_id = 9)
  INSERT INTO dbo.designations (designation_id, designation_name, short_code, scope_level, min_rank_level, description)
  VALUES (9, 'Administrator', 'ADMIN', 'System', NULL, 'System role managing user accounts, stations, ranks and designations');
SET IDENTITY_INSERT dbo.designations OFF;
GO

-- 9. Update branches on existing officers 1..12 and seed officers 13..52 (3-5 per station + circle/district command)
UPDATE dbo.officers SET branch = 'Investigation' WHERE officer_id IN (1, 2, 4, 6, 7, 10, 12);
UPDATE dbo.officers SET branch = 'Operations'    WHERE officer_id IN (3, 5, 8);
UPDATE dbo.officers SET branch = 'Administration' WHERE officer_id IN (9, 11);

SET IDENTITY_INSERT dbo.officers ON;
IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = 13)
BEGIN
  INSERT INTO dbo.officers (officer_id, station_id, rank_id, reports_to_officer_id, full_name, badge_number, duty_status, branch) VALUES
  -- District Command: CCPO Lahore (DIG)
  (13, 1, 9, NULL, 'Bilal Siddique Kamyana', 'LHR-CCPO-01', 'Active', 'Command'),

  -- 4 Circle SDPOs (DSP, rank 6, report to SP Operations officer 5)
  (14, 2, 6, 5, 'Rana Zahid Mehmood',     'LHR-SDPO-01', 'Active', 'Operations'),
  (15, 1, 6, 5, 'Mian Waqar Azeem',       'LHR-SDPO-02', 'Active', 'Operations'),
  (16, 3, 6, 5, 'Chaudhry Salman Haider', 'LHR-SDPO-03', 'Active', 'Operations'),
  (17, 6, 6, 5, 'Sardar Arslan Gondal',   'LHR-SDPO-04', 'Active', 'Operations'),

  -- Additional officers at Stations 1, 2, 3 (Dedicated SHO + Muharrir / Duty Officer / Constable)
  (18, 1, 5, 15, 'Inspector Kashif Nawaz',   'GB-1005', 'Active', 'Operations'),    -- SHO Gulberg
  (19, 1, 2, 18, 'HC Muhammad Irfan',        'GB-1006', 'Active', 'Operations'),    -- Muharrir Gulberg
  (20, 1, 1, 19, 'Constable Rizwan Ali',     'GB-1007', 'Active', 'Operations'),    -- Constable Gulberg
  (21, 2, 5, 14, 'Inspector Naveed Akram',   'MT-2005', 'Active', 'Operations'),    -- SHO Model Town
  (22, 2, 3, 21, 'ASI Zubair Hassan',        'MT-2006', 'Active', 'Operations'),    -- Muharrir Model Town
  (23, 3, 5, 16, 'Inspector Rashid Minhas',  'AN-3005', 'Active', 'Operations'),    -- SHO Anarkali
  (24, 3, 3, 23, 'ASI Tahira Yasmeen',       'AN-3006', 'Active', 'Operations'),    -- Duty Officer Anarkali

  -- Station 4: Defence (DHA) - 4 officers
  (25, 4, 5, 15, 'Inspector Sohail Abbas',   'DF-4001', 'Active', 'Operations'),    -- SHO Defence
  (26, 4, 4, 25, 'SI Hamza Gillani',         'DF-4002', 'Active', 'Investigation'), -- Senior IO
  (27, 4, 3, 26, 'ASI Umar Farooq',          'DF-4003', 'Active', 'Investigation'), -- Junior IO
  (28, 4, 2, 25, 'HC Shafqat Ali',           'DF-4004', 'Active', 'Operations'),    -- Muharrir

  -- Station 5: Johar Town - 4 officers
  (29, 5, 5, 14, 'Inspector Nasir Javed',    'JT-5001', 'Active', 'Operations'),    -- SHO Johar Town
  (30, 5, 4, 29, 'SI Adeel Shoukat',         'JT-5002', 'Active', 'Investigation'), -- Senior IO
  (31, 5, 3, 30, 'ASI Maryam Bibi',          'JT-5003', 'Active', 'Investigation'), -- Junior IO
  (32, 5, 2, 29, 'HC Sajid Mehmood',         'JT-5004', 'Active', 'Operations'),    -- Muharrir

  -- Station 6: Iqbal Town - 4 officers
  (33, 6, 5, 17, 'Inspector Khalid Pervaiz', 'IT-6001', 'Active', 'Operations'),    -- SHO Iqbal Town
  (34, 6, 4, 33, 'SI Faisal Nadeem',         'IT-6002', 'Active', 'Investigation'), -- Senior IO
  (35, 6, 3, 34, 'ASI Amjad Khan',           'IT-6003', 'Active', 'Investigation'), -- Junior IO
  (36, 6, 2, 33, 'HC Babar Shahzad',         'IT-6004', 'Active', 'Operations'),    -- Muharrir

  -- Station 7: Shalimar - 4 officers
  (37, 7, 5, 17, 'Inspector Ghulam Mustafa', 'SH-7001', 'Active', 'Operations'),    -- SHO Shalimar
  (38, 7, 4, 37, 'SI Shakeel Ahmed',         'SH-7002', 'Active', 'Investigation'), -- Senior IO
  (39, 7, 3, 38, 'ASI Rabia Kausar',         'SH-7003', 'Active', 'Investigation'), -- Junior IO
  (40, 7, 1, 37, 'Constable Naeem Akhtar',   'SH-7004', 'Active', 'Operations'),    -- Muharrir / RO

  -- Station 8: Cantt - 4 officers
  (41, 8, 5, 15, 'Inspector Mazhar Iqbal',   'CT-8001', 'Active', 'Operations'),    -- SHO Cantt
  (42, 8, 4, 41, 'SI Yasir Arafat',          'CT-8002', 'Active', 'Investigation'), -- Senior IO
  (43, 8, 3, 42, 'ASI Shahid Latif',         'CT-8003', 'Active', 'Investigation'), -- Junior IO
  (44, 8, 3, 41, 'ASI Rehana Parveen',       'CT-8004', 'Active', 'Operations'),    -- Duty Officer

  -- Station 9: Ravi Road - 4 officers
  (45, 9, 5, 16, 'Inspector Tanveer Ahmed',  'RR-9001', 'Active', 'Operations'),    -- SHO Ravi Road
  (46, 9, 4, 45, 'SI Waqas Bhatti',          'RR-9002', 'Active', 'Investigation'), -- Senior IO
  (47, 9, 3, 46, 'ASI Haroon Rasheed',       'RR-9003', 'Active', 'Investigation'), -- Junior IO
  (48, 9, 2, 45, 'HC Munir Hussain',         'RR-9004', 'Active', 'Operations'),    -- Muharrir

  -- Station 10: Township - 4 officers
  (49, 10, 5, 14, 'Inspector Atif Majeed',   'TW-1001', 'Active', 'Operations'),    -- SHO Township
  (50, 10, 4, 49, 'SI Danish Raza',          'TW-1002', 'Active', 'Investigation'), -- Senior IO
  (51, 10, 3, 50, 'ASI Saima Nawaz',         'TW-1003', 'Active', 'Investigation'), -- Junior IO
  (52, 10, 2, 49, 'HC Arshad Mehmood',       'TW-1004', 'Active', 'Operations');    -- Muharrir
END;
SET IDENTITY_INSERT dbo.officers OFF;

-- Link SPs (officers 1 and 5) to CCPO Lahore (officer 13, DIG > SP)
UPDATE dbo.officers SET reports_to_officer_id = 13 WHERE officer_id IN (1, 5);
GO

-- 10. Link District CPO, Circle SDPOs, and Station SHOs
UPDATE dbo.districts     SET cpo_officer_id  = 13 WHERE district_id = 1;
UPDATE dbo.sub_divisions SET sdpo_officer_id = 14 WHERE sub_division_id = 1;
UPDATE dbo.sub_divisions SET sdpo_officer_id = 15 WHERE sub_division_id = 2;
UPDATE dbo.sub_divisions SET sdpo_officer_id = 16 WHERE sub_division_id = 3;
UPDATE dbo.sub_divisions SET sdpo_officer_id = 17 WHERE sub_division_id = 4;

UPDATE dbo.police_stations SET sho_officer_id = 18 WHERE station_id = 1;
UPDATE dbo.police_stations SET sho_officer_id = 21 WHERE station_id = 2;
UPDATE dbo.police_stations SET sho_officer_id = 23 WHERE station_id = 3;
UPDATE dbo.police_stations SET sho_officer_id = 25 WHERE station_id = 4;
UPDATE dbo.police_stations SET sho_officer_id = 29 WHERE station_id = 5;
UPDATE dbo.police_stations SET sho_officer_id = 33 WHERE station_id = 6;
UPDATE dbo.police_stations SET sho_officer_id = 37 WHERE station_id = 7;
UPDATE dbo.police_stations SET sho_officer_id = 41 WHERE station_id = 8;
UPDATE dbo.police_stations SET sho_officer_id = 45 WHERE station_id = 9;
UPDATE dbo.police_stations SET sho_officer_id = 49 WHERE station_id = 10;
GO

-- 11. Keep station_postings history & ensure EVERY one of the 10 stations has exactly 1 current SHO
-- Close earlier seed SHO rows for stations 1, 2, 3 (never deleted; history preserved!)
UPDATE dbo.station_postings
SET to_date = '2026-01-15'
WHERE station_id IN (1, 2, 3) AND post = 'SHO' AND officer_id IN (2, 6, 9) AND to_date IS NULL;

INSERT INTO dbo.station_postings (officer_id, station_id, post, from_date, to_date)
SELECT v.officer_id, v.station_id, v.post, v.from_date, NULL
FROM (VALUES
  (18, 1, 'SHO', '2026-01-16'),
  (19, 1, 'Muharrir', '2026-01-01'),
  (21, 2, 'SHO', '2026-01-16'),
  (22, 2, 'Muharrir', '2026-01-01'),
  (23, 3, 'SHO', '2026-01-16'),
  (24, 3, 'Duty Officer', '2026-01-01'),
  (25, 4, 'SHO', '2026-01-01'), (26, 4, 'Investigation Officer', '2026-01-01'), (28, 4, 'Muharrir', '2026-01-01'),
  (29, 5, 'SHO', '2026-01-01'), (30, 5, 'Investigation Officer', '2026-01-01'), (32, 5, 'Muharrir', '2026-01-01'),
  (33, 6, 'SHO', '2026-01-01'), (34, 6, 'Investigation Officer', '2026-01-01'), (36, 6, 'Muharrir', '2026-01-01'),
  (37, 7, 'SHO', '2026-01-01'), (38, 7, 'Investigation Officer', '2026-01-01'), (40, 7, 'Muharrir', '2026-01-01'),
  (41, 8, 'SHO', '2026-01-01'), (42, 8, 'Investigation Officer', '2026-01-01'), (44, 8, 'Duty Officer', '2026-01-01'),
  (45, 9, 'SHO', '2026-01-01'), (46, 9, 'Investigation Officer', '2026-01-01'), (48, 9, 'Muharrir', '2026-01-01'),
  (49,10, 'SHO', '2026-01-01'), (50,10, 'Investigation Officer', '2026-01-01'), (52,10, 'Muharrir', '2026-01-01')
) AS v(officer_id, station_id, post, from_date)
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.station_postings sp
  WHERE sp.officer_id = v.officer_id AND sp.station_id = v.station_id AND sp.post = v.post AND sp.to_date IS NULL);
GO

-- 12. Seed officer_designations (including historical rows with is_current = 0 + current rows for all 52 officers)
IF NOT EXISTS (SELECT 1 FROM dbo.officer_designations)
BEGIN
  -- Historical prior designations (kept with is_current = 0)
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, to_date, is_current, assigned_by, note) VALUES
  (2,  3, 1, 2, 1, '2025-01-01', '2026-01-15', 0, 13, 'Served as acting SHO Gulberg before transfer to Investigation Wing'),
  (6,  3, 2, 1, 1, '2025-01-01', '2026-01-15', 0, 13, 'Served as SHO Model Town before transfer to Investigation Wing'),
  (18, 4, 1, 2, 1, '2024-06-01', '2026-01-15', 0, 13, 'Served as Senior Investigation Officer before appointment as SHO Gulberg');

  -- Current designations for all 52 officers
  INSERT INTO dbo.officer_designations (officer_id, designation_id, station_id, sub_division_id, district_id, from_date, to_date, is_current, assigned_by, note) VALUES
  -- District & Circle leadership
  (13, 8, NULL, NULL, 1, '2025-06-01', NULL, 1, NULL, 'Capital City Police Officer (CCPO) Lahore'),
  (1,  6, NULL, NULL, 1, '2025-07-01', NULL, 1, 13,   'SP Investigation Lahore'),
  (5,  7, NULL, NULL, 1, '2025-07-01', NULL, 1, 13,   'SP Operations Lahore'),
  (14, 5, NULL, 1,    1, '2025-08-01', NULL, 1, 13,   'SDPO Model Town Circle'),
  (15, 5, NULL, 2,    1, '2025-08-01', NULL, 1, 13,   'SDPO Cantt & Defence Circle'),
  (16, 5, NULL, 3,    1, '2025-08-01', NULL, 1, 13,   'SDPO City & Civil Lines Circle'),
  (17, 5, NULL, 4,    1, '2025-08-01', NULL, 1, 13,   'SDPO Iqbal Town & Shalimar Circle'),
  -- Station 1 (Gulberg)
  (18, 3, 1, 2, 1, '2026-01-16', NULL, 1, 15, 'SHO Gulberg Police Station'),
  (2,  4, 1, 2, 1, '2026-01-16', NULL, 1, 1,  'Inspector Investigation, Gulberg'),
  (3,  4, 1, 2, 1, '2026-01-01', NULL, 1, 18, 'SI Investigation & Malkhana Custodian, Gulberg'),
  (4,  4, 1, 2, 1, '2026-01-01', NULL, 1, 18, 'SI Investigation, Gulberg (currently on medical leave)'),
  (19, 1, 1, 2, 1, '2026-01-01', NULL, 1, 18, 'Muharrir / Reporting Officer, Gulberg'),
  (20, 1, 1, 2, 1, '2026-01-01', NULL, 1, 18, 'Naib Muharrir / Reporting Constable, Gulberg'),
  -- Station 2 (Model Town)
  (21, 3, 2, 1, 1, '2026-01-16', NULL, 1, 14, 'SHO Model Town Police Station'),
  (6,  4, 2, 1, 1, '2026-01-16', NULL, 1, 1,  'Inspector Investigation, Model Town'),
  (7,  4, 2, 1, 1, '2026-01-01', NULL, 1, 21, 'SI Investigation, Model Town'),
  (8,  4, 2, 1, 1, '2024-01-01', NULL, 1, 21, 'Retired ASI, Model Town'),
  (22, 1, 2, 1, 1, '2026-01-01', NULL, 1, 21, 'Muharrir / Reporting Officer, Model Town'),
  -- Station 3 (Anarkali)
  (23, 3, 3, 3, 1, '2026-01-16', NULL, 1, 16, 'SHO Anarkali Police Station'),
  (9,  9, 3, 3, 1, '2026-01-01', NULL, 1, 13, 'System Administrator'),
  (10, 4, 3, 3, 1, '2026-01-01', NULL, 1, 23, 'SI Investigation, Anarkali'),
  (11, 4, 3, 3, 1, '2026-01-01', NULL, 1, 13, 'Inspector Investigation / Audit Liaison, Anarkali'),
  (12, 4, 3, 3, 1, '2026-01-01', NULL, 1, 23, 'SI Investigation, Anarkali'),
  (24, 2, 3, 3, 1, '2026-01-01', NULL, 1, 23, 'Duty Officer, Anarkali'),
  -- Station 4 (Defence)
  (25, 3, 4, 2, 1, '2026-01-01', NULL, 1, 15, 'SHO Defence Police Station'),
  (26, 4, 4, 2, 1, '2026-01-01', NULL, 1, 25, 'Senior IO, Defence'),
  (27, 4, 4, 2, 1, '2026-01-01', NULL, 1, 25, 'Junior IO, Defence'),
  (28, 1, 4, 2, 1, '2026-01-01', NULL, 1, 25, 'Muharrir, Defence'),
  -- Station 5 (Johar Town)
  (29, 3, 5, 1, 1, '2026-01-01', NULL, 1, 14, 'SHO Johar Town Police Station'),
  (30, 4, 5, 1, 1, '2026-01-01', NULL, 1, 29, 'Senior IO, Johar Town'),
  (31, 4, 5, 1, 1, '2026-01-01', NULL, 1, 29, 'Junior IO, Johar Town'),
  (32, 1, 5, 1, 1, '2026-01-01', NULL, 1, 29, 'Muharrir, Johar Town'),
  -- Station 6 (Iqbal Town)
  (33, 3, 6, 4, 1, '2026-01-01', NULL, 1, 17, 'SHO Iqbal Town Police Station'),
  (34, 4, 6, 4, 1, '2026-01-01', NULL, 1, 33, 'Senior IO, Iqbal Town'),
  (35, 4, 6, 4, 1, '2026-01-01', NULL, 1, 33, 'Junior IO, Iqbal Town'),
  (36, 1, 6, 4, 1, '2026-01-01', NULL, 1, 33, 'Muharrir, Iqbal Town'),
  -- Station 7 (Shalimar)
  (37, 3, 7, 4, 1, '2026-01-01', NULL, 1, 17, 'SHO Shalimar Police Station'),
  (38, 4, 7, 4, 1, '2026-01-01', NULL, 1, 37, 'Senior IO, Shalimar'),
  (39, 4, 7, 4, 1, '2026-01-01', NULL, 1, 37, 'Junior IO, Shalimar'),
  (40, 1, 7, 4, 1, '2026-01-01', NULL, 1, 37, 'Muharrir, Shalimar'),
  -- Station 8 (Cantt)
  (41, 3, 8, 2, 1, '2026-01-01', NULL, 1, 15, 'SHO Cantt Police Station'),
  (42, 4, 8, 2, 1, '2026-01-01', NULL, 1, 41, 'Senior IO, Cantt'),
  (43, 4, 8, 2, 1, '2026-01-01', NULL, 1, 41, 'Junior IO, Cantt'),
  (44, 2, 8, 2, 1, '2026-01-01', NULL, 1, 41, 'Duty Officer, Cantt'),
  -- Station 9 (Ravi Road)
  (45, 3, 9, 3, 1, '2026-01-01', NULL, 1, 16, 'SHO Ravi Road Police Station'),
  (46, 4, 9, 3, 1, '2026-01-01', NULL, 1, 45, 'Senior IO, Ravi Road'),
  (47, 4, 9, 3, 1, '2026-01-01', NULL, 1, 45, 'Junior IO, Ravi Road'),
  (48, 1, 9, 3, 1, '2026-01-01', NULL, 1, 45, 'Muharrir, Ravi Road'),
  -- Station 10 (Township)
  (49, 3, 10, 1, 1, '2026-01-01', NULL, 1, 14, 'SHO Township Police Station'),
  (50, 4, 10, 1, 1, '2026-01-01', NULL, 1, 49, 'Senior IO, Township'),
  (51, 4, 10, 1, 1, '2026-01-01', NULL, 1, 49, 'Junior IO, Township'),
  (52, 1, 10, 1, 1, '2026-01-01', NULL, 1, 49, 'Muharrir, Township');
END;
GO

-- 13. Update existing user accounts 1 & 5 to SP role (8) and add accounts for every Pakistani role
UPDATE dbo.user_accounts SET role_id = 8 WHERE user_id IN (1, 2); -- Tariq Mahmood (SP Inv) & Imran Sheikh (SP Ops)

DECLARE @pw VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', 'Pass@1234'), 2);
INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, is_active)
SELECT v.officer_id, v.role_id, v.username, @pw, 1
FROM (VALUES
  (13, 9, 'ccpo.lahore'),        -- DPO/CPO (District view)
  (14, 7, 'sdpo.modeltown'),     -- SDPO Model Town Circle
  (15, 7, 'sdpo.cantt'),         -- SDPO Cantt & Defence Circle
  (16, 7, 'sdpo.city'),          -- SDPO City & Civil Lines Circle
  (17, 7, 'sdpo.iqbaltown'),     -- SDPO Iqbal Town & Shalimar Circle
  (18, 2, 'sho.gulberg'),        -- SHO Gulberg
  (21, 2, 'sho.modeltown'),      -- SHO Model Town
  (23, 2, 'sho.anarkali'),       -- SHO Anarkali
  (25, 2, 'sho.defence'),        -- SHO Defence
  (29, 2, 'sho.johartown'),      -- SHO Johar Town
  (33, 2, 'sho.iqbaltown'),      -- SHO Iqbal Town
  (37, 2, 'sho.shalimar'),       -- SHO Shalimar
  (41, 2, 'sho.cantt'),          -- SHO Cantt
  (45, 2, 'sho.raviroad'),       -- SHO Ravi Road
  (49, 2, 'sho.township'),       -- SHO Township
  (19, 6, 'ro.gulberg'),         -- Reporting Officer / Muharrir Gulberg
  (20, 6, 'constable.gulberg'),  -- Constable Reporting Officer Gulberg
  (22, 6, 'ro.modeltown'),       -- Reporting Officer Model Town
  (24, 6, 'do.anarkali'),        -- Duty Officer Anarkali
  (26, 3, 'io.defence'),         -- Investigating Officer Defence
  (30, 3, 'io.johartown'),       -- Investigating Officer Johar Town
  (6,  3, 'sana.malik')          -- Investigating Officer Model Town
) AS v(officer_id, role_id, username)
WHERE NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua WHERE ua.username = v.username);
GO

-- 14. Seed real Lahore Areas & Locations with accurate latitude / longitude across all 10 stations
SET IDENTITY_INSERT dbo.areas ON;
INSERT INTO dbo.areas (area_id, area_name, station_id)
SELECT v.area_id, v.area_name, v.station_id
FROM (VALUES
  (6,  'DHA Phase 3',       4),
  (7,  'DHA Phase 5 & 6',   4),
  (8,  'Johar Town G-1',    5),
  (9,  'Johar Town Expo',   5),
  (10, 'Allama Iqbal Town', 6),
  (11, 'Moon Market',       6),
  (12, 'Shalimar Bagh',     7),
  (13, 'Baghbanpura',       7),
  (14, 'Cavalry Ground',    8),
  (15, 'Lahore Cantt',      8),
  (16, 'Ravi Road',         9),
  (17, 'Shahdara Chowk',    9),
  (18, 'Township College Rd', 10),
  (19, 'Township Sector B', 10)
) AS v(area_id, area_name, station_id)
WHERE NOT EXISTS (SELECT 1 FROM dbo.areas a WHERE a.area_id = v.area_id);
SET IDENTITY_INSERT dbo.areas OFF;
GO

SET IDENTITY_INSERT dbo.locations ON;
INSERT INTO dbo.locations (location_id, area_id, address, latitude, longitude)
SELECT v.location_id, v.area_id, v.address, v.latitude, v.longitude
FROM (VALUES
  (11, 6,  'Y-Block Commercial Market, DHA Phase 3',           31.471800, 74.376500),
  (12, 6,  'Z-Block Street 9, DHA Phase 3',                    31.468200, 74.382100),
  (13, 7,  'Phase 5 Commercial Broadway, DHA',                 31.462900, 74.407300),
  (14, 7,  'DHA Phase 6 Main Boulevard near Raya',             31.474200, 74.442600),
  (15, 8,  'G-1 Market Chowk, Johar Town',                     31.469700, 74.272800),
  (16, 8,  'Allah Hoo Chowk, Johar Town',                      31.474800, 74.281400),
  (17, 9,  'Emporium Mall Road, Johar Town',                   31.467300, 74.265900),
  (18, 10, 'Karim Block Market, Allama Iqbal Town',            31.509400, 74.284200),
  (19, 11, 'Moon Market Main Parking, Iqbal Town',             31.514100, 74.289600),
  (20, 12, 'Shalimar Link Road Chowk',                         31.585800, 74.381200),
  (21, 13, 'Baghbanpura Bazaar, GT Road',                      31.582100, 74.370900),
  (22, 14, 'Main Commercial Boulevard, Cavalry Ground',        31.500800, 74.368200),
  (23, 15, 'Fortress Stadium Gate 2, Lahore Cantt',            31.531600, 74.361900),
  (24, 15, 'Sarwar Road near CSD, Lahore Cantt',               31.525400, 74.374800),
  (25, 16, 'Timber Market Main Chowk, Ravi Road',              31.592400, 74.303600),
  (26, 17, 'Shahdara Mor Bus Stand, Ravi Road',                31.616900, 74.289100),
  (27, 18, 'College Road Commercial Strip, Township',          31.454500, 74.302200),
  (28, 19, 'Sector B-1 Madina Chowk, Township',                31.446100, 74.312500),
  (29, 1,  'Hafeez Centre Electronics Market, Gulberg III',    31.515900, 74.343000),
  (30, 5,  'Urdu Bazaar Crossing, Anarkali',                   31.571200, 74.308400)
) AS v(location_id, area_id, address, latitude, longitude)
WHERE NOT EXISTS (SELECT 1 FROM dbo.locations l WHERE l.location_id = v.location_id);
SET IDENTITY_INSERT dbo.locations OFF;
GO

-- Populate sho_officer_id and priority on existing cases 1..8
UPDATE c
SET c.sho_officer_id = ps.sho_officer_id,
    c.priority = CASE WHEN i.category_id IN (2, 7, 8, 9, 10) THEN 'High' ELSE 'Normal' END
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i       ON i.incident_id = ci.incident_id
JOIN dbo.police_stations ps ON ps.station_id = i.station_id
WHERE c.sho_officer_id IS NULL;

-- Mark existing incidents 1..8 as cognizable (derived from their FIR sections) and 13..14 as non-cognizable
UPDATE dbo.incidents SET is_cognizable = 1 WHERE incident_id BETWEEN 1 AND 8 AND is_cognizable IS NULL;
UPDATE dbo.incidents SET is_cognizable = 0, referred_to_magistrate = 1, referred_court_id = 1
WHERE incident_id IN (13, 14) AND is_cognizable IS NULL;
GO
