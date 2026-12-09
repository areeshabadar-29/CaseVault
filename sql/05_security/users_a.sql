USE master;
GO
-- Logins (server level). Demo passwords only.
IF SUSER_ID('cv_admin') IS NULL        CREATE LOGIN cv_admin        WITH PASSWORD = 'Admin#2026',        CHECK_POLICY = OFF;
IF SUSER_ID('cv_commander') IS NULL    CREATE LOGIN cv_commander    WITH PASSWORD = 'Commander#2026',    CHECK_POLICY = OFF;
IF SUSER_ID('cv_investigator') IS NULL CREATE LOGIN cv_investigator WITH PASSWORD = 'Investigator#2026', CHECK_POLICY = OFF;
IF SUSER_ID('cv_custodian') IS NULL    CREATE LOGIN cv_custodian    WITH PASSWORD = 'Custodian#2026',    CHECK_POLICY = OFF;
IF SUSER_ID('cv_auditor') IS NULL      CREATE LOGIN cv_auditor      WITH PASSWORD = 'Auditor#2026',      CHECK_POLICY = OFF;
GO
USE casevault;
GO
CREATE USER cv_admin        FOR LOGIN cv_admin;
CREATE USER cv_commander    FOR LOGIN cv_commander;
CREATE USER cv_investigator FOR LOGIN cv_investigator;
CREATE USER cv_custodian    FOR LOGIN cv_custodian;
CREATE USER cv_auditor      FOR LOGIN cv_auditor;
GO
CREATE ROLE r_admin;        CREATE ROLE r_commander;  CREATE ROLE r_investigator;
CREATE ROLE r_custodian;    CREATE ROLE r_auditor;
ALTER ROLE r_admin        ADD MEMBER cv_admin;
ALTER ROLE r_commander    ADD MEMBER cv_commander;
ALTER ROLE r_investigator ADD MEMBER cv_investigator;
ALTER ROLE r_custodian    ADD MEMBER cv_custodian;
ALTER ROLE r_auditor      ADD MEMBER cv_auditor;
GO

-- Admin: manages users and reference data. No access to cases, persons or evidence. No DELETE anywhere.
GRANT SELECT, INSERT, UPDATE ON user_accounts    TO r_admin;
GRANT SELECT, INSERT, UPDATE ON officers         TO r_admin;
GRANT SELECT, INSERT, UPDATE ON roles            TO r_admin;
GRANT SELECT, INSERT, UPDATE ON police_stations  TO r_admin;
GRANT SELECT, INSERT, UPDATE ON areas            TO r_admin;
GRANT SELECT, INSERT, UPDATE ON locations        TO r_admin;
GRANT SELECT, INSERT, UPDATE ON crime_categories TO r_admin;

-- Station Commander (supervisor): reads workload and cover lists; changes data only through procedures.
-- Procedures and views owned by dbo run with their owner's rights (ownership chaining),
-- so EXECUTE or SELECT on them is enough and no table permissions are needed.
GRANT SELECT  ON dbo.v_cases_needing_cover TO r_commander;
GRANT SELECT  ON dbo.v_officer_workload    TO r_commander;
GRANT EXECUTE ON dbo.sp_start_leave_cover  TO r_commander;
GRANT EXECUTE ON dbo.sp_end_leave          TO r_commander;
GRANT EXECUTE ON dbo.sp_review_incident    TO r_commander;   -- B
GRANT EXECUTE ON dbo.sp_mark_duplicate     TO r_commander;   -- B
GRANT EXECUTE ON dbo.sp_assign_officer     TO r_commander;   -- B
GRANT EXECUTE ON dbo.sp_change_case_status TO r_commander;   -- B
GRANT EXECUTE ON dbo.sp_link_related_cases TO r_commander;   -- B
-- Station Commander: add C's transfer procedure (a supervisor authorizes a transfer when the holder is on leave)
-- Station Commander (supervisor): reads lists and reports, changes data only through procedures
GRANT SELECT ON dbo.v_cases_needing_cover          TO r_commander;
GRANT SELECT ON dbo.v_officer_workload             TO r_commander;
GRANT SELECT ON dbo.v_open_cases_by_station        TO r_commander;
GRANT SELECT ON dbo.v_case_timeline                TO r_commander;
GRANT SELECT ON dbo.v_unassigned_cases             TO r_commander;
GRANT SELECT ON dbo.v_similar_incident_candidates  TO r_commander;
GRANT SELECT ON dbo.v_evidence_custody_chain       TO r_commander;
GRANT SELECT ON dbo.v_persons_in_multiple_cases    TO r_commander;
GRANT EXECUTE ON dbo.sp_start_leave_cover               TO r_commander;
GRANT EXECUTE ON dbo.sp_end_leave                       TO r_commander;
GRANT EXECUTE ON dbo.sp_review_incident                 TO r_commander;
GRANT EXECUTE ON dbo.sp_mark_duplicate                  TO r_commander;
GRANT EXECUTE ON dbo.sp_assign_officer                  TO r_commander;
GRANT EXECUTE ON dbo.sp_change_case_status              TO r_commander;
GRANT EXECUTE ON dbo.sp_link_related_cases              TO r_commander;
GRANT EXECUTE ON dbo.sp_transfer_evidence               TO r_commander;
GRANT EXECUTE ON dbo.sp_report_cases_by_status          TO r_commander;
GRANT EXECUTE ON dbo.sp_report_cases_by_status_period   TO r_commander;
GRANT SELECT  ON dbo.v_evidence_custody_chain           TO r_commander;
GRANT SELECT ON dbo.v_analytics_cases_by_status          TO r_commander;
GRANT SELECT ON dbo.v_analytics_cases_per_month          TO r_commander;
GRANT SELECT ON dbo.v_analytics_incidents_by_category    TO r_commander;
GRANT SELECT ON dbo.v_analytics_evidence_by_disposition  TO r_commander;
GRANT SELECT ON dbo.v_analytics_cases_by_station         TO r_commander;
GRANT SELECT ON dbo.v_analytics_kpis                     TO r_commander;

-- Investigating Officer: reads their cases, collects evidence, records statements
GRANT SELECT  ON cases                     TO r_investigator;
GRANT SELECT  ON case_assignments          TO r_investigator;
GRANT SELECT  ON investigation_updates     TO r_investigator;
GRANT SELECT  ON dbo.v_case_timeline       TO r_investigator;
GRANT EXECUTE ON dbo.sp_record_statement   TO r_investigator;
GRANT EXECUTE ON dbo.sp_add_evidence       TO r_investigator;

-- Evidence Custodian: sees evidence and its chain, hands it over, sets its disposition
GRANT SELECT  ON evidence                          TO r_custodian;
GRANT EXECUTE ON dbo.sp_move_held_evidence              TO r_custodian;
GRANT SELECT  ON dbo.v_evidence_custody_chain      TO r_custodian;
GRANT EXECUTE ON dbo.sp_transfer_evidence          TO r_custodian;
GRANT EXECUTE ON dbo.sp_set_evidence_disposition   TO r_custodian;

-- Station Commander (the SHO): the full case workflow
GRANT EXECUTE ON dbo.sp_add_fir_section             TO r_commander;
GRANT EXECUTE ON dbo.sp_issue_summons               TO r_commander;
GRANT EXECUTE ON dbo.sp_record_summons_outcome      TO r_commander;
GRANT EXECUTE ON dbo.sp_start_custody               TO r_commander;
GRANT EXECUTE ON dbo.sp_grant_remand                TO r_commander;
GRANT EXECUTE ON dbo.sp_end_custody                 TO r_commander;
GRANT EXECUTE ON dbo.sp_prepare_final_report        TO r_commander;
GRANT EXECUTE ON dbo.sp_check_final_report          TO r_commander;
GRANT EXECUTE ON dbo.sp_record_magistrate_decision  TO r_commander;
GRANT EXECUTE ON dbo.sp_schedule_hearing            TO r_commander;
GRANT EXECUTE ON dbo.sp_record_hearing_outcome      TO r_commander;
GRANT SELECT  ON dbo.v_fir_register                 TO r_commander;
GRANT SELECT  ON dbo.v_daily_register               TO r_commander;
GRANT SELECT  ON dbo.v_summons_count                TO r_commander;
GRANT SELECT  ON dbo.v_custody_status               TO r_commander;
GRANT SELECT  ON dbo.v_final_reports               TO r_commander;
GRANT SELECT  ON dbo.v_court_calendar               TO r_commander;

-- Investigating Officer: summons, suspect custody start, draft the final report
GRANT EXECUTE ON dbo.sp_add_fir_section             TO r_investigator;
GRANT EXECUTE ON dbo.sp_issue_summons               TO r_investigator;
GRANT EXECUTE ON dbo.sp_record_summons_outcome      TO r_investigator;
GRANT EXECUTE ON dbo.sp_start_custody               TO r_investigator;
GRANT EXECUTE ON dbo.sp_prepare_final_report        TO r_investigator;
GRANT SELECT  ON dbo.v_summons_count                TO r_investigator;
GRANT SELECT  ON dbo.v_custody_status               TO r_investigator;
-- Auditor: read-only, through one view that hides password hashes and case details
GRANT SELECT ON dbo.v_auditor_activity TO r_auditor;
GO