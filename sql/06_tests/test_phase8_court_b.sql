-- test_phase8_court_b.sql : run on casevault right after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @h INT, @h2 INT, @f INT, @rm INT, @c INT, @msg VARCHAR(400), @st VARCHAR(40);
DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @soon DATE = DATEADD(DAY, 5, CAST(SYSDATETIME() AS DATE));
DECLARE @later DATE = DATEADD(DAY, 12, CAST(SYSDATETIME() AS DATE));
DECLARE @past DATE = DATEADD(DAY, -3, CAST(SYSDATETIME() AS DATE));

SELECT @n = COUNT(*) FROM courts;
SELECT @n2 = COUNT(*) FROM court_hearings;
INSERT @r (test, result, detail) VALUES ('1 At least three courts and three hearings are seeded', CASE WHEN @n >= 3 AND @n2 >= 3 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' courts, ', @n2, ' hearings'));

SELECT @n = COUNT(*) FROM custody_remands WHERE court_id IS NOT NULL;
SELECT @n2 = COUNT(*) FROM final_reports WHERE court_id IS NOT NULL;
INSERT @r (test, result, detail) VALUES ('2 Seeded remands and final reports know their court', CASE WHEN @n >= 1 AND @n2 >= 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' remand, ', @n2, ' reports'));

SELECT @n = days_until FROM v_court_calendar WHERE status = 'Scheduled' AND case_id = 1;
INSERT @r (test, result, detail) VALUES ('3 The court calendar shows the coming bail hearing 7 days away', CASE WHEN @n = 7 THEN 'PASS' ELSE 'FAIL' END, CONCAT('days_until ', @n));

-- schedule (Case 6 is at Station 3 Anarkali -> assigned IO 12 / SHO Anarkali 23)
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Trial', 12, @h OUTPUT;
SELECT @st = status FROM court_hearings WHERE hearing_id = @h;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('4 A hearing can be scheduled for a case', CASE WHEN @st = 'Scheduled' THEN 'PASS' ELSE 'FAIL' END, @st);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 1, @past, 'Trial', 12, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 A hearing in the past cannot be scheduled', CASE WHEN @msg LIKE '%in the past%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 9999, @soon, 'Trial', 12, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 An unknown court is rejected', CASE WHEN @msg LIKE '%court does not exist%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Party', 12, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 An unknown purpose is rejected', CASE WHEN @msg LIKE '%Purpose must be%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- outcomes
-- a hearing dated today can be held at once
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @today, 'Bail', 12, @h OUTPUT;
EXEC dbo.sp_record_hearing_outcome @h, 'Held', 12, 'Bail granted';
SELECT @st = status FROM court_hearings WHERE hearing_id = @h;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 A hearing can be recorded as held', CASE WHEN @st = 'Held' THEN 'PASS' ELSE 'FAIL' END, @st);

-- adjourned: a new hearing is created that points back
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @today, 'Trial', 12, @h OUTPUT;
EXEC dbo.sp_record_hearing_outcome @h, 'Adjourned', 12, 'Witness absent', @soon, @h2 OUTPUT;
SELECT @n = COUNT(*) FROM court_hearings WHERE hearing_id = @h2 AND previous_hearing_id = @h AND status = 'Scheduled' AND hearing_date = @soon;
SELECT @st = status FROM court_hearings WHERE hearing_id = @h;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 An adjourned hearing creates the next one, pointing back', CASE WHEN @n = 1 AND @st = 'Adjourned' THEN 'PASS' ELSE 'FAIL' END, CONCAT('next rows ', @n, ', old status ', @st));

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @today, 'Trial', 12, @h OUTPUT;
BEGIN TRY EXEC dbo.sp_record_hearing_outcome @h, 'Adjourned', 12, 'Witness absent'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 Adjourning needs the next date', CASE WHEN @msg LIKE '%next hearing date%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Trial', 12, @h OUTPUT;
BEGIN TRY EXEC dbo.sp_record_hearing_outcome @h, 'Held', 12, 'Too early'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 A hearing in the future cannot be held yet', CASE WHEN @msg LIKE '%future%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_hearing_outcome 1, 'Held', 21, 'again'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 A hearing with an outcome cannot get another one', CASE WHEN @msg LIKE '%already has an outcome%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE court_hearings SET outcome_note = 'changed' WHERE hearing_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 A finished hearing cannot be edited directly', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE court_hearings SET hearing_date = DATEADD(DAY, 30, hearing_date) WHERE status = 'Scheduled'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('14 The date of a scheduled hearing cannot be moved directly', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- the court is stored with a magistrate's decision and a remand
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
EXEC dbo.sp_grant_remand @c, 3, 1, 'Area Magistrate', 'Needed for inquiry', @rm OUTPUT, 1, 'JM-COURT-T15';
SELECT @n = COUNT(*) FROM custody_remands WHERE remand_id = @rm AND court_id = 1;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('15 A remand stores the court that ordered it', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows ', @n));

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
BEGIN TRY EXEC dbo.sp_grant_remand @c, 3, 1, 'Area Magistrate', 'x', @rm OUTPUT, 9999, 'JM-COURT-T16'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('16 A remand with an unknown court is rejected', CASE WHEN @msg LIKE '%court does not exist%' THEN 'PASS' ELSE 'FAIL' END, @msg);

DECLARE @rev17 INT;
BEGIN TRANSACTION;
EXEC dbo.sp_prepare_final_report 6, 'Untraced', 12, 'Offender could not be traced.', @f OUTPUT;
EXEC dbo.sp_forward_final_report @f, 70;
EXEC dbo.sp_check_final_report @f, 68;
EXEC dbo.sp_approve_final_report @f, 62;
EXEC dbo.sp_submit_to_prosecution @f, 1, 62, @rev17 OUTPUT;
EXEC dbo.sp_prosecutor_review_report @rev17, 'Accepted for Filing', 78, NULL, 'Scrutinized for court test';
EXEC dbo.sp_file_report_in_court @f, 78, 1, 'DPP-P8-T17';
EXEC dbo.sp_record_magistrate_decision @f, 'Accepted', 70, NULL, 'Accepted', 1, 'JM-P8-T17';
SELECT @n = COUNT(*) FROM final_reports WHERE report_id = @f AND court_id = 1;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('17 A magistrate decision stores the court after 7-stage prosecution filing', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows ', @n));

-- who may schedule
DECLARE @x INT = (SELECT TOP 1 officer_id FROM officers
                  WHERE dbo.fn_is_sho_or_above(officer_id) = 0 AND dbo.fn_has_active_assignment(officer_id, 6) = 0
                  ORDER BY officer_id);
IF @x IS NULL
  INSERT @r (test, result, detail) VALUES ('18 An outsider cannot schedule a hearing', 'SKIP', 'no such officer in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_schedule_hearing 6, 1, @soon, 'Trial', @x, @h OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('18 An officer who is not SHO/SP and not assigned cannot schedule', CASE WHEN @msg LIKE '%assigned IO%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
