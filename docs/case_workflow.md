# Case Workflow (Member B — Pakistani Punjab Police District Lifecycle)

How a citizen complaint arrives at the Front Desk, becomes an FIR and case under SHO authority, progresses through IO investigation and lock-up custody, and concludes through the four-tier s.173 final report review and Magistrate decision. CaseVault enforces every step via `dbo.fn_officer_can` and `dbo.fn_officer_can_in_station` and never replaces the courts.

## 1. Lifecycle Overview

```
Citizen Complaint recorded at Front Desk / Shift Desk (sp_report_incident — incident.report)
      |   [Duty Officer may flag urgent & notify SHO: sp_forward_urgent_incident]
      v
Initial Review by Station SHO (sp_review_incident — incident.review + fir.register)
      |
      +-- Cognizable legal section(s) -----> FIR Registered (CrPC s.154) -> Case Opened
      |                                            |   [Station Clerk enters FIR in Register Book: sp_record_fir_in_register]
      |                                            v
      |                                      SHO assigns IO (sp_assign_officer: ASI+, SI+ serious, Insp+/JIT Murder)
      |                                            |
      |                                            v
      |                                      Investigation In Progress (Assigned IO ONLY)
      |                                      (sp_add_case_diary_update, sp_record_statement s.161,
      |                                       evidence, summons, sp_identify_suspect, case_links, SP JIT)
      |                                            |
      |                                            v
      |                                      Arrest / Lock-Up Entry (24h limit s.61)
      |                                      [Custody Duty Officer records Magistrate production: sp_record_custody_production]
      |                                            |
      |                                            v
      |                                      Magistrate Physical Remand (<=15d s.167) / Judicial Custody
      |                                      (Bail court orders tracked separately in bail_records)
      |                                            |
      |                                            v
      |                                      Final Report s.173 (Challan / Untraced / Cancellation Recommended / Insufficient Evidence)
      |                                      Assigned IO prepares -> SHO forwards -> SDPO (DSP) reviews -> SP approves -> Magistrate decides
      |                                            |
      |                                            v
      |                                      Closed by in-scope SHO / SDPO / SP (reopenable on new evidence)
      |
      +-- Non-cognizable legal section(s) -> Daily Register / Roznamcha (CrPC s.155) + Referred to Magistrate
      +-- Duplicate -----------------------> Linked to original incident / case (never creates a second case)
      +-- Invalid -------------------------> Kept on record as final
```

Classification as cognizable vs non-cognizable always comes from `legal_sections.is_cognizable`, never from the complaint title. Separate FIRs are never merged and FIRs can never be deleted (`trg_firs_block_delete`, error `50351`).

## 2. Statuses

### Incident Statuses
| ID | Incident Status | Meaning |
| :---: | :--- | :--- |
| 1 | Reported | Complaint recorded at Front Desk (`sp_report_incident`) or Shift Desk |
| 2 | Under Review | SHO is reviewing the complaint |
| 3 | Case Opened | Cognizable offence; FIR registered under s.154 and case opened |
| 4 | Duplicate | Same event as another incident |
| 5 | No Investigation Required | Daily Register (Roznamcha, s.155) entry / non-cognizable referral to Magistrate |
| 6 | Invalid | False/unverified complaint; final, kept on record |

### Case Statuses
Legacy IDs `1..6` (`Open Unassigned`, `Open Assigned`, `Under Investigation`, `On Hold`, `Closed`, `Reopened`) are preserved alongside Pakistani workflow statuses `7..19`:
`7 Complaint Submitted`, `8 Under Initial Review`, `9 FIR Registered`, `10 Investigation Assigned`, `11 Investigation In Progress`, `12 Suspect Identified`, `13 Arrested`, `14 Awaiting Court Proceedings`, `15 Bail Granted`, `16 Bail Rejected`, `17 Challan Submitted`, `18 Untraced`, `19 Cancellation Recommended`, `5 Closed`.

## 3. Who May Do What (Permission-Driven Procedures)

| Action | Procedure | Permission & Scope Rule |
| :--- | :--- | :--- |
| Report citizen complaint (front desk) | `sp_report_incident` | `incident.report` in area's station (`50360`/`50361`). Reuses person by `national_id` or creates new; allows anonymous (`NULL`). |
| Flag urgent incident to SHO | `sp_forward_urgent_incident` | `incident.forward_urgent` (Duty Officer, own station). |
| Record shift handover note | `sp_record_duty_handover` | `shift.handover` (Duty Officer, own station). |
| Enter SHO-approved FIR in Register Book | `sp_record_fir_in_register` | `fir.record_register` (Station Clerk / Moharrir, HC+, own station). |
| Daily Diary / s.155 & Register XIX property | `sp_record_daily_register_entry`, `sp_record_property` | `register.daily` / `property.record` (Station Clerk / Moharrir, own station). |
| Beat patrol field notes | `sp_record_beat_report` | `beat.report` (Beat Officer, assigned beat area only). |
| Review incident / authorize FIR (s.154) | `sp_review_incident`, `sp_mark_duplicate` | `incident.review` + `fir.register` (in-scope SHO only; `50140`, `50222`, `50361`). |
| Assign / Reassign IO to case | `sp_assign_officer` | `case.assign` (SHO) or `case.reassign` (SHO/SDPO/SP) in scope (`50102`, `50361`). ASI+ normal (`50355`), SI+ serious (`50356`), Inspector+/JIT Murder (`50357`). |
| Case diary & suspect identification | `sp_add_case_diary_update`, `sp_identify_suspect` | `case.update_diary` / `suspect.identify` + active assignment on case (`50360`, `50364`). |
| Record s.161 statement | `sp_record_statement` | `statement.record` + active assignment on case. Immutable once recorded. |
| Issue summons / record outcome | `sp_issue_summons`, `sp_record_summons_outcome` | Assigned IO (`summons.issue`) or in-scope SHO (`summons.approve`). |
| Custody entry, production, remand, exit | `sp_start_custody`, `sp_record_custody_production`, `sp_grant_remand`, `sp_end_custody` | Assigned IO (`arrest.record`/`remand.apply`), Custody Duty Officer (`custody.record_entry`/`production`/`exit`), or SHO (`custody.supervise`). 24h s.61 & 15d s.167 rules enforced. |
| Record court bail petition / decision | `sp_record_bail_application`, `sp_record_bail_decision` | Assigned IO / SHO (`bail.record`) or SDPO/SP (`finalreport.review`). Court decision only; allowed even for Murder. |
| Link related cases / Form JIT | `sp_link_cases_coordination`, `sp_create_case_team_member` | `case.link` (FIRs never merged); JIT requires High/Critical priority + in-scope SHO (`case.assign`) + SP (`team.create`). |
| Final report (s.173) 4-tier workflow | `sp_prepare_final_report` -> `sp_forward_final_report` -> `sp_check_final_report` -> `sp_approve_final_report` -> `sp_record_magistrate_decision` | Assigned IO (`finalreport.prepare`) -> SHO (`finalreport.forward`) -> SDPO (`finalreport.review`) -> SP (`finalreport.approve`) -> Magistrate order recorded. Self-review/self-approval blocked (`50358`, `50313`, `50359`, `50369`). |
| Close or reopen a case | `sp_change_case_status` | In-scope SHO / SDPO / SP (`case.close`, `50186`, `50361`). Needs SDPO-reviewed final report, no suspect in custody, all evidence disposed; Cancellation/Untraced requires Magistrate `Accepted` (`50365`). |
| Manage positions & accounts | `sp_assign_officer_designation`, `sp_end_officer_designation`, `sp_admin_*` | Administrator (`admin.designations`, `admin.users`, `admin.stations`). No case actions. |

## 4. Error Code Ranges (Phase 10–11 Additions)
- `50350`–`50359`: Designation deletion block, FIR deletion block, complaint authority, IO rank thresholds (`50355`–`50357`), final report forwarding & distinct-reviewer guards.
- `50360`–`50369`: Data-driven RBAC permission denied (`50360`), geographic scope denied (`50361`), active case assignment required (`50364`), Magistrate acceptance required before closing Cancellation/Untraced (`50365`), front-desk / register / urgent validation (`50366`–`50368`), SP final approval validation (`50369`).
- `50370`–`50388`: Bail immutability & rules, JIT/Specialized Team rules, case coordination links, single current SHO/SDPO & minimum rank rules.

See also: `docs/police_hierarchy.md`, `docs/suspect_custody_rules.md`, `docs/court_rules.md`.
