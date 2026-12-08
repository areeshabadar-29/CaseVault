# Case workflow (Member B)

How a report becomes a case, how cases move, and which rule enforces each step. Every rule below is enforced in the database (procedure or trigger), not left to the application.

## 1. Big picture

```
Incident reported (1)
      |
      v
Under Review (2) --- supervisor decides, via sp_review_incident ---+
      |                       |                  |                  |
      v                       v                  v                  v
Case Opened (3)        Duplicate (4)   No Investigation (5)    Invalid (6)
creates a case         points at the   kept with reason,       final, kept
(status Open           original        reviewer and time       for the record
Unassigned)            incident        (can be reviewed again)
```

An incident is a report. A case is the investigation. One case can hold several incidents (the original plus duplicate reports).

## 2. Statuses

| Incident status | Meaning |
| --- | --- |
| 1 Reported | New, nobody has looked at it. |
| 2 Under Review | A supervisor is deciding. |
| 3 Case Opened | A case exists for it. |
| 4 Duplicate | Same event as another incident. |
| 5 No Investigation Required | Reviewed, no case needed. |
| 6 Invalid | Not a real incident. Final. |

| Case status | Meaning |
| --- | --- |
| 1 Open Unassigned | Case exists, no officer yet. |
| 2 Open Assigned | A Primary officer is assigned. |
| 3 Under Investigation | Work in progress. |
| 4 On Hold | Paused. |
| 5 Closed | Finished, with a closure outcome. |
| 6 Reopened | A supervisor reopened a closed case. |

## 3. Allowed case moves (trigger `trg_cases_status_transition`)

| From | To |
| --- | --- |
| Open Unassigned | Open Assigned (only through `sp_assign_officer`), Closed |
| Open Assigned | Under Investigation, On Hold, Closed |
| Under Investigation | On Hold, Closed |
| On Hold | Under Investigation, Closed |
| Closed | Reopened |
| Reopened | Under Investigation, On Hold, Closed |

Any other jump (for example Open Unassigned straight to Under Investigation) is rejected by the trigger with error 50210. Closing and reopening are supervisor only.

## 4. Who may do what

| Action | Procedure | Rule |
| --- | --- | --- |
| Review an incident (open case, duplicate, no investigation, invalid) | `sp_review_incident` | Supervisor only. |
| Mark a duplicate | `sp_mark_duplicate` | Supervisor only. Reason required. |
| Assign an officer | `sp_assign_officer` | Supervisor only. Officer must be Active (not On Leave). |
| Change case status | `sp_change_case_status` | Legal move only. Close and reopen: supervisor only, note required. |
| Link related cases | `sp_link_related_cases` | Suspected: any Active officer. Confirmed or Disproved: supervisor. |

## 5. The scenarios

**Duplicate, original has no case yet (S1).** The second incident becomes Duplicate (4) and points at the original. No new case is created. The original goes to Under Review so it still gets a decision.

**Duplicate, original already has an open case (S2).** The duplicate is attached to the same case in `case_incidents` as a Duplicate Report, and the case gets an update note so investigators see it. No new case.

**Duplicate, original's case is closed (S3).** The report is attached and flagged with a "consider reopening" note. The case stays Closed. A supervisor decides whether to reopen it with `sp_change_case_status`.

**Incident needs no investigation (S5).** It becomes No Investigation Required (5), keeping the reason, the reviewer and the time. No case is created. If it is reviewed again later, `sp_review_incident` can open a case.

**Two similar thefts, then a link (S6).** Each theft keeps its own case. `sp_link_related_cases` stores the link with the smaller case id first, whichever order the caller gave. Entering the same link again is rejected (unique constraint, and the procedure gives the message "This relationship already has that status.").

## 6. Duplicate safety rules (trigger `trg_incidents_duplicate_rules`)

- An incident cannot be a duplicate of itself.
- An incident cannot be a duplicate of another duplicate; it must point at the real original.
- A duplicate never gets its own case (`trg_case_incidents_no_case_for_duplicate`).
- A supervisor can reverse a mistaken duplicate; the link row is removed and a note is left on the case.

## 7. Assignment rules

- The first Primary officer moves the case from Open Unassigned to Open Assigned and writes an update row.
- A new Primary ends the previous Primary's assignment.
- Temporary Cover is tied to the officer's leave record.
- Only an Active officer can be assigned (`trg_case_assignments_active_officer`). Seed officer 4 (On Leave) is Primary on case 7 because seed data loads before the triggers.
- Closing a case ends all its active assignments.

## 8. Closing a case (`sp_change_case_status`)

A case can close only when:
1. the caller is a supervisor;
2. a closure outcome is given: Solved, Unsolved, Withdrawn or Insufficient Evidence;
3. the case has at least one investigation update;
4. all evidence on the case is in a final state (`fn_case_has_open_evidence` = 0).
5. a checked, non-rejected, current final report exists (error 50301, see section 12);
6. no suspect of the case is still In Custody (error 50302, see section 13).

Reopening needs a supervisor and a reason.

## 9. Audit trail

Every procedure writes a row to `audit_logs` (ASSIGN_OFFICER, MARK_DUPLICATE, OPEN_CASE, REVIEW_INCIDENT, REVERSE_DUPLICATE, LINK_CASES, CHANGE_CASE_STATUS). Each change to a case also writes an `investigation_updates` row.

## 10. How each procedure protects itself

- `SET XACT_ABORT ON` and TRY/CATCH: on any error the whole step is rolled back and the error is re-thrown.
- `UPDLOCK, HOLDLOCK` on the case row so two supervisors cannot change the same case at the same moment.
- Errors use numbers 50100 and above, so a failure is easy to tell apart from a system error.

## 11. Known differences from the taskbook

- The parameter order of `sp_review_incident` and `sp_link_related_cases` follows our implementation (reviewer after the outcome) and adds extra optional parameters. The behaviour is the same.
- Seed data: 1 closed case, not 2 (see `seed_counts.md`).

## 12. Later additions (professor feedback, Dec 3)

The system flags problems and the supervisor decides. Nothing is deleted: history is kept (for example with `is_current`), and late events are recorded and flagged, not blocked.

**FIR at review (CrPC s.154).** When `sp_review_incident` gives the outcome Case Opened, the FIR is registered in the same step. The FIR number is the next number for that station and year. Sections are passed as `@section_ids` and at least one must be cognizable. `sp_add_fir_section` adds more sections later. The Primary officer on a case must be at least a Sub-Inspector (error 50300).

**Non-cognizable incidents (s.155).** They are not opened as cases. They go to the daily register, shown in `v_daily_register`.

**Summons.** `sp_issue_summons` calls a case participant, and `sp_record_summons_outcome` records Appeared, Did Not Appear or Cancelled. A finished summons cannot be changed. The issuer must be a supervisor or assigned to the case.

**Final report (s.173).** `sp_prepare_final_report` is allowed while the case is Under Investigation, On Hold or Reopened. A supervisor of rank Inspector or above checks it (`sp_check_final_report`). The magistrate's decision is recorded with `sp_record_magistrate_decision`, with the court as an optional parameter. Reopening a case marks its final reports as no longer current.

## 13. Custody and court

Suspect custody and remand rules are in `suspect_custody_rules.md`; courts and hearings are in `court_rules.md`. Closing a case is blocked while a suspect is still In Custody (50302).
