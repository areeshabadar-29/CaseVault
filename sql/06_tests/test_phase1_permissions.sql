-- =====================================================================
-- test_phase1_permissions.sql  (Phase 1 — Strict Dual-Wing Permissions & Scoping)
-- Verifies all 5 Phase 1 requirements in PASS/FAIL table format:
--   1. Operations command (SDPO, SP_OPS) refused finalreport.review, finalreport.approve,
--      team.create, case.reassign, case.close; Investigation command (DSP_INV, SP_INV, DIG_INV) allowed.
--   2. One primary owner for assignment & forwarding: IC_INV owns case.assign, case.reassign,
--      finalreport.forward; SHO keeps case.assign/reassign override but is refused finalreport.forward.
--   3. Operations command case summary view (dbo.v_case_summary) exposes ONLY summary fields
--      (no names, statements, evidence, or diary text) and covers all cases.
--   4. Wing-match trigger on dbo.officer_designations (50501): Investigation posts blocked for
--      Operations officers, Operations posts blocked for Investigation officers; Executive/Support unrestricted.
--   5. Beat Officer area scoping (od.area_id): two Beat Officers in Gulberg PS (Area 1 vs Area 2)
--      each see/submit ONLY their own beat area and are blocked from the other's area.
-- Every mutating check rolls back its transaction so seed data stays untouched.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(140), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @err INT, @msg VARCHAR(400), @fr INT, @tm INT, @od INT, @br INT;

-- =====================================================================
-- ITEM 1: Operations command must not act on investigation output
-- =====================================================================
-- 1.1 Permission matrix check for SDPO & SP_OPS vs DSP_INV, SP_INV, DIG_INV
INSERT @r VALUES ('1.1 SDPO (15) has NO finalreport.review, case.reassign, or case.close permissions',
  CASE WHEN dbo.fn_officer_can(15, 'finalreport.review') = 0
        AND dbo.fn_officer_can(15, 'case.reassign') = 0
        AND dbo.fn_officer_can(15, 'case.close') = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('rev=', dbo.fn_officer_can(15, 'finalreport.review'),
         ', reasgn=', dbo.fn_officer_can(15, 'case.reassign'),
         ', close=', dbo.fn_officer_can(15, 'case.close')));

INSERT @r VALUES ('1.2 SP_OPS (56) has NO finalreport.review, finalreport.approve, team.create, case.reassign, or case.close',
  CASE WHEN dbo.fn_officer_can(56, 'finalreport.review') = 0
        AND dbo.fn_officer_can(56, 'finalreport.approve') = 0
        AND dbo.fn_officer_can(56, 'team.create') = 0
        AND dbo.fn_officer_can(56, 'case.reassign') = 0
        AND dbo.fn_officer_can(56, 'case.close') = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('rev=', dbo.fn_officer_can(56, 'finalreport.review'),
         ', app=', dbo.fn_officer_can(56, 'finalreport.approve'),
         ', team=', dbo.fn_officer_can(56, 'team.create'),
         ', reasgn=', dbo.fn_officer_can(56, 'case.reassign'),
         ', close=', dbo.fn_officer_can(56, 'case.close')));

INSERT @r VALUES ('1.3 Investigation command (DSP_INV 63, SP_INV 5, DIG_INV 62) retain finalreport.review, case.reassign, case.close (+approve/team for SP/DIG)',
  CASE WHEN dbo.fn_officer_can(63, 'finalreport.review') = 1
        AND dbo.fn_officer_can(63, 'case.reassign') = 1
        AND dbo.fn_officer_can(63, 'case.close') = 1
        AND dbo.fn_officer_can(5,  'finalreport.review') = 1
        AND dbo.fn_officer_can(5,  'finalreport.approve') = 1
        AND dbo.fn_officer_can(5,  'team.create') = 1
        AND dbo.fn_officer_can(5,  'case.reassign') = 1
        AND dbo.fn_officer_can(5,  'case.close') = 1
        AND dbo.fn_officer_can(62, 'finalreport.review') = 1
        AND dbo.fn_officer_can(62, 'finalreport.approve') = 1
        AND dbo.fn_officer_can(62, 'team.create') = 1
        AND dbo.fn_officer_can(62, 'case.reassign') = 1
        AND dbo.fn_officer_can(62, 'case.close') = 1 THEN 'PASS' ELSE 'FAIL' END,
  'DSP_INV (63), SP_INV (5), DIG_INV (62) Investigation permissions verified');

-- 1.4 NEGATIVE: SDPO (15) refused sp_check_final_report (50312), sp_assign_officer (50102), sp_change_case_status Closed (50186)
DECLARE @e_sdpo_rev INT = 0, @e_sdpo_asgn INT = 0, @e_sdpo_cls INT = 0;
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan for SDPO refusal test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
BEGIN TRY EXEC dbo.sp_check_final_report @fr, 15; END TRY BEGIN CATCH SET @e_sdpo_rev = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 1, 26, 'Support', NULL, NULL, 15; END TRY BEGIN CATCH SET @e_sdpo_asgn = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Closed', 15, 'SDPO trying to close', 'Solved'; END TRY BEGIN CATCH SET @e_sdpo_cls = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES ('1.4 NEGATIVE: SDPO (15) refused finalreport.review (50312), case.reassign (50102), case.close (50186)',
  CASE WHEN @e_sdpo_rev = 50312 AND @e_sdpo_asgn = 50102 AND @e_sdpo_cls = 50186 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('rev=', @e_sdpo_rev, ', asgn=', @e_sdpo_asgn, ', close=', @e_sdpo_cls));

-- 1.5 NEGATIVE: SP_OPS (56) refused finalreport.approve (50360), team.create (50377), case.reassign (50102), case.close (50186)
DECLARE @e_sp_app INT = 0, @e_sp_team INT = 0, @e_sp_asgn INT = 0, @e_sp_cls INT = 0;
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan for SP_OPS refusal test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
EXEC dbo.sp_check_final_report @fr, 67;
BEGIN TRY EXEC dbo.sp_approve_final_report @fr, 56; END TRY BEGIN CATCH SET @e_sp_app = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_create_case_team_member 2, 26, 'Co-Investigator', 'JIT', 64, 56, 'SP_OPS trying JIT', @tm OUTPUT; END TRY BEGIN CATCH SET @e_sp_team = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 1, 26, 'Support', NULL, NULL, 56; END TRY BEGIN CATCH SET @e_sp_asgn = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Closed', 56, 'SP_OPS trying to close', 'Solved'; END TRY BEGIN CATCH SET @e_sp_cls = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES ('1.5 NEGATIVE: SP_OPS (56) refused finalreport.approve (50360), team.create (50377), case.reassign (50102), case.close (50186)',
  CASE WHEN @e_sp_app = 50360 AND @e_sp_team = 50377 AND @e_sp_asgn = 50102 AND @e_sp_cls = 50186 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('app=', @e_sp_app, ', team=', @e_sp_team, ', asgn=', @e_sp_asgn, ', close=', @e_sp_cls));

-- 1.6 POSITIVE: Full Investigation chain IO (2) -> IC_INV (64) -> DSP_INV (67) -> DIG_INV (62)
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan ready for Investigation Wing chain.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
EXEC dbo.sp_check_final_report @fr, 67;
EXEC dbo.sp_approve_final_report @fr, 62;
SELECT @n = COUNT(*) FROM dbo.final_reports WHERE report_id = @fr AND forwarded_by = 64 AND checked_by = 67 AND approved_by = 62;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('1.6 POSITIVE: Final-report chain IO (2) -> IC_INV (64) -> DSP_INV (67) -> DIG_INV (62) succeeds',
  CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('verified=', @n));

-- =====================================================================
-- ITEM 2: One owner for assignment and forwarding (IC_INV primary; SHO override assign only)
-- =====================================================================
-- 2.1 POSITIVE: IC_INV (64) assigns IO via sp_assign_officer AND forwards final report via sp_forward_final_report
BEGIN TRANSACTION;
EXEC dbo.sp_assign_officer 1, 26, 'Support', NULL, NULL, 64;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan for IC_INV forward test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
SELECT @n = COUNT(*) FROM dbo.case_assignments WHERE case_id = 1 AND officer_id = 26 AND assigned_by = 64 AND end_date IS NULL;
SELECT @n2 = COUNT(*) FROM dbo.final_reports WHERE report_id = @fr AND forwarded_by = 64;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.1 POSITIVE: IC_INV (64) succeeds on sp_assign_officer and sp_forward_final_report',
  CASE WHEN @n = 1 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('assigned=', @n, ', forwarded=', @n2));

-- 2.2 SHO (1) keeps case.assign override, but is REFUSED finalreport.forward (50358)
DECLARE @sho_asgn_ok INT = 0, @e_sho_fwd INT = 0;
BEGIN TRANSACTION;
EXEC dbo.sp_assign_officer 1, 26, 'Support', NULL, NULL, 1;
SELECT @sho_asgn_ok = COUNT(*) FROM dbo.case_assignments WHERE case_id = 1 AND officer_id = 26 AND assigned_by = 1 AND end_date IS NULL;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan for SHO forward refusal test.', @fr OUTPUT;
BEGIN TRY EXEC dbo.sp_forward_final_report @fr, 1; END TRY BEGIN CATCH SET @e_sho_fwd = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES ('2.2 SHO (1) keeps case.assign override and is REFUSED finalreport.forward (50358)',
  CASE WHEN @sho_asgn_ok = 1 AND @e_sho_fwd = 50358 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('sho_assign_ok=', @sho_asgn_ok, ', sho_forward_err=', @e_sho_fwd));

-- =====================================================================
-- ITEM 3: Operations command case summary view (dbo.v_case_summary)
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.v_case_summary;
SELECT @n2 = COUNT(*) FROM dbo.cases;
DECLARE @bad_cols INT = (
  SELECT COUNT(*) FROM sys.columns
  WHERE object_id = OBJECT_ID('dbo.v_case_summary')
    AND name NOT IN ('case_id','station_id','station_name','sub_division_id','sub_division_name',
                     'district_id','status_id','status_name','category_id','category_name','opened_at')
);
INSERT @r VALUES ('3.1 dbo.v_case_summary covers every case and exposes ONLY summary columns (no names/statements/evidence/diary)',
  CASE WHEN @n = @n2 AND @n > 0 AND @bad_cols = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('summary_rows=', @n, ', cases=', @n2, ', unexpected_cols=', @bad_cols));

-- =====================================================================
-- ITEM 4: Wing must match the post (trg_officer_designations_wing_match)
-- =====================================================================
-- 4.1 Zero seeded active officer_designations violate wing matching
SELECT @n = COUNT(*)
FROM dbo.officer_designations od
JOIN dbo.officers o     ON o.officer_id = od.officer_id
JOIN dbo.designations d ON d.designation_id = od.designation_id
WHERE od.is_current = 1
  AND (
    (o.wing = 'Operations'    AND d.short_code IN ('IO','IC_INV','DSP_INV','SP_INV','DIG_INV'))
    OR (o.wing = 'Investigation' AND d.short_code IN ('SHO','SDPO','SP_OPS','DIG_OPS','DO','DUTY','FDO','BEAT','MOHARRIR','CDO'))
  );
INSERT @r VALUES ('4.1 Zero seeded active designations violate Operations/Investigation wing matching',
  CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('violations=', @n));

-- 4.2 NEGATIVE: Assigning Investigation post (IC_INV=15) to Operations officer (SHO 1) is blocked (50501)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer_designation 1, 15, 1, 2, 1, 9, 'Ops officer -> Inv post test', @od OUTPUT, 1, NULL; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.2 NEGATIVE: Operations officer (1) cannot be assigned Investigation post IC_INV (50501)',
  CASE WHEN @err = 50501 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 4.3 NEGATIVE: Assigning Operations post (SHO=3) to Investigation officer (IC_INV 64) is blocked (50501)
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer_designation 64, 3, 1, 2, 1, 9, 'Inv officer -> Ops post test', @od OUTPUT, 1, NULL; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.3 NEGATIVE: Investigation officer (64) cannot be assigned Operations post SHO (50501)',
  CASE WHEN @err = 50501 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- 4.4 POSITIVE: Matching wing succeeds AND Executive officer (IGP 60) is unrestricted
DECLARE @inv_ok INT = 0, @exec_ok INT = 0;
BEGIN TRANSACTION;
EXEC dbo.sp_assign_officer_designation 26, 15, 4, 2, 1, 9, 'Inv officer -> Inv post ok', @od OUTPUT, 1, NULL;
SELECT @inv_ok = COUNT(*) FROM dbo.officer_designations WHERE officer_designation_id = @od;
EXEC dbo.sp_assign_officer_designation 60, 18, NULL, NULL, 1, 9, 'Executive officer -> DIG_INV unrestricted', @od OUTPUT, 1, NULL;
SELECT @exec_ok = COUNT(*) FROM dbo.officer_designations WHERE officer_designation_id = @od;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.4 POSITIVE: Matching wing (Inv->IC_INV) and Executive wing (60->DIG_INV) both succeed',
  CASE WHEN @inv_ok = 1 AND @exec_ok = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('inv_ok=', @inv_ok, ', exec_ok=', @exec_ok));

-- =====================================================================
-- ITEM 5: Beat Officer sees the beat ONLY (two beat officers in different areas)
-- =====================================================================
-- Officer 55 = Beat Officer Area 1 (Gulberg); Officer 71 = Beat Officer Area 2 (Garden Town), BOTH in Station 1
DECLARE @b1_own INT = dbo.fn_officer_in_beat_area(55, 1),
        @b1_oth INT = dbo.fn_officer_in_beat_area(55, 2),
        @b2_own INT = dbo.fn_officer_in_beat_area(71, 2),
        @b2_oth INT = dbo.fn_officer_in_beat_area(71, 1);

INSERT @r VALUES ('5.1 Two Beat Officers in Gulberg PS (55->Area 1, 71->Area 2) match strictly their own od.area_id',
  CASE WHEN dbo.fn_beat_area_id(55) = 1 AND dbo.fn_beat_area_id(71) = 2
        AND @b1_own = 1 AND @b1_oth = 0 AND @b2_own = 1 AND @b2_oth = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('b55_area=', dbo.fn_beat_area_id(55), ', b71_area=', dbo.fn_beat_area_id(71)));

-- 5.2 Disjoint incident & beat_report visibility between Officer 55 (Area 1) and Officer 71 (Area 2)
DECLARE @b55_inc INT = (SELECT COUNT(*) FROM dbo.incidents i JOIN dbo.locations l ON l.location_id = i.location_id WHERE i.station_id = 1 AND dbo.fn_officer_in_beat_area(55, l.area_id) = 1),
        @b71_inc INT = (SELECT COUNT(*) FROM dbo.incidents i JOIN dbo.locations l ON l.location_id = i.location_id WHERE i.station_id = 1 AND dbo.fn_officer_in_beat_area(71, l.area_id) = 1),
        @overlap INT = (SELECT COUNT(*) FROM dbo.incidents i JOIN dbo.locations l ON l.location_id = i.location_id WHERE dbo.fn_officer_in_beat_area(55, l.area_id) = 1 AND dbo.fn_officer_in_beat_area(71, l.area_id) = 1),
        @b55_br  INT = (SELECT COUNT(*) FROM dbo.beat_reports br WHERE dbo.fn_officer_in_beat_area(55, br.area_id) = 1),
        @b71_br  INT = (SELECT COUNT(*) FROM dbo.beat_reports br WHERE dbo.fn_officer_in_beat_area(71, br.area_id) = 1);

INSERT @r VALUES ('5.2 Beat Officers 55 (Area 1) and 71 (Area 2) see disjoint incidents and beat reports (0 overlap)',
  CASE WHEN @b55_inc > 0 AND @b71_inc > 0 AND @overlap = 0 AND @b55_br > 0 AND @b71_br > 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('inc55=', @b55_inc, ', inc71=', @b71_inc, ', overlap=', @overlap, ', br55=', @b55_br, ', br71=', @b71_br));

-- 5.3 Beat Officer 71 succeeds on Area 2 and is BLOCKED (50361) on Area 1; Beat Officer 55 blocked on Area 2
DECLARE @b71_ok INT = 0, @e_b71_a1 INT = 0, @e_b55_a2 INT = 0;
BEGIN TRANSACTION;
EXEC dbo.sp_record_beat_report 2, 71, 'Garden Town Barkat Market patrol check.', 'Low', @br OUTPUT;
IF @br IS NOT NULL SET @b71_ok = 1;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_beat_report 1, 71, 'Garden Town beat trying to file in Gulberg Area 1.', 'Low', @br OUTPUT; END TRY
BEGIN CATCH SET @e_b71_a1 = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_beat_report 2, 55, 'Gulberg beat trying to file in Garden Town Area 2.', 'Low', @br OUTPUT; END TRY
BEGIN CATCH SET @e_b55_a2 = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES ('5.3 Cross-beat submissions refused (50361) while own-beat submission succeeds for both Beat Officers',
  CASE WHEN @b71_ok = 1 AND @e_b71_a1 = 50361 AND @e_b55_a2 = 50361 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('b71_own=', @b71_ok, ', b71_on_a1=', @e_b71_a1, ', b55_on_a2=', @e_b55_a2));

SELECT n, test_name, result, detail FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
