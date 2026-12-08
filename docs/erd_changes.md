# Columns added beyond the ERD image

These columns exist in the database and must be added to docs/ERD.pdf before the final check.

| Table | Column | Datatype | Reason |
| --- | --- | --- | --- |
| roles | description | VARCHAR(255) | Explains what a role may do |
| police_stations | address | VARCHAR(255) | Postal address |
| police_stations | phone | VARCHAR(20) | Contact number |
| crime_categories | description | VARCHAR(255) | Explains the category |
| officers | badge_number | VARCHAR(20) UNIQUE | Official identifier |
| locations | latitude | DECIMAL(9,6) | Map position |
| locations | longitude | DECIMAL(9,6) | Map position |
| user_accounts | password_hash | VARCHAR(255) | Required for login |
| persons | is_placeholder | BIT NOT NULL DEFAULT 0 | Marks a placeholder person record. A placeholder cannot have a national_id |
| suspect_details | role_in_case | VARCHAR(20) NOT NULL DEFAULT 'Suspect' | Guard column: the row can only point at a case participant whose role is Suspect |
| evidence | collected_at | DATETIME2 NOT NULL | When the evidence was collected |
# ERD changes after the professor's feedback (Dec 3)

| Phase | Change | New or changed tables |
|---|---|---|
| 1 | Pakistan police ranks | rank table and officer ranks |
| 2 | Proper FIR | FIR and FIR sections tables |
| 3 | FIR at review, daily register for non-cognizable incidents | no new table; `v_daily_register` |
| 4 | Summons of case participants | `summons` and its statuses |
| 5 | Custody and remand | `custody_records`, `custody_remands` |
| 6 | Final reports | `final_reports` |
| 8 | Courts | `courts`, `court_hearings`; `court_id` added to `final_reports` and `custody_remands` |
| 7a | Seeded leave dates made relative to the build date | seed only |

Key relationships: `summons` and `custody_records` link to `case_participants` (participant and role); `custody_remands` belongs to a custody; `final_reports` belongs to a case; `court_hearings` belongs to a case and a court and may point to the previous hearing.
