# Punjab Police District Hierarchy, Positions & Permission Matrix (Lahore)

CaseVault models the real Pakistani (Punjab) district police investigation lifecycle under **Punjab Police Rules 1934 (Chapter 22)** using **Lahore District** as the reference district. **RANK** and **POSITION (Designation)** are modeled separately: an officer can hold multiple simultaneous positions (e.g., Head Constable holding both Front Desk Officer and Station Clerk / Moharrir), and every position enforces a minimum rank and geographic scope (`Beat Area`, `Station`, `Sub-Division`, `District`, or `System`).

**CaseVault never replaces the courts:** bail decisions, remand orders, cancellation/untraced acceptance, and sentences are recorded as court outcomes and are never decided by the application.

---

## 1. District Organisational Structure

```
District: Lahore (commanded by DPO / CCPO Lahore — Read-Only Oversight)
 ├── SP Investigation (district-wide oversight, SP final report approval, JIT creation)
 ├── SP Operations (district-wide oversight, SP final report approval, JIT creation)
 ├── Sub-Division 1: Model Town Circle (SDPO - DSP)
 │    ├── Model Town Police Station (SHO - Inspector)  [Investigation | Operations]
 │    ├── Johar Town Police Station (SHO - Inspector)  [Investigation | Operations]
 │    └── Township Police Station (SHO - Inspector)    [Investigation | Operations]
 ├── Sub-Division 2: Cantt & Defence Circle (SDPO - DSP)
 │    ├── Gulberg Police Station (SHO - Inspector)     [Investigation | Operations]
 │    ├── Defence Police Station (SHO - Inspector)     [Investigation | Operations]
 │    └── Cantt Police Station (SHO - Inspector)       [Investigation | Operations]
 ├── Sub-Division 3: City & Civil Lines Circle (SDPO - DSP)
 │    ├── Anarkali Police Station (SHO - Inspector)    [Investigation | Operations]
 │    └── Ravi Road Police Station (SHO - Inspector)   [Investigation | Operations]
 └── Sub-Division 4: Iqbal Town & Shalimar Circle (SDPO - DSP)
      ├── Iqbal Town Police Station (SHO - Inspector)  [Investigation | Operations]
      └── Shalimar Police Station (SHO - Inspector)    [Investigation | Operations]
```

---

## 2. Police Ranks (`dbo.ranks`)

Ranks are ordered by `rank_level` (1 to 11). Every officer reports to an officer of strictly higher rank (`trg_officers_chain_of_command`, error `50202`). Ranks from **DSP (level 6) and above** are **Gazetted** (`is_gazetted = 1`).

| rank_id | Rank Name | Short Code | Level | BPS | Gazetted |
| :---: | :--- | :---: | :---: | :---: | :---: |
| 1 | Constable | `CONST` | 1 | 5 | No |
| 2 | Head Constable | `HC` | 2 | 7 | No |
| 3 | Assistant Sub-Inspector | `ASI` | 3 | 9 | No |
| 4 | Sub-Inspector | `SI` | 4 | 14 | No |
| 5 | Inspector | `INSP` | 5 | 16 | No |
| 6 | Deputy Superintendent | `DSP` | 6 | 17 | **Yes** |
| 7 | Superintendent | `SP` | 7 | 18 | **Yes** |
| 8 | Senior Superintendent | `SSP` | 8 | 19 | **Yes** |
| 9 | Deputy Inspector General | `DIG` | 9 | 20 | **Yes** |
| 10 | Additional Inspector General | `ADDL_IG` | 10 | 21 | **Yes** |
| 11 | Inspector General | `IG` | 11 | 22 | **Yes** |

---

## 3. Positions (`dbo.designations` & `dbo.officer_designations`)

Posting history is preserved in `dbo.officer_designations` (`from_date`, `to_date`, `is_current`). Rows are **never deleted** (`trg_officer_designations_block_delete`, error `50350`). Multiple simultaneous positions are allowed per officer via `ux_officer_designations_one_current_per_post`.

| ID | Position (Designation) | Code | Min Rank | Scope | Primary Workspace |
| :---: | :--- | :---: | :---: | :---: | :--- |
| 10 | Front Desk Officer | `FDO` | Constable (1) | Station | Front desk intake (`+ Report Incident`), own complaints list, intake checklist |
| 1 | Station Clerk / Moharrir | `MOHARRIR` | Head Constable (2) | Station | Daily Diary (Roznamcha s.155), FIR Register Book entry, Register No. XIX property |
| 2 | Duty Officer | `DO` | Constable (1) | Station | Today's incidents by hour, urgent escalation to SHO, shift handover notes |
| 3 | SHO (Station House Officer) | `SHO` | SI (4), normally Inspector (5) | Station | Incident review, s.154 FIR registration, IO assignment, final report forwarding, lock-up oversight |
| 4 | Investigation Officer (IO) | `IO` | ASI (3); SI (4) serious; Insp (5)/JIT Murder | Assigned Cases | Case diary, s.161 statements, evidence, summons, suspect ID, arrest, remand, s.173 final report |
| 11 | Custody Duty Officer | `CDO` | Head Constable (2) | Station | Lock-up entry/exit, 24-hour Magistrate production, 15-day remand clocks |
| 12 | Beat Officer | `BEAT` | Constable (1) | Beat Area | Assigned beat area hotspots, recent local incidents, patrol field notes |
| 13 | Evidence Custodian | `EC` | Head Constable (2) | Station | Existing Member C Malkhana evidence transfers & dispositions only |
| 5 | SDPO | `SDPO` | DSP (6) | Sub-Division | Sub-division read, second-level DSP review of final reports, cross-station reassignment |
| 6 | SP Investigation | `SP_INV` | SP (7) | District | District read/analytics/hotspots, SP final report approval, High/Critical JIT creation |
| 7 | SP Operations | `SP_OPS` | SP (7) | District | District read/analytics/hotspots, SP final report approval, High/Critical JIT creation |
| 8 | DPO / CPO (CCPO Lahore) | `CPO` | SSP (8) | District | Read-only district analytics, hotspots, clearance rate, caseload, and audit log |
| 9 | Administrator | `ADMIN` | — | System | Officers, ranks, positions (assign/end with history), stations, sub-divisions, accounts |
| 14 | Auditor | `AUDIT` | — | District | Read-only across entire district and immutable audit log |

---

## 4. Data-Driven Permission Matrix (`dbo.permissions` & `dbo.designation_permissions`)

Every rule is enforced in **three layers** from a single SQL source of truth (`dbo.fn_officer_can` and `dbo.fn_officer_can_in_station`):
1. **Database:** Every write procedure and trigger calls `fn_officer_can` / `fn_officer_can_in_station` (throwing `50360` permission denied or `50361` scope denied).
2. **Express API:** Middleware `can(code)` / `canAny([...])` calls the same SQL function and returns **HTTP 403**.
3. **React UI:** `GET /api/me/permissions` hides unauthorized sidebar links, forms, and action buttons, and provides a top-bar **Position Switcher** when an officer holds multiple positions.

| Position | Code | Granted Permission Codes | Explicitly Prohibited |
| :--- | :---: | :--- | :--- |
| **Front Desk Officer** | `FDO` | `incident.report`, `incident.view_own` | No cases, no custody, no FIR registration, no analytics |
| **Station Clerk / Moharrir** | `MOHARRIR` | `register.daily`, `fir.record_register`, `property.record`, `fir.view` | Cannot authorize FIRs, assign cases, or access custody |
| **Duty Officer** | `DO` | `incident.report`, `incident.forward_urgent`, `incident.view_today`, `shift.handover` | Cannot register an FIR or touch cases/custody |
| **SHO** | `SHO` | `incident.review`, `fir.register`, `case.assign`, `case.reassign`, `case.status`, `case.close`, `summons.approve`, `finalreport.forward`, `custody.supervise`, `workload.view`, `station.read`, `fir.view`, `analytics.station`, `hotspots.station`, `case.link`, `bail.record` | Does not perform IO steps (`case.update_diary`, `statement.record`, `finalreport.prepare`) unless also assigned as IO; cannot act outside own station |
| **Investigation Officer** | `IO` | `case.update_diary`, `statement.record`, `evidence.collect`, `summons.issue`, `suspect.identify`, `arrest.record`, `remand.apply`, `finalreport.prepare`, `hearing.record`, `bail.record`, `case.link` | Assigned cases **only**; cannot register FIR, assign IOs, or review/approve own final report |
| **Custody Duty Officer** | `CDO` | `custody.record_entry`, `custody.record_exit`, `custody.record_production`, `custody.view_board` | Lock-up only; cannot review incidents, view cases, or record remands |
| **Beat Officer** | `BEAT` | `beat.report`, `hotspots.area`, `analytics.area` | Own beat area only; cannot touch cases, incidents, or custody |
| **Evidence Custodian** | `EC` | `evidence.custody` | Existing Member C evidence procedures only |
| **SDPO** | `SDPO` | `subdivision.read`, `finalreport.review`, `case.reassign`, `case.close`, `workload.view`, `fir.view`, `analytics.subdivision`, `hotspots.subdivision` | Own sub-division only; cannot give SP approval (`finalreport.approve`) or create JITs |
| **SP Investigation / SP Operations** | `SP_INV` / `SP_OPS` | `district.read`, `subdivision.read`, `finalreport.review`, `finalreport.approve`, `case.reassign`, `case.close`, `team.create`, `workload.view`, `fir.view`, `analytics.district`, `hotspots.district` | Cannot register station FIRs or write IO reports directly |
| **DPO / CPO** | `CPO` | `district.read`, `analytics.district`, `hotspots.district`, `workload.view`, `audit.view`, `fir.view` | **Read-only** everywhere; zero write operations |
| **Administrator** | `ADMIN` | `admin.officers`, `admin.ranks`, `admin.designations`, `admin.stations`, `admin.subdivisions`, `admin.users`, `audit.view` | **No case actions**; cannot report/review incidents or modify cases |
| **Auditor** | `AUDIT` | `district.read`, `audit.view`, `fir.view`, `analytics.district`, `hotspots.district`, `workload.view` | **Read-only** everywhere; zero write operations |

### Universal Rules Enforced for Everybody
- **Scope:** Nobody acts outside their beat area, station, or sub-division (`50361`).
- **Active Duty:** Officers who are `On Leave`, `Suspended`, or `Retired` fail `dbo.fn_officer_can` (returns `0`, throws `50360`).
- **No Self-Approval:** Nobody forwards, reviews, or approves their own final report (`50358`, `50313`, `50359`, `50369`).
- **Courts Decide:** Bail orders, remand extensions, and final report acceptance/rejection are recorded as court outcomes and never decided by the application.

---

## 5. Advisory System Flags (`dbo.v_system_flags`)

| Flag Type | Trigger Condition | Action Designation |
| :--- | :--- | :--- |
| `LATE_FIR` | FIR registered > 24 hours after complaint or `delay_reason` recorded | `SDPO` |
| `CUSTODY_OVER_24H` | Suspect held > 24 hours (CrPC s.61) with no Magistrate remand order | `SHO` |
| `REMAND_OVER_15D` | Physical remand at 15-day statutory cap or past deadline (CrPC s.167) | `SDPO` |
| `OVERDUE_SUMMONS` | Issued summons past `appear_by` date with no recorded outcome | `Investigation Officer` |
| `IO_OVERLOADED` | Active IO carrying 5 or more open cases | `SHO` |

---

## 6. Case Statuses (`dbo.case_statuses`)

All 14 Pakistani lifecycle statuses are supported (alongside legacy status IDs 1–6):
1. `Complaint Submitted` · 2. `Under Initial Review` · 3. `FIR Registered` · 4. `Investigation Assigned` · 5. `Investigation In Progress` · 6. `Suspect Identified` · 7. `Arrested` · 8. `Awaiting Court Proceedings` · 9. `Bail Granted` · 10. `Bail Rejected` · 11. `Challan Submitted` · 12. `Untraced` *(reopenable)* · 13. `Cancellation Recommended` *(requires Magistrate acceptance)* · 14. `Closed` *(status_id = 5)*.
