#!/bin/bash
# Phase 2: legal sections, FIRs, FIR sections. Run from the CaseVault repo root:  bash apply_phase2.sh
set -e
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }
[ -f sql/01_schema/12_incidents.sql ] || { echo "sql/01_schema/12_incidents.sql not found"; exit 1; }
[ -f sql/01_schema/05b_ranks.sql ] || { echo "Phase 1 is not on this branch yet. Run: git merge main"; exit 1; }

cat > sql/01_schema/24_legal_sections.sql <<'EOF'
-- 24_legal_sections.sql  (Phase 2)
-- Master list of the sections of law an FIR can charge (for example PPC 379 theft).
CREATE TABLE legal_sections (
  section_id    INT IDENTITY(1,1) PRIMARY KEY,
  law           VARCHAR(10) NOT NULL,
  section_no    VARCHAR(15) NOT NULL,
  offence_title VARCHAR(150) NOT NULL,
  is_cognizable BIT NOT NULL,   -- cognizable: police may register an FIR and investigate without a magistrate's order
  is_bailable   BIT NOT NULL,
  CONSTRAINT chk_legal_sections_law CHECK (law IN ('PPC','CrPC','Other')),
  CONSTRAINT uq_legal_sections UNIQUE (law, section_no)
);
GO
EOF

cat > sql/01_schema/25_firs.sql <<'EOF'
-- 25_firs.sql  (Phase 2)
-- First Information Report. One FIR per incident; the number is unique per station per year (like 142/2026).
-- Only a cognizable offence gets an FIR, so there is no is_cognizable column here: it is read from the sections.
SET QUOTED_IDENTIFIER ON;
GO
CREATE TABLE firs (
  fir_id        INT IDENTITY(1,1) PRIMARY KEY,
  station_id    INT NOT NULL,
  incident_id   INT NOT NULL,
  registered_by INT NOT NULL,
  fir_no        INT NOT NULL,
  registered_at DATETIME2(0) NOT NULL CONSTRAINT df_firs_registered_at DEFAULT SYSDATETIME(),
  fir_year      AS YEAR(registered_at) PERSISTED,      -- calculated, so it can never disagree with the date
  delay_reason  VARCHAR(300) NULL,                     -- why the report came late, if it did
  narrative     VARCHAR(1000) NOT NULL,
  CONSTRAINT chk_firs_no CHECK (fir_no > 0),
  CONSTRAINT uq_firs_incident UNIQUE (incident_id),
  CONSTRAINT uq_firs_number UNIQUE (station_id, fir_year, fir_no),
  CONSTRAINT fk_firs_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION,
  CONSTRAINT fk_firs_incidents FOREIGN KEY (incident_id)
    REFERENCES incidents (incident_id) ON DELETE NO ACTION,
  CONSTRAINT fk_firs_officers FOREIGN KEY (registered_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
EOF

cat > sql/01_schema/26_fir_sections.sql <<'EOF'
-- 26_fir_sections.sql  (Phase 2)  The sections charged in each FIR (an FIR can charge several).
CREATE TABLE fir_sections (
  fir_id     INT NOT NULL,
  section_id INT NOT NULL,
  CONSTRAINT pk_fir_sections PRIMARY KEY (fir_id, section_id),
  CONSTRAINT fk_fir_sections_firs FOREIGN KEY (fir_id)
    REFERENCES firs (fir_id) ON DELETE NO ACTION,
  CONSTRAINT fk_fir_sections_legal_sections FOREIGN KEY (section_id)
    REFERENCES legal_sections (section_id) ON DELETE NO ACTION
);
GO
EOF

cat > sql/02_seed/11_seed_legal_sections.sql <<'EOF'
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
EOF

cat > sql/02_seed/12_seed_firs.sql <<'EOF'
-- 12_seed_firs.sql  (Phase 2)
-- One FIR for each incident that became a case (incidents 1-8). The FIR is registered when the
-- supervisor opens the case, so registered_at is the review time of the incident.
-- Numbers run per station per year in the order the FIRs were registered.
SET QUOTED_IDENTIFIER ON;
GO
SET IDENTITY_INSERT firs ON;
INSERT INTO firs (fir_id, station_id, incident_id, registered_by, fir_no, registered_at, delay_reason, narrative) VALUES
 (1, 1, 1, 2, 1, '2026-11-03T10:30:00', NULL, 'Complainant reports that a mobile phone was stolen near Liberty Market on the night of 2 November.'),
 (2, 1, 2, 3, 2, '2026-11-05T09:30:00', NULL, 'Complainant was robbed at gunpoint on MM Alam Road; cash and phone taken.'),
 (3, 2, 3, 6, 1, '2026-10-12T11:00:00', 'Complainant was out of the city and reported two days later', 'House in Model Town was broken into at night; jewellery and cash missing.'),
 (4, 2, 4, 7, 2, '2026-11-09T11:45:00', NULL, 'Complainant was beaten with a rod during a dispute at Link Road market and injured.'),
 (5, 3, 5, 9, 1, '2026-10-10T14:30:00', NULL, 'Complainant lost money to a caller who pretended to be a bank officer.'),
 (6, 3, 6, 10, 2, '2026-11-12T09:00:00', NULL, 'Complainant reports that a motorcycle was stolen from Anarkali food street.'),
 (7, 1, 7, 2, 3, '2026-11-14T09:00:00', NULL, 'Shop in Garden Town was broken into overnight; stock stolen.'),
 (8, 2, 8, 7, 3, '2026-11-26T09:00:00', NULL, 'Complainant reports a theft in the Township commercial area.');
SET IDENTITY_INSERT firs OFF;
GO
INSERT INTO fir_sections (fir_id, section_id) VALUES
 (1, 3), (2, 5), (3, 7), (4, 2), (5, 6), (6, 4), (7, 7), (8, 3);
GO
EOF

cat > sql/03_logic/triggers_firs.sql <<'EOF'
-- triggers_firs.sql  (Phase 2)
-- Rules for an FIR. Each failure rolls back and raises an error.
CREATE OR ALTER TRIGGER dbo.trg_firs_rules ON dbo.firs
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  -- 50210: only an incident whose case was opened can have an FIR
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.incidents n ON n.incident_id = i.incident_id
             JOIN dbo.incident_statuses s ON s.incident_status_id = n.incident_status_id
             WHERE s.status_name <> 'Case Opened')
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50210, 'An FIR can only be registered for an incident whose case was opened.', 1;
  END
  -- 50211: the FIR belongs to the station that handles the incident
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.incidents n ON n.incident_id = i.incident_id
             WHERE n.station_id <> i.station_id)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50211, 'The FIR must belong to the station that handles the incident.', 1;
  END
  -- 50212: not before the incident was reported
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.incidents n ON n.incident_id = i.incident_id
             WHERE i.registered_at < n.reported_at)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50212, 'An FIR cannot be registered before the incident was reported.', 1;
  END
  -- 50213: registered by an officer of the same station
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.officers o ON o.officer_id = i.registered_by
             WHERE o.station_id <> i.station_id)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50213, 'The FIR must be registered by an officer of the same station.', 1;
  END
END;
GO
EOF

cat > sql/03_logic/views_fir_b.sql <<'EOF'
-- views_fir_b.sql  (Phase 2)  The FIR register: one row per FIR with its sections and its case.
CREATE OR ALTER VIEW dbo.v_fir_register
AS
SELECT f.fir_id,
       CONCAT(f.fir_no, '/', f.fir_year) AS fir_label,
       ps.station_name,
       cc.category_name,
       (SELECT STRING_AGG(CONCAT(ls.law, ' ', ls.section_no), ', ') WITHIN GROUP (ORDER BY ls.section_no)
        FROM dbo.fir_sections fs
        JOIN dbo.legal_sections ls ON ls.section_id = fs.section_id
        WHERE fs.fir_id = f.fir_id) AS sections,
       f.registered_at,
       o.full_name AS registered_by_name,
       f.incident_id,
       ci.case_id,
       cs.status_name AS case_status,
       f.delay_reason
FROM dbo.firs f
JOIN dbo.police_stations ps ON ps.station_id = f.station_id
JOIN dbo.incidents i ON i.incident_id = f.incident_id
JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
JOIN dbo.officers o ON o.officer_id = f.registered_by
LEFT JOIN dbo.case_incidents ci ON ci.incident_id = f.incident_id
LEFT JOIN dbo.cases c ON c.case_id = ci.case_id
LEFT JOIN dbo.case_statuses cs ON cs.status_id = c.status_id;
GO
EOF

cat > sql/06_tests/test_phase2_fir_b.sql <<'EOF'
-- test_phase2_fir_b.sql : run after a full rebuild. Expected: every row PASS.
SET NOCOUNT ON;
DECLARE @r TABLE (id INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @t NVARCHAR(200);

SELECT @n = COUNT(*) FROM legal_sections;
INSERT @r (test, result, detail) VALUES ('8 legal sections are seeded', CASE WHEN @n = 8 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM firs;
INSERT @r (test, result, detail) VALUES ('8 FIRs are seeded (one per case)', CASE WHEN @n = 8 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @n = COUNT(*) FROM firs f WHERE NOT EXISTS (SELECT 1 FROM fir_sections fs WHERE fs.fir_id = f.fir_id);
INSERT @r (test, result, detail) VALUES ('Every FIR charges at least one section', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' FIRs without a section'));

SELECT @n = COUNT(*) FROM (SELECT station_id, fir_year, MAX(fir_no) AS mx, COUNT(*) AS cnt FROM firs GROUP BY station_id, fir_year) x WHERE x.mx <> x.cnt;
INSERT @r (test, result, detail) VALUES ('FIR numbers run 1, 2, 3 ... with no gaps per station and year', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' groups with gaps'));

SELECT @n = COUNT(*) FROM firs f JOIN incidents i ON i.incident_id = f.incident_id JOIN incident_statuses s ON s.incident_status_id = i.incident_status_id WHERE s.status_name <> 'Case Opened';
INSERT @r (test, result, detail) VALUES ('Every FIR belongs to an incident whose case was opened', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' violations'));

SELECT @n = COUNT(*) FROM v_fir_register;
INSERT @r (test, result, detail) VALUES ('FIR register view shows 8 rows', CASE WHEN @n = 8 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

SELECT @t = fir_label FROM v_fir_register WHERE incident_id = 1;
INSERT @r (test, result, detail) VALUES ('Incident 1 has FIR number 1/2026', CASE WHEN @t = '1/2026' THEN 'PASS' ELSE 'FAIL' END, @t);

SELECT @t = sections FROM v_fir_register WHERE incident_id = 2;
INSERT @r (test, result, detail) VALUES ('The FIR for incident 2 charges PPC 392', CASE WHEN @t = 'PPC 392' THEN 'PASS' ELSE 'FAIL' END, @t);

-- Rejections. Each runs in its own transaction and is rolled back, so the data stays as it was.
-- 1. second FIR for the same incident
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, 1, 2, 9, '2026-11-20T10:00:00', 'x');
  INSERT @r (test, result, detail) VALUES ('A second FIR for the same incident is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('A second FIR for the same incident is rejected', CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 2. FIR for a duplicate incident (incident 10 is a Duplicate)
BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (2, 10, 7, 9, '2026-11-29T10:00:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR for a duplicate incident is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR for a duplicate incident is rejected', CASE WHEN ERROR_NUMBER() = 50210 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- For the next three tests the FIR of incident 1 is deleted first (inside the transaction), so incident 1 is free again.
-- 3. wrong station
BEGIN TRANSACTION;
BEGIN TRY
  DELETE FROM fir_sections WHERE fir_id = 1;  DELETE FROM firs WHERE fir_id = 1;
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (2, 1, 2, 1, '2026-11-03T10:30:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR at the wrong station is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR at the wrong station is rejected', CASE WHEN ERROR_NUMBER() = 50211 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 4. registered before the incident was reported (incident 1 was reported on 2026-11-03 09:30)
BEGIN TRANSACTION;
BEGIN TRY
  DELETE FROM fir_sections WHERE fir_id = 1;  DELETE FROM firs WHERE fir_id = 1;
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, 1, 2, 1, '2026-11-01T10:00:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR dated before the report is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR dated before the report is rejected', CASE WHEN ERROR_NUMBER() = 50212 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 5. registered by an officer of another station (officer 5 belongs to station 2)
BEGIN TRANSACTION;
BEGIN TRY
  DELETE FROM fir_sections WHERE fir_id = 1;  DELETE FROM firs WHERE fir_id = 1;
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, 1, 5, 1, '2026-11-03T10:30:00', 'x');
  INSERT @r (test, result, detail) VALUES ('FIR registered by an officer of another station is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('FIR registered by an officer of another station is rejected', CASE WHEN ERROR_NUMBER() = 50213 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 6. the same FIR number twice at one station in one year (station 1 already has 2/2026)
BEGIN TRANSACTION;
BEGIN TRY
  DELETE FROM fir_sections WHERE fir_id = 1;  DELETE FROM firs WHERE fir_id = 1;
  INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
  VALUES (1, 1, 2, 2, '2026-11-03T10:30:00', 'x');
  INSERT @r (test, result, detail) VALUES ('Duplicate FIR number at a station in a year is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Duplicate FIR number at a station in a year is rejected', CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT test, result, detail FROM @r ORDER BY id;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed, COUNT(*) AS total FROM @r;
EOF

# build_all.sql: add the new files in the right order (safe to run twice)
grep -q 24_legal_sections build_all.sql || sed -i 's|^:r sql/01_schema/23_evidence_transfers.sql|&\n:r sql/01_schema/24_legal_sections.sql\n:r sql/01_schema/25_firs.sql\n:r sql/01_schema/26_fir_sections.sql|' build_all.sql
grep -q 11_seed_legal_sections build_all.sql || sed -i 's|^:r sql/02_seed/09_seed_evidence.sql|&\n:r sql/02_seed/11_seed_legal_sections.sql\n:r sql/02_seed/12_seed_firs.sql|' build_all.sql
grep -q triggers_firs build_all.sql || sed -i 's|^:r sql/03_logic/triggers_ranks.sql|&\n:r sql/03_logic/triggers_firs.sql|' build_all.sql
grep -q views_fir_b build_all.sql || sed -i 's|^:r sql/03_logic/views_b.sql|&\n:r sql/03_logic/views_fir_b.sql|' build_all.sql
echo; echo "Done. build_all.sql now contains:"; grep -n -E "legal_sections|firs|fir_sections|views_fir_b" build_all.sql
