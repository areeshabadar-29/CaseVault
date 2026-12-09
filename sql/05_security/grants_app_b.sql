-- grants_app_b.sql  (Phase 9 & Phase 10)
-- The web app connects as cv_commander. It reads tables/views and runs stored procedures.
-- Passwords stay private: user_accounts cannot be read directly (login & admin listing go through procedures).
GRANT EXECUTE ON SCHEMA::dbo TO r_commander;
GRANT SELECT  ON SCHEMA::dbo TO r_commander;
DENY  SELECT  ON dbo.user_accounts TO r_commander;

-- Phase 10 additional grants for Admin & Investigator DB roles
GRANT SELECT, INSERT, UPDATE ON dbo.districts            TO r_admin;
GRANT SELECT, INSERT, UPDATE ON dbo.sub_divisions        TO r_admin;
GRANT SELECT, INSERT, UPDATE ON dbo.ranks                TO r_admin;
GRANT SELECT, INSERT, UPDATE ON dbo.designations         TO r_admin;
GRANT SELECT, INSERT, UPDATE ON dbo.officer_designations TO r_admin;
GRANT EXECUTE ON dbo.sp_assign_officer_designation       TO r_admin;
GRANT EXECUTE ON dbo.sp_end_officer_designation          TO r_admin;
GRANT SELECT, INSERT, UPDATE ON dbo.permissions          TO r_admin;
GRANT SELECT, INSERT, UPDATE ON dbo.designation_permissions TO r_admin;
GRANT EXECUTE ON dbo.fn_officer_can                      TO r_admin;
GRANT EXECUTE ON dbo.fn_officer_can                      TO r_investigator;
GRANT EXECUTE ON dbo.fn_officer_can_in_station           TO r_investigator;
GRANT EXECUTE ON dbo.sp_add_case_diary_update            TO r_investigator;
GRANT EXECUTE ON dbo.sp_identify_suspect                 TO r_investigator;

GRANT EXECUTE ON dbo.sp_record_bail_application          TO r_investigator;
GRANT EXECUTE ON dbo.sp_record_bail_decision             TO r_investigator;
GRANT EXECUTE ON dbo.sp_link_cases_coordination          TO r_investigator;
GRANT SELECT  ON dbo.v_case_overview                     TO r_investigator;
GRANT SELECT  ON dbo.v_bail_register                     TO r_investigator;
GRANT SELECT  ON dbo.v_statements_s161                   TO r_investigator;
GRANT SELECT  ON dbo.v_system_flags                      TO r_investigator;
GO
