-- grants_app_b.sql  (Phase 9)
-- The web app connects as cv_commander. It reads the tables and views and runs the procedures.
-- Passwords stay private: user_accounts cannot be read directly (login goes through sp_app_login).
GRANT EXECUTE ON SCHEMA::dbo TO r_commander;
GRANT SELECT  ON SCHEMA::dbo TO r_commander;
DENY  SELECT  ON dbo.user_accounts TO r_commander;
GO
