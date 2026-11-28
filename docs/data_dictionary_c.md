# Data dictionary: Member C tables (SQL Server)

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