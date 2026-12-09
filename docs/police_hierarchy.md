# Punjab Police District Hierarchy & Authority Rules (Lahore)

CaseVault models the real Pakistani (Punjab) district police investigation lifecycle using **Lahore District** as the reference district. The system manages police complaint intake, FIR registration, investigation, custody tracking, final report submission, and district analytics. **It never replaces the courts:** bail orders, cancellation/untraced acceptance, remand orders, and sentences are recorded as court outcomes and are never decided by the application.

---

## 1. District Organisational Structure

```
District: Lahore (commanded by DPO / CCPO Lahore)
 ├── SP Investigation (district-wide investigation oversight & JIT approval)
 ├── SP Operations (district-wide operations oversight)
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

Every police station is headed by an **SHO** and maintains both an **Investigation** branch and an **Operations** branch (`officers.branch`).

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

## 3. Designations (`dbo.designations` & `dbo.officer_designations`)

A **designation** is the operational post held, stored separately from **rank**. Transfers and posting changes archive the prior row (`is_current = 0`, `to_date` set); rows are **never deleted** (`trg_officer_designations_block_delete`, error `50350`).

| Designation | Code | Scope | Min Rank | Responsibility |
| :--- | :---: | :---: | :---: | :--- |
| Reporting Officer / Muharrir | `RO` | Station | Constable (1) | Records complaints, daily diary (s.155) entries, and drafts FIRs |
| Duty Officer | `DO` | Station | ASI (3) | Superintends station shift desk, records complaints, drafts FIRs |
| SHO (Station House Officer) | `SHO` | Station | SI (4) | In charge of the thana; oversees FIR registration (s.154), assigns IOs, forwards final reports |
| Investigation Officer (IO) | `IO` | Station | ASI (3) | Conducts investigation, s.161 statements, evidence, arrests, and prepares s.173 final reports |
| SDPO | `SDPO` | Sub-Division | DSP (6) | Commands a circle/sub-division; reviews final reports; can close cases |
| SP Investigation | `SP_INV` | District | SP (7) | District-wide investigation oversight; co-approves JITs/Specialized Teams |
| SP Operations | `SP_OPS` | District | SP (7) | District-wide station operations oversight; co-approves JITs/Specialized Teams |
| DPO / CPO (CCPO in Lahore) | `CPO` | District | SSP (8) | District/City Police Officer commanding Lahore District |
| Administrator | `ADMIN` | System | — | System role managing user accounts, stations, ranks, and designations |

---

## 4. Authority Matrix (Who Can Do What)

| Action | Allowed Designations / Roles | Enforced Database Rules & Error Codes |
| :--- | :--- | :--- |
| Record citizen complaint & draft sections | Reporting Officer / Muharrir, Duty Officer, SHO+ | `sp_record_complaint` (`50352`). Cognizable flag derived strictly from `legal_sections.is_cognizable`. |
| Authorize FIR registration (CrPC s.154) | SHO (or SDPO / SP / DPO/CPO) | `sp_review_incident` (`50140`, `50222`). At least one cognizable section required. FIRs can never be deleted (`50351`). |
| Record non-cognizable complaint in Daily Register (CrPC s.155) | SHO (or SDPO / SP) | `sp_review_incident` with `'Non-Cognizable (s.155)'` or `'No Investigation Required'`; refers to Magistrate (`v_daily_register`). |
| Assign Primary IO to a case | SHO (or SDPO / SP / DPO/CPO) | `sp_assign_officer` (`50102`). Constable/HC blocked (`50355`). Serious categories (`Kidnapping`, `Terrorism`, `Sexual Offence`) require **SI+** (`50356`). **Murder (PPC 302)** cannot have SI as sole IO: requires **Inspector+** or an approved JIT with Inspector+ (`50357`). |
| Record s.161 statements, collect evidence, issue summons, record arrest | Assigned IO or SHO+ | `sp_record_statement`, `sp_add_evidence`, `sp_issue_summons`, `sp_start_custody`. |
| Record court bail application & court outcome | Assigned IO or SHO+ | `sp_record_bail_application`, `sp_record_bail_decision` (`50370`–`50374`). System never grants bail; allowed even for Murder; separate from case status. |
| Link related cases (IO coordination) | Any Active officer (Active); SHO+ (Confirmed/Disproved) | `sp_link_cases_coordination` (`50381`–`50384`). Separate FIRs are never merged. |
| Constitute Specialized Team / JIT | SHO **and** SP-level (two distinct approvals) | `sp_create_case_team_member` (`50375`–`50380`). Allowed only for **High** or **Critical** priority cases. |
| Prepare final report (CrPC s.173) | Assigned IO or SHO+ | `sp_prepare_final_report` (`50303`–`50309`). Outcomes: Challan, Untraced, Cancellation Recommended, Insufficient Evidence Against a Suspect. |
| Forward final report to SDPO | SHO (not the preparer) | `sp_forward_final_report` (`50358`). |
| Review final report | SDPO (DSP or above; not preparer or forwarder) | `sp_check_final_report` (`50312`, `50313`, `50359`). |
| Record Magistrate decision on final report | SHO, SDPO, SP, DPO/CPO | `sp_record_magistrate_decision` (`50314`–`50318`). |
| Close or reopen a case | SHO, SDPO, SP, DPO/CPO | `sp_change_case_status` (`50186`, `50301`, `50302`, `50365`). Needs SDPO-reviewed final report, no suspect in custody, all evidence disposed; Cancellation/Untraced requires Magistrate `Accepted`. Untraced cases stay reopenable on new evidence. |
| Manage user accounts, stations, ranks, designations | Administrator | `sp_admin_create_user`, `sp_admin_toggle_user`, `sp_admin_create_station`, `sp_assign_officer_designation` (`50390`–`50398`). |

---

## 5. Visibility Scopes & Advisory System Flags

| Role / Designation | Visibility Scope |
| :--- | :--- |
| Reporting Officer / Muharrir, Duty Officer, IO, Evidence Custodian, SHO | **Own Police Station** (`station_id`) |
| SDPO | **Own Sub-Division / Circle** (`sub_division_id`) |
| SP Investigation, SP Operations, DPO/CPO (CCPO Lahore) | **Whole District (Lahore)** (`district_id`) |
| Auditor | **Whole District (Read-Only)** + Audit Logs |
| Administrator | **District Admin** (accounts, stations, ranks, designations) |

### Advisory Flags (`dbo.v_system_flags`)
The database flags statutory and operational issues **without ever taking automatic action or making decisions**. Every flag names the designation that must act:

| Flag Type | Trigger Condition | Action Designation |
| :--- | :--- | :--- |
| `LATE_FIR` | FIR registered > 24 hours after complaint or `delay_reason` recorded | `SDPO` |
| `CUSTODY_OVER_24H` | Suspect held > 24 hours (CrPC s.61) with no Magistrate remand order | `SHO` |
| `REMAND_OVER_15D` | Physical remand at 15-day statutory cap or past deadline (CrPC s.167) | `SDPO` |
| `OVERDUE_SUMMONS` | Issued summons past `appear_by` date with no recorded outcome | `Investigation Officer` |
| `IO_OVERLOADED` | Active IO carrying 5 or more open cases | `SHO` |

---

## 6. Case Statuses (`dbo.case_statuses`)

All 14 Pakistani lifecycle statuses are supported (alongside legacy status IDs 1–6 preserved for backward compatibility):

1. `Complaint Submitted`
2. `Under Initial Review`
3. `FIR Registered`
4. `Investigation Assigned`
5. `Investigation In Progress`
6. `Suspect Identified`
7. `Arrested`
8. `Awaiting Court Proceedings`
9. `Bail Granted` *(note: authoritative bail outcomes are tracked separately in `bail_records`)*
10. `Bail Rejected` *(note: authoritative bail outcomes are tracked separately in `bail_records`)*
11. `Challan Submitted`
12. `Untraced` *(stays reopenable on new evidence; does not auto-close)*
13. `Cancellation Recommended` *(does not auto-close; requires Magistrate acceptance)*
14. `Closed` *(status_id = 5; only SHO/SDPO/SP after final outcome)*
