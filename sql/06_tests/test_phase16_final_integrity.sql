-- test_phase16_final_integrity.sql (Final Compliance, Multi-Suspect, Prosecutor, Art. 18A Working Days, Historical SLA & Custody Suite)
-- Covers EVERY Phase 2.1 - 2.7 requirement with positive, negative, immutability, and rollback assertions.
-- Runs cleanly against an isolated disposable SQL Server test database.
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(250), got VARCHAR(400), result VARCHAR(4));
DECLARE @err INT, @msg VARCHAR(300);

-- =====================================================================
-- SECTION 1 (2.6): LAHORE JURISDICTION RECONCILIATION (SOUTH CANTT -> BARKI CIRCLE)
-- =====================================================================
INSERT INTO @r VALUES (
  '1a. South Cantt PS mapped to Barki Circle (Cantt Division, Lahore Police 2024-25 Report) with Chauki',
  (SELECT CONCAT(ps.station_name, ' -> ', sd.sub_division_name, ' / ', dv.division_name, ' / posts=',
                 (SELECT COUNT(*) FROM dbo.police_posts WHERE station_id = 8))
   FROM dbo.police_stations ps
   JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
   JOIN dbo.police_divisions dv ON dv.division_id = sd.division_id
   WHERE ps.station_id = 8),
  CASE WHEN EXISTS (
    SELECT 1 FROM dbo.police_stations ps
    JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
    WHERE ps.station_id = 8 AND sd.sub_division_name = 'Barki Circle' AND sd.division_id = 1
  ) AND EXISTS (SELECT 1 FROM dbo.police_posts WHERE station_id = 8)
  THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- SECTION 2 (2.3): PUBLIC PROSECUTION SERVICE SEPARATION FROM POLICE HIERARCHY
-- =====================================================================
INSERT INTO @r VALUES (
  '2a. Public Prosecutors excluded from v_officer_directory and detached from police reports_to_officer_id',
  CONCAT('in_dir=', (SELECT COUNT(*) FROM dbo.v_officer_directory WHERE branch = 'Prosecution'),
         ', police_mgr=', (SELECT COUNT(*) FROM dbo.officers WHERE branch = 'Prosecution' AND reports_to_officer_id IS NOT NULL),
         ', pros_cnt=', (SELECT COUNT(*) FROM dbo.prosecutors WHERE is_active = 1)),
  CASE WHEN (SELECT COUNT(*) FROM dbo.v_officer_directory WHERE branch = 'Prosecution') = 0
        AND (SELECT COUNT(*) FROM dbo.officers WHERE branch = 'Prosecution' AND reports_to_officer_id IS NOT NULL) = 0
        AND (SELECT COUNT(*) FROM dbo.prosecutors WHERE is_active = 1) >= 3
       THEN 'PASS' ELSE 'FAIL' END
);

DECLARE @plogin TABLE (
  user_id INT, username VARCHAR(50), officer_id INT, role_id INT, password_hash VARCHAR(255), password_algo VARCHAR(20),
  role_name VARCHAR(50), full_name VARCHAR(100), badge_number VARCHAR(20), branch VARCHAR(20), wing VARCHAR(30),
  office_location VARCHAR(200), duty_status VARCHAR(20), rank_id INT, rank_name VARCHAR(60), rank_code VARCHAR(60),
  rank_level TINYINT, is_gazetted BIT, prosecutor_id INT, prosecutor_rank VARCHAR(60), prosecutor_office VARCHAR(150),
  prosecutor_bar_license VARCHAR(50), prosecutor_division_id INT,
  designation_id INT, designation_name VARCHAR(60), designation_code VARCHAR(20),
  station_id INT, station_name VARCHAR(100), sub_division_id INT, sub_division_name VARCHAR(100), sdpo_office_address VARCHAR(255),
  division_id INT, division_name VARCHAR(100), district_id INT, district_name VARCHAR(100), province_name VARCHAR(100),
  beat_area_id INT, beat_area_name VARCHAR(100), visibility_scope VARCHAR(20)
);
INSERT @plogin EXEC dbo.sp_app_login 'adpp.lahore';
INSERT @plogin EXEC dbo.sp_app_login 'ddpp.lahore';
INSERT @plogin EXEC dbo.sp_app_login 'adpp.cantt';

INSERT INTO @r VALUES (
  '2b. sp_app_login returns Prosecution Service title/office/bar license with NULL police station_name (no police rank)',
  (SELECT STRING_AGG(CONCAT(username, ':', prosecutor_rank, '/', visibility_scope, '/st=', ISNULL(station_name,'NULL')), '; ') FROM @plogin),
  CASE WHEN (SELECT COUNT(*) FROM @plogin WHERE wing = 'Prosecution Service' AND station_name IS NULL AND prosecutor_id IS NOT NULL AND rank_code IN ('ADPP','DDPP')) = 3
        AND EXISTS (SELECT 1 FROM @plogin WHERE username = 'adpp.lahore' AND visibility_scope = 'Division' AND division_id = 2)
        AND EXISTS (SELECT 1 FROM @plogin WHERE username = 'adpp.cantt'  AND visibility_scope = 'Division' AND division_id = 1)
        AND EXISTS (SELECT 1 FROM @plogin WHERE username = 'ddpp.lahore' AND visibility_scope = 'District')
       THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- SECTION 3 (2.4): ARTICLE 18A WORKING-DAY CALCULATOR, HOLIDAYS, ACTIVE QUORUM & WING CHECK
-- =====================================================================
-- Friday 2026-12-18 + 7 working days MUST skip Sat 19, Sun 20, Quaid-e-Azam Day Fri Dec 25, Sat 26, Sun 27 -> Wed 2026-12-30!
DECLARE @wd_due DATE = dbo.fn_add_working_days('2026-12-18', 7);
INSERT INTO @r VALUES (
  '3a. fn_add_working_days(2026-12-18 Fri, 7) skips weekends AND Quaid-e-Azam Day (Dec 25) -> 2026-12-30',
  CONVERT(VARCHAR(10), @wd_due, 23),
  CASE WHEN @wd_due = '2026-12-30' THEN 'PASS' ELSE 'FAIL' END
);

DECLARE @inc_w INT, @case_w INT, @tid_w INT, @tn_w TINYINT, @bl_w VARCHAR(40);
EXEC dbo.sp_report_incident @category_id=1, @area_id=1, @address='Art 18A Working Days Test',
     @occurred_at='2026-12-17T11:00:00', @reported_by=20, @complainant_name='Citizen W', @national_id='35202-6611001-1', @incident_id=@inc_w OUTPUT;
EXEC dbo.sp_review_incident @incident_id=@inc_w, @outcome='Case Opened', @reviewed_by=1, @section_ids='3', @case_id=@case_w OUTPUT;
EXEC dbo.sp_assign_officer @case_id=@case_w, @officer_id=2, @assignment_type='Primary', @assigned_by=64;

-- Negative 3b: Operations-only officer (1 = SHO Tariq Mahmood) blocked as incoming IO (50618)
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_request_investigation_transfer @case_id=@case_w, @requested_by_party='Complainant',
       @reason='Attempting transfer to Operations-only officer', @requested_by=1, @to_officer_id=1,
       @transfer_id=@tid_w OUTPUT, @transfer_number=@tn_w OUTPUT, @board_level=@bl_w OUTPUT, @filed_date='2026-12-18';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
INSERT INTO @r VALUES ('3b. NEGATIVE: Art. 18A rejects Operations-wing officer as incoming IO (50618)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50618 THEN 'PASS' ELSE 'FAIL' END);

-- Positive 3c: File Tier-1 on Friday 2026-12-18 -> due_by_date MUST be 2026-12-30 (7 working days skipping Dec 25 holiday)
EXEC dbo.sp_request_investigation_transfer @case_id=@case_w, @requested_by_party='Complainant',
     @reason='Working-day statutory deadline boundary test', @requested_by=1, @to_officer_id=6,
     @transfer_id=@tid_w OUTPUT, @transfer_number=@tn_w OUTPUT, @board_level=@bl_w OUTPUT, @filed_date='2026-12-18';

DECLARE @stored_due DATE = (SELECT due_by_date FROM dbo.investigation_transfers WHERE transfer_id = @tid_w);
INSERT INTO @r VALUES ('3c. Art. 18A Tier-1 application stores exact 7-working-day due_by_date (2026-12-30)', CONVERT(VARCHAR(10), @stored_due, 23), CASE WHEN @stored_due = '2026-12-30' THEN 'PASS' ELSE 'FAIL' END);

-- Negative 3d: Inactive Board Chairperson lacks quorum -> blocks board recommendation (50617)
UPDATE dbo.officers SET duty_status = 'On Leave' WHERE officer_id = 5;
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_record_board_recommendation @transfer_id=@tid_w, @recommendation='Recommend Approve',
       @recommended_by=73, @recommendation_note='Attempting recommendation while Chair is On Leave';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
UPDATE dbo.officers SET duty_status = 'Active' WHERE officer_id = 5;
INSERT INTO @r VALUES ('3d. NEGATIVE: Standing Board recommendation blocked when Chair is inactive/no quorum (50617)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50617 THEN 'PASS' ELSE 'FAIL' END);

-- Negative 3e: Inactive Standing Board (is_active = 0) -> blocks recommendation (50617)
UPDATE dbo.transfer_standing_boards SET is_active = 0 WHERE board_id = 1;
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_record_board_recommendation @transfer_id=@tid_w, @recommendation='Recommend Approve',
       @recommended_by=5, @recommendation_note='Attempting recommendation on inactive board';
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
UPDATE dbo.transfer_standing_boards SET is_active = 1 WHERE board_id = 1;
INSERT INTO @r VALUES ('3e. NEGATIVE: Inactive Standing Board cannot record recommendations (50617)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50617 THEN 'PASS' ELSE 'FAIL' END);

-- =====================================================================
-- SECTION 4 (2.1, 2.2, 2.3): FULL MULTI-SUSPECT, PROSECUTOR OWNERSHIP,
--                            REASSIGNMENT, PCPSA s.9(6) & COURT VERIFICATION
-- =====================================================================
DECLARE @inc_m INT, @case_m INT, @sA INT, @sB INT, @rep_int INT, @rep_cmp INT, @rev_int INT, @rev_cmp INT, @reas_id INT, @disp_id INT;
EXEC dbo.sp_report_incident @category_id=1, @area_id=1, @address='Multi-Suspect Compliance Plaza',
     @occurred_at='2026-12-01T15:00:00', @reported_by=20, @complainant_name='Complainant Multi', @national_id='35202-6622001-1', @incident_id=@inc_m OUTPUT;
EXEC dbo.sp_review_incident @incident_id=@inc_m, @outcome='Case Opened', @reviewed_by=1, @section_ids='3', @case_id=@case_m OUTPUT;
-- Backdate incident occurred/reported and FIR registered_at to 22 days ago to test Historical CrPC s.173 Interim SLA!
UPDATE dbo.incidents
SET occurred_at = DATEADD(DAY, -23, CAST(SYSDATETIME() AS DATETIME2(0))),
    reported_at = DATEADD(DAY, -22, CAST(SYSDATETIME() AS DATETIME2(0)))
WHERE incident_id = @inc_m;
UPDATE dbo.firs SET registered_at = DATEADD(DAY, -22, CAST(SYSDATETIME() AS DATETIME2(0))) WHERE incident_id = @inc_m;
EXEC dbo.sp_assign_officer @case_id=@case_m, @officer_id=2, @assignment_type='Primary', @assigned_by=64;
EXEC dbo.sp_identify_suspect @case_id=@case_m, @officer_id=2, @full_name='Accused One', @national_id='35202-6622101-1', @participant_id=@sA OUTPUT;
EXEC dbo.sp_identify_suspect @case_id=@case_m, @officer_id=2, @full_name='Accused Two', @national_id='35202-6622102-3', @participant_id=@sB OUTPUT;

-- Prepare INTERIM report (CrPC s.173 + PCPSA s.9(6))
EXEC dbo.sp_prepare_final_report @case_id=@case_m, @report_type='Challan', @prepared_by=2,
     @summary='Interim report filed pending PFSA forensic report.', @report_id=@rep_int OUTPUT, @report_stage='Interim';
EXEC dbo.sp_forward_final_report @rep_int, 64;
EXEC dbo.sp_check_final_report   @rep_int, 73;
EXEC dbo.sp_approve_final_report @rep_int, 5;

-- Negative 4a (2.3): Cross-division Prosecutor submission blocked (Model Town case -> Cantt ADPP #3 -> 50607)
SET @err = 0; SET @msg = 'no error';
BEGIN TRY
  EXEC dbo.sp_submit_to_prosecution @rep_int, 3, 5, @rev_int OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
INSERT INTO @r VALUES ('4a. NEGATIVE: Submitting Model Town Div report to Cantt Div ADPP blocked (50607)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50607 THEN 'PASS' ELSE 'FAIL' END);

-- Submit to in-jurisdiction Model Town ADPP (#1, officer 78)
EXEC dbo.sp_submit_to_prosecution @rep_int, 1, 5, @rev_int OUTPUT;

  -- Verify overdue unfiled case (>17d) is OVERDUE even while Under Scrutiny (2.5 independent of review stage!)
  DECLARE @sla_unfiled VARCHAR(25), @ov_flag_unfiled BIT;
  SELECT @sla_unfiled = sla_code, @ov_flag_unfiled = is_statutorily_overdue FROM dbo.v_challan_sla_scorecard WHERE case_id = @case_m;
  DECLARE @flag_cnt_before INT = (SELECT COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = @case_m);
  INSERT INTO @r VALUES (
    '4b. SLA & System Flags agree: 22d unfiled case is OVERDUE even while Under Prosecutor Scrutiny',
    CONCAT('sla=', @sla_unfiled, ', ov=', @ov_flag_unfiled, ', flag_cnt=', @flag_cnt_before),
    CASE WHEN @sla_unfiled = 'OVERDUE' AND @ov_flag_unfiled = 1 AND @flag_cnt_before = 1 THEN 'PASS' ELSE 'FAIL' END
  );

  -- Negative 4c (2.3): Silent takeover blocked — DDPP (#79) CANNOT silently review ADPP #1's assigned report!
  SET @err = 0; SET @msg = 'no error';
  BEGIN TRY
    EXEC dbo.sp_prosecutor_review_report @rev_int, 'Accepted for Filing', 79, NULL, 'Unauthorized takeover', 'Compelling - Postpone Trial', 'PFSA report awaited';
  END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
  INSERT INTO @r VALUES ('4c. NEGATIVE: Different prosecutor cannot silently hijack assigned review (50607)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50607 THEN 'PASS' ELSE 'FAIL' END);

  -- Negative 4d (2.3): Junior ADPP (#78) CANNOT call sp_reassign_prosecutor (50607)
  SET @err = 0; SET @msg = 'no error';
  BEGIN TRY
    EXEC dbo.sp_reassign_prosecutor @rev_int, 2, 78, 'Junior ADPP attempting reassignment', @reas_id OUTPUT;
  END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
  INSERT INTO @r VALUES ('4d. NEGATIVE: Junior ADPP cannot reassign prosecution review (50607)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50607 THEN 'PASS' ELSE 'FAIL' END);

  -- Positive 4e (2.3): Senior DDPP (#79) formally reassigns from ADPP #1 -> DDPP #2 with audit row!
  EXEC dbo.sp_reassign_prosecutor @rev_int, 2, 79, 'DDPP taking over complex multi-suspect interim scrutiny.', @reas_id OUTPUT;
  INSERT INTO @r VALUES (
    '4e. Senior DDPP formally reassigns review and writes immutable prosecution_reassignments record',
    CONCAT('reassignment_id=', @reas_id),
    CASE WHEN @reas_id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.prosecution_reassignments WHERE reassignment_id = @reas_id AND from_prosecutor_id = 1 AND to_prosecutor_id = 2) THEN 'PASS' ELSE 'FAIL' END
  );

  -- Negative 4f (2.3): PCPSA 2006 s.9(6) blocks accepting Interim report without interim_delay_assessment (50604)
  SET @err = 0; SET @msg = 'no error';
  BEGIN TRY
    EXEC dbo.sp_prosecutor_review_report @rev_int, 'Accepted for Filing', 79, NULL, 'Missing s.9(6) delay evaluation';
  END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = LEFT(ERROR_MESSAGE(), 140); END CATCH
  INSERT INTO @r VALUES ('4f. NEGATIVE: PCPSA 2006 s.9(6) requires delay assessment when accepting Interim report (50604)', CONCAT(@err, ': ', @msg), CASE WHEN @err = 50604 THEN 'PASS' ELSE 'FAIL' END);

  -- Positive 4g (2.3): DDPP (#79) accepts Interim report WITH PCPSA s.9(6) Compelling assessment & files in court!
  EXEC dbo.sp_prosecutor_review_report @rev_int, 'Accepted for Filing', 79, NULL, 'Interim scrutiny passed',
       'Compelling - Postpone Trial', 'PFSA forensic lab report legitimately pending; compelling grounds for trial postponement.';
  EXEC dbo.sp_file_report_in_court @rep_int, 79, 1, 'DPP-INT-2026-001';
  -- Simulate the Interim report having been filed on Day 15 (7 days ago -> within 17-day statutory window!)
  DISABLE TRIGGER dbo.trg_final_reports_rules ON dbo.final_reports;
  UPDATE dbo.final_reports SET court_submitted_at = DATEADD(DAY, -7, CAST(SYSDATETIME() AS DATETIME2(0))) WHERE report_id = @rep_int;
  ENABLE TRIGGER dbo.trg_final_reports_rules ON dbo.final_reports;

  -- Now prepare a Complete report on Day 22 (superseding Interim to is_current = 0 while Complete is still unfiled!)
  EXEC dbo.sp_prepare_final_report @case_id=@case_m, @report_type='Challan', @prepared_by=2,
       @summary='Complete Challan submitted after PFSA report received.', @report_id=@rep_cmp OUTPUT, @report_stage='Complete';

  -- Section 2.5 CRITICAL TEST: Historical on-time Interim filing MUST remain preserved in SLA AND produce 0 OVERDUE_CHALLAN flags!
  DECLARE @int_met BIT, @stat_met BIT, @still_ov BIT, @sla_after VARCHAR(25), @flag_cnt_after INT;
  SELECT @int_met = interim_filed_on_time, @stat_met = statutory_deadline_met, @still_ov = is_statutorily_overdue, @sla_after = sla_code
  FROM dbo.v_challan_sla_scorecard WHERE case_id = @case_m;
  SET @flag_cnt_after = (SELECT COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_CHALLAN' AND case_id = @case_m);
  INSERT INTO @r VALUES (
    '4g. HISTORICAL SLA (2.5): Superseded on-time Interim stays SUBMITTED_ON_TIME with 0 OVERDUE_CHALLAN flags',
    CONCAT('interim_ok=', @int_met, ', stat_met=', @stat_met, ', ov=', @still_ov, ', sla=', @sla_after, ', flags=', @flag_cnt_after),
    CASE WHEN @int_met = 1 AND @stat_met = 1 AND @still_ov = 0 AND @sla_after = 'SUBMITTED_ON_TIME' AND @flag_cnt_after = 0 THEN 'PASS' ELSE 'FAIL' END
  );

  -- Complete pipeline for Complete report -> Court filing
  EXEC dbo.sp_forward_final_report @rep_cmp, 64;
  EXEC dbo.sp_check_final_report   @rep_cmp, 73;
  EXEC dbo.sp_approve_final_report @rep_cmp, 5;
  EXEC dbo.sp_submit_to_prosecution @rep_cmp, 1, 5, @rev_cmp OUTPUT;
  EXEC dbo.sp_prosecutor_review_report @rev_cmp, 'Accepted for Filing', 78, NULL, 'Complete challan verified';
  EXEC dbo.sp_file_report_in_court @rep_cmp, 78, 1, 'DPP-CMP-2026-002';

  -- Negative 4h (2.2): Magistrate decision without judicial_order_no blocked (50621); decision before court filing blocked (50318); court mismatch blocked (50623)
  DECLARE @e_noord INT = 0, @e_baddt INT = 0, @e_badct INT = 0;
  BEGIN TRY EXEC dbo.sp_record_magistrate_decision @rep_cmp, 'Accepted', 78, NULL, 'Missing ref', 1, ''; END TRY BEGIN CATCH SET @e_noord = ERROR_NUMBER(); END CATCH
  BEGIN TRY EXEC dbo.sp_record_magistrate_decision @rep_cmp, 'Accepted', 78, '2026-01-01', 'Predates filing', 1, 'JM-BAD-DT'; END TRY BEGIN CATCH SET @e_baddt = ERROR_NUMBER(); END CATCH
  BEGIN TRY EXEC dbo.sp_record_magistrate_decision @rep_cmp, 'Accepted', 78, NULL, 'Wrong court', 2, 'JM-BAD-CT'; END TRY BEGIN CATCH SET @e_badct = ERROR_NUMBER(); END CATCH
  INSERT INTO @r VALUES (
    '4h. NEGATIVE (2.2): Magistrate decision blocks missing order ref (50621), pre-filing date (50318), court mismatch (50623)',
    CONCAT('noord=', @e_noord, ', baddt=', @e_baddt, ', badct=', @e_badct),
    CASE WHEN @e_noord = 50621 AND @e_baddt = 50318 AND @e_badct = 50623 THEN 'PASS' ELSE 'FAIL' END
  );

  -- Record valid Magistrate Acceptance
  EXEC dbo.sp_record_magistrate_decision @rep_cmp, 'Accepted', 78, NULL, 'Cognizance taken', 1, 'JM-MULTI-2026-01';

  -- Negative 4i (2.2): Police status proc CANNOT jump to court-controlled status Under Trial (50621); Judgment before filing blocked (50623)
  DECLARE @e_pol_ut INT = 0, @e_jud_dt INT = 0;
  BEGIN TRY EXEC dbo.sp_change_case_status @case_m, 'Under Trial', 1, 'Bypass trial'; END TRY BEGIN CATCH SET @e_pol_ut = ERROR_NUMBER(); END CATCH
  BEGIN TRY EXEC dbo.sp_record_judicial_disposition @case_m, 'Under Trial', 78, 1, 'TRIAL-BAD-DT', '2026-01-01', 'Predates filing'; END TRY BEGIN CATCH SET @e_jud_dt = ERROR_NUMBER(); END CATCH
  INSERT INTO @r VALUES (
    '4i. NEGATIVE (2.2): Police status bypass to Under Trial blocked (50621) & pre-filing judgment date blocked (50623)',
    CONCAT('pol_ut=', @e_pol_ut, ', jud_dt=', @e_jud_dt),
    CASE WHEN @e_pol_ut = 50621 AND @e_jud_dt = 50623 THEN 'PASS' ELSE 'FAIL' END
  );

  -- SECTION 2.1 CRITICAL MULTI-SUSPECT JUDICIAL OUTCOME TESTS!
  -- Step 1: Acquit Suspect A ONLY -> case MUST stay open/Under Trial, active IO assignment MUST stay open, Suspect B stays pending!
  EXEC dbo.sp_record_judicial_disposition @case_id=@case_m, @disposition_status='Acquitted', @recorded_by=78,
       @court_id=1, @court_case_no='JM-VERDICT-A-01', @judgment_summary='Suspect A acquitted under s.249-A CrPC; trial continues against Suspect B.',
       @participant_id=@sA, @suspect_outcome='Acquitted', @disposition_id=@disp_id OUTPUT;

  DECLARE @st_after_a INT, @closed_a DATETIME2(0), @active_io_a INT, @out_a VARCHAR(35), @out_b VARCHAR(35);
  SELECT @st_after_a = status_id, @closed_a = closed_at FROM dbo.cases WHERE case_id = @case_m;
  SELECT @active_io_a = COUNT(*) FROM dbo.case_assignments WHERE case_id = @case_m AND end_date IS NULL;
  SELECT @out_a = judicial_outcome FROM dbo.suspect_details WHERE participant_id = @sA;
  SELECT @out_b = judicial_outcome FROM dbo.suspect_details WHERE participant_id = @sB;
  INSERT INTO @r VALUES (
    '4j. MULTI-SUSPECT (2.1): Acquitting Suspect A leaves case Under Trial (not closed), IO active, Suspect B pending',
    CONCAT('st=', @st_after_a, ', closed=', CASE WHEN @closed_a IS NULL THEN 'NULL' ELSE 'SET' END, ', active_io=', @active_io_a, ', A=', @out_a, ', B=', ISNULL(@out_b,'Pending')),
    CASE WHEN @st_after_a = 23 AND @closed_a IS NULL AND @active_io_a >= 1 AND @out_a = 'Acquitted' AND @out_b IS NULL THEN 'PASS' ELSE 'FAIL' END
  );

  -- Negative 4k: Whole-case disposal BLOCKED while Suspect B still pending (50624) & altering Acquitted Suspect A BLOCKED (50624)!
  DECLARE @e_early_close INT = 0, @e_flip_a INT = 0;
  BEGIN TRY
    EXEC dbo.sp_record_judicial_disposition @case_m, 'Acquitted', 78, 1, 'JM-PREMATURE', NULL, 'Premature whole-case acquittal while Suspect B pending';
  END TRY BEGIN CATCH SET @e_early_close = ERROR_NUMBER(); END CATCH
  BEGIN TRY
    EXEC dbo.sp_record_judicial_disposition @case_m, 'Convicted', 78, 1, 'JM-CONTRA', NULL, 'Contradictory flip on already-acquitted suspect', @sA, 'Convicted';
  END TRY BEGIN CATCH SET @e_flip_a = ERROR_NUMBER(); END CATCH
  INSERT INTO @r VALUES (
    '4k. NEGATIVE (2.1): Blocks premature whole-case closure (50624) and contradictory suspect verdict flip (50624)',
    CONCAT('early_close=', @e_early_close, ', flip_a=', @e_flip_a),
    CASE WHEN @e_early_close = 50624 AND @e_flip_a = 50624 THEN 'PASS' ELSE 'FAIL' END
  );

  -- Step 2: Convict Suspect B -> Mixed verdicts (A=Acquitted, B=Convicted)! Whole-case Acquitted/Convicted blocked (50624); Disposed by Court SUCCEEDS!
  EXEC dbo.sp_record_judicial_disposition @case_id=@case_m, @disposition_status='Convicted', @recorded_by=78,
       @court_id=1, @court_case_no='JM-VERDICT-B-02', @judgment_summary='Suspect B convicted under PPC 379 to 2 years RI.',
       @participant_id=@sB, @suspect_outcome='Convicted';

  DECLARE @e_mix_acq INT = 0, @e_mix_con INT = 0;
  BEGIN TRY EXEC dbo.sp_record_judicial_disposition @case_m, 'Acquitted', 78, 1, 'JM-MIX-A', NULL, 'Invalid uniform acquittal on mixed case'; END TRY BEGIN CATCH SET @e_mix_acq = ERROR_NUMBER(); END CATCH
  BEGIN TRY EXEC dbo.sp_record_judicial_disposition @case_m, 'Convicted', 78, 1, 'JM-MIX-C', NULL, 'Invalid uniform conviction on mixed case'; END TRY BEGIN CATCH SET @e_mix_con = ERROR_NUMBER(); END CATCH

  EXEC dbo.sp_record_judicial_disposition @case_id=@case_m, @disposition_status='Disposed by Court', @recorded_by=78,
       @court_id=1, @court_case_no='JM-FINAL-2026-03', @judgment_summary='Mixed verdicts finalized: Suspect A acquitted, Suspect B convicted.';

  DECLARE @final_st INT, @final_closed DATETIME2(0), @final_io INT, @disp_hist INT;
  SELECT @final_st = status_id, @final_closed = closed_at FROM dbo.cases WHERE case_id = @case_m;
  SELECT @final_io = COUNT(*) FROM dbo.case_assignments WHERE case_id = @case_m AND end_date IS NULL;
  SELECT @disp_hist = COUNT(*) FROM dbo.judicial_dispositions WHERE case_id = @case_m;
  INSERT INTO @r VALUES (
    '4l. MULTI-SUSPECT (2.1): Mixed-verdict case rejects uniform Acquitted/Convicted (50624) & closes via Disposed by Court with 3 immutable orders',
    CONCAT('mixA=', @e_mix_acq, ', mixC=', @e_mix_con, ', st=', @final_st, ', closed=', CASE WHEN @final_closed IS NOT NULL THEN 'SET' ELSE 'NULL' END, ', open_io=', @final_io, ', orders=', @disp_hist),
    CASE WHEN @e_mix_acq = 50624 AND @e_mix_con = 50624 AND @final_st = 27 AND @final_closed IS NOT NULL AND @final_io = 0 AND @disp_hist = 3 THEN 'PASS' ELSE 'FAIL' END
  );

  -- Negative 4m: Immutability of judicial_dispositions & prosecution_reassignments (50609)
  DECLARE @e_del_jd INT = 0, @e_del_ra INT = 0;
  BEGIN TRY DELETE FROM dbo.judicial_dispositions WHERE disposition_id = @disp_id; END TRY BEGIN CATCH SET @e_del_jd = ERROR_NUMBER(); END CATCH
  BEGIN TRY DELETE FROM dbo.prosecution_reassignments WHERE reassignment_id = @reas_id; END TRY BEGIN CATCH SET @e_del_ra = ERROR_NUMBER(); END CATCH
  INSERT INTO @r VALUES (
    '4m. NEGATIVE: DELETE blocked on judicial_dispositions & prosecution_reassignments (50609)',
    CONCAT('del_jd=', @e_del_jd, ', del_ra=', @e_del_ra),
    CASE WHEN @e_del_jd = 50609 AND @e_del_ra = 50609 THEN 'PASS' ELSE 'FAIL' END
  );

-- =====================================================================
-- SECTION 5 (2.7): CUSTODY OVERDUE BREACH PRESERVATION, JUDICIAL PRISON/WARRANT & BAIL ORDER REF
-- =====================================================================
DECLARE @c_late INT, @rm_late INT, @b_test INT;
DECLARE @ago30 DATETIME2(0) = DATEADD(HOUR, -30, CAST(SYSDATETIME() AS DATETIME2(0)));
EXEC dbo.sp_start_custody 3, 1, 'Overdue preservation test arrest', 1, @ago30, @c_late OUTPUT;

-- Negative 5a: Remand order_date before arrest date blocked (50610); Judicial Remand via sp_grant_remand blocked (50611)
DECLARE @e_rm_dt INT = 0, @e_rm_jud INT = 0;
BEGIN TRY EXEC dbo.sp_grant_remand @c_late, 3, 1, 'JM Sec 30', 'Predates arrest', @rm_late OUTPUT, 1, 'REM-BAD-DT', '2020-01-01'; END TRY BEGIN CATCH SET @e_rm_dt = ERROR_NUMBER(); END CATCH
BEGIN TRY EXEC dbo.sp_grant_remand @c_late, 3, 1, 'JM Sec 30', 'Wrong proc', @rm_late OUTPUT, 1, 'REM-JUD-01', NULL, 'Judicial Remand'; END TRY BEGIN CATCH SET @e_rm_jud = ERROR_NUMBER(); END CATCH
INSERT INTO @r VALUES (
  '5a. NEGATIVE (2.7): Remand before arrest blocked (50610) & Judicial Remand via police remand proc blocked (50611)',
  CONCAT('rm_dt=', @e_rm_dt, ', rm_jud=', @e_rm_jud),
  CASE WHEN @e_rm_dt = 50610 AND @e_rm_jud = 50611 THEN 'PASS' ELSE 'FAIL' END
);

-- Positive 5b: Recording a late remand after 30h MUST preserve had_24h_breach = 1 AND raise CUSTODY_LATE_BREACH flag!
EXEC dbo.sp_grant_remand @c_late, 4, 1, 'JM Sec 30 Lahore', 'Late physical remand order', @rm_late OUTPUT, 1, 'REM-LATE-2026-01';
DECLARE @had_b BIT, @b_hrs DECIMAL(7,1), @rm_ov BIT, @b_flag INT;
SELECT @had_b = had_24h_breach, @b_hrs = breach_hours FROM dbo.custody_records WHERE custody_id = @c_late;
SELECT @rm_ov = was_overdue_before_order FROM dbo.custody_remands WHERE remand_id = @rm_late;
SET @b_flag = (SELECT COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'CUSTODY_LATE_BREACH' AND record_id = @c_late);
INSERT INTO @r VALUES (
  '5b. LATE CUSTODY BREACH PRESERVED (2.7): Late remand does NOT erase 24h breach (had_24h_breach=1 + CUSTODY_LATE_BREACH flag)',
  CONCAT('breach=', @had_b, ', hrs=', @b_hrs, ', rm_ov=', @rm_ov, ', flag=', @b_flag),
  CASE WHEN @had_b = 1 AND @b_hrs >= 5.5 AND @rm_ov = 1 AND @b_flag = 1 THEN 'PASS' ELSE 'FAIL' END
);

-- Negative 5c: Judicial custody transfer without prison OR without jail warrant blocked (50611)
DECLARE @e_nopr INT = 0, @e_nowr INT = 0;
BEGIN TRY EXEC dbo.sp_end_custody @c_late, 'Sent to Judicial Custody', 1, NULL, 'Missing prison', NULL, 'JW-100'; END TRY BEGIN CATCH SET @e_nopr = ERROR_NUMBER(); END CATCH
BEGIN TRY EXEC dbo.sp_end_custody @c_late, 'Sent to Judicial Custody', 1, NULL, 'Missing warrant', 'Camp Jail Lahore', NULL; END TRY BEGIN CATCH SET @e_nowr = ERROR_NUMBER(); END CATCH
INSERT INTO @r VALUES (
  '5c. NEGATIVE (2.7): Judicial custody transfer requires BOTH prison name and jail warrant (50611)',
  CONCAT('no_prison=', @e_nopr, ', no_warrant=', @e_nowr),
  CASE WHEN @e_nopr = 50611 AND @e_nowr = 50611 THEN 'PASS' ELSE 'FAIL' END
);

-- Negative 5d: Bail decision without court_order_no blocked (50621)
DECLARE @e_bail_ord INT = 0;
EXEC dbo.sp_record_bail_application 2, 6, 'Post-arrest', 2, NULL, 1, 'Bail order ref test', @b_test OUTPUT;
BEGIN TRY EXEC dbo.sp_record_bail_decision @b_test, 'Granted', 1, NULL, 'Missing order no', ''; END TRY BEGIN CATCH SET @e_bail_ord = ERROR_NUMBER(); END CATCH
INSERT INTO @r VALUES (
  '5d. NEGATIVE (2.7): Court bail decision requires non-empty court_order_no (50621)',
  CONCAT('err=', @e_bail_ord),
  CASE WHEN @e_bail_ord = 50621 THEN 'PASS' ELSE 'FAIL' END
);

-- =====================================================================
-- SECTION 6 (Phase 3 & 5): ACID UNIQUENESS, INTEGRITY & ROLLBACK CHECKS
-- =====================================================================
DECLARE @e_dup_fir INT = 0, @e_dup_io INT = 0, @rb_before INT, @rb_after INT;
-- 6a. Duplicate FIR (station_id, fir_year, fir_no) rejected by unique constraint (2627/2601)
BEGIN TRY
  INSERT INTO dbo.firs (incident_id, station_id, fir_no, registered_by, registered_at, narrative)
  SELECT TOP 1 incident_id, station_id, fir_no, registered_by, registered_at, 'Duplicate FIR number attempt'
  FROM dbo.firs ORDER BY fir_id;
END TRY BEGIN CATCH SET @e_dup_fir = ERROR_NUMBER(); END CATCH

-- 6b. Duplicate active Primary IO on same open case rejected by filtered unique index (2601/50107)
BEGIN TRY
  INSERT INTO dbo.case_assignments (case_id, officer_id, assignment_type, start_date, end_date, assigned_by)
  VALUES (1, 6, 'Primary', CAST(SYSDATETIME() AS DATE), NULL, 64);
END TRY BEGIN CATCH SET @e_dup_io = ERROR_NUMBER(); END CATCH

-- 6c. Explicit ACID rollback leaves zero orphaned rows
SET @rb_before = (SELECT COUNT(*) FROM dbo.investigation_updates WHERE case_id = 1);
BEGIN TRANSACTION;
  INSERT INTO dbo.investigation_updates (case_id, officer_id, update_note) VALUES (1, 2, 'Rolled back transactional diary test');
ROLLBACK TRANSACTION;
SET @rb_after = (SELECT COUNT(*) FROM dbo.investigation_updates WHERE case_id = 1);

INSERT INTO @r VALUES (
  '6a. ACID & Integrity: duplicate FIR unique index (2627/2601), duplicate Primary IO index (2601), clean rollback',
  CONCAT('dup_fir=', @e_dup_fir, ', dup_io=', @e_dup_io, ', rb_diff=', (@rb_after - @rb_before)),
  CASE WHEN @e_dup_fir IN (2601, 2627) AND @e_dup_io IN (2601, 2627, 50107) AND @rb_after = @rb_before THEN 'PASS' ELSE 'FAIL' END
);

-- 6d. JSON Audit trail records post_code + old_value + new_value on final compliance tables
DECLARE @aud_jd INT = (SELECT COUNT(*) FROM dbo.audit_logs WHERE table_name = 'judicial_dispositions' AND new_value IS NOT NULL);
DECLARE @aud_pr INT = (SELECT COUNT(*) FROM dbo.audit_logs WHERE table_name = 'prosecution_reviews' AND new_value IS NOT NULL);
INSERT INTO @r VALUES (
  '6b. JSON Audit Detail: judicial_dispositions & prosecution_reviews log structured JSON snapshots',
  CONCAT('jd_audit=', @aud_jd, ', pr_audit=', @aud_pr),
  CASE WHEN @aud_jd >= 1 AND @aud_pr >= 1 THEN 'PASS' ELSE 'FAIL' END
);

SELECT n, test_name, result, got FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
