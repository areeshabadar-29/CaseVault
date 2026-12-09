# Member B report sections: incidents and cases

Written for the final report. Section 4 is the uncertainty table for the rows owned by B. Each row names the real database object and the test that shows it.

## 1. Case workflow in one page

An **incident** is a raw report. A **case** is a formal investigation that an SHO or senior command officer decides to open. an SHO or senior command officer reviews every incident and chooses one of four outcomes:

1. **Case Opened:** a case is created (Open Unassigned) and linked to the incident as its Original.
2. **Duplicate:** the incident is marked as a duplicate of an earlier one (section 2).
3. **No Investigation Required:** no case; the incident is kept with the reason, the reviewer and the time.
4. **Invalid:** the report is false or not an incident; it is kept for the record and is final.

After that, the case moves through Open Unassigned, Open Assigned, Under Investigation, On Hold, Closed and Reopened. A trigger rejects every illegal jump. Only an SHO or senior command officer can review, assign, close or reopen. Every change writes an investigation update and an audit row.

**Who owns an incident that gets no case?** The incident stays in the table with its station. The SHO / SP of that station is responsible for it, and it can be reviewed again later if new information arrives (U7).

**The system suggests, the SHO / SP decides.** `v_similar_incident_candidates` only flags incidents of the same category, in the same area (or from the same complainant), within three days. It never marks a duplicate and never merges anything.

## 2. Duplicates: three situations

A duplicate is the same crime reported again. It is never given its own case. `sp_mark_duplicate` looks at the original and does one of three things:

| Situation | What happens | Test |
| --- | --- | --- |
| Original has no case yet (U1) | The second incident becomes Duplicate (status 4) and points at the original. Nothing else is created. The original goes to Under Review so it still gets its own decision. | S1 |
| Original already has an open case (U2) | The report is linked to the same case as a Duplicate Report and an update note tells the investigators. No new case and no new investigator. | S2 |
| Original's case is closed (U3) | The report is attached and flagged with a "consider reopening" note. The case stays Closed. an SHO or senior command officer decides whether to reopen it, with a reason. | S3 |

Protection against mistakes:
- A duplicate cannot point at itself, and cannot point at another duplicate (no chains).
- A duplicate cannot get its own case.
- A mistaken duplicate can be reversed by an SHO or senior command officer through `sp_review_incident`: the link is cleared, the incident goes back to Under Review, a note is left on the case and the reversal is audited (U5).

**Duplicate versus separate versus related.** Same crime reported twice: duplicate. Two different crimes of the same category: separate incidents and separate cases, because a category only classifies (U9). Two different crimes with something in common, such as the same suspect: separate cases that are linked (section 3).

## 3. Related cases

Two cases can look connected, for example two thefts with the same method (U19). They stay **separate cases**; each keeps its own incident, complainant, officers and evidence (U22). `sp_link_related_cases` only records the connection.

- The pair is stored with the **smaller case id first**, whichever order the caller uses. The table also enforces `case_id_1 < case_id_2`, so a case cannot link to itself and 101-102 and 102-101 cannot both exist (U20).
- The same pair with the same relationship type cannot be stored twice (unique constraint).
- Status is Suspected, Confirmed or Disproved. Any Active officer may raise a Suspected link; Confirmed and Disproved need an SHO or senior command officer. A wrong suspicion is marked Disproved, never deleted (U21).
- Both cases get a timeline note and the link is audited.

Test: S6.

## 4. Uncertainty table (rows owned by B)

| # | Situation | What the system does | Enforced by | Shown by |
| --- | --- | --- | --- | --- |
| U1 | Duplicate, original has no case | Marked Duplicate, points at original, no case | `sp_mark_duplicate`, `incidents.duplicate_of_incident_id` | S1 |
| U2 | Duplicate, original has a case | Linked to the same case, update note, no new case | `sp_mark_duplicate`, `case_incidents.link_type`, `investigation_updates` | S2 |
| U3 | Duplicate, original's case closed | Attached and flagged; SHO / SP decides on reopening | `sp_mark_duplicate`, `sp_change_case_status` | S3 |
| U4 | Duplicate of itself or of a duplicate | Rejected | CHECK `duplicate_of_incident_id <> incident_id`, `trg_incidents_duplicate_rules`, `sp_mark_duplicate` | test_triggers_b, test_review_duplicate_b |
| U5 | Duplicate marked by mistake | Reversed by an SHO or senior command officer, back to Under Review, audited | `sp_review_incident` (REVERSE_DUPLICATE) | test_review_duplicate_b |
| U6 | No investigation needed | No case; reason, reviewer and time kept | `sp_review_incident`, `incidents.review_reason`, `reviewed_by`, `reviewed_at` | S5 |
| U7 | New information on a closed-as-no-investigation incident | Reviewed again; Case Opened creates a case | `sp_review_incident` | S5 |
| U8 | Report is false | Marked Invalid, kept, final | incident status Invalid, `sp_review_incident` | test_review_duplicate_b |
| U9 | Two different crimes of the same category | Separate incidents and cases; the category never links | `incidents.category_id` (design rule) | none, design rule |
| U10 | Incidents that look alike | Only flagged for the SHO / SP | `v_similar_incident_candidates` | test_views_b, S1 |
| U12 | Anonymous complainant | Accepted | nullable `incidents.complainant_id` | seed data |
| U13 | Occurred after reported | Rejected | CHECK `occurred_at <= reported_at` | schema |
| U14 | IO without SHO authority reviews an incident | Rejected | `fn_is_sho_or_above` in `sp_review_incident` | test_review_duplicate_b |
| U15 | Duplicate given its own case | Rejected | `trg_case_incidents_no_case_for_duplicate` | test_triggers_b |
| U16 | Case with nobody assigned | Open Unassigned, listed for the SHO / SP | `v_unassigned_cases` | test_views_b |
| U17/U18 | One investigator on many cases; many investigators on one case | Allowed; one Primary plus Support | `case_assignments`, unique index one active Primary | test_sp_assign_officer_b |
| U19 | Same suspect or method in different cases | Cases stay separate, link recorded | `case_relationships`, `sp_link_related_cases` | S6 |
| U20 | Link to itself or the same pair twice or in reverse | Rejected; smaller id first | CHECK `case_id_1 < case_id_2`, UNIQUE, LEAST and GREATEST | S6, test_link_cases_b |
| U21 | Suspected connection is false | Marked Disproved, kept | `case_relationships.relationship_status` | test_link_cases_b |
| U22 | Related cases should be merged | Not merged | design rule | none, design rule |
| U23 | Investigator replaced | Old Primary ends with an end date; new Primary added | `case_assignments.end_date`, `sp_assign_officer` | test_sp_assign_officer_b |
| U24 | Officer on leave, suspended or retired assigned | Rejected | `trg_case_assignments_active_officer`, `sp_assign_officer` | test_triggers_b |
| U25 | Illegal status change | Rejected | `trg_cases_status_transition`, `sp_change_case_status` | test_triggers_b, test_change_status_b |
| U26 | Closed case reopened | Needs reason and SHO / SP; old and new status recorded | `sp_change_case_status`, `investigation_updates` | S3, test_change_status_b |
| U27 | Closing with no updates or open evidence | Rejected | `sp_change_case_status`, `fn_case_has_open_evidence` | test_change_status_b |
| U28 | Complainant withdraws | SHO / SP closes with outcome Withdrawn, reason recorded | `cases.closure_outcome`, `sp_change_case_status` | test_change_status_b |
| U29 | Two SHOs / SDPOs act at once | Transaction with a row lock; the second waits | `UPDLOCK, HOLDLOCK`, unique index on active Primary | test_sp_assign_officer_b |
| U30 | Which station owns a case | No station column; taken from the Original incident | one Original per case (filtered unique index), `incidents.station_id` | schema |
| U31 | Closed before opened | Rejected | CHECK `closed_at >= opened_at` | schema |
| U35 | Cover officer from another station | Allowed because an SHO or senior command officer creates the assignment | `sp_assign_officer`, `fn_is_sho_or_above` | test_sp_assign_officer_b |

## 5. Known gaps and differences (say these before the examiner finds them)

- **U11 (station correction during review):** the incident keeps its station and the area gives the jurisdiction, but `sp_review_incident` does not change the station. an SHO or senior command officer would currently correct it with a normal update. Not implemented as a separate step.
- **U5 and "nothing is deleted":** reversing a duplicate removes the Duplicate Report row from `case_incidents` (the link is only a connection). The reversal is audited and a note stays on the case timeline.
- **Procedure parameter order:** `sp_review_incident` and `sp_link_related_cases` take the reviewer after the outcome and have extra optional parameters. The behaviour matches the taskbook.
- **Seed data:** 1 closed case instead of 2; see `seed_counts.md`.
- **Optional scenarios S4 and S8:** covered by `test_triggers_b` and `test_change_status_b` but not as separate scenario scripts.
- **Wording in the uncertainties document:** U29 mentions `SELECT ... FOR UPDATE` and U44 mentions MySQL. We use SQL Server, so the equivalents are `UPDLOCK, HOLDLOCK` and a filtered unique index.
