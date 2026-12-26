# Seed Row Counts (Fresh Rebuild — 66 Tables, Final Compliance & Integrity Dataset)

Measured immediately after a clean build of all **139 SQL files** in `build_all.sql` into an isolated disposable SQL Server Express database (`casevault_test_final` on `.\SQLEXPRESS`), prior to running any mutating test suite.

**Verified Live Schema Object Totals (`sys.*` queries on `casevault_test_final`):**
- **66** user tables (`66` primary keys)
- **42** views
- **75** stored procedures
- **20** user-defined functions
- **64** triggers (`0` disabled)
- **190** foreign keys
- **136** CHECK constraints
- **33** UNIQUE constraints
- **144** total indexes (`66` clustered PKs + `78` non-clustered/filtered indexes)

| Table | Rows | Table | Rows |
| :--- | :---: | :--- | :---: |
| `provinces` | 1 | `districts` | 1 (Lahore, `total_stations_in_district = 84`) |
| `police_divisions` | 6 | `sub_divisions` | 10 (official Lahore SDPO circles, incl. Barki Circle) |
| `police_stations` | 11 (representative of ~84) | `police_posts` | 6 (Chaukis, incl. Walton/Nadirabad under South Cantt) |
| `areas` | 20 | `locations` | 30 (geocoded Lahore coordinates) |
| `ranks` | 12 (BPS-7..22, distinct ASP & DSP) | `designations` | 20 (incl. independent `PROSECUTOR`) |
| `permissions` | 67 (incl. `prosecution.reassign`) | `designation_permissions` | 172 |
| `officers` | 80 (synthetic accounts; 77 police + 3 Prosecution Service identity rows) | `officer_designations` | 98 (incl. dual posts, addl charges & history) |
| `station_postings` | 35 (11 current SHOs) | `officer_leaves` | 2 |
| `roles` | 10 | `user_accounts` | 56 |
| `prosecutors` | 3 (ADPP Model Town, DDPP Lahore District, ADPP Cantt) | `prosecution_reviews` | 20 |
| `prosecution_reassignments` | 0 (append-only on senior reassignment) | `judicial_dispositions` | 0 (append-only on certified court orders) |
| `transfer_standing_boards` | 3 (District, Regional/Capital, Provincial) | `investigation_transfers` | 6 |
| `public_holidays` | 12 (2026–2027 Punjab/Pakistan holidays for Art. 18A working days) | `crime_categories` | 10 |
| `legal_sections` | 21 (CrPC Second Schedule verified) | `legal_section_keywords` | 159 (English & Roman-Urdu) |
| `incident_statuses` | 6 | `case_statuses` | 27 (Police + Prosecution + Judicial) |
| `system_settings` | 1 (`challan_days = 14`) | `persons` | 20 |
| `incidents` | 339 | `incident_participants` | 17 |
| `incident_sections` | 320 | `complaint_etags` | 339 (100% incident coverage) |
| `cases` | 210 | `case_incidents` | 212 |
| `firs` | 210 | `fir_sections` | 210 |
| `case_assignments` | 185 | `investigation_updates` | 233 |
| `case_participants` | 296 | `suspect_details` | 7 |
| `statements` | 12 (CrPC s.161 & Magistrate s.164) | `summons` | 5 |
| `custody_records` | 3 | `custody_remands` | 1 |
| `bail_records` | 4 | `case_links` | 3 |
| `case_relationships` | 2 | `case_teams` | 4 |
| `final_reports` | 26 | `courts` | 3 |
| `court_hearings` | 7 | `evidence` | 12 |
| `evidence_transfers` | 18 | `pfsa_lab_requests` | 8 |
| `arrest_warrants` | 6 | `proclaimed_offenders` | 4 |
| `media_attachments` | 6 | `attachment_integrity_logs` | 4 |
| `beat_reports` | 9 | `case_property_records` | 8 |
| `duty_handover_notes` | 5 | `audit_logs` | 11 |
