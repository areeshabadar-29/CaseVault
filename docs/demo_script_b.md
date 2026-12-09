# Viva demo script: Member B (incidents and cases)

One theft goes from the first report to closure and reopening, touching all six of my tables. Then four rules are shown failing. The whole story runs inside one transaction and ends with a rollback, so the seed data is never changed and the demo can be repeated.

## How to run it

1. Open a **new query tab** in SSMS and choose **casevault** in the dropdown. Use the same tab for the whole demo.
2. Select one step at a time, press **Execute**, and talk while the result shows.
3. Steps 0 to 10 use one open transaction. Step 11 ends it. Never close the tab in the middle (SSMS will ask about uncommitted work: choose No, then run Step 11).
4. Part 2 (rules that fail) runs separately, one statement at a time, after Step 11.
5. If anything goes wrong, run `IF @@TRANCOUNT > 0 ROLLBACK;` and start again from Step 0.
6. Backup if a step fails live: run the matching test file from `sql/06_tests` (S1, S2, S3, S5, S6) and show its PASS grid.

Two things to say before you start:
- An incident is a report; a case is an investigation. The SHO / SP decides.
- Nothing is deleted, and every change is audited.

## Part 1: the story

### Step 0: set up (start the transaction)
```sql
BEGIN TRANSACTION;
CREATE TABLE #d (k VARCHAR(20) PRIMARY KEY, v INT);
```
Say: "Everything I do now is inside a transaction that I will roll back at the end."

### Step 1: a theft is reported twice (table: incidents)
```sql
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 8;
INSERT INTO #d VALUES ('X', SCOPE_IDENTITY());

INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 1, reported_at) FROM incidents WHERE incident_id = 8;
INSERT INTO #d VALUES ('Y', SCOPE_IDENTITY());

SELECT incident_id, incident_status_id, reported_at FROM incidents WHERE incident_id IN (SELECT v FROM #d);
```
Expect: two new incidents, both status 1 (Reported).
Say: "The same complainant reported the same theft again the next day. They are two reports so far, not cases."

### Step 2: the system suggests, it does not decide
```sql
SELECT * FROM v_similar_incident_candidates
WHERE incident_1 IN (SELECT v FROM #d) AND incident_2 IN (SELECT v FROM #d);
```
Expect: one row flagging the pair.
Say: "The view only flags look-alikes: same category, same area or complainant, within 3 days. It never marks a duplicate by itself."

### Step 3: the SHO / SP marks the second report a duplicate (S1)
```sql
DECLARE @x INT = (SELECT v FROM #d WHERE k='X'), @y INT = (SELECT v FROM #d WHERE k='Y');
EXEC dbo.sp_mark_duplicate @y, @x, 1, 'Same complainant reported the same theft the next day';
SELECT incident_id, incident_status_id, duplicate_of_incident_id, reviewed_by, review_reason FROM incidents WHERE incident_id IN (@x, @y);
SELECT COUNT(*) AS case_links_for_duplicate FROM case_incidents WHERE incident_id = @y;
```
Expect: Y is status 4 (Duplicate) and points at X; X is status 2 (Under Review); no case link for Y.
Say: "Original has no case yet: mark only, no new case. This is scenario S1."

### Step 4: the SHO / SP opens a case for the original (tables: cases, case_incidents, investigation_updates)
```sql
DECLARE @x INT = (SELECT v FROM #d WHERE k='X'), @c INT;
EXEC dbo.sp_review_incident @x, 'Case Opened', 1, NULL, NULL, @c OUTPUT;
INSERT INTO #d VALUES ('C', @c);
SELECT * FROM cases WHERE case_id = @c;
SELECT * FROM case_incidents WHERE case_id = @c;
SELECT update_note FROM investigation_updates WHERE case_id = @c;
```
Expect: a new case with status 1 (Open Unassigned); two links, X as Original and Y as Duplicate Report; one update note.
Say: "The earlier duplicate joins the case automatically. One case, two reports."

### Step 5: a third report arrives after the case exists (S2)
```sql
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 2, reported_at) FROM incidents WHERE incident_id = 8;
INSERT INTO #d VALUES ('Z', SCOPE_IDENTITY());

DECLARE @x INT = (SELECT v FROM #d WHERE k='X'), @z INT = (SELECT v FROM #d WHERE k='Z'), @c INT = (SELECT v FROM #d WHERE k='C');
EXEC dbo.sp_mark_duplicate @z, @x, 1, 'Third report of the same theft';
SELECT link_type, incident_id FROM case_incidents WHERE case_id = @c ORDER BY link_type;
SELECT TOP 1 update_note FROM investigation_updates WHERE case_id = @c ORDER BY update_id DESC;
```
Expect: Z is linked to the same case as a Duplicate Report; the newest update note says a duplicate report was linked.
Say: "Original already has a case: link it, tell the investigators, no new case. Scenario S2."

### Step 6: assign investigators (table: case_assignments)
```sql
DECLARE @c INT = (SELECT v FROM #d WHERE k='C');
EXEC dbo.sp_assign_officer @c, 2, 'Primary', NULL, NULL, 1;
EXEC dbo.sp_assign_officer @c, 3, 'Support', NULL, NULL, 1;
SELECT assignment_type, officer_id, start_date, end_date FROM case_assignments WHERE case_id = @c;
SELECT status_id FROM cases WHERE case_id = @c;
```
Expect: Primary officer 2 and Support officer 3, both active; the case is now status 2 (Open Assigned).
Say: "Only an SHO or senior command officer assigns, only an Active officer can be assigned, and the first Primary moves the case to Open Assigned."

### Step 7: start the investigation (table: investigation_updates)
```sql
DECLARE @c INT = (SELECT v FROM #d WHERE k='C');
EXEC dbo.sp_change_case_status @c, 'Under Investigation', 2, 'Scene visited and CCTV requested';
SELECT old_status_id, new_status_id, update_note FROM investigation_updates WHERE case_id = @c ORDER BY update_id;
```
Expect: the history shows each status change with old and new status.
Say: "Only legal moves are allowed, and every change writes a history row."

### Step 8: link to a similar theft (table: case_relationships, scenario S6)
```sql
DECLARE @c INT = (SELECT v FROM #d WHERE k='C');
EXEC dbo.sp_link_related_cases @c, 8, 'Same Method', 'Suspected', 2, NULL, 'Same method as the theft in case 8';
SELECT case_id_1, case_id_2, relationship_type, relationship_status FROM case_relationships WHERE case_id_2 = @c OR case_id_1 = @c;
```
Expect: one row with case 8 first and the new case second, although I gave the new case first.
Say: "The smaller id is always stored first. The two cases stay separate: a link is only a recorded connection."

### Step 9: close the case (SHO / SP only)
```sql
DECLARE @c INT = (SELECT v FROM #d WHERE k='C');
EXEC dbo.sp_change_case_status @c, 'Closed', 1, 'No further leads', 'Unsolved';
SELECT status_id, closed_at, closure_outcome FROM cases WHERE case_id = @c;
SELECT assignment_type, end_date FROM case_assignments WHERE case_id = @c;
```
Expect: status 5, a closing time and the outcome Unsolved; the assignments now have an end date.
Say: "Closing needs an SHO or senior command officer, an outcome, at least one update and no open evidence. Active assignments end, nothing is deleted."

### Step 10: a duplicate arrives after closure (S3), and the SHO / SP reopens
```sql
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 3, reported_at) FROM incidents WHERE incident_id = 8;
INSERT INTO #d VALUES ('W', SCOPE_IDENTITY());

DECLARE @x INT = (SELECT v FROM #d WHERE k='X'), @w INT = (SELECT v FROM #d WHERE k='W'), @c INT = (SELECT v FROM #d WHERE k='C');
EXEC dbo.sp_mark_duplicate @w, @x, 1, 'Complainant came back with the same report';
SELECT TOP 1 update_note FROM investigation_updates WHERE case_id = @c ORDER BY update_id DESC;
SELECT status_id FROM cases WHERE case_id = @c;

EXEC dbo.sp_change_case_status @c, 'Reopened', 1, 'Duplicate report shows new information';
SELECT status_id FROM cases WHERE case_id = @c;
```
Expect: the note contains "consider reopening" and the case is still status 5; after the reopen it is status 6.
Say: "Closed case: attach and flag, never reopen automatically. The SHO / SP decides, with a reason. Scenario S3."

### Step 11: the whole picture, then roll everything back
```sql
DECLARE @c INT = (SELECT v FROM #d WHERE k='C');
SELECT update_id, old_status_id, new_status_id, LEFT(update_note, 70) AS note FROM investigation_updates WHERE case_id = @c ORDER BY update_id;
SELECT action, table_name, record_id FROM audit_logs ORDER BY log_id DESC;

ROLLBACK TRANSACTION;
SELECT COUNT(*) AS incidents_now FROM incidents;  -- back to 15
SELECT COUNT(*) AS cases_now FROM cases;          -- back to 8
```
Expect: the timeline of the whole case and the audit rows; after the rollback the counts are 15 incidents and 8 cases again.
Say: "Every step is audited. The demo is rolled back, so the data is untouched."

Tables shown: incidents (1, 3, 5, 10), cases (4, 9), case_incidents (4, 5), case_assignments (6, 9), case_relationships (8), investigation_updates (4, 7, 11).

## Part 2: rules that fail (run each alone, after Step 11)

Each one fails on purpose and changes nothing.

**A. An illegal status jump on a closed case**
```sql
UPDATE cases SET status_id = 3 WHERE case_id = 3;
```
Expect: error 50210, Closed cannot go straight to Under Investigation. Say: "The trigger stops it even without the procedure."

**B. An incident that is a duplicate of itself**
```sql
UPDATE incidents SET duplicate_of_incident_id = 9 WHERE incident_id = 9;
```
Expect: a CHECK constraint error. Say: "U4: a duplicate can never point at itself."

**C. A duplicate of a duplicate**
```sql
UPDATE incidents SET duplicate_of_incident_id = 10 WHERE incident_id = 13;
```
Expect: rejected by the duplicate-rules trigger (incident 10 is already a duplicate of 9). Say: "No chains: a duplicate must point at the real original."

**D. Assigning an officer who is on leave**
```sql
EXEC dbo.sp_assign_officer 8, 4, 'Support', NULL, NULL, 1;
```
Expect: error 50104, only an Active officer can be assigned. Say: "Officer 4 is On Leave."

After a failing statement, run `IF @@TRANCOUNT > 0 ROLLBACK;` if SSMS shows a transaction warning.

## If they ask "what if..."
- **...the same link is entered twice?** The unique constraint rejects it, and the procedure says "This relationship already has that status." (S6)
- **...two SHOs / SDPOs assign at the same time?** The case row is locked (`UPDLOCK, HOLDLOCK`) and a unique index allows only one active Primary, so the second one waits and then sees the new state.
- **...someone skips the procedure and updates the table directly?** The triggers and CHECK constraints still reject the illegal change.
- **...an incident needs no case?** `sp_review_incident` with No Investigation Required keeps it with the reason, reviewer and time; it can be reviewed again later (S5).
