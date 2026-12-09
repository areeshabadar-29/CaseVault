# Case Workflow (Member B — Pakistani Punjab Police District Lifecycle)

How a citizen complaint becomes an FIR and case, how investigations progress under Pakistani criminal procedure (CrPC), and which database procedure or trigger enforces every rule. CaseVault manages the police investigation lifecycle and never replaces the courts.

## 1. Lifecycle Overview

```
Citizen Complaint recorded by Reporting Officer / Muharrir or Duty Officer (sp_record_complaint)
      |
      v
Initial Review by SHO (sp_review_incident)
      |
      +-- Cognizable legal section(s) -----> FIR Registered (CrPC s.154) -> Case Opened
      |                                            |
      |                                            v
      |                                      SHO assigns IO (sp_assign_officer: ASI+, SI+ serious, Insp+/JIT Murder)
      |                                            |
      |                                            v
      |                                      Investigation In Progress
      |                                      (scene visit, s.161 statements, evidence, summons, case_links, JIT)
      |                                            |
      |                                            v
      |                                      Suspect Identified -> Arrested (24h limit s.61)
      |                                            |
      |                                            v
      |                                      Magistrate Production -> Physical Remand (<=15d s.167) / Judicial Custody
      |                                      (Bail court orders tracked separately in bail_records)
      |                                            |
      |                                            v
      |                                      Final Report s.173 (Challan / Untraced / Cancellation Recommended / Insufficient Evidence)
      |                                      IO prepares -> SHO forwards -> SDPO (DSP+) reviews -> Magistrate decision recorded
      |                                            |
      |                                            v
      |                                      Closed by SHO / SDPO / SP (reopenable on new evidence)
      |
      +-- Non-cognizable legal section(s) -> Daily Register / Roznamcha (CrPC s.155) + Referred to Magistrate (v_daily_register)
      +-- Duplicate -----------------------> Linked to original incident / case (never creates a second case)
      +-- Invalid -------------------------> Kept on record as final
```

Classification as cognizable vs non-cognizable always comes from `legal_sections.is_cognizable`, never from the complaint title. Separate FIRs are never merged and FIRs can never be deleted (`trg_firs_block_delete`, error `50351`).

## 2. Statuses

### Incident Statuses
| ID | Incident Status | Meaning |
| :---: | :--- | :--- |
| 1 | Reported | Complaint recorded by Reporting Officer / Muharrir or Duty Officer |
| 2 | Under Review | SHO is reviewing the complaint |
| 3 | Case Opened | Cognizable offence; FIR registered under s.154 and case opened |
| 4 | Duplicate | Same event as another incident |
| 5 | No Investigation Required | Daily Register (Roznamcha, s.155) entry / non-cognizable referral to Magistrate |
| 6 | Invalid | False/unverified complaint; final, kept on record |

### Case Statuses
Legacy IDs `1..6` (`Open Unassigned`, `Open Assigned`, `Under Investigation`, `On Hold`, `Closed`, `Reopened`) are preserved alongside all Pakistani workflow statuses `7..19`:
- `7 Complaint Submitted`, `8 Under Initial Review`, `9 FIR Registered`, `10 Investigation Assigned`, `11 Investigation In Progress`, `12 Suspect Identified`, `13 Arrested`, `14 Awaiting Court Proceedings`, `15 Bail Granted`, `16 Bail Rejected`, `17 Challan Submitted`, `18 Untraced`, `19 Cancellation Recommended`, `5 Closed`.
- Bail outcomes are stored separately in `bail_records` so bail status never overwrites investigation progress.

## 3. Who May Do What

| Action | Procedure | Authority Rule |
| :--- | :--- | :--- |
| Record complaint & sections | `sp_record_complaint` | Reporting Officer / Muharrir, Duty Officer, or SHO (`50352`). |
| Review incident / register FIR (s.154) or Daily Register (s.155) | `sp_review_incident` | SHO, SDPO, SP, or DPO/CPO (`50140`, `50222`). |
| Mark duplicate | `sp_mark_duplicate` | SHO, SDPO, SP, or DPO/CPO (`50120`). Reason required. |
| Assign IO to case | `sp_assign_officer` | SHO, SDPO, SP, or DPO/CPO (`50102`). Active officer only. ASI+ normal (`50355`), SI+ serious (`50356`), Inspector+ or approved JIT for Murder (`50357`). |
| Change case status | `sp_change_case_status` | Legal transition only (`trg_cases_status_transition`). Close/Reopen: SHO, SDPO, SP, or DPO/CPO (`50186`). |
| Record s.161 statement | `sp_record_statement` | Assigned IO or SHO+. Immutable once recorded. |
| Issue summons / record outcome | `sp_issue_summons`, `sp_record_summons_outcome` | Assigned IO or SHO+. Finished summons immutable. |
| Record arrest / remand / end custody | `sp_start_custody`, `sp_grant_remand`, `sp_end_custody` | Assigned IO or SHO+. 24h limit (s.61); max 15d physical remand (s.167). |
| Record court bail petition / decision | `sp_record_bail_application`, `sp_record_bail_decision` | Assigned IO or SHO+. Court decision only (never decided by app); allowed even for Murder. |
| Link related cases (IO coordination) | `sp_link_cases_coordination`, `sp_link_related_cases` | Active officer raises; SHO, SDPO, or SP confirms/disproves. FIRs never merged. |
| Form Specialized Team / JIT | `sp_create_case_team_member` | High or Critical priority cases only; requires separate SHO and SP-level approval (`50375`–`50378`). |
| Final report (s.173) | `sp_prepare_final_report` -> `sp_forward_final_report` -> `sp_check_final_report` -> `sp_record_magistrate_decision` | IO prepares -> SHO forwards (`50358`) -> SDPO (DSP+, `50312`) reviews -> Magistrate decision recorded. Self-forwarding and self-review are blocked (`50358`, `50313`, `50359`). |

## 4. Closing and Reopening a Case (`sp_change_case_status`)

A case can be closed (`status_id = 5`) only when:
1. the caller is an Active **SHO, SDPO, SP, or DPO/CPO** (`50186`);
2. a closure outcome is given (`Solved`, `Unsolved`, `Withdrawn`, `Insufficient Evidence`);
3. the case has at least one investigation update (`50191`);
4. all evidence on the case has a final disposition (`fn_case_has_open_evidence = 0`, `50192`);
5. an SDPO-reviewed, non-rejected, current final report exists (`50301`);
6. for `Cancellation Recommended` / `Cancellation` or `Untraced` status, the Magistrate's decision is recorded as `Accepted` (`50365`);
7. no suspect of the case is still `In Custody` (`50302`).

Closing ends all active assignments without deleting history. Reopening (`status_id = 6`, allowed for Closed and Untraced cases on new evidence) requires SHO/SDPO/SP authority and marks prior final reports as history (`is_current = 0`).

## 5. Advisory Flags & Audit Trail

- `v_system_flags` flags Late FIRs (`SDPO`), Custody >24h without Magistrate order (`SHO`), Remand at/over 15 days (`SDPO`), Overdue Summons (`Investigation Officer`), and Overloaded IOs (`SHO`) without acting automatically.
- Every procedure writes to append-only `audit_logs` via `sp_write_audit` and uses `SET XACT_ABORT ON`, `TRY/CATCH`, and `UPDLOCK, HOLDLOCK` on case rows.

See also: `docs/police_hierarchy.md`, `docs/suspect_custody_rules.md`, `docs/court_rules.md`.
