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
:r sql/01_schema/99_audit_logs.sql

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

:r sql/03_logic/functions_a.sql
:r sql/03_logic/functions_b.sql
:r sql/03_logic/functions_c.sql
:r sql/03_logic/procedures_a.sql
:r sql/03_logic/procedures_b.sql
:r sql/03_logic/procedures_summons_b.sql
:r sql/03_logic/reports_b.sql
:r sql/03_logic/procedures_c.sql
:r sql/03_logic/procedures_a_leave.sql
:r sql/03_logic/triggers_a.sql
:r sql/03_logic/triggers_c.sql
:r sql/03_logic/triggers_b.sql
:r sql/03_logic/triggers_ranks.sql
:r sql/03_logic/triggers_firs.sql
:r sql/03_logic/triggers_summons.sql
:r sql/03_logic/views_a.sql
:r sql/03_logic/views_c.sql
:r sql/03_logic/views_b.sql
:r sql/03_logic/views_fir_b.sql
:r sql/03_logic/views_summons_b.sql
:r sql/03_logic/views_analytics_a.sql
:r sql/03_logic/triggers_a_after_merge.sql

:r sql/04_queries/indexes_a.sql
:r sql/04_queries/indexes_c.sql

:r sql/05_security/users_a.sql