# Data Dictionary: Member A tables

General choices: the database is Microsoft SQL Server (T-SQL). Primary keys are `INT IDENTITY(1,1)` surrogate keys, so a key never changes even if a name does. Every foreign key uses `ON DELETE NO ACTION` (SQL Server's default, and the equivalent of RESTRICT): the database refuses to delete a row that another table points at, which enforces the project rule that nothing is deleted.

## roles
| Column | Datatype | Why |
| --- | --- | --- |
| role_id | INT IDENTITY(1,1) PK | Surrogate key |
| role_name | VARCHAR(50) NOT NULL, UNIQUE | Short names such as Station Commander; unique so a role cannot be duplicated |
| description | VARCHAR(255) NULL | Short optional explanation of what the role may do |

## police_stations
| Column | Datatype | Why |
| --- | --- | --- |
| station_id | INT IDENTITY(1,1) PK | Surrogate key |
| station_name | VARCHAR(100) NOT NULL, UNIQUE | Station names are short; unique to avoid duplicate stations |
| address | VARCHAR(255) NULL | Free-text postal address |
| phone | VARCHAR(20) NULL | Stored as text, not a number, because of leading zeros, dashes and country codes |

## crime_categories
| Column | Datatype | Why |
| --- | --- | --- |
| category_id | INT IDENTITY(1,1) PK | Surrogate key |
| category_name | VARCHAR(100) NOT NULL, UNIQUE | Short label; unique so one category exists once |
| description | VARCHAR(255) NULL | Optional explanation |

Why a lookup table: categories can be added by an administrator without changing the schema, and incidents reference them by key.

## case_statuses
| Column | Datatype | Why |
| --- | --- | --- |
| status_id | INT IDENTITY(1,1) PK | Surrogate key, referenced by cases and investigation_updates |
| status_name | VARCHAR(40) NOT NULL, UNIQUE | Open Unassigned, Open Assigned, Under Investigation, On Hold, Closed, Reopened |

Why a lookup table and not an ENUM: it is referenced by two other tables (cases, investigation_updates), and history rows need a stable key. A new status is an INSERT, not an ALTER TABLE.

## incident_statuses
| Column | Datatype | Why |
| --- | --- | --- |
| incident_status_id | INT IDENTITY(1,1) PK | Surrogate key, referenced by incidents |
| status_name | VARCHAR(40) NOT NULL, UNIQUE | Reported, Under Review, Case Opened, Duplicate, No Investigation Required, Invalid |

Same reasoning as case_statuses: a lookup table keeps the review outcomes consistent across the system.

## officers
| Column | Datatype | Why |
| --- | --- | --- |
| officer_id | INT IDENTITY(1,1) PK | Surrogate key, referenced by many tables |
| station_id | INT NOT NULL, FK to police_stations | Every officer belongs to one station; updated on transfer |
| full_name | VARCHAR(100) NOT NULL | Names vary in length |
| badge_number | VARCHAR(20) NOT NULL, UNIQUE | Official identifier; text because it holds letters and a dash; unique so no two officers share it |
| rank | VARCHAR(50) NOT NULL | Rank titles are free text. Written as `[rank]` in square brackets because RANK is also a T-SQL function name |
| duty_status | VARCHAR(20) NOT NULL, DEFAULT 'Active', CHECK (IN 'Active','On Leave','Suspended','Retired') | Short fixed list used only on this table. SQL Server has no ENUM, so a CHECK constraint enforces the same list and rejects invalid values |

Why a CHECK list here and lookup tables for case and incident statuses: duty_status belongs to one table, has four stable values and is never referenced by another table, so a CHECK constraint is enough. The case and incident statuses are shared by several tables and carry history, so they are lookup tables.

## areas
| Column | Datatype | Why |
| --- | --- | --- |
| area_id | INT IDENTITY(1,1) PK | Surrogate key |
| area_name | VARCHAR(100) NOT NULL, UNIQUE | Name of the neighbourhood |
| station_id | INT NOT NULL, FK to police_stations | The station that has jurisdiction over the area (rule U11) |

## locations
| Column | Datatype | Why |
| --- | --- | --- |
| location_id | INT IDENTITY(1,1) PK | Surrogate key |
| area_id | INT NOT NULL, FK to areas | The area decides which station has jurisdiction |
| address | VARCHAR(255) NOT NULL | Free-text street address |
| latitude | DECIMAL(9,6) NULL | DECIMAL is exact; FLOAT would store rounding errors. 9 digits with 6 after the point gives about 10 cm precision |
| longitude | DECIMAL(9,6) NULL | Same reason; NULL because the coordinates may not be known |

## user_accounts
| Column | Datatype | Why |
| --- | --- | --- |
| user_id | INT IDENTITY(1,1) PK | Surrogate key |
| officer_id | INT NOT NULL, FK to officers | Every account belongs to an officer |
| role_id | INT NOT NULL, FK to roles | Decides what the account may do |
| username | VARCHAR(50) NOT NULL, UNIQUE | Login name; unique so two accounts cannot clash |
| password_hash | VARCHAR(255) NOT NULL | Only the hash is stored, never the plaintext password. Stores bcrypt hashes for new/migrated accounts and legacy SHA-256 hex for unmigrated seed accounts |
| password_algo | VARCHAR(10) NOT NULL DEFAULT 'SHA256', CHECK (IN 'SHA256','BCRYPT') | Tracks hashing algorithm for lazy SHA-256 → bcrypt migration on login (`41_phase2_security.sql`) |
| is_active | BIT NOT NULL DEFAULT 1 | SQL Server's boolean type. Accounts are deactivated, never deleted, so old audit rows stay valid (rule U39) |
## officer_leaves
| Column | Datatype | Why |
| --- | --- | --- |
| leave_id | INT IDENTITY(1,1) PK | Surrogate key, referenced by case_assignments for Temporary Cover |
| officer_id | INT NOT NULL, FK to officers | The officer on leave |
| approved_by | INT NOT NULL, FK to officers | The SHO / SP who approved the leave |
| from_date | DATE NOT NULL | Leave works in whole days, so DATE rather than DATETIME |
| to_date | DATE NOT NULL | Same; `CHECK (from_date <= to_date)` rejects wrong order (rule U37) |
| reason | VARCHAR(255) NOT NULL | Short free-text reason |

## audit_logs
| Column | Datatype | Why |
| --- | --- | --- |
| log_id | INT IDENTITY(1,1) PK | Surrogate key |
| user_id | INT NULL, FK to user_accounts | Who acted; NULL for system actions |
| action | VARCHAR(50) NOT NULL | Short verb such as INSERT or STATUS_CHANGE |
| table_name | VARCHAR(128) NOT NULL | 128 is the maximum length of a SQL Server table name |
| record_id | INT NOT NULL | Primary key of the affected row |
| logged_at | DATETIME2 NOT NULL DEFAULT SYSDATETIME() | A fixed date and time of the event. DATETIME2 has a wider range and exact precision (plain DATETIME rounds to about 3 ms), and does not depend on a time zone |

## Member C tables: people and evidence
Audit rows can never be updated or deleted: an INSTEAD OF trigger blocks both.

Global choices:
- **Keys:** `INT IDENTITY(1,1)` (small, fast joins, no business meaning).
- **Foreign keys:** every one is `ON DELETE NO ACTION`, so nothing cascades and nothing is deleted. SQL Server has no `RESTRICT`; `NO ACTION` is the same behaviour.
- **Times:** `DATETIME2` with default `SYSDATETIME()`. It has more precision than `DATETIME` and no `TIMESTAMP` surprises (in SQL Server `TIMESTAMP` is a row version, not a time).
- **Fixed lists:** `VARCHAR` plus a `CHECK ... IN (...)`, because SQL Server has no `ENUM`. Used only for short lists that never gain attributes (roles in a case, dispositions, suspect status). Statuses that may grow are lookup tables, owned by A.

## persons
| Column | Type | Why |
|---|---|---|
| person_id | INT IDENTITY, PK | surrogate key |
| full_name | VARCHAR(100) NOT NULL | a name fits in 100 characters; CHECK rejects blanks |
| national_id | VARCHAR(20) NULL | text, not a number: dashes and leading zeros (CNIC). NULL for children, foreigners and unknowns. CHECK rejects `''`. |
| is_placeholder | BIT NOT NULL DEFAULT 0 | marks "Unknown Suspect" rows so reports can exclude them. CHECK: a placeholder has no ID. |

A plain UNIQUE in SQL Server allows only one NULL, so uniqueness is a **filtered unique index** (`WHERE national_id IS NOT NULL`): unique when known, many NULLs allowed.

## incident_participants
| Column | Type | Why |
|---|---|---|
| incident_participant_id | INT IDENTITY, PK | |
| incident_id | INT FK incidents | involvement before any case exists |
| person_id | INT FK persons | |
| role_in_incident | VARCHAR(20) + CHECK (Complainant, Victim, Witness, Suspect) | fixed list. UNIQUE (incident_id, person_id, role_in_incident) |

## case_participants
| Column | Type | Why |
|---|---|---|
| participant_id | INT IDENTITY, PK | referenced by suspect_details and statements |
| case_id | INT FK cases | |
| person_id | INT FK persons | |
| role_in_case | VARCHAR(20) + CHECK (same four roles) | the role belongs to the participation, so one person can be a Victim in one case and a Suspect in another. UNIQUE (case_id, person_id, role_in_case). A second UNIQUE (participant_id, role_in_case) is the target of suspect_details' foreign key. |

## suspect_details
| Column | Type | Why |
|---|---|---|
| participant_id | INT PK and FK | one-to-one with case_participants |
| role_in_case | VARCHAR(20) DEFAULT 'Suspect', CHECK = 'Suspect' | guard column: the composite FK (participant_id, role_in_case) means only a Suspect participant can have a row |
| alias | VARCHAR(100) NULL | street name, not always known |
| suspect_status | VARCHAR(20) + CHECK (Suspected, Arrested, Released, Cleared, Charged) | fixed lifecycle |

## statements
| Column | Type | Why |
|---|---|---|
| statement_id | INT IDENTITY, PK | |
| participant_id | INT FK case_participants | whose statement |
| recorded_by | INT FK officers | who wrote it down |
| statement_text | NVARCHAR(MAX) NOT NULL | unbounded length; `NVARCHAR` (not the deprecated `TEXT`, not `VARCHAR`) so Urdu text is stored correctly |
| recorded_at | DATETIME2 DEFAULT SYSDATETIME() | never edited; a correction is a new row |
| section_ref | VARCHAR(20) NOT NULL DEFAULT 'CrPC s.161' | Legal provision (`CrPC s.161` or `CrPC s.164` for confessions) |
| statement_type | VARCHAR(25) NOT NULL DEFAULT 'Witness-161', CHECK (IN 'Witness-161','Suspect-161','Complainant-161','Confession-164') | Classifies the statement under CrPC s.161 or s.164 (`42_phase3_schema.sql`) |
| court_id | INT NULL, FK courts | Magistrate court where a CrPC s.164 confession was recorded (`42_phase3_schema.sql`) |
| magistrate_name | VARCHAR(100) NULL | Magistrate name for CrPC s.164 confession; `chk_statements_confession_164_magistrate` requires `court_id` or `magistrate_name` whenever `statement_type = 'Confession-164'` |

## evidence
| Column | Type | Why |
|---|---|---|
| evidence_id | INT IDENTITY, PK | |
| case_id | INT FK cases | |
| collected_by | INT FK officers | |
| collected_location_id | INT NULL FK locations | scene may be unknown |
| current_holder_id | INT FK officers | who holds it now; changed only by a transfer |
| description | VARCHAR(500) NOT NULL | short description |
| collected_at | DATETIME2 NOT NULL | |
| disposition_status | VARCHAR(20) + CHECK (In Custody, In Lab, Sent to Court, Returned, Destroyed) DEFAULT 'In Custody' | fixed list |

## evidence_transfers
| Column | Type | Why |
|---|---|---|
| transfer_id | INT IDENTITY, PK | |
| evidence_id | INT FK evidence | |
| from_officer_id, to_officer_id | INT FK officers | CHECK from <> to |
| authorized_by | INT NULL FK officers | set only when an SHO or senior command officer approves (holder on leave) |
| transferred_at | DATETIME2 DEFAULT SYSDATETIME() | |
| reason | VARCHAR(255) NOT NULL | |

---

## Dual-Wing FYP & Phase 1–3 Schema Additions

### provinces (`37_fyp_dual_wing_hierarchy.sql`)
| Column | Type | Why |
|---|---|---|
| province_id | INT IDENTITY(1,1) PK | Surrogate key (Province 1 = Punjab) |
| province_name | VARCHAR(100) NOT NULL UNIQUE | Province name |
| capital_city | VARCHAR(100) NULL | Capital city (Lahore) |
| cpo_address | VARCHAR(255) NULL | Central Police Office (CPO Punjab) address |
| igp_officer_id | INT NULL, FK officers | Provincial Police Officer / IGP Punjab |

### police_divisions (`37_fyp_dual_wing_hierarchy.sql`)
| Column | Type | Why |
|---|---|---|
| division_id | INT IDENTITY(1,1) PK | Surrogate key (6 Lahore Divisions: Cantt, Model Town, City, Iqbal Town, Civil Lines, Saddar) |
| district_id | INT NOT NULL, FK districts | Parent district (Lahore) |
| division_name | VARCHAR(100) NOT NULL UNIQUE | Division name |
| area_sq_km | DECIMAL(8,2) NULL | Geographic area in square kilometers |
| population_est | INT NULL | Estimated population |
| division_hq_address | VARCHAR(255) NULL | Division SP HQ address |
| sp_ops_officer_id | INT NULL, FK officers | SP Operations commanding the division |
| sp_inv_officer_id | INT NULL, FK officers | SP Investigation commanding the division |

### cases (Phase 3 column addition — `42_phase3_schema.sql`)
| Column | Type | Why |
|---|---|---|
| challan_due_at | DATETIME2(0) NULL | Statutory Challan deadline (`FIR registered_at + challan_days`), automatically populated by `trg_firs_set_challan_due` / `trg_case_incidents_set_challan_due` and backfilled for all existing FIR cases (`23_seed_phase3_settings_backfill.sql`) |

### system_settings (`42_phase3_schema.sql`)
| Column | Type | Why |
|---|---|---|
| setting_key | VARCHAR(50) PK | Configuration key (e.g., `challan_days`), CHECK non-blank |
| setting_value | VARCHAR(200) NOT NULL | String value parsed by `dbo.fn_get_setting_int` (`challan_days` seeded as `'14'`) |
| description | VARCHAR(300) NULL | Human-readable purpose |
| updated_at | DATETIME2(0) NOT NULL DEFAULT SYSDATETIME() | Last update timestamp |

### complaint_etags (`38_citizen_etags.sql`, extended in `41_phase2_security.sql`)
| Column | Type | Why |
|---|---|---|
| etag_id | INT IDENTITY(1,1) PK | Surrogate key; append-only (`trg_complaint_etags_no_delete`, error `50409`) |
| incident_id | INT NOT NULL UNIQUE, FK incidents | One unique E-Tag per complaint |
| etag_code | VARCHAR(30) NOT NULL UNIQUE | Printable Lahore E-Tag (`LHR-<STN>-<YYYY>-<6-DIGIT-ID>`) |
| pin_hash | VARCHAR(255) NOT NULL | One-way salted hash `SHA2_256(etag_code + pin)`; legacy unsalted hashes upgrade lazily on valid PIN lookup (`sp_track_citizen_etag`). Table is `DENY SELECT` on `r_app` |
| issued_at | DATETIME2(0) NOT NULL DEFAULT SYSDATETIME() | Issuance timestamp |
| issued_by | INT NOT NULL, FK officers | Intake officer who issued the receipt |
| failed_attempts | TINYINT NOT NULL DEFAULT 0 | Consecutive failed PIN lookups (`41_phase2_security.sql`); resets to `0` on success |
| locked_until | DATETIME2(0) NULL | Set to `SYSDATETIME() + 15 minutes` after 5 consecutive failed attempts (`41_phase2_security.sql`); returns identical 0-row generic error while locked |

### investigation_transfers (`39_investigation_transfers.sql`)
| Column | Type | Why |
|---|---|---|
| transfer_id | INT IDENTITY(1,1) PK | Surrogate key; append-only (`trg_investigation_transfers_no_delete`, `50419`) |
| case_id | INT NOT NULL, FK cases | Case subject to Police Order 2002 Article 18-A transfer |
| transfer_number | TINYINT NOT NULL, CHECK (1..3) | Sequential transfer count (max 3 transfers per case) |
| board_level | VARCHAR(40) NOT NULL | Standing Board tier (`SP Investigation`, `DIG Investigation`, `IGP`) |
| requested_by_party | VARCHAR(20) NOT NULL | Requesting party (`Complainant`, `Accused`, `Police`) |
| reason | VARCHAR(500) NOT NULL | Justification for change of investigation |
| from_officer_id, to_officer_id | INT NULL, FK officers | Outgoing and incoming Primary IO |
| status | VARCHAR(20) NOT NULL DEFAULT 'Pending' | `Pending`, `Approved`, or `Rejected` (immutable once decided) |
| requested_by, requested_at | INT / DATETIME2(0) | Requesting officer & timestamp |
| decided_by, decided_at, decision_note | INT / DATETIME2(0) / VARCHAR(500) | Standing Board decision officer, timestamp, and order note |

### legal_section_keywords (`40_ai_section_keywords.sql`)
| Column | Type | Why |
|---|---|---|
| keyword_id | INT IDENTITY(1,1) PK | Surrogate key |
| section_id | INT NOT NULL, FK legal_sections | Applicable PPC / CrPC legal section |
| keyword_term | VARCHAR(80) NOT NULL | English or Roman-Urdu offence indicator keyword |
| language_tag | VARCHAR(20) NOT NULL | `English` or `Roman-Urdu` |
| weight | DECIMAL(4,2) NOT NULL | Deterministic scoring weight for offline advisory recommender |

---

## Key Security & Reporting Views

| View | File | Purpose & Access Notes |
|---|---|---|
| `dbo.v_case_summary` | `views_phase1_permissions.sql` | Summary-only case projection (`case_id`, station/circle/district, `status_id`/`status_name`, `category_id`/`category_name`, `opened_at`) with **no names, statements, evidence, or diary text**. Used exclusively by Operations command (`SDPO`, `SP_OPS`, `DIG_OPS`) via `GET /api/cases/:id/summary` and `GET /api/cases/:id`. |
| `dbo.v_incident_etags` | `views_phase2_security.sql` | Exposes only `(etag_id, incident_id, etag_code, issued_at, issued_by)` while hiding `pin_hash`, `failed_attempts`, and `locked_until`, allowing `r_app` to `DENY SELECT` on `dbo.complaint_etags`. |
| `dbo.v_citizen_case_tracker` | `views_fyp_b.sql` | 9 privacy-safe public fields (`etag_code`, `station_name`, `filing_date`, `incident_status`, `fir_no`, `case_status`, `assigned_io_name`, `assigned_io_rank`, `next_court_hearing_date`) read via `sp_track_citizen_etag`. |
| `dbo.v_investigation_transfers` | `views_fyp_b.sql` | Enriched Article 18-A transfer history and pending Standing Board queue with station/circle/district scope columns. |
| `dbo.v_challan_sla_scorecard` | `views_fyp_b.sql` | CrPC s.173(1) 14-day Challan SLA compliance bands per case, station, division, and IO. |
| `dbo.v_statements_s161` | `views_pakistan_b.sql` | Case statements including `section_ref` (`CrPC s.161`/`s.164`), `statement_type`, `court_id`, `court_name`, and `magistrate_name`. |
| `dbo.v_system_flags` | `views_pakistan_b.sql` | Advisory flags across `LATE_FIR`, `CUSTODY_OVER_24H`, `REMAND_OVER_15D`, `OVERDUE_SUMMONS`, `IO_OVERLOADED`, and `OVERDUE_CHALLAN` (`action_designation = 'In-charge Investigation'`). |

## Member C: Forensics (PFSA), Warrants / Proclaimed Offenders and Integrity Logs

### pfsa_lab_requests
| Column | Datatype | Why |
| --- | --- | --- |
| pfsa_request_id | INT IDENTITY(1,1) PK | Surrogate key |
| evidence_id | INT NOT NULL, FK evidence | The sealed exhibit sent to the Punjab Forensic Science Agency |
| case_id | INT NOT NULL, FK cases | Case the exhibit belongs to |
| lab_division | VARCHAR(40) NOT NULL, CHECK | DNA, Firearms & Toolmarks, Narcotics, Digital Forensics, Latent Fingerprints or Toxicology |
| parcel_seal_no | VARCHAR(60) NOT NULL, UNIQUE | Seal number of the parcel; unique so one seal cannot be reused |
| dispatched_by | INT NOT NULL, FK officers | Officer who sent the parcel |
| dispatched_at | DATETIME2 NOT NULL, default now | Dispatch time |
| status | VARCHAR(30) NOT NULL, CHECK | Dispatched, Received at PFSA, Under Analysis or Report Received |
| pfsa_report_no | VARCHAR(60) NULL, unique when set | PFSA report number; required before status Report Received |
| result_summary | VARCHAR(1000) NULL | Summary of the forensic result; required before Report Received |
| report_received_at | DATETIME2 NULL | When the report came back |
| recorded_by | INT NULL, FK officers | Officer who recorded the report |

### arrest_warrants
| Column | Datatype | Why |
| --- | --- | --- |
| warrant_id | INT IDENTITY(1,1) PK | Surrogate key |
| case_id | INT NOT NULL, FK cases | Case the warrant belongs to |
| participant_id | INT NOT NULL, FK case_participants | Accused (a suspect of that case) |
| court_id | INT NOT NULL, FK courts | Court that issued the warrant; the police only record it |
| warrant_type | VARCHAR(25) NOT NULL, CHECK | Bailable or Non-Bailable |
| issued_on | DATE NOT NULL | Date the court issued it |
| status | VARCHAR(20) NOT NULL, CHECK, default Active | Active, Executed, Recalled or Expired; a closed warrant cannot be reopened |
| recorded_by | INT NOT NULL, FK officers | Officer who recorded the warrant |
| executed_by / executed_at | INT / DATETIME2 NULL | Required together when status is Executed |
| note | VARCHAR(400) NULL | Court order reference or arrest details |
| created_at | DATETIME2(0) NOT NULL | Row creation time |

### proclaimed_offenders
| Column | Datatype | Why |
| --- | --- | --- |
| po_id | INT IDENTITY(1,1) PK | Surrogate key |
| person_id | INT NOT NULL, FK persons | The proclaimed person (CNIC is read from persons) |
| case_id | INT NOT NULL, FK cases | Case of the proclamation |
| court_id | INT NOT NULL, FK courts | Court that proclaimed |
| warrant_id | INT NOT NULL, FK arrest_warrants | Must be a Non-Bailable warrant (CrPC s.87 / s.88) |
| proclamation_date | DATE NOT NULL | Date of the proclamation |
| section_88_note | VARCHAR(400) NULL | Court order and attachment note |
| po_status | VARCHAR(20) NOT NULL, CHECK, default Active PO | Active PO, Arrested, Surrendered or Cancelled |
| recorded_by | INT NOT NULL, FK officers | Recording officer |
| created_at | DATETIME2(0) NOT NULL | Row creation time |

### attachment_integrity_logs
| Column | Datatype | Why |
| --- | --- | --- |
| check_id | INT IDENTITY(1,1) PK | Surrogate key |
| attachment_id | INT NOT NULL, FK media_attachments | File that was checked |
| checked_by | INT NOT NULL, FK officers | Officer who ran the check |
| checked_at | DATETIME2(0) NOT NULL | Time of the check |
| expected_sha256 | CHAR(64) NOT NULL | Hash stored at upload |
| actual_sha256 | CHAR(64) NULL | Hash computed now; NULL when the file is missing |
| status | VARCHAR(20) NOT NULL, CHECK | Verified, Tampered or File Missing; the CHECK keeps status and hashes consistent |

Rows in this table can never be updated or deleted (`trg_integrity_logs_immutable`, error 50470).

### Member C views, procedures and rules
| Object | File | Purpose |
|---|---|---|
| `dbo.v_pfsa_requests` | `views_fyp_c.sql` | PFSA requests with evidence, case and officer names for the case screen |
| `dbo.v_arrest_warrants` | `views_fyp_c.sql` | Warrants with accused, court, FIR and scope columns |
| `dbo.v_watchlist` | `views_fyp_c.sql` | Proclaimed offenders by CNIC, with FIR, court and station |
| `sp_create_pfsa_request`, `sp_update_pfsa_status`, `sp_record_pfsa_report` | `procedures_fyp_c.sql` | PFSA workflow (errors 50450 to 50459); a finalized report cannot be overwritten |
| `sp_record_warrant`, `sp_update_warrant_status` | `procedures_fyp_c.sql` | Record and close warrants (errors 50460 to 50469) |
| `sp_record_po_declaration`, `sp_update_po_status` | `procedures_fyp_c.sql` | A PO needs a court-issued Non-Bailable warrant (error 50462) |
| `sp_log_integrity_check` | `procedures_fyp_c.sql` | Writes one integrity result (errors 50470 to 50479) |
| `trg_pfsa_no_delete`, `trg_warrants_no_delete`, `trg_po_no_delete` | `triggers_fyp_c.sql` | No physical delete of forensic, warrant or PO records |
| Permissions | `24_seed_fyp_c.sql` | `warrant.view`, `warrant.record`, `po.record`, `watchlist.check` |

## Member C: Forensics (PFSA), Warrants / Proclaimed Offenders and Integrity Logs

### pfsa_lab_requests
| Column | Datatype | Why |
| --- | --- | --- |
| pfsa_request_id | INT IDENTITY(1,1) PK | Surrogate key |
| evidence_id | INT NOT NULL, FK evidence | The sealed exhibit sent to the Punjab Forensic Science Agency |
| case_id | INT NOT NULL, FK cases | Case the exhibit belongs to |
| lab_division | VARCHAR(40) NOT NULL, CHECK | DNA, Firearms & Toolmarks, Narcotics, Digital Forensics, Latent Fingerprints or Toxicology |
| parcel_seal_no | VARCHAR(60) NOT NULL, UNIQUE | Seal number of the parcel; unique so one seal cannot be reused |
| dispatched_by | INT NOT NULL, FK officers | Officer who sent the parcel |
| dispatched_at | DATETIME2 NOT NULL, default now | Dispatch time |
| status | VARCHAR(30) NOT NULL, CHECK | Dispatched, Received at PFSA, Under Analysis or Report Received |
| pfsa_report_no | VARCHAR(60) NULL, unique when set | PFSA report number; required before status Report Received |
| result_summary | VARCHAR(1000) NULL | Summary of the forensic result; required before Report Received |
| report_received_at | DATETIME2 NULL | When the report came back |
| recorded_by | INT NULL, FK officers | Officer who recorded the report |

### arrest_warrants
| Column | Datatype | Why |
| --- | --- | --- |
| warrant_id | INT IDENTITY(1,1) PK | Surrogate key |
| case_id | INT NOT NULL, FK cases | Case the warrant belongs to |
| participant_id | INT NOT NULL, FK case_participants | Accused (a suspect of that case) |
| court_id | INT NOT NULL, FK courts | Court that issued the warrant; the police only record it |
| warrant_type | VARCHAR(25) NOT NULL, CHECK | Bailable or Non-Bailable |
| issued_on | DATE NOT NULL | Date the court issued it |
| status | VARCHAR(20) NOT NULL, CHECK, default Active | Active, Executed, Recalled or Expired; a closed warrant cannot be reopened |
| recorded_by | INT NOT NULL, FK officers | Officer who recorded the warrant |
| executed_by / executed_at | INT / DATETIME2 NULL | Required together when status is Executed |
| note | VARCHAR(400) NULL | Court order reference or arrest details |
| created_at | DATETIME2(0) NOT NULL | Row creation time |

### proclaimed_offenders
| Column | Datatype | Why |
| --- | --- | --- |
| po_id | INT IDENTITY(1,1) PK | Surrogate key |
| person_id | INT NOT NULL, FK persons | The proclaimed person (CNIC is read from persons) |
| case_id | INT NOT NULL, FK cases | Case of the proclamation |
| court_id | INT NOT NULL, FK courts | Court that proclaimed |
| warrant_id | INT NOT NULL, FK arrest_warrants | Must be a Non-Bailable warrant (CrPC s.87 / s.88) |
| proclamation_date | DATE NOT NULL | Date of the proclamation |
| section_88_note | VARCHAR(400) NULL | Court order and attachment note |
| po_status | VARCHAR(20) NOT NULL, CHECK, default Active PO | Active PO, Arrested, Surrendered or Cancelled |
| recorded_by | INT NOT NULL, FK officers | Recording officer |
| created_at | DATETIME2(0) NOT NULL | Row creation time |

###
