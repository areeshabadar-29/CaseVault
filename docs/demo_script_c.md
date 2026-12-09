# Viva demo script (Member C): one case from report to closure

Follows case 6, the motorcycle theft at the food street. Officer 11 is the Primary, officer 12 is Support, officer 1 is an SHO or senior command officer.
**Rebuild the database before the demo** (`build_all.sql`). It closes case 6, so it can be run once per build.
On a fresh build the new evidence item gets id 13. If it prints a different id, use that id in steps 3 to 8.

## 1. The people (persons, incident_participants, case_participants, suspect_details)
```sql
SELECT ip.incident_id, p.full_name, ip.role_in_incident FROM incident_participants ip JOIN persons p ON p.person_id = ip.person_id WHERE ip.incident_id = 6;
SELECT cp.participant_id, p.full_name, cp.role_in_case, sd.alias, sd.suspect_status
FROM case_participants cp JOIN persons p ON p.person_id = cp.person_id LEFT JOIN suspect_details sd ON sd.participant_id = cp.participant_id WHERE cp.case_id = 6;
```
Say: the incident became case 6. People are stored once in persons, and each case gives them a role. Only a Suspect can have a suspect_details row.

## 2. Officer 11 collects new evidence (evidence)
```sql
DECLARE @eid INT;
EXEC dbo.sp_add_evidence 6, 11, 9, 'Demo: CCTV copy from the food street', @eid OUTPUT;
SELECT @eid AS new_evidence_id;
```
Say: only an officer with an active assignment on the case may collect evidence, and the collector becomes the first holder.

## 3. A statement from the suspect (statements)
```sql
DECLARE @sid INT;
EXEC dbo.sp_record_statement 14, 11, N'Demo: I deny taking the motorcycle.', @sid OUTPUT;
SELECT @sid AS new_statement_id;
```
Say: only an officer assigned to the case can record a statement, and statements are never edited or deleted.

## 4. A handover (evidence_transfers)
```sql
DECLARE @tid INT;
EXEC dbo.sp_transfer_evidence 13, 11, 12, NULL, 'Demo: handed to the support officer', @tid OUTPUT;
SELECT evidence_id, step_no, from_officer_name, to_officer_name, current_holder_name FROM v_evidence_custody_chain WHERE evidence_id = 13;
```
Say: the transfer is recorded and the current holder changes in one transaction. The chain view and Report 3 (`/report/evidence`) show it.

## 5. Things that must be rejected
```sql
-- 5a: the old holder (11) is not the holder any more. Expect error 50315.
BEGIN TRY DECLARE @t INT; EXEC dbo.sp_transfer_evidence 13, 11, 3, NULL, 'Demo: sender is not the holder', @t OUTPUT; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS error_no, ERROR_MESSAGE() AS message; END CATCH;
-- 5b: evidence can never be deleted. Expect error 50346.
BEGIN TRY DELETE FROM evidence WHERE evidence_id = 13; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS error_no, ERROR_MESSAGE() AS message; END CATCH;
-- 5c: the case cannot close while evidence is still open. Expect error 50192.
BEGIN TRY EXEC dbo.sp_change_case_status 6, 'Closed', 1, 'Demo: try to close', 'Solved'; END TRY
BEGIN CATCH SELECT ERROR_NUMBER() AS error_no, ERROR_MESSAGE() AS message; END CATCH;
```
Say: custody rules live in the database itself, in procedures and triggers, so no application can break the chain.

## 6. Give every item a final disposition, then close
```sql
EXEC dbo.sp_set_evidence_disposition 13, 'Sent to Court', 12;
EXEC dbo.sp_set_evidence_disposition 10, 'Returned', 11;
SELECT dbo.fn_case_has_open_evidence(6) AS still_open_evidence;
EXEC dbo.sp_change_case_status 6, 'Closed', 1, 'Demo: every item has a final disposition', 'Solved';
```
Say: fn_case_has_open_evidence is now 0, so the SHO / SP can close the case.

## 7. The audit trail
```sql
SELECT TOP 8 * FROM audit_logs ORDER BY log_id DESC;
```
Say: every step above was audited, and audit rows cannot be changed or deleted.
