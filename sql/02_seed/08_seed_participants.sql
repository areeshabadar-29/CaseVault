-- 08_seed_participants.sql 
IF (SELECT COUNT(*) FROM incidents WHERE incident_id BETWEEN 1 AND 8) < 8
   OR (SELECT COUNT(*) FROM cases WHERE case_id BETWEEN 1 AND 8) < 8
  THROW 50001, 'Seed C needs incidents 1-8 and cases 1-8 from Member B. Run B''s seed first.', 1;
GO
SET IDENTITY_INSERT incident_participants ON;
INSERT INTO incident_participants (incident_participant_id, incident_id, person_id, role_in_incident) VALUES
 (1, 1, 1,  'Complainant'),
 (2, 1, 2,  'Victim'),
 (3, 1, 4,  'Suspect'),
 (4, 1, 18, 'Witness'),
 (5, 2, 3,  'Victim'),
 (6, 2, 6,  'Witness'),
 (7, 3, 7,  'Complainant'),
 (8, 3, 20, 'Victim'),
 (9, 4, 9,  'Victim'),
 (10,4, 10, 'Witness'),
 (11,5, 11, 'Complainant'),
 (12,5, 13, 'Witness'),
 (13,6, 14, 'Complainant'),
 (14,6, 19, 'Witness'),
 (15,7, 16, 'Victim'),
 (16,7, 4,  'Suspect'),
 (17,8, 17, 'Complainant');
SET IDENTITY_INSERT incident_participants OFF;
GO
SET IDENTITY_INSERT case_participants ON;
INSERT INTO case_participants (participant_id, case_id, person_id, role_in_case) VALUES
 (1,  1, 1,  'Complainant'),
 (2,  1, 2,  'Victim'),
 (3,  1, 4,  'Suspect'),
 (4,  2, 3,  'Victim'),
 (5,  2, 6,  'Witness'),
 (6,  2, 8,  'Suspect'),
 (7,  3, 7,  'Complainant'),
 (8,  3, 5,  'Suspect'),      
 (9,  4, 9,  'Victim'),
 (10, 4, 3,  'Suspect'),
 (11, 5, 11, 'Complainant'),
 (12, 5, 12, 'Suspect'),
 (13, 6, 14, 'Complainant'),
 (14, 6, 15, 'Suspect'),
 (15, 7, 4,  'Suspect');
SET IDENTITY_INSERT case_participants OFF;
GO

INSERT INTO suspect_details (participant_id, role_in_case, alias, suspect_status) VALUES
 (3,  'Suspect', 'Rashu',              'Suspected'),
 (6,  'Suspect', NULL,                 'Arrested'),
 (8,  'Suspect', 'The Night Climber',  'Suspected'),
 (10, 'Suspect', NULL,                 'Released'),
 (12, 'Suspect', 'Tahir Bhai',         'Charged'),
 (14, 'Suspect', 'JJ',                 'Arrested'),
 (15, 'Suspect', 'Rashu',              'Suspected');
GO


SET IDENTITY_INSERT statements ON;
INSERT INTO statements (statement_id, participant_id, recorded_by, statement_text, recorded_at) VALUES
 (1,  1,  2,  'I closed my shop at 9 pm and found the shutter forced open the next morning. Cash and two phones were missing.', '2026-11-03T11:00:00'),
 (2,  2,  3,  'I was working the evening shift and saw a man near the shop door around 8:45 pm carrying a bag.', '2026-11-03T12:30:00'),
 (3,  3,  2,  'I deny the allegation. I was at my cousin''s house in Garden Town that night.', '2026-11-06T15:00:00'),
 (4,  4,  2,  'Two men stopped me near MM Alam Road, took my wallet and phone, and ran off on a motorcycle.', '2026-11-05T10:15:00'),
 (5,  5,  3,  'I saw the motorcycle clearly. It was black with a broken left mirror and no front number plate.', '2026-11-06T09:45:00'),
 (6,  7,  6,  'I returned from a family wedding and found the back window broken and jewellery missing.', '2026-10-12T14:00:00'),
 (7,  9,  7,  'He hit me on the shoulder during an argument outside the market. I went to the hospital the same day.', '2026-11-09T13:20:00'),
 (8,  11, 9,  'I transferred the money after a phone call from a person claiming to be a bank officer. I did not share my PIN.', '2026-10-10T16:00:00'),
 (9,  13, 11, 'I parked the motorcycle outside the food street at 7 pm. At 8 pm it was gone.', '2026-11-12T10:00:00'),
 (10, 14, 12, 'I bought the motorcycle from a dealer two weeks ago and have the receipt with me.', '2026-11-14T11:30:00');
SET IDENTITY_INSERT statements OFF;
GO