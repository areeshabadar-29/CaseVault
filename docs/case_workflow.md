# Case Workflow (Punjab Police District & Public Prosecution Lifecycle)

How a citizen complaint arrives at the Front Desk, becomes an FIR under CrPC s.154 (or Roznamcha entry under s.155), progresses through Investigation Wing inquiry and verified lock-up custody, undergoes **7-stage CrPC s.173 & PCPSA 2006 Public Prosecutor scrutiny**, and records certified judicial dispositions. Every write is enforced via `dbo.fn_officer_can_in_station` and table triggers; CaseVault never replaces the courts.

## 1. End-to-End 7-Stage Lifecycle

```
Citizen Complaint at Front Desk / Shift Desk (sp_report_incident + Complaint E-Tag & 6-digit PIN)
      |   [Duty Officer may flag urgent: sp_forward_urgent_incident]
      v
Initial Legal Review by Station SHO (sp_review_incident — incident.review + fir.register)
      |
      +-- Cognizable legal section(s) REQUIRED (0 sections blocked: 50601; non-cognizable-only blocked: 50222)
      |        -> FIR Registered (CrPC s.154; delay_reason captured; challan_due_at = +14d) -> Case Opened
      |        -> Moharrir enters FIR Book No (sp_record_fir_in_register)
      |        -> In-Charge Investigation assigns IO (sp_assign_officer: ASI+, SI+ serious, Insp+/JIT Murder)
      |        -> Investigation In Progress (Assigned IO ONLY: diary, s.161 statements, s.164 Magistrate copies,
      |           evidence/Malkhana/PFSA, summons, case_links, SP JIT, Art. 18A Standing Boards)
      |        -> Per-Suspect Arrest/Custody (24h s.61, <=15d s.167 with mandatory court_order_no: 50610)
      |           & Per-Suspect Bail Orders (bail_records — NEVER changes whole-case status: 50620)
      |        -> 7-Stage Final Report (CrPC s.173 — Complete / Interim / Supplementary) & Prosecution:
      |             Stage 1: Assigned IO prepares (sp_prepare_final_report)
      |             Stage 2: In-Charge Investigation forwards (sp_forward_final_report)
      |             Stage 3: DSP Investigation / SP Inv reviews (sp_check_final_report; skip-forward blocked: 50602)
      |             Stage 4: SP Inv / DIG Inv approves (sp_approve_final_report; self-approve blocked: 50369)
      |             Stage 5: Submitted to Public Prosecutor (sp_submit_to_prosecution; skip-approval blocked: 50603)
      |                      -> 3-day statutory scrutiny (PCPSA 2006 s.9): Return for Correction <-> Resubmit OR Accept
      |             Stage 6: Public Prosecutor files in Competent Court (sp_file_report_in_court -> sets court_submitted_at)
      |             Stage 7: Magistrate Order recorded (sp_record_magistrate_decision; skip-filing blocked: 50606)
      |                      -> Certified Judicial Disposition (sp_record_judicial_disposition: Under Trial / Acquitted / Convicted / Cancelled)
      |
      +-- Non-cognizable legal section(s) -> Daily Register / Roznamcha (CrPC s.155) + Referred to Magistrate
      +-- Duplicate -----------------------> Linked via case_incidents (never spawns duplicate case or chains)
      +-- Invalid -------------------------> Kept on record as final
```

## 2. Case Statuses (27 Statuses — Separating Police Stages, Prosecution & Judicial Outcomes)

- **Legacy / Active Police Stages (`1–14`, `17–19`):** `Open Unassigned`, `Open Assigned`, `Under Investigation`, `On Hold`, `Closed`, `Reopened`, `Complaint Submitted`, `Under Initial Review`, `FIR Registered`, `Investigation Assigned`, `Investigation In Progress`, `Suspect Identified`, `Arrested`, `Awaiting Court Proceedings`, `Challan Submitted`, `Untraced`, `Cancellation Recommended`.
- **Blocked Whole-Case Bail Statuses (`15–16`):** `Bail Granted` and `Bail Rejected` are retained as historical lookup IDs but **blocked on `sp_change_case_status` and `trg_cases_compliance_guards` (`50620`)** so multi-suspect bail is tracked strictly per suspect on `bail_records` & `suspect_details.bail_state`.
- **Public Prosecution & Certified Judicial Statuses (`20–27`):** `20 Under Prosecution Scrutiny`, `21 Returned by Prosecutor`, `22 Challan Filed in Court`, `23 Under Trial`, `24 Cancelled by Magistrate`, `25 Acquitted`, `26 Convicted`, `27 Disposed by Court` (`24–27` blocked on `sp_change_case_status` with `50621` — set strictly via `sp_record_judicial_disposition`).

## 3. Compliance Error Code Reference (`50600–50649`)

| Error Code | Guardrail Enforced |
| :---: | :--- |
| `50601` | FIR registration under CrPC s.154 requires at least one cognizable legal section |
| `50602` | DSP/SP Investigation cannot review a final report before In-Charge Investigation forwards it |
| `50603` | Final report requires SP/DIG Investigation approval before submission to Public Prosecutor (and valid resubmission note) |
| `50604` | Only an Active Public Prosecutor can scrutinize reports; Return for Correction requires written deficiencies |
| `50605` | Formal court filing requires Public Prosecutor (`prosecution.file_court`), Accepted status, and `court_filing_no` |
| `50606` | Magistrate decision blocked before internal SP/DIG approval AND Public Prosecutor court filing |
| `50608` / `50609` | Prosecution review records are immutable once decided and cannot be deleted |
| `50610` | Physical remand under CrPC s.167 requires BOTH Court/Magistrate identification AND `court_order_no` |
| `50615` | Article 18A Standing Board recommendation by a sitting board member is mandatory before Competent Authority order |
| `50616` | Article 18A incoming Investigation Officer cannot hold a lower rank than the outgoing Primary IO |
| `50619` | `transfer_standing_boards` rows cannot be deleted |
| `50620` | Whole-case `Bail Granted` / `Bail Rejected` status blocked — record bail per individual suspect |
| `50621` / `50622` | Judicial outcomes blocked on `sp_change_case_status`; require `sp_record_judicial_disposition` with court case ref |
| `50625` | CrPC s.161 vs s.164 authority separation (`Police IO` vs `Judicial Magistrate` + `magistrate_order_ref`) |

See also: [PAKISTAN_POLICE_COMPLIANCE.md](PAKISTAN_POLICE_COMPLIANCE.md), [police_hierarchy.md](police_hierarchy.md), [suspect_custody_rules.md](suspect_custody_rules.md), [court_rules.md](court_rules.md).
