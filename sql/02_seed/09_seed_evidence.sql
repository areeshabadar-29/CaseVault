-- 09_seed_evidence.sql 

IF (SELECT COUNT(*) FROM cases WHERE case_id BETWEEN 1 AND 7) < 7
  THROW 50002, 'Seed C evidence needs cases 1-7 from Member B. Run B''s seed first.', 1;
GO

SET IDENTITY_INSERT evidence ON;
INSERT INTO evidence (evidence_id, case_id, collected_by, collected_location_id, current_holder_id, description, collected_at, disposition_status) VALUES
 (1,  1, 2,  1,    3,  'CCTV hard drive from the shop opposite Liberty Market',        '2026-11-03T10:30:00', 'In Lab'),
 (2,  1, 3,  1,    3,  'Pry bar left at the shop entrance',                            '2026-11-03T11:15:00', 'In Custody'),
 (3,  2, 2,  2,    3,  'Victim''s torn jacket collected at the scene',                 '2026-11-05T09:40:00', 'In Custody'),
 (4,  2, 3,  2,    3,  'Mobile phone video recorded by a bystander',                   '2026-11-05T10:20:00', 'In Lab'),
 (5,  3, 6,  6,    6,  'Window latch with fingerprint marks',                          '2026-10-12T11:00:00', 'Sent to Court'),
 (6,  3, 6,  6,    7,  'Fabric fibres found on the broken window',                     '2026-10-12T11:45:00', 'Destroyed'),
 (7,  4, 6,  5,    6,  'Shop CCTV footage of the assault',                             '2026-11-09T12:00:00', 'In Custody'),
 (8,  4, 7,  5,    6,  'Victim''s damaged mobile phone',                               '2026-11-09T12:40:00', 'Returned'),
 (9,  5, 9,  NULL, 9,  'Printed bank transfer records and call log',                   '2026-10-10T15:00:00', 'Returned'),
 (10, 6, 11, 9,    11, 'Lock fragments from the parking area',                         '2026-11-12T09:30:00', 'In Lab'),
 (11, 6, 12, 9,    11, 'Dealer receipt and registration papers',                       '2026-11-12T10:30:00', 'Sent to Court'),
 (12, 7, 4,  4,    3,  'Shop key duplicate found near the back door',                  '2026-11-14T16:00:00', 'In Custody');
SET IDENTITY_INSERT evidence OFF;
GO

SET IDENTITY_INSERT evidence_transfers ON;
INSERT INTO evidence_transfers (transfer_id, evidence_id, from_officer_id, to_officer_id, authorized_by, transferred_at, reason) VALUES
 (1,  1, 2,  3,  NULL, '2026-11-04T09:00:00', 'Logged into the evidence room'),
 (2,  1, 3,  2,  NULL, '2026-11-09T10:00:00', 'Withdrawn for witness identification'),
 (3,  1, 2,  3,  NULL, '2026-11-11T14:30:00', 'Returned to the evidence room and sent for lab analysis'),
 (4,  3, 2,  3,  NULL, '2026-11-06T09:15:00', 'Stored in the evidence room'),
 (5,  4, 3,  2,  NULL, '2026-11-10T11:00:00', 'Handed to the investigator for review'),
 (6,  4, 2,  3,  NULL, '2026-11-12T10:30:00', 'Back in custody before lab submission'),
 (7,  5, 6,  7,  NULL, '2026-10-13T09:00:00', 'Stored in the evidence room'),
 (8,  5, 7,  6,  NULL, '2026-11-02T10:00:00', 'Collected to be taken to court'),
 (9,  6, 6,  7,  NULL, '2026-10-13T09:30:00', 'Stored in the evidence room'),
 (10, 7, 6,  7,  NULL, '2026-11-10T09:00:00', 'Moved to the evidence room'),
 (11, 7, 7,  6,  NULL, '2026-11-16T13:00:00', 'Withdrawn for witness identification'),
 (12, 8, 7,  6,  NULL, '2026-11-15T12:00:00', 'Handed to the case officer for return to the owner'),
 (13, 9, 9,  11, NULL, '2026-10-12T10:00:00', 'Stored in the evidence room'),
 (14, 9, 11, 9,  NULL, '2026-10-28T11:30:00', 'Withdrawn for return to the complainant'),
 (15, 10, 11, 12, NULL, '2026-11-13T09:00:00', 'Stored in the evidence room'),
 (16, 10, 12, 11, NULL, '2026-11-18T10:45:00', 'Taken for fingerprint analysis'),
 (17, 11, 12, 11, NULL, '2026-11-14T15:00:00', 'Prepared for court submission'),
 (18, 12, 4,  3,  1,    '2026-11-21T09:30:00', 'Holder on leave; SP Investigation authorized handover to temporary cover');
SET IDENTITY_INSERT evidence_transfers OFF;
GO