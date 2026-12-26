-- Run from the repo root:  sqlcmd -S .\SQLEXPRESS -E -C -b -i build_all.sql
-- Order matters: tables, then seed data, then logic. The seed files insert rows directly, so the
-- triggers must not exist yet while they run.
:r sql/00_create_database.sql
:r sql/01_schema/01_roles.sql
:r sql/01_schema/02_police_stations.sql
:r sql/01_schema/03_crime_categories.sql
:r sql/01_schema/04_case_statuses.sql
:r sql/01_schema/05_incident_statuses.sql
:r sql/01_schema/05b_ranks.sql
:r sql/01_schema/06_officers.sql
:r sql/01_schema/06b_station_postings.sql
:r sql/01_schema/07_areas.sql
:r sql/01_schema/08_locations.sql
:r sql/01_schema/09_user_accounts.sql
:r sql/01_schema/10_officer_leaves.sql
:r sql/01_schema/11_persons.sql
:r sql/01_schema/12_incidents.sql
:r sql/01_schema/13_cases.sql
:r sql/01_schema/14_case_incidents.sql
:r sql/01_schema/15_case_assignments.sql
:r sql/01_schema/16_case_relationships.sql
:r sql/01_schema/17_investigation_updates.sql
:r sql/01_schema/18_incident_participants.sql
:r sql/01_schema/19_case_participants.sql
:r sql/01_schema/20_evidence.sql
:r sql/01_schema/21_suspect_details.sql
:r sql/01_schema/22_statements.sql
:r sql/01_schema/23_evidence_transfers.sql
:r sql/01_schema/24_legal_sections.sql
:r sql/01_schema/25_firs.sql
:r sql/01_schema/26_fir_sections.sql
:r sql/01_schema/27_summons.sql
:r sql/01_schema/28_custody_records.sql
:r sql/01_schema/29_custody_remands.sql
:r sql/01_schema/30_final_reports.sql
:r sql/01_schema/31_courts.sql
:r sql/01_schema/32_pakistan_police_structure.sql
:r sql/01_schema/33_case_workflow_extensions.sql
:r sql/01_schema/34_bail_links_teams.sql
:r sql/01_schema/35_roles_permissions_matrix.sql
:r sql/01_schema/36_media_attachments.sql
:r sql/01_schema/37_fyp_dual_wing_divisions.sql
:r sql/01_schema/99_audit_logs.sql
-- Member B FYP Schema
:r sql/01_schema/38_citizen_etags.sql
:r sql/01_schema/39_investigation_transfers.sql
:r sql/01_schema/40_ai_section_keywords.sql
:r sql/01_schema/41_phase2_security.sql
:r sql/01_schema/42_phase3_schema.sql
-- Member C FYP Schema
:r sql/01_schema/43_pfsa_forensics.sql
:r sql/01_schema/44_warrants_po.sql
:r sql/01_schema/45_integrity_checks.sql
-- Requirements Audit Schema
:r sql/01_schema/46_audit_detail.sql
-- Final Pakistan Police & Criminal Justice Compliance Schema
:r sql/01_schema/47_pakistan_compliance_schema.sql
:r sql/01_schema/48_final_integrity_schema.sql

:r sql/02_seed/00_seed_ranks.sql
:r sql/02_seed/01_seed_reference.sql
:r sql/02_seed/02_seed_organisation.sql
:r sql/02_seed/10_seed_postings.sql
:r sql/02_seed/03_seed_access.sql
:r sql/02_seed/07_seed_persons.sql
:r sql/02_seed/04_seed_incidents.sql
:r sql/02_seed/05_seed_cases.sql
:r sql/02_seed/06_seed_case_work.sql
:r sql/02_seed/08_seed_participants.sql
:r sql/02_seed/09_seed_evidence.sql
:r sql/02_seed/11_seed_legal_sections.sql
:r sql/02_seed/12_seed_firs.sql
:r sql/02_seed/13_seed_summons.sql
:r sql/02_seed/14_seed_custody.sql
:r sql/02_seed/15_seed_final_reports.sql
:r sql/02_seed/16_seed_courts.sql
:r sql/02_seed/17_seed_pakistan_police.sql
:r sql/02_seed/18_seed_lahore_incidents.sql
:r sql/02_seed/19_seed_roles_permissions.sql
:r sql/02_seed/20_seed_fyp_dual_wing_lahore.sql
-- Member B FYP Seed
:r sql/02_seed/21_seed_fyp_b.sql
:r sql/02_seed/22_seed_phase1_wing_officers.sql
:r sql/02_seed/23_seed_phase3_settings_backfill.sql
-- Member C FYP Seed
:r sql/02_seed/24_seed_fyp_c.sql
-- Requirements Audit Seed Alignment
:r sql/02_seed/25_alignment_fixes.sql
-- Presentation & Evaluation Demo Seed
:r sql/02_seed/26_seed_presentation_demo.sql
-- Final Pakistan Police & Criminal Justice Compliance Seed
:r sql/02_seed/27_seed_pakistan_compliance.sql
:r sql/02_seed/28_seed_final_compliance.sql

:r sql/03_logic/functions_a.sql
:r sql/03_logic/functions_b.sql
:r sql/03_logic/functions_c.sql
:r sql/03_logic/functions_pakistan_b.sql
:r sql/03_logic/functions_permissions_b.sql
:r sql/03_logic/procedures_a.sql
:r sql/03_logic/procedures_b.sql
:r sql/03_logic/procedures_summons_b.sql
:r sql/03_logic/procedures_custody_b.sql
:r sql/03_logic/procedures_final_reports_b.sql
:r sql/03_logic/procedures_courts_b.sql
:r sql/03_logic/procedures_pakistan_b.sql
:r sql/03_logic/procedures_roles_b.sql
:r sql/03_logic/reports_b.sql
:r sql/03_logic/procedures_c.sql
:r sql/03_logic/procedures_a_leave.sql
:r sql/03_logic/triggers_a.sql
:r sql/03_logic/triggers_c.sql
:r sql/03_logic/triggers_b.sql
:r sql/03_logic/triggers_ranks.sql
:r sql/03_logic/triggers_firs.sql
:r sql/03_logic/triggers_summons.sql
:r sql/03_logic/triggers_custody.sql
:r sql/03_logic/triggers_final_reports.sql
:r sql/03_logic/triggers_audit_detail.sql
:r sql/03_logic/triggers_courts.sql
:r sql/03_logic/triggers_pakistan_b.sql
:r sql/03_logic/views_a.sql
:r sql/03_logic/views_c.sql
:r sql/03_logic/views_b.sql
:r sql/03_logic/views_fir_b.sql
:r sql/03_logic/views_summons_b.sql
:r sql/03_logic/views_custody_b.sql
:r sql/03_logic/views_final_reports_b.sql
:r sql/03_logic/views_courts_b.sql
:r sql/03_logic/views_pakistan_b.sql
:r sql/03_logic/views_fyp_hierarchy_b.sql
:r sql/03_logic/media_attachments_b.sql
:r sql/03_logic/procedures_app_b.sql
:r sql/03_logic/views_analytics_a.sql
:r sql/03_logic/triggers_a_after_merge.sql
-- Member B FYP Logic
:r sql/03_logic/views_fyp_b.sql
:r sql/03_logic/views_phase1_permissions.sql
:r sql/03_logic/views_phase2_security.sql
:r sql/03_logic/procedures_fyp_b.sql
:r sql/03_logic/triggers_fyp_b.sql
:r sql/03_logic/triggers_phase1_permissions.sql
:r sql/03_logic/triggers_phase3_schema.sql
-- Member C FYP Logic
:r sql/03_logic/views_fyp_c.sql
:r sql/03_logic/procedures_fyp_c.sql
:r sql/03_logic/triggers_fyp_c.sql
-- Final Pakistan Compliance Logic (Prosecution Workflow, Strict Pipelines, Audit Guards)
:r sql/03_logic/procedures_prosecution_b.sql
:r sql/03_logic/triggers_pakistan_compliance.sql

:r sql/04_queries/indexes_a.sql
:r sql/04_queries/indexes_c.sql

:r sql/05_security/users_a.sql
:r sql/05_security/grants_app_b.sql
:r sql/05_security/grants_cv_app.sql
:r sql/05_security/grants_cv_app_c.sql