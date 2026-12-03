-- 10_seed_postings.sql  (Phase 1) One SHO and one Investigation Officer per station.
INSERT INTO station_postings (officer_id, station_id, post, from_date, to_date) VALUES
 (2, 1, 'SHO',                  '2026-01-01', NULL),
 (3, 1, 'Investigation Officer','2026-01-01', NULL),
 (6, 2, 'SHO',                  '2026-01-01', NULL),
 (7, 2, 'Investigation Officer','2026-01-01', NULL),
 (9, 3, 'SHO',                  '2026-01-01', NULL),
 (10,3, 'Investigation Officer','2026-01-01', NULL);
GO
