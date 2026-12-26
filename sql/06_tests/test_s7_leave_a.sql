-- Expected: leave registered, officer 4 -> On Leave, one Temporary Cover row per open case of officer 4,
-- @covered rows equals that count, v_cases_needing_cover shows 0 rows for those cases (cover is Active).
-- Expected: rejected (error 50010), officer 6 is not an SHO or senior command officer (run before outer transaction so its CATCH rollback cannot undo setup)
DECLARE @covered INT;
DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @until DATE = DATEADD(DAY, 10, @today);
BEGIN TRY
  EXEC dbo.sp_start_leave_cover 7, @today, @until, 6, 6, 'x', @covered OUTPUT;
END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH;

BEGIN TRANSACTION;
EXEC dbo.sp_start_leave_cover @officer_id = 2, @from_date = @today, @to_date = @until,
     @cover_officer_id = 12, @approved_by = 1, @reason = 'Test leave', @covered_count = @covered OUTPUT;
SELECT @covered AS cases_covered;
SELECT * FROM case_assignments WHERE assignment_type = 'Temporary Cover';
SELECT * FROM v_cases_needing_cover;

-- Expected: cover ended, officer 2 Active again
EXEC dbo.sp_end_leave @officer_id = 2, @approved_by = 1;
SELECT officer_id, duty_status FROM officers WHERE officer_id = 2;
ROLLBACK;