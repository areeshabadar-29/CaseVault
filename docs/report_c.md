# Member C report sections: people, statements, evidence and chain of custody

Written for the final report. Section 4 is the uncertainty table for the rows owned by C. Each row names the real database object and the test that shows it. Test files are in `sql/06_tests/`.

## 1. People in one page

A **person** is one row in `persons`, whoever they are. What they are in a particular incident or case (complainant, victim, witness, suspect) is stored separately, so one person can be different things in different places.

- **Two levels.** `incident_participants` records who was involved in a raw incident, before any case exists (U45). `case_participants` records who takes part in a formal case. Both use four roles: Complainant, Victim, Witness and Suspect.
- **The role belongs to the participation, not to the person.** `case_participants` is unique on (case, person, role), so the same role cannot be entered twice for one person in one case. The same person can still be a victim in one case and a suspect in another (U40). In the seed data Hamza Tariq is a victim in case 2 and a suspect in case 4.
- **Suspect details.** `suspect_details` holds an alias and a status (Suspected, Arrested, Released, Cleared, Charged). It shares its key with `case_participants`, so there is at most one row per participation. A guard column `role_in_case`, forced to 'Suspect' by a CHECK, is part of a composite foreign key to `case_participants (participant_id, role_in_case)`. The database therefore refuses a row for a victim or a witness (U48).
- **Unknown suspect.** A placeholder person (`is_placeholder = 1`, no national ID) stands in. When the real person is identified, the participation is pointed at the real person record, and the statements and suspect details stay attached to the participation (U42).
- **National ID.** It is optional, because a child, a foreigner or an unknown person has none. It is stored as text, because a CNIC has dashes and may start with zero. When known it is unique, so a second person with the same ID is rejected. SQL Server's plain UNIQUE allows only one NULL, so uniqueness is a filtered unique index on the non-NULL values (U43, U44). A blank ID is rejected, because two empty strings would collide.
- **The same suspect in several cases.** `v_persons_in_multiple_cases` lists real people (not placeholders) who appear in more than one case, with the case numbers and how many times they are a suspect. It can justify linking the cases with B's `sp_link_related_cases` (U41). In the seed data Rashid Mehmood is a suspect in cases 1 and 7.

Tests: `test_people_c`.

## 2. Statements

A statement belongs to a participation in `case_participants` and records which officer took it and when.

- `sp_record_statement` accepts a statement only from an Active officer who has an active assignment on the participant's case (`fn_has_active_assignment`, U46). It writes an audit row (STATEMENT_RECORDED).
- **Statements are never edited or deleted** (U47). INSTEAD OF triggers refuse every UPDATE and every DELETE. A correction is a new statement, so the history shows what was said and when.
- The text is `NVARCHAR(MAX)`: no fixed length limit and full Unicode, so Urdu text is stored correctly. The old `TEXT` type is deprecated in SQL Server.

Tests: `test_s9_custody_c` (E1 to E4, C3, C5).

## 3. Evidence and chain of custody

The rules are in `docs/custody_rules.md`. In order:

1. **Collect.** `sp_add_evidence` accepts evidence only from an Active officer with an active assignment on the case. The collector becomes the first holder (`evidence.current_holder_id`) and the item starts In Custody. The action is audited as EVIDENCE_ADDED.
2. **Hand over.** `sp_transfer_evidence` works in one transaction. It locks the evidence row (`UPDLOCK, HOLDLOCK`) so two handovers of the same item cannot interleave. It then checks that the sender is the current holder, the receiver is Active, the reason is not blank and the item is not already finished. The insert fires the triggers described below, and the receiver becomes the new holder.
3. **Unbroken chain.** Every transfer starts with the officer who received the previous one. `v_evidence_custody_chain` shows one row per handover with a step number. The recursive query Q3 walks a chain and stops early at a broken link, so `steps_found` smaller than `total_transfers` shows a break.
4. **Holder on leave (S7).** A holder who is on leave cannot hand over, so an SHO or senior command officer must authorize the transfer. The SHO / SP is stored in `evidence_transfers.authorized_by`. Without it the transfer is refused (error 50318). `sp_move_held_evidence` moves every item an officer holds to a cover officer in one transaction. It loops over the items with a cursor and calls `sp_transfer_evidence` for each one. If one item fails, none moves.
5. **Dispositions.** In Custody and In Lab are open. Sent to Court, Returned and Destroyed are final. `sp_set_evidence_disposition` changes the status: the current holder or an SHO or senior command officer may do it, only an SHO or senior command officer may mark an item Destroyed, and a final disposition can never change. A finished item can no longer be transferred.
6. **Closing a case (S10).** `fn_case_has_open_evidence` is true while any item is open. B's `sp_change_case_status` refuses to close the case (error 50192) until every item has a final disposition. After that the close succeeds (U27).
7. **Nothing is deleted or rewritten.** Evidence, transfers and statements cannot be deleted. Transfers and statements cannot be updated. `current_holder_id` can change only through a recorded transfer.

Every rule is checked twice. The procedure checks first and gives a clear message. A trigger checks again, which also stops direct INSERT, UPDATE and DELETE statements.

| Rule | Procedure check | Trigger backstop |
| --- | --- | --- |
| Sender is the current holder | 50315 | `trg_evidence_transfers_validate` 50341 |
| Receiver is Active | 50316 | 50342 |
| authorized_by is an SHO or senior command officer | 50317 | 50343 |
| Holder who is not Active needs an SHO or senior command officer | 50318 | 50344 |
| Finished evidence cannot move | 50314 | 50345 |
| Holder changes only through a transfer | none | `trg_evidence_transfers_set_holder`, `trg_evidence_holder_guard` 50351 |
| No delete | none | `trg_evidence_block_delete` 50346, transfers 50347, statements 50348 |
| No update of transfers or statements | none | 50349 and 50350 |

**Audit.** A's trigger writes EVIDENCE_TRANSFER for every transfer. The procedures add EVIDENCE_ADDED, STATEMENT_RECORDED, EVIDENCE_DISPOSITION and, when an SHO or senior command officer signs, TRANSFER_AUTHORIZED.

**Report 3, evidence log and chain of custody.** `report_app/reports/evidence.js` reads `v_evidence_custody_chain`. Its filters are collected from and to (date range), case, collecting officer and disposition. Every filter value goes in as a SQL parameter, and Export CSV downloads the same rows (cells that start with = + - or @ are neutralised). On a fresh build it shows 19 rows: 18 transfers plus one item that was never transferred. Test: `test_report_c`.

**The five queries** (`sql/04_queries/queries_c.sql`): Q1 the same person across cases (GROUP BY, HAVING, self-join), Q2 evidence never transferred (LEFT JOIN, IS NULL), Q3 the custody chain (recursive CTE), Q4 transfers per item (window functions ROW_NUMBER and LAG), Q5 suspects not yet questioned (EXISTS, NOT EXISTS). The clause checklist points at each one.

## 4. Uncertainty table (rows owned by C)

| # | Situation | What the system does | Enforced by | Shown by |
| --- | --- | --- | --- | --- |
| U27 | Case closed while evidence is still held (shared with B) | Rejected until every item has a final disposition; then the close succeeds | `fn_case_has_open_evidence`, `sp_change_case_status` | S10 (`test_s10_close_case_c`), test_change_status_b |
| U40 | Victim in one case, suspect in another | Allowed; the role belongs to the participation | `case_participants.role_in_case`, UNIQUE (case_id, person_id, role_in_case) | test_people_c (U40, U40b, U40c) |
| U41 | The same suspect in several cases | One person row, many participations; a view lists them | `v_persons_in_multiple_cases` | test_people_c (U41, U41b, U41c), Q1 |
| U42 | The suspect is unknown | A placeholder person is used; when identified, the participation points at the real person and the statements stay | `persons.is_placeholder`, CHECK that a placeholder has no ID, `case_participants.person_id` | test_people_c (U42 to U42d) |
| U43 | The same person entered twice | A second row with the same national ID is rejected | filtered UNIQUE index `uq_persons_national_id` | test_people_c (U43) |
| U44 | A person has no national ID | Allowed, for many rows; a blank ID is rejected | nullable `persons.national_id`, the filtered index, CHECK not blank | test_people_c (U44, U44b) |
| U45 | Involved in an incident that never becomes a case | Kept at incident level | `incident_participants` | test_people_c (U45, U45b) |
| U46 | Statement recorded by an officer who is not on the case | Rejected | `sp_record_statement`, `fn_has_active_assignment` | test_s9_custody_c (E1) |
| (U46 for evidence) | Evidence collected by an officer who is not on the case | Rejected | `sp_add_evidence`, `fn_has_active_assignment` | test_s9_custody_c (D1) |
| U47 | A statement needs correcting | Never edited or deleted; a new statement is added | `trg_statements_block_delete`, `trg_statements_block_update`, `sp_record_statement` | test_s9_custody_c (C3, C5, E4) |
| U48 | Suspect details for someone who is not a suspect | Rejected; at most one row per participation | primary key and foreign key `participant_id`, guard column and composite foreign key | test_people_c (U48, U48b, U48c) |
| S9 | Transfer by someone who is not the holder; evidence deleted | Both rejected | `sp_transfer_evidence`, `trg_evidence_transfers_validate`, the delete-block triggers | test_s9_custody_c |
| S7 (evidence part, with A's U32 and U36) | Holder goes on leave | Held items move with SHO / SP authorization; cover ends when the leave ends | `sp_move_held_evidence`, `sp_transfer_evidence`, `authorized_by` | test_s7_leave_evidence_c |
| none | Holder changed by hand | Rejected | `trg_evidence_holder_guard` | test_holder_guard_c |

## 5. Design decisions to explain

- **INSTEAD OF instead of BEFORE.** SQL Server has no BEFORE triggers. An INSTEAD OF trigger fires first and either throws or performs the action itself, which has the same effect. `trg_evidence_transfers_validate` checks the rules and then does the insert.
- **The sender must always be the current holder.** The taskbook says "unless authorized", but if an authorized sender could differ from the holder, the chain would break. So an authorization only covers a holder who is not Active, and the sender stays the holder.
- **No SCOPE_IDENTITY after a transfer.** The insert happens inside the INSTEAD OF trigger, so `SCOPE_IDENTITY()` in the procedure is empty. The procedure reads the new transfer id with MAX(transfer_id) while it holds the lock on the evidence row.
- **Datatypes.** `INT IDENTITY` keys; `DATETIME2` for times; `VARCHAR(20)` for national_id (dashes, leading zero); `NVARCHAR(MAX)` for statements; `BIT` for the placeholder flag; `VARCHAR` plus CHECK ... IN (...) for the small fixed lists (roles, dispositions, suspect status), because SQL Server has no ENUM.
- **Foreign keys use NO ACTION.** Nothing cascades and nothing is deleted.
- **Error numbers 50301 to 50363** belong to C.
- **Seeds load before the triggers.** The seed inserts evidence with its final holder and transfers with fixed ids. `build_all.sql` loads the seeds before the logic files, so the validate trigger does not block them.

## 6. Known gaps and differences (say these before the examiner finds them)

- **Triggers.** The taskbook asks for 3. We have 8: a delete block needs one trigger per table, and we added a holder guard and two update blocks.
- **Extra procedures** beyond the taskbook: `sp_set_evidence_disposition` and `sp_move_held_evidence`. Refusing to transfer finished evidence is also an extra rule.
- **U42.** Replacing a placeholder is a plain UPDATE of `case_participants.person_id`. There is no dedicated procedure and no audit row of its own.
- **National ID matching is exact.** The same ID typed in two formats, with and without dashes, is not detected as the same person.
- **Wording in the uncertainties document.** U44 mentions MySQL and U47 says "trigger blocking DELETE". We use SQL Server: a filtered unique index, and INSTEAD OF triggers that also block UPDATE. "TEXT for statements" became `NVARCHAR(MAX)`.
- **Report 3** has the four filters the taskbook lists for C (date range, case, collecting officer, disposition) and no station filter.
- **Tests that change data.** `test_s7_leave_evidence_c` and `test_s10_close_case_c` change data. Run each once per build, then rebuild.