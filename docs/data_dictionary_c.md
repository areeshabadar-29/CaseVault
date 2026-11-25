# Data dictionary: Member C tables
(Copy this section into docs/data_dictionary.md.)

Global choices: INT auto-increment keys (small, fast joins, no business meaning); every foreign key `ON DELETE RESTRICT` (nothing is deleted); DATETIME instead of TIMESTAMP (no 2038 limit, no time-zone conversion, so a recorded time never shifts); ENUM only for small fixed lists that never get extra attributes (roles in a case, dispositions); lookup tables for statuses that may grow (case and incident statuses, owned by A).

## persons
| Column | Type | Why |
|---|---|---|
| person_id | INT PK AI | surrogate key |
| full_name | VARCHAR(100) NOT NULL | a name never exceeds 100 characters; CHECK rejects blanks |
| national_id | VARCHAR(20) NULL, UNIQUE | VARCHAR not INT: leading zeros and dashes (CNIC). NULL allowed for children, foreigners, unknowns; UNIQUE stops the same person entered twice. CHECK rejects '' because empty strings would collide |
| is_placeholder | BOOLEAN | marks "Unknown Suspect" rows so reports can exclude them; CHECK: a placeholder has no ID |

## incident_participants
| Column | Type | Why |
|---|---|---|
| incident_participant_id | INT PK AI | surrogate key |
| incident_id | INT FK incidents | involvement before any case exists |
| person_id | INT FK persons | |
| role_in_incident | ENUM(Complainant, Victim, Witness, Suspect) | fixed small list; UNIQUE (incident, person, role) |

## case_participants
| Column | Type | Why |
|---|---|---|
| participant_id | INT PK AI | referenced by suspect_details and statements |
| case_id | INT FK cases | |
| person_id | INT FK persons | |
| role_in_case | ENUM(Complainant, Victim, Witness, Suspect) | role belongs to the participation, so one person can be Victim in one case and Suspect in another. UNIQUE (case_id, person_id, role_in_case) |

## suspect_details
| Column | Type | Why |
|---|---|---|
| participant_id | INT PK + FK | one-to-one with case_participants |
| role_in_case | ENUM, CHECK = 'Suspect' | guard column; the composite FK (participant_id, role_in_case) means only a Suspect participant can have a row |
| alias | VARCHAR(100) NULL | street name, not always known |
| suspect_status | ENUM(Suspected, Arrested, Released, Cleared, Charged) | fixed lifecycle |

## statements
| Column | Type | Why |
|---|---|---|
| statement_id | INT PK AI | |
| participant_id | INT FK case_participants | whose statement |
| recorded_by | INT FK officers | who wrote it down |
| statement_text | TEXT NOT NULL | length is unbounded; VARCHAR would force an arbitrary limit |
| recorded_at | DATETIME DEFAULT CURRENT_TIMESTAMP | when it was recorded; never edited, corrections are new rows |

## evidence
| Column | Type | Why |
|---|---|---|
| evidence_id | INT PK AI | |
| case_id | INT FK cases | |
| collected_by | INT FK officers | |
| collected_location_id | INT NULL FK locations | scene may be unknown |
| current_holder_id | INT FK officers | who holds it now |
| description | VARCHAR(500) NOT NULL | short description |
| collected_at | DATETIME NOT NULL | |
| disposition_status | ENUM(In Custody, In Lab, Sent to Court, Returned, Destroyed) DEFAULT 'In Custody' | fixed list |

## evidence_transfers
| Column | Type | Why |
|---|---|---|
| transfer_id | INT PK AI | |
| evidence_id | INT FK evidence | |
| from_officer_id / to_officer_id | INT FK officers | CHECK from <> to |
| authorized_by | INT NULL FK officers | set only when a supervisor approves (holder on leave) |
| transferred_at | DATETIME DEFAULT CURRENT_TIMESTAMP | |
| reason | VARCHAR(255) NOT NULL | |
