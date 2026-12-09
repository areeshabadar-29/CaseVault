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
| incidents | complaint_summary, is_cognizable, referred_to_magistrate, referred_court_id, daily_register_no, is_urgent, urgent_marked_by, urgent_note, urgent_marked_at | VARCHAR / BIT / INT / DATETIME2 | Complaint summary, section-derived cognizable flag, s.155 Magistrate referral, Duty Officer urgent escalation to SHO |
| firs | register_recorded_by, register_recorded_at, register_book_no | INT / DATETIME2 / VARCHAR(30) | Station Clerk / Moharrir FIR Register Book entry after SHO authorization |
| cases | priority, sho_officer_id | VARCHAR(20) / INT | Priority (Normal/High/Critical) and responsible SHO |
| statements | section_ref, summary | VARCHAR(20) / VARCHAR(500) | CrPC s.161 reference and summary |
| custody_records | produced_before_magistrate_at, produced_by, production_court_id, production_note | DATETIME2 / INT / VARCHAR(300) | Custody Duty Officer recording of 24-hour Magistrate production (CrPC s.61) |
| final_reports | forwarded_by, forwarded_at, approved_by, approved_at, court_id | INT / DATETIME2 / INT | SHO forwarding, SP final approval, and Magistrate court link |
| officer_designations | area_id | INT NULL | Optional beat area assignment for Beat Officers (supports multiple simultaneous current positions per officer) |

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
| 10 | Pakistani (Punjab) District Police System (Lahore) | `districts`, `sub_divisions`, `designations`, `officer_designations`, `incident_sections`, `bail_records`, `case_links`, `case_teams`; extensions to `ranks`, `police_stations`, `officers`, `crime_categories`, `incidents`, `cases`, `statements`, `final_reports`; views `v_district_hierarchy`, `v_officer_directory`, `v_case_overview`, `v_bail_register`, `v_statements_s161`, `v_case_teams`, `v_system_flags`, `v_lahore_hotspots` |
| **11** | **Punjab Police Rules 1934 (ch. 22) Data-Driven RBAC & Position Workspaces** | **`permissions`, `designation_permissions`, `beat_reports`, `case_property_records`, `duty_handover_notes`**; `ux_officer_designations_one_current_per_post` (multi-position officers); `officer_designations.area_id`; extensions to `incidents`, `firs`, `custody_records`, `final_reports`; functions `fn_case_station_id`, `fn_officer_can`, `fn_officer_in_scope`, `fn_officer_can_in_station`; procedures `sp_report_incident`, `sp_forward_urgent_incident`, `sp_record_fir_in_register`, `sp_record_daily_register_entry`, `sp_record_property`, `sp_record_duty_handover`, `sp_record_beat_report`, `sp_add_case_diary_update`, `sp_identify_suspect`, `sp_record_custody_production`, `sp_approve_final_report`, `sp_end_officer_designation`, `sp_officer_permissions` |
