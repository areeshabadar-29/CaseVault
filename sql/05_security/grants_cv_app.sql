-- grants_cv_app.sql (Phase 2 — Item 8 Least-Privilege Application Login & Role)
-- Creates login cv_app, database user cv_app, and role r_app with explicit least-privilege grants
-- audited from report_app/api.js, report_app/routes_fyp_b.js, and report_app/reports/*.js:
--   * ZERO direct INSERT / UPDATE / DELETE on any table (all writes go through dbo stored procedures)
--   * Explicit DENY SELECT/INSERT/UPDATE/DELETE on user_accounts, complaint_etags, and audit_logs
--   * No hard-coded password in committed files: initial login creation uses a random one-time password;
--     set your local/production password with:
--       ALTER LOGIN cv_app WITH PASSWORD = '<your-strong-password>';
--     and configure DB_USER=cv_app + DB_PASSWORD in report_app/.env.
SET QUOTED_IDENTIFIER ON;
GO

USE master;
GO
IF SUSER_ID('cv_app') IS NULL
BEGIN
  DECLARE @init_pw NVARCHAR(128) = N'CHANGE_ME_' + CONVERT(NVARCHAR(36), NEWID()) + N'!Aa1';
  DECLARE @sql NVARCHAR(400) = N'CREATE LOGIN cv_app WITH PASSWORD = ' + QUOTENAME(@init_pw, '''') + N', CHECK_POLICY = ON;';
  EXEC (@sql);
END;
GO

USE casevault;
GO
IF DATABASE_PRINCIPAL_ID('cv_app') IS NULL CREATE USER cv_app FOR LOGIN cv_app;
IF DATABASE_PRINCIPAL_ID('r_app')  IS NULL CREATE ROLE r_app;
IF IS_ROLEMEMBER('r_app', 'cv_app') <> 1   ALTER ROLE r_app ADD MEMBER cv_app;
GO

-- =====================================================================
-- 1. EXPLICIT EXECUTE ON AUDITED STORED PROCEDURES (55) + FUNCTION (1)
-- =====================================================================
GRANT EXECUTE ON dbo.fn_officer_can                       TO r_app;
GRANT EXECUTE ON dbo.fn_get_setting_int                   TO r_app;
GRANT EXECUTE ON dbo.fn_add_working_days                  TO r_app;

GRANT EXECUTE ON dbo.sp_add_case_diary_update             TO r_app;
GRANT EXECUTE ON dbo.sp_add_evidence                      TO r_app;
GRANT EXECUTE ON dbo.sp_add_media_attachment              TO r_app;
GRANT EXECUTE ON dbo.sp_admin_create_station              TO r_app;
GRANT EXECUTE ON dbo.sp_admin_create_user                 TO r_app;
GRANT EXECUTE ON dbo.sp_admin_list_users                  TO r_app;
GRANT EXECUTE ON dbo.sp_admin_toggle_user                 TO r_app;
GRANT EXECUTE ON dbo.sp_app_login                         TO r_app;
GRANT EXECUTE ON dbo.sp_approve_final_report              TO r_app;
GRANT EXECUTE ON dbo.sp_assign_officer                    TO r_app;
GRANT EXECUTE ON dbo.sp_assign_officer_designation        TO r_app;
GRANT EXECUTE ON dbo.sp_change_case_status                TO r_app;
GRANT EXECUTE ON dbo.sp_change_user_password              TO r_app;
GRANT EXECUTE ON dbo.sp_check_final_report                TO r_app;
GRANT EXECUTE ON dbo.sp_create_case_team_member           TO r_app;
GRANT EXECUTE ON dbo.sp_decide_investigation_transfer     TO r_app;
GRANT EXECUTE ON dbo.sp_end_custody                       TO r_app;
GRANT EXECUTE ON dbo.sp_end_leave                         TO r_app;
GRANT EXECUTE ON dbo.sp_end_officer_designation           TO r_app;
GRANT EXECUTE ON dbo.sp_file_report_in_court              TO r_app;
GRANT EXECUTE ON dbo.sp_forward_final_report              TO r_app;
GRANT EXECUTE ON dbo.sp_forward_urgent_incident           TO r_app;
GRANT EXECUTE ON dbo.sp_grant_remand                      TO r_app;
GRANT EXECUTE ON dbo.sp_identify_suspect                  TO r_app;
GRANT EXECUTE ON dbo.sp_issue_complaint_etag              TO r_app;
GRANT EXECUTE ON dbo.sp_issue_summons                     TO r_app;
GRANT EXECUTE ON dbo.sp_link_cases_coordination           TO r_app;
GRANT EXECUTE ON dbo.sp_officer_permissions               TO r_app;
GRANT EXECUTE ON dbo.sp_prepare_final_report              TO r_app;
GRANT EXECUTE ON dbo.sp_prosecutor_review_report          TO r_app;
GRANT EXECUTE ON dbo.sp_reassign_prosecutor               TO r_app;
GRANT EXECUTE ON dbo.sp_record_bail_application           TO r_app;
GRANT EXECUTE ON dbo.sp_record_bail_decision              TO r_app;
GRANT EXECUTE ON dbo.sp_record_beat_report                TO r_app;
GRANT EXECUTE ON dbo.sp_record_board_recommendation       TO r_app;
GRANT EXECUTE ON dbo.sp_record_complaint                  TO r_app;
GRANT EXECUTE ON dbo.sp_record_custody_production         TO r_app;
GRANT EXECUTE ON dbo.sp_record_daily_register_entry       TO r_app;
GRANT EXECUTE ON dbo.sp_record_duty_handover              TO r_app;
GRANT EXECUTE ON dbo.sp_record_fir_in_register            TO r_app;
GRANT EXECUTE ON dbo.sp_record_hearing_outcome            TO r_app;
GRANT EXECUTE ON dbo.sp_record_judicial_disposition       TO r_app;
GRANT EXECUTE ON dbo.sp_record_magistrate_decision        TO r_app;
GRANT EXECUTE ON dbo.sp_record_property                   TO r_app;
GRANT EXECUTE ON dbo.sp_record_statement                  TO r_app;
GRANT EXECUTE ON dbo.sp_record_summons_outcome            TO r_app;
GRANT EXECUTE ON dbo.sp_report_cases_by_status            TO r_app;
GRANT EXECUTE ON dbo.sp_report_cases_by_status_period     TO r_app;
GRANT EXECUTE ON dbo.sp_report_incident                   TO r_app;
GRANT EXECUTE ON dbo.sp_report_incidents_summary          TO r_app;
GRANT EXECUTE ON dbo.sp_report_incidents_summary_period   TO r_app;
GRANT EXECUTE ON dbo.sp_request_investigation_transfer    TO r_app;
GRANT EXECUTE ON dbo.sp_resubmit_to_prosecution           TO r_app;
GRANT EXECUTE ON dbo.sp_review_incident                   TO r_app;
GRANT EXECUTE ON dbo.sp_schedule_hearing                  TO r_app;
GRANT EXECUTE ON dbo.sp_set_evidence_disposition          TO r_app;
GRANT EXECUTE ON dbo.sp_start_custody                     TO r_app;
GRANT EXECUTE ON dbo.sp_start_leave_cover                 TO r_app;
GRANT EXECUTE ON dbo.sp_submit_to_prosecution             TO r_app;
GRANT EXECUTE ON dbo.sp_track_citizen_etag                TO r_app;
GRANT EXECUTE ON dbo.sp_transfer_evidence                 TO r_app;
GRANT EXECUTE ON dbo.sp_upgrade_user_password             TO r_app;
GO

-- =====================================================================
-- 2. EXPLICIT SELECT ON AUDITED VIEWS (24)
-- =====================================================================
GRANT SELECT ON dbo.v_auditor_activity            TO r_app;
GRANT SELECT ON dbo.v_bail_register               TO r_app;
GRANT SELECT ON dbo.v_case_overview               TO r_app;
GRANT SELECT ON dbo.v_case_summary                TO r_app;
GRANT SELECT ON dbo.v_case_teams                  TO r_app;
GRANT SELECT ON dbo.v_challan_sla_scorecard       TO r_app;
GRANT SELECT ON dbo.v_citizen_case_tracker        TO r_app;
GRANT SELECT ON dbo.v_court_calendar              TO r_app;
GRANT SELECT ON dbo.v_custody_status              TO r_app;
GRANT SELECT ON dbo.v_daily_register              TO r_app;
GRANT SELECT ON dbo.v_evidence_custody_chain      TO r_app;
GRANT SELECT ON dbo.v_final_reports               TO r_app;
GRANT SELECT ON dbo.v_fir_register                TO r_app;
GRANT SELECT ON dbo.v_incident_etags              TO r_app;
GRANT SELECT ON dbo.v_investigation_transfers     TO r_app;
GRANT SELECT ON dbo.v_lahore_command_hierarchy    TO r_app;
GRANT SELECT ON dbo.v_media_attachments           TO r_app;
GRANT SELECT ON dbo.v_officer_directory           TO r_app;
GRANT SELECT ON dbo.v_officer_workload            TO r_app;
GRANT SELECT ON dbo.v_prosecution_queue           TO r_app;
GRANT SELECT ON dbo.v_statements_s161             TO r_app;
GRANT SELECT ON dbo.v_station_map_markers         TO r_app;
GRANT SELECT ON dbo.v_summons_count               TO r_app;
GRANT SELECT ON dbo.v_system_flags                TO r_app;
GRANT SELECT ON dbo.v_wing_comparison             TO r_app;
GO

-- =====================================================================
-- 3. EXPLICIT READ-ONLY SELECT ON AUDITED TABLES (43) — ZERO WRITE GRANTS
--    (Audited from report_app/api.js and report_app/routes_fyp_b.js)
-- =====================================================================
-- Reference, hierarchy, and RBAC lookup tables (17)
GRANT SELECT ON dbo.areas                     TO r_app;
GRANT SELECT ON dbo.case_statuses             TO r_app;
GRANT SELECT ON dbo.courts                    TO r_app;
GRANT SELECT ON dbo.crime_categories          TO r_app;
GRANT SELECT ON dbo.designation_permissions   TO r_app;
GRANT SELECT ON dbo.designations              TO r_app;
GRANT SELECT ON dbo.districts                 TO r_app;
GRANT SELECT ON dbo.incident_statuses         TO r_app;
GRANT SELECT ON dbo.legal_section_keywords    TO r_app;
GRANT SELECT ON dbo.legal_sections            TO r_app;
GRANT SELECT ON dbo.permissions               TO r_app;
GRANT SELECT ON dbo.police_divisions          TO r_app;
GRANT SELECT ON dbo.police_posts              TO r_app;
GRANT SELECT ON dbo.police_stations           TO r_app;
GRANT SELECT ON dbo.prosecutors               TO r_app;
GRANT SELECT ON dbo.provinces                 TO r_app;
GRANT SELECT ON dbo.public_holidays           TO r_app;
GRANT SELECT ON dbo.ranks                     TO r_app;
GRANT SELECT ON dbo.roles                     TO r_app;
GRANT SELECT ON dbo.sub_divisions             TO r_app;
GRANT SELECT ON dbo.system_settings           TO r_app;
GRANT SELECT ON dbo.transfer_standing_boards  TO r_app;

-- Operational read-only tables joined by API endpoints (26)
GRANT SELECT ON dbo.beat_reports              TO r_app;
GRANT SELECT ON dbo.case_assignments          TO r_app;
GRANT SELECT ON dbo.case_incidents            TO r_app;
GRANT SELECT ON dbo.case_links                TO r_app;
GRANT SELECT ON dbo.case_participants         TO r_app;
GRANT SELECT ON dbo.case_property_records     TO r_app;
GRANT SELECT ON dbo.cases                     TO r_app;
GRANT SELECT ON dbo.court_hearings            TO r_app;
GRANT SELECT ON dbo.custody_records           TO r_app;
GRANT SELECT ON dbo.custody_remands           TO r_app;
GRANT SELECT ON dbo.duty_handover_notes       TO r_app;
GRANT SELECT ON dbo.evidence                  TO r_app;
GRANT SELECT ON dbo.final_reports             TO r_app;
GRANT SELECT ON dbo.fir_sections              TO r_app;
GRANT SELECT ON dbo.firs                      TO r_app;
GRANT SELECT ON dbo.incident_sections         TO r_app;
GRANT SELECT ON dbo.incidents                 TO r_app;
GRANT SELECT ON dbo.investigation_updates     TO r_app;
GRANT SELECT ON dbo.judicial_dispositions     TO r_app;
GRANT SELECT ON dbo.locations                 TO r_app;
GRANT SELECT ON dbo.media_attachments         TO r_app;
GRANT SELECT ON dbo.officer_designations      TO r_app;
GRANT SELECT ON dbo.officer_leaves            TO r_app;
GRANT SELECT ON dbo.officers                  TO r_app;
GRANT SELECT ON dbo.persons                   TO r_app;
GRANT SELECT ON dbo.prosecution_reassignments TO r_app;
GRANT SELECT ON dbo.prosecution_reviews       TO r_app;
GRANT SELECT ON dbo.statements                TO r_app;
GRANT SELECT ON dbo.summons                   TO r_app;
GRANT SELECT ON dbo.suspect_details           TO r_app;
GO

-- =====================================================================
-- 4. EXPLICIT DENY ON SENSITIVE TABLES (secrets, hashes, immutable audit)
-- =====================================================================
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.user_accounts   TO r_app;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.complaint_etags TO r_app;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.audit_logs      TO r_app;
GO
