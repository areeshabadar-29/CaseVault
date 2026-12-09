# ERD & Schema Changes

## Columns added beyond the original ERD image

| Table | Column | Datatype | Reason |
| --- | --- | --- | --- |
| roles | description | VARCHAR(255) | Explains what a role may do |
| police_stations | address, phone, sub_division_id, sho_officer_id | VARCHAR / INT | Station details, circle link, current SHO |
| crime_categories | description, is_serious, min_io_rank_level | VARCHAR / BIT / TINYINT | Seriousness & minimum IO rank enforcement |
| ranks | short_code, is_gazetted | VARCHAR(15) / BIT | Punjab Police rank codes & gazetted flag (DSP+) |
| officers | badge_number, rank_id, reports_to_officer_id, branch | VARCHAR / INT | Official ID, rank hierarchy, Investigation/Operations branch |
| locations | latitude, longitude | DECIMAL(9,6) | Real Lahore hotspot coordinates |
| user_accounts | password_hash | VARCHAR(255) | Required for login |
| persons | is_placeholder | BIT NOT NULL DEFAULT 0 | Placeholder person record (cannot have national_id) |
| suspect_details | role_in_case | VARCHAR(20) NOT NULL DEFAULT 'Suspect' | Guard column ensuring Suspect role |
| evidence | collected_at | DATETIME2 NOT NULL | When evidence was collected |
| incidents | complaint_summary, is_cognizable, referred_to_magistrate, referred_court_id, daily_register_no | VARCHAR / BIT / INT | Complaint text, legal-section cognizable flag, s.155 Magistrate referral |
| cases | priority, sho_officer_id | VARCHAR(20) / INT | Priority (Normal/High/Critical) and responsible SHO |
| statements | section_ref, summary | VARCHAR(20) / VARCHAR(500) | CrPC s.161 reference and summary |
| final_reports | forwarded_by, forwarded_at, court_id | INT / DATETIME2 / INT | SHO forwarding before SDPO review and Magistrate court link |

## Phased Schema Additions

| Phase | Change | New or Changed Tables |
| :---: | :--- | :--- |
| 1 | Pakistan police ranks & postings | `ranks`, `station_postings`, `officers.rank_id`, `officers.reports_to_officer_id` |
| 2 | First Information Reports (s.154) | `legal_sections`, `firs`, `fir_sections` |
| 3 | FIR at review & daily register (s.155) | `v_daily_register` |
| 4 | Summons of case participants | `summons` |
| 5 | Suspect custody & remand (s.61 / s.167) | `custody_records`, `custody_remands` |
| 6 | Final reports (s.173) | `final_reports` |
| 7a | Relative leave dates | seed only |
| 8 | Courts & hearings | `courts`, `court_hearings`; `court_id` added to `final_reports` and `custody_remands` |
| 9 | Web app login & API | `sp_app_login`, `grants_app_b.sql` |
| **10** | **Pakistani (Punjab) District Police System (Lahore)** | **`districts`, `sub_divisions`, `designations`, `officer_designations`, `incident_sections`, `bail_records`, `case_links`, `case_teams`**; extensions to `ranks`, `police_stations`, `officers`, `crime_categories`, `incidents`, `cases`, `statements`, `final_reports`; views `v_district_hierarchy`, `v_officer_directory`, `v_case_overview`, `v_bail_register`, `v_statements_s161`, `v_case_teams`, `v_system_flags`, `v_lahore_hotspots` |

Key Phase 10 relationships:
- `districts` 1 -> N `sub_divisions` 1 -> N `police_stations` 1 -> N `officers` (each officer marked `Investigation` or `Operations`).
- `officer_designations` tracks posting/designation history per officer with `is_current` (never deleted).
- `bail_records` links `(case_id, participant_id, court_id)` separately from case status; only court outcomes are recorded.
- `case_links` links `(case_id_1, case_id_2)` with `case_id_1 < case_id_2` for IO coordination without merging FIRs.
- `case_teams` links `(case_id, officer_id)` for High/Critical JITs with both `sho_approved_by` and `sp_approved_by`.
