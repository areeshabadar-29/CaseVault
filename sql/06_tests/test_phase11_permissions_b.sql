-- =====================================================================
-- test_phase11_permissions_b.sql  (Phase 11, Member B)
-- Comprehensive PASS/FAIL verification for the Punjab Police Rules 1934 (ch. 22)
-- data-driven RBAC permission matrix, sp_report_incident, multi-position officers,
-- scope boundaries, duty-status blocks, and every required denial.
-- All mutating checks run inside transactions that roll back cleanly.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(130), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @err INT, @msg VARCHAR(400);
DECLARE @inc INT, @inc2 INT, @inc3 INT, @prop INT, @ho INT, @beat INT, @upd INT, @susp INT, @fr INT, @od INT, @cust INT;
DECLARE @now DATETIME2(0) = DATEADD(MINUTE, -15, CAST(SYSDATETIME() AS DATETIME2(0)));

-- =====================================================================
-- 1. SCHEMA & MATRIX COVERAGE (14 Punjab Police positions + permissions)
-- =====================================================================
SELECT @n = COUNT(*) FROM dbo.designations;
SELECT @n2 = COUNT(*) FROM dbo.permissions;
INSERT @r VALUES ('1.1 All Punjab Police designations (>= 14) and master permissions table are seeded',
  CASE WHEN @n >= 14 AND @n2 >= 50 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('designations=', @n, ', permissions=', @n2));

SELECT @n = COUNT(*) FROM dbo.officer_designations WHERE officer_id = 19 AND is_current = 1;
INSERT @r VALUES ('1.2 Dual-position Head Constable (officer 19) holds BOTH Front Desk Officer and Station Clerk simultaneously',
  CASE WHEN @n = 2 AND dbo.fn_officer_can(19, 'incident.report') = 1 AND dbo.fn_officer_can(19, 'fir.record_register') = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('current_positions=', @n));

SELECT @n = r.rank_level FROM dbo.officers o JOIN dbo.ranks r ON r.rank_id = o.rank_id WHERE o.officer_id = 1;
INSERT @r VALUES ('1.3 SHO Tariq Mahmood (officer 1) holds realistic rank Inspector (level 5) and SHO Gulberg position',
  CASE WHEN @n = 5 AND dbo.fn_officer_can_in_station(1, 'fir.register', 1) = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('rank_level=', @n));

-- =====================================================================
-- 2. FRONT DESK OFFICER (Constable, officer 20) + sp_report_incident
-- =====================================================================
BEGIN TRANSACTION;
EXEC dbo.sp_report_incident 1, 1, 'Liberty Market Main Gate, Gulberg', @now, 20, 'Farhan Siddiqui', '35202-8881112-3', @inc OUTPUT;
DECLARE @p1 INT = (SELECT complainant_id FROM dbo.incidents WHERE incident_id = @inc);
DECLARE @st1 INT = (SELECT station_id FROM dbo.incidents WHERE incident_id = @inc);
DECLARE @ip1 INT = (SELECT COUNT(*) FROM dbo.incident_participants WHERE incident_id = @inc AND person_id = @p1 AND role_in_incident = 'Complainant');
-- Second report with SAME national_id must reuse the SAME person_id!
EXEC dbo.sp_report_incident 2, 1, 'MM Alam Road Corner, Gulberg', @now, 20, 'Farhan Siddiqui', '35202-8881112-3', @inc2 OUTPUT;
DECLARE @p2 INT = (SELECT complainant_id FROM dbo.incidents WHERE incident_id = @inc2);
-- Anonymous complainant allowed (complainant_id NULL)
EXEC dbo.sp_report_incident 1, 1, 'Main Boulevard Bus Stop, Gulberg', @now, 20, NULL, NULL, @inc3 OUTPUT;
DECLARE @p3 INT = (SELECT complainant_id FROM dbo.incidents WHERE incident_id = @inc3);
ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.1 Front Desk Officer (Constable 20): sp_report_incident creates person, reuses CNIC, allows anonymous, sets station from area',
  CASE WHEN @p1 IS NOT NULL AND @p1 = @p2 AND @p3 IS NULL AND @st1 = 1 AND @ip1 = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('p1=', @p1, ', p2=', @p2, ', anon_is_null=', CASE WHEN @p3 IS NULL THEN 'yes' ELSE 'no' END, ', st=', @st1, ', part=', @ip1));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY
  -- Area 3 belongs to Station 2 (Model Town); Constable 20 is Station 1 (Gulberg) -> scope denied 50361
  EXEC dbo.sp_report_incident 1, 3, 'Link Road Model Town', @now, 20, 'Outside Citizen', NULL, @inc OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.2 NEGATIVE: Front Desk Officer cannot report an incident for an area outside their station (50361)',
  CASE WHEN @err = 50361 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY
  -- Constable 20 cannot register an FIR (incident.review / fir.register)
  EXEC dbo.sp_review_incident 13, 'Case Opened', 20, NULL, NULL, @inc OUTPUT;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.3 NEGATIVE: Constable (Front Desk) cannot register an FIR (50140)',
  CASE WHEN @err = 50140 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 3. STATION CLERK / MOHARRIR (Head Constable 19)
-- =====================================================================
BEGIN TRANSACTION;
DECLARE @unbooked_fir INT = (SELECT TOP 1 fir_id FROM dbo.firs WHERE station_id = 1 AND register_recorded_at IS NULL ORDER BY fir_id);
EXEC dbo.sp_record_fir_in_register @unbooked_fir, 19, 'FIR-REG-GB-TEST-99';
EXEC dbo.sp_record_daily_register_entry 3, 1, 'Ghalib Market Gulberg', @now, 19, 'Non-cognizable altercation referred under s.155', @inc OUTPUT;
EXEC dbo.sp_record_property 1, 1, 'Sealed mobile phone exhibit', 1, 'Case Property', 'MK-GB-TEST-01', 19, @prop OUTPUT;
SELECT @n = COUNT(*) FROM dbo.firs WHERE fir_id = @unbooked_fir AND register_book_no = 'FIR-REG-GB-TEST-99';
ROLLBACK TRANSACTION;
INSERT @r VALUES ('3.1 Station Clerk / Moharrir (HC 19): fir.record_register, register.daily (s.155), and property.record all succeed',
  CASE WHEN @n = 1 AND @inc IS NOT NULL AND @prop IS NOT NULL THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('fir_booked=', @n, ', daily_inc=', @inc, ', prop=', @prop));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 1, 2, 'Primary', NULL, NULL, 19; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('3.2 NEGATIVE: Head Constable (Moharrir 19) cannot assign cases (50102)',
  CASE WHEN @err = 50102 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 4. DUTY OFFICER (HC 53)
-- =====================================================================
BEGIN TRANSACTION;
EXEC dbo.sp_report_incident 2, 1, 'Hafeez Centre Front Gate', @now, 53, 'Salman Zafar', NULL, @inc OUTPUT;
EXEC dbo.sp_forward_urgent_incident @inc, 53, 'Armed suspects spotted fleeing on motorbike; immediate SHO review requested.';
EXEC dbo.sp_record_duty_handover 1, 'Evening', 53, 'Urgent snatching incident flagged for SHO; 1 detainee in lock-up.', @ho OUTPUT;
SELECT @n = COUNT(*) FROM dbo.incidents WHERE incident_id = @inc AND is_urgent = 1;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.1 Duty Officer (53): incident.report, incident.forward_urgent, and shift.handover succeed',
  CASE WHEN @n = 1 AND @ho IS NOT NULL THEN 'PASS' ELSE 'FAIL' END, CONCAT('urgent=', @n, ', handover=', @ho));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_review_incident 13, 'Case Opened', 53, NULL, NULL, @inc OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('4.2 NEGATIVE: Duty Officer (53) cannot register an FIR (50140)',
  CASE WHEN @err = 50140 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 5. SHO (Inspector Tariq Mahmood, officer 1, Station 1 Gulberg)
-- =====================================================================
INSERT @r VALUES ('5.1 SHO (1): holds core Operations station command permissions (keeps case.assign override; no finalreport.forward)',
  CASE WHEN dbo.fn_officer_can_in_station(1, 'incident.review', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'fir.register', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'case.assign', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'case.close', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'summons.approve', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'finalreport.forward', 1) = 0
        AND dbo.fn_officer_can_in_station(64, 'finalreport.forward', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'custody.supervise', 1) = 1
        AND dbo.fn_officer_can_in_station(1, 'station.read', 1) = 1
       THEN 'PASS' ELSE 'FAIL' END, 'SHO keeps case.assign override; IC_INV (64) owns finalreport.forward');

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_add_case_diary_update 1, 1, 'SHO trying to write IO diary without being assigned as IO', @upd OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.2 NEGATIVE: SHO (1) does not perform IO investigation steps unless assigned as IO (50360)',
  CASE WHEN @err = 50360 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 6, 'Primary', NULL, NULL, 1; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('5.3 NEGATIVE: SHO Gulberg (1) cannot assign an officer to Station 2 Case 8 (scope denied 50361)',
  CASE WHEN @err = 50361 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 6. INVESTIGATION OFFICER (SI Ayesha Khan, officer 2 — assigned to Cases 1 & 2)
-- =====================================================================
BEGIN TRANSACTION;
EXEC dbo.sp_add_case_diary_update 1, 2, 'Visited Liberty Market; obtained backup CCTV clip from shop #14.', @upd OUTPUT;
EXEC dbo.sp_identify_suspect 1, 2, 'Bilal Akram', '35202-7773334-1', 'Billa', @susp OUTPUT;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Challan prepared against suspects with CCTV evidence.', @fr OUTPUT;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.1 Investigation Officer (SI 2): case.update_diary, suspect.identify, and finalreport.prepare succeed on assigned Case 1',
  CASE WHEN @upd IS NOT NULL AND @susp IS NOT NULL AND @fr IS NOT NULL THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('diary=', @upd, ', suspect=', @susp, ', report=', @fr));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_add_case_diary_update 6, 2, 'IO 2 trying to touch unassigned Case 6', @upd OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.2 NEGATIVE: IO (2) cannot update diary on Case 6 which is NOT assigned to them (50364)',
  CASE WHEN @err = 50364 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
DECLARE @murder_case INT = (SELECT TOP 1 c.case_id FROM dbo.cases c JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
                            JOIN dbo.incidents i ON i.incident_id = ci.incident_id WHERE i.category_id = 7 AND c.status_id <> 5 ORDER BY c.case_id);
BEGIN TRY EXEC dbo.sp_assign_officer @murder_case, 27, 'Primary', NULL, NULL, 62; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.3 NEGATIVE: ASI (27) cannot be assigned as IO on a Murder case (50356)',
  CASE WHEN @err = 50356 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'IO self-approval test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
BEGIN TRY EXEC dbo.sp_check_final_report @fr, 2; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.4 NEGATIVE: IO (2) cannot review or approve their own final report (50313)',
  CASE WHEN @err = 50313 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 7. OFFICER ON LEAVE (SI Hina Raza, officer 4 — duty_status = 'On Leave')
-- =====================================================================
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_add_case_diary_update 7, 4, 'Officer on leave trying to update assigned Case 7', @upd OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('7.1 NEGATIVE: Officer on leave (4) cannot act even on their own assigned case (fn_officer_can = 0, err 50360)',
  CASE WHEN dbo.fn_officer_can(4, 'case.update_diary') = 0 AND @err = 50360 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 8. CUSTODY DUTY OFFICER (HC Javed Iqbal, officer 54)
-- =====================================================================
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 54, 'Lock-up entry by Custody Duty Officer', 1, @now, @cust OUTPUT;
EXEC dbo.sp_record_custody_production @cust, 54, 1, 'Produced before Area Magistrate within 24h';
EXEC dbo.sp_end_custody @cust, 'Sent to Judicial Custody', 54, NULL, 'Transferred to Camp Jail on Magistrate order', 'District Jail (Camp Jail), Lahore', 'JW-P11-T81';
SELECT @n = COUNT(*) FROM dbo.custody_records WHERE custody_id = @cust AND produced_by = 54 AND ended_by = 54;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('8.1 Custody Duty Officer (54): custody.record_entry, custody.record_production, and custody.record_exit all succeed',
  CASE WHEN @n = 1 AND dbo.fn_officer_can(54, 'custody.view_board') = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('verified=', @n));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_review_incident 13, 'Invalid', 54, 'CDO trying to review incident'; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('8.2 NEGATIVE: Custody Duty Officer (54) cannot review incidents (50140)',
  CASE WHEN @err = 50140 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 9. BEAT OFFICER (Constable Salman Tariq, officer 55 — Area 1 Gulberg)
-- =====================================================================
BEGIN TRANSACTION;
EXEC dbo.sp_record_beat_report 1, 55, 'Foot patrol completed around Liberty Market and Main Boulevard.', 'Medium', @beat OUTPUT;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('9.1 Beat Officer (55): beat.report, hotspots.area, and analytics.area succeed for assigned Beat Area 1',
  CASE WHEN @beat IS NOT NULL AND dbo.fn_officer_can(55, 'hotspots.area') = 1 AND dbo.fn_officer_can(55, 'analytics.area') = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('beat_report_id=', @beat));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_beat_report 2, 55, 'Trying to file report for Beat Area 2', 'Low', @beat OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('9.2 NEGATIVE: Beat Officer (55) cannot submit beat reports outside assigned beat area (50361)',
  CASE WHEN @err = 50361 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_change_case_status 1, 'On Hold', 55, 'Beat officer trying to touch a case'; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('9.3 NEGATIVE: Beat Officer (55) cannot touch cases (50187)',
  CASE WHEN @err = 50187 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 10. EVIDENCE CUSTODIAN (SI Bilal Ahmed, officer 3)
-- =====================================================================
INSERT @r VALUES ('10.1 Evidence Custodian (3): holds evidence.custody ONLY (no case.assign, no fir.register, no incident.review)',
  CASE WHEN dbo.fn_officer_can(3, 'evidence.custody') = 1
        AND dbo.fn_officer_can(3, 'case.assign') = 0
        AND dbo.fn_officer_can(3, 'fir.register') = 0
        AND dbo.fn_officer_can(3, 'incident.review') = 0
       THEN 'PASS' ELSE 'FAIL' END, 'Evidence Custodian scoped to Member C evidence workflow only');

-- =====================================================================
-- 11. INVESTIGATION CHAIN (IC_INV 64, DSP_INV 73 Gulberg / 63 Model Town, SP_INV 5, DIG_INV 62) & OPS DENIALS (SDPO 72/15, SP_OPS 56)
-- =====================================================================
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'IO submits challan for full chain check.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;  -- In-Charge Investigation Gulberg forwards
EXEC dbo.sp_check_final_report @fr, 73;    -- DSP Investigation Gulberg Circle reviews (second-level DSP check)
EXEC dbo.sp_approve_final_report @fr, 62;  -- DIG Investigation gives final district approval
SELECT @n = COUNT(*) FROM dbo.final_reports WHERE report_id = @fr AND forwarded_by = 64 AND checked_by = 73 AND approved_by = 62;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('11.1 Full 4-tier Investigation final report chain: IO (2) -> IC_INV (64) -> DSP_INV Gulberg (73) -> DIG_INV (62)',
  CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('verified=', @n));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Report for out-of-circle DSP_INV denial test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
-- DSP Investigation Model Town (officer 63, Sub-Division 1) cannot review Station 1 (Gulberg Circle, Sub-Division 7) report -> 50361
BEGIN TRY EXEC dbo.sp_check_final_report @fr, 63; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('11.2 NEGATIVE: DSP_INV Model Town (63) cannot review a final report outside their sub-division (50361)',
  CASE WHEN @err = 50361 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Report for DSP_INV approval denial test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
EXEC dbo.sp_check_final_report @fr, 73;
-- DSP_INV (73) does NOT have finalreport.approve (SP_INV / DIG_INV only) -> 50360
BEGIN TRY EXEC dbo.sp_approve_final_report @fr, 73; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('11.3 NEGATIVE: DSP_INV (73) cannot give SP/DIG-level finalreport.approve (50360)',
  CASE WHEN @err = 50360 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Report for SDPO/SP_OPS denial test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
BEGIN TRY EXEC dbo.sp_check_final_report @fr, 72; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('11.4 NEGATIVE: SDPO Operations (72) is refused finalreport.review (50312)',
  CASE WHEN @err = 50312 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 1, 'Challan', 2, 'Report for SP_OPS approval denial test.', @fr OUTPUT;
EXEC dbo.sp_forward_final_report @fr, 64;
EXEC dbo.sp_check_final_report @fr, 73;
BEGIN TRY EXEC dbo.sp_approve_final_report @fr, 56; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('11.5 NEGATIVE: SP Operations (56) is refused finalreport.approve (50360)',
  CASE WHEN @err = 50360 THEN 'PASS' ELSE 'FAIL' END, CONCAT('err=', @err, ' ', @msg));

-- =====================================================================
-- 12. DPO/CPO (DIG 13), ADMINISTRATOR (9), AUDITOR (11)
-- =====================================================================
SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 6, 'Primary', NULL, NULL, 13; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('12.1 DPO/CPO (13) has district read/analytics/audit oversight and CANNOT perform write actions (50102)',
  CASE WHEN dbo.fn_officer_can(13, 'district.read') = 1 AND dbo.fn_officer_can(13, 'audit.view') = 1
        AND dbo.fn_officer_can(13, 'case.assign') = 0 AND @err = 50102 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('assign_err=', @err));

BEGIN TRANSACTION;
EXEC dbo.sp_assign_officer_designation 26, 15, 4, 2, 1, 9, 'Admin adds In-Charge Investigation posting', @od OUTPUT, 1, NULL;
EXEC dbo.sp_end_officer_designation @od, 9, NULL;
SELECT @n = COUNT(*) FROM dbo.officer_designations WHERE officer_designation_id = @od AND is_current = 0 AND to_date IS NOT NULL;
ROLLBACK TRANSACTION;
SET @err = 0;
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_change_case_status 1, 'Closed', 9, 'Admin trying to close a case', 'Solved'; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('12.2 Administrator (9) manages dual designations & ending postings (history kept) and CANNOT touch cases (50186)',
  CASE WHEN @n = 1 AND @err = 50186 THEN 'PASS' ELSE 'FAIL' END, CONCAT('ended_row=', @n, ', close_err=', @err));

SET @err = 0; SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_report_incident 1, 1, 'Auditor test', @now, 11, 'Test', NULL, @inc OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('12.3 Auditor (11) has read-only district/audit access and CANNOT write records (50360)',
  CASE WHEN dbo.fn_officer_can(11, 'district.read') = 1 AND dbo.fn_officer_can(11, 'audit.view') = 1
        AND dbo.fn_officer_can(11, 'incident.report') = 0 AND @err = 50360 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('report_err=', @err));

SELECT n, test_name, result, detail FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
