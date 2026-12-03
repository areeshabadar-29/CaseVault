-- 00_seed_ranks.sql  (Phase 1) Runs before the officers are inserted.
SET IDENTITY_INSERT ranks ON;
INSERT INTO ranks (rank_id, rank_name, rank_level, bps_scale) VALUES
 (1, 'Constable',                    1,  5),
 (2, 'Head Constable',               2,  7),
 (3, 'Assistant Sub-Inspector',      3,  9),
 (4, 'Sub-Inspector',                4, 14),
 (5, 'Inspector',                    5, 16),
 (6, 'Deputy Superintendent',        6, 17),
 (7, 'Superintendent',               7, 18),
 (8, 'Senior Superintendent',        8, 19),
 (9, 'Deputy Inspector General',     9, 20),
 (10,'Additional Inspector General',10, 21),
 (11,'Inspector General',           11, 22);
SET IDENTITY_INSERT ranks OFF;
GO
