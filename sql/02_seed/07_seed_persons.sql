-- 07_seed_persons.sql 
SET QUOTED_IDENTIFIER ON;  
GO
SET IDENTITY_INSERT persons ON;
INSERT INTO persons (person_id, full_name, national_id, is_placeholder) VALUES
 (1,  'Muhammad Ahmed Raza',  '35202-1000001-1', 0),
 (2,  'Sadia Noor',           '35202-1000002-2', 0),
 (3,  'Hamza Tariq',          '35201-1000003-3', 0),  
 (4,  'Rashid Mehmood',       '35202-1000004-5', 0),  
 (5,  'Unknown Suspect (Model Town burglary)', NULL, 1), 
 (6,  'Faisal Chaudhry',      '35202-1000006-7', 0),
 (7,  'Nasreen Akhtar',       '35201-1000007-8', 0),
 (8,  'Kashif Javed',         '35202-1000008-9', 0),
 (9,  'Maryam Siddiqui',      '35201-1000009-0', 0),
 (10, 'Shahid Anwar',         '35201-1000010-1', 0),
 (11, 'Rubina Yousaf',        '35202-1000011-2', 0),
 (12, 'Tahir Mahmood',        '35202-1000012-3', 0),
 (13, 'Iqra Batool',          '35202-1000013-4', 0),
 (14, 'Adnan Saeed',          '35202-1000014-5', 0),
 (15, 'Junaid Akram',         '35202-1000015-6', 0),
 (16, 'Shazia Parveen',       '35202-1000016-7', 0),
 (17, 'Waqar Hussain',        '35201-1000017-8', 0),
 (18, 'Zeeshan Ali',          '35202-1000018-9', 0),
 (19, 'Bushra Aslam',         '35202-1000019-0', 0),
 (20, 'Arif Latif',           '35201-1000020-1', 0);
SET IDENTITY_INSERT persons OFF;
GO