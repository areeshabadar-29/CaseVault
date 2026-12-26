# Case Workflow (Punjab Police District & Independent Public Prosecution Lifecycle)

How a citizen complaint arrives at the Front Desk, becomes an FIR under CrPC s.154 (or Roznamcha entry under s.155), progresses through Investigation Wing inquiry and audited lock-up custody, undergoes **7-stage CrPC s.173 & PCPSA 2006 Public Prosecutor scrutiny**, and records certified individual-suspect and whole-case judicial dispositions. Every write is enforced via `dbo.fn_officer_can_in_station`, stored procedures, and table triggers; CaseVault never replaces the courts.

## 1. Primary 5-Stage Legal Lifecycle & Parallel Investigation Workflows

```
Primary Legal Lifecycle (Case Detail Dossier):
  [1. FIR (s.154)] ---> [2. Investigation] ---> [3. Prosecution (PCPSA s.9)] ---> [4. Court] ---> [5. Disposition]

Associated Parallel Workflows (optional / suspect-specific, NOT linear prerequisites):
  • Arrest, Lock-Up Custody (CrPC s.61/167) & Court Bail Orders (CrPC s.497/498) — tracked per individual suspect
  • Physical Evidence, Malkhana Chain of Custody (Reg. XIX) & PFSA Forensics — append-only transfers + SHA-256
  • Summons, Arrest Warrants, Proclaimed Offenders (s.87/88), JITs & Art. 18A Change of Investigation Boards
```

## 2. Detailed 7-Stage Statutory Execution Flow

```
1. Citizen Complaint Intake (FDO / DO / Moharrir) -> sp_report_incident + Complaint E-Tag & salted 6-digit PIN
   [Duty Officer may flag urgent: sp_forward_urgent_incident]
      |
      v
2. Initial Legal Classification by Station SHO (sp_review_incident — incident.review + fir.register)
   +-- Cognizable legal section(s) REQUIRED (0 sections blocked: 50601; non-cognizable-only blocked: 50222)
   |     -> FIR Registered (CrPC s.154; delay_reason captured; challan_due_at = registered_at + 14d) -> Case Opened
   |     -> Moharrir records FIR Book No (sp_record_fir_in_register) & Register XIX property
   |     -> In-Charge Investigation assigns Primary IO (sp_assign_officer: ASI+, SI+ serious, Insp+/JIT Murder)
   |     -> Investigation Execution (Assigned IO: Case Diary, s.161 Police Statements, s.164 Judicial Magistrate
   |        Certified Copies, Malkhana/PFSA Evidence, Summons, Case Links, SP JIT, Art. 18A Standing Boards)
   |     -> Independent Per-Suspect Custody & Bail:
   |          • Arrest -> 24h CrPC s.61 clock -> Magistrate production -> Physical Remand <=15d (mandatory Court +
   |            court_order_no: 50610; late order permanently flags had_24h_breach / CUSTODY_LATE_BREACH)
   |          • Judicial Custody Transfer requires BOTH receiving prison AND jail_warrant_no (50611)
   |          • Bail orders require court_order_no (50621) and update ONLY suspect_details.bail_state (NEVER case status: 50620)
   |     -> 7-Stage Final Report (CrPC s.173 — Complete / Interim / Supplementary) & Public Prosecution:
   |          Stage 1: Assigned IO prepares (sp_prepare_final_report; historical filings preserved with is_current = 0)
   |          Stage 2: In-Charge Investigation forwards (sp_forward_final_report; self-forward blocked: 50358)
   |          Stage 3: DSP Investigation / SP Inv reviews (sp_check_final_report; skip-forward blocked: 50602)
   |          Stage 4: SP Inv / DIG Inv approves (sp_approve_final_report; self-approve blocked: 50369)
   |          Stage 5: Submitted to in-jurisdiction Public Prosecutor (sp_submit_to_prosecution; skip-approval: 50603;
   |                   cross-division prosecutor blocked: 50607) -> 3-day statutory scrutiny clock (PCPSA 2006 s.9)
   |                   • Assigned prosecutor owns review; silent takeover by another prosecutor blocked (50607)
   |                   • Senior DDPP/DPP/PG may formally reassign with written reason (sp_reassign_prosecutor -> prosecution_reassignments)
   |                   • Interim reports require mandatory PCPSA 2006 s.9(6) delay evaluation before acceptance (50604)
   |                   • Return for Correction (deficiencies required: 50604) <-> IO/IC_INV Resubmission (Cycle N+1)
   |          Stage 6: Assigned Public Prosecutor files in Competent Court with court_filing_no (sp_file_report_in_court)
   |                   -> sets court_submitted_at (TRUE CrPC s.173 SLA anchor; on-time Interim preserved even when superseded!)
   |          Stage 7: Certified Magistrate Order recorded (sp_record_magistrate_decision: mandatory judicial_order_no 50621,
   |                   competent court consistency 50623, decided_on >= court_submitted_at 50318, skip-filing blocked 50606)
   |                   -> Certified Judicial Dispositions (sp_record_judicial_disposition -> immutable judicial_dispositions):
   |                        • Individual Suspect Verdicts recorded independently (Acquitted / Convicted / Discharged / Compounded)
   |                          without prematurely closing the case or ending IO assignments while other suspects remain pending!
   |                        • Whole-Case Disposal permitted only when all named suspects are disposed (blocks premature closure
   |                          or contradictory uniform Acquitted/Convicted on mixed-verdict cases with 50624; mixed cases close via
   |                          'Disposed by Court').
   +-- Non-cognizable legal section(s) -> Daily Register / Roznamcha (CrPC s.155) + Referred to Magistrate
   +-- Duplicate -----------------------> Linked via case_incidents (never spawns duplicate case or chains)
   +-- Invalid -------------------------> Kept on record as final
```

## 3. Case Statuses (27 Statuses — Police Stages vs. Prosecution vs. Judicial Outcomes)

- **Active Police Investigation Stages (`1–14`, `17–19`):** `Open Unassigned`, `Open Assigned`, `Under Investigation`, `On Hold`, `Closed`, `Reopened`, `Complaint Submitted`, `Under Initial Review`, `FIR Registered`, `Investigation Assigned`, `Investigation In Progress`, `Suspect Identified`, `Arrested`, `Awaiting Court Proceedings`, `Challan Submitted`, `Untraced`, `Cancellation Recommended`.
- **Blocked Whole-Case Bail Statuses (`15–16`):** `Bail Granted` and `Bail Rejected` are retained only as historical lookup rows and **blocked on `sp_change_case_status` and `trg_cases_compliance_guards` (`50620`)** so multi-suspect bail is tracked strictly per suspect on `bail_records` & `suspect_details.bail_state`.
- **Prosecution & Court-Controlled Statuses (`20–27`):** `20 Under Prosecution Scrutiny`, `21 Returned by Prosecutor`, `22 Challan Filed in Court`, `23 Under Trial`, `24 Cancelled by Magistrate`, `25 Acquitted`, `26 Convicted`, `27 Disposed by Court` — **ALL `20–27` are blocked on ordinary police `sp_change_case_status` (`50621`)** and can ONLY be reached through the prosecution/judicial procedures.

## 4. Compliance & Integrity Error Code Reference (`50600–50649`)

| Error Code | Statutory / Integrity Guardrail Enforced |
| :---: | :--- |
| `50601` | FIR registration under CrPC s.154 requires at least one cognizable legal section |
| `50602` | DSP/SP Investigation cannot review a final report before In-Charge Investigation forwards it |
| `50603` | Final report requires SP/DIG Investigation approval before submission to Public Prosecutor (and non-empty correction note on resubmission) |
| `50604` | Active Public Prosecutor required; Return for Correction requires written defects; Interim acceptance requires PCPSA 2006 s.9(6) delay evaluation |
| `50605` | Formal court filing requires assigned Public Prosecutor (`prosecution.file_court`), Accepted status, and `court_filing_no` |
| `50606` | Magistrate decision blocked before internal SP/DIG approval AND Public Prosecutor court filing |
| `50607` | Prosecutor jurisdiction scope check (district/division), anti-hijack assigned-prosecutor ownership check, and senior-prosecutor-only reassignment |
| `50608` / `50609` | Immutability and no-delete guards on `prosecution_reviews`, `prosecution_reassignments`, and `judicial_dispositions` |
| `50610` | Physical remand under CrPC s.167 requires Court/Magistrate, `court_order_no`, and `order_date >= arrested_at` |
| `50611` | `Judicial Remand` blocked in police-remand proc; Judicial custody transfer requires BOTH `judicial_prison_name` AND `jail_warrant_no` |
| `50615` | Article 18A Standing Board recommendation by sitting member is mandatory before Competent Authority order |
| `50616` | Article 18A incoming Investigation Officer cannot hold a lower rank than the outgoing Primary IO |
| `50617` | Article 18A requires an active Standing Board with active Chairperson and quorum (`>= 2` active members) |
| `50618` | Article 18A incoming Investigation Officer MUST belong to the Investigation Wing (Police Order 2002 Art. 18) |
| `50619` | `transfer_standing_boards` rows cannot be deleted |
| `50620` | Whole-case `Bail Granted` / `Bail Rejected` status blocked — record bail per individual suspect |
| `50621` / `50622` | Prosecution/court statuses (`20–27`) blocked on `sp_change_case_status`; mandatory non-empty court order ref on bail, Magistrate decision, and judicial dispositions |
| `50623` | Court consistency check and `decision/judgment_date >= court_submitted_at` validation |
| `50624` | Multi-suspect judicial outcome guards: blocks premature whole-case disposal while other suspects remain pending, blocks contradictory verdict flips, and requires `'Disposed by Court'` for mixed-verdict cases |
| `50625` | CrPC s.161 vs s.164 authority separation (`Police IO` vs `Judicial Magistrate` + `magistrate_order_ref`) |

See also: [PAKISTAN_POLICE_COMPLIANCE.md](PAKISTAN_POLICE_COMPLIANCE.md), [police_hierarchy.md](police_hierarchy.md), [suspect_custody_rules.md](suspect_custody_rules.md), [court_rules.md](court_rules.md).
