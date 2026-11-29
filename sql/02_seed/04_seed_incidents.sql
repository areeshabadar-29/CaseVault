-- 04_seed_incidents.sql  (Member B)
-- Needs: reference data (01), organisation (02), access (03) and C's persons (07) loaded first.
-- Incidents 1-8 become cases 1-8 (C's seed files expect exactly that).
-- Incident 9 has no case yet; 10, 11, 12 are the three duplicate situations;
-- 13 and 14 need no investigation; 15 is invalid.
-- Status ids: 1 Reported, 2 Under Review, 3 Case Opened, 4 Duplicate, 5 No Investigation Required, 6 Invalid
SET QUOTED_IDENTIFIER ON;
GO
SET IDENTITY_INSERT incidents ON;
INSERT INTO incidents (incident_id, category_id, location_id, station_id, incident_status_id, reported_by,
                       complainant_id, reviewed_by, duplicate_of_incident_id,
                       occurred_at, reported_at, review_reason, reviewed_at) VALUES
 (1, 1, 1, 1, 3, 2,  1,  1, NULL, '2026-11-02T21:00:00', '2026-11-03T09:30:00', 'Genuine theft; case opened', '2026-11-03T10:30:00'),
 (2, 2, 2, 1, 3, 3,  3,  1, NULL, '2026-11-04T20:30:00', '2026-11-05T08:30:00', 'Robbery with force; case opened', '2026-11-05T09:30:00'),
 (3, 4, 6, 2, 3, 6,  7,  5, NULL, '2026-10-10T18:00:00', '2026-10-12T10:00:00', 'House burglary; case opened', '2026-10-12T11:00:00'),
 (4, 3, 5, 2, 3, 7,  9,  5, NULL, '2026-11-09T10:30:00', '2026-11-09T11:30:00', 'Assault with injury; case opened', '2026-11-09T11:45:00'),
 (5, 5, 10,3, 3, 9,  11, 1, NULL, '2026-10-09T15:00:00', '2026-10-10T14:00:00', 'Phone fraud with money lost; case opened (Anarkali has no supervisor, reviewed by Gulberg)', '2026-10-10T14:30:00'),
 (6, 6, 9, 3, 3, 10, 14, 1, NULL, '2026-11-11T19:00:00', '2026-11-12T08:30:00', 'Motorcycle theft; case opened', '2026-11-12T09:00:00'),
 (7, 4, 4, 1, 3, 2,  16, 1, NULL, '2026-11-13T22:00:00', '2026-11-14T08:00:00', 'Shop burglary; case opened', '2026-11-14T09:00:00'),
 (8, 1, 7, 2, 3, 7,  17, 5, NULL, '2026-11-25T18:00:00', '2026-11-25T20:00:00', 'Genuine theft; case opened, waiting for an investigator', '2026-11-26T09:00:00'),
 -- original with no case yet: a supervisor is still reviewing it (the original of duplicate 10)
 (9, 1, 8, 2, 2, 6,  13, NULL, NULL, '2026-11-26T17:00:00', '2026-11-27T10:00:00', NULL, NULL);
GO
-- Duplicates are inserted after their originals exist.
INSERT INTO incidents (incident_id, category_id, location_id, station_id, incident_status_id, reported_by,
                       complainant_id, reviewed_by, duplicate_of_incident_id,
                       occurred_at, reported_at, review_reason, reviewed_at) VALUES
 -- U1: same person reports the same theft again the next day; original (9) has no case yet
 (10, 1, 8, 2, 4, 7, 13, 5, 9, '2026-11-26T17:00:00', '2026-11-28T09:00:00', 'Same complainant reported the same theft again; duplicate of incident 9', '2026-11-28T12:00:00'),
 -- U2: another person reports a crime whose case is already open (case 1)
 (11, 1, 1, 1, 4, 3, 2, 1, 1, '2026-11-02T21:00:00', '2026-11-04T10:00:00', 'Second report of the same theft by the victim; duplicate of incident 1', '2026-11-04T11:00:00'),
 -- U3: a report arrives after the original case (case 3) was closed
 (12, 4, 6, 2, 4, 7, 20, 5, 3, '2026-10-10T18:00:00', '2026-11-20T10:00:00', 'Duplicate of incident 3, whose case is already closed', '2026-11-20T12:00:00'),
 -- U6 / U12: no investigation needed (13 has an anonymous complainant)
 (13, 1, 3, 1, 5, 2, NULL, 1, NULL, '2026-11-10T15:00:00', '2026-11-10T17:00:00', 'Lost phone, no sign of a crime; no investigation needed', '2026-11-11T10:00:00'),
 (14, 3, 10,3, 5, 10, 10, 1, NULL, '2026-11-18T16:00:00', '2026-11-18T18:00:00', 'Verbal argument only, no offence; no investigation needed', '2026-11-19T09:30:00'),
 -- U8: invalid report
 (15, 5, 5, 2, 6, 6, 18, 5, NULL, '2026-11-15T12:00:00', '2026-11-16T10:00:00', 'False call; complainant could not be traced', '2026-11-16T15:00:00');
SET IDENTITY_INSERT incidents OFF;
GO
