-- 05_seed_cases.sql  (Member B)
-- Status ids: 1 Open Unassigned, 2 Open Assigned, 3 Under Investigation, 4 On Hold, 5 Closed, 6 Reopened
-- Case 3 is Closed (all its evidence is sent to court or destroyed). Case 5 was closed on 30 Oct
-- and reopened on 22 Nov, so closed_at is empty again. Case 8 has no investigator yet.
SET IDENTITY_INSERT cases ON;
INSERT INTO cases (case_id, status_id, created_by, opened_at, closed_at, closure_outcome) VALUES
 (1, 3, 1, '2026-11-03T10:30:00', NULL, NULL),
 (2, 3, 1, '2026-11-05T09:30:00', NULL, NULL),
 (3, 5, 5, '2026-10-12T11:00:00', '2026-11-06T10:00:00', 'Unsolved'),
 (4, 4, 5, '2026-11-09T11:45:00', NULL, NULL),
 (5, 6, 1, '2026-10-10T14:30:00', NULL, NULL),
 (6, 3, 1, '2026-11-12T09:00:00', NULL, NULL),
 (7, 3, 1, '2026-11-14T09:00:00', NULL, NULL),
 (8, 1, 5, '2026-11-26T09:00:00', NULL, NULL);
SET IDENTITY_INSERT cases OFF;
GO

INSERT INTO case_incidents (case_id, incident_id, link_type) VALUES
 (1, 1, 'Original'), (2, 2, 'Original'), (3, 3, 'Original'), (4, 4, 'Original'),
 (5, 5, 'Original'), (6, 6, 'Original'), (7, 7, 'Original'), (8, 8, 'Original'),
 (1, 11, 'Duplicate Report'),   -- U2: duplicate attached to the open case
 (3, 12, 'Duplicate Report');   -- U3: duplicate attached to the closed case, supervisor decides
GO
