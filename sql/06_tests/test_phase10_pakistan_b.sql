-- =====================================================================
-- test_phase10_pakistan_b.sql  (Phase 10, Member B)
-- Comprehensive PASS/FAIL verification for the Pakistani (Punjab) district police system (Lahore):
--   1. Ranks (11 ranks, short_code, rank_level, is_gazetted for DSP+)
--   2. Designations (9 posts, is_current history preserved, delete blocked, rank minimums)
--   3. District structure (Lahore -> 4 sub-divisions -> 10 stations, branches, 3-5+ officers/station, >= 300 incidents over 12 months of 2026)
--   4. Workflow (complaints, s.154 cognizable FIR vs s.155 non-cognizable daily register, 14 statuses,
--                bail_records incl. Murder, s.161 statements, s.173 final reports, case_links, case_teams/JIT, no FIR delete)
--   5. Authority rules & negative cases (Constable/HC blocked as IO, ASI blocked on serious offences,
--                SI cannot be sole IO on Murder, IO/SHO cannot review own report, SDPO must be DSP+,
--                only SHO/SDPO/SP can assign or close, Cancellation/Untraced needs Magistrate acceptance)
--   6. System flags (LATE_FIR, CUSTODY_OVER_24H, REMAND_OVER_15D, OVERDUE_SUMMONS, IO_OVERLOADED)
--   7. Login metadata & role visibility scopes (sp_app_login)
-- Every mutating check rolls back its transaction so seed data stays untouched.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(120), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @err INT, @msg VARCHAR(400);
DECLARE @inc INT, @case INT, @fr INT, @bail INT, @link INT, @tm INT, @cust INT, @rm INT, @is_cog BIT;

-- =====================================================================
-- 1. RANKS
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.ranks WHERE short_code IS NOT NULL AND rank_level BETWEEN 1 AND 11;
INSERT @r VALUES ('1.1 All 12 ranks (incl. distinct ASP & DSP) have level numbers and short codes', CASE WHEN @n = 12 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM dbo.ranks WHERE (rank_level >= 6 AND is_gazetted = 1) OR (rank_level < 6 AND is_gazetted = 0);
INSERT @r VALUES ('1.2 Gazetted flag is 1 for ASP/DSP (level 6) and above, 0 for Inspector and below', CASE WHEN @n = 12 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of 12 correct'));

-- =====================================================================
-- 2. DESIGNATIONS & HISTORY (delete nothing, is_current)
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.designations;
INSERT @r VALUES ('2.1 All Pakistani police designations are seeded (>= 9, Phase 11 = 14)', CASE WHEN @n >= 9 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM dbo.officer_designations WHERE is_current = 0;
INSERT @r VALUES ('2.2 Designation history rows (is_current = 0) are preserved', CASE WHEN @n >= 3 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n, ' history rows'));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY DELETE FROM dbo.officer_designations WHERE officer_designation_id = 1; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.3 NEGATIVE: Deleting officer_designations is blocked (50350)', CASE WHEN @err = 50350 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY
  -- Officer 20 is Constable (rank 1); cannot hold SHO designation (min rank 4)
  EXEC dbo.sp_assign_officer_designation 20, 3, 1, 2, 1, 9, 'Invalid promotion test';
END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.4 NEGATIVE: Constable cannot be assigned SHO designation (50386)', CASE WHEN @err = 50386 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- Positive designation change preserves old row as is_current = 0 (Officer 26 is Investigation wing -> In-Charge Investigation designation 15)
BEGIN TRANSACTION;
DECLARE @od_before INT = (SELECT COUNT(*) FROM dbo.officer_designations WHERE officer_id = 26);
EXEC dbo.sp_assign_officer_designation 26, 15, 4, 2, 1, 9, 'Temporary In-Charge Investigation rotation';
SELECT @n = COUNT(*) FROM dbo.officer_designations WHERE officer_id = 26;
SELECT @n2 = COUNT(*) FROM dbo.officer_designations WHERE officer_id = 26 AND is_current = 1;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.5 Changing designation archives prior row (is_current = 0) without deleting', CASE WHEN @n = @od_before + 1 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n, ', current=', @n2));

-- =====================================================================
-- 3. DISTRICT STRUCTURE & LAHORE SEED DATA
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.districts WHERE district_name = 'Lahore';
SELECT @n2 = COUNT(*) FROM dbo.sub_divisions WHERE district_id = 1;
INSERT @r VALUES ('3.1 Lahore district seeded with >= 4 sub-divisions (6 circles in FYP Phase 1)', CASE WHEN @n = 1 AND @n2 >= 4 THEN 'PASS' ELSE 'FAIL' END, CONCAT('districts=', @n, ', sub_divisions=', @n2));

SELECT @n = COUNT(*) FROM dbo.police_stations ps
WHERE ps.sub_division_id IS NOT NULL AND ps.sho_officer_id IS NOT NULL
  AND ps.station_name IN ('Gulberg Police Station','Model Town Police Station','Defence Area (A) Police Station','Johar Town Police Station',
                          'Iqbal Town Police Station','Shalimar Police Station','South Cantt Police Station','Ravi Road Police Station',
                          'New Anarkali Police Station','Old Anarkali Police Station','Township Police Station');
INSERT @r VALUES ('3.2 All 11 representative Lahore police stations seeded with circle and SHO', CASE WHEN @n = 11 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n, ' of 11'));

SELECT @n = COUNT(*) FROM dbo.police_stations ps
WHERE (SELECT COUNT(*) FROM dbo.officers o WHERE o.station_id = ps.station_id) >= 3
  AND EXISTS (SELECT 1 FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.branch = 'Investigation')
  AND EXISTS (SELECT 1 FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.branch = 'Operations');
INSERT @r VALUES ('3.3 Every station has >= 3 officers covering Investigation and Operations branches', CASE WHEN @n = 11 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of 11 stations'));

SELECT @n = COUNT(*) FROM dbo.incidents WHERE YEAR(occurred_at) = 2026;
SELECT @n2 = COUNT(DISTINCT MONTH(occurred_at)) FROM dbo.incidents WHERE YEAR(occurred_at) = 2026;
INSERT @r VALUES ('3.4 At least 300 seeded incidents spread across all 12 months of 2026', CASE WHEN @n >= 300 AND @n2 = 12 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' incidents across ', @n2, ' months'));

SELECT @n = COUNT(*) FROM dbo.incidents WHERE DATEPART(HOUR, occurred_at) BETWEEN 17 AND 23;
SELECT @n2 = COUNT(*) FROM dbo.incidents;
INSERT @r VALUES ('3.5 Seeded incident hours are realistically evening-weighted (>= 45% in 17:00-23:59)', CASE WHEN @n * 100 / NULLIF(@n2, 0) >= 45 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of ', @n2, ' (', @n * 100 / NULLIF(@n2, 0), '%)'));

SELECT @n = COUNT(*) FROM dbo.locations WHERE latitude BETWEEN 31.30 AND 31.70 AND longitude BETWEEN 74.15 AND 74.55;
INSERT @r VALUES ('3.6 Real Lahore locations with valid lat/lng coordinates are seeded (>= 25)', CASE WHEN @n >= 25 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n, ' geocoded locations'));

-- =====================================================================
-- 4. WORKFLOW: COMPLAINTS, COGNIZABLE vs NON-COGNIZABLE, STATUSES, BAIL, STATEMENTS, LINKS, TEAMS
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.case_statuses
WHERE status_name IN ('Complaint Submitted','Under Initial Review','FIR Registered','Investigation Assigned',
                      'Investigation In Progress','Suspect Identified','Arrested','Awaiting Court Proceedings',
                      'Bail Granted','Bail Rejected','Challan Submitted','Untraced','Cancellation Recommended','Closed');
INSERT @r VALUES ('4.1 All 14 Pakistani workflow case statuses exist in case_statuses', CASE WHEN @n = 14 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n, ' of 14'));

-- Reporting Officer records a non-cognizable complaint (PPC 504 = section 8); SHO Gulberg (officer 1) cannot open FIR for it
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_record_complaint 3, 1, 1, 19, 1, '2026-12-01T19:00:00', 'Verbal insult at Liberty Market (titled Murder falsely)', '8', @inc OUTPUT, @is_cog OUTPUT;
BEGIN TRY
  EXEC dbo.sp_review_incident @inc, 'Case Opened', 1, NULL, NULL, @case OUTPUT;
END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.2 Non-cognizable classification comes from legal sections (not title) and blocks FIR (50222)', CASE WHEN @is_cog = 0 AND @err = 50222 THEN 'PASS' ELSE 'FAIL' END, CONCAT('is_cog=', @is_cog, ', err=', @err));

-- Non-cognizable complaint goes to Daily Register (s.155) and is referred to Magistrate
BEGIN TRANSACTION;
EXEC dbo.sp_record_complaint 3, 1, 1, 19, 1, '2026-12-01T19:00:00', 'Simple insult complaint', '8', @inc OUTPUT, @is_cog OUTPUT;
EXEC dbo.sp_review_incident @inc, 'Non-Cognizable (s.155)', 1, 'Non-cognizable PPC 504; referred to Area Magistrate under s.155';
SELECT @n = COUNT(*) FROM dbo.v_daily_register WHERE incident_id = @inc AND referred_to_magistrate = 1;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.3 Non-cognizable complaint recorded in Daily Register (s.155) with Magistrate referral', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- NEGATIVE: Auditor / IO cannot record a complaint (must be Reporting Officer / Duty Officer / SHO)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY
  EXEC dbo.sp_record_complaint 1, 1, 1, 11, 1, '2026-12-01T19:00:00', 'Auditor trying to log complaint', '3', @inc OUTPUT, @is_cog OUTPUT;
END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.4 NEGATIVE: Auditor cannot record a complaint (50352)', CASE WHEN @err = 50352 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- NEGATIVE: Never delete an FIR (CrPC s.154)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY DELETE FROM dbo.firs WHERE fir_id = 1; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.5 NEGATIVE: Deleting an FIR is always blocked (50351)', CASE WHEN @err = 50351 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- Bail records: allowed to record court bail decision EVEN FOR MURDER; separate from investigation status; immutable once decided
DECLARE @m_case INT = (SELECT TOP 1 c.case_id FROM dbo.cases c JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
                       JOIN dbo.incidents i ON i.incident_id = ci.incident_id
                       JOIN dbo.case_participants cp ON cp.case_id = c.case_id AND cp.role_in_case = 'Suspect'
                       WHERE i.category_id = 7 AND c.status_id <> 5 ORDER BY c.case_id);
DECLARE @m_part INT = (SELECT TOP 1 participant_id FROM dbo.case_participants WHERE case_id = @m_case AND role_in_case = 'Suspect');
DECLARE @m_sho  INT = (SELECT TOP 1 ps.sho_officer_id FROM dbo.case_incidents ci JOIN dbo.incidents i ON i.incident_id = ci.incident_id JOIN dbo.police_stations ps ON ps.station_id = i.station_id WHERE ci.case_id = @m_case AND ci.link_type = 'Original');
DECLARE @m_st_before INT = (SELECT status_id FROM dbo.cases WHERE case_id = @m_case);
DECLARE @m_st_after INT;
BEGIN TRANSACTION;
EXEC dbo.sp_record_bail_application @m_case, @m_part, 'Post-arrest', 3, '2026-12-01', @m_sho, 'Filed in LHC', @bail OUTPUT;
EXEC dbo.sp_record_bail_decision @bail, 'Granted', @m_sho, '2026-12-05', 'High Court granted bail on further inquiry', 'BAIL-HC-2026-157';
SELECT @m_st_after = status_id FROM dbo.cases WHERE case_id = @m_case;
SELECT @n = COUNT(*) FROM dbo.bail_records WHERE bail_id = @bail AND decision = 'Granted';
SET @err = 0;
BEGIN TRY EXEC dbo.sp_record_bail_decision @bail, 'Rejected', @m_sho, '2026-12-06', 'Attempt overwrite'; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.6 Bail court outcome recorded even for Murder, separate from case status, immutable once decided (50370)',
  CASE WHEN @n = 1 AND @m_st_before = @m_st_after AND @err = 50370 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('bail_recorded=', @n, ', status_unchanged=', CASE WHEN @m_st_before = @m_st_after THEN 'yes' ELSE 'no' END, ', overwrite_err=', @err));

-- s.161 statements
SELECT @n = COUNT(*) FROM dbo.v_statements_s161 WHERE section_ref = 'CrPC s.161';
INSERT @r VALUES ('4.7 Statements (s.161) view exposes case/participant statements with IO metadata', CASE WHEN @n >= 10 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n, ' statements'));

-- Case links (IO coordination, separate FIRs never merged)
BEGIN TRANSACTION;
EXEC dbo.sp_link_cases_coordination 6, 2, 'Same Gang', 'Joint IO coordination across Anarkali and Gulberg', 2, 1, 'Confirmed', @link OUTPUT;
SELECT @n = COUNT(*) FROM dbo.case_links WHERE link_id = @link AND case_id_1 = 2 AND case_id_2 = 6;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.8 Case links store smaller case_id first and support IO coordination without merging FIRs', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- Case teams / JIT: requires High/Critical priority + SHO approval (officer 1) + SP approval (officer 5, distinct officers)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY
  -- Case 1 is Normal priority (Theft) -> rejected
  EXEC dbo.sp_create_case_team_member 1, 26, 'Co-Investigator', 'JIT', 1, 5, 'Should fail on Normal priority', @tm OUTPUT;
END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.9 NEGATIVE: JIT/Specialized Team rejected on Normal priority case (50375)', CASE WHEN @err = 50375 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY
  -- Case 2 is High priority (Robbery), but officer 21 is Inspector (not SP!) -> rejected 50377
  EXEC dbo.sp_create_case_team_member 2, 26, 'Co-Investigator', 'Specialized Team', 1, 21, 'Inspector cannot give SP approval', @tm OUTPUT;
END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.10 NEGATIVE: JIT/Specialized Team requires SP-level approval (50377)', CASE WHEN @err = 50377 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

BEGIN TRANSACTION;
EXEC dbo.sp_create_case_team_member 2, 26, 'Co-Investigator', 'Specialized Team', 1, 5, 'Approved by SHO Gulberg + SP Investigation', @tm OUTPUT;
SELECT @n = COUNT(*) FROM dbo.case_teams WHERE team_member_id = @tm;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.11 High/Critical priority case team succeeds with SHO + SP approval', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- =====================================================================
-- 5. AUTHORITY RULES & NEGATIVE CASES
-- =====================================================================
-- 5.1 NEGATIVE: Constable cannot be assigned as Primary IO (50355)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 20, 'Primary', NULL, NULL, 21; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.1 NEGATIVE: Constable cannot be assigned as Primary IO (50355)', CASE WHEN @err = 50355 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 5.2 NEGATIVE: Head Constable cannot be assigned as Primary IO (50355)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 19, 'Primary', NULL, NULL, 21; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.2 NEGATIVE: Head Constable cannot be assigned as Primary IO (50355)', CASE WHEN @err = 50355 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 5.3 POSITIVE: ASI CAN be assigned as Primary IO on a normal Theft case (case 8)
BEGIN TRANSACTION;
EXEC dbo.sp_assign_officer 8, 27, 'Primary', NULL, NULL, 21;
SELECT @n = COUNT(*) FROM dbo.case_assignments WHERE case_id = 8 AND officer_id = 27 AND assignment_type = 'Primary' AND end_date IS NULL;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.3 POSITIVE: ASI can be assigned as Primary IO on a normal Theft case', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- 5.4 NEGATIVE: ASI cannot be assigned as Primary IO on a serious Kidnapping case (50356)
DECLARE @kidnap_case INT = (SELECT TOP 1 c.case_id FROM dbo.cases c JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
                            JOIN dbo.incidents i ON i.incident_id = ci.incident_id WHERE i.category_id = 8 AND c.status_id <> 5 ORDER BY c.case_id);
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer @kidnap_case, 27, 'Primary', NULL, NULL, 62; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.4 NEGATIVE: ASI cannot be assigned as Primary IO on a serious Kidnapping case (50356)', CASE WHEN @err = 50356 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 5.5 NEGATIVE: SI cannot be the SOLE Primary IO on a Murder case (no JIT) (50357)
DECLARE @murder_no_jit INT = (
  SELECT TOP 1 c.case_id FROM dbo.cases c JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN dbo.incidents i ON i.incident_id = ci.incident_id
  WHERE i.category_id = 7 AND c.status_id <> 5 AND NOT EXISTS (SELECT 1 FROM dbo.case_teams ct WHERE ct.case_id = c.case_id AND ct.is_current = 1)
  ORDER BY c.case_id);
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer @murder_no_jit, 26, 'Primary', NULL, NULL, 62; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.5 NEGATIVE: SI cannot be the sole IO on a Murder case without Inspector+ or JIT (50357)', CASE WHEN @err = 50357 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 5.6 POSITIVE: Inspector (officer 18) CAN be assigned as Primary IO on that Murder case
BEGIN TRANSACTION;
EXEC dbo.sp_assign_officer @murder_no_jit, 18, 'Primary', NULL, NULL, 62;
SELECT @n = COUNT(*) FROM dbo.case_assignments WHERE case_id = @murder_no_jit AND officer_id = 18 AND assignment_type = 'Primary' AND end_date IS NULL;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.6 POSITIVE: Inspector can be assigned as Primary IO on a Murder case', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- 5.7 NEGATIVE: Non-SHO (IO officer 2) cannot assign an IO to a case (50102)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 26, 'Primary', NULL, NULL, 2; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.7 NEGATIVE: IO cannot assign officers to a case; SHO authority required (50102)', CASE WHEN @err = 50102 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 5.8 Final report chain: assigned IO (officer 12) prepares -> IC_INV Anarkali (70) forwards -> DSP_INV City (68) reviews; self-forward & Inspector review blocked!
DECLARE @err_self_fwd INT = 0, @err_insp_chk INT = 0;

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Challan', 12, 'Challan prepared by IO with recovered evidence.', @fr OUTPUT;
BEGIN TRY EXEC dbo.sp_forward_final_report @fr, 12; END TRY BEGIN CATCH SET @err_self_fwd = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Challan', 12, 'Challan prepared by IO with recovered evidence.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 70;
BEGIN TRY EXEC dbo.sp_check_final_report @fr, 1; END TRY BEGIN CATCH SET @err_insp_chk = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Challan', 12, 'Challan prepared by IO with recovered evidence.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 70;
EXEC dbo.sp_check_final_report @fr, 68;
SELECT @n = COUNT(*) FROM dbo.final_reports WHERE report_id = @fr AND forwarded_by = 70 AND checked_by = 68;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.8 Final report chain: IO prepares, IC_INV forwards, DSP_INV reviews; Inspector review rejected (50312)',
  CASE WHEN @err_self_fwd = 50358 AND @err_insp_chk = 50312 AND @n = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('self_fwd=', @err_self_fwd, ', insp_chk=', @err_insp_chk, ', completed=', @n));

-- 5.9 NEGATIVE: An officer cannot review/approve their own final report (50313)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'IO drafted report', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 70;
BEGIN TRY EXEC dbo.sp_check_final_report @fr, 12; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.9 NEGATIVE: An officer cannot review or approve their own final report (50313)', CASE WHEN @err = 50313 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 5.10 Cancellation / Untraced does NOT auto-close; requires full 7-stage filing + Magistrate Accepted before closing; stays reopenable
DECLARE @err_no_mag INT = 0, @st_closed INT = 0, @st_reopen INT = 0, @p10rev INT;

BEGIN TRANSACTION;
EXEC dbo.sp_set_evidence_disposition 10, 'Returned', 11;
EXEC dbo.sp_prepare_final_report 6, 'Cancellation Recommended', 12, 'Complaint found civil in nature; cancellation recommended.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 70;
EXEC dbo.sp_check_final_report @fr, 68;
EXEC dbo.sp_approve_final_report @fr, 62;
EXEC dbo.sp_submit_to_prosecution @fr, 2, 62, @p10rev OUTPUT;
EXEC dbo.sp_prosecutor_review_report @p10rev, 'Accepted for Filing', 79, NULL, 'Cancellation scrutinized under PCPSA s.9';
EXEC dbo.sp_file_report_in_court @fr, 79, 1, 'DPP-P10-510A';
BEGIN TRY EXEC dbo.sp_change_case_status 6, 'Closed', 23, 'Try closing before Magistrate order', 'Withdrawn'; END TRY
BEGIN CATCH SET @err_no_mag = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
EXEC dbo.sp_set_evidence_disposition 10, 'Returned', 11;
EXEC dbo.sp_prepare_final_report 6, 'Cancellation Recommended', 12, 'Complaint found civil in nature; cancellation recommended.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 70;
EXEC dbo.sp_check_final_report @fr, 68;
EXEC dbo.sp_approve_final_report @fr, 62;
EXEC dbo.sp_submit_to_prosecution @fr, 2, 62, @p10rev OUTPUT;
EXEC dbo.sp_prosecutor_review_report @p10rev, 'Accepted for Filing', 79, NULL, 'Cancellation scrutinized under PCPSA s.9';
EXEC dbo.sp_file_report_in_court @fr, 79, 1, 'DPP-P10-510B';
EXEC dbo.sp_record_magistrate_decision @fr, 'Accepted', 70, NULL, 'Magistrate approved cancellation', 1, 'JM-P10-510B';
EXEC dbo.sp_change_case_status 6, 'Closed', 23, 'Closed after Magistrate order', 'Withdrawn';
SELECT @st_closed = status_id FROM dbo.cases WHERE case_id = 6;
EXEC dbo.sp_change_case_status 6, 'Reopened', 23, 'Reopened on fresh evidence';
SELECT @st_reopen = status_id FROM dbo.cases WHERE case_id = 6;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.10 Cancellation requires Magistrate Accepted before closing (50365), then closes and stays reopenable',
  CASE WHEN @err_no_mag = 50365 AND @st_closed = 5 AND @st_reopen = 6 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('no_mag_err=', @err_no_mag, ', closed=', @st_closed, ', reopened=', @st_reopen));

-- =====================================================================
-- 6. SYSTEM ADVISORY FLAGS (names designation, never auto-acts)
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.v_system_flags WHERE action_designation IS NULL OR LEN(LTRIM(RTRIM(action_designation))) = 0;
INSERT @r VALUES ('6.1 Every row in v_system_flags names the responsible designation', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' rows missing designation'));

SELECT @n = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'LATE_FIR' AND action_designation = 'SDPO';
SELECT @n2 = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'IO_OVERLOADED' AND action_designation = 'SHO';
DECLARE @n3 INT = (SELECT COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'OVERDUE_SUMMONS' AND action_designation = 'Investigation Officer');
INSERT @r VALUES ('6.2 Seeded data fires LATE_FIR (SDPO), OVERDUE_SUMMONS (IO), and IO_OVERLOADED (SHO)',
  CASE WHEN @n >= 1 AND @n2 >= 1 AND @n3 >= 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('late_fir=', @n, ', io_overloaded=', @n2, ', overdue_summons=', @n3));

-- Custody >24h with no remand -> flagged CUSTODY_OVER_24H (SHO); 15-day remand -> flagged REMAND_OVER_15D (SDPO)
DECLARE @f24 INT = 0, @f15 INT = 0;
BEGIN TRANSACTION;
DECLARE @ago30 DATETIME2(0) = DATEADD(HOUR, -30, SYSDATETIME());
EXEC dbo.sp_start_custody 3, 1, 'Flag test >24h', 1, @ago30, @cust OUTPUT;
SELECT @f24 = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'CUSTODY_OVER_24H' AND record_id = @cust AND action_designation = 'SHO';
EXEC dbo.sp_grant_remand @cust, 15, 1, 'Area Magistrate', 'Max 15-day remand test', @rm OUTPUT, 1, 'JM-P10-15D';
SELECT @f15 = COUNT(*) FROM dbo.v_system_flags WHERE flag_type = 'REMAND_OVER_15D' AND record_id = @cust AND action_designation = 'SDPO';
ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.3 Custody >24h flags CUSTODY_OVER_24H (SHO) and 15-day remand flags REMAND_OVER_15D (SDPO)',
  CASE WHEN @f24 = 1 AND @f15 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('flag24h=', @f24, ', flag15d=', @f15));

-- =====================================================================
-- 7. LOGIN METADATA & VISIBILITY SCOPES
-- =====================================================================
DECLARE @login TABLE (
  user_id INT, username VARCHAR(50), officer_id INT, role_id INT, password_hash VARCHAR(255), password_algo VARCHAR(10),
  role_name VARCHAR(50), full_name VARCHAR(100), badge_number VARCHAR(20),
  branch VARCHAR(20), wing VARCHAR(20), office_location VARCHAR(200), duty_status VARCHAR(20),
  rank_id INT, rank_name VARCHAR(50), rank_code VARCHAR(15), rank_level TINYINT, is_gazetted BIT,
  prosecutor_id INT, prosecutor_rank VARCHAR(60), prosecutor_office VARCHAR(150), prosecutor_bar_license VARCHAR(50), prosecutor_division_id INT,
  designation_id INT, designation_name VARCHAR(60), designation_code VARCHAR(20),
  station_id INT, station_name VARCHAR(100),
  sub_division_id INT, sub_division_name VARCHAR(100), sdpo_office_address VARCHAR(255),
  division_id INT, division_name VARCHAR(100),
  district_id INT, district_name VARCHAR(100), province_name VARCHAR(100),
  beat_area_id INT, beat_area_name VARCHAR(100), visibility_scope VARCHAR(20)
);
INSERT @login EXEC dbo.sp_app_login 'tariq.mahmood';
INSERT @login EXEC dbo.sp_app_login 'sdpo.cantt';
INSERT @login EXEC dbo.sp_app_login 'ccpo.lahore';
INSERT @login EXEC dbo.sp_app_login 'clerk.gulberg';

SELECT @n = COUNT(*) FROM @login
WHERE (designation_code = 'SHO'      AND visibility_scope = 'Station'      AND district_name = 'Lahore')
   OR (designation_code = 'SDPO'     AND visibility_scope = 'Sub-Division' AND sub_division_name = 'Barki Circle')
   OR (designation_code = 'CPO'      AND visibility_scope = 'District'     AND is_gazetted = 1)
   OR (designation_code IN ('MOHARRIR','FDO') AND visibility_scope = 'Station');
INSERT @r VALUES ('7.1 sp_app_login returns rank, designation, sub-division, district, and visibility_scope for all roles',
  CASE WHEN @n = 4 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of 4 role logins verified'));

SELECT n, test_name, result, detail FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
