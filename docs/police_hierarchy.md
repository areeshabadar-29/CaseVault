# Punjab Police Dual-Wing Hierarchy, Independent Public Prosecution & Permission Matrix (Lahore)

CaseVault models the Pakistani (Punjab) criminal-case lifecycle under **Police Order 2002** (as amended in Punjab), **Punjab Police Rules 1934 (Chapter 22)**, **CrPC 1898**, and the **Punjab Criminal Prosecution Service Act, 2006 (PCPSA 2006)** using **Capital City Police District Lahore** (`1,772 km²`, 6 Divisions, 10 official Circles, **11 representative Police Stations out of ~84**, and **6 Police Posts / Chaukis**) under **Punjab Province (CPO Punjab)**.

**RANK**, **WING**, **POSITION (Designation)**, and **GEOGRAPHIC SCOPE** are modeled independently:
- Every police officer belongs to a wing (`Operations`, `Investigation`, `Executive`, or `Support`), enforced by `dbo.trg_officer_designations_wing_match` (`50501`).
- **Public Prosecutors (`ADPP` / `DDPP`) are strictly separate from the Police Department:** under PCPSA 2006 they belong to the independent **Public Prosecution Service** (`dbo.prosecutors`), are excluded from `v_officer_directory` and police station/district officer headcounts, have `reports_to_officer_id = NULL` (no police reporting line), and authenticate with Prosecution Service rank, office, bar license, and `station_name = NULL`. *(Internal identity note: the shared `user_accounts`/`officers` authentication table retains an identity FK row with `branch = 'Prosecution'` so `SESSION_CONTEXT` auditing works uniformly across both departments without presenting prosecutors as police staff.)*
- Officers may hold multiple simultaneous posts or an additional charge (`officer_designations.is_additional_charge = 1`), and historical postings are never deleted (`50350`).
- **CaseVault never replaces the courts:** bail, remand orders, CrPC s.164 confessions, cancellation/untraced acceptance, and judicial verdicts are recorded strictly as certified court orders.

---

## 1. Dual-Wing Police Chains & Independent Public Prosecution Department

```
Province: Punjab — IGP Punjab / PPO (BPS-22, CPO Mall Road, Lahore) [Executive Oversight + Art. 18A Tier 3 Competent Authority]
 └── Capital City District: Lahore (~84 total stations; 11 representative seeded) — CCPO Lahore [Executive + Art. 18A Tier 2 Competent Authority]
      ├── OPERATIONS WING (Law & Order, Patrol, Intake, FIR Registration, Lock-Up — Case Summaries Only at Circle/Division/District)
      │    └── DIG Operations Lahore (BPS-20)                       [District, Summary-Only Case View]
      │         └── SP Operations (BPS-18, Divisional HQ)           [Division Scope, Summary-Only Case View]
      │              └── SDPO (ASP/DSP BPS-17, Separate Circle HQ)  [Circle/Sub-Division Scope, Summary-Only]
      │                   └── SHO (Inspector BPS-16, Police Station)[Station: Reviews complaints, registers s.154 FIRs, override IO assign]
      │                        ├── Duty Officer (DO)                [Shift intake, urgent flag, shift handovers]
      │                        ├── Front Desk Officer (FDO)         [Complaint intake + E-Tag issuance]
      │                        ├── Station Clerk / Moharrir         [Daily Diary s.155, FIR Register Book, Register XIX]
      │                        ├── Custody Duty Officer (CDO)       [Lock-up entry/exit, 24h s.61 Magistrate production]
      │                        └── Beat Officer (BEAT)              [Assigned od.area_id Beat Area ONLY]
      │
      ├── INVESTIGATION WING (Evidence, Case Diaries, s.161 Statements, PFSA, s.173 Challans, JITs)
      │    └── DIG Investigation Lahore (BPS-20)                    [District: Final Challan Approval, JITs, Art. 18A Tier 1 Competent Authority]
      │         └── SP Investigation (BPS-18, Divisional HQ)        [Division Scope: Challan Approval, JITs, Case Close]
      │              └── DSP Investigation (BPS-17, Circle Office)  [Circle Scope: Second-Level Challan Review, Reassign]
      │                   └── In-Charge Investigation (IC_INV)      [Station: Primary Owner of IO Assign & Challan Forwarding]
      │                        └── Investigation Officer (IO)       [Assigned Cases Only: Diary, s.161, Evidence, Arrest, Remand, Challan]
      │
      └── SUPPORT / SYSTEM
           ├── Evidence Custodian (Malkhana / PFSA Chain of Custody)
           ├── Administrator (Accounts, Officers, Designations — zero case writes)
           └── Auditor (District Read-Only + Audit Log via v_auditor_activity)

===============================================================================================================
INDEPENDENT DEPARTMENT — PUNJAB PUBLIC PROSECUTION SERVICE (PCPSA 2006 — Separate from Punjab Police Command)
  ├── DDPP Lahore (`ddpp.lahore`, District Scope)    [Scrutiny, PCPSA s.9(6) Interim Review, Court Filing, Reassign]
  ├── ADPP Model Town Div (`adpp.lahore`, Div 2)     [Division-Scoped Scrutiny, Return/Accept, Court Filing]
  └── ADPP Cantt Div (`adpp.cantt`, Div 1)           [Division-Scoped Scrutiny, Return/Accept, Court Filing]
```

---

## 2. Official Lahore Directory Structure (6 Divisions, 10 Circles, 11 Representative Stations of ~84)

> **Source Reconciliation Note (South Cantt Police Station):** Older static pages on `punjabpolice.gov.pk/LahoreDirectory` grouped South Cantt under Sarwar Road / generic Cantt Circle, whereas the **official Lahore Police Annual Report 2024–25** maps **South Cantt Police Station** under **Barki Circle (Cantt Division)**. CaseVault follows the newer **2024–25 Lahore Police organization (`Barki Circle`)** and documents both sources transparently.

### 6 Lahore Divisions (`dbo.police_divisions`)
| ID | Division | Area (km²) | Division HQ Address | SP Operations | SP Investigation |
| :---: | :--- | :---: | :--- | :--- | :--- |
| 1 | Cantt Division | 512.00 | SP Office Cantt Division, Sarwar Road, Lahore Cantt | SP Asif Javed (`#80`) | SP Asim Raza (`#74`) |
| 2 | Model Town Division | 275.00 | SP Office Model Town Division, Link Road, Model Town | SP Tahir Abbas (`#56`) | SP Imran Sheikh (`#5`) |
| 3 | City Division | 105.00 | SP Office City Division, Lower Mall, Islampura, Lahore | SP Tahir Abbas (`#56`) | SP Imran Sheikh (`#5`) |
| 4 | Iqbal Town Division | 142.00 | SP Office Iqbal Town Division, Main Blvd, Allama Iqbal Town | SP Shahzad Nadeem (`#65`) | SP Asim Raza (`#74`) |
| 5 | Civil Lines Division | 118.00 | SP Office Civil Lines Division, Qila Gujjar Singh, Lahore | SP Shahzad Nadeem (`#65`) | SP Asim Raza (`#74`) |
| 6 | Saddar Division | 620.00 | SP Office Saddar Division, College Road, Township, Lahore | SP Shahzad Nadeem (`#65`) | SP Imran Sheikh (`#5`) |

### 10 Official SDPO Circles (`dbo.sub_divisions`) & 11 Representative Police Stations (`dbo.police_stations`)
| Stn ID | Police Station | Official Circle | Division | SHO (Operations, Insp) | In-Charge Investigation (Inv, SI/Insp) |
| :---: | :--- | :--- | :--- | :--- | :--- |
| 1 | Gulberg Police Station | Gulberg Circle (ASP Hira Salman / DSP Tariq Mehmood Bhatti) | Model Town | Inspector Tariq Mahmood (`#1`) | Inspector Adeel Akram (`#64`) |
| 2 | Model Town Police Station | Model Town Circle | Model Town | Inspector Naveed Akram (`#21`) | Inspector Usman Ghani (`#69`) |
| 3 | New Anarkali Police Station | Islampura Circle | City | Inspector Rashid Minhas (`#23`) | Inspector Faisal Mehmood (`#70`) |
| 4 | Defence Area (A) Police Station | Defence Circle | Cantt | Inspector Sohail Abbas (`#25`) | SI Hamza Gillani (`#26`) |
| 5 | Johar Town Police Station | Township Circle | Saddar | Inspector Nasir Javed (`#29`) | SI Adeel Shoukat (`#30`, Addl Charge) |
| 6 | Iqbal Town Police Station | Muslim Town Circle | Iqbal Town | Inspector Khalid Pervaiz (`#33`) | SI Faisal Nadeem (`#34`, Addl Charge) |
| 7 | Shalimar Police Station | Gujjarpura Circle | Civil Lines | Inspector Ghulam Mustafa (`#37`) | SI Shakeel Ahmed (`#38`, Addl Charge) |
| 8 | South Cantt Police Station | **Barki Circle** *(2024–25 Report)* | Cantt | Inspector Mazhar Iqbal (`#41`) | SI Yasir Arafat (`#42`, Addl Charge) |
| 9 | Ravi Road Police Station | Shafiqabad Circle | City | Inspector Tanveer Ahmed (`#45`) | SI Waqas Bhatti (`#46`, Addl Charge) |
| 10 | Township Police Station | Township Circle | Saddar | Inspector Atif Majeed (`#49`) | SI Danish Raza (`#50`, Addl Charge) |
| 11 | Old Anarkali Police Station | Mozang Circle | Civil Lines | Inspector Kamran Akram (`#75`) | SI Sadia Parveen (`#76`, Addl Charge) |

---

## 3. Punjab Police Ranks (`dbo.ranks` — 12 Rows)

| `rank_id` | Rank Name | Code | Level | BPS | Gazetted | Cadre | Typical Office |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 1 | Constable | `CONST` | 1 | **7** | No | Lower Subordinate | Beat / Front Desk / Chauki |
| 2 | Head Constable | `HC` | 2 | **9** | No | Lower Subordinate | Moharrir / Lock-Up / Shift DO |
| 3 | Assistant Sub-Inspector | `ASI` | 3 | **11** | No | Upper Subordinate | General Crime IO / Chauki In-Charge |
| 4 | Sub-Inspector | `SI` | 4 | **14** | No | Upper Subordinate | Serious Crime IO / Acting IC Inv |
| 5 | Inspector | `INSP` | 5 | **16** | No | Upper Subordinate | SHO (Ops) / In-Charge Investigation |
| 6 | Deputy Superintendent | `DSP` | 6 | **17** | **Yes** | Provincial / Promotee | SDPO Circle Office / DSP Investigation |
| 12 | Assistant Superintendent | `ASP` | 6 | **17** | **Yes** | PSP / CSS Gazetted | SDPO Circle Office (equivalent to DSP) |
| 7 | Superintendent | `SP` | 7 | **18** | **Yes** | PSP / Gazetted | SP Operations / SP Investigation / DPO |
| 8 | Senior Superintendent | `SSP` | 8 | **19** | **Yes** | PSP / Gazetted | SSP Operations / SSP Investigation / CTO |
| 9 | Deputy Inspector General | `DIG` | 9 | **20** | **Yes** | PSP / Senior Gazetted | DIG Operations / DIG Investigation / RPO |
| 10 | Additional Inspector General | `ADDL_IG` | 10 | **21** | **Yes** | PSP / Senior Gazetted | CCPO Lahore / CPO Wing Chief |
| 11 | Inspector General | `IG` | 11 | **22** | **Yes** | PSP / Provincial Chief | IGP / PPO (CPO Mall Road, Lahore) |

---

## 4. All 20 Designations (`dbo.designations`) & Key Rules

| ID | Code | Position | Wing / Dept | Min Rank | Scope | Key Permissions |
| :---: | :---: | :--- | :---: | :---: | :---: | :--- |
| 1 | `MOHARRIR` | Station Clerk / Moharrir | Operations | HC (2) | Station | `register.daily`, `fir.record_register`, `property.record`, `fir.view`, `incident.view_station` |
| 2 | `DO` | Duty Officer | Operations | CONST (1) | Station | `incident.report`, `incident.forward_urgent`, `incident.view_today`, `shift.handover` |
| 3 | `SHO` | SHO | Operations | SI (4) | Station | `incident.review`, `fir.register`, `case.assign` (override), `case.close`, `summons.approve`, `custody.supervise`, `case.judicial_dispose`, `station.read` |
| 4 | `IO` | Investigation Officer | Investigation | ASI (3)* | Station (Assigned) | `case.update_diary`, `statement.record`, `evidence.collect`, `summons.issue`, `suspect.identify`, `arrest.record`, `remand.apply`, `finalreport.prepare`, `hearing.record`, `fir.view` |
| 5 | `SDPO` | SDPO | Operations | ASP/DSP (6) | Sub-Division | `subdivision.read`, `workload.view`, `fir.view`, `analytics.subdivision`, `hotspots.subdivision` (**Case Summaries Only**) |
| 6 | `SP_INV` | SP Investigation | Investigation | SP (7) | Division | `finalreport.review`, `finalreport.approve`, `prosecution.submit`, `case.reassign`, `case.close`, `case.judicial_dispose`, `team.create` |
| 7 | `SP_OPS` | SP Operations | Operations | SP (7) | Division | `workload.view`, `fir.view`, `analytics.district`, `hotspots.district` (**Division Scope, Case Summaries Only**) |
| 8 | `CPO` | DPO / CPO / CCPO | Executive | SP (7) | District | District read-only oversight, analytics, hotspots, audit log + **Art. 18A Tier 2 Competent Authority** |
| 9 | `ADMIN` | Administrator | Support | — | System | `admin.*`, `audit.view` (zero case actions) |
| 10 | `AUDITOR` | Auditor | Support | — | District | Read-only everywhere + `audit.view` |
| 11 | `FDO` | Front Desk Officer | Operations | CONST (1) | Station | `incident.report`, `incident.view_own` |
| 12 | `CDO` | Custody Duty Officer | Operations | HC (2) | Station | `custody.record_entry`, `custody.record_exit`, `custody.record_production`, `custody.view_board` |
| 13 | `BEAT` | Beat Officer | Operations | CONST (1) | Beat Area | `beat.report`, `hotspots.area`, `analytics.area` (strictly own `od.area_id`) |
| 14 | `EC` | Evidence Custodian | Support | — | Station | `evidence.custody` (Malkhana & PFSA chain of custody) |
| 15 | `IC_INV` | In-Charge Investigation | Investigation | SI (4) | Station | `case.assign`, `case.reassign`, `case.status`, `case.close`, `finalreport.forward`, `prosecution.submit`, `case.judicial_dispose`, `station.read` |
| 16 | `DSP_INV` | DSP Investigation | Investigation | DSP (6) | Sub-Division | `subdivision.read`, `finalreport.review`, `prosecution.submit`, `case.reassign`, `case.judicial_dispose` (no `case.close` per FR-15) |
| 17 | `DIG_OPS` | DIG Operations | Operations | DIG (9) | District | District Operations oversight (**Case Summaries Only**, no court/PFSA/evidence details) |
| 18 | `DIG_INV` | DIG Investigation | Investigation | DIG (9) | District | `finalreport.review`, `finalreport.approve`, `prosecution.submit`, `team.create`, `case.reassign`, `case.judicial_dispose` + **Art. 18A Tier 1 Competent Authority** |
| 19 | `IGP` | IGP Punjab / PPO | Executive | IG (11) | Province | Provincial read-only oversight + `audit.view` + **Art. 18A Tier 3 Competent Authority** |
| 20 | `PROSECUTOR` | Public Prosecutor (ADPP/DDPP) | **Public Prosecution Service** | — | Division / District | `prosecution.review`, `prosecution.file_court`, `prosecution.reassign` (DDPP/DPP+ enforced in SQL), `case.judicial_dispose`, `district.read`, `fir.view` |

*\*IO rank thresholds: ASI+ normal cases (`50355`), SI+ serious offences (`50356`), Inspector+ or SP-approved JIT for Murder (`50357`).*

See also: [PAKISTAN_POLICE_COMPLIANCE.md](PAKISTAN_POLICE_COMPLIANCE.md), [case_workflow.md](case_workflow.md).
