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