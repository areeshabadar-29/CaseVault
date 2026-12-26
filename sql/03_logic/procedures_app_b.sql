-- procedures_app_b.sql  (Phase 9, Phase 10, Phase 11 & Phase 2 Security)
-- Login and Administrator management procedures for the web app.
-- sp_app_login returns password_hash + password_algo to the Node API ONLY (never sent to the browser).
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_app_login
  @username VARCHAR(50)
AS
BEGIN
  SET NOCOUNT ON;
  SELECT TOP 1
         u.user_id,
         u.username,
         u.officer_id,
         u.role_id,
         u.password_hash,
         u.password_algo,
         r.role_name,
         o.full_name,
         o.badge_number,
         o.branch,
         CASE WHEN o.branch = 'Prosecution' THEN 'Prosecution Service' ELSE o.wing END AS wing,
         CASE WHEN o.branch = 'Prosecution' THEN COALESCE(prx.office_name, o.office_location) ELSE o.office_location END AS office_location,
         o.duty_status,
         rk.rank_id,
         CASE WHEN o.branch = 'Prosecution' THEN COALESCE(prx.prosecutor_rank, 'Public Prosecutor') ELSE rk.rank_name END AS rank_name,
         CASE WHEN o.branch = 'Prosecution' THEN COALESCE(prx.prosecutor_rank, 'PP') ELSE rk.short_code END AS rank_code,
         rk.rank_level,
         rk.is_gazetted,
         prx.prosecutor_id,
         prx.prosecutor_rank,
         prx.office_name AS prosecutor_office,
         prx.bar_license_no AS prosecutor_bar_license,
         prx.division_id AS prosecutor_division_id,
         prim.designation_id,
         ISNULL(prim.designation_name, r.role_name) AS designation_name,
         prim.short_code AS designation_code,
         o.station_id,
         CASE WHEN o.branch = 'Prosecution' THEN NULL ELSE ps.station_name END AS station_name,
         COALESCE(prim.sub_division_id, CASE WHEN o.branch = 'Prosecution' THEN NULL ELSE ps.sub_division_id END) AS sub_division_id,
         CASE WHEN o.branch = 'Prosecution' THEN NULL ELSE sd.sub_division_name END AS sub_division_name,
         sd.sdpo_office_address,
         COALESCE(prx.division_id, prim.division_id, sd.division_id) AS division_id,
         dv.division_name,
         COALESCE(prx.district_id, prim.district_id, sd.district_id) AS district_id,
         dist.district_name,
         pr.province_name,
         prim.area_id AS beat_area_id,
         ba.area_name AS beat_area_name,
         CASE
           WHEN o.branch = 'Prosecution' THEN CASE WHEN prx.division_id IS NOT NULL THEN 'Division' ELSE 'District' END
           WHEN EXISTS (
             SELECT 1 FROM dbo.officer_designations od2 JOIN dbo.designations d2 ON d2.designation_id = od2.designation_id
             WHERE od2.officer_id = o.officer_id AND od2.is_current = 1 AND d2.scope_level = 'Province'
           ) THEN 'Province'
           WHEN EXISTS (
             SELECT 1 FROM dbo.officer_designations od2 JOIN dbo.designations d2 ON d2.designation_id = od2.designation_id
             WHERE od2.officer_id = o.officer_id AND od2.is_current = 1 AND d2.scope_level IN ('District', 'System')
           ) THEN 'District'
           WHEN EXISTS (
             SELECT 1 FROM dbo.officer_designations od2 JOIN dbo.designations d2 ON d2.designation_id = od2.designation_id
             WHERE od2.officer_id = o.officer_id AND od2.is_current = 1 AND d2.scope_level = 'Division'
           ) THEN 'Division'
           WHEN EXISTS (
             SELECT 1 FROM dbo.officer_designations od2 JOIN dbo.designations d2 ON d2.designation_id = od2.designation_id
             WHERE od2.officer_id = o.officer_id AND od2.is_current = 1 AND d2.scope_level = 'Sub-Division'
           ) THEN 'Sub-Division'
           ELSE 'Station'
         END AS visibility_scope
  FROM dbo.user_accounts u
  JOIN dbo.roles r            ON r.role_id = u.role_id
  JOIN dbo.officers o         ON o.officer_id = u.officer_id
  JOIN dbo.ranks rk           ON rk.rank_id = o.rank_id
  JOIN dbo.police_stations ps ON ps.station_id = o.station_id
  LEFT JOIN dbo.prosecutors prx ON prx.officer_id = o.officer_id AND prx.is_active = 1
  OUTER APPLY (
    SELECT TOP 1 od.designation_id, d.designation_name, d.short_code, od.sub_division_id, od.division_id, od.district_id, od.area_id
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = o.officer_id AND od.is_current = 1
    ORDER BY od.officer_designation_id
  ) prim
  LEFT JOIN dbo.sub_divisions sd    ON sd.sub_division_id = COALESCE(prim.sub_division_id, ps.sub_division_id)
  LEFT JOIN dbo.police_divisions dv ON dv.division_id = COALESCE(prx.division_id, prim.division_id, sd.division_id)
  LEFT JOIN dbo.districts dist      ON dist.district_id = COALESCE(prx.district_id, prim.district_id, sd.district_id)
  LEFT JOIN dbo.provinces pr        ON pr.province_id = dist.province_id
  LEFT JOIN dbo.areas ba            ON ba.area_id = prim.area_id
  WHERE u.username = @username
    AND u.is_active = 1;
END;
GO

-- Lazy password migration: upgrades a SHA256 account to a bcrypt hash computed in Node on successful login
CREATE OR ALTER PROCEDURE dbo.sp_upgrade_user_password
  @user_id       INT,
  @password_hash VARCHAR(255),
  @password_algo VARCHAR(10) = 'BCRYPT'
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @password_algo <> 'BCRYPT' OR @password_hash IS NULL OR LEN(@password_hash) < 50 OR @password_hash NOT LIKE '$2[aby]$%'
      THROW 50502, 'Upgraded password hash must be a valid bcrypt hash.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @user_id AND is_active = 1)
      THROW 50396, 'User account does not exist or is inactive.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.user_accounts
    SET password_hash = @password_hash,
        password_algo = 'BCRYPT'
    WHERE user_id = @user_id;

    EXEC dbo.sp_write_audit @user_id, 'UPGRADE_PASSWORD_ALGO', 'user_accounts', @user_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- Change password (self-service or Administrator reset): accepts a bcrypt hash computed in Node
CREATE OR ALTER PROCEDURE dbo.sp_change_user_password
  @target_user_id        INT,
  @password_hash         VARCHAR(255),
  @changed_by_officer_id INT,
  @password_algo         VARCHAR(10) = 'BCRYPT'
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF @password_algo <> 'BCRYPT' OR @password_hash IS NULL OR LEN(@password_hash) < 50 OR @password_hash NOT LIKE '$2[aby]$%'
      THROW 50502, 'Password hash must be a valid bcrypt hash.', 1;

    DECLARE @target_officer_id INT = (SELECT officer_id FROM dbo.user_accounts WHERE user_id = @target_user_id);
    IF @target_officer_id IS NULL
      THROW 50396, 'User account does not exist.', 1;

    IF @target_officer_id <> @changed_by_officer_id AND dbo.fn_officer_can(@changed_by_officer_id, 'admin.users') = 0
      THROW 50360, 'Permission denied: only the account owner or an Active Administrator can change this password.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.user_accounts
    SET password_hash = @password_hash,
        password_algo = 'BCRYPT'
    WHERE user_id = @target_user_id;

    DECLARE @actor_uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @changed_by_officer_id);
    EXEC dbo.sp_write_audit @actor_uid, 'CHANGE_PASSWORD', 'user_accounts', @target_user_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- Administrator: list user accounts (never returns password_hash)
CREATE OR ALTER PROCEDURE dbo.sp_admin_list_users
AS
BEGIN
  SET NOCOUNT ON;
  SELECT u.user_id, u.username, u.is_active, u.role_id, r.role_name,
         u.officer_id, o.full_name, o.badge_number, o.branch, o.duty_status,
         CASE WHEN o.branch = 'Prosecution' THEN COALESCE(prx.prosecutor_rank, 'Public Prosecutor') ELSE rk.rank_name END AS rank_name,
         CASE WHEN o.branch = 'Prosecution' THEN COALESCE(prx.prosecutor_rank, 'PP') ELSE rk.short_code END AS rank_code,
         CASE WHEN o.branch = 'Prosecution' THEN COALESCE(prx.office_name, 'Public Prosecution Dept') ELSE ps.station_name END AS station_name,
         CASE WHEN o.branch = 'Prosecution' THEN 'Punjab Criminal Prosecution Service' ELSE sd.sub_division_name END AS sub_division_name,
         (SELECT STRING_AGG(d.designation_name, ' + ') WITHIN GROUP (ORDER BY od.officer_designation_id)
          FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
          WHERE od.officer_id = o.officer_id AND od.is_current = 1) AS designation_name
  FROM dbo.user_accounts u
  JOIN dbo.roles r            ON r.role_id = u.role_id
  JOIN dbo.officers o         ON o.officer_id = u.officer_id
  JOIN dbo.ranks rk           ON rk.rank_id = o.rank_id
  JOIN dbo.police_stations ps ON ps.station_id = o.station_id
  LEFT JOIN dbo.prosecutors prx ON prx.officer_id = o.officer_id AND prx.is_active = 1
  LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
  ORDER BY u.user_id;
END;
GO

-- Administrator: create a user account for an existing officer (bcrypt hash computed in Node)
CREATE OR ALTER PROCEDURE dbo.sp_admin_create_user
  @officer_id    INT,
  @role_id       INT,
  @username      VARCHAR(50),
  @password_hash VARCHAR(255),
  @admin_by      INT,
  @password_algo VARCHAR(10) = 'BCRYPT',
  @user_id       INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @user_id = NULL;
  BEGIN TRY
    IF dbo.fn_officer_can(@admin_by, 'admin.users') = 0
      THROW 50360, 'Permission denied: only an Active Administrator with admin.users permission can create user accounts.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id)
      THROW 50391, 'Officer does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.roles WHERE role_id = @role_id)
      THROW 50392, 'Role does not exist.', 1;
    IF @username IS NULL OR LEN(LTRIM(RTRIM(@username))) < 3
      THROW 50393, 'Username must be at least 3 characters.', 1;
    IF @password_algo <> 'BCRYPT' OR @password_hash IS NULL OR LEN(@password_hash) < 50 OR @password_hash NOT LIKE '$2[aby]$%'
      THROW 50394, 'A valid bcrypt password hash is required (new passwords must be at least 8 characters and hashed with bcrypt).', 1;
    IF EXISTS (SELECT 1 FROM dbo.user_accounts WHERE username = LTRIM(RTRIM(@username)))
      THROW 50395, 'That username is already taken.', 1;

    BEGIN TRANSACTION;
    INSERT INTO dbo.user_accounts (officer_id, role_id, username, password_hash, password_algo, is_active)
    VALUES (@officer_id, @role_id, LTRIM(RTRIM(@username)), @password_hash, 'BCRYPT', 1);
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
    IF dbo.fn_officer_can(@admin_by, 'admin.users') = 0
      THROW 50360, 'Permission denied: only an Active Administrator with admin.users permission can manage user accounts.', 1;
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
    IF dbo.fn_officer_can(@admin_by, 'admin.stations') = 0
      THROW 50360, 'Permission denied: only an Active Administrator with admin.stations permission can create police stations.', 1;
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
