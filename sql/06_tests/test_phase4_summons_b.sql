-- test_phase4_summons_b.sql : run on casevault after a full rebuild. Expected: every row PASS (or SKIP).
-- Tests that change data run inside a transaction that is rolled back.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @n3 INT, @s INT, @msg VARCHAR(400), @st VARCHAR(20);
DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @soon DATE = DATEADD(DAY, 3, @today);

-- seed checks
SELECT @n = COUNT(*) FROM summons;
INSERT @r (test, result, detail) VALUES ('1 Five summons are seeded', CASE WHEN @n = 5 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = times_called, @n2 = times_appeared, @n3 = times_not_appeared FROM v_summons_count WHERE participant_id = 3;
INSERT @r (test, result, detail) VALUES ('2 Participant 3: called 3 times, came once, missed twice', CASE WHEN @n = 3 AND @n2 = 1 AND @n3 = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @n2, ' / ', @n3));

SELECT @n = times_called, @n2 = times_appeared, @n3 = times_not_appeared FROM v_summons_count WHERE participant_id = 5;
INSERT @r (test, result, detail) VALUES ('3 Participant 5: called once, came', CASE WHEN @n = 1 AND @n2 = 1 AND @n3 = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @n2, ' / ', @n3));

-- issue a summons
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
SELECT @n = times_called FROM v_summons_count WHERE participant_id = 6;
SELECT @st = status FROM summons WHERE summons_id = @s;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('4 Issuing a summons makes the participant called 2 times, status Issued', CASE WHEN @n = 2 AND @st = 'Issued' THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @st));

-- cancelled does not count
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
EXEC dbo.sp_record_summons_outcome @s, 'Cancelled', 1, NULL, 'Issued by mistake';
SELECT @n = times_called FROM v_summons_count WHERE participant_id = 6;
SELECT @st = status FROM summons WHERE summons_id = @s;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 A cancelled summons does not count as a call', CASE WHEN @n = 1 AND @st = 'Cancelled' THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @st));

-- did not appear
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
EXEC dbo.sp_record_summons_outcome @s, 'Did Not Appear', 1;
SELECT @n = times_called, @n2 = times_not_appeared FROM v_summons_count WHERE participant_id = 6;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6 Did Not Appear is counted', CASE WHEN @n = 2 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' / ', @n2));

-- appeared
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
EXEC dbo.sp_record_summons_outcome @s, 'Appeared', 1, @today;
SELECT @n = times_appeared FROM v_summons_count WHERE participant_id = 6;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('7 Appeared is counted', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('appeared ', @n));

-- rejections
SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_record_summons_outcome 1, 'Appeared', 1, @today; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('8 A summons with an outcome cannot get a second outcome', CASE WHEN @msg LIKE '%already has an outcome%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_issue_summons 6, 1, '2026-01-01', 'x', '2026-02-01', @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 Appear-by date before the issue date is rejected', CASE WHEN @msg LIKE '%cannot be before%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_issue_summons 6, 1, @soon, '   ', NULL, @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 A summons without a reason is rejected', CASE WHEN @msg LIKE '%reason is required%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY EXEC dbo.sp_issue_summons 9999, 1, @soon, 'x', NULL, @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 An unknown participant is rejected', CASE WHEN @msg LIKE '%does not exist%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
EXEC dbo.sp_issue_summons 6, 1, @soon, 'Questioning again', NULL, @s OUTPUT;
BEGIN TRY EXEC dbo.sp_record_summons_outcome @s, 'Appeared', 1, NULL; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('12 Appeared without a date is rejected', CASE WHEN @msg LIKE '%date of appearance%' THEN 'PASS' ELSE 'FAIL' END, @msg);

SET @msg = 'no error';
BEGIN TRANSACTION;
BEGIN TRY UPDATE summons SET status = 'Appeared', appeared_on = @today WHERE summons_id = 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('13 Changing a finished summons directly is blocked by the trigger', CASE WHEN @msg LIKE '%cannot be changed%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- who may issue
DECLARE @case6 INT = (SELECT case_id FROM case_participants WHERE participant_id = 6);
DECLARE @x INT = (SELECT TOP 1 officer_id FROM officers
                  WHERE dbo.fn_is_supervisor(officer_id) = 0 AND dbo.fn_has_active_assignment(officer_id, @case6) = 0
                  ORDER BY officer_id);
IF @x IS NULL
  INSERT @r (test, result, detail) VALUES ('14 An outsider cannot issue a summons', 'SKIP', 'no such officer in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_issue_summons 6, @x, @soon, 'x', NULL, @s OUTPUT; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('14 An officer who is not a supervisor and not assigned cannot issue', CASE WHEN @msg LIKE '%supervisor or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);

  SET @msg = 'no error';
  BEGIN TRANSACTION;
  BEGIN TRY INSERT INTO summons (participant_id, issued_by, appear_by, reason) VALUES (6, @x, @soon, 'x'); END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('15 The trigger blocks the same thing on a direct insert', CASE WHEN @msg LIKE '%supervisor or an officer assigned%' THEN 'PASS' ELSE 'FAIL' END, @msg);
END

DECLARE @ao INT, @ac INT, @ap INT;
SELECT TOP 1 @ao = a.officer_id, @ac = a.case_id
FROM case_assignments a
WHERE a.end_date IS NULL AND dbo.fn_is_supervisor(a.officer_id) = 0
  AND EXISTS (SELECT 1 FROM case_participants p WHERE p.case_id = a.case_id)
ORDER BY a.assignment_id;
SELECT TOP 1 @ap = participant_id FROM case_participants WHERE case_id = @ac ORDER BY participant_id;
IF @ao IS NULL
  INSERT @r (test, result, detail) VALUES ('16 An assigned officer can issue a summons', 'SKIP', 'no assigned non-supervisor officer in the seed');
ELSE
BEGIN
  SET @s = NULL;
  BEGIN TRANSACTION;
  EXEC dbo.sp_issue_summons @ap, @ao, @soon, 'Assigned officer calls the witness', NULL, @s OUTPUT;
  SELECT @n = COUNT(*) FROM summons WHERE summons_id = @s;
  ROLLBACK TRANSACTION;
  INSERT @r (test, result, detail) VALUES ('16 An assigned officer can issue a summons', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows ', @n));
END

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
