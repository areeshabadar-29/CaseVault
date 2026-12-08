-- 16_seed_courts.sql  (Phase 8)
-- 3 courts. Hearings: case 3 had a remand hearing and the final-report hearing (both held);
-- case 1 has a bail hearing coming up (7 days after the build date).
INSERT INTO courts (court_name, court_type, city) VALUES
 ('Judicial Magistrate Court, Lahore', 'Magistrate', 'Lahore'),
 ('District and Sessions Court, Lahore', 'Sessions',   'Lahore'),
 ('Lahore High Court',                  'High Court', 'Lahore');
GO
INSERT INTO court_hearings (case_id, court_id, hearing_date, purpose, status, outcome_note, scheduled_by) VALUES
 (3, 1, '2026-11-23', 'Remand',       'Held',      'Physical remand of 5 days granted',   1),
 (3, 1, '2026-11-06', 'Final Report', 'Held',      'Untraced report accepted',            1),
 (1, 2, DATEADD(DAY, 7, CAST(SYSDATETIME() AS DATE)), 'Bail', 'Scheduled', NULL,        1);
GO
-- link the earlier decisions to the court
UPDATE custody_remands SET court_id = 1 WHERE remand_id = 1;
UPDATE final_reports   SET court_id = 1 WHERE report_id IN (1, 2);
GO
