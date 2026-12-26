-- test_phase15_pakistan_compliance.sql (Final Pakistan Police & Criminal Justice Compliance Test Suite)
-- Tests EVERY legal, organizational, workflow, and database integrity improvement (positive + negative cases):
--   1. Ranks & BPS Pay Scales (Constable=7, HC=9, ASI=11, SI=14, Insp=16, distinct ASP & DSP at BPS-17 / level 6)
--   2. Official Lahore Directory Mappings (Gulberg in Model Town Div/Gulberg Circle; Old vs New Anarkali; Defence Area (A); South Cantt; Police Posts; 11 of 84 metadata)
--   3. CrPC Second Schedule Accuracy (PPC 420 bailable, PPC 337-A(i) non-cognizable vs 337-A(ii) cognizable)
--   4. FIR Registration Zero-Section Bypass Blocked (50601) + Valid Cognizable Section Allowed + Non-Cognizable Blocked (50222)
--   5. 7-Stage Final Report + Public Prosecutor Workflow (PCPSA 2006 s.9 & s.10):
--        - Negative: DSP review without IC Inv forward blocked (50602)
--        - Negative: Prosecution submit without SP/DIG approval blocked (50603)
--        - Negative: Magistrate decision without Prosecutor scrutiny + Court filing blocked (50606)
--        - Negative: Non-prosecutor officer cannot review as prosecutor (50604)
--        - Negative: Return for correction without written defects blocked (50604)
--        - Positive: Full cycle IO Prepare -> IC Inv Forward -> DSP Inv Review -> SP Inv Approve -> Submit to ADPP
--                    -> Return for Correction (Cycle 1) -> Resubmit with Correction Note (Cycle 2)
--                    -> Accept for Filing -> File in Court -> Magistrate Accepted
--        - Immutability: DELETE on prosecution_reviews blocked (50609)
--   6. Custody & Remand Attribution (CrPC s.61 & s.167):
--        - Negative: Remand without court/Magistrate OR court_order_no blocked (50610)
--        - Positive: Verified remand order accepted; Judicial custody transfer records prison & jail warrant & syncs suspect_details
--   7. Separate Case Status vs Individual Suspect Status:
--        - Negative: Setting whole-case status to 'Bail Granted' or 'Bail Rejected' blocked (50620)
--        - Positive: Multi-suspect case where Suspect A is in Police Custody and Suspect B gets Post-arrest Bail independently!
--   8. Judicial Case Dispositions Separated from Police Statuses:
--        - Negative: Setting 'Convicted' or 'Acquitted' via sp_change_case_status blocked (50621)
--        - Positive: Recording certified 'Under Trial' and 'Acquitted' via sp_record_judicial_disposition with court_case_no works!
--   9. CrPC s.161 vs s.164 Statement Authority Separation:
--        - Police s.161 -> 'Police IO (CrPC s.161)'; Magistrate s.164 -> 'Judicial Magistrate (CrPC s.164)' with magistrate_order_ref
--  10. Authentic Capital City Lahore Article 18A Standing Boards:
--        - Negative: Competent Authority cannot decide BEFORE Standing Board recommendation (50615)
--        - Negative: Non-board member cannot record recommendation (50615)
--        - Negative: Incoming IO lower rank than outgoing IO blocked (50616)
--        - Negative: SP Inv cannot act as Tier 1 Competent Authority (DIG Inv is Head of Investigation Branch, 50414)
--        - Positive: Tier 1 Board Recommendation (SP Imran #5) -> Tier 1 Decision Rejected by DIG Inv (#62)
--                    -> Escalates to Tier 2 Regional Board (previous decision Rejected!) -> Chair SP Asim (#74) recommends
--                    -> CCPO Lahore (#13) approves & atomically transfers Primary IO -> Tier 3 Provincial Board -> IGP (#60)
--  11. Accurate CrPC s.173 Challan SLA Scorecard:
--        - Drafted/unfiled report MUST have court_submitted_at IS NULL (NOT treated as submitted on prepared_at!)
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(250), got VARCHAR(400), result VARCHAR(4));
DECLARE @msg VARCHAR(300), @err INT;

-- =====================================================================
-- SECTION 1: PUNJAB POLICE RANKS & BPS PAY SCALES + DISTINCT ASP/DSP
-- =====================================================================
INSERT INTO @r VALUES (
  '1a. Punjab Police BPS scales (Const=7, HC=9, ASI=11, SI=14, Insp=16)',
  (SELECT STRING_AGG(CONCAT(short_code, '=', bps_scale), ',') WITHIN GROUP (ORDER BY rank_id) FROM dbo.ranks WHERE rank_id BETWEEN 1 AND 5),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ranks WHERE rank_id=1 AND bps_scale=7)
        AND EXISTS (SELECT 1 FROM dbo.ranks WHERE rank_id=2 AND bps_scale=9)
        AND EXISTS (SELECT 1 FROM dbo.ranks WHERE rank_id=3 AND bps_scale=11)
        AND EXISTS (SELECT 1 FROM dbo.ranks WHERE rank_id=4 AND bps_scale=14)
        AND EXISTS (SELECT 1 FROM dbo.ranks WHERE rank_id=5 AND bps_scale=16)
       THEN 'PASS' ELSE 'FAIL' END
);

INSERT INTO @r VALUES (
  '1b. ASP and DSP are distinct ranks both at rank_level=6, BPS-17, Gazetted',
  (SELECT STRING_AGG(CONCAT(short_code, '(L', rank_level, ',BPS', bps_scale, ')'), ' & ') FROM dbo.ranks WHERE short_code IN ('ASP','DSP')),
  CASE WHEN (SELECT COUNT(*) FROM dbo.ranks WHERE short_code IN ('ASP','DSP') AND rank_level = 6 AND bps_scale = 17 AND is_gazetted = 1) = 2
       THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- SECTION 2: OFFICIAL LAHORE DIRECTORY MAPPINGS & POLICE POSTS
-- =====================================================================
INSERT INTO @r VALUES (
  '2a. Gulberg PS mapped to Gulberg Circle (Model Town Division, NOT Cantt)',
  (SELECT CONCAT(ps.station_name, ' -> ', sd.sub_division_name, ' -> ', dv.division_name)
   FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
   JOIN dbo.police_divisions dv ON dv.division_id = sd.division_id WHERE ps.station_id = 1),
  CASE WHEN EXISTS (
    SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
    JOIN dbo.police_divisions dv ON dv.division_id = sd.division_id
    WHERE ps.station_id = 1 AND sd.sub_division_name = 'Gulberg Circle' AND dv.division_name = 'Model Town Division'
  ) THEN 'PASS' ELSE 'FAIL' END
);

INSERT INTO @r VALUES (
  '2b. Old Anarkali (Mozang/Civil Lines) distinct from New Anarkali (Islampura/City)',
  (SELECT STRING_AGG(CONCAT(ps.station_name, ' [', sd.sub_division_name, '/', dv.division_name, ']'), '; ')
   FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
   JOIN dbo.police_divisions dv ON dv.division_id = sd.division_id WHERE ps.station_id IN (3, 11)),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id JOIN dbo.police_divisions dv ON dv.division_id=sd.division_id WHERE ps.station_id=3 AND ps.station_name='New Anarkali Police Station' AND sd.sub_division_name='Islampura Circle' AND dv.division_name='City Division')
        AND EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id JOIN dbo.police_divisions dv ON dv.division_id=sd.division_id WHERE ps.station_id=11 AND ps.station_name='Old Anarkali Police Station' AND sd.sub_division_name='Mozang Circle' AND dv.division_name='Civil Lines Division')
       THEN 'PASS' ELSE 'FAIL' END
);

INSERT INTO @r VALUES (
  '2c. Defence Area (A), South Cantt, Shalimar (Gujjarpura), Ravi Road (Shafiqabad), Iqbal Town (Muslim Town), Johar Town/Township (Township)',
  'verified 6 station mappings',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id WHERE ps.station_id=4 AND ps.station_name='Defence Area (A) Police Station' AND sd.sub_division_name='Defence Circle' AND sd.division_id=1)
        AND EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id WHERE ps.station_id=8 AND ps.station_name='South Cantt Police Station' AND sd.sub_division_name='Barki Circle' AND sd.division_id=1)
        AND EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id WHERE ps.station_id=7 AND sd.sub_division_name='Gujjarpura Circle' AND sd.division_id=5)
        AND EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id WHERE ps.station_id=9 AND sd.sub_division_name='Shafiqabad Circle' AND sd.division_id=3)
        AND EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id WHERE ps.station_id=6 AND sd.sub_division_name='Muslim Town Circle' AND sd.division_id=4)
        AND EXISTS (SELECT 1 FROM dbo.police_stations ps JOIN dbo.sub_divisions sd ON sd.sub_division_id=ps.sub_division_id WHERE ps.station_id IN (5,10) AND sd.sub_division_name='Township Circle' AND sd.division_id=6 GROUP BY sd.sub_division_name HAVING COUNT(*)=2)
       THEN 'PASS' ELSE 'FAIL' END
);

INSERT INTO @r VALUES (
  '2d. Lahore Capital City metadata (84 total stations) and Police Posts seeded',
  CONCAT('total=', (SELECT total_stations_in_district FROM dbo.districts WHERE district_id=1), ', posts=', (SELECT COUNT(*) FROM dbo.police_posts)),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.districts WHERE district_id=1 AND is_capital_city=1 AND total_stations_in_district=84)
        AND (SELECT COUNT(*) FROM dbo.police_posts) >= 5
       THEN 'PASS' ELSE 'FAIL' END
);

INSERT INTO @r VALUES (
  '2e. Every police station (11/11) has distinct Operations SHO (Inspector+) and Investigation IC_INV (SI+)',
  CONCAT('compliant_stations=', (
    SELECT COUNT(*) FROM dbo.police_stations ps
    JOIN dbo.officers sho ON sho.officer_id = ps.sho_officer_id JOIN dbo.ranks rs ON rs.rank_id = sho.rank_id
    JOIN dbo.officers ic  ON ic.officer_id  = ps.ic_inv_officer_id JOIN dbo.ranks ri ON ri.rank_id = ic.rank_id
    WHERE ps.sho_officer_id <> ps.ic_inv_officer_id
      AND sho.wing = 'Operations' AND rs.rank_level >= 5
      AND ic.wing  = 'Investigation' AND ri.rank_level >= 4
  ), '/11'),
  CASE WHEN (
    SELECT COUNT(*) FROM dbo.police_stations ps
    JOIN dbo.officers sho ON sho.officer_id = ps.sho_officer_id JOIN dbo.ranks rs ON rs.rank_id = sho.rank_id
    JOIN dbo.officers ic  ON ic.officer_id  = ps.ic_inv_officer_id JOIN dbo.ranks ri ON ri.rank_id = ic.rank_id
    WHERE ps.sho_officer_id <> ps.ic_inv_officer_id
      AND sho.wing = 'Operations' AND rs.rank_level >= 5
      AND ic.wing  = 'Investigation' AND ri.rank_level >= 4
  ) = 11 THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- SECTION 3: CrPC SECOND SCHEDULE ACCURACY
-- =====================================================================
INSERT INTO @r VALUES (
  '3a. PPC 420 is Cognizable & Bailable; PPC 337-A(i) non-cognizable vs 337-A(ii) cognizable',
  'PPC 420 / 337-A(i) / 337-A(ii)',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law='PPC' AND section_no='420' AND is_cognizable=1 AND is_bailable=1)
        AND EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law='PPC' AND section_no='337-A(i)' AND is_cognizable=0 AND is_bailable=1)
        AND EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law='PPC' AND section_no='337-A(ii)' AND is_cognizable=1 AND is_bailable=0)
       THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- LIVE END-TO-END TESTS FOR SECTIONS 4..11 (RUN ON DISPOSABLE TEST BUILD)
-- Each negative procedure call rolls back only its own transaction, preserving the test case for subsequent steps.
-- =====================================================================

-- SECTION 4: FIR REGISTRATION ZERO-SECTION BYPASS BLOCKED
DECLARE @inc_test INT, @case_test INT;
EXEC dbo.sp_report_incident @category_id=1, @area_id=1, @address='Liberty Plaza Test', @occurred_at='2026-12-20T18:00:00',
     @reported_by=20, @complainant_name='Test Citizen A', @national_id='35202-9998881-1', @incident_id=@inc_test OUTPUT;

SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_review_incident @incident_id=@inc_test, @outcome='Case Opened', @reviewed_by=1, @case_id=@case_test OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('4a. Opening FIR with ZERO legal sections is BLOCKED (50601)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50601 THEN 'PASS' ELSE 'FAIL' END);

SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  -- Section 8 = PPC 504 (non-cognizable)
  EXEC dbo.sp_review_incident @incident_id=@inc_test, @outcome='Case Opened', @reviewed_by=1, @section_ids='8', @case_id=@case_test OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('4b. Opening FIR with ONLY non-cognizable section is BLOCKED (50222)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50222 THEN 'PASS' ELSE 'FAIL' END);

-- Now register legitimately with cognizable PPC 379 (section_id=3) + delay reason
EXEC dbo.sp_review_incident @incident_id=@inc_test, @outcome='Case Opened', @reviewed_by=1,
     @section_ids='3', @fir_narrative='Theft of motorcycle at Liberty Plaza.', @delay_reason='Complainant initially checked nearby parking.',
     @case_id=@case_test OUTPUT;
INSERT INTO @r VALUES ('4c. Opening FIR with valid cognizable section succeeds and stores delay_reason', CONCAT('case_id=', @case_test), CASE WHEN @case_test IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.firs WHERE incident_id=@inc_test AND delay_reason IS NOT NULL) THEN 'PASS' ELSE 'FAIL' END);

-- Assign Primary IO Ayesha Khan (#2, SI) via IC_INV Gulberg (#64)
EXEC dbo.sp_assign_officer @case_id=@case_test, @officer_id=2, @assignment_type='Primary', @assigned_by=64;

-- Identify TWO suspects on the same case (for multi-suspect separation test!)
DECLARE @susA INT, @susB INT;
EXEC dbo.sp_identify_suspect @case_id=@case_test, @officer_id=2, @full_name='Suspect Alpha', @national_id='35202-1110001-1', @participant_id=@susA OUTPUT;
EXEC dbo.sp_identify_suspect @case_id=@case_test, @officer_id=2, @full_name='Suspect Beta',  @national_id='35202-1110002-3', @participant_id=@susB OUTPUT;

-- SECTION 6: CUSTODY & REMAND ATTRIBUTION (CrPC s.61 & s.167)
DECLARE @custA INT, @remId INT;
EXEC dbo.sp_start_custody @participant_id=@susA, @arrested_by=2, @grounds='Recovered stolen key fob', @station_id=1,
     @lockup_register_no='LKUP-TEST-001', @custody_id=@custA OUTPUT;

SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  -- Missing court/magistrate and missing court_order_no
  EXEC dbo.sp_grant_remand @custody_id=@custA, @days=3, @recorded_by=2;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('6a. Remand without Magistrate/Court & court_order_no is BLOCKED (50610)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50610 THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_grant_remand @custody_id=@custA, @days=3, @recorded_by=2, @magistrate='Judicial Magistrate Sec 30 Lahore',
     @court_id=1, @court_order_no='REM-TEST-2026-01', @order_note='3 days physical remand for recovery', @remand_id=@remId OUTPUT;
INSERT INTO @r VALUES ('6b. Remand WITH verified Magistrate & court_order_no succeeds', CONCAT('remand_id=', @remId), CASE WHEN @remId IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);

-- SECTION 7: MULTI-SUSPECT SEPARATION (Suspect A in Police Custody while Suspect B gets Bail Granted; Case status NEVER becomes Bail Granted!)
DECLARE @bailB INT;
EXEC dbo.sp_record_bail_application @case_id=@case_test, @participant_id=@susB, @bail_type='Pre-arrest', @court_id=2, @recorded_by=2, @bail_id=@bailB OUTPUT;
EXEC dbo.sp_record_bail_decision @bail_id=@bailB, @decision='Granted', @recorded_by=2, @court_order_no='BAIL-ASJ-TEST-99', @surety_amount=50000, @judge_name='ASJ Lahore', @conditions_note='Join investigation';

INSERT INTO @r VALUES (
  '7a. Multi-suspect independence: Suspect A in Police Custody while Suspect B has Pre-arrest Bail Granted',
  (SELECT CONCAT('A=', a.custody_state, '/', a.bail_state, '; B=', b.custody_state, '/', b.bail_state)
   FROM dbo.suspect_details a CROSS JOIN dbo.suspect_details b WHERE a.participant_id=@susA AND b.participant_id=@susB),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.suspect_details WHERE participant_id=@susA AND custody_state='Police Custody' AND bail_state='None')
        AND EXISTS (SELECT 1 FROM dbo.suspect_details WHERE participant_id=@susB AND custody_state='Not Arrested' AND bail_state='Pre-arrest Granted')
       THEN 'PASS' ELSE 'FAIL' END
);

SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_change_case_status @case_id=@case_test, @new_status='Bail Granted', @changed_by=1, @note='Should fail';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('7b. Whole-case status Bail Granted is BLOCKED (50620)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50620 THEN 'PASS' ELSE 'FAIL' END);

-- End Suspect A custody to Judicial Custody with prison & warrant details
EXEC dbo.sp_end_custody @custody_id=@custA, @outcome='Sent to Judicial Custody', @ended_by=2,
     @judicial_prison_name='District Jail (Camp Jail), Lahore', @jail_warrant_no='JW-TEST-44', @release_type='Judicial Custody Transfer', @note='Sent to judicial lock-up';
INSERT INTO @r VALUES ('6c. Judicial custody transfer records prison, warrant & syncs suspect_details',
  (SELECT CONCAT(cr.judicial_prison_name, ' / ', sd.custody_state) FROM dbo.custody_records cr JOIN dbo.suspect_details sd ON sd.participant_id=cr.participant_id WHERE cr.custody_id=@custA),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.custody_records WHERE custody_id=@custA AND jail_warrant_no='JW-TEST-44')
        AND EXISTS (SELECT 1 FROM dbo.suspect_details WHERE participant_id=@susA AND custody_state='Judicial Custody')
       THEN 'PASS' ELSE 'FAIL' END
);

-- SECTION 9: CrPC s.161 vs s.164 STATEMENT AUTHORITY SEPARATION
DECLARE @st161 INT, @st164 INT;
EXEC dbo.sp_record_statement @participant_id=@susA, @officer_id=2, @statement_text=N'Police interrogation note under s.161', @statement_id=@st161 OUTPUT, @statement_type='Suspect-161';
EXEC dbo.sp_record_statement @participant_id=@susA, @officer_id=2, @statement_text=N'Certified judicial confession recorded before Judicial Magistrate', @statement_id=@st164 OUTPUT,
     @statement_type='Confession-164', @court_id=1, @magistrate_name='JM Sec 30 Lahore', @magistrate_order_ref='S164-TEST-01';
INSERT INTO @r VALUES (
  '9a. s.161 attributed to Police IO; s.164 attributed to Judicial Magistrate with logged_by_officer_id',
  (SELECT CONCAT(s1.recorded_by_authority, ' | ', s2.recorded_by_authority) FROM dbo.statements s1 CROSS JOIN dbo.statements s2 WHERE s1.statement_id=@st161 AND s2.statement_id=@st164),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.statements WHERE statement_id=@st161 AND recorded_by_authority='Police IO (CrPC s.161)')
        AND EXISTS (SELECT 1 FROM dbo.statements WHERE statement_id=@st164 AND recorded_by_authority='Judicial Magistrate (CrPC s.164)' AND magistrate_order_ref='S164-TEST-01' AND logged_by_officer_id=2)
       THEN 'PASS' ELSE 'FAIL' END
);

-- SECTION 5 & 11: 7-STAGE FINAL REPORT + PUBLIC PROSECUTOR WORKFLOW + ACCURATE SLA
DECLARE @rep_id INT, @rev1 INT, @rev2 INT;
EXEC dbo.sp_prepare_final_report @case_id=@case_test, @report_type='Challan', @prepared_by=2, @summary='Complete challan compiled with recovery and statements.', @report_id=@rep_id OUTPUT, @report_stage='Complete';

-- Verify SLA scorecard does NOT treat prepared report as submitted in court!
INSERT INTO @r VALUES (
  '11a. Challan SLA does NOT treat prepared_at as court_submitted_at (must stay NULL until filed)',
  (SELECT CONCAT('court_sub=', ISNULL(CONVERT(VARCHAR(20), court_submitted_at, 120), 'NULL'), ', band=', sla_band) FROM dbo.v_challan_sla_scorecard WHERE case_id=@case_test),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.v_challan_sla_scorecard WHERE case_id=@case_test AND court_submitted_at IS NULL AND challan_submitted_at IS NULL)
       THEN 'PASS' ELSE 'FAIL' END
);

-- Negative 5a: DSP Inv (#73) tries to review BEFORE IC_INV (#64) forwards -> BLOCKED 50602!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_check_final_report @report_id=@rep_id, @checked_by=73;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('5a. Bypass BLOCKED: DSP Inv cannot review before IC Inv forwards (50602)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50602 THEN 'PASS' ELSE 'FAIL' END);

-- Step 2: IC Inv Gulberg (#64) forwards
EXEC dbo.sp_forward_final_report @report_id=@rep_id, @forwarded_by=64;
-- Step 3: DSP Inv Gulberg (#73) reviews
EXEC dbo.sp_check_final_report @report_id=@rep_id, @checked_by=73;

-- Negative 5b: Submitting to Public Prosecutor BEFORE SP Inv approval -> BLOCKED 50603!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_submit_to_prosecution @report_id=@rep_id, @prosecutor_id=1, @submitted_by=73, @review_id=@rev1 OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('5b. Bypass BLOCKED: Cannot submit to Prosecutor before SP/DIG approval (50603)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50603 THEN 'PASS' ELSE 'FAIL' END);

-- Step 4: SP Investigation Model Town Div (#5) approves
EXEC dbo.sp_approve_final_report @report_id=@rep_id, @approved_by=5;

-- Negative 5c: Magistrate decision BEFORE Prosecutor scrutiny & Court filing -> BLOCKED 50606!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_record_magistrate_decision @report_id=@rep_id, @decision='Accepted', @recorded_by=5, @court_id=1;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('5c. Bypass BLOCKED: Magistrate decision blocked before Prosecutor filing (50606)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50606 THEN 'PASS' ELSE 'FAIL' END);

-- Step 5a: Submit to ADPP Kamran Ali (prosecutor_id=1)
EXEC dbo.sp_submit_to_prosecution @report_id=@rep_id, @prosecutor_id=1, @submitted_by=5, @review_id=@rev1 OUTPUT;

-- Negative 5d: Non-prosecutor police officer (#5) cannot scrutinize as prosecutor -> BLOCKED 50604!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_prosecutor_review_report @review_id=@rev1, @decision='Accepted for Filing', @reviewed_by_officer_id=5;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('5d. Non-prosecutor police officer cannot scrutinize report (50604)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50604 THEN 'PASS' ELSE 'FAIL' END);

-- Negative 5e: Prosecutor returning without written deficiencies -> BLOCKED 50604!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_prosecutor_review_report @review_id=@rev1, @decision='Returned for Correction', @reviewed_by_officer_id=78, @deficiencies_note='';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('5e. Prosecutor return requires written deficiencies note (50604)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50604 THEN 'PASS' ELSE 'FAIL' END);

-- Step 5b: ADPP (#78) Returns for Correction (Cycle 1) -> IO/IC Inv Resubmits (Cycle 2) -> ADPP Accepts -> ADPP Files in Court!
EXEC dbo.sp_prosecutor_review_report @review_id=@rev1, @decision='Returned for Correction', @reviewed_by_officer_id=78,
     @deficiencies_note='Attach site plan scale and witness CNIC copies under PCPSA s.9(5).';
EXEC dbo.sp_resubmit_to_prosecution @report_id=@rep_id, @submitted_by=2,
     @correction_note='Scaled site plan and verified witness CNIC copies attached to challan.', @review_id=@rev2 OUTPUT;
EXEC dbo.sp_prosecutor_review_report @review_id=@rev2, @decision='Accepted for Filing', @reviewed_by_officer_id=78,
     @review_remarks='Deficiencies rectified; fit for trial under PPC 379.';
EXEC dbo.sp_file_report_in_court @report_id=@rep_id, @filed_by_officer_id=78, @court_id=1, @court_filing_no='DPP-LHR-TEST-001';

INSERT INTO @r VALUES (
  '5f. Full PCPSA 2006 Return -> Resubmit (Cycle 2) -> Accept -> File in Court succeeds & updates SLA',
  (SELECT CONCAT('cycles=', (SELECT COUNT(*) FROM dbo.prosecution_reviews WHERE report_id=@rep_id), ', status=', prosecution_status, ', ref=', court_filing_no) FROM dbo.final_reports WHERE report_id=@rep_id),
  CASE WHEN (SELECT COUNT(*) FROM dbo.prosecution_reviews WHERE report_id=@rep_id) = 2
        AND EXISTS (SELECT 1 FROM dbo.final_reports WHERE report_id=@rep_id AND prosecution_status='Filed in Court' AND court_submitted_at IS NOT NULL)
        AND EXISTS (SELECT 1 FROM dbo.v_challan_sla_scorecard WHERE case_id=@case_test AND court_submitted_at IS NOT NULL AND sla_code='SUBMITTED_ON_TIME')
       THEN 'PASS' ELSE 'FAIL' END
);

-- Negative 5g: DELETE on prosecution_reviews blocked (50609)
SET @err = 0; SET @msg = 'no error';
BEGIN TRY DELETE FROM dbo.prosecution_reviews WHERE review_id=@rev1; END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('5g. DELETE on prosecution_reviews is BLOCKED (50609)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50609 THEN 'PASS' ELSE 'FAIL' END);

-- Step 7: Magistrate Acceptance recorded after court filing!
EXEC dbo.sp_record_magistrate_decision @report_id=@rep_id, @decision='Accepted', @recorded_by=78, @court_id=1, @judicial_order_no='JM-TEST-001', @note='Challan taken on record for trial.';

-- SECTION 8: JUDICIAL DISPOSITIONS SEPARATED FROM POLICE STATUS CHANGES
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_change_case_status @case_id=@case_test, @new_status='Convicted', @changed_by=1, @note='Police cannot mark convicted';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('8a. Setting judicial verdict Convicted via sp_change_case_status is BLOCKED (50621)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50621 THEN 'PASS' ELSE 'FAIL' END);

EXEC dbo.sp_record_judicial_disposition @case_id=@case_test, @disposition_status='Under Trial', @recorded_by=78,
     @court_id=1, @court_case_no='TRIAL-JM-2026-501', @judgment_summary='Charges framed under PPC 379; prosecution evidence summoned.';
-- Suspect A acquitted while Suspect B remains pending trial -> case MUST remain Under Trial (23), NOT closed!
EXEC dbo.sp_record_judicial_disposition @case_id=@case_test, @disposition_status='Acquitted', @recorded_by=78,
     @court_id=1, @court_case_no='TRIAL-JM-2026-501', @judgment_summary='Benefit of doubt extended; Suspect A acquitted under s.245(1) CrPC.',
     @participant_id=@susA, @suspect_outcome='Acquitted';
INSERT INTO @r VALUES (
  '8b. Certified individual suspect Acquitted updates Suspect A ONLY while keeping multi-suspect case Under Trial',
  (SELECT CONCAT(cs.status_name, ' / closed=', CASE WHEN c.closed_at IS NULL THEN 'NULL' ELSE 'SET' END, ' / susA=', sda.judicial_outcome, ' / susB=', ISNULL(sdb.judicial_outcome, 'Pending'))
   FROM dbo.cases c JOIN dbo.case_statuses cs ON cs.status_id=c.status_id
   JOIN dbo.suspect_details sda ON sda.participant_id=@susA
   JOIN dbo.suspect_details sdb ON sdb.participant_id=@susB WHERE c.case_id=@case_test),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.cases WHERE case_id=@case_test AND status_id=23 AND closed_at IS NULL AND court_case_no='TRIAL-JM-2026-501')
        AND EXISTS (SELECT 1 FROM dbo.suspect_details WHERE participant_id=@susA AND judicial_outcome='Acquitted')
        AND EXISTS (SELECT 1 FROM dbo.suspect_details WHERE participant_id=@susB AND ISNULL(judicial_outcome,'Pending Trial')='Pending Trial')
       THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- SECTION 10: AUTHENTIC CAPITAL CITY LAHORE ARTICLE 18A STANDING BOARDS
-- =====================================================================
DECLARE @inc2 INT, @case2 INT, @t1 INT, @t2 INT, @t3 INT, @tn TINYINT, @bl VARCHAR(40);
EXEC dbo.sp_report_incident @category_id=1, @area_id=1, @address='Gulberg III Art18A Test', @occurred_at='2026-12-21T19:00:00',
     @reported_by=20, @complainant_name='Test Citizen B', @national_id='35202-9998882-2', @incident_id=@inc2 OUTPUT;
EXEC dbo.sp_review_incident @incident_id=@inc2, @outcome='Case Opened', @reviewed_by=1, @section_ids='3', @case_id=@case2 OUTPUT;
-- Primary IO is Ayesha Khan (#2, rank_level=4 SI)
EXEC dbo.sp_assign_officer @case_id=@case2, @officer_id=2, @assignment_type='Primary', @assigned_by=64;

-- Negative 10a: Proposing junior ASI (#27, rank_level=3 < 4) when current IO is SI (#2, rank_level=4) -> BLOCKED 50616!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_request_investigation_transfer @case_id=@case2, @requested_by_party='Complainant',
       @reason='Seeking transfer to junior officer (should fail)', @requested_by=64, @to_officer_id=27,
       @transfer_id=@t1 OUTPUT, @transfer_number=@tn OUTPUT, @board_level=@bl OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('10a. Art. 18A BLOCKS incoming IO junior in rank to outgoing IO (50616)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50616 THEN 'PASS' ELSE 'FAIL' END);

-- Tier 1 Application (with SI+ incoming IO #6 Sana Malik, rank_level=5 Inspector >= 4)
EXEC dbo.sp_request_investigation_transfer @case_id=@case2, @requested_by_party='Complainant',
     @reason='Requesting impartial inquiry under Art 18A Tier 1', @requested_by=64, @to_officer_id=6,
     @transfer_id=@t1 OUTPUT, @transfer_number=@tn OUTPUT, @board_level=@bl OUTPUT;

-- Negative 10b: Competent Authority (DIG Inv #62) CANNOT decide BEFORE 3-member Standing Board recommends (50615)!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_decide_investigation_transfer @transfer_id=@t1, @decision='Rejected', @decided_by=62, @decision_note='Skipping board';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('10b. Art. 18A BLOCKS decision before Standing Board recommendation (50615)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50615 THEN 'PASS' ELSE 'FAIL' END);

-- Negative 10c: Non-board officer (#1 SHO) cannot record Tier 1 Board recommendation (50615)
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_record_board_recommendation @transfer_id=@t1, @recommendation='Recommend Reject', @recommended_by=1, @recommendation_note='Not on board';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('10c. Non-board member cannot record Standing Board recommendation (50615)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50615 THEN 'PASS' ELSE 'FAIL' END);

-- Valid Tier 1 Standing Board recommendation by Chairperson SP Imran Sheikh (#5)
EXEC dbo.sp_record_board_recommendation @transfer_id=@t1, @recommendation='Recommend Reject', @recommended_by=5,
     @recommendation_note='District Standing Board heard both parties and found inquiry fair.';

-- Negative 10d: SP Inv (#74) CANNOT issue Tier 1 Final Order in Capital City Lahore (DIG Investigation #62 is Head of Inv Branch -> 50414)!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_decide_investigation_transfer @transfer_id=@t1, @decision='Rejected', @decided_by=74, @decision_note='Wrong tier authority';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('10d. Tier 1 Final Order requires DIG Inv (Head of Inv Branch), NOT SP Inv (50414)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50414 THEN 'PASS' ELSE 'FAIL' END);

-- Valid Tier 1 Final Order (REJECTED by DIG Investigation #62)
EXEC dbo.sp_decide_investigation_transfer @transfer_id=@t1, @decision='Rejected', @decided_by=62,
     @decision_note='Concurring with District Standing Board; Tier 1 application rejected.';

-- Tier 2 Escalation after REJECTED Tier 1! (Tests that escalation reflects previous decision, not only approved count!)
EXEC dbo.sp_request_investigation_transfer @case_id=@case2, @requested_by_party='Complainant',
     @reason='Dissatisfied with Tier 1 rejection; escalating to Regional/Capital Board', @requested_by=64, @to_officer_id=6,
     @transfer_id=@t2 OUTPUT, @transfer_number=@tn OUTPUT, @board_level=@bl OUTPUT;

INSERT INTO @r VALUES (
  '10e. Escalation after Tier 1 REJECTION advances to Tier 2 Regional Standing Board (CCPO)',
  CONCAT('tier=', @tn, ', board=', @bl, ', prev=', (SELECT previous_transfer_id FROM dbo.investigation_transfers WHERE transfer_id=@t2)),
  CASE WHEN @tn = 2 AND @bl = 'Regional Standing Board' AND EXISTS (SELECT 1 FROM dbo.investigation_transfers WHERE transfer_id=@t2 AND previous_transfer_id=@t1 AND competent_authority_role='CPO')
       THEN 'PASS' ELSE 'FAIL' END
);

-- Tier 2 Standing Board recommendation (SP Asim #74) -> CCPO Lahore (#13) approves -> Primary IO atomically transfers to #6!
EXEC dbo.sp_record_board_recommendation @transfer_id=@t2, @recommendation='Recommend Approve', @recommended_by=74,
     @recommendation_note='Regional Board recommends change of IO to Inspector Sana Malik.';
EXEC dbo.sp_decide_investigation_transfer @transfer_id=@t2, @decision='Approved', @decided_by=13,
     @decision_note='CCPO Lahore (RPO powers) speaking order approving Tier 2 transfer.', @to_officer_id=6;

INSERT INTO @r VALUES (
  '10f. CCPO Lahore (RPO powers) approves Tier 2 & atomically transfers Primary IO to Inspector #6',
  (SELECT CONCAT('primary_io=', officer_id) FROM dbo.case_assignments WHERE case_id=@case2 AND assignment_type='Primary' AND end_date IS NULL),
  CASE WHEN EXISTS (SELECT 1 FROM dbo.case_assignments WHERE case_id=@case2 AND officer_id=6 AND assignment_type='Primary' AND end_date IS NULL)
       THEN 'PASS' ELSE 'FAIL' END
);

-- Tier 3 Escalation -> Provincial Standing Review Board Chair DIG Ops (#61) -> IGP Punjab (#60) decides
EXEC dbo.sp_request_investigation_transfer @case_id=@case2, @requested_by_party='Accused',
     @reason='Final Tier 3 appeal to Provincial Standing Review Board (CPO Punjab)', @requested_by=64, @to_officer_id=18,
     @transfer_id=@t3 OUTPUT, @transfer_number=@tn OUTPUT, @board_level=@bl OUTPUT;
EXEC dbo.sp_record_board_recommendation @transfer_id=@t3, @recommendation='Recommend Approve', @recommended_by=61,
     @recommendation_note='Provincial Review Board recommends transfer to Inspector Kashif Nawaz.';
EXEC dbo.sp_decide_investigation_transfer @transfer_id=@t3, @decision='Approved', @decided_by=60,
     @decision_note='IGP Punjab final speaking order under Art. 18A(5).', @to_officer_id=18;

-- Negative 10g: 4th application blocked (50411)!
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  DECLARE @t4 INT;
  EXEC dbo.sp_request_investigation_transfer @case_id=@case2, @requested_by_party='Complainant',
       @reason='4th attempt must be blocked', @requested_by=64, @transfer_id=@t4 OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 120); END CATCH
INSERT INTO @r VALUES ('10g. 4th Article 18A transfer application is BLOCKED (50411)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50411 THEN 'PASS' ELSE 'FAIL' END);

IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT n, test_name, got, result FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result='PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result='FAIL' THEN 1 ELSE 0 END) AS failed
FROM @r;
GO
