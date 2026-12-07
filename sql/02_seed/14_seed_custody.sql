-- 14_seed_custody.sql  (Phase 5)
-- Participant 3: held 8 hours and released.
-- Participant 8: held, a magistrate granted 5 days of physical remand, then sent to judicial custody.
-- Participant 6: in custody now (arrested 5 hours before the database was built).
INSERT INTO custody_records (participant_id, arrested_by, station_id, arrested_at, grounds, status, ended_at, ended_by, end_note) VALUES
 (3, 1, 1, '2026-11-19T10:00:00', 'Arrested on suspicion of the theft',          'Released',                 '2026-11-19T18:00:00', 1, 'Released, no evidence yet'),
 (8, 1, 2, '2026-11-22T09:00:00', 'Arrested on suspicion of the robbery',         'Sent to Judicial Custody', '2026-11-27T12:00:00', 1, 'Remand over; magistrate sent the suspect to jail'),
 (6, 1, 1, DATEADD(HOUR, -5, SYSDATETIME()), 'Held for questioning about the incident', 'In Custody',         NULL,                  NULL, NULL);
GO
-- the remand of custody 2: starts when the first 24 hours end (23 Nov 09:00), 5 days, until 28 Nov 09:00
INSERT INTO custody_remands (custody_id, remand_from, days_granted, magistrate, order_note, recorded_by) VALUES
 (2, '2026-11-23T09:00:00', 5, 'Area Magistrate', 'Physical remand granted, investigation needs the suspect', 1);
GO
