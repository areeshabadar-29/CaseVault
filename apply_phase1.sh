#!/bin/bash
# Phase 1: ranks, officer chain of command, station postings.
# Run from the CaseVault repo root:  bash apply_phase1.sh
set -e
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }
[ -f sql/01_schema/06_officers.sql ] || { echo "sql/01_schema/06_officers.sql not found"; exit 1; }

cat > sql/01_schema/05b_ranks.sql <<'EOF'
-- 05b_ranks.sql  (Phase 1)
-- Police ranks. A higher rank_level outranks a lower one. bps_scale is the pay scale (BPS) usually linked to the rank.
CREATE TABLE ranks (
  rank_id    INT IDENTITY(1,1) PRIMARY KEY,
  rank_name  VARCHAR(50) NOT NULL,
  rank_level TINYINT NOT NULL,
  bps_scale  TINYINT NOT NULL,
  CONSTRAINT uq_ranks_name  UNIQUE (rank_name),
  CONSTRAINT uq_ranks_level UNIQUE (rank_level),
  CONSTRAINT chk_ranks_bps  CHECK (bps_scale BETWEEN 1 AND 22)
);
GO
EOF

cat > sql/01_schema/06_officers.sql <<'EOF'
-- 06_officers.sql  (changed in Phase 1: the text column [rank] became rank_id, and reports_to_officer_id was added)
CREATE TABLE officers (
  officer_id           INT IDENTITY(1,1) PRIMARY KEY,
  station_id           INT NOT NULL,
  rank_id              INT NOT NULL,
  reports_to_officer_id INT NULL,
  full_name            VARCHAR(100) NOT NULL,
  badge_number         VARCHAR(20) NOT NULL,
  duty_status          VARCHAR(20) NOT NULL CONSTRAINT df_officers_duty_status DEFAULT 'Active',
  CONSTRAINT uq_officers_badge UNIQUE (badge_number),
  CONSTRAINT chk_officers_duty_status CHECK (duty_status IN ('Active','On Leave','Suspended','Retired')),
  CONSTRAINT chk_officers_not_own_boss CHECK (reports_to_officer_id IS NULL OR reports_to_officer_id <> officer_id),
  CONSTRAINT fk_officers_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION,
  CONSTRAINT fk_officers_ranks FOREIGN KEY (rank_id)
    REFERENCES ranks (rank_id) ON DELETE NO ACTION,
  CONSTRAINT fk_officers_reports_to FOREIGN KEY (reports_to_officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
EOF

cat > sql/01_schema/06b_station_postings.sql <<'EOF'
-- 06b_station_postings.sql  (Phase 1)
-- Which officer holds which post (SHO, Investigation Officer ...) at a station, and for how long.
-- SHO is a post, not a rank: an Inspector or Sub-Inspector is usually posted as SHO.
CREATE TABLE station_postings (
  posting_id INT IDENTITY(1,1) PRIMARY KEY,
  officer_id INT NOT NULL,
  station_id INT NOT NULL,
  post       VARCHAR(30) NOT NULL,
  from_date  DATE NOT NULL,
  to_date    DATE NULL,
  CONSTRAINT chk_station_postings_post CHECK (post IN ('SHO','Investigation Officer','Muharrir','Duty Officer')),
  CONSTRAINT chk_station_postings_dates CHECK (to_date IS NULL OR to_date >= from_date),
  CONSTRAINT fk_station_postings_officers FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_station_postings_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION
);
-- A station can have only one current SHO (current = no end date).
CREATE UNIQUE INDEX ux_station_postings_one_current_sho
  ON station_postings (station_id) WHERE post = 'SHO' AND to_date IS NULL;
GO
EOF

cat > sql/02_seed/00_seed_ranks.sql <<'EOF'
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
EOF

F=sql/02_seed/02_seed_organisation.sql
if grep -q "\[rank\], duty_status" "$F"; then
  sed -i 's/officer_id, station_id, full_name, badge_number, \[rank\], duty_status/officer_id, station_id, rank_id, full_name, badge_number, duty_status/' "$F"
  sed -i -E "s/^ \(([0-9]+), *([0-9]+), *(.*),'(Assistant Sub-Inspector|Sub-Inspector|Inspector|Superintendent)',('[A-Za-z ]+')\)/ (\1,\2,@@\4@@,\3,\5)/" "$F"
  sed -i "s/@@Superintendent@@/7/; s/@@Inspector@@/5/; s/@@Sub-Inspector@@/4/; s/@@Assistant Sub-Inspector@@/3/" "$F"
  if grep -q "@@" "$F" || grep -q "\[rank\]" "$F"; then echo "Officer seed edit failed - send me: sed -n 1,20p $F"; exit 1; fi
  sed -i 's/^SET IDENTITY_INSERT officers OFF;/&\n\n-- Chain of command (Phase 1): who reports to whom. an SHO or senior command officer always has a higher rank.\nUPDATE officers SET reports_to_officer_id = 1 WHERE officer_id IN (2, 9, 11);\nUPDATE officers SET reports_to_officer_id = 2 WHERE officer_id IN (3, 4);\nUPDATE officers SET reports_to_officer_id = 5 WHERE officer_id = 6;\nUPDATE officers SET reports_to_officer_id = 6 WHERE officer_id = 7;\nUPDATE officers SET reports_to_officer_id = 7 WHERE officer_id = 8;\nUPDATE officers SET reports_to_officer_id = 9 WHERE officer_id = 10;\nUPDATE officers SET reports_to_officer_id = 11 WHERE officer_id = 12;/' "$F"
  echo "officer seed updated"
else
  echo "officer seed already updated, skipped"
fi

cat > sql/02_seed/10_seed_postings.sql <<'EOF'
-- 10_seed_postings.sql  (Phase 1) One SHO and one Investigation Officer per station.
INSERT INTO station_postings (officer_id, station_id, post, from_date, to_date) VALUES
 (2, 1, 'SHO',                  '2026-01-01', NULL),
 (3, 1, 'Investigation Officer','2026-01-01', NULL),
 (6, 2, 'SHO',                  '2026-01-01', NULL),
 (7, 2, 'Investigation Officer','2026-01-01', NULL),
 (9, 3, 'SHO',                  '2026-01-01', NULL),
 (10,3, 'Investigation Officer','2026-01-01', NULL);
GO
EOF

cat > sql/03_logic/triggers_ranks.sql <<'EOF'
-- triggers_ranks.sql  (Phase 1)
-- Rule 1: an officer must report to somebody of a HIGHER rank.
CREATE OR ALTER TRIGGER dbo.trg_officers_chain_of_command ON dbo.officers
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT (UPDATE(rank_id) OR UPDATE(reports_to_officer_id)) RETURN;
  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks ro ON ro.rank_id = o.rank_id
    JOIN dbo.officers s ON s.officer_id = o.reports_to_officer_id
    JOIN dbo.ranks rs ON rs.rank_id = s.rank_id
    WHERE rs.rank_level <= ro.rank_level
      AND (o.officer_id IN (SELECT officer_id FROM inserted)
        OR s.officer_id IN (SELECT officer_id FROM inserted)))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50202, 'An officer must report to someone of a higher rank.', 1;
  END
END;
GO

-- Rule 2: an officer can only be posted at his own station.
-- Rule 3: an SHO must be a Sub-Inspector or higher.
CREATE OR ALTER TRIGGER dbo.trg_station_postings_rules ON dbo.station_postings
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.officers o ON o.officer_id = i.officer_id
             WHERE o.station_id <> i.station_id)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50201, 'An officer can only be posted at his own station.', 1;
  END
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.officers o ON o.officer_id = i.officer_id
             JOIN dbo.ranks r ON r.rank_id = o.rank_id
             WHERE i.post = 'SHO'
               AND r.rank_level < (SELECT rank_level FROM dbo.ranks WHERE rank_name = 'Sub-Inspector'))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50200, 'An SHO must be a Sub-Inspector or higher.', 1;
  END
END;
GO
EOF

cat > sql/06_tests/test_phase1_ranks.sql <<'EOF'
-- test_phase1_ranks.sql : run after a full rebuild. Expected: every row PASS.
SET NOCOUNT ON;
DECLARE @r TABLE (id INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @total INT;

SELECT @n = COUNT(*) FROM ranks;
INSERT @r (test, result, detail) VALUES ('11 ranks are seeded', CASE WHEN @n = 11 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

INSERT @r (test, result, detail)
SELECT 'Constable is level 1 and Inspector General is level 11',
  CASE WHEN (SELECT rank_level FROM ranks WHERE rank_name = 'Constable') = 1
        AND (SELECT rank_level FROM ranks WHERE rank_name = 'Inspector General') = 11 THEN 'PASS' ELSE 'FAIL' END, '';

SELECT @n = COUNT(*) FROM officers o JOIN ranks r ON r.rank_id = o.rank_id;
SELECT @total = COUNT(*) FROM officers;
INSERT @r (test, result, detail) VALUES ('Every officer has a valid rank', CASE WHEN @n = @total THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of ', @total));

SELECT @n = COUNT(*)
FROM officers o JOIN ranks ro ON ro.rank_id = o.rank_id
JOIN officers s ON s.officer_id = o.reports_to_officer_id JOIN ranks rs ON rs.rank_id = s.rank_id
WHERE rs.rank_level <= ro.rank_level;
INSERT @r (test, result, detail) VALUES ('Nobody reports to an officer of equal or lower rank', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' violations'));

SELECT @n = COUNT(*) FROM police_stations ps
WHERE (SELECT COUNT(*) FROM station_postings sp WHERE sp.station_id = ps.station_id AND sp.post = 'SHO' AND sp.to_date IS NULL) = 1;
SELECT @total = COUNT(*) FROM police_stations;
INSERT @r (test, result, detail) VALUES ('Every station has exactly one current SHO', CASE WHEN @n = @total THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of ', @total, ' stations'));

-- Rejections. Each one runs in its own transaction, because the trigger rolls the transaction back.
BEGIN TRANSACTION;
BEGIN TRY
  UPDATE officers SET reports_to_officer_id = 4 WHERE officer_id = 3;   -- both are Sub-Inspectors
  INSERT @r (test, result, detail) VALUES ('SHO / SP of equal rank is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('SHO / SP of equal rank is rejected', CASE WHEN ERROR_NUMBER() = 50202 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO station_postings (officer_id, station_id, post, from_date, to_date)
  VALUES (8, 2, 'SHO', '2025-01-01', '2025-12-31');                    -- officer 8 is an Assistant Sub-Inspector
  INSERT @r (test, result, detail) VALUES ('Assistant Sub-Inspector cannot be SHO', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Assistant Sub-Inspector cannot be SHO', CASE WHEN ERROR_NUMBER() = 50200 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO station_postings (officer_id, station_id, post, from_date)
  VALUES (3, 2, 'Investigation Officer', '2026-01-01');                -- officer 3 belongs to station 1
  INSERT @r (test, result, detail) VALUES ('Officer cannot be posted at another station', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Officer cannot be posted at another station', CASE WHEN ERROR_NUMBER() = 50201 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO station_postings (officer_id, station_id, post, from_date)
  VALUES (3, 1, 'SHO', '2026-06-01');                                  -- station 1 already has a current SHO
  INSERT @r (test, result, detail) VALUES ('A second current SHO is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('A second current SHO is rejected', CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT test, result, detail FROM @r ORDER BY id;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed, COUNT(*) AS total FROM @r;
EOF

# build_all.sql: add the new files in the right order
grep -q 05b_ranks build_all.sql || sed -i 's|^:r sql/01_schema/05_incident_statuses.sql|&\n:r sql/01_schema/05b_ranks.sql|' build_all.sql
grep -q 06b_station_postings build_all.sql || sed -i 's|^:r sql/01_schema/06_officers.sql|&\n:r sql/01_schema/06b_station_postings.sql|' build_all.sql
grep -q 00_seed_ranks build_all.sql || sed -i 's|^:r sql/02_seed/01_seed_reference.sql|:r sql/02_seed/00_seed_ranks.sql\n&|' build_all.sql
grep -q 10_seed_postings build_all.sql || sed -i 's|^:r sql/02_seed/02_seed_organisation.sql|&\n:r sql/02_seed/10_seed_postings.sql|' build_all.sql
grep -q triggers_ranks build_all.sql || sed -i 's|^:r sql/03_logic/triggers_b.sql|&\n:r sql/03_logic/triggers_ranks.sql|' build_all.sql
echo; echo "Done. build_all.sql now contains:"; grep -n -E "ranks|postings" build_all.sql
