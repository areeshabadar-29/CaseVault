-- 12_seed_firs.sql  (Phase 2)
-- One FIR for each incident that became a case (incidents 1-8). The FIR is registered when the
-- supervisor opens the case, so registered_at is the review time of the incident.
-- Numbers run per station per year in the order the FIRs were registered.
SET QUOTED_IDENTIFIER ON;
GO
SET IDENTITY_INSERT firs ON;
INSERT INTO firs (fir_id, station_id, incident_id, registered_by, fir_no, registered_at, delay_reason, narrative) VALUES
 (1, 1, 1, 2, 1, '2026-11-03T10:30:00', NULL, 'Complainant reports that a mobile phone was stolen near Liberty Market on the night of 2 November.'),
 (2, 1, 2, 3, 2, '2026-11-05T09:30:00', NULL, 'Complainant was robbed at gunpoint on MM Alam Road; cash and phone taken.'),
 (3, 2, 3, 6, 1, '2026-10-12T11:00:00', 'Complainant was out of the city and reported two days later', 'House in Model Town was broken into at night; jewellery and cash missing.'),
 (4, 2, 4, 7, 2, '2026-11-09T11:45:00', NULL, 'Complainant was beaten with a rod during a dispute at Link Road market and injured.'),
 (5, 3, 5, 9, 1, '2026-10-10T14:30:00', NULL, 'Complainant lost money to a caller who pretended to be a bank officer.'),
 (6, 3, 6, 10, 2, '2026-11-12T09:00:00', NULL, 'Complainant reports that a motorcycle was stolen from Anarkali food street.'),
 (7, 1, 7, 2, 3, '2026-11-14T09:00:00', NULL, 'Shop in Garden Town was broken into overnight; stock stolen.'),
 (8, 2, 8, 7, 3, '2026-11-26T09:00:00', NULL, 'Complainant reports a theft in the Township commercial area.');
SET IDENTITY_INSERT firs OFF;
GO
INSERT INTO fir_sections (fir_id, section_id) VALUES
 (1, 3), (2, 5), (3, 7), (4, 2), (5, 6), (6, 4), (7, 7), (8, 3);
GO
