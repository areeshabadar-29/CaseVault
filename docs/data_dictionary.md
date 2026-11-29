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
| password_hash | VARCHAR(255) NOT NULL | Only the hash is stored, never the password. 255 characters leaves room for bcrypt or a stronger algorithm later |
| is_active | BIT NOT NULL DEFAULT 1 | SQL Server's boolean type. Accounts are deactivated, never deleted, so old audit rows stay valid (rule U39) |
## officer_leaves
| Column | Datatype | Why |
| --- | --- | --- |
| leave_id | INT IDENTITY(1,1) PK | Surrogate key, referenced by case_assignments for Temporary Cover |
| officer_id | INT NOT NULL, FK to officers | The officer on leave |
| approved_by | INT NOT NULL, FK to officers | The supervisor who approved the leave |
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

Audit rows can never be updated or deleted: an INSTEAD OF trigger blocks both.Global choices:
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
| authorized_by | INT NULL FK officers | set only when a supervisor approves (holder on leave) |
| transferred_at | DATETIME2 DEFAULT SYSDATETIME() | |
| reason | VARCHAR(255) NOT NULL | |

# Data Dictionary: Member B tables

Same global choices as above (`INT IDENTITY(1,1)` keys, `ON DELETE NO ACTION` foreign keys, `DATETIME2` times). Every table has a "What if we change it" note for the viva.

## incidents
| Column | Datatype | Why |
| --- | --- | --- |
| incident_id | INT IDENTITY(1,1) PK | Surrogate key |
| category_id | INT NOT NULL, FK to crime_categories | Type of crime, from a lookup table |
| location_id | INT NOT NULL, FK to locations | Where it happened; the area gives the jurisdiction |
| station_id | INT NOT NULL, FK to police_stations | The station handling the report |
| incident_status_id | INT NOT NULL, FK to incident_statuses | Reported, Under Review, Case Opened, Duplicate, No Investigation Required, Invalid |
| reported_by | INT NOT NULL, FK to officers | The officer who recorded the report |
| complainant_id | INT NULL, FK to persons | NULL because an anonymous or unknown complainant is allowed (U12) |
| reviewed_by | INT NULL, FK to officers | The supervisor who reviewed it; NULL until reviewed |
| duplicate_of_incident_id | INT NULL, self FK to incidents | Points at the original report; NULL unless this is a duplicate |
| occurred_at | DATETIME2(0) NOT NULL | When the event happened. Whole seconds are enough for a police report, so precision 0 |
| reported_at | DATETIME2(0) NOT NULL DEFAULT SYSDATETIME() | When it was reported |
| review_reason | VARCHAR(500) NULL | Why the supervisor decided this way; NULL until reviewed |
| reviewed_at | DATETIME2(0) NULL | When it was reviewed |

Constraints: `occurred_at <= reported_at` (U13), `duplicate_of_incident_id <> incident_id` (U4), and reviewer and review time are both set or both NULL.

What if we change it:
- Dropping the self foreign key would let a duplicate point at an incident that does not exist.
- Making `complainant_id` NOT NULL would block anonymous reports.
- Using `DATETIME` instead of `DATETIME2(0)` would round to about 3 ms and the range is narrower; `DATE` would lose the time, which matters for same-day duplicate checks.
- Making `review_reason` shorter than 500 would cut real explanations; `TEXT` is deprecated.

## cases
| Column | Datatype | Why |
| --- | --- | --- |
| case_id | INT IDENTITY(1,1) PK | Surrogate key |
| status_id | INT NOT NULL, FK to case_statuses | Current status; the legal moves are enforced by a trigger |
| created_by | INT NOT NULL, FK to officers | The supervisor who opened the case |
| opened_at | DATETIME2(0) NOT NULL DEFAULT SYSDATETIME() | When the case was opened |
| closed_at | DATETIME2(0) NULL | NULL while the case is open |
| closure_outcome | VARCHAR(30) NULL | Solved, Unsolved, Withdrawn or Insufficient Evidence; NULL while open |

Constraints: `closed_at >= opened_at` (U31) and an outcome is only allowed when `closed_at` is set.

There is deliberately no station column: the station comes from the case's Original incident (U30). Storing it twice could make the two disagree.

What if we change it:
- Adding a station column would duplicate data and allow a mismatch.
- A CHECK list on `closure_outcome` would reject a new outcome without an ALTER TABLE, which is why the value list is enforced in `sp_change_case_status` and can be changed in one place.
- Deleting a case is blocked by every foreign key pointing at it.

## case_incidents
| Column | Datatype | Why |
| --- | --- | --- |
| case_id | INT NOT NULL, FK to cases | Part of the primary key |
| incident_id | INT NOT NULL, FK to incidents | Part of the primary key |
| link_type | VARCHAR(20) NOT NULL, CHECK IN ('Original','Duplicate Report') | Short fixed list used only here, so a CHECK is enough |

Primary key `(case_id, incident_id)` stops the same incident being linked twice to one case. A filtered unique index (`WHERE link_type = 'Original'`) allows exactly one Original per case.

Why a junction table: one case can hold many incident reports (the original plus duplicates), so the link cannot be a single column.

What if we change it:
- Putting `case_id` directly in incidents would allow only one case per incident and lose the Original/Duplicate distinction.
- Removing the filtered index would allow a case with two Originals, and U30 could not find its station.

## case_assignments
| Column | Datatype | Why |
| --- | --- | --- |
| assignment_id | INT IDENTITY(1,1) PK | Surrogate key |
| case_id | INT NOT NULL, FK to cases | The case |
| officer_id | INT NOT NULL, FK to officers | The assigned officer |
| assigned_by | INT NOT NULL, FK to officers | The supervisor who assigned |
| leave_id | INT NULL, FK to officer_leaves | Only for Temporary Cover; NULL otherwise |
| assignment_type | VARCHAR(20) NOT NULL, CHECK IN ('Primary','Support','Temporary Cover') | Fixed short list |
| start_date | DATE NOT NULL | Assignments work in whole days, so DATE |
| end_date | DATE NULL | NULL means still active |

Constraints: `end_date >= start_date`; Temporary Cover must have a `leave_id` and the other types must not. Two filtered unique indexes: one active Primary per case (U18/U29), and one active assignment per officer per case.

Why history is kept: an assignment is ended with an `end_date`, never deleted, so the full assignment history remains (U23).

What if we change it:
- Without the filtered Primary index, two supervisors assigning at the same moment could create two Primaries.
- Deleting old assignments instead of ending them would lose the history.
- `DATETIME` instead of `DATE` would add a time nobody records.

## case_relationships
| Column | Datatype | Why |
| --- | --- | --- |
| relationship_id | INT IDENTITY(1,1) PK | Surrogate key |
| case_id_1 | INT NOT NULL, FK to cases | The smaller case id |
| case_id_2 | INT NOT NULL, FK to cases | The larger case id |
| identified_by | INT NOT NULL, FK to officers | Who raised the link |
| approved_by | INT NULL, FK to officers | The supervisor who confirmed it; NULL for a suspected link |
| relationship_type | VARCHAR(30) NOT NULL | For example Same Suspect, Similar Method; free text so new types need no schema change |
| relationship_status | VARCHAR(20) NOT NULL, CHECK IN ('Suspected','Confirmed','Disproved') | Fixed lifecycle |
| reason | VARCHAR(500) NOT NULL | Why the cases are thought to be related |

Constraints: `case_id_1 < case_id_2` (U20, so 101-102 and 102-101 cannot both exist and a case cannot link to itself); a Confirmed link needs `approved_by`; `UNIQUE (case_id_1, case_id_2, relationship_type)` rejects the same link twice.

Related cases stay separate cases (U22): the link is only a recorded connection.

What if we change it:
- Without the order CHECK, the same pair could be stored twice in opposite order.
- Merging related cases into one would lose each case's own history and assignments.
- Removing the UNIQUE would allow duplicate links and double counting in reports.

## investigation_updates
| Column | Datatype | Why |
| --- | --- | --- |
| update_id | INT IDENTITY(1,1) PK | Surrogate key |
| case_id | INT NOT NULL, FK to cases | The case |
| officer_id | INT NOT NULL, FK to officers | The person who actually made the update (U33) |
| old_status_id | INT NULL, FK to case_statuses | Status before; NULL for a plain note |
| new_status_id | INT NULL, FK to case_statuses | Status after; NULL for a plain note |
| update_note | VARCHAR(1000) NOT NULL | The note; 1000 characters is enough for a timeline entry |
| updated_at | DATETIME2(0) NOT NULL DEFAULT SYSDATETIME() | When it was written |

Constraint: a plain note has no statuses; a status change must really change the status (`old <> new`).

Rows are only added, never edited or deleted, so this table is both the case timeline and the status history.

What if we change it:
- Editing rows would break the audit trail of who said what and when.
- Making the status columns NOT NULL would force a fake status change for every note.
- A larger `VARCHAR(MAX)` would be needed only if notes had to hold long statements; those live in `statements`.
