# Seed Row Counts (Fresh Rebuild — 48 Tables, Phase 11 Lahore District & RBAC Dataset)

Taken right after a full rebuild (`sqlcmd -S localhost -E -C -b -I -i build_all.sql`), before running any tests.

| Table | Rows | Table | Rows |
| :--- | :---: | :--- | :---: |
| `districts` | 1 | `sub_divisions` | 4 |
| `police_stations` | 10 | `areas` | 19 |
| `locations` | 30 | `ranks` | 11 |
| `designations` | 14 | `officer_designations` | 67 (incl. dual-position HC + history) |
| `permissions` | 57 | `designation_permissions` | 94 |
| `officers` | 56 | `station_postings` | 34 (10 current SHOs) |
| `roles` | 9 | `user_accounts` | 34 |
| `crime_categories` | 10 | `legal_sections` | 15 |
| `incident_statuses` | 6 | `case_statuses` | 19 (14 Pakistani + 5 legacy) |
| `incidents` | 339 (320 Lahore 2026 + 15 base + 4 today Gulberg) | `incident_sections` | 320 |
| `cases` | 210 | `case_incidents` | 212 |
| `firs` | 210 | `fir_sections` | 210 |
| `case_assignments` | 185 | `investigation_updates` | 233 |
| `persons` | 20 | `incident_participants` | 17 |
| `case_participants` | 296 | `suspect_details` | 7 |
| `statements` | 10 | `summons` | 5 |
| `custody_records` | 3 | `custody_remands` | 1 |
| `bail_records` | 4 | `case_links` | 3 |
| `case_relationships` | 2 | `case_teams` | 3 |
| `final_reports` | 21 | `courts` | 3 |
| `court_hearings` | 3 | `evidence` | 12 |
| `evidence_transfers` | 18 | `officer_leaves` | 2 |
| `beat_reports` | 6 | `case_property_records` | 8 |
| `duty_handover_notes` | 4 | `audit_logs` | 3 |
