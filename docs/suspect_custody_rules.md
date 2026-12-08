# Suspect custody and remand rules

(Evidence custody, the chain of custody of exhibits, is in `custody_rules.md`.)

Based on Pakistani criminal procedure (CrPC): police custody is limited to 24 hours (s.61); only a magistrate can extend it by physical remand, up to 15 days in total (s.167). The 15-day limit comes from one source and is to be confirmed with the professor.

- `sp_start_custody` records an arrest. `must_release_by` is `arrested_at + 24 hours` (computed column). `arrested_at` cannot be in the future.
- `sp_grant_remand` records a magistrate's remand of 1 to 15 days (`remand_until` is computed). It works only while the suspect is In Custody, and the total of all remands for one custody cannot exceed 15 days (50272). The court is optional (`@court_id`).
- `sp_end_custody` ends custody with one of: Released, Sent to Judicial Custody.
- Only one active custody per participant (`ux_custody_one_active`).
- Remand rows cannot be edited (50270).
- `v_custody_status` shows the state: Within 24 hours, Under remand until, OVERDUE, Ended in time, Ended after the deadline. An overdue custody is flagged, not blocked.
- A case cannot be closed while a suspect is In Custody (50302).
