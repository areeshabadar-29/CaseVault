-- test_phase6_final_reports_b.sql : run on casevault right after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @f INT, @f2 INT, @msg VARCHAR(400), @st VARCHAR(60), @cc INT;

-- seed
SELECT @n = COUNT(*) FROM final_reports;
INSERT @r (test, result, detail) VALUES ('1 At least two final reports are seeded (case 3 live, case 5 history, plus closed Lahore cases)', CASE WHEN @n >= 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM cases c WHERE c.status_id = 5
  AND NOT EXISTS (SELECT 1 FROM final_reports f WHERE f.case_id = c.case_id AND f.is_current = 1
                  AND f.checked_at IS NOT NULL AND f.magistrate_decision <> 'Rejected');
INSERT @r (test, result, detail) VALUES ('2 Every Closed case has a checked final report', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' closed cases without one'));

-- rank rule for the Primary investigator (Phase 10/11: Constable cannot be IO on any case; ASI can be Support; SHO Model Town 21 assigns on Case 8)
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 20, 'Primary', NULL, NULL, 21; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('3 A Constable cannot be the Primary investigator', CASE WHEN @msg LIKE '%ASI or above%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
UPDATE officers SET duty_status = 'Active' WHERE officer_id = 8;
BEGIN TRY EXEC dbo.sp_assign_officer 8, 8, 'Support', NULL, NULL, 21; SET @msg = 'assigned'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('4 The same ASI can be a Support officer', CASE WHEN @msg = 'assigned' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- prepare and check (Case 6 at Station 3: assigned IO 12 prepares; DSP Investigation City 68 reviews; IC_INV Anarkali 70 records Magistrate decision)
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
SELECT @st = report_state FROM v_final_reports WHERE report_id = @f;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 A new report waits for checking', CASE WHEN @st = 'Waiting for check' THEN 'PASS' ELSE 'FAIL' END, @st);

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 68;
SELECT @st = report_state FROM v_final_reports WHERE report_id = @f;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 After the check it waits for the magistrate', CASE WHEN @st LIKE 'Checked, waiting%' THEN 'PASS' ELSE 'FAIL' END, @st);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_prepare_final_report 6, 'Cancellation', 12, 'Second report', @f2 OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 A second live report for the same case is rejected', CASE WHEN @msg LIKE '%already has a final report%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_prepare_final_report 8, 'Untraced', 6, 'x', @f OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 A case that is Open Unassigned cannot get a final report', CASE WHEN @msg LIKE '%Under Investigation, On Hold or Reopened%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_prepare_final_report 6, 'Maybe', 12, 'x', @f OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 An unknown report type is rejected', CASE WHEN @msg LIKE 'Report type must be Challan%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, '   ', @f OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 A report without a summary is rejected', CASE WHEN @msg LIKE '%summary%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 12; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 The preparer cannot check their own report', CASE WHEN @msg LIKE '%different officer%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 10; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 A Sub-Inspector cannot review a final report (requires DSP Investigation / SP Investigation)', CASE WHEN @msg LIKE '%DSP Investigation / SP Investigation%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 68;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 68; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 A report cannot be checked twice', CASE WHEN @msg LIKE '%already been checked%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- magistrate decision
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_record_magistrate_decision @f, 'Accepted', 70; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('14 The magistrate decides only after the check', CASE WHEN @msg LIKE '%checked first%' THEN 'PASS' ELSE 'FAIL' END, @msg);

BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 68;
EXEC dbo.sp_record_magistrate_decision @f, 'Accepted', 70;
SELECT @st = report_state FROM v_final_reports WHERE report_id = @f;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('15 Accepted decision is recorded', CASE WHEN @st = 'Accepted by the magistrate' THEN 'PASS' ELSE 'FAIL' END, @st);

-- a rejected report lets the police submit a new one
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_check_final_report @f, 68;
EXEC dbo.sp_record_magistrate_decision @f, 'Rejected', 70, NULL, 'More inquiry needed';
EXEC dbo.sp_prepare_final_report 6, 'Cancellation', 12, 'New report after more inquiry.', @f2 OUTPUT;
SELECT @n = COUNT(*) FROM final_reports WHERE case_id = 6;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('16 After a rejection a new report can be submitted', CASE WHEN @n = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' reports on case 6'));

-- editing a recorded report is blocked
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE final_reports SET summary = 'changed' WHERE case_id = 3 AND is_current = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('17 A recorded report cannot be edited', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- closing a case
-- a case with no open evidence, no one in custody, in a state where it can close
SELECT TOP 1 @cc = c.case_id FROM cases c
WHERE c.status_id IN (3, 4) AND dbo.fn_case_has_open_evidence(c.case_id) = 0
  AND EXISTS (SELECT 1 FROM investigation_updates u WHERE u.case_id = c.case_id)
  AND NOT EXISTS (SELECT 1 FROM custody_records k JOIN case_participants p ON p.participant_id = k.participant_id
                  WHERE p.case_id = c.case_id AND k.status = 'In Custody')
  AND NOT EXISTS (SELECT 1 FROM final_reports f WHERE f.case_id = c.case_id AND f.is_current = 1)
ORDER BY c.case_id;

IF @cc IS NULL
BEGIN
  INSERT @r (test, result, detail) VALUES ('18 Closing without a checked report is refused', 'SKIP', 'no suitable case in the seed');
  INSERT @r (test, result, detail) VALUES ('19 Closing with a checked report works', 'SKIP', 'no suitable case in the seed');
END
ELSE
BEGIN
  DECLARE @cc_io INT = (SELECT TOP 1 ca.officer_id FROM case_assignments ca
                        WHERE ca.case_id = @cc AND ca.end_date IS NULL AND dbo.fn_officer_can(ca.officer_id, 'finalreport.prepare') = 1
                        ORDER BY ca.assignment_id);
  DECLARE @cc_st INT = dbo.fn_case_station_id(@cc);
  DECLARE @cc_sho INT = (SELECT sho_officer_id FROM police_stations WHERE station_id = @cc_st);
  DECLARE @cc_dsp_inv INT = (SELECT sd.dsp_inv_officer_id FROM police_stations ps JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id WHERE ps.station_id = @cc_st);

  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_change_case_status @cc, 'Closed', @cc_sho, 'Try to close', 'Unsolved'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('18 Closing without a checked report is refused', CASE WHEN @msg LIKE '%needs a final report%' THEN 'PASS' ELSE 'FAIL' END, @msg);

  BEGIN TRANSACTION;
  EXEC dbo.sp_prepare_final_report @cc, 'Untraced', @cc_io, 'Offender could not be traced.', @f OUTPUT;
  EXEC dbo.sp_check_final_report @f, @cc_dsp_inv;
  EXEC dbo.sp_change_case_status @cc, 'Closed', @cc_sho, 'Closed after the final report', 'Unsolved';
  SELECT @st = cs.status_name FROM cases c JOIN case_statuses cs ON cs.status_id = c.status_id WHERE c.case_id = @cc;
  ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('19 Closing with a checked report works', CASE WHEN @st = 'Closed' THEN 'PASS' ELSE 'FAIL' END, @st);
END

-- reopening makes the old report history (Case 3 at Station 2 -> SHO Model Town 21)
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_change_case_status 3, 'Reopened', 21, 'New lead found';
SELECT @n = COUNT(*) FROM final_reports WHERE case_id = 3 AND is_current = 1;
BEGIN TRY EXEC dbo.sp_change_case_status 3, 'Closed', 21, 'Close again', 'Unsolved'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('20 A reopened case needs a new final report before it can close again', CASE WHEN @n = 0 AND @msg LIKE '%needs a final report%' THEN 'PASS' ELSE 'FAIL' END, CONCAT('live reports ', @n, '; ', @msg));

-- a suspect in custody blocks closing (Case 2 at Station 1: assigned IO 2 prepares; DSP Inv Cantt 67 reviews; SHO Gulberg 1 closes)
IF dbo.fn_case_has_open_evidence(2) = 1 OR NOT EXISTS (SELECT 1 FROM cases WHERE case_id = 2 AND status_id IN (3, 4))
   OR NOT EXISTS (SELECT 1 FROM investigation_updates WHERE case_id = 2)
  INSERT @r (test, result, detail) VALUES ('21 A suspect in custody blocks closing the case', 'SKIP', 'case 2 cannot reach that check in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  EXEC dbo.sp_prepare_final_report 2, 'Untraced', 2, 'Offender could not be traced.', @f OUTPUT;
  EXEC dbo.sp_check_final_report @f, 67;
  BEGIN TRY EXEC dbo.sp_change_case_status 2, 'Closed', 1, 'Close with suspect in custody', 'Unsolved'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('21 A suspect in custody blocks closing the case', CASE WHEN @msg LIKE '%still in custody%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

-- NEGATIVE: Operations command (SDPO 16, SP_OPS 56) refused finalreport.review
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 16; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('22 NEGATIVE: SDPO Operations (16) is refused finalreport.review', CASE WHEN @msg LIKE '%DSP Investigation / SP Investigation%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
BEGIN TRY EXEC dbo.sp_check_final_report @f, 56; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('23 NEGATIVE: SP Operations (56) is refused finalreport.review', CASE WHEN @msg LIKE '%DSP Investigation / SP Investigation%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
