-- procedures_app_b.sql  (Phase 9 & Phase 10)
-- Login and Administrator management procedures for the web app.
-- Password hashes never leave the database.
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_app_login
  @username VARCHAR(50),
  @password VARCHAR(100)
AS
BEGIN
  SET NOCOUNT ON;
  SELECT u.user_id,
         u.officer_id,
         u.role_id,
         r.role_name,
         o.full_name,
         o.badge_number,
         o.branch,
         rk.rank_id,
         rk.rank_name,
         rk.short_code AS rank_code,
         rk.rank_level,
         rk.is_gazetted,
         d.designation_id,
         ISNULL(d.designation_name, r.role_name) AS designation_name,
         d.short_code AS designation_code,
         o.station_id,
         ps.station_name,
         COALESCE(od.sub_division_id, ps.sub_division_id) AS sub_division_id,
         sd.sub_division_name,
         COALESCE(od.district_id, sd.district_id) AS district_id,
         dist.district_name,
         CASE
           WHEN r.role_name IN ('SP', 'DPO/CPO', 'Auditor', 'Administrator') THEN 'District'
           WHEN r.role_name = 'SDPO' THEN 'Sub-Division'
           ELSE 'Station'
         END AS visibility_scope
  FROM dbo.user_accounts u
  JOIN dbo.roles r            ON r.role_id = u.role_id
  JOIN dbo.officers o         ON o.officer_id = u.officer_id
  JOIN dbo.ranks rk           ON rk.rank_id = o.rank_id
  JOIN dbo.police_stations ps ON ps.station_id = o.station_id
  LEFT JOIN dbo.officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
  LEFT JOIN dbo.designations d          ON d.designation_id = od.designation_id
  LEFT JOIN dbo.sub_divisions sd        ON sd.sub_division_id = COALESCE(od.sub_division_id, ps.sub_division_id)
  LEFT JOIN dbo.districts dist          ON dist.district_id = COALESCE(od.district_id, sd.district_id)
  WHERE u.username = @username
    AND u.is_active = 1
    AND u.password_hash = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @password), 2);
END;
GO

-- Administrator: list user accounts (never returns password_hash)
CREATE OR ALTER PROCEDURE dbo.sp_admin_list_users
AS
BEGIN
  SET NOCOUNT ON;
  SELECT u.user_id, u.username, u.is_active, u.role_id, r.role_name,
         u.officer_id, o.full_name, o.badge_number, o.branch, o.duty_status,
         rk.rank_name, rk.short_code AS rank_code,
         ps.station_name, sd.sub_division_name, d.designation_name
  FROM dbo.user_accounts u
  JOIN dbo.roles r            ON r.role_id = u.role_id
  JOIN dbo.officers o         ON o.officer_id = u.officer_id
  JOIN dbo.ranks rk           ON rk.rank_id = o.rank_id
  JOIN dbo.police_stations ps ON ps.station_id = o.station_id
  LEFT JOIN dbo.sub_divisions sd        ON sd.sub_division_id = ps.sub_division_id
  LEFT JOIN dbo.officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
  LEFT JOIN dbo.designations d          ON d.designation_id = od.designation_id
  ORDER BY u.user_id;
END;
GO

-- Administrator: create a user account for an existing officer
CREATE OR ALTER PROCEDURE dbo.sp_admin_create_user
  @officer_id INT,
  @role_id    INT,
  @username   VARCHAR(50),
  @password   VARCHAR(100),
  @admin_by   INT,
  @user_id    INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @user_id = NULL;
  BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua JOIN dbo.roles r ON r.role_id = ua.role_id
                   WHERE ua.officer_id = @admin_by AND ua.is_active = 1 AND r.role_name = 'Administrator')
      THROW 50390, 'Only an active Administrator can create user accounts.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id)
      THROW 50391, 'Officer does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = @role_id)
      THROW 50392, 'Role does not exist.', 1;
    IF @username IS NULL OR LEN(LTRIM(RTRIM(@username))) < 3
      THROW 50393, 'Username must be at least 3 characters.', 1;
    IF @password IS NULL OR LEN(@password) < 6
      THROW 50394, 'Password must be at least 6 characters.', 1;
    IF EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = LTRIM(RTRIM(@username)))
      THROW 50395, 'That username is already taken.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, is_active)
    VALUES (@officer_id, @role_id, LTRIM(RTRIM(@username)),
            CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @password), 2), 1);
    SET @user_id = SCOPE_IDENTITY();

    DECLARE @admin_uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @admin_by);
    EXEC dbo.sp_write_audit @admin_uid, 'CREATE_USER', 'user_accounts', @user_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- Administrator: enable or disable a user account
CREATE OR ALTER PROCEDURE dbo.sp_admin_toggle_user
  @target_user_id INT,
  @is_active      BIT,
  @admin_by       INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua JOIN dbo.roles r ON r.role_id = ua.role_id
                   WHERE ua.officer_id = @admin_by AND ua.is_active = 1 AND r.role_name = 'Administrator')
      THROW 50390, 'Only an active Administrator can manage user accounts.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @target_user_id)
      THROW 50396, 'User account does not exist.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.user_accounts SET is_active = @is_active WHERE user_id = @target_user_id;
    DECLARE @admin_uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @admin_by);
    EXEC dbo.sp_write_audit @admin_uid, 'UPDATE_USER_STATUS', 'user_accounts', @target_user_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- Administrator: add a new police station under a sub-division
CREATE OR ALTER PROCEDURE dbo.sp_admin_create_station
  @station_name    VARCHAR(100),
  @sub_division_id INT,
  @address         VARCHAR(255) = NULL,
  @phone           VARCHAR(20)  = NULL,
  @admin_by        INT,
  @station_id      INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @station_id = NULL;
  BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts ua JOIN dbo.roles r ON r.role_id = ua.role_id
                   WHERE ua.officer_id = @admin_by AND ua.is_active = 1 AND r.role_name = 'Administrator')
      THROW 50390, 'Only an active Administrator can create police stations.', 1;
    IF @station_name IS NULL OR LEN(LTRIM(RTRIM(@station_name))) = 0
      THROW 50397, 'Station name is required.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.sub_divisions WHERE sub_division_id = @sub_division_id)
      THROW 50398, 'Sub-division does not exist.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.police_stations (station_name, address, phone, sub_division_id)
    VALUES (LTRIM(RTRIM(@station_name)), @address, @phone, @sub_division_id);
    SET @station_id = SCOPE_IDENTITY();

    DECLARE @admin_uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @admin_by);
    EXEC dbo.sp_write_audit @admin_uid, 'CREATE_STATION', 'police_stations', @station_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
