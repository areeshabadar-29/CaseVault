-- Allowed: each returns rows
EXECUTE AS USER = 'cv_auditor';   SELECT TOP 3 * FROM dbo.v_auditor_activity;  REVERT;
EXECUTE AS USER = 'cv_commander'; SELECT TOP 3 * FROM dbo.v_officer_workload;  REVERT;

-- Denied: each must fail with "permission was denied"
EXECUTE AS USER = 'cv_auditor';
BEGIN TRY SELECT * FROM user_accounts; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH;
REVERT;

EXECUTE AS USER = 'cv_investigator';
BEGIN TRY EXEC dbo.sp_assign_officer 1, 2, 'Primary', '2026-12-01', NULL, 1; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH;
REVERT;

EXECUTE AS USER = 'cv_admin';
BEGIN TRY DELETE FROM officers WHERE officer_id = 12; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH;
REVERT;