# Seed Row Counts (Fresh Rebuild — 43 Tables, Phase 10 Lahore District Dataset)

Taken right after a full rebuild (`sqlcmd -S localhost -E -C -b -I -i build_all.sql`), before running any tests.

| Table | Rows | Table | Rows |
| :--- | :---: | :--- | :---: |
| `districts` | 1 | `sub_divisions` | 4 |
| `police_stations` | 10 | `areas` | 19 |
| `locations` | 30 | `ranks` | 11 |
| `designations` | 9 | `officer_designations` | 55 (52 current + 3 history) |
| `officers` | 52 | `station_postings` | 33 (10 current SHOs) |
| `roles` | 9 | `user_accounts` | 28 |
| `crime_categories` | 10 | `legal_sections` | 15 |
| `incident_statuses` | 6 | `case_statuses` | 19 (14 Pakistani + 5 legacy) |
| `incidents` | 335 (320 across 12 months of 2026 + 15 base) | `incident_sections` | 320 |
| `cases` | 210 | `case_incidents` | 212 |
| `firs` | 210 | `fir_sections` | 210 |
| `case_assignments` | 185 | `investigation_updates` | 233 |
| `persons` | 20 | `incident_participants` | 17 |
| `case_participants` | 296 | `suspect_details` | 7 |
| `statements` | 10 | `summons` | 5 |
| `custody_records` | 3 | `custody_remands` | 1 |
| `bail_records` | 4 | `case_links` | 3 |
| `case_relationships` | 2 | `case_teams` | 3 |
| `final_reports` | 18 | `courts` | 3 |
| `court_hearings` | 3 | `evidence` | 12 |
| `evidence_transfers` | 18 | `officer_leaves` | 2 |
| `audit_logs` | 3 | | |
