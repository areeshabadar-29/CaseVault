-- Expected: fn_is_sho_or_above(1)=1, (5)=1, (2)=0, (4)=0 (no account), (999)=0
SELECT dbo.fn_is_sho_or_above(1) AS officer1, dbo.fn_is_sho_or_above(5) AS officer5,
       dbo.fn_is_sho_or_above(2) AS officer2, dbo.fn_is_sho_or_above(4) AS officer4,
       dbo.fn_is_sho_or_above(999) AS unknown_officer;

-- Expected: one new audit row (count goes up by 1)
SELECT COUNT(*) AS before_count FROM audit_logs;
EXEC dbo.sp_write_audit @user_id = 1, @action = 'TEST', @table_name = 'cases', @record_id = 1;
SELECT COUNT(*) AS after_count FROM audit_logs;

-- Expected: both fail with error 50002 / 50003
BEGIN TRY UPDATE audit_logs SET action = 'X' WHERE log_id = 1; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS update_error, ERROR_MESSAGE() AS msg; END CATCH;
BEGIN TRY DELETE FROM audit_logs WHERE log_id = 1; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS delete_error, ERROR_MESSAGE() AS msg; END CATCH;