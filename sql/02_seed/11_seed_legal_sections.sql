-- 11_seed_legal_sections.sql  (Phase 2)
-- Sample sections for the project. The cognizable / bailable flags are sample values:
-- check them against the Second Schedule of the CrPC before the viva.
SET IDENTITY_INSERT legal_sections ON;
INSERT INTO legal_sections (section_id, law, section_no, offence_title, is_cognizable, is_bailable) VALUES
 (1, 'PPC', '302',   'Qatl-e-amd (intentional murder)',                         1, 0),
 (2, 'PPC', '324',   'Attempt to commit qatl-e-amd',                            1, 0),
 (3, 'PPC', '379',   'Theft',                                                   1, 0),
 (4, 'PPC', '381-A', 'Theft of a motor vehicle',                                1, 0),
 (5, 'PPC', '392',   'Robbery',                                                 1, 0),
 (6, 'PPC', '420',   'Cheating and dishonestly inducing delivery of property',  1, 0),
 (7, 'PPC', '457',   'Lurking house-trespass or house-breaking by night',       1, 0),
 (8, 'PPC', '504',   'Intentional insult to provoke a breach of the peace',     0, 1);
SET IDENTITY_INSERT legal_sections OFF;
GO
