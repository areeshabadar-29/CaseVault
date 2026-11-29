# Seed counts

| Table | Rows | Owner |
| --- | --- | --- |
| roles | 5 | A |
| police_stations | 3 | A |
| crime_categories | 6 | A |
| case_statuses | 6 | A |
| incident_statuses | 6 | A |
| officers | 12 | A |
| areas | 5 | A |
| locations | 10 | A |
| user_accounts | 6 | A |
| officer_leaves | 2 | A |
| audit_logs | 3 | A (more rows are added by triggers) |
| persons | 20 | C |
| incidents | 15 | B |
| cases | 8 | B |
| case_incidents | 10 | B |
| case_assignments | 15 | B |
| case_relationships | 2 | B |
| investigation_updates | 31 | B |
| incident_participants | 17 | C |
| case_participants | 15 | C |
| suspect_details | 7 | C |
| statements | 10 | C |
| evidence | 12 | C |
| evidence_transfers | 18 | C |

## B tables: what the seed data covers

- **incidents (15):** 8 incidents that became cases (1-8); incident 9 is Under Review with no case yet (used by scenario S1); 10 is a duplicate of 9 (no case); 11 is a duplicate of 1 (open case); 12 is a duplicate of 3 (closed case); 13 and 14 are No Investigation Required; 15 is Invalid. No incident is left in status "Reported", because every seeded report has already been reviewed.
- **cases (8):** one per incident 1-8, spread across statuses (Under Investigation, On Hold, Open Unassigned, Closed). Case 3 is the only Closed case; case 8 is Open Unassigned and has no assignments.
- **case_incidents (10):** 8 Original links plus 2 Duplicate Report links (incident 11 into case 1, incident 12 into closed case 3).
- **case_assignments (15):** Primary, Support and Temporary Cover assignments, including officer 4 (On Leave) as Primary on case 7 with officer 3 as Temporary Cover. The seed loads before the triggers, so this older data is not rejected.
- **case_relationships (2):** cases 1-7 (Same Suspect, Confirmed) and 1-2 (Similar Method, Suspected). The smaller case id is always first.
- **investigation_updates (31):** the history of each case, including the note when a duplicate was attached and the note on the closed case.

## Where our counts differ from the taskbook, and why

| Item | Taskbook | Our seed | Reason |
| --- | --- | --- | --- |
| Assignments | 12 | 15 | Extra rows are needed to show Support and Temporary Cover assignments and one assignment that ended. |
| Investigation updates | 20 | 31 | Every case needs a full history (opened, assigned, progress, closed), and the duplicate notes add more. |
| Closed cases | 2 | 1 | A case can only close when all its evidence is final. Only case 3 satisfies that rule, so we kept one honest Closed case instead of seeding a second one that breaks the rule. |
