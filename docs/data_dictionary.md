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

Audit rows can never be updated or deleted: an INSTEAD OF trigger blocks both.