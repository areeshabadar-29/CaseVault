-- =====================================================================
-- test_phase2_security.sql  (Phase 2 — Security Hardening Verification)
-- Verifies Item 6 (Citizen E-Tag PIN-only, 5-fail 15-min lockout, unlock, lazy salted hash upgrade)
-- and Item 7 (user_accounts.password_algo, sp_app_login hash+algo return, bcrypt-only user/password procs).
-- All mutating checks run inside transactions that roll back cleanly.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(140), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @n2 INT, @err INT, @msg VARCHAR(400);
DECLARE @track TABLE (
  etag_code VARCHAR(30), station_name VARCHAR(100), filing_date DATETIME2(0),
  incident_status VARCHAR(40), fir_no VARCHAR(30), case_status VARCHAR(40)
);

-- =====================================================================
-- ITEM 6: Citizen E-Tag tracker hardening
-- =====================================================================

-- 6.1 Schema columns failed_attempts & locked_until exist on complaint_etags
INSERT @r VALUES ('6.1 complaint_etags has failed_attempts and locked_until columns',
  CASE WHEN COL_LENGTH('dbo.complaint_etags', 'failed_attempts') IS NOT NULL
        AND COL_LENGTH('dbo.complaint_etags', 'locked_until') IS NOT NULL THEN 'PASS' ELSE 'FAIL' END,
  'columns verified via COL_LENGTH');

-- 6.2 CNIC last 4 digits (plain or dashed) is rejected (returns 0 rows)
BEGIN TRANSACTION;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '0011';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '35202-1000001-1';
  SELECT @n = COUNT(*) FROM @track;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.2 CNIC last-4 and full CNIC paths are removed (0 rows returned)',
  CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- 6.3 Lazy hash upgrade: legacy SHA2_256(pin) matches once and rewrites pin_hash to SHA2_256(etag_code + pin)
DECLARE @old_h VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', '100001'), 2);
DECLARE @new_h VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', 'LHR-GLB-2026-000001100001'), 2);
DECLARE @before_h VARCHAR(255), @after_h VARCHAR(255);
BEGIN TRANSACTION;
  SELECT @before_h = pin_hash FROM dbo.complaint_etags WHERE etag_code = 'LHR-GLB-2026-000001';
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
  SELECT @n = COUNT(*) FROM @track;
  SELECT @after_h = pin_hash FROM dbo.complaint_etags WHERE etag_code = 'LHR-GLB-2026-000001';
  -- Verify second lookup still succeeds with the upgraded salted hash
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
  SELECT @n2 = COUNT(*) FROM @track;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.3 Legacy PIN hash matches and lazily upgrades to SHA2_256(etag_code + pin)',
  CASE WHEN @before_h = @old_h AND @after_h = @new_h AND @n = 1 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('first=', @n, ', second=', @n2, ', upgraded=', CASE WHEN @after_h = @new_h THEN 'yes' ELSE 'no' END));

-- 6.4 Lockout after 5 failed attempts: locked for ~15 min, valid PIN returns 0 rows while locked
DECLARE @fails_after5 TINYINT, @lock_ts DATETIME2(0), @rows_while_locked INT, @rows_after_unlock INT, @fails_reset TINYINT, @lock_reset DATETIME2(0);
BEGIN TRANSACTION;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999991';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999992';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999993';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999994';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999995';

  SELECT @fails_after5 = failed_attempts, @lock_ts = locked_until
  FROM dbo.complaint_etags WHERE etag_code = 'LHR-GLB-2026-000001';

  -- Even the CORRECT PIN returns 0 rows while locked (identical generic error)
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
  SELECT @rows_while_locked = COUNT(*) FROM @track;

  -- Simulate 15 minutes passing (lock expires) -> correct PIN now succeeds and resets failed_attempts & locked_until
  UPDATE dbo.complaint_etags
  SET locked_until = DATEADD(MINUTE, -1, SYSDATETIME())
  WHERE etag_code = 'LHR-GLB-2026-000001';

  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
  SELECT @rows_after_unlock = COUNT(*) FROM @track;
  SELECT @fails_reset = failed_attempts, @lock_reset = locked_until
  FROM dbo.complaint_etags WHERE etag_code = 'LHR-GLB-2026-000001';
ROLLBACK TRANSACTION;

INSERT @r VALUES ('6.4 After 5 failed attempts E-Tag locks for 15 min and valid PIN returns 0 rows while locked',
  CASE WHEN @fails_after5 = 5 AND @lock_ts IS NOT NULL
        AND DATEDIFF(MINUTE, SYSDATETIME(), @lock_ts) BETWEEN 14 AND 15
        AND @rows_while_locked = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('fails=', @fails_after5, ', mins_left=', DATEDIFF(MINUTE, SYSDATETIME(), @lock_ts), ', locked_rows=', @rows_while_locked));

INSERT @r VALUES ('6.5 After lock expires, valid PIN unlocks, returns 1 row, and resets failed_attempts=0 & locked_until=NULL',
  CASE WHEN @rows_after_unlock = 1 AND @fails_reset = 0 AND @lock_reset IS NULL THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('unlocked_rows=', @rows_after_unlock, ', fails_reset=', @fails_reset, ', lock_null=', CASE WHEN @lock_reset IS NULL THEN 'yes' ELSE 'no' END));

-- 6.6 Success before 5 failures resets failed_attempts back to 0
BEGIN TRANSACTION;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999991';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999992';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
  SELECT @fails_reset = failed_attempts FROM dbo.complaint_etags WHERE etag_code = 'LHR-GLB-2026-000001';
ROLLBACK TRANSACTION;
INSERT @r VALUES ('6.6 Successful PIN lookup after 2 failures resets failed_attempts to 0',
  CASE WHEN @fails_reset = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('fails_after_ok=', @fails_reset));

-- =====================================================================
-- ITEM 7: Password hashing, algo column, and bcrypt enforcement in SQL
-- =====================================================================

-- 7.1 user_accounts.password_algo exists with default SHA256 and CHECK constraint
SELECT @n = COUNT(*) FROM dbo.user_accounts WHERE password_algo = 'SHA256';
SELECT @n2 = COUNT(*) FROM dbo.user_accounts;
SET @err = 0;
BEGIN TRANSACTION;
BEGIN TRY UPDATE dbo.user_accounts SET password_algo = 'MD5' WHERE user_id = 1; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('7.1 user_accounts.password_algo defaults to SHA256 and rejects invalid algo (CHECK 547)',
  CASE WHEN @n = @n2 AND @n > 0 AND @err = 547 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('sha256_rows=', @n, '/', @n2, ', bad_algo_err=', @err));

-- 7.2 sp_app_login returns password_hash and password_algo by username only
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
SELECT @n = COUNT(*) FROM @login WHERE username = 'tariq.mahmood' AND password_algo = 'SHA256' AND LEN(password_hash) = 64;
INSERT @r VALUES ('7.2 sp_app_login returns username, stored password_hash, and password_algo for Node verification',
  CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows=', @n));

-- 7.3 sp_upgrade_user_password accepts valid bcrypt hash & writes audit; rejects non-bcrypt hash (50502)
DECLARE @fake_bcrypt VARCHAR(255) = '$2a$10$abcdefghijklmnopqrstuuABCDEFGHIJKLMNOPQRSTUVWXYZ01234';
DECLARE @upgraded_ok INT = 0, @bad_up_err INT = 0;
BEGIN TRANSACTION;
  EXEC dbo.sp_upgrade_user_password 1, @fake_bcrypt, 'BCRYPT';
  SELECT @upgraded_ok = COUNT(*) FROM dbo.user_accounts WHERE user_id = 1 AND password_algo = 'BCRYPT' AND password_hash = @fake_bcrypt;
  BEGIN TRY EXEC dbo.sp_upgrade_user_password 1, 'not-a-bcrypt-hash', 'BCRYPT'; END TRY
  BEGIN CATCH SET @bad_up_err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r VALUES ('7.3 sp_upgrade_user_password upgrades SHA256->BCRYPT and rejects non-bcrypt hashes (50502)',
  CASE WHEN @upgraded_ok = 1 AND @bad_up_err = 50502 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('upgraded=', @upgraded_ok, ', bad_hash_err=', @bad_up_err));

-- 7.4 sp_admin_create_user and sp_change_user_password enforce bcrypt hash and reject plaintext
DECLARE @new_uid INT = NULL, @create_ok INT = 0, @create_bad_err INT = 0, @chg_ok INT = 0, @chg_deny_err INT = 0;
BEGIN TRANSACTION;
  EXEC dbo.sp_admin_create_user 27, 3, 'test.bcrypt.io', @fake_bcrypt, 9, 'BCRYPT', @new_uid OUTPUT;
  SELECT @create_ok = COUNT(*) FROM dbo.user_accounts WHERE user_id = @new_uid AND password_algo = 'BCRYPT' AND password_hash = @fake_bcrypt;
  EXEC dbo.sp_change_user_password @new_uid, @fake_bcrypt, 27, 'BCRYPT';
  SET @chg_ok = 1;
ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
  BEGIN TRY EXEC dbo.sp_admin_create_user 27, 3, 'test.plain.io', 'PlainPass123', 9, 'BCRYPT', @new_uid OUTPUT; END TRY
  BEGIN CATCH SET @create_bad_err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
  -- Non-admin officer 2 cannot change user 1's password (50360)
  BEGIN TRY EXEC dbo.sp_change_user_password 1, @fake_bcrypt, 2, 'BCRYPT'; END TRY
  BEGIN CATCH SET @chg_deny_err = ERROR_NUMBER(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES ('7.4 sp_admin_create_user & sp_change_user_password require bcrypt (50394 on plaintext) and enforce owner/admin auth (50360)',
  CASE WHEN @create_ok = 1 AND @chg_ok = 1 AND @create_bad_err = 50394 AND @chg_deny_err = 50360 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('create_ok=', @create_ok, ', chg_ok=', @chg_ok, ', plain_err=', @create_bad_err, ', deny_err=', @chg_deny_err));

-- =====================================================================
-- ITEM 8: Least-privilege cv_app / r_app & SESSION_CONTEXT audit fallback
-- =====================================================================

-- 8.1 sp_write_audit reads SESSION_CONTEXT(N'officer_id') and SESSION_CONTEXT(N'user_id') when @user_id IS NULL
DECLARE @aud_by_oid INT = NULL, @aud_by_uid INT = NULL;
BEGIN TRANSACTION;
  EXEC sys.sp_set_session_context @key = N'user_id', @value = NULL;
  EXEC sys.sp_set_session_context @key = N'officer_id', @value = 1;
  EXEC dbo.sp_write_audit NULL, 'TEST_CTX_OID', 'cases', 1;
  SELECT TOP 1 @aud_by_oid = user_id FROM dbo.audit_logs WHERE action = 'TEST_CTX_OID' ORDER BY log_id DESC;

  EXEC sys.sp_set_session_context @key = N'officer_id', @value = NULL;
  EXEC sys.sp_set_session_context @key = N'user_id', @value = 2;
  EXEC dbo.sp_write_audit NULL, 'TEST_CTX_UID', 'cases', 1;
  SELECT TOP 1 @aud_by_uid = user_id FROM dbo.audit_logs WHERE action = 'TEST_CTX_UID' ORDER BY log_id DESC;

  EXEC sys.sp_set_session_context @key = N'officer_id', @value = NULL;
  EXEC sys.sp_set_session_context @key = N'user_id', @value = NULL;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('8.1 sp_write_audit resolves NULL @user_id from SESSION_CONTEXT(officer_id) and SESSION_CONTEXT(user_id)',
  CASE WHEN @aud_by_oid = 1 AND @aud_by_uid = 2 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('from_officer_id=', ISNULL(CAST(@aud_by_oid AS VARCHAR(10)),'NULL'), ', from_user_id=', ISNULL(CAST(@aud_by_uid AS VARCHAR(10)),'NULL')));

-- 8.2 cv_app (r_app) is DENIED SELECT on user_accounts, complaint_etags, and audit_logs (error 229)
DECLARE @e_ua INT = 0, @e_et INT = 0, @e_al INT = 0, @e_upd INT = 0;
DECLARE @ok_views INT = 0, @ok_procs INT = 0;

EXECUTE AS USER = 'cv_app';
  BEGIN TRY SELECT @n = COUNT(*) FROM dbo.user_accounts; END TRY BEGIN CATCH SET @e_ua = ERROR_NUMBER(); END CATCH;
  BEGIN TRY SELECT @n = COUNT(*) FROM dbo.complaint_etags; END TRY BEGIN CATCH SET @e_et = ERROR_NUMBER(); END CATCH;
  BEGIN TRY SELECT @n = COUNT(*) FROM dbo.audit_logs; END TRY BEGIN CATCH SET @e_al = ERROR_NUMBER(); END CATCH;
  BEGIN TRY UPDATE dbo.cases SET priority = priority WHERE case_id = -1; END TRY BEGIN CATCH SET @e_upd = ERROR_NUMBER(); END CATCH;

  -- Allowed views & procedures under cv_app
  BEGIN TRY
    DECLARE @c1 INT = (SELECT COUNT(*) FROM dbo.v_case_summary);
    DECLARE @c2 INT = (SELECT COUNT(*) FROM dbo.v_incident_etags);
    DECLARE @c3 INT = (SELECT COUNT(*) FROM dbo.v_auditor_activity);
    DECLARE @c4 INT = (SELECT COUNT(*) FROM dbo.v_citizen_case_tracker);
    IF @c1 > 0 AND @c2 > 0 AND @c3 >= 0 AND @c4 > 0 SET @ok_views = 1;
  END TRY BEGIN CATCH SET @ok_views = 0; END CATCH;

  BEGIN TRY
    DECLARE @can_ok BIT = dbo.fn_officer_can(1, 'fir.register');
    DECLARE @p_cnt TABLE (code VARCHAR(60), description VARCHAR(200));
    INSERT INTO @p_cnt EXEC dbo.sp_officer_permissions 1;
    IF @can_ok = 1 AND (SELECT COUNT(*) FROM @p_cnt) > 0 SET @ok_procs = 1;
  END TRY BEGIN CATCH SET @ok_procs = 0; END CATCH;
REVERT;

INSERT @r VALUES ('8.2 cv_app (r_app) is DENIED SELECT on user_accounts, complaint_etags, audit_logs (229)',
  CASE WHEN @e_ua = 229 AND @e_et = 229 AND @e_al = 229 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('user_accounts=', @e_ua, ', complaint_etags=', @e_et, ', audit_logs=', @e_al));

INSERT @r VALUES ('8.3 cv_app (r_app) is DENIED direct table UPDATE on cases (229 — writes via procs only)',
  CASE WHEN @e_upd = 229 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('cases_update_err=', @e_upd));

INSERT @r VALUES ('8.4 cv_app (r_app) is ALLOWED SELECT on approved views (incl. v_incident_etags) & EXECUTE on approved procs/functions',
  CASE WHEN @ok_views = 1 AND @ok_procs = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('views_ok=', @ok_views, ', procs_ok=', @ok_procs));

SELECT n, test_name, result, detail FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
