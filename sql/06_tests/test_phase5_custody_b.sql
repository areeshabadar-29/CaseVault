-- test_phase5_custody_b.sql : run on casevault after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @c INT, @rm INT, @msg VARCHAR(400), @st VARCHAR(60), @h DECIMAL(7,1);
DECLARE @ago30 DATETIME2(0) = DATEADD(HOUR, -30, SYSDATETIME());
DECLARE @ago3 DATETIME2(0) = DATEADD(HOUR, -3, SYSDATETIME());
DECLARE @ago2 DATETIME2(0) = DATEADD(HOUR, -2, SYSDATETIME());

SELECT @n = COUNT(*) FROM custody_records;
SELECT @n2 = COUNT(*) FROM custody_remands;
INSERT @r (test, result, detail) VALUES ('1 At least three custody records and one remand order are seeded', CASE WHEN @n >= 3 AND @n2 >= 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' custodies, ', @n2, ' remands'));

SELECT @n = COUNT(*) FROM custody_records WHERE status = 'In Custody';
INSERT @r (test, result, detail) VALUES ('2 At least one suspect is in custody now', CASE WHEN @n >= 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM custody_records WHERE must_release_by <> DATEADD(HOUR, 24, arrested_at);
INSERT @r (test, result, detail) VALUES ('3 The first deadline is always arrested time plus 24 hours', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' wrong'));

SELECT @st = deadline_state FROM v_custody_status WHERE participant_id = 3;
INSERT @r (test, result, detail) VALUES ('4 Participant 3 (held 8 hours, released) ended in time', CASE WHEN @st = 'Ended in time' THEN 'PASS' ELSE 'FAIL' END, @st);

SELECT @st = deadline_state, @n = remand_days FROM v_custody_status WHERE participant_id = 8;
INSERT @r (test, result, detail) VALUES ('5 Participant 8 had 5 days of remand and ended inside it', CASE WHEN @st = 'Ended in time' AND @n = 5 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', remand days ', @n));

-- new custody now: within 24 hours
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
SELECT @st = deadline_state, @h = hours_left FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 A new custody is within 24 hours, about 24 hours left', CASE WHEN @st = 'Within 24 hours' AND @h BETWEEN 23.0 AND 24.0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', left ', @h));

-- held 30 hours, no remand: overdue
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago30, @c OUTPUT;
SELECT @st = deadline_state FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 Held 30 hours with no remand shows OVERDUE', CASE WHEN @st LIKE 'OVERDUE%' THEN 'PASS' ELSE 'FAIL' END, @st);

-- held 30 hours, a magistrate grants 7 days: no longer overdue
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago30, @c OUTPUT;
EXEC dbo.sp_grant_remand @c, 7, 1, 'Area Magistrate', 'Investigation needs the suspect', @rm OUTPUT, 1, 'JM-TEST-REM-08';
SELECT @st = deadline_state, @n = remand_days, @h = hours_left FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 After a 7-day remand the custody is under remand, not overdue', CASE WHEN @st LIKE 'Under remand until%' AND @n = 7 AND @h > 160 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', hours left ', @h));

-- two remands add up to exactly 15, a third day is refused
SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
EXEC dbo.sp_grant_remand @c, 7, 1, 'Area Magistrate', 'First physical remand', @rm OUTPUT, 1, 'JM-TEST-REM-09A';
EXEC dbo.sp_grant_remand @c, 8, 1, 'Area Magistrate', 'Second physical remand', @rm OUTPUT, 1, 'JM-TEST-REM-09B';
SELECT @n = remand_days FROM v_custody_status WHERE custody_id = @c;
BEGIN TRY EXEC dbo.sp_grant_remand @c, 1, 1, 'Area Magistrate', 'Exceeds 15 days', @rm OUTPUT, 1, 'JM-TEST-REM-09C'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 Remand can reach 15 days but not more', CASE WHEN @n = 15 AND @msg LIKE '%15 days%' THEN 'PASS' ELSE 'FAIL' END, CONCAT('total ', @n, '; ', @msg));

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
BEGIN TRY EXEC dbo.sp_grant_remand @c, 16, 1, 'Area Magistrate', 'Too many days', @rm OUTPUT, 1, 'JM-TEST-REM-10'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 A remand of 16 days is rejected', CASE WHEN @msg LIKE '%between 1 and 15%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_grant_remand 1, 3, 1, 'Area Magistrate', 'Ended custody', @rm OUTPUT, 1, 'JM-TEST-REM-11'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 Remand on a custody that already ended is rejected', CASE WHEN @msg LIKE '%already ended%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE custody_remands SET days_granted = 2 WHERE remand_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 A recorded remand order cannot be edited', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- held 30 hours then released: flagged as late
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago30, @c OUTPUT;
EXEC dbo.sp_end_custody @c, 'Released', 1, NULL, 'Released late';
SELECT @st = deadline_state FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 Released after 30 hours with no remand is recorded and flagged', CASE WHEN @st = 'Ended after the deadline' THEN 'PASS' ELSE 'FAIL' END, @st);

-- sent to judicial custody
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, NULL, @c OUTPUT;
EXEC dbo.sp_end_custody @c, 'Sent to Judicial Custody', 1, NULL, 'Sent on judicial warrant', 'District Jail (Camp Jail), Lahore', 'JW-P5-T14';
SELECT @st = status FROM custody_records WHERE custody_id = @c;
SELECT @n = COUNT(*) FROM custody_records WHERE custody_id = @c AND ended_at IS NOT NULL AND ended_by = 1;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('14 Sent to Judicial Custody ends the police custody with time and officer', CASE WHEN @st = 'Sent to Judicial Custody' AND @n = 1 THEN 'PASS' ELSE 'FAIL' END, @st);

-- ended much earlier than 24 hours is fine
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again with new evidence', 1, @ago3, @c OUTPUT;
EXEC dbo.sp_end_custody @c, 'Released', 1, @ago2;
SELECT @st = deadline_state, @h = hours_held FROM v_custody_status WHERE custody_id = @c;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('15 A suspect released after 1 hour is fine (custody can be shorter than a night)', CASE WHEN @st = 'Ended in time' AND @h = 1.0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@st, ', hours ', @h));

-- rejections
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 6, 1, 'x', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('16 A suspect already in custody cannot be taken in again', CASE WHEN @msg LIKE '%already in custody%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 1, 1, 'x', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('17 A complainant cannot be taken into custody', CASE WHEN @msg LIKE '%not a suspect%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 3, 1, 'x', 1, '2999-01-01', @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('18 An arrest time in the future is rejected', CASE WHEN @msg LIKE '%future%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_start_custody 3, 1, '   ', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('19 Custody without grounds is rejected', CASE WHEN @msg LIKE '%grounds%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_end_custody 1, 'Released', 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('20 A custody that has ended cannot be ended again', CASE WHEN @msg LIKE '%already ended%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_start_custody 3, 1, 'Arrested again', 1, @ago30, @c OUTPUT;
BEGIN TRY EXEC dbo.sp_end_custody @c, 'Released', 1, '2000-01-01'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('21 A custody cannot end before it began', CASE WHEN @msg LIKE '%before it began%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE custody_records SET end_note = 'changed' WHERE custody_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('22 Changing an ended custody directly is blocked by the trigger', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- who may record a custody
DECLARE @case3 INT = (SELECT case_id FROM case_participants WHERE participant_id = 3);
DECLARE @x INT = (SELECT TOP 1 officer_id FROM officers
                  WHERE dbo.fn_is_sho_or_above(officer_id) = 0 AND dbo.fn_has_active_assignment(officer_id, @case3) = 0
                  ORDER BY officer_id);
IF @x IS NULL
  INSERT @r (test, result, detail) VALUES ('23 An outsider cannot record a custody', 'SKIP', 'no such officer in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_start_custody 3, @x, 'x', 1, NULL, @c OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('23 An officer who is not SHO/SP and not assigned cannot record a custody', CASE WHEN @msg LIKE '%or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);

  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY INSERT INTO custody_records (participant_id, arrested_by, station_id, grounds) VALUES (3, @x, 1, 'x'); END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('24 The trigger blocks the same thing on a direct insert', CASE WHEN @msg LIKE '%or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
