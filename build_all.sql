-- Level 0 to 2 (A)
SOURCE sql/01_schema/01_roles.sql;
SOURCE sql/01_schema/02_police_stations.sql;
SOURCE sql/01_schema/03_crime_categories.sql;
SOURCE sql/01_schema/04_case_statuses.sql;
SOURCE sql/01_schema/05_incident_statuses.sql;
SOURCE sql/01_schema/06_officers.sql;
SOURCE sql/01_schema/07_areas.sql;
SOURCE sql/01_schema/08_locations.sql;
SOURCE sql/01_schema/09_user_accounts.sql;
SOURCE sql/01_schema/10_officer_leaves.sql;

-- B and C tables (their files, in create order)
-- SOURCE sql/01_schema/11_persons.sql;   (C)
-- SOURCE sql/01_schema/12_incidents.sql; (B)
-- ... remaining B and C files ...

-- Level 6 (A): last, because it points at user_accounts
SOURCE sql/01_schema/11_persons.sql;
SOURCE sql/01_schema/99_audit_logs.sql;

-- Seed data (A first, then B and C)
SOURCE sql/02_seed/01_seed_reference.sql;
SOURCE sql/02_seed/02_seed_organisation.sql;
SOURCE sql/02_seed/03_seed_access.sql;
-- SOURCE sql/02_seed/... B and C seed files ...