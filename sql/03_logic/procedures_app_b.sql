-- procedures_app_b.sql  (Phase 9)
-- Login for the web app. The password hash never leaves the database: this returns the user's details or nothing.
CREATE OR ALTER PROCEDURE dbo.sp_app_login
  @username VARCHAR(50),
  @password VARCHAR(100)
AS
BEGIN
  SET NOCOUNT ON;
  SELECT u.user_id, u.officer_id, u.role_id, r.role_name, o.full_name, rk.rank_name,
         o.station_id, ps.station_name, o.badge_number
  FROM user_accounts u
  JOIN roles r            ON r.role_id = u.role_id
  JOIN officers o         ON o.officer_id = u.officer_id
  JOIN ranks rk           ON rk.rank_id = o.rank_id
  JOIN police_stations ps ON ps.station_id = o.station_id
  WHERE u.username = @username
    AND u.is_active = 1
    AND u.password_hash = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @password), 2);
END;
GO
