-- 13_seed_summons.sql  (Phase 4)
-- Participant 3 (suspect, case 1): called three times, did not come twice, came the third time.
-- Participant 5 (witness, case 2): called once, came.   Participant 6 (suspect, case 2): called once, waiting.
INSERT INTO summons (participant_id, issued_by, issued_on, appear_by, reason, status, appeared_on, note) VALUES
 (3, 1, '2026-11-10', '2026-11-12', 'To record statement under section 161',      'Did Not Appear', NULL,         'No reply from the suspect'),
 (3, 1, '2026-11-14', '2026-11-16', 'Second notice: record statement',            'Did Not Appear', NULL,         'Family said he was out of town'),
 (3, 1, '2026-11-18', '2026-11-20', 'Third notice: record statement',             'Appeared',       '2026-11-20', 'Statement recorded'),
 (5, 1, '2026-11-12', '2026-11-14', 'To record witness statement',                'Appeared',       '2026-11-14', NULL),
 (6, 1, '2026-11-20', '2026-11-23', 'Questioning about the incident',             'Issued',         NULL,         NULL);
GO
