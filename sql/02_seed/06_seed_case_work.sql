-- 06_seed_case_work.sql  (Member B)
-- Assignments, related cases and the investigation timeline.
-- Officers: 1 Tariq (supervisor), 5 Imran (supervisor), 4 Hina (on leave from 20 Nov, leave_id 1)

-- ---- Assignments ----
-- Officer 2 is on cases 1 and 2 (one officer, many cases). Case 1 has two officers (a team).
-- Rows with an end_date are history: case 3 closed, case 5 closed then reopened,
-- case 6 was reassigned from Kamran (10) to Zainab (11). Case 7 has temporary cover (U32).
INSERT INTO case_assignments (case_id, officer_id, assigned_by, leave_id, assignment_type, start_date, end_date) VALUES
 (1, 2, 1, NULL, 'Primary',         '2026-11-03', NULL),
 (1, 3, 1, NULL, 'Support',         '2026-11-03', NULL),
 (2, 2, 1, NULL, 'Primary',         '2026-11-05', NULL),
 (2, 3, 1, NULL, 'Support',         '2026-11-05', NULL),
 (3, 6, 5, NULL, 'Primary',         '2026-10-12', '2026-11-06'),
 (4, 6, 5, NULL, 'Primary',         '2026-11-09', NULL),
 (4, 7, 5, NULL, 'Support',         '2026-11-09', NULL),
 (5, 9, 1, NULL, 'Primary',         '2026-10-10', '2026-10-30'),
 (5, 11,1, NULL, 'Support',         '2026-10-10', '2026-10-30'),
 (5, 9, 1, NULL, 'Primary',         '2026-11-22', NULL),
 (6, 10,1, NULL, 'Primary',         '2026-11-12', '2026-11-14'),
 (6, 11,1, NULL, 'Primary',         '2026-11-14', NULL),
 (6, 12,1, NULL, 'Support',         '2026-11-12', NULL),
 (7, 4, 1, NULL, 'Primary',         '2026-11-14', NULL),
 (7, 3, 1, 1,    'Temporary Cover', '2026-11-20', NULL);
GO

-- ---- Related cases (U19, U20) ----
-- Same suspect (Rashu, person 4) is in cases 1 and 7. A second link is only suspected.
INSERT INTO case_relationships (case_id_1, case_id_2, identified_by, approved_by, relationship_type, relationship_status, reason) VALUES
 (1, 7, 2, 1,    'Same Suspect',   'Confirmed', 'Suspect with the alias Rashu appears in both cases'),
 (1, 2, 3, NULL, 'Similar Method', 'Suspected', 'Both happened in Gulberg within two days of each other');
GO

-- ---- Investigation timeline (status history) ----
-- Status ids: 1 Open Unassigned, 2 Open Assigned, 3 Under Investigation, 4 On Hold, 5 Closed, 6 Reopened
-- old_status NULL = first status; both NULL = a plain note.
INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note, updated_at) VALUES
 -- case 1
 (1, 1, NULL, 1, 'Case opened from incident 1', '2026-11-03T10:30:00'),
 (1, 1, 1, 2,    'Assigned to Ayesha Khan (Primary) with Bilal Ahmed (Support)', '2026-11-03T11:00:00'),
 (1, 2, 2, 3,    'Scene visited and CCTV drive collected', '2026-11-03T12:00:00'),
 (1, 1, NULL, NULL, 'Duplicate report (incident 11) from the victim linked to this case; mentions a second man at the door', '2026-11-04T11:15:00'),
 (1, 2, NULL, NULL, 'Suspect Rashid Mehmood questioned', '2026-11-06T15:30:00'),
 -- case 2
 (2, 1, NULL, 1, 'Case opened from incident 2', '2026-11-05T09:30:00'),
 (2, 1, 1, 2,    'Assigned to Ayesha Khan with Bilal Ahmed supporting', '2026-11-05T09:45:00'),
 (2, 2, 2, 3,    'Victim and witness statements recorded; suspect Kashif Javed arrested', '2026-11-06T11:00:00'),
 -- case 3 (closed, then a duplicate report arrives)
 (3, 5, NULL, 1, 'Case opened from incident 3', '2026-10-12T11:00:00'),
 (3, 5, 1, 2,    'Assigned to Sana Malik', '2026-10-12T11:30:00'),
 (3, 6, 2, 3,    'Fingerprints lifted from the window latch', '2026-10-12T12:30:00'),
 (3, 6, 3, 5,    'No suspect identified and all evidence has a final disposition; closed as unsolved', '2026-11-06T10:00:00'),
 (3, 5, NULL, NULL, 'Duplicate report (incident 12) attached to this closed case; supervisor to decide whether to reopen', '2026-11-20T12:15:00'),
 -- case 4
 (4, 5, NULL, 1, 'Case opened from incident 4', '2026-11-09T11:45:00'),
 (4, 5, 1, 2,    'Assigned to Sana Malik with Usman Ali supporting', '2026-11-09T12:15:00'),
 (4, 6, 2, 3,    'Victim statement and shop CCTV collected', '2026-11-09T13:30:00'),
 (4, 6, 3, 4,    'On hold: suspect released, waiting for the medical report', '2026-11-18T10:00:00'),
 -- case 5 (closed, then reopened)
 (5, 1, NULL, 1, 'Case opened from incident 5', '2026-10-10T14:30:00'),
 (5, 1, 1, 2,    'Assigned to Nadia Hussain', '2026-10-10T15:00:00'),
 (5, 9, 2, 3,    'Bank transfer records collected', '2026-10-10T15:30:00'),
 (5, 9, 3, 5,    'Suspect charged and records returned; closed as resolved', '2026-10-30T11:00:00'),
 (5, 1, 5, 6,    'Reopened by supervisor: the complainant reported further losses from the same caller', '2026-11-22T09:00:00'),
 -- case 6 (reassignment)
 (6, 1, NULL, 1, 'Case opened from incident 6', '2026-11-12T09:00:00'),
 (6, 1, 1, 2,    'Assigned to Kamran Butt', '2026-11-12T09:15:00'),
 (6, 1, NULL, NULL, 'Primary investigator changed from Kamran Butt to Zainab Iqbal because of workload; Asad Javed supports', '2026-11-14T10:00:00'),
 (6, 11, 2, 3,   'Suspect arrested and motorcycle papers checked', '2026-11-14T11:30:00'),
 -- case 7 (investigator on leave)
 (7, 1, NULL, 1, 'Case opened from incident 7', '2026-11-14T09:00:00'),
 (7, 1, 1, 2,    'Assigned to Hina Raza', '2026-11-14T09:30:00'),
 (7, 4, 2, 3,    'Duplicate shop key found near the back door', '2026-11-14T16:30:00'),
 (7, 1, NULL, NULL, 'Hina Raza on leave from 20 Nov; Bilal Ahmed added as temporary cover and the evidence handed over with supervisor authorization', '2026-11-21T09:30:00'),
 -- case 8 (waiting for an investigator)
 (8, 5, NULL, 1, 'Case opened from incident 8; waiting for an investigator', '2026-11-26T09:00:00');
GO
