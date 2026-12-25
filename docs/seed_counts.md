# Seed Row Counts (Fresh Rebuild — 63 Tables, Final Pakistan Compliance Dataset)

Measured immediately after a clean build of all 137 SQL files in `build_all.sql` into a fresh SQL Server database (`casevault_test`), before running any mutating test suite.

**Schema Object Totals:** `63` user tables · `42` views · `74` stored procedures · `19` user-defined functions · `60` triggers · `181` foreign keys · `126` CHECK constraints · `138` indexes.

| Table | Rows | Table | Rows |
| :--- | :---: | :--- | :---: |
| `provinces` | 1 | `districts` | 1 (Lahore, `total_stations_in_district = 84`) |
| `police_divisions` | 6 | `sub_divisions` | 10 (official Lahore SDPO circles) |
| `police_stations` | 11 (representative of ~84) | `police_posts` | 5 (Chaukis) |
| `areas` | 20 | `locations` | 30 (geocoded Lahore coordinates) |
| `ranks` | 12 (BPS-7..22, distinct ASP & DSP) | `designations` | 20 (incl. `PROSECUTOR`) |
| `permissions` | 66 | `designation_permissions` | 171 |
| `officers` | 79 (synthetic accounts) | `officer_designations` | 97 (incl. dual posts, addl charges & history) |
| `station_postings` | 35 (11 current SHOs) | `officer_leaves` | 2 |
| `roles` | 10 | `user_accounts` | 55 |
| `prosecutors` | 2 (ADPP & DDPP Lahore) | `prosecution_reviews` | 20 |
| `transfer_standing_boards` | 3 (District, Regional/Capital, Provincial) | `investigation_transfers` | 6 |
| `crime_categories` | 10 | `legal_sections` | 21 (CrPC Second Schedule verified) |
| `legal_section_keywords` | 159 (English & Roman-Urdu) | `incident_statuses` | 6 |
| `case_statuses` | 27 (Police + Prosecution + Judicial) | `system_settings` | 1 (`challan_days = 14`) |
| `persons` | 20 | `incidents` | 339 |
| `incident_participants` | 17 | `incident_sections` | 320 |
| `complaint_etags` | 339 (100% incident coverage) | `cases` | 210 |
| `case_incidents` | 212 | `firs` | 210 |
| `fir_sections` | 210 | `case_assignments` | 185 |
| `investigation_updates` | 233 | `case_participants` | 296 |
| `suspect_details` | 7 | `statements` | 12 (CrPC s.161 & Magistrate s.164) |
| `summons` | 5 | `custody_records` | 3 |
| `custody_remands` | 1 | `bail_records` | 4 |
| `case_links` | 3 | `case_relationships` | 2 |
| `case_teams` | 4 | `final_reports` | 26 |
| `courts` | 3 | `court_hearings` | 7 |
| `evidence` | 12 | `evidence_transfers` | 18 |
| `pfsa_lab_requests` | 8 | `arrest_warrants` | 6 |
| `proclaimed_offenders` | 4 | `media_attachments` | 6 |
| `attachment_integrity_logs` | 4 | `beat_reports` | 9 |
| `case_property_records` | 8 | `duty_handover_notes` | 5 |
| `audit_logs` | 11 | | |
