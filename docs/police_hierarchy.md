# Punjab Police Dual-Wing Hierarchy, 19 Positions & Permission Matrix (Lahore)

CaseVault models the Pakistani (Punjab) police investigation lifecycle under **Police Order 2002** and **Punjab Police Rules 1934 (Chapter 22)** using **Lahore District** (`1,772 km²`, 6 Divisions, 6 Circles, 10 Police Stations) under **Punjab Province (CPO Punjab)** as the reference hierarchy.

**RANK**, **WING**, and **POSITION (Designation)** are modeled separately:
- Every officer belongs to a wing (`Operations`, `Investigation`, `Executive`, or `Support`).
- Trigger `dbo.trg_officer_designations_wing_match` (`THROW 50501`) prevents assigning an **Investigation** post to an `Operations` officer or an **Operations** post to an `Investigation` officer (`Executive` and `Support` officers are unrestricted).
- An officer may hold multiple simultaneous positions within their wing (e.g., Head Constable holding both `FDO` and `MOHARRIR`), and every position enforces a minimum rank and geographic scope (`Beat Area`, `Station`, `Sub-Division`, `District`, `Province`, or `System`).
- **CaseVault never replaces the courts:** bail decisions, remand orders, CrPC s.164 confessions, cancellation/untraced acceptance, and verdicts are recorded as court outcomes and are never decided by the application.

---

## 1. Dual-Wing Command Chains (Police Order 2002)

### Operations Wing vs. Investigation Wing
```
Province: Punjab — IGP Punjab (PPO, Dr. Usman Anwar, CPO Mall Road, Lahore) [Executive Read-Only + Art. 18-A 3rd Transfer Board]
 └── District: Lahore — CCPO / DPO Lahore (Bilal Siddique Kamyana) [Executive Read-Only]
      ├── OPERATIONS WING (Law & Order, Patrol, Intake, FIR Registration, Lock-Up — Case Summaries Only at Circle/Division/District)
      │    └── DIG Operations Lahore (Muhammad Faisal Kamran)        [District, Summary-Only Case View]
      │         ├── SP Operations — Cantt/Model Town/City (SP Tahir Abbas)   [Division/District, Summary-Only]
      │         ├── SP Operations — Iqbal/Civil Lines/Saddar (SP Shahzad Nadeem) [Division/District, Summary-Only]
      │         │    └── SDPO Operations (DSP, 6 Circle Offices)             [Sub-Division, Summary-Only]
      │         │         └── SHO (Inspector, 10 Police Stations)            [Station: Reviews complaints, registers s.154 FIRs, override IO assign]
      │         │              ├── Duty Officer (DO)                         [Station shift intake, urgent flag, handovers]
      │         │              ├── Front Desk Officer (FDO)                  [Station intake + E-Tag issuance]
      │         │              ├── Station Clerk / Moharrir (MOHARRIR)       [Roznamcha s.155, FIR Book, Register XIX]
      │         │              ├── Custody Duty Officer (CDO)                [Lock-up entry/exit, 24h s.61 production]
      │         │              └── Beat Officer (BEAT)                       [Assigned od.area_id Beat Area ONLY]
      │         └── Evidence Custodian (EC)                                  [Station Malkhana chain of custody]
      │
      └── INVESTIGATION WING (Evidence, Diaries, Statements, Challans, JITs, Art. 18-A Transfers)
           └── DIG Investigation Lahore (Zeeshan Asghar)             [District: Final Challan Approval, JITs, Art. 18-A 2nd Transfer Board]
                └── SP Investigation Lahore (Imran Sheikh)           [District: Final Challan Approval, JITs, Art. 18-A 1st Transfer Board]
                     └── DSP Investigation (6 Circles)               [Sub-Division: Second-Level Challan Review, Case Reassign/Close]
                          └── In-Charge Investigation (IC_INV, 10 Stations)  [Station: Primary Owner of IO Assign/Reassign & Challan Forwarding]
                               └── Investigation Officer (IO, ASI+/SI+/Insp+) [Assigned Cases Only: Diary, s.161/s.164, Evidence, Remand, Challan]
```

### Mandatory Investigation Workflow Chains
- **Final Report (CrPC s.173) Chain:**
  `Assigned IO prepares` → `IC_INV forwards` → `DSP_INV reviews` → `SP_INV or DIG_INV approves` → `Magistrate decides (recorded)`
  - `SDPO` and `SP_OPS` are strictly refused `finalreport.review`, `finalreport.approve`, `team.create`, `case.reassign`, and `case.close`.
  - `SHO` keeps `case.assign` / `case.reassign` as a station-level override, while `IC_INV` is the sole owner of `finalreport.forward`.
- **Operations Command Case Visibility:**
  `SDPO`, `SP_OPS`, and `DIG_OPS` view cases strictly through `dbo.v_case_summary` (`GET /api/cases/:id/summary` and summary-only `GET /api/cases/:id`), exposing only `case_id`, station/circle, status, offence category, and `opened_at` — with no participant names, statements, evidence, diary text, or edit controls.
- **Article 18-A Change of Investigation Standing Boards:**
  1st transfer → `SP Investigation`; 2nd transfer → `DIG Investigation`; 3rd (final) transfer → `IGP Punjab` (maximum 3 transfers per case).

---

## 2. Lahore 6 Police Divisions, 6 Circles & 10 Police Stations

### 6 Lahore Divisions (`dbo.police_divisions`)
| ID | Division | Area (km²) | Est. Population | Division HQ Address | SP Operations | SP Investigation |
| :---: | :--- | :---: | :---: | :--- | :--- | :--- |
| 1 | Cantt Division | 512.00 | 1,850,000 | SP Office Cantt Division, Sarwar Road, Lahore Cantt | SP Tahir Abbas | Imran Sheikh |
| 2 | Model Town Division | 275.00 | 2,150,000 | SP Office Model Town Division, Link Road, Model Town | SP Tahir Abbas | Imran Sheikh |
| 3 | City Division | 105.00 | 2,600,000 | SP Office City Division, Lower Mall, Islampura, Lahore | SP Tahir Abbas | Imran Sheikh |
| 4 | Iqbal Town Division | 142.00 | 1,950,000 | SP Office Iqbal Town Division, Main Blvd, Allama Iqbal Town | SP Shahzad Nadeem | Imran Sheikh |
| 5 | Civil Lines Division | 118.00 | 1,450,000 | SP Office Civil Lines Division, Qila Gujjar Singh, Lahore | SP Shahzad Nadeem | Imran Sheikh |
| 6 | Saddar Division | 620.00 | 2,800,000 | SP Office Saddar Division, College Road, Township, Lahore | SP Shahzad Nadeem | Imran Sheikh |

### 6 SDPO / DSP Investigation Circles (`dbo.sub_divisions`)
| ID | Division | Circle Name | Area (km²) | Circle Office Address | SDPO (Operations) | DSP Investigation |
| :---: | :--- | :--- | :---: | :--- | :--- | :--- |
| 1 | Model Town Division | Model Town Circle | 275.00 | SDPO Circle Office, C-Block Commercial, Model Town, Lahore | Rana Zahid Mehmood | DSP Kashif Mehmood |
| 2 | Cantt Division | Cantt & Defence Circle | 512.00 | SDPO Circle Office, Sarwar Road, Lahore Cantonment | Mian Waqar Azeem | DSP Tariq Javed |
| 3 | City Division | City & Civil Lines Circle | 105.00 | SDPO Circle Office, Lower Mall Road, Anarkali, Lahore | Chaudhry Salman Haider | DSP Sohail Qureshi |
| 4 | Iqbal Town Division | Iqbal Town & Shalimar Circle | 142.00 | SDPO Circle Office, Moon Market, Allama Iqbal Town, Lahore | Sardar Arslan Gondal | DSP Kashif Mehmood |
| 5 | Civil Lines Division | Civil Lines & Shalimar Circle | 118.00 | SDPO Circle Office, GT Road near Shalimar Gardens, Lahore | Sardar Arslan Gondal | DSP Kashif Mehmood |
| 6 | Saddar Division | Saddar & Township Circle | 620.00 | SDPO Circle Office, Sector B-1, College Road, Township, Lahore | DSP Awais Raza | DSP Kashif Mehmood |

### 10 Lahore Police Stations (`dbo.police_stations`)
| ID | Police Station | Circle | Division | Area (km²) | SHO (Operations) | In-Charge Investigation |
| :---: | :--- | :--- | :--- | :---: | :--- | :--- |
| 1 | Gulberg Police Station | Cantt & Defence Circle | Cantt Division | 18.50 | Tariq Mahmood | Inspector Adeel Akram |
| 2 | Model Town Police Station | Model Town Circle | Model Town Division | 24.00 | Inspector Naveed Akram | Inspector Usman Ghani |
| 3 | Anarkali Police Station | City & Civil Lines Circle | City Division | 9.50 | Inspector Rashid Minhas | Inspector Faisal Mehmood |
| 4 | Defence Police Station | Cantt & Defence Circle | Cantt Division | 42.00 | Inspector Sohail Abbas | SI Hamza Gillani |
| 5 | Johar Town Police Station | Saddar & Township Circle | Saddar Division | 38.00 | Inspector Nasir Javed | Inspector Nasir Javed |
| 6 | Iqbal Town Police Station | Iqbal Town & Shalimar Circle | Iqbal Town Division | 21.00 | Inspector Khalid Pervaiz | HC Sajid Mehmood |
| 7 | Shalimar Police Station | Civil Lines & Shalimar Circle | Civil Lines Division | 28.50 | Inspector Ghulam Mustafa | ASI Amjad Khan |
| 8 | Cantt Police Station | Cantt & Defence Circle | Cantt Division | 56.00 | Inspector Mazhar Iqbal | SI Shakeel Ahmed |
| 9 | Ravi Road Police Station | City & Civil Lines Circle | City Division | 16.50 | Inspector Tanveer Ahmed | Inspector Mazhar Iqbal |
| 10 | Township Police Station | Saddar & Township Circle | Saddar Division | 44.00 | Inspector Atif Majeed | ASI Rehana Parveen |

---

## 3. Police Ranks (`dbo.ranks`)

Ranks are ordered by `rank_level` (`1` to `11`). Every officer reports to a strictly higher rank (`trg_officers_chain_of_command`, error `50202`). Ranks from **DSP (level 6) and above** are **Gazetted** (`is_gazetted = 1`).

| rank_id | Rank Name | Short Code | Level | BPS | Gazetted | Typical Office / Role |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- |
| 1 | Constable | `CONST` | 1 | 5 | No | Beat / Front Desk / Guard |
| 2 | Head Constable | `HC` | 2 | 7 | No | Moharrir / Lock-Up / Shift DO |
| 3 | Assistant Sub-Inspector | `ASI` | 3 | 9 | No | General Crime IO (Min IO Rank) |
| 4 | Sub-Inspector | `SI` | 4 | 14 | No | Serious Crime IO / Small SHO |
| 5 | Inspector | `INSP` | 5 | 16 | No | SHO (Ops) / I/C Investigation |
| 6 | Deputy Superintendent | `DSP` | 6 | 17 | **Yes** | ASP (CSS/PSP BPS-17) / SDPO / DSP Inv |
| 7 | Superintendent | `SP` | 7 | 18 | **Yes** | SP Operations / SP Inv / DPO |
| 8 | Senior Superintendent | `SSP` | 8 | 19 | **Yes** | SSP Operations / SSP Inv / CTO |
| 9 | Deputy Inspector General | `DIG` | 9 | 20 | **Yes** | DIG Ops / DIG Inv / RPO |
| 10 | Additional Inspector General | `ADDL_IG` | 10 | 21 | **Yes** | CCPO Lahore / Addl IG Wing |
| 11 | Inspector General | `IG` | 11 | 22 | **Yes** | IGP / PPO (Provincial Chief, CPO Punjab) |

---

## 4. All 19 Positions (`dbo.designations`)

Posting history is preserved in `dbo.officer_designations` (`from_date`, `to_date`, `is_current`). Rows are **never deleted** (`trg_officer_designations_block_delete`, error `50350`), and wing matching is enforced by `trg_officer_designations_wing_match` (`50501`).

| ID | Code | Position Name | Wing Rule | Min Rank | Scope | Primary Responsibility |
| :---: | :---: | :--- | :---: | :---: | :---: | :--- |
| 1 | `MOHARRIR` | Station Clerk / Moharrir | Operations | HC (2) | Station | Daily Diary (Roznamcha s.155), FIR Register Book entry, Register XIX property |
| 2 | `DO` | Duty Officer | Operations | CONST (1) | Station | Shift complaint intake, today's incidents, urgent escalation to SHO, handovers |
| 3 | `SHO` | SHO | Operations | SI (4) | Station | Incident review, s.154 FIR registration, override IO assign/reassign, lock-up oversight |
| 4 | `IO` | Investigation Officer | Investigation | ASI (3)* | Station (Assigned) | Case diary, s.161/s.164 statements, evidence, summons, arrests, remands, s.173 final report |
| 5 | `SDPO` | SDPO | Operations | DSP (6) | Sub-Division | Operations circle oversight, hotspots, analytics, **case summaries only** |
| 6 | `SP_INV` | SP Investigation | Investigation | SP (7) | District | Investigation division/district command, challan review/approval, JITs, Art. 18-A 1st Board |
| 7 | `SP_OPS` | SP Operations | Operations | SP (7) | District | Operations division/district oversight, hotspots, analytics, **case summaries only** |
| 8 | `CPO` | DPO/CPO | Executive | SSP (8) | District | Read-only executive oversight across Lahore District and audit log |
| 9 | `ADMIN` | Administrator | Support | None | System | Officers, ranks, designations, stations, sub-divisions, user accounts, audit view |
| 10 | `FDO` | Front Desk Officer | Operations | CONST (1) | Station | Front desk complaint intake (`+ Report Incident`), E-Tag receipt issuance, own complaints |
| 11 | `CDO` | Custody Duty Officer | Operations | HC (2) | Station | Lock-up entry/exit, 24h CrPC s.61 Magistrate production, custody board |
| 12 | `BEAT` | Beat Officer | Operations | CONST (1) | Beat Area (`od.area_id`) | Assigned beat area hotspots, analytics, incidents, and patrol field notes only |
| 13 | `EC` | Evidence Custodian | Support / Ops | HC (2) | Station | Malkhana evidence transfers and final dispositions (Member C procedures) |
| 14 | `AUDIT` | Auditor | Support | None | District | Read-only compliance visibility across Lahore District and immutable audit log |
| 15 | `IC_INV` | In-Charge Investigation | Investigation | SI (4) | Station | Primary owner of station IO assign/reassign, s.173 challan forwarding, overdue challan oversight |
| 16 | `DSP_INV` | DSP Investigation | Investigation | DSP (6) | Sub-Division | Circle Investigation review of s.173 challans, case reassign/close, overdue challan oversight |
| 17 | `DIG_OPS` | DIG Operations | Operations | DIG (9) | District | City-wide Operations Wing command, analytics, audit view, **case summaries only** |
| 18 | `DIG_INV` | DIG Investigation | Investigation | DIG (9) | District | City-wide Investigation Wing command, challan review/approval, JITs, Art. 18-A 2nd Board |
| 19 | `IGP` | IGP Punjab (PPO) | Executive | IG (11) | Province | Provincial executive oversight, audit log, Art. 18-A 3rd (final) Standing Board |

*\*IO rank thresholds: ASI (3)+ normal offences, SI (4)+ serious offences, Inspector (5)+ or approved JIT for Murder (PPC 302).*

---

## 5. Data-Driven Permission Matrix (`dbo.designation_permissions`)

Enforced identically in **SQL** (`dbo.fn_officer_can` / `dbo.fn_officer_can_in_station`), **Express API** (`can` / `canAny` + `isOpsSummaryOnly` + live `od.area_id`), and **React UI** (`GET /api/me/permissions`).

| Code | Position | Granted Permission Codes | Key Restrictions |
| :---: | :--- | :--- | :--- |
| `FDO` | Front Desk Officer | `incident.report`, `incident.view_own` | No cases, FIRs, custody, or analytics |
| `MOHARRIR` | Station Clerk / Moharrir | `fir.record_register`, `fir.view`, `property.record`, `register.daily` | Cannot authorize FIRs, assign cases, or access custody |
| `DO` | Duty Officer | `incident.forward_urgent`, `incident.report`, `incident.view_today`, `shift.handover` | Cannot register FIRs or access cases/custody |
| `SHO` | SHO | `analytics.station`, `bail.record`, `case.assign`, `case.close`, `case.link`, `case.reassign`, `case.status`, `custody.supervise`, `fir.register`, `fir.view`, `hotspots.station`, `incident.review`, `station.read`, `summons.approve`, `workload.view` | No `finalreport.forward` (owned by `IC_INV`), no IO diary/statements/evidence collection |
| `IC_INV` | In-Charge Investigation | `analytics.station`, `bail.record`, `case.assign`, `case.close`, `case.reassign`, `case.status`, `finalreport.forward`, `fir.view`, `hotspots.station`, `station.read`, `summons.approve`, `workload.view` | Primary owner of assignment & forwarding; cannot register FIRs (`fir.register`) or review/approve own forwards |
| `IO` | Investigation Officer | `arrest.record`, `bail.record`, `case.link`, `case.update_diary`, `evidence.collect`, `finalreport.prepare`, `hearing.record`, `remand.apply`, `statement.record`, `summons.issue`, `suspect.identify` | Assigned cases only; cannot assign IOs, register FIRs, or forward/review own report |
| `CDO` | Custody Duty Officer | `custody.record_entry`, `custody.record_exit`, `custody.record_production`, `custody.view_board` | Lock-up only; no incident review, cases, or remands |
| `BEAT` | Beat Officer | `analytics.area`, `beat.report`, `hotspots.area` | Strictly scoped to live `od.area_id`; fails closed if NULL; no cases/incidents endpoint |
| `EC` | Evidence Custodian | `evidence.custody` | Malkhana evidence transfers & dispositions only |
| `SDPO` | SDPO (Operations) | `analytics.subdivision`, `fir.view`, `hotspots.subdivision`, `subdivision.read`, `workload.view` | **Summary-only** cases (`v_case_summary`); refused `finalreport.review`, `case.reassign`, `case.close` |
| `DSP_INV` | DSP Investigation | `analytics.subdivision`, `case.close`, `case.reassign`, `finalreport.review`, `fir.view`, `hotspots.subdivision`, `subdivision.read`, `workload.view` | Circle scope only; cannot give SP/DIG `finalreport.approve` or `team.create` |
| `SP_OPS` | SP Operations | `analytics.district`, `district.read`, `fir.view`, `hotspots.district`, `subdivision.read`, `workload.view` | **Summary-only** cases (`v_case_summary`); refused `finalreport.review`, `finalreport.approve`, `team.create`, `case.reassign`, `case.close` |
| `SP_INV` | SP Investigation | `analytics.district`, `case.close`, `case.reassign`, `district.read`, `finalreport.approve`, `finalreport.review`, `fir.view`, `hotspots.district`, `subdivision.read`, `team.create`, `workload.view` | Cannot register station FIRs or prepare IO reports directly |
| `DIG_OPS` | DIG Operations | `analytics.district`, `audit.view`, `district.read`, `fir.view`, `hotspots.district`, `workload.view` | **Summary-only** cases (`v_case_summary`); read-only Operations Wing command |
| `DIG_INV` | DIG Investigation | `analytics.district`, `audit.view`, `case.close`, `case.reassign`, `district.read`, `finalreport.approve`, `finalreport.review`, `fir.view`, `hotspots.district`, `team.create`, `workload.view` | Cannot register station FIRs or prepare IO reports directly |
| `CPO` | DPO/CPO | `analytics.district`, `audit.view`, `district.read`, `fir.view`, `hotspots.district`, `workload.view` | Read-only executive oversight |
| `IGP` | IGP Punjab (PPO) | `analytics.district`, `audit.view`, `district.read`, `fir.view`, `hotspots.district`, `workload.view` | Read-only provincial oversight + Art. 18-A 3rd Transfer Board |
| `ADMIN` | Administrator | `admin.designations`, `admin.officers`, `admin.ranks`, `admin.stations`, `admin.subdivisions`, `admin.users`, `audit.view` | Administration only; no incident/case/evidence actions |
| `AUDIT` | Auditor | `analytics.district`, `audit.view`, `district.read`, `fir.view`, `hotspots.district`, `workload.view` | Read-only compliance & audit log |

---

## 6. Advisory System Flags (`dbo.v_system_flags`)

| Flag Type | Severity | Trigger Condition | Action Designation |
| :--- | :---: | :--- | :--- |
| `LATE_FIR` | High | FIR registered > 24h after complaint or `delay_reason` recorded | `SDPO` |
| `CUSTODY_OVER_24H` | Critical | Suspect held > 24h (CrPC s.61) with no Magistrate remand order | `SHO` |
| `REMAND_OVER_15D` | Critical | Physical remand at 15-day statutory cap or past deadline (CrPC s.167) | `SDPO` |
| `OVERDUE_SUMMONS` | High | Issued summons past `appear_by` date with no recorded outcome | `Investigation Officer` |
| `IO_OVERLOADED` | Medium | Active IO carrying 5 or more open cases | `SHO` |
| `OVERDUE_CHALLAN` | High | Open case past `cases.challan_due_at` (`FIR registered_at + challan_days`) with no current Challan report | `In-charge Investigation` |

---

## 7. Universal Rules & Case Statuses

- **Scope & Active Duty:** Nobody acts outside their beat area (`od.area_id`), station, or circle (`50361`). `On Leave`, `Suspended`, and `Retired` officers fail `fn_officer_can` (`50360`).
- **Wing Matching:** `trg_officer_designations_wing_match` (`50501`) blocks cross-wing Operations/Investigation postings.
- **No Self-Approval:** Nobody forwards, reviews, or approves their own final report (`50358`, `50313`, `50359`, `50369`).
- **Append-Only Legal Records:** FIRs, statements, final reports, officer designations, complaint E-Tags, investigation transfers, and audit logs cannot be physically deleted.
- **Case Statuses (`dbo.case_statuses`):** Legacy 1–6 (`Open Unassigned`, `Open Assigned`, `Under Investigation`, `On Hold`, `Closed`, `Reopened`) + Pakistani lifecycle 7–19 (`Complaint Submitted`, `Under Initial Review`, `FIR Registered`, `Investigation Assigned`, `Investigation In Progress`, `Suspect Identified`, `Arrested`, `Awaiting Court Proceedings`, `Bail Granted`, `Bail Rejected`, `Challan Submitted`, `Untraced`, `Cancellation Recommended`).
