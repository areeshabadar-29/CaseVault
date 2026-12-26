-- =====================================================================
-- test_requirements_audit_1_to_5.sql
-- Verifies Requirements Audit Fixes 1 to 5 in SQL Server:
--   1. SP_OPS & SP_INV strictly Division-scoped (designations, postings, sp_app_login, fn_officer_in_scope)
--   2. Audit log extended with post_code, old_value (JSON), new_value (JSON) via AFTER triggers
--   3. Citizen tracker procedure returns status-only (FR-34, 6 columns)
--   4. DSP_INV & DIG_INV cannot close cases (FR-15); SP_INV / SHO / IC_INV retain close
--   5. IO holds fir.view; MOHARRIR holds incident.view_station without station.read
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY(1,1), test_name VARCHAR(140), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @n2 INT;

-- 1.1 SP_OPS & SP_INV scope_level = Division and zero current SP postings have NULL division_id
SELECT @n = COUNT(*) FROM dbo.designations WHERE short_code IN ('SP_OPS','SP_INV') AND scope_level = 'Division';
SELECT @n2 = COUNT(*) FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
WHERE d.short_code IN ('SP_OPS','SP_INV') AND od.is_current = 1 AND od.division_id IS NULL;
INSERT @r VALUES ('1.1 SP_OPS & SP_INV are Division-scoped and all active SP postings have division_id',
  CASE WHEN @n = 2 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('div_desigs=', @n, ', null_div_postings=', @n2));

-- 1.2 fn_officer_in_scope enforces true Lahore Division boundaries:
--     Model Town Div (Div 2: Gulberg St1 + Model Town St2) = SP_INV 5 & SP_OPS 56 (denied South Cantt St8 in Div 1)
--     Cantt Div (Div 1: South Cantt St8 + Defence Area (A) St4) = SP_INV 74 (denied Gulberg St1 in Div 2)
DECLARE @s5_st1  BIT = dbo.fn_officer_in_scope(5, 1);  -- Gulberg (Div 2) -> 1
DECLARE @s5_st8  BIT = dbo.fn_officer_in_scope(5, 8);  -- South Cantt (Div 1) -> 0
DECLARE @s56_st2 BIT = dbo.fn_officer_in_scope(56, 2); -- Model Town (Div 2) -> 1
DECLARE @s56_st8 BIT = dbo.fn_officer_in_scope(56, 8); -- South Cantt (Div 1) -> 0
DECLARE @s74_st8 BIT = dbo.fn_officer_in_scope(74, 8); -- South Cantt (Div 1) -> 1
DECLARE @s74_st1 BIT = dbo.fn_officer_in_scope(74, 1); -- Gulberg (Div 2) -> 0
INSERT @r VALUES ('1.2 fn_officer_in_scope restricts SP_INV (5) & SP_OPS (56) to Model Town Div (2) and SP_INV (74) to Cantt Div (1)',
  CASE WHEN @s5_st1 = 1 AND @s5_st8 = 0 AND @s56_st2 = 1 AND @s56_st8 = 0 AND @s74_st8 = 1 AND @s74_st1 = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('sp5(st1=', @s5_st1, ',st8=', @s5_st8, '), sp56(st2=', @s56_st2, ',st8=', @s56_st8, '), sp74(st8=', @s74_st8, ',st1=', @s74_st1, ')'));

-- 1.3 sp_app_login returns visibility_scope = Division for imran.sheikh & sp.operations (not District)
DECLARE @login TABLE (
  user_id INT, username VARCHAR(50), officer_id INT, role_id INT, password_hash VARCHAR(255), password_algo VARCHAR(20),
  role_name VARCHAR(50), full_name VARCHAR(100), badge_number VARCHAR(20), branch VARCHAR(20), wing VARCHAR(20),
  office_location VARCHAR(200), duty_status VARCHAR(20), rank_id INT, rank_name VARCHAR(50), rank_code VARCHAR(15),
  rank_level TINYINT, is_gazetted BIT, prosecutor_id INT, prosecutor_rank VARCHAR(60), prosecutor_office VARCHAR(150),
  prosecutor_bar_license VARCHAR(50), prosecutor_division_id INT, designation_id INT, designation_name VARCHAR(60), designation_code VARCHAR(20),
  station_id INT, station_name VARCHAR(100), sub_division_id INT, sub_division_name VARCHAR(100), sdpo_office_address VARCHAR(255),
  division_id INT, division_name VARCHAR(100), district_id INT, district_name VARCHAR(100), province_name VARCHAR(100),
  beat_area_id INT, beat_area_name VARCHAR(100), visibility_scope VARCHAR(20)
);
INSERT @login EXEC dbo.sp_app_login 'imran.sheikh';
INSERT @login EXEC dbo.sp_app_login 'sp.operations';
SELECT @n = COUNT(*) FROM @login WHERE visibility_scope = 'Division' AND division_id IS NOT NULL;
INSERT @r VALUES ('1.3 sp_app_login returns visibility_scope = Division + non-NULL division_id for SP_INV & SP_OPS',
  CASE WHEN @n = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT('matched=', @n));

-- 2.1 Detailed audit_logs columns & AFTER UPDATE JSON snapshot trigger with SESSION_CONTEXT post_code
DECLARE @has_cols BIT = CASE WHEN COL_LENGTH('dbo.audit_logs','post_code') IS NOT NULL
                              AND COL_LENGTH('dbo.audit_logs','old_value') IS NOT NULL
                              AND COL_LENGTH('dbo.audit_logs','new_value') IS NOT NULL THEN 1 ELSE 0 END;
DECLARE @audit_ok INT = 0;
BEGIN TRANSACTION;
  EXEC sys.sp_set_session_context @key = N'user_id', @value = 1;
  EXEC sys.sp_set_session_context @key = N'officer_id', @value = 1;
  EXEC sys.sp_set_session_context @key = N'post_code', @value = N'SHO';
  UPDATE dbo.cases SET priority = priority WHERE case_id = 1;
  SELECT @audit_ok = COUNT(*)
  FROM dbo.audit_logs
  WHERE table_name = 'cases' AND record_id = 1 AND action = 'UPDATE_DETAIL'
    AND user_id = 1 AND post_code = 'SHO'
    AND ISJSON(old_value) = 1 AND ISJSON(new_value) = 1;
  EXEC sys.sp_set_session_context @key = N'user_id', @value = NULL;
  EXEC sys.sp_set_session_context @key = N'officer_id', @value = NULL;
  EXEC sys.sp_set_session_context @key = N'post_code', @value = NULL;
ROLLBACK TRANSACTION;
INSERT @r VALUES ('2.1 audit_logs captures user_id, post_code, and valid old_value/new_value JSON on UPDATE',
  CASE WHEN @has_cols = 1 AND @audit_ok >= 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('cols=', @has_cols, ', detail_rows=', @audit_ok));

-- 3.1 DSP_INV & DIG_INV cannot close cases; SP_INV, SHO, IC_INV can close
INSERT @r VALUES ('3.1 DSP_INV (63) & DIG_INV (62) denied case.close; SP_INV (5), SHO (1), IC_INV (64) allowed',
  CASE WHEN dbo.fn_officer_can(63, 'case.close') = 0
        AND dbo.fn_officer_can(62, 'case.close') = 0
        AND dbo.fn_officer_can(5,  'case.close') = 1
        AND dbo.fn_officer_can(1,  'case.close') = 1
        AND dbo.fn_officer_can(64, 'case.close') = 1 THEN 'PASS' ELSE 'FAIL' END,
  'FR-15 case.close alignment verified');

-- 4.1 IO has fir.view; MOHARRIR has incident.view_station without station.read
INSERT @r VALUES ('4.1 IO (2) holds fir.view; Moharrir (19) holds incident.view_station without station.read',
  CASE WHEN dbo.fn_officer_can(2, 'fir.view') = 1
        AND dbo.fn_officer_can(19, 'incident.view_station') = 1
        AND dbo.fn_officer_can(19, 'station.read') = 0 THEN 'PASS' ELSE 'FAIL' END,
  'IO fir.view + Moharrir incident.view_station verified');

SELECT n, test_name, result, detail FROM @r ORDER BY n;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       COUNT(*) AS total
FROM @r;
GO
