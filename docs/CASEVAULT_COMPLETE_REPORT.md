# CaseVault — Complete Project Report & Viva Study Guide

> **Project:** CaseVault — Police Investigation, Thana Operations & Evidence Management System (Lahore District / Punjab Police Model)  
> **Database Engine:** Microsoft SQL Server (T-SQL) — Database `casevault`  
> **Application Stack:** Node.js + Express REST API ([server.js](../report_app/server.js), [api.js](../report_app/api.js)) & React + Vite SPA ([App.jsx](../report_app/client/src/App.jsx))  
> **Live Database Footprint:** **48 Tables** · **29 Views** · **53 Stored Procedures** · **14 Functions** · **32 Triggers** · **24 Custom Indexes** · **20 Seed Scripts** · **32 SQL Test Suites**

---

## Table of Contents (Lesson Plan)

1. **Lesson 1:** Project Overview & Complete End-to-End Case Flow (Incident Arrival → Final Stop)
2. **Lesson 2:** Where Data Is Stored & Database Architecture (Physical Storage, Logical Domains & Security)
3. **Lesson 3:** Entity Attributes & SQL Datatypes (Design Rationale + Complete 48-Table Dictionary)
4. **Lesson 4:** Views — Where, How & Why (All 29 Views Mapped to Files & UI)
5. **Lesson 5:** Indexes — Where, How & Why (Clustered PKs + All 24 Custom & Filtered Indexes)
6. **Lesson 6:** Triggers — Where, How & Why (All 32 `INSTEAD OF` and `AFTER` Triggers)
7. **Lesson 7:** Stored Procedures & Functions — Where, How & Why (14 Functions + 53 Procedures)
8. **Lesson 8:** Report Generation Engine (Daily, Weekly, Bi-Weekly, Monthly, Annual & Custom N-Day Ranges)
9. **Lesson 9:** SQL Build Order, All 20 Seed Files & Verification Suite

---

# Lesson 1: Project Overview & Complete End-to-End Flow (All 48 Tables, Ranks & Positions)

## 1.1 Before Any Crime Happens — How the Lahore District Setup Works
**CaseVault** digitizes a real Pakistani (Punjab) police district (**Lahore District**) under the **Code of Criminal Procedure 1898 (CrPC)** and **Punjab Police Rules 1934 (Chapter 22)**. Three golden rules apply everywhere:
1. **Police never replace courts:** Bail, remand, cancellation, and trial sentences are decided by a Magistrate/Court — CaseVault only **records** the court's decision.
2. **Rank ≠ Position (Designation):** Rank (Constable → IG) is an officer's grade; Designation (SHO, IO, Moharrir, etc.) is their posted job, with a minimum rank requirement. One officer can even hold two positions at once.
3. **Nothing is ever deleted:** FIRs, s.161 statements, evidence, custody transfers, bail records, posting history, and audit logs are permanent (`INSTEAD OF DELETE` triggers protect them).

### Territory, Staff, Lookups & Daily Thana Tables (22 Setup & Routine Tables)
- **4-Level Territorial Pyramid (5 tables):** `districts` (Lahore, headed by DPO/CPO — **DIG**) → `sub_divisions` (4 circles: Cantt, Model Town, City, Saddar, each headed by an **SDPO — DSP**) → `police_stations` (10 thanas: Gulberg, Model Town, Defence, Johar Town, Iqbal Town, Shalimar, Cantt, Ravi Road, Anarkali, Township, each headed by an **SHO — Inspector/SI**) → `areas` (19 neighborhoods) → `locations` (30 GPS-tagged street addresses for hotspot maps).
- **Ranks, Positions & RBAC (9 tables):** `ranks` (11 ranks from Constable level 1 to IG level 11; DSP level 6+ is gazetted), `designations` (14 positions with `min_rank_level`), `officers` (`station_id`, `rank_id`, `branch`: Operations/Investigation, `reports_to_officer_id`, `duty_status`), `officer_designations` (full non-destructive history; supports dual-position officers), `station_postings` (enforces 1 current SHO per station), `roles` & `user_accounts` (SHA-256 login credentials managed only by **Administrator**), `permissions` (57 codes) & `designation_permissions` (94 mappings evaluated by `dbo.fn_officer_can()`).
- **Legal & Status Catalogs (5 tables):** `crime_categories` (10 categories with `is_serious` and `min_io_rank_level`), `legal_sections` (PPC/CrPC/ATA sections with `is_cognizable` & `is_bailable`), `incident_statuses` (6 intake states), `case_statuses` (19 case states), `courts` (Judicial Magistrate, Sessions Court, Anti-Terrorism Court).
- **Daily Thana Operations (3 tables):** **Beat Officer** (Constable+) patrols assigned beat `areas` and logs notes in `beat_reports` (cannot touch cases); **Duty Officer** (Constable/HC+, per shift) logs shift handovers in `duty_handover_notes`; **Station Clerk / Moharrir** (Head Constable+) logs seized/Malkhana property in `case_property_records`.

## 1.2 Three-Tier System Architecture & ANSI/SPARC Fit

```mermaid
flowchart LR
    UI["React + Vite Client\n(report_app/client/src)\n14 Position Dashboards"]
    API["Node.js + Express API\n(server.js + api.js)\nJWT Auth + can() RBAC"]
    DB["SQL Server (casevault)\n53 Procedures · 14 Functions\n29 Views · 32 Triggers · 48 Tables"]
    DISK["Physical Storage\ncasevault.mdf (Data)\ncasevault_log.ldf (WAL Log)"]

    UI -->|"HTTPS/HTTP JSON + Bearer JWT"| API
    API -->|"Parameterized mssql EXEC / SELECT"| DB
    DB -->|"ACID Transactions + Buffer Pool"| DISK
```

- **3-Tier Software Architecture:** Presentation (React SPA — zero SQL/passwords) → Application/Logic (Node/Express JWT + RBAC + scoping) → Data Tier (SQL Server).
- **ANSI/SPARC 3-Schema Architecture (inside SQL Server):** **External Level** (29 Views + 5 DB roles hiding sensitive columns) → **Conceptual Level** (48 normalized tables + constraints + triggers) → **Internal Level** (`.mdf`/`.ldf` storage files + clustered PKs + 24 custom indexes), delivering both **Logical** and **Physical Data Independence**.

## 1.3 Complete End-to-End Flow (From Incident Arrival Until Where It Stops)

```mermaid
flowchart TD
    START(["1. Incident / Complaint Arrives\nFront Desk Officer or Duty Officer"])
    RPT["2. Recorded in incidents (Status: Reported)\nsp_report_incident / sp_record_complaint\nOptional: Duty Officer marks Urgent"]
    REV{"3. SHO Reviews Incident\nsp_review_incident\n(Checked by legal_sections)"}

    STOP_INV(["STOP A: Invalid / False\nStatus: Invalid (No Case)"])
    STOP_DUP(["STOP B: Duplicate Report\nStatus: Duplicate\nLinked to original incident or open case\n(sp_mark_duplicate)"])
    STOP_155(["STOP C: Non-Cognizable (CrPC s.155)\nRecorded in Daily Register (Roznamcha)\nsp_record_daily_register_entry\nReferred to Magistrate"])

    FIR["4. Cognizable Offence (CrPC s.154)\nFIR Registered in firs (sequential per station/year)\nCase Opened in cases\nMoharrir logs FIR book no (sp_record_fir_in_register)"]
    ASS["5. SHO Assigns Investigation Officer (IO)\nsp_assign_officer\nRule: IO >= ASI; Serious crimes (Murder/Terrorism/Kidnapping) >= SI\nOptional: High/Critical -> JIT Team (SHO + SP approval)"]
    INV["6. Investigation In Progress\n- Case Diary Updates (sp_add_case_diary_update)\n- s.161 Witness/Victim Statements (sp_record_statement)\n- Evidence Collection & Custody Chain (sp_add_evidence, sp_transfer_evidence)\n- Summons Issued & Outcomes (sp_issue_summons, sp_record_summons_outcome)\n- Related Cases Linked without merging FIRs (sp_link_cases_coordination)"]
    SUS["7. Suspect Identified & Arrested\nsp_identify_suspect -> sp_start_custody\n24-Hour Clock starts (CrPC s.61)\nBail tracked separately in bail_records"]
    MAG["8. Production Before Magistrate (<= 24h)\nsp_record_custody_production\nRemand recorded if granted (<= 15 days total, CrPC s.167)\nsp_grant_remand -> sp_end_custody"]
    FR["9. Final Report Under CrPC s.173\nIO prepares (sp_prepare_final_report):\nChallan | Untraced | Cancellation Recommended | Insufficient Evidence"]
    CHAIN["10. Command Review Chain (No Self-Approval)\nSHO forwards (sp_forward_final_report)\n-> SDPO checks (sp_check_final_report)\n-> SP approves (sp_approve_final_report)"]
    MAGDEC{"11. Magistrate Decision Recorded\nsp_record_magistrate_decision"}

    REJ["Rejected -> Case Returns to\nInvestigation In Progress"]
    CHALLAN["Challan Accepted -> Court Trial\nHearings scheduled & outcomes recorded\n(sp_schedule_hearing, sp_record_hearing_outcome)"]
    UNTRACED["Untraced Accepted -> Case Closed (Unsolved)\nRemains REOPENABLE on new evidence\n(sp_change_case_status -> Reopened)"]
    CANCEL["Cancellation Accepted -> Case Closed (Cancelled)\nFIR is NEVER deleted"]
    CLOSE(["STOP D: Case Closed\n(sp_change_case_status by SHO/SDPO/SP)\nRequires: accepted Final Report +\nno active custody + no open evidence"])

    START --> RPT --> REV
    REV -->|"Invalid"| STOP_INV
    REV -->|"Duplicate"| STOP_DUP
    REV -->|"Non-Cognizable"| STOP_155
    REV -->|"Cognizable"| FIR
    FIR --> ASS --> INV --> SUS --> MAG --> FR --> CHAIN --> MAGDEC
    MAGDEC -->|"Rejected"| REJ --> INV
    MAGDEC -->|"Accepted (Challan)"| CHALLAN --> CLOSE
    MAGDEC -->|"Accepted (Untraced)"| UNTRACED --> CLOSE
    MAGDEC -->|"Accepted (Cancellation)"| CANCEL --> CLOSE
```

### Easy Step-by-Step Walkthrough (Rank, Position, Allowed Actions & Every Table)

1. **Step 1 — Incident Arrives at the Thana:**
   - **Who receives it:** **Front Desk Officer** (Constable / Head Constable; e.g., `fdo.gulberg`) or **Duty Officer** (Constable / HC+, per shift; e.g., `do.gulberg`).
   - **Allowed actions:** Log the citizen complaint (`incident.report`). Duty Officer can also flag an emergency **Urgent** (`incident.forward_urgent`) to alert the SHO. Neither can register an FIR or touch cases.
   - **Tables written:** `persons` (reused if CNIC exists; anonymous allowed), `locations`, `incidents` (`Reported`, checks `occurred_at <= reported_at`), `incident_participants`, `incident_sections`, `audit_logs`.
2. **Step 2 — SHO Reviews the Complaint (3 Early Stops + 1 Main Path):**
   - **Who acts:** **SHO** (SI or above, normally Inspector; e.g., `tariq.mahmood`). Classification comes strictly from `legal_sections.is_cognizable`, never from the title.
   - **Early Stop A — Invalid:** No offence → `incidents` set to `Invalid`. **Stops here.**
   - **Early Stop B — Duplicate:** Already reported → `incidents.duplicate_of_incident_id` linked to original (or attached to original's case in `case_incidents`). **Stops here.**
   - **Early Stop C — Non-Cognizable (`is_cognizable = 0`):** **Station Clerk / Moharrir** (Head Constable+; e.g., `clerk.gulberg`) logs a **CrPC s.155 Daily Register / Roznamcha** entry (`incidents.daily_register_no`, `referred_to_magistrate = 1`, `referred_court_id` → `courts`). **Stops here for police.**
   - **Main Path — Cognizable (`is_cognizable = 1`):** SHO registers a permanent **CrPC s.154 FIR** in `firs` + `fir_sections` (never deletable), opens `cases` + `case_incidents` (`Original`) + `case_participants`, and Moharrir records `firs.register_book_no`.
3. **Step 3 — IO Assignment & Optional JIT Team:**
   - **Who acts:** **SHO** assigns an Active **Investigation Officer (IO)** (e.g., `ayesha.khan`, SI) in `case_assignments` (**ASI or above**; **SI or above** for Murder, Kidnapping, Terrorism, Sexual Offences). **SDPO (DSP)** / **SP** can reassign across stations.
   - **High/Critical Cases:** **SHO + SP** together approve a Specialized Team / JIT in `case_teams`.
4. **Step 4 — How an Officer Requests Leave (Zero-Gap Temporary Cover):**
   - **Who approves:** **SHO** (station), **SDPO** (sub-division), or **SP** (district) — never the officer themselves.
   - **What happens atomically (`sp_start_leave_cover`):** Inserts `officer_leaves`, sets `officers.duty_status = 'On Leave'` (immediately blocking the officer via `fn_officer_can`), and automatically assigns an Active **`Temporary Cover`** IO in `case_assignments` (linked via `leave_id`) on every open Primary case. If the officer holds evidence, SHO authorizes handover in `evidence_transfers`. On return, `sp_end_leave` restores `duty_status = 'Active'`.
5. **Step 5 — Active Investigation:**
   - **Who acts:** **Assigned IO only** (ASI+/SI+) + **Evidence Custodian** (SI; e.g., `bilal.ahmed`) + **Moharrir** (HC+).
   - **Tables written:** `investigation_updates` (Case Diary), `summons` (CrPC s.160 issued/appeared/no-show), `statements` (CrPC s.161 immutable text), `evidence` (IO collects) + `evidence_transfers` (unbreakable chain of custody; Evidence Custodian updates disposition `In Lab` / `Sent to Court` / `Returned` / `Destroyed`), `case_property_records` (Malkhana), `case_relationships` & `case_links` (IO coordination without merging separate FIRs).
6. **Step 6 — Suspect Identification, Arrest, 24h Clock, 15-Day Remand & Bail:**
   - **Who acts:** **Assigned IO** (identifies suspect, records arrest, applies for remand, logs bail) + **Custody Duty Officer** (HC+; e.g., `custody.gulberg` — lock-up board, entry/exit & Magistrate production **only**, cannot touch cases).
   - **Tables written:** `persons` → `case_participants` (`Suspect`) → `suspect_details` → `custody_records` (auto-computes **24-hour CrPC s.61 clock** `must_release_by`; CDO records Magistrate production & lock-up exit) → `custody_remands` (trigger caps total physical remand at **15 days max**, CrPC s.167) → `bail_records` (separate track for Pre-arrest / Post-arrest court orders; police never grant bail).
7. **Step 7 — Final Report (CrPC s.173) Approval Chain:**
   - **Table:** `final_reports` (`Challan`, `Untraced`, `Cancellation Recommended`, `Insufficient Evidence`).
   - **Chain (No Self-Approval):** **IO** prepares → **SHO** forwards → **SDPO (DSP)** reviews → **SP** approves → sent to **Magistrate (`courts`)**.
8. **Step 8 — Magistrate Order, Court Hearings & Final Stop (STOP D):**
   - **Rejected by Magistrate:** Returns to Step 5 (`Investigation In Progress`).
   - **Accepted Challan:** Tracked in `court_hearings` (adjournments auto-link via `previous_hearing_id`) → **Case Closed** (`cases.closed_at`, `cases.closure_outcome`).
   - **Accepted Untraced:** **Case Closed (`Unsolved`)** — stays **Reopenable** on new evidence.
   - **Accepted Cancellation:** **Case Closed (`Cancelled`)** — FIR remains permanently in `firs`.
   - **Closure Guard:** Only **SHO / SDPO / SP** (`case.close`) can close a case, and SQL Server blocks closure unless an accepted Final Report exists, zero suspects remain `'In Custody'`, and zero evidence items remain `'In Custody'` or `'In Lab'`.

### How District-Level Visibility & Audit Work (`audit_logs`)
- **Station Scope:** Front Desk, Duty Officer, Moharrir, IO (assigned cases only), CDO, Beat Officer (own area), Evidence Custodian, **SHO** (own station only — cannot view other stations).
- **Sub-Division Scope:** **SDPO (DSP)** sees all stations inside their circle (2nd-level challan review, cross-station reassignment, circle analytics/reports).
- **District Scope (Lahore):** **SP Investigation / SP Operations (SP)** see all 10 stations (final approval, JITs, district analytics/reports). **DPO / CPO (DIG)** has full district read-only oversight + `audit_logs`.
- **System Roles:** **Administrator** manages `officers`, `ranks`, `designations`, `police_stations`, `user_accounts` (**no case access**); **Auditor** is read-only everywhere including immutable `audit_logs`.

### Stage-by-Stage Execution Table (Who Does What, in Which File)

| Stage | Who Acts (Position & Min Rank) | Permission Code | API Endpoint (`report_app/api.js`) | SQL Procedure / Trigger | Tables Modified |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1. Complaint Intake** | Front Desk (Const/HC) / Duty Officer (Const+) | `incident.report` | `POST /api/incidents` | `sp_report_incident` ([procedures_roles_b.sql](../sql/03_logic/procedures_roles_b.sql)) | `persons`, `locations`, `incidents`, `incident_participants`, `audit_logs` |
| **1b. Urgent Flag** | Duty Officer (Const/HC+) | `incident.forward_urgent` | `POST /api/incidents/:id/urgent` | `sp_forward_urgent_incident` ([procedures_roles_b.sql](../sql/03_logic/procedures_roles_b.sql)) | `incidents` (`is_urgent = 1`), `audit_logs` |
| **2. SHO Review & FIR** | SHO (SI+, normally Inspector) | `incident.review`, `fir.register` | `POST /api/incidents/:id/review` | `sp_review_incident` ([procedures_b.sql](../sql/03_logic/procedures_b.sql)), `trg_firs_rules` | `incidents`, `firs`, `fir_sections`, `cases`, `case_incidents`, `case_participants` |
| **2b. Register Entry** | Station Clerk / Moharrir (HC+) | `fir.record_register` / `register.daily` | `POST /api/fir/:id/record-register`, `POST /api/incidents/:id/daily-register` | `sp_record_fir_in_register`, `sp_record_daily_register_entry` ([procedures_roles_b.sql](../sql/03_logic/procedures_roles_b.sql)) | `firs` (`register_book_no`), `incidents` (`daily_register_no`) |
| **3. IO Assignment** | SHO (or SDPO/SP reassign) | `case.assign` / `case.reassign` | `POST /api/cases/:id/assign` | `sp_assign_officer` ([procedures_b.sql](../sql/03_logic/procedures_b.sql)), `trg_case_assignments_active_officer` | `case_assignments`, `cases`, `investigation_updates` |
| **3b. Officer Leave Cover** | SHO / SDPO / SP | `case.assign` / `case.reassign` | `POST /api/officers/:id/leave`, `POST /api/officers/:id/leave/end` | `sp_start_leave_cover`, `sp_end_leave` ([procedures_a_leave.sql](../sql/03_logic/procedures_a_leave.sql)) | `officer_leaves`, `officers`, `case_assignments` |
| **4. Case Diary & s.161** | Assigned IO (ASI+ / SI+) | `case.update_diary`, `statement.record` | `POST /api/cases/:id/diary`, `POST /api/cases/:id/statements` | `sp_add_case_diary_update`, `sp_record_statement` ([procedures_c.sql](../sql/03_logic/procedures_c.sql)) | `investigation_updates`, `statements` |
| **5. Evidence & Custody Chain** | Assigned IO / Evidence Custodian (SI) | `evidence.collect`, `evidence.custody` | `POST /api/cases/:id/evidence`, `POST /api/evidence/:id/transfer`, `POST /api/evidence/:id/disposition` | `sp_add_evidence`, `sp_transfer_evidence`, `sp_set_evidence_disposition` ([procedures_c.sql](../sql/03_logic/procedures_c.sql)) | `evidence`, `evidence_transfers`, `audit_logs` |
| **6. Summons (s.160)** | Assigned IO / SHO | `summons.issue`, `summons.approve` | `POST /api/cases/:id/summons`, `POST /api/summons/:id/outcome` | `sp_issue_summons`, `sp_record_summons_outcome` ([procedures_summons_b.sql](../sql/03_logic/procedures_summons_b.sql)) | `summons`, `investigation_updates` |
| **7. Suspect, Arrest & Remand** | Assigned IO / Custody Duty Officer (HC+) | `suspect.identify`, `arrest.record`, `custody.record_production`, `remand.apply` | `POST /api/cases/:id/suspects`, `POST /api/custody`, `POST /api/custody/:id/production`, `POST /api/custody/:id/remand`, `POST /api/custody/:id/end` | `sp_identify_suspect`, `sp_start_custody`, `sp_record_custody_production`, `sp_grant_remand`, `sp_end_custody` ([procedures_custody_b.sql](../sql/03_logic/procedures_custody_b.sql)) | `persons`, `case_participants`, `suspect_details`, `custody_records`, `custody_remands` |
| **8. Bail (Separate Track)** | Assigned IO / SHO | `bail.record` | `POST /api/cases/:id/bail`, `POST /api/bail/:id/decision` | `sp_record_bail_application`, `sp_record_bail_decision` ([procedures_pakistan_b.sql](../sql/03_logic/procedures_pakistan_b.sql)) | `bail_records` (independent of investigation status) |
| **9. Final Report (s.173)** | IO → SHO → SDPO (DSP) → SP → Magistrate | `finalreport.prepare`, `.forward`, `.review`, `.approve` | `POST /api/cases/:id/final-reports`, `.../forward`, `.../check`, `.../approve`, `.../decision` | `sp_prepare_final_report`, `sp_forward_final_report`, `sp_check_final_report`, `sp_approve_final_report`, `sp_record_magistrate_decision` | `final_reports`, `cases`, `investigation_updates` |
| **10. Court Hearings & Closure** | IO (hearings) / SHO, SDPO, SP (close) | `hearing.record`, `case.close` | `POST /api/cases/:id/hearings`, `POST /api/hearings/:id/outcome`, `POST /api/cases/:id/status` | `sp_schedule_hearing`, `sp_record_hearing_outcome`, `sp_change_case_status` | `court_hearings`, `cases` (`closed_at`, `closure_outcome`), `audit_logs` |

### 6 Viva Anti-Confusion Q&As (Professor Trap Questions)
1. **Can the software grant bail or delete a false FIR?** No — bail (`bail_records`), remand (`custody_remands`), and cancellation (`final_reports`) are decided by courts and only *recorded* here; `trg_firs_block_delete` guarantees FIRs are never deleted.
2. **Why separate `ranks` and `designations`?** Under Punjab Police Rules ch. 22, rank is pay/grade while designation is the posted job with a `min_rank_level`; one officer can hold multiple designations at once (`officer_designations`).
3. **How does the system choose FIR vs. Daily Register?** Strictly from `legal_sections.is_cognizable`, never from the complaint title.
4. **What happens if an IO goes on leave mid-case?** `sp_start_leave_cover` logs `officer_leaves`, sets `duty_status = 'On Leave'` (blocking actions), and auto-assigns an Active `Temporary Cover` IO in `case_assignments`.
5. **Can a Constable investigate Murder or an IO approve their own Challan?** Blocked at UI, API, and SQL triggers: Murder requires SI+ (`crime_categories.min_io_rank_level`), and `trg_final_reports_rules` forbids self-review/self-approval.
6. **How is Gulberg's SHO stopped from seeing Model Town's cases?** Every API query and report passes through `scopeFilter` / `runScopedReport` and `fn_officer_in_scope`, locking each SHO strictly to their own `station_id`.

---

# Lesson 2: Where Data Is Stored & Database Architecture

## 2.1 Physical Storage (On Disk in SQL Server)
CaseVault is created by [00_create_database.sql](../sql/00_create_database.sql) (`CREATE DATABASE casevault;`). SQL Server stores all tables, indexes, views, procedures, triggers, and transaction history inside two OS-level database files (verified via `sys.database_files`):

| File Logical Name | Type | Physical Path on Disk | Size | Purpose |
| :--- | :--- | :--- | :---: | :--- |
| `casevault` | `ROWS` (Primary Data File) | `C:\Program Files\Microsoft SQL Server\MSSQL17.MSSQLSERVER\MSSQL\DATA\casevault.mdf` | 72 MB | Stores all 48 tables (8 KB data pages organized into B-trees for clustered primary keys), all 24 non-clustered indexes, and system catalog metadata (views, procedures, triggers, functions). |
| `casevault_log` | `LOG` (Transaction Log / WAL) | `C:\Program Files\Microsoft SQL Server\MSSQL17.MSSQLSERVER\MSSQL\DATA\casevault_log.ldf` | 72 MB | Write-Ahead Log ensuring ACID durability and atomic `ROLLBACK TRANSACTION` whenever a procedure or trigger throws an error (`SET XACT_ABORT ON`). |

> [!NOTE]
> The React frontend ([report_app/client](../report_app/client)) and Node/Express API ([server.js](../report_app/server.js)) are **stateless** with respect to case data (the client stores only a signed JWT session token in `sessionStorage`). **100% of operational, legal, and audit data lives exclusively in SQL Server (`casevault.mdf`).**

## 2.2 Logical Organization of All 48 Tables (8 Domains)
1. **Territorial Hierarchy (5 tables):** `districts` → `sub_divisions` → `police_stations` → `areas` → `locations` (with real Lahore GPS coordinates).
2. **Ranks, Positions & Data-Driven RBAC (8 tables):** `ranks`, `designations`, `officers`, `officer_designations`, `station_postings`, `roles`, `user_accounts`, `permissions`, `designation_permissions` (+ `officer_leaves`).
3. **Reference & Legal Lookups (4 tables):** `crime_categories`, `legal_sections`, `incident_statuses`, `case_statuses`, `courts`.
4. **Incident Intake & Registers (4 tables):** `incidents`, `incident_sections`, `incident_participants`, `firs`, `fir_sections`.
5. **Case Management & Coordination (6 tables):** `cases`, `case_incidents`, `case_assignments`, `investigation_updates`, `case_relationships`, `case_links`, `case_teams`.
6. **People, Suspects, Statements & Summons (4 tables):** `persons`, `case_participants`, `suspect_details`, `statements`, `summons`.
7. **Custody, Bail, Final Reports & Courts (5 tables):** `custody_records`, `custody_remands`, `bail_records`, `final_reports`, `court_hearings`.
8. **Evidence, Station Ops & Audit (6 tables):** `evidence`, `evidence_transfers`, `beat_reports`, `case_property_records`, `duty_handover_notes`, `audit_logs`.

## 2.3 Database-Level Security & Least Privilege
Defined in [users_a.sql](../sql/05_security/users_a.sql) and [grants_app_b.sql](../sql/05_security/grants_app_b.sql):
- **5 SQL Server Logins & Database Roles:** `cv_admin` (`r_admin`), `cv_commander` (`r_commander`), `cv_investigator` (`r_investigator`), `cv_custodian` (`r_custodian`), `cv_auditor` (`r_auditor`).
- **Ownership Chaining:** `r_commander` and `r_investigator` have `EXECUTE` on stored procedures and `SELECT` on views rather than direct `INSERT`/`UPDATE`/`DELETE` on sensitive tables. Because both procedures and tables are owned by `dbo`, SQL Server allows mutations *only through validated procedures*.
- **Password Isolation:** `DENY SELECT ON dbo.user_accounts TO r_commander;` ensures the web app (`cv_commander`) can never read password hashes directly — authentication runs strictly inside `dbo.sp_app_login` (SHA-256 hex digest comparison) and user listing runs through `dbo.sp_admin_list_users`.
- **Zero `DELETE` Grants:** No application role is granted `DELETE` on any table, reinforced by `INSTEAD OF DELETE` triggers.

---

# Lesson 3: Entity Attributes & SQL Datatypes

## 3.1 Why Specific SQL Datatypes Were Chosen

| SQL Server Datatype | Where Used | Why Chosen Over Alternatives |
| :--- | :--- | :--- |
| `INT IDENTITY(1,1)` | Surrogate primary keys (`case_id`, `incident_id`, `fir_id`, `officer_id`, `evidence_id`, etc.) | Compact 4-byte integer (up to 2.1 billion rows), sequential clustered key avoids B-tree page splits, fast joins and compact foreign keys. |
| `TINYINT` | `ranks.rank_level`, `ranks.bps_scale`, `crime_categories.min_io_rank_level`, `designations.min_rank_level` | Values are small non-negative integers (1–22); uses 1 byte instead of 4 bytes (`INT`). |
| `BIT` | Boolean flags: `is_active`, `is_placeholder`, `is_cognizable`, `is_bailable`, `is_current`, `is_gazetted`, `is_serious`, `is_urgent`, `referred_to_magistrate` | Enforces exact binary `0`/`1` semantics (1 bit packed into byte storage), ideal for filtered indexes (`WHERE is_current = 1`). |
| `VARCHAR(n)` | Identifiers, names, codes, statuses, notes (`badge_number VARCHAR(20)`, `national_id VARCHAR(20)`, `status_name VARCHAR(40)`, `narrative VARCHAR(1000)`) | Variable-length ASCII storage saves 50% space vs `NVARCHAR` for structured English/alphanumeric fields while preventing unbounded strings. |
| `NVARCHAR(MAX)` | `statements.statement_text` | Witness/victim/suspect s.161 statements can be multi-page narratives and may include **Urdu Unicode script**; `NVARCHAR(MAX)` supports Unicode without artificial length truncation. |
| `DATE` | Calendar-only dates (`from_date`, `to_date`, `start_date`, `end_date`, `issued_on`, `appear_by`, `hearing_date`, `application_date`, `decided_on`, `report_date`) | 3 bytes; avoids midnight-time bugs when comparing leave ranges, summons deadlines, or court dates. |
| `DATETIME2` | Exact legal timestamps (`occurred_at`, `reported_at`, `registered_at`, `arrested_at`, `must_release_by`, `transferred_at`, `logged_at`, `opened_at`, `closed_at`) | Precision needed for the **24-hour magistrate production clock** (CrPC s.61) and exact chain-of-custody ordering; wider date range and better accuracy than legacy `DATETIME`. |
| `DECIMAL(9,6)` | `locations.latitude`, `locations.longitude` | Exact fixed-point coordinates (6 decimal places = ~0.11 meter GPS accuracy in Lahore, e.g., `31.520400, 74.358700`) with zero floating-point rounding drift. |
| **Computed Persisted Columns** | `firs.fir_year AS YEAR(registered_at) PERSISTED`, `custody_records.must_release_by AS DATEADD(HOUR, 24, arrested_at) PERSISTED`, `custody_remands.remand_until AS DATEADD(DAY, days_granted, remand_from) PERSISTED` | Legally derived deadlines cannot drift out of sync with their source timestamp and can be indexed/queried directly! |

## 3.2 Complete 48-Table Entity & Attribute Dictionary

| # | Table (Rows) | Schema File | Key Attributes & Exact SQL Datatypes |
| :-: | :--- | :--- | :--- |
| 1 | `districts` (1) | [32_pakistan_police_structure.sql](../sql/01_schema/32_pakistan_police_structure.sql) | `district_id INT PK`, `district_name VARCHAR(100) UNIQUE`, `province VARCHAR(50)`, `headquarters_city VARCHAR(100)`, `cpo_officer_id INT FK` |
| 2 | `sub_divisions` (4) | [32_pakistan_police_structure.sql](../sql/01_schema/32_pakistan_police_structure.sql) | `sub_division_id INT PK`, `district_id INT FK`, `sub_division_name VARCHAR(100)`, `sdpo_officer_id INT FK` |
| 3 | `police_stations` (10) | [02_police_stations.sql](../sql/01_schema/02_police_stations.sql) + `32` | `station_id INT PK`, `station_name VARCHAR(100) UNIQUE`, `address VARCHAR(255)`, `phone VARCHAR(20)`, `sub_division_id INT FK`, `sho_officer_id INT FK` |
| 4 | `areas` (19) | [07_areas.sql](../sql/01_schema/07_areas.sql) | `area_id INT PK`, `area_name VARCHAR(100)`, `station_id INT FK` |
| 5 | `locations` (30) | [08_locations.sql](../sql/01_schema/08_locations.sql) | `location_id INT PK`, `area_id INT FK`, `address VARCHAR(255)`, `latitude DECIMAL(9,6)`, `longitude DECIMAL(9,6)` |
| 6 | `ranks` (11) | [05b_ranks.sql](../sql/01_schema/05b_ranks.sql) + `32` | `rank_id INT PK`, `rank_name VARCHAR(50) UNIQUE`, `rank_level TINYINT`, `bps_scale TINYINT`, `short_code VARCHAR(15)`, `is_gazetted BIT` |
| 7 | `designations` (14) | [32_pakistan_police_structure.sql](../sql/01_schema/32_pakistan_police_structure.sql) + `35` | `designation_id INT PK`, `designation_name VARCHAR(60) UNIQUE`, `short_code VARCHAR(20) UNIQUE`, `scope_level VARCHAR(20)`, `min_rank_level TINYINT`, `description VARCHAR(255)` |
| 8 | `officers` (56) | [06_officers.sql](../sql/01_schema/06_officers.sql) + `32` | `officer_id INT PK`, `station_id INT FK`, `rank_id INT FK`, `reports_to_officer_id INT FK`, `full_name VARCHAR(100)`, `badge_number VARCHAR(20) UNIQUE`, `duty_status VARCHAR(20) CHECK`, `branch VARCHAR(20) CHECK` |
| 9 | `officer_designations` (67) | [32_pakistan_police_structure.sql](../sql/01_schema/32_pakistan_police_structure.sql) + `35` | `officer_designation_id INT PK`, `officer_id INT FK`, `designation_id INT FK`, `station_id INT FK`, `sub_division_id INT FK`, `district_id INT FK`, `area_id INT FK`, `from_date DATE`, `to_date DATE`, `is_current BIT`, `assigned_by INT FK`, `note VARCHAR(300)` |
| 10 | `station_postings` (34) | [06b_station_postings.sql](../sql/01_schema/06b_station_postings.sql) | `posting_id INT PK`, `officer_id INT FK`, `station_id INT FK`, `post VARCHAR(30)`, `from_date DATE`, `to_date DATE` |
| 11 | `officer_leaves` (2) | [10_officer_leaves.sql](../sql/01_schema/10_officer_leaves.sql) | `leave_id INT PK`, `officer_id INT FK`, `approved_by INT FK`, `from_date DATE`, `to_date DATE`, `reason VARCHAR(255)` (`CHECK from_date <= to_date`) |
| 12 | `roles` (9) | [01_roles.sql](../sql/01_schema/01_roles.sql) | `role_id INT PK`, `role_name VARCHAR(50) UNIQUE`, `description VARCHAR(255)` |
| 13 | `user_accounts` (34) | [09_user_accounts.sql](../sql/01_schema/09_user_accounts.sql) | `user_id INT PK`, `officer_id INT FK`, `role_id INT FK`, `username VARCHAR(50) UNIQUE`, `password_hash VARCHAR(255)`, `is_active BIT` |
| 14 | `permissions` (57) | [35_roles_permissions_matrix.sql](../sql/01_schema/35_roles_permissions_matrix.sql) | `permission_id INT PK`, `code VARCHAR(60) UNIQUE`, `description VARCHAR(255)` |
| 15 | `designation_permissions` (94) | [35_roles_permissions_matrix.sql](../sql/01_schema/35_roles_permissions_matrix.sql) | Composite PK `(designation_id INT FK, permission_id INT FK)` |
| 16 | `crime_categories` (10) | [03_crime_categories.sql](../sql/01_schema/03_crime_categories.sql) + `33` | `category_id INT PK`, `category_name VARCHAR(100) UNIQUE`, `description VARCHAR(255)`, `is_serious BIT`, `min_io_rank_level TINYINT` |
| 17 | `legal_sections` (15) | [24_legal_sections.sql](../sql/01_schema/24_legal_sections.sql) | `section_id INT PK`, `law VARCHAR(10)`, `section_no VARCHAR(15)`, `offence_title VARCHAR(150)`, `is_cognizable BIT`, `is_bailable BIT` |
| 18 | `incident_statuses` (6) | [05_incident_statuses.sql](../sql/01_schema/05_incident_statuses.sql) | `incident_status_id INT PK`, `status_name VARCHAR(40) UNIQUE` |
| 19 | `case_statuses` (19) | [04_case_statuses.sql](../sql/01_schema/04_case_statuses.sql) | `status_id INT PK`, `status_name VARCHAR(40) UNIQUE` |
| 20 | `courts` (3) | [31_courts.sql](../sql/01_schema/31_courts.sql) | `court_id INT PK`, `court_name VARCHAR(100)`, `court_type VARCHAR(20) CHECK`, `city VARCHAR(50)` |
| 21 | `persons` (20) | [11_persons.sql](../sql/01_schema/11_persons.sql) | `person_id INT PK`, `full_name VARCHAR(100)`, `national_id VARCHAR(20) NULL` (filtered unique), `is_placeholder BIT` |
| 22 | `incidents` (339) | [12_incidents.sql](../sql/01_schema/12_incidents.sql) + `33`, `35` | `incident_id INT PK`, `category_id INT FK`, `location_id INT FK`, `station_id INT FK`, `incident_status_id INT FK`, `reported_by INT FK`, `complainant_id INT FK NULL`, `reviewed_by INT FK NULL`, `duplicate_of_incident_id INT FK NULL`, `occurred_at DATETIME2`, `reported_at DATETIME2` (`CHECK occurred_at <= reported_at`), `review_reason VARCHAR(500)`, `reviewed_at DATETIME2`, `complaint_summary VARCHAR(1000)`, `is_cognizable BIT`, `referred_to_magistrate BIT`, `referred_court_id INT FK`, `daily_register_no VARCHAR(30)`, `is_urgent BIT`, `urgent_marked_by INT FK`, `urgent_note VARCHAR(300)`, `urgent_marked_at DATETIME2` |
| 23 | `incident_sections` (320) | [33_case_workflow_extensions.sql](../sql/01_schema/33_case_workflow_extensions.sql) | Composite PK `(incident_id INT FK, section_id INT FK)` |
| 24 | `incident_participants` (17) | [18_incident_participants.sql](../sql/01_schema/18_incident_participants.sql) | `incident_participant_id INT PK`, `incident_id INT FK`, `person_id INT FK`, `role_in_incident VARCHAR(20)` |
| 25 | `firs` (210) | [25_firs.sql](../sql/01_schema/25_firs.sql) + `35` | `fir_id INT PK`, `station_id INT FK`, `incident_id INT FK UNIQUE`, `registered_by INT FK`, `fir_no INT`, `registered_at DATETIME2`, `fir_year INT PERSISTED`, `delay_reason VARCHAR(300)`, `narrative VARCHAR(1000)`, `register_recorded_by INT FK`, `register_recorded_at DATETIME2`, `register_book_no VARCHAR(30)` (`UNIQUE (station_id, fir_year, fir_no)`) |
| 26 | `fir_sections` (210) | [26_fir_sections.sql](../sql/01_schema/26_fir_sections.sql) | Composite PK `(fir_id INT FK, section_id INT FK)` |
| 27 | `cases` (210) | [13_cases.sql](../sql/01_schema/13_cases.sql) + `33` | `case_id INT PK`, `status_id INT FK`, `created_by INT FK`, `opened_at DATETIME2`, `closed_at DATETIME2 NULL`, `closure_outcome VARCHAR(30) NULL`, `priority VARCHAR(20) CHECK`, `sho_officer_id INT FK NULL` |
| 28 | `case_incidents` (212) | [14_case_incidents.sql](../sql/01_schema/14_case_incidents.sql) | Composite PK `(case_id INT FK, incident_id INT FK)`, `link_type VARCHAR(20) CHECK ('Original','Duplicate','Related')` |
| 29 | `case_assignments` (185) | [15_case_assignments.sql](../sql/01_schema/15_case_assignments.sql) | `assignment_id INT PK`, `case_id INT FK`, `officer_id INT FK`, `assigned_by INT FK`, `leave_id INT FK NULL`, `assignment_type VARCHAR(20) CHECK ('Primary','Support','Temporary Cover')`, `start_date DATE`, `end_date DATE NULL` |
| 30 | `investigation_updates` (233) | [17_investigation_updates.sql](../sql/01_schema/17_investigation_updates.sql) | `update_id INT PK`, `case_id INT FK`, `officer_id INT FK`, `old_status_id INT FK NULL`, `new_status_id INT FK NULL`, `update_note VARCHAR(1000)`, `updated_at DATETIME2` |
| 31 | `case_relationships` (2) | [16_case_relationships.sql](../sql/01_schema/16_case_relationships.sql) | `relationship_id INT PK`, `case_id_1 INT FK`, `case_id_2 INT FK` (`CHECK case_id_1 < case_id_2`), `identified_by INT FK`, `approved_by INT FK NULL`, `relationship_type VARCHAR(30)`, `relationship_status VARCHAR(20)`, `reason VARCHAR(500)` |
| 32 | `case_links` (3) | [34_bail_links_teams.sql](../sql/01_schema/34_bail_links_teams.sql) | `link_id INT PK`, `case_id_1 INT FK`, `case_id_2 INT FK` (`CHECK case_id_1 < case_id_2`), `link_type VARCHAR(40)`, `coordination_note VARCHAR(500)`, `linked_by INT FK`, `approved_by INT FK NULL`, `status VARCHAR(20)`, `linked_at DATETIME2` |
| 33 | `case_teams` (3) | [34_bail_links_teams.sql](../sql/01_schema/34_bail_links_teams.sql) | `team_member_id INT PK`, `case_id INT FK`, `officer_id INT FK`, `team_role VARCHAR(40)`, `team_type VARCHAR(20)`, `sho_approved_by INT FK`, `sp_approved_by INT FK`, `formed_at DATETIME2`, `ended_at DATETIME2 NULL`, `is_current BIT`, `note VARCHAR(300)` |
| 34 | `case_participants` (296) | [19_case_participants.sql](../sql/01_schema/19_case_participants.sql) | `participant_id INT PK`, `case_id INT FK`, `person_id INT FK`, `role_in_case VARCHAR(20)` (`UNIQUE (participant_id, role_in_case)` supports supertype/subtype FKs!) |
| 35 | `suspect_details` (7) | [21_suspect_details.sql](../sql/01_schema/21_suspect_details.sql) | `participant_id INT PK`, `role_in_case VARCHAR(20) CHECK = 'Suspect'`, `alias VARCHAR(100)`, `suspect_status VARCHAR(20)` (Composite FK guarantees only `Suspect` rows exist here!) |
| 36 | `statements` (10) | [22_statements.sql](../sql/01_schema/22_statements.sql) + `33` | `statement_id INT PK`, `participant_id INT FK`, `recorded_by INT FK`, `statement_text NVARCHAR(MAX)`, `recorded_at DATETIME2`, `section_ref VARCHAR(20)`, `summary VARCHAR(500)` |
| 37 | `summons` (5) | [27_summons.sql](../sql/01_schema/27_summons.sql) | `summons_id INT PK`, `participant_id INT FK`, `issued_by INT FK`, `issued_on DATE`, `appear_by DATE`, `reason VARCHAR(300)`, `status VARCHAR(20)`, `appeared_on DATE NULL`, `note VARCHAR(300)` |
| 38 | `custody_records` (3) | [28_custody_records.sql](../sql/01_schema/28_custody_records.sql) + `35` | `custody_id INT PK`, `participant_id INT FK`, `role_in_case VARCHAR(20) CHECK = 'Suspect'`, `arrested_by INT FK`, `station_id INT FK`, `arrested_at DATETIME2`, `must_release_by DATETIME2 PERSISTED`, `grounds VARCHAR(300)`, `status VARCHAR(30)`, `ended_at DATETIME2`, `ended_by INT FK`, `end_note VARCHAR(300)`, `produced_before_magistrate_at DATETIME2`, `produced_by INT FK`, `production_court_id INT FK`, `production_note VARCHAR(300)` |
| 39 | `custody_remands` (1) | [29_custody_remands.sql](../sql/01_schema/29_custody_remands.sql) + `31` | `remand_id INT PK`, `custody_id INT FK`, `remand_from DATETIME2`, `days_granted INT CHECK (1..15)`, `remand_until DATETIME2 PERSISTED`, `magistrate VARCHAR(100)`, `order_note VARCHAR(300)`, `recorded_by INT FK`, `recorded_at DATETIME2`, `court_id INT FK` |
| 40 | `bail_records` (4) | [34_bail_links_teams.sql](../sql/01_schema/34_bail_links_teams.sql) | `bail_id INT PK`, `case_id INT FK`, `participant_id INT FK`, `role_in_case VARCHAR(20) CHECK = 'Suspect'`, `bail_type VARCHAR(20) CHECK ('Pre-arrest','Post-arrest')`, `court_id INT FK`, `application_date DATE`, `decision VARCHAR(20) CHECK ('Pending','Granted','Rejected')`, `decided_on DATE NULL`, `conditions_note VARCHAR(500)`, `recorded_by INT FK`, `recorded_at DATETIME2` |
| 41 | `final_reports` (21) | [30_final_reports.sql](../sql/01_schema/30_final_reports.sql) + `31`, `33`, `35` | `report_id INT PK`, `case_id INT FK`, `report_type VARCHAR(50)`, `prepared_by INT FK`, `prepared_at DATETIME2`, `summary VARCHAR(1000)`, `forwarded_by INT FK`, `forwarded_at DATETIME2`, `checked_by INT FK`, `checked_at DATETIME2`, `approved_by INT FK`, `approved_at DATETIME2`, `magistrate_decision VARCHAR(10)`, `decided_on DATE`, `decision_note VARCHAR(300)`, `is_current BIT`, `court_id INT FK` |
| 42 | `court_hearings` (3) | [31_courts.sql](../sql/01_schema/31_courts.sql) | `hearing_id INT PK`, `case_id INT FK`, `court_id INT FK`, `hearing_date DATE`, `purpose VARCHAR(20)`, `status VARCHAR(20)`, `outcome_note VARCHAR(300)`, `scheduled_by INT FK`, `previous_hearing_id INT FK NULL`, `created_at DATETIME2` |
| 43 | `evidence` (12) | [20_evidence.sql](../sql/01_schema/20_evidence.sql) | `evidence_id INT PK`, `case_id INT FK`, `collected_by INT FK`, `collected_location_id INT FK NULL`, `current_holder_id INT FK`, `description VARCHAR(500)`, `collected_at DATETIME2`, `disposition_status VARCHAR(20) CHECK` |
| 44 | `evidence_transfers` (18) | [23_evidence_transfers.sql](../sql/01_schema/23_evidence_transfers.sql) | `transfer_id INT PK`, `evidence_id INT FK`, `from_officer_id INT FK`, `to_officer_id INT FK`, `authorized_by INT FK NULL`, `transferred_at DATETIME2`, `reason VARCHAR(255)` |
| 45 | `beat_reports` (6) | [35_roles_permissions_matrix.sql](../sql/01_schema/35_roles_permissions_matrix.sql) | `report_id INT PK`, `area_id INT FK`, `station_id INT FK`, `officer_id INT FK`, `report_date DATE`, `patrol_summary VARCHAR(1000)`, `risk_level VARCHAR(15) CHECK`, `created_at DATETIME2` |
| 46 | `case_property_records` (8) | [35_roles_permissions_matrix.sql](../sql/01_schema/35_roles_permissions_matrix.sql) | `property_id INT PK`, `station_id INT FK`, `case_id INT FK NULL`, `item_description VARCHAR(400)`, `quantity INT`, `property_type VARCHAR(30)`, `malkhana_no VARCHAR(40)`, `recorded_by INT FK`, `recorded_at DATETIME2`, `status VARCHAR(30)` |
| 47 | `duty_handover_notes` (4) | [35_roles_permissions_matrix.sql](../sql/01_schema/35_roles_permissions_matrix.sql) | `handover_id INT PK`, `station_id INT FK`, `shift_name VARCHAR(20)`, `officer_id INT FK`, `note VARCHAR(1000)`, `created_at DATETIME2` |
| 48 | `audit_logs` (3) | [99_audit_logs.sql](../sql/01_schema/99_audit_logs.sql) | `log_id INT PK`, `user_id INT FK NULL`, `action VARCHAR(50)`, `table_name VARCHAR(128)`, `record_id INT`, `logged_at DATETIME2` |

---

# Lesson 4: Views — Where, How & Why (All 29 Views)

## 4.1 Why Views Are Essential in CaseVault
1. **Complex Multi-Table Join Abstraction:** A single case overview requires joining `cases`, `case_statuses`, `case_incidents`, `incidents`, `firs`, `crime_categories`, `police_stations`, `sub_divisions`, `districts`, `officers`, and `case_assignments`. Putting this in `v_case_overview` keeps the API and reports clean and guarantees every screen computes the exact same columns.
2. **Live Legal Clocks & Advisory Flags:** `v_custody_status` dynamically computes `hours_held`, `hours_left`, and `deadline_state` (`OVERDUE`, `EXPIRING SOON`, `OK`) against `SYSDATETIME()`; `v_system_flags` aggregates all 5 compliance alerts (late FIR, >24h custody without magistrate order, >15d remand, overdue summons, overloaded IO) and names the exact designation that must act.
3. **Security / Column Hiding:** `v_auditor_activity` lets `r_auditor` inspect who did what without ever granting `SELECT` on `user_accounts` (so `password_hash` stays invisible).
4. **Powering Reports & Analytics:** Reports (`workload.js` → `v_officer_workload`, `evidence.js` → `v_evidence_custody_chain`) and dashboards read directly from curated views.

## 4.2 Complete Catalog of All 29 Views

| SQL File | View Name | Purpose / Computed Logic | Where Used (API / Reports / UI) |
| :--- | :--- | :--- | :--- |
| [views_a.sql](../sql/03_logic/views_a.sql) | `v_cases_needing_cover` | Active cases whose Primary IO is currently on leave without temporary cover. | SHO dashboard & cover planning |
| [views_a.sql](../sql/03_logic/views_a.sql) | `v_officer_workload` | Per-officer counts of `open_cases`, `primary_cases`, `support_cases`, `cover_cases`. | **Report 2** (`workload.js`), SHO/SDPO dashboards |
| [views_a.sql](../sql/03_logic/views_a.sql) | `v_auditor_activity` | Audit trail joining `audit_logs` + `user_accounts.username` (hiding `password_hash`). | `GET /api/audit`, Auditor & CPO dashboards |
| [views_analytics_a.sql](../sql/03_logic/views_analytics_a.sql) | `v_analytics_cases_by_status` | Aggregate case counts per status. | Analytics & command KPIs |
| [views_analytics_a.sql](../sql/03_logic/views_analytics_a.sql) | `v_analytics_cases_per_month` | Monthly case openings trend. | District analytics trend charts |
| [views_analytics_a.sql](../sql/03_logic/views_analytics_a.sql) | `v_analytics_incidents_by_category` | Incident counts per crime category. | Category breakdown charts |
| [views_analytics_a.sql](../sql/03_logic/views_analytics_a.sql) | `v_analytics_evidence_by_disposition` | Evidence items grouped by disposition status. | Evidence Custodian & command overview |
| [views_analytics_a.sql](../sql/03_logic/views_analytics_a.sql) | `v_analytics_cases_by_station` | Open vs closed case counts by police station. | Station comparison tables |
| [views_analytics_a.sql](../sql/03_logic/views_analytics_a.sql) | `v_analytics_kpis` | Single-row summary KPI metrics across the database. | Command KPI tiles |
| [views_b.sql](../sql/03_logic/views_b.sql) | `v_open_cases_by_station` | All non-closed cases with station, category, and primary IO. | Station operational lists |
| [views_b.sql](../sql/03_logic/views_b.sql) | `v_case_timeline` | Chronological case diary (`investigation_updates`) with old/new status names and officer name. | `GET /api/cases/:id` (CaseDetail timeline tab) |
| [views_b.sql](../sql/03_logic/views_b.sql) | `v_unassigned_cases` | Open cases with zero active Primary/Support IO assignments. | SHO Dashboard "Unassigned Cases" queue |
| [views_b.sql](../sql/03_logic/views_b.sql) | `v_similar_incident_candidates` | Pairs of incidents with same category & area within a close time window to help SHO spot duplicates. | Duplicate review assistance |
| [views_c.sql](../sql/03_logic/views_c.sql) | `v_evidence_custody_chain` | Full numbered handover chain (`ROW_NUMBER()`) per evidence item, including untransferred items (`LEFT JOIN`). | **Report 3** (`evidence.js`), `GET /api/cases/:id` |
| [views_c.sql](../sql/03_logic/views_c.sql) | `v_persons_in_multiple_cases` | Repeat suspects/witnesses appearing in 2+ cases (helps detect gangs & serial offenders). | Case linking & IO coordination |
| [views_fir_b.sql](../sql/03_logic/views_fir_b.sql) | `v_fir_register` | Official s.154 FIR Register with `fir_no/fir_year`, aggregated PPC/CrPC sections (`STRING_AGG`), cognizable/bailable flags, delay reason, and Moharrir book entry. | `GET /api/fir`, [Firs.jsx](../report_app/client/src/pages/Firs.jsx) |
| [views_fir_b.sql](../sql/03_logic/views_fir_b.sql) | `v_daily_register` | Official s.155 Roznamcha / Daily Register for non-cognizable complaints referred to Magistrate. | `GET /api/register`, [Lists.jsx](../report_app/client/src/pages/Lists.jsx) |
| [views_summons_b.sql](../sql/03_logic/views_summons_b.sql) | `v_summons_count` | Per-participant count of summons issued, appeared, and no-shows. | `GET /api/summons` & CaseDetail Summons tab |
| [views_custody_b.sql](../sql/03_logic/views_custody_b.sql) | `v_custody_status` | Live 24-hour CrPC s.61 & 15-day s.167 remand deadlines, `hours_held`, `hours_left`, and `deadline_state`. | `GET /api/custody`, CDO Lock-Up Board, SHO/IO Dashboards |
| [views_final_reports_b.sql](../sql/03_logic/views_final_reports_b.sql) | `v_final_reports` | Full s.173 challan/untraced/cancellation approval chain (IO → SHO → SDPO → SP → Magistrate). | `GET /api/cases/:id`, SHO/SDPO/SP Dashboards |
| [views_courts_b.sql](../sql/03_logic/views_courts_b.sql) | `v_court_calendar` | Upcoming and completed court hearings with `days_until` and court type. | `GET /api/court`, IO & SHO Court Calendar |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_district_hierarchy` | Lahore District → 4 Sub-Divisions (SDPO) → 10 Police Stations (SHO) hierarchy. | Admin & District overview |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_officer_directory` | Every officer's rank, current designation(s), branch, station, sub-division, district, duty status, and open case count. | `GET /api/officers`, `GET /api/lookups`, Officers page |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_case_overview` | Master Pakistani case view joining FIR, sections, cognizable/bailable flags, priority, SHO, Primary IO, station, sub-division, district. | `GET /api/cases`, `GET /api/cases/:id`, scoping across `api.js` |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_bail_register` | All pre-arrest & post-arrest bail applications and recorded court outcomes. | `GET /api/bail`, `GET /api/cases/:id/bail` |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_statements_s161` | s.161 statements with participant name, role, recording IO, and summary. | `GET /api/cases/:id/statements` |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_case_teams` | Specialized teams & JIT memberships with both SHO and SP approver names. | `GET /api/cases/:id/teams` |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_system_flags` | Live advisory alerts (late FIR, >24h custody, >15d remand, overdue summons, IO overloaded) naming the responsible designation. | `GET /api/flags`, System Flags page & Dashboards |
| [views_pakistan_b.sql](../sql/03_logic/views_pakistan_b.sql) | `v_lahore_hotspots` | Incident density grouped by location coordinates (`latitude`, `longitude`), area, station, and category. | `GET /api/hotspots`, [Analytics.jsx](../report_app/client/src/pages/Analytics.jsx) |

---

# Lesson 5: Indexes — Where, How & Why (All 24 Custom Indexes)

## 5.1 Why Indexes Matter in SQL Server
- **Every table has a Clustered Index** automatically created on its `PRIMARY KEY` (physically orders data pages by PK).
- **SQL Server does NOT automatically index Foreign Key columns!** Without non-clustered indexes on FK columns, joining `evidence_transfers` to `evidence` or filtering `officers` by `station_id` causes expensive **Clustered Index Scans**.
- **Covering Indexes (`INCLUDE`)** store extra non-key columns in the B-tree leaf pages so SQL Server answers queries with an **Index Seek alone** (zero bookmark/key lookups).
- **Filtered Unique Indexes (`WHERE ...`)** are a superpower in CaseVault: they enforce *conditional* legal uniqueness rules at the storage-engine level (e.g., *"only ONE active Primary IO per case, while keeping unlimited historical completed assignments"*).

## 5.2 Complete Catalog of All 24 Custom Non-Clustered Indexes

### A. Performance & Covering Indexes (13 Indexes)

| Index Name | Table | Key Columns | `INCLUDE` Columns | Source File | Why It Exists (Query Accelerated) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `idx_officers_station_status` | `officers` | `(station_id, duty_status)` | — | [indexes_a.sql](../sql/04_queries/indexes_a.sql) | Station-scoped officer lists & `v_officer_workload` (Report 2). |
| `idx_officer_leaves_dates` | `officer_leaves` | `(from_date, to_date)` | `(officer_id)` | [indexes_a.sql](../sql/04_queries/indexes_a.sql) | Covering index for date-range leave checks (`v_cases_needing_cover`). |
| `idx_audit_logs_table_record` | `audit_logs` | `(table_name, record_id)` | `(action, logged_at)` | [indexes_a.sql](../sql/04_queries/indexes_a.sql) | Instant covering lookup of full audit history for one case or evidence item. |
| `idx_audit_logs_logged_at` | `audit_logs` | `(logged_at DESC)` | — | [indexes_a.sql](../sql/04_queries/indexes_a.sql) | `TOP 300 ... ORDER BY logged_at DESC` on Auditor screen (`v_auditor_activity`). |
| `idx_locations_area` | `locations` | `(area_id)` | — | [indexes_a.sql](../sql/04_queries/indexes_a.sql) | Indexes FK `area_id` for Lahore hotspot & station joins. |
| `idx_evidence_transfers_evidence_time` | `evidence_transfers` | `(evidence_id, transferred_at)` | `(from_officer_id, to_officer_id)` | [indexes_c.sql](../sql/04_queries/indexes_c.sql) | Covering index for chronological chain of custody (`v_evidence_custody_chain`, Report 3). |
| `idx_evidence_case_disposition` | `evidence` | `(case_id, disposition_status)` | — | [indexes_c.sql](../sql/04_queries/indexes_c.sql) | Accelerates `fn_case_has_open_evidence` during case closure & Report 3 case filter. |
| `idx_case_participants_person` | `case_participants` | `(person_id)` | `(case_id, role_in_case)` | [indexes_c.sql](../sql/04_queries/indexes_c.sql) | Covering index for `v_persons_in_multiple_cases` (repeat suspect detection). |
| `ix_summons_participant` | `summons` | `(participant_id)` | — | [27_summons.sql](../sql/01_schema/27_summons.sql) | Fast lookup of summons count per participant (`v_summons_count`). |
| `ix_remands_custody` | `custody_remands` | `(custody_id)` | — | [29_custody_remands.sql](../sql/01_schema/29_custody_remands.sql) | Fast sum of granted remand days for the 15-day CrPC s.167 check. |
| `ix_hearings_case` | `court_hearings` | `(case_id, hearing_date)` | — | [31_courts.sql](../sql/01_schema/31_courts.sql) | Ordered court calendar lookup per case. |
| `ix_officer_designations_lookup` | `officer_designations` | `(designation_id, is_current, station_id, sub_division_id, district_id)` | — | [32_pakistan_police_structure.sql](../sql/01_schema/32_pakistan_police_structure.sql) | Powers `dbo.fn_officer_can()` permission & scope evaluation on every API call. |
| `ix_bail_records_case` | `bail_records` | `(case_id, participant_id)` | — | [34_bail_links_teams.sql](../sql/01_schema/34_bail_links_teams.sql) | Fast retrieval of bail history per case and accused. |

### B. Unique & Filtered Unique Business-Rule Indexes (11 Indexes)

| Index Name | Table | Key Columns | `WHERE` Filter | Source File | Business Rule Enforced by the Index |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `uq_officer_leaves_officer_from` | `officer_leaves` | `(officer_id, from_date)` | *(unfiltered)* | [indexes_a.sql](../sql/04_queries/indexes_a.sql) | One officer cannot have two leave records starting on the same date. |
| `uq_persons_national_id` | `persons` | `(national_id)` | `national_id IS NOT NULL` | [11_persons.sql](../sql/01_schema/11_persons.sql) | CNIC must be unique when provided, while allowing multiple unknown/anonymous persons (`NULL`). |
| `uq_case_incidents_one_original` | `case_incidents` | `(case_id)` | `link_type = 'Original'` | [14_case_incidents.sql](../sql/01_schema/14_case_incidents.sql) | Every case has at most **one** Original incident (plus any number of linked duplicates). |
| `uq_case_assignments_one_active_primary` | `case_assignments` | `(case_id)` | `assignment_type='Primary' AND end_date IS NULL` | [15_case_assignments.sql](../sql/01_schema/15_case_assignments.sql) | Only **one active Primary IO** per case at a time, while preserving full reassignment history. |
| `uq_case_assignments_one_active_per_officer` | `case_assignments` | `(case_id, officer_id)` | `end_date IS NULL` | [15_case_assignments.sql](../sql/01_schema/15_case_assignments.sql) | Same officer cannot hold two simultaneous open assignments on the same case. |
| `ux_station_postings_one_current_sho` | `station_postings` | `(station_id)` | `post='SHO' AND to_date IS NULL` | [06b_station_postings.sql](../sql/01_schema/06b_station_postings.sql) | Each police station can have only **one current SHO** at a time. |
| `ux_custody_one_active` | `custody_records` | `(participant_id)` | `status = 'In Custody'` | [28_custody_records.sql](../sql/01_schema/28_custody_records.sql) | A suspect cannot be booked into police lock-up twice simultaneously. |
| `ux_final_reports_one_live` | `final_reports` | `(case_id)` | `is_current=1 AND magistrate_decision<>'Rejected'` | [30_final_reports.sql](../sql/01_schema/30_final_reports.sql) | Only **one live non-rejected s.173 Final Report** per case; rejected/old reports remain as history. |
| `ux_ranks_short_code` | `ranks` | `(short_code)` | `short_code IS NOT NULL` | [32_pakistan_police_structure.sql](../sql/01_schema/32_pakistan_police_structure.sql) | Unique rank abbreviations (`Const`, `HC`, `ASI`, `SI`, `Insp`, `DSP`, `SP`, `SSP`, `DIG`, `Addl IG`, `IG`). |
| `ux_case_teams_active_member` | `case_teams` | `(case_id, officer_id)` | `is_current = 1` | [34_bail_links_teams.sql](../sql/01_schema/34_bail_links_teams.sql) | Prevents duplicate active JIT/team membership for the same officer on a case. |
| `ux_officer_designations_one_current_per_post` | `officer_designations` | `(officer_id, designation_id)` | `is_current = 1` | [35_roles_permissions_matrix.sql](../sql/01_schema/35_roles_permissions_matrix.sql) | Allows **multi-position officers** (e.g., Front Desk + Moharrir simultaneously) while blocking duplicate current rows for the *same* position! |

> [!TIP]
> [test_indexes_a.sql](../sql/06_tests/test_indexes_a.sql) verifies that SQL Server's optimizer actually picks these indexes and tests their uniqueness guarantees.

---

# Lesson 6: Triggers — Where, How & Why (All 32 Triggers)

## 6.1 Why Triggers Are Required (Defense-in-Depth)
Stored procedures enforce workflow rules for app users, **but triggers guard the tables themselves** — even if a DBA or bug runs raw `INSERT`/`UPDATE`/`DELETE` statements directly on a table:
- **`INSTEAD OF DELETE / UPDATE` (11 triggers):** Guarantee **legal immutability** — FIRs, s.161 statements, evidence, chain-of-custody transfers, bail records, officer designation histories, case links, case teams, and audit logs can *never* be deleted or tampered with.
- **`INSTEAD OF INSERT` (1 trigger):** Validates evidence handovers before the row is written (`trg_evidence_transfers_validate`).
- **`AFTER INSERT / UPDATE` (20 triggers):** Enforce cross-table invariants (chain of command, status state machine, 15-day remand cap, no self-approval of final reports, automatic `evidence.current_holder_id` updates, and automatic audit logging).

## 6.2 Complete Catalog of All 32 Triggers

| SQL File | Trigger Name | Table | Timing & Events | Rule Enforced |
| :--- | :--- | :--- | :--- | :--- |
| [triggers_a.sql](../sql/03_logic/triggers_a.sql) | `trg_audit_logs_block_update` | `audit_logs` | `INSTEAD OF UPDATE` | Audit log is append-only; rows cannot be modified. |
| [triggers_a.sql](../sql/03_logic/triggers_a.sql) | `trg_audit_logs_block_delete` | `audit_logs` | `INSTEAD OF DELETE` | Audit log rows can never be erased. |
| [triggers_a_after_merge.sql](../sql/03_logic/triggers_a_after_merge.sql) | `trg_cases_audit_status` | `cases` | `AFTER UPDATE` | Automatically writes `CASE_STATUS_CHANGED` into `audit_logs` whenever `status_id` changes (reads `SESSION_CONTEXT('user_id')`). |
| [triggers_a_after_merge.sql](../sql/03_logic/triggers_a_after_merge.sql) | `trg_evidence_transfers_audit` | `evidence_transfers` | `AFTER INSERT` | Automatically writes `EVIDENCE_TRANSFERRED` into `audit_logs` on every custody handover. |
| [triggers_b.sql](../sql/03_logic/triggers_b.sql) | `trg_incidents_duplicate_rules` | `incidents` | `AFTER INSERT, UPDATE` | Duplicate incidents must reference an existing non-duplicate parent incident (no chains, no self-duplicate). |
| [triggers_b.sql](../sql/03_logic/triggers_b.sql) | `trg_case_incidents_no_case_for_duplicate` | `case_incidents` | `AFTER INSERT, UPDATE` | A duplicate incident cannot open a brand-new case as `'Original'`. |
| [triggers_b.sql](../sql/03_logic/triggers_b.sql) | `trg_cases_status_transition` | `cases` | `AFTER UPDATE` | Enforces valid case status transitions; closing requires `closed_at`, `closure_outcome`, accepted final report, and zero open evidence (`fn_case_has_open_evidence`). |
| [triggers_b.sql](../sql/03_logic/triggers_b.sql) | `trg_case_assignments_active_officer` | `case_assignments` | `AFTER INSERT, UPDATE` | Only `Active` officers can be assigned; enforces rank floor (ASI+ generally, SI+ for serious crimes). |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_evidence_transfers_validate` | `evidence_transfers` | `INSTEAD OF INSERT` | Verifies sender is `current_holder_id`, receiver is `Active`, evidence is not Returned/Destroyed, and requires SHO/senior authorization if holder is On Leave/Suspended. |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_evidence_transfers_set_holder` | `evidence_transfers` | `AFTER INSERT` | Atomically updates `evidence.current_holder_id = to_officer_id` after a valid transfer. |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_evidence_holder_guard` | `evidence` | `AFTER UPDATE` | Blocks direct manual edits to `evidence.current_holder_id` outside an `evidence_transfers` insert (prevents breaking chain of custody!). |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_evidence_block_delete` | `evidence` | `INSTEAD OF DELETE` | Physical evidence records can never be deleted (use `disposition_status = 'Destroyed'` or `'Returned'`). |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_evidence_transfers_block_delete` | `evidence_transfers` | `INSTEAD OF DELETE` | Custody handover history cannot be deleted. |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_evidence_transfers_block_update` | `evidence_transfers` | `INSTEAD OF UPDATE` | Custody handover history cannot be altered. |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_statements_block_delete` | `statements` | `INSTEAD OF DELETE` | Recorded s.161 statements cannot be deleted. |
| [triggers_c.sql](../sql/03_logic/triggers_c.sql) | `trg_statements_block_update` | `statements` | `INSTEAD OF UPDATE` | Recorded s.161 statements cannot be altered (record a supplementary statement instead). |
| [triggers_ranks.sql](../sql/03_logic/triggers_ranks.sql) | `trg_officers_chain_of_command` | `officers` | `AFTER INSERT, UPDATE` | An officer's `reports_to_officer_id` must have a strictly higher rank level (no cycles, no junior commanding senior). |
| [triggers_ranks.sql](../sql/03_logic/triggers_ranks.sql) | `trg_station_postings_rules` | `station_postings` | `AFTER INSERT, UPDATE` | Validates SHO rank (>= SI) and valid posting date ranges. |
| [triggers_firs.sql](../sql/03_logic/triggers_firs.sql) | `trg_firs_rules` | `firs` | `AFTER INSERT, UPDATE` | Ensures FIRs belong to cognizable incidents and enforces late-FIR `delay_reason` rule. |
| [triggers_summons.sql](../sql/03_logic/triggers_summons.sql) | `trg_summons_rules` | `summons` | `AFTER INSERT, UPDATE` | Enforces `appear_by >= issued_on` and valid outcome date rules. |
| [triggers_custody.sql](../sql/03_logic/triggers_custody.sql) | `trg_custody_rules` | `custody_records` | `AFTER INSERT, UPDATE` | Enforces suspect-only custody, valid end timestamps, and release/judicial transfer state rules. |
| [triggers_custody.sql](../sql/03_logic/triggers_custody.sql) | `trg_custody_remands_rules` | `custody_remands` | `AFTER INSERT, UPDATE` | Enforces **CrPC s.167 maximum 15 days total physical remand** across all remand extensions for one custody spell! |
| [triggers_final_reports.sql](../sql/03_logic/triggers_final_reports.sql) | `trg_final_reports_rules` | `final_reports` | `AFTER INSERT, UPDATE` | Blocks self-review (`checked_by <> prepared_by`, `approved_by <> prepared_by`) and enforces magistrate decision chronology. |
| [triggers_courts.sql](../sql/03_logic/triggers_courts.sql) | `trg_court_hearings_rules` | `court_hearings` | `AFTER INSERT, UPDATE` | Validates adjournment chains (`previous_hearing_id`) and hearing outcome rules. |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_firs_block_delete` | `firs` | `INSTEAD OF DELETE` | **An FIR can never be deleted** (CrPC s.154 statutory permanence). |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_officer_designations_block_delete` | `officer_designations` | `INSTEAD OF DELETE` | Posting/designation history is never deleted (set `is_current = 0, to_date = ...`). |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_officer_designations_rules` | `officer_designations` | `AFTER INSERT, UPDATE` | Enforces minimum rank for each position (e.g., SHO >= SI, IO >= ASI, SDPO >= DSP) and valid `from_date <= to_date`. |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_bail_records_block_delete` | `bail_records` | `INSTEAD OF DELETE` | Bail records are permanent court history. |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_bail_records_rules` | `bail_records` | `AFTER INSERT, UPDATE` | Ensures `decided_on >= application_date` and requires `decided_on` when decision is Granted/Rejected. |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_case_teams_block_delete` | `case_teams` | `INSTEAD OF DELETE` | JIT/team membership history cannot be deleted. |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_case_teams_rules` | `case_teams` | `AFTER INSERT, UPDATE` | Enforces High/Critical case priority and dual SHO + SP-level approval for JIT/specialized teams. |
| [triggers_pakistan_b.sql](../sql/03_logic/triggers_pakistan_b.sql) | `trg_case_links_block_delete` | `case_links` | `INSTEAD OF DELETE` | IO coordination links between related cases cannot be deleted (separate FIRs are linked, never merged). |

---

# Lesson 7: Stored Procedures & Functions — Where, How & Why

## 7.1 Why Functions & Stored Procedures Drive CaseVault
- **Single Source of Truth for Authorization:** `dbo.fn_officer_can(@officer_id, @permission_code)` lives in SQL Server. Both the Express API middleware `can(code)` in [api.js](../report_app/api.js) AND every write stored procedure call this exact function — zero permission drift between DB, API, and UI!
- **Atomic Transactions:** Every write procedure uses `SET XACT_ABORT ON; BEGIN TRY ... BEGIN TRANSACTION ... COMMIT TRANSACTION; END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; THROW; END CATCH;`. For example, `sp_review_incident` creates the FIR, attaches legal sections, creates the Case, links `case_incidents`, copies participants, updates the incident status, and logs an audit entry all as **one atomic unit**.
- **Structured Business Error Codes (`50001`–`50399`):** Procedures throw numbered domain errors (e.g., `50350`–`50399` for Punjab Police hierarchy & RBAC violations). [api.js](../report_app/api.js) automatically translates SQL errors `>= 50000` into clean HTTP `400` / `403` JSON responses `{ error, code }`.

## 7.2 All 14 User-Defined Functions

| SQL File | Function Name | Purpose |
| :--- | :--- | :--- |
| [functions_a.sql](../sql/03_logic/functions_a.sql) | `fn_is_sho_or_above` | Returns `1` if an officer holds SHO or higher command authority. |
| [functions_b.sql](../sql/03_logic/functions_b.sql) | `fn_has_active_assignment` | Returns `1` if `@officer_id` has an active assignment (`end_date IS NULL` or future) on `@case_id`. |
| [functions_c.sql](../sql/03_logic/functions_c.sql) | `fn_case_has_open_evidence` | Returns `1` if `@case_id` still has evidence `'In Custody'` or `'In Lab'` (blocks premature closure). |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_officer_rank_level` | Returns `ranks.rank_level` (1..11) for an officer. |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_officer_designation` | Returns the officer's current primary designation `short_code`. |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_is_reporting_officer` | Checks whether officer is an active Front Desk / Moharrir / Duty Officer. |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_is_sdpo_or_above` | Checks DSP / SDPO or higher gazetted rank/designation. |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_is_sp_or_above` | Checks SP Investigation / SP Operations / DPO / CPO authority. |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_case_is_cognizable` | Derives cognizable flag (`BIT`) from the case's `fir_sections` → `legal_sections` (never from complaint title). |
| [functions_pakistan_b.sql](../sql/03_logic/functions_pakistan_b.sql) | `fn_case_is_bailable` | Derives bailable flag (`BIT`) from `fir_sections` → `legal_sections` (`0` if any attached section is non-bailable). |
| [functions_permissions_b.sql](../sql/03_logic/functions_permissions_b.sql) | `fn_case_station_id` | Resolves the owning `station_id` of any case via its Original incident. |
| [functions_permissions_b.sql](../sql/03_logic/functions_permissions_b.sql) | `fn_officer_can` | **Core RBAC engine:** returns `1` iff officer is `Active`, holds a current designation in `officer_designations` granting `@permission_code` via `designation_permissions`, and meets `designations.min_rank_level`. |
| [functions_permissions_b.sql](../sql/03_logic/functions_permissions_b.sql) | `fn_officer_in_scope` | Verifies whether `@officer_id` has geographical jurisdiction (Station, Sub-Division, or District) over `@target_station_id`. |
| [functions_permissions_b.sql](../sql/03_logic/functions_permissions_b.sql) | `fn_officer_can_in_station` | Combines `fn_officer_can` + `fn_officer_in_scope` in one check. |

## 7.3 All 53 Stored Procedures (Grouped by File)

| SQL File | Procedures (Count) | Key Responsibilities & API Endpoints |
| :--- | :--- | :--- |
| [procedures_a.sql](../sql/03_logic/procedures_a.sql) | `sp_write_audit` (1) | Central audit writer inserting `(user_id, action, table_name, record_id, SYSDATETIME())` into `audit_logs`. |
| [procedures_a_leave.sql](../sql/03_logic/procedures_a_leave.sql) | `sp_start_leave_cover`, `sp_end_leave` (2) | Marks officer `On Leave`, assigns `Temporary Cover` IO on all open Primary cases atomically, and restores officer to `Active` on return (`POST /api/officers/:id/leave`, `.../leave/end`). |
| [procedures_b.sql](../sql/03_logic/procedures_b.sql) | `sp_review_incident`, `sp_mark_duplicate`, `sp_assign_officer`, `sp_add_fir_section`, `sp_link_related_cases`, `sp_change_case_status` (6) | Core case lifecycle: SHO reviews incident → registers s.154 FIR & opens Case; assigns IO with rank check; adds PPC sections; links related cases; advances or closes/reopens cases. |
| [procedures_c.sql](../sql/03_logic/procedures_c.sql) | `sp_add_evidence`, `sp_transfer_evidence`, `sp_record_statement`, `sp_set_evidence_disposition`, `sp_move_held_evidence` (5) | Evidence collection (assigned IO only), chain-of-custody transfers (with leave-authorization support), immutable s.161 statements, disposition updates (`In Lab`, `Sent to Court`, `Returned`, `Destroyed`), and bulk transfer when an officer goes on leave. |
| [procedures_summons_b.sql](../sql/03_logic/procedures_summons_b.sql) | `sp_issue_summons`, `sp_record_summons_outcome` (2) | Issues CrPC s.160 summons to witnesses/suspects and records `Appeared` / `No-show` / `Cancelled` outcomes (`POST /api/cases/:id/summons`, `POST /api/summons/:id/outcome`). |
| [procedures_custody_b.sql](../sql/03_logic/procedures_custody_b.sql) | `sp_start_custody`, `sp_grant_remand`, `sp_end_custody` (3) | Books arrested suspect into lock-up (24-hour clock), records Magistrate physical remand (capped at 15 days total), and records release/judicial custody/bail exit. |
| [procedures_final_reports_b.sql](../sql/03_logic/procedures_final_reports_b.sql) | `sp_prepare_final_report`, `sp_check_final_report`, `sp_record_magistrate_decision` (3) | IO drafts s.173 report; SDPO performs second-level review (no self-review); Magistrate's `Accepted`/`Rejected` order is recorded. |
| [procedures_courts_b.sql](../sql/03_logic/procedures_courts_b.sql) | `sp_schedule_hearing`, `sp_record_hearing_outcome` (2) | Schedules court hearings (Remand, Bail, Final Report, Trial) and records outcomes (auto-scheduling next hearing on `Adjourned`). |
| [procedures_pakistan_b.sql](../sql/03_logic/procedures_pakistan_b.sql) | `sp_record_complaint`, `sp_forward_final_report`, `sp_record_bail_application`, `sp_record_bail_decision`, `sp_link_cases_coordination`, `sp_create_case_team_member`, `sp_assign_officer_designation` (7) | Section-driven complaint intake, SHO forwarding of s.173 reports, pre/post-arrest bail tracking, IO coordination links, SHO+SP JIT creation, and non-destructive designation assignment. |
| [procedures_roles_b.sql](../sql/03_logic/procedures_roles_b.sql) | `sp_report_incident`, `sp_forward_urgent_incident`, `sp_record_fir_in_register`, `sp_record_daily_register_entry`, `sp_record_property`, `sp_record_duty_handover`, `sp_record_beat_report`, `sp_add_case_diary_update`, `sp_identify_suspect`, `sp_record_custody_production`, `sp_approve_final_report`, `sp_end_officer_designation`, `sp_officer_permissions` (13) | Front-desk intake (with CNIC deduplication & anonymous complainant support), Duty Officer urgent flags & shift handover, Moharrir FIR/Daily/Malkhana property registers, Beat Officer patrol reports, IO diary & suspect identification, CDO magistrate production, SP approval, ending designations, and returning live permission sets (`GET /api/me/permissions`). |
| [procedures_app_b.sql](../sql/03_logic/procedures_app_b.sql) | `sp_app_login`, `sp_admin_list_users`, `sp_admin_create_user`, `sp_admin_toggle_user`, `sp_admin_create_station` (5) | Authenticates users via SHA-256 without exposing `user_accounts` to the API login; returns rank, designation, station, sub-division, district, and visibility scope; powers the Admin console. |
| [reports_b.sql](../sql/03_logic/reports_b.sql) | `sp_report_cases_by_status`, `sp_report_cases_by_status_period`, `sp_report_incidents_summary`, `sp_report_incidents_summary_period` (4) | **Multi-period & custom date-range reporting engine** for Cases by Status and Incidents & FIRs by Crime Category (covered in detail in Lesson 8!). |

---

# Lesson 8: Report Generation Feature (Day, Week, Bi-Weekly, Monthly, Annual & Custom N-Day Range)

## 8.1 How CaseVault's Reporting Engine Works
CaseVault includes a complete, **role-scoped, SQL-backed report generator** accessible from the **Reports** page ([Reports.jsx](../report_app/client/src/pages/Reports.jsx)) and directly via REST API (`GET /api/reports`, `GET /api/report/:name`, `GET /report/:name`, `GET /report/:name/csv`) in [server.js](../report_app/server.js) and [api.js](../report_app/api.js).

### Report 1: Cases by Status — All 6 Time Modes Supported!
Implemented in [reports_b.sql](../sql/03_logic/reports_b.sql) and wired in [cases_by_status.js](../report_app/reports/cases_by_status.js):

1. **Core Custom-Range Procedure — `dbo.sp_report_cases_by_status(@from_date, @to_date, @station_id, @category_id, @status_id)`**
   - Supports **any arbitrary custom date range** (e.g., **17 days** from `2026-06-01` to `2026-06-17`, or 45 days, or 3 days).
   - Validates inputs: rejects `NULL` dates (`THROW 50300`) and rejects inverted ranges where `@from_date > @to_date` (`THROW 50301`).
   - Uses a half-open timestamp window `c.opened_at >= @from_date AND c.opened_at < DATEADD(DAY, 1, @to_date)` so every case opened up to `23:59:59.999` on `@to_date` is accurately counted without breaking index seeks.
   - Uses `LEFT JOIN` from `case_statuses` so **all 19 statuses appear (including zero counts)** and calculates `percent_of_total` via window function `SUM(COUNT(x.case_id)) OVER ()`.

2. **Period Wrapper Procedure — `dbo.sp_report_cases_by_status_period(@period, @reference_date, @station_id, @category_id, @status_id)`**
   Automatically computes `@from` and `@to` around `@reference_date` (default: today) and delegates to `sp_report_cases_by_status`:

| Report Period | Exact T-SQL Date Calculation in `reports_b.sql` | Example (`@reference_date = '2026-06-17'`) |
| :--- | :--- | :--- |
| **Daily (`Day`)** | `@from = @ref`, `@to = @ref` | `2026-06-17` to `2026-06-17` (1 day) |
| **Weekly (`Week`)** | `@from = DATEADD(DAY, -(DATEDIFF(DAY, '19000101', @ref) % 7), @ref)` (Monday); `@to = DATEADD(DAY, 6, @from)` (Sunday) | `2026-06-15` (Mon) to `2026-06-21` (Sun) |
| **Bi-Weekly (`Bi-weekly`)** | `@from = DATEADD(DAY, -13, @ref)`, `@to = @ref` (14 inclusive days) | `2026-06-04` to `2026-06-17` (14 days) |
| **Monthly (`Month`)** | `@from = DATEFROMPARTS(YEAR(@ref), MONTH(@ref), 1)`, `@to = EOMONTH(@ref)` | `2026-06-01` to `2026-06-30` |
| **Annual (`Annual`)** | `@from = DATEFROMPARTS(YEAR(@ref), 1, 1)`, `@to = DATEFROMPARTS(YEAR(@ref), 12, 31)` | `2026-01-01` to `2026-12-31` |
| **Custom Range (e.g. 17 days)** | Direct call to `sp_report_cases_by_status @from_date, @to_date` (leave Period blank in UI) | `2026-06-01` to `2026-06-17` (17 days) |

```sql
-- Live SQL examples you can run in SSMS or sqlcmd during evaluation:
EXEC dbo.sp_report_cases_by_status_period 'Day',       '2026-06-17';   -- Single-day report
EXEC dbo.sp_report_cases_by_status_period 'Week',      '2026-06-17';   -- Weekly (Mon-Sun)
EXEC dbo.sp_report_cases_by_status_period 'Bi-weekly', '2026-06-17';   -- 14-day bi-weekly report
EXEC dbo.sp_report_cases_by_status_period 'Month',     '2026-06-17';   -- Full June 2026 report
EXEC dbo.sp_report_cases_by_status_period 'Annual',    '2026-06-17';   -- Full Year 2026 report
EXEC dbo.sp_report_cases_by_status '2026-06-01', '2026-06-17';         -- Exact 17-day custom range!
```

### Report 2: Incidents & FIRs by Crime Category — All 6 Time Modes Supported!
Implemented in [reports_b.sql](../sql/03_logic/reports_b.sql) (`dbo.sp_report_incidents_summary` & `dbo.sp_report_incidents_summary_period`) and [incidents_summary.js](../report_app/reports/incidents_summary.js):
- Counts incidents reported inside any chosen period (**Day, Week, Bi-weekly, Month, Annual**) or any **Custom Date Range** (e.g., 16 days from `2026-06-01` to `2026-06-16`), one row per crime category (zero counts included).
- Returns `total_incidents`, `cognizable_count`, `non_cognizable_count`, `firs_registered`, `cases_opened`, `pending_review`, and `percent_of_total`.

```sql
EXEC dbo.sp_report_incidents_summary_period 'Bi-weekly', '2026-06-17'; -- 14-day Incidents & FIRs report
EXEC dbo.sp_report_incidents_summary '2026-06-01', '2026-06-16';       -- Exact 16-day custom report
```

### Report 3 & Report 4 (Also Built In)
- **Report 3 — Evidence Log & Chain of Custody** ([evidence.js](../report_app/reports/evidence.js) → `v_evidence_custody_chain`): Supports **All Dates**, **Day**, **Week**, **Bi-weekly**, **Month**, **Annual**, and **Custom Range** (`date_from` to `date_to` on `collected_at`), plus `case_id`, `collected_by`, and `disposition` filters.
- **Report 4 — Officer Workload** ([workload.js](../report_app/reports/workload.js) → `v_officer_workload`): Filter by `station_id` and `duty_status` (`Active`, `On Leave`, `Suspended`, `Retired`). Shows `open_cases`, `primary_cases`, `support_cases`, `cover_cases`.

### Interactive UI Controls ([Reports.jsx](../report_app/client/src/pages/Reports.jsx))
- One-click period preset buttons (`Day` | `Week` | `Bi-weekly` | `Month` | `Annual` | `Custom Range`)
- Native HTML `<input type="date">` calendar pickers for Reference Date and Custom `From` / `To` dates
- Automatic live day-count summary banner (e.g. `Custom Range (16 days): 2026-06-01 to 2026-06-16`)
- Authenticated **Export CSV** and one-click **Print / Save PDF** actions

## 8.2 Report Security, Role Scoping & Safe CSV Export
- **Authentication & RBAC:** Every report endpoint requires a valid JWT (`requireAuth`) and `canReports` (`station.read`, `subdivision.read`, or `district.read`). Anonymous requests return `401`; unauthorized roles (e.g., Front Desk Officer) return `403`.
- **Automatic Jurisdictional Scoping (`runScopedReport()` in [api.js](../report_app/api.js)):**
  - An **SHO** is automatically locked to their own `station_id` (even if they try passing `?station_id=2` in the URL!).
  - An **SDPO** is locked to stations in their `sub_division_id` (merging counts and recomputing `percent_of_total` across all circle stations).
  - **SP / DPO / CPO / Auditor** can view district-wide or filter down to any station.
- **SQL Injection Protection:** Every filter parameter is validated (`wholeNumber`, `isoDate`) and bound via `mssql` typed `r.input(...)` parameters — zero string concatenation of user values.
- **CSV Download with Formula-Injection Defense ([server.js](../report_app/server.js) + [Reports.jsx](../report_app/client/src/pages/Reports.jsx)):** Clicking **Export CSV** fetches `/report/:name/csv` with the user's Bearer JWT and current query filters; `csv()` prefixes cells starting with `=`, `+`, `-`, or `@` with a single quote so Excel cannot execute formulas.

---

# Lesson 9: SQL Build Order, All 20 Seed Files & Verification Suite

## 9.1 Why `build_all.sql` Follows a Strict Dependency Order
Running [build_all.sql](../build_all.sql) rebuilds the entire database cleanly from scratch in 8 phases:

```mermaid
flowchart LR
    P0["0. Create DB\n00_create_database.sql"]
    P1["1. Schema (48 Tables)\n01_schema/01..99"]
    P2["2. Seed Data (20 Files)\n02_seed/00..19"]
    P3["3. Functions (14)\n03_logic/functions_*.sql"]
    P4["4. Procedures (53)\n03_logic/procedures_*.sql\n+ reports_b.sql"]
    P5["5. Triggers (32)\n03_logic/triggers_*.sql"]
    P6["6. Views (29)\n03_logic/views_*.sql"]
    P7["7. Indexes & Security\n04_queries/indexes_*.sql\n05_security/*.sql"]

    P0 --> P1 --> P2 --> P3 --> P4 --> P5 --> P6 --> P7
```

**Why are Seed files loaded BEFORE Triggers?**
Historical seed files (`04_seed_incidents.sql` through `19_seed_roles_permissions.sql`) insert historical closed cases, past custody records, completed evidence chains, and 320 historical Lahore 2026 incidents directly using `INSERT`. If live workflow triggers (such as `trg_evidence_holder_guard` or `trg_cases_status_transition`) were already attached during seeding, bulk historical seeding would be rejected. Attaching triggers immediately *after* seeding ensures all future operational writes obey every rule.

## 9.2 Complete Breakdown of All 20 Seed Files (`sql/02_seed/`)

| Order | Seed File | Tables Populated & Data Highlights |
| :-: | :--- | :--- |
| 1 | [00_seed_ranks.sql](../sql/02_seed/00_seed_ranks.sql) | Base police ranks with `rank_level` and `bps_scale` (extended to all 11 Punjab Police ranks in seed 17). |
| 2 | [01_seed_reference.sql](../sql/02_seed/01_seed_reference.sql) | `roles`, initial `police_stations`, `areas`, `locations`, `crime_categories`, `incident_statuses`, `case_statuses`. |
| 3 | [02_seed_organisation.sql](../sql/02_seed/02_seed_organisation.sql) | Base officers across stations, reporting hierarchy, and initial `officer_leaves`. |
| 4 | [10_seed_postings.sql](../sql/02_seed/10_seed_postings.sql) | `station_postings`: initial SHO and Investigation Officer postings per station. |
| 5 | [03_seed_access.sql](../sql/02_seed/03_seed_access.sql) | `user_accounts` (all demo passwords stored as SHA-256 hex digest of `Pass@1234`) + initial `audit_logs`. |
| 6 | [07_seed_persons.sql](../sql/02_seed/07_seed_persons.sql) | 20 `persons` (citizens, complainants, witnesses, suspects, plus placeholder/anonymous entries). |
| 7 | [04_seed_incidents.sql](../sql/02_seed/04_seed_incidents.sql) | Core 15 test-scenario `incidents` (1–8 become Cases 1–8; 9 pending review; 10–12 duplicate scenarios; 13–15 non-cognizable/invalid). |
| 8 | [05_seed_cases.sql](../sql/02_seed/05_seed_cases.sql) | Base `cases` 1–8 and `case_incidents` links (including Closed Case 3, Reopened Case 5, Unassigned Case 8). |
| 9 | [06_seed_case_work.sql](../sql/02_seed/06_seed_case_work.sql) | `case_assignments` (Primary, Support, Temporary Cover), `case_relationships`, and `investigation_updates` timeline rows. |
| 10 | [08_seed_participants.sql](../sql/02_seed/08_seed_participants.sql) | `incident_participants`, `case_participants`, `suspect_details`, and initial s.161 `statements`. |
| 11 | [09_seed_evidence.sql](../sql/02_seed/09_seed_evidence.sql) | 12 `evidence` items and 18 `evidence_transfers` modeling multi-hop chain of custody & dispositions. |
| 12 | [11_seed_legal_sections.sql](../sql/02_seed/11_seed_legal_sections.sql) | 15 PPC/CrPC/ATA `legal_sections` with `is_cognizable` and `is_bailable` flags (e.g., PPC 302 Murder, 379 Theft, 392 Robbery, 365 Kidnapping, 506/323 Non-cognizable). |
| 13 | [12_seed_firs.sql](../sql/02_seed/12_seed_firs.sql) | Base `firs` and `fir_sections` for Cases 1–8 (sequential `fir_no` per station per year). |
| 14 | [13_seed_summons.sql](../sql/02_seed/13_seed_summons.sql) | 5 `summons` rows (repeat no-shows, appeared witnesses, active pending summons). |
| 15 | [14_seed_custody.sql](../sql/02_seed/14_seed_custody.sql) | 3 `custody_records` + 1 `custody_remands` (8h released, 5-day remand → judicial custody, and live active lock-up clock). |
| 16 | [15_seed_final_reports.sql](../sql/02_seed/15_seed_final_reports.sql) | Base s.173 `final_reports` (accepted untraced for Case 3, superseded historical report for reopened Case 5). |
| 17 | [16_seed_courts.sql](../sql/02_seed/16_seed_courts.sql) | 3 Lahore `courts` (Judicial Magistrate, Sessions Court, Anti-Terrorism Court) + `court_hearings`. |
| 18 | [17_seed_pakistan_police.sql](../sql/02_seed/17_seed_pakistan_police.sql) | Complete **Lahore District** hierarchy: 1 District, 4 Sub-Divisions (Cantt, Model Town, City, Saddar), 10 Stations (Gulberg, Model Town, Defence, Johar Town, Iqbal Town, Shalimar, Cantt, Ravi Road, Anarkali, Township), all 11 ranks with `short_code` & `is_gazetted`, 56 officers (Investigation & Operations branches), 19 Lahore areas, and 30 GPS-tagged Lahore locations. |
| 19 | [18_seed_lahore_incidents.sql](../sql/02_seed/18_seed_lahore_incidents.sql) | **320 realistic 2026 Lahore incidents** spread across all 12 months with evening-weighted hours, generating 210 FIRs/Cases, 185 IO assignments, 233 diary updates, s.161 statements, bail records, case links, JIT teams, and final reports — making every analytics chart, hotspot map, and date-range report realistic! |
| 20 | [19_seed_roles_permissions.sql](../sql/02_seed/19_seed_roles_permissions.sql) | All **14 Punjab Police designations**, **57 permissions**, **94 `designation_permissions`** matrix rows, 67 `officer_designations` (including dual-position Head Constable `clerk.gulberg` and historical postings), 34 `user_accounts`, plus live Gulberg incidents, beat reports, Malkhana property records, and shift handover notes so every one of the 14 dashboards is populated out of the box. |

## 9.3 Automated Verification & Viva Commands

CaseVault ships with **32 SQL test files** under `sql/06_tests/` (ordered in [test_order.md](../docs/test_order.md)) covering every table, trigger, view, index, report period (`test_report_b.sql`, `test_report_c.sql`), security role (`test_security_a.sql`), Punjab hierarchy rule (`test_phase10_pakistan_b.sql`), and RBAC permission matrix (`test_phase11_permissions_b.sql`), plus two live Node.js integration suites:
- [check_api.js](../report_app/check_api.js): **36/36** live API & period-report endpoints verified.
- [check_roles.js](../report_app/check_roles.js): **219/219** live RBAC, IDOR, station-scope, and negative-case checks across all 15 demo accounts.

### Exact Commands for Your Demo / Viva

```powershell
# 1. Full database rebuild from scratch
sqlcmd -S localhost -E -C -b -I -i build_all.sql

# 2. Run key SQL evaluation test suites (Reports, Indexes, Triggers, Security, Punjab Hierarchy, RBAC)
sqlcmd -S localhost -d casevault -E -C -i sql/06_tests/test_report_b.sql
sqlcmd -S localhost -d casevault -E -C -i sql/06_tests/test_indexes_a.sql
sqlcmd -S localhost -d casevault -E -C -i sql/06_tests/test_triggers_b.sql
sqlcmd -S localhost -d casevault -E -C -i sql/06_tests/test_security_a.sql
sqlcmd -S localhost -d casevault -E -C -i sql/06_tests/test_phase10_pakistan_b.sql
sqlcmd -S localhost -d casevault -E -C -i sql/06_tests/test_phase11_permissions_b.sql

# 3. Build React client & launch web application (http://localhost:3000)
cd report_app/client; npm run build; cd ..
node server.js

# 4. In another terminal, run live API & RBAC test suites
node report_app/check_api.js
node report_app/check_roles.js
```

### Quick Demo Logins (Password for all: `Pass@1234`)

| Username | Position / Dashboard | Scope |
| :--- | :--- | :--- |
| `fdo.gulberg` | Front Desk Officer (Constable) | Own complaints (`+ Report incident`) |
| `clerk.gulberg` | Dual: Front Desk + Station Clerk / Moharrir (HC) | Station (with **Position Switcher** in top bar!) |
| `do.gulberg` | Duty Officer (HC) | Today's incidents, urgent flags, shift handover |
| `tariq.mahmood` | SHO — Gulberg Police Station (Inspector) | Gulberg Station (FIRs, IO assign, leave/cover, reports) |
| `ayesha.khan` | Investigation Officer — Gulberg (SI) | Assigned cases only (diary, s.161, evidence, custody, challan) |
| `custody.gulberg` | Custody Duty Officer (HC) | Lock-up 24h & 15-day clocks, Magistrate production |
| `beat.gulberg` | Beat Officer (Constable) | Beat area hotspots & field patrol reports |
| `bilal.ahmed` | Evidence Custodian (SI) | Evidence vault transfers & dispositions |
| `sdpo.cantt` | SDPO — Cantt Circle (DSP) | Sub-Division (2nd-level challan review, analytics, reports) |
| `imran.sheikh` | SP Investigation (SP) | Lahore District (final approval, JIT creation, reports) |
| `ccpo.lahore` | DPO / CPO — Lahore (DIG) | Lahore District Read-Only oversight, analytics & audit |
| `nadia.hussain` | Administrator | Accounts, officers, stations & designations |
| `zainab.iqbal` | Auditor | District-wide read-only + Audit Log |
