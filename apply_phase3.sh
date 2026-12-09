#!/bin/bash
# apply_phase3.sh  - run from the CaseVault folder. Safe to run twice.
[ -f build_all.sql ] || { echo "Run this from the CaseVault folder (build_all.sql not found)"; exit 1; }
[ -f sql/03_logic/procedures_b.sql ] || { echo "procedures_b.sql not found"; exit 1; }

if grep -q "dbo.sp_add_fir_section" sql/03_logic/procedures_b.sql; then
  echo "procedures_b.sql already updated - skipping"
else
cat > /tmp/phase3_new_procs.sql <<'EOF'
CREATE OR ALTER PROCEDURE dbo.sp_review_incident
  @incident_id              INT,
  @outcome                  VARCHAR(30),
  @reviewed_by              INT,
  @reason                   VARCHAR(500) = NULL,
  @duplicate_of_incident_id INT = NULL,
  @case_id                  INT = NULL OUTPUT,     -- the new case when the outcome is Case Opened
  @station_id               INT = NULL,            -- U11: optional, corrects the incident's station during review
  @section_ids              VARCHAR(200) = NULL,   -- Phase 3: legal section ids for the FIR, e.g. '1,5' (Case Opened only)
  @fir_narrative            VARCHAR(1000) = NULL   -- Phase 3: FIR text; a default sentence is used if empty
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @case_id = NULL;

  BEGIN TRY
    IF dbo.fn_is_sho_or_above(@reviewed_by) = 0
      THROW 50140, 'Only an SHO or senior command officer can review an incident.', 1;
    IF @outcome IS NULL OR @outcome NOT IN ('Case Opened', 'Duplicate', 'No Investigation Required', 'Invalid')
      THROW 50141, 'Outcome must be Case Opened, Duplicate, No Investigation Required or Invalid.', 1;
    IF @outcome <> 'Case Opened' AND (@reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0)
      THROW 50142, 'A reason is required for this outcome.', 1;
    IF @outcome = 'Duplicate' AND @duplicate_of_incident_id IS NULL
      THROW 50143, 'Say which incident this is a duplicate of.', 1;

    -- Phase 3: check the FIR sections before anything is changed
    IF @section_ids IS NOT NULL
    BEGIN
      IF @outcome <> 'Case Opened'
        THROW 50225, 'Legal sections can only be given when the outcome is Case Opened.', 1;
      IF EXISTS (SELECT 1 FROM STRING_SPLIT(@section_ids, ',') s
                 WHERE TRY_CAST(LTRIM(RTRIM(s.value)) AS INT) IS NULL
                    OR NOT EXISTS (SELECT 1 FROM legal_sections l
                                   WHERE l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)))
        THROW 50221, 'One of the legal section ids does not exist.', 1;
      IF NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@section_ids, ',') s
                     JOIN legal_sections l ON l.section_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
                     WHERE l.is_cognizable = 1)
        THROW 50222, 'Every section given is non-cognizable. Police cannot register an FIR for these without a magistrate''s order. Record it in the daily register instead.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @status INT, @dup_of INT;
    SELECT @status = incident_status_id, @dup_of = duplicate_of_incident_id
    FROM incidents WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = @incident_id;

    IF @status IS NULL THROW 50144, 'The incident does not exist.', 1;
    IF @status = 6     THROW 50145, 'Invalid reports are final and cannot be reviewed again.', 1;
    IF @status = 3 OR EXISTS (SELECT 1 FROM case_incidents WHERE incident_id = @incident_id AND link_type = 'Original')
      THROW 50146, 'This incident already has a case. Manage it through the case.', 1;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @reviewed_by);

    -- U11: the SHO / SP may correct the station during review (the case takes its station from this incident)
    IF @station_id IS NOT NULL
    BEGIN
      IF NOT EXISTS (SELECT 1 FROM police_stations WHERE station_id = @station_id)
        THROW 50148, 'The station does not exist.', 1;
      IF @station_id <> (SELECT station_id FROM incidents WHERE incident_id = @incident_id)
      BEGIN
        UPDATE incidents SET station_id = @station_id WHERE incident_id = @incident_id;
        EXEC dbo.sp_write_audit @user_id, 'CORRECT_STATION', 'incidents', @incident_id;
      END
    END

    -- U5: reverse an earlier (mistaken) duplicate decision
    IF @status = 4
    BEGIN
      IF @outcome = 'Duplicate' AND @duplicate_of_incident_id = @dup_of
        THROW 50147, 'It is already marked as a duplicate of that incident.', 1;

      DECLARE @old_case INT = (SELECT TOP 1 case_id FROM case_incidents
                               WHERE incident_id = @incident_id AND link_type = 'Duplicate Report');
      IF @old_case IS NOT NULL
      BEGIN
        DELETE FROM case_incidents WHERE incident_id = @incident_id AND link_type = 'Duplicate Report';
        INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
        VALUES (@old_case, @reviewed_by, NULL, NULL,
                CONCAT('Report ', @incident_id, ' was wrongly marked a duplicate and has been unlinked from this case.'));
      END
      UPDATE incidents SET duplicate_of_incident_id = NULL, incident_status_id = 2
      WHERE incident_id = @incident_id;
      EXEC dbo.sp_write_audit @user_id, 'REVERSE_DUPLICATE', 'incidents', @incident_id;
      SET @status = 2;
    END

    IF @outcome = 'Duplicate'
    BEGIN
      EXEC dbo.sp_mark_duplicate @incident_id, @duplicate_of_incident_id, @reviewed_by, @reason;
    END
    ELSE IF @outcome = 'Case Opened'
    BEGIN
      INSERT INTO cases (status_id, created_by) VALUES (1, @reviewed_by);
      SET @case_id = SCOPE_IDENTITY();

      INSERT INTO case_incidents (case_id, incident_id, link_type) VALUES (@case_id, @incident_id, 'Original');

      -- incidents earlier marked as duplicates of this one now join the case
      INSERT INTO case_incidents (case_id, incident_id, link_type)
      SELECT @case_id, d.incident_id, 'Duplicate Report'
      FROM incidents d
      WHERE d.duplicate_of_incident_id = @incident_id
        AND NOT EXISTS (SELECT 1 FROM case_incidents x WHERE x.incident_id = d.incident_id);

      INSERT INTO investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note)
      VALUES (@case_id, @reviewed_by, NULL, 1, CONCAT('Case opened from incident ', @incident_id, '.'));

      UPDATE incidents
      SET incident_status_id = 3, reviewed_by = @reviewed_by, reviewed_at = SYSDATETIME(),
          review_reason = @reason
      WHERE incident_id = @incident_id;

      -- Phase 3: register the FIR (the incident must already be 'Case Opened', see trg_firs_rules)
      DECLARE @fir_station INT, @fir_by INT, @fir_reported DATETIME2(0), @fir_time DATETIME2(0),
              @fir_no INT, @fir_id INT;
      SELECT @fir_station = station_id, @fir_by = reported_by, @fir_reported = reported_at
      FROM incidents WHERE incident_id = @incident_id;

      -- the FIR is registered by an officer of the incident's station:
      -- the officer who took the report, else the reviewer, else the most senior officer of that station
      IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @fir_by AND station_id = @fir_station)
      BEGIN
        IF EXISTS (SELECT 1 FROM officers WHERE officer_id = @reviewed_by AND station_id = @fir_station)
          SET @fir_by = @reviewed_by;
        ELSE
          SET @fir_by = (SELECT TOP 1 officer_id FROM officers
                         WHERE station_id = @fir_station ORDER BY rank_id DESC, officer_id);
      END
      IF @fir_by IS NULL
        THROW 50224, 'The station has no officer who can register the FIR.', 1;

      SET @fir_time = CASE WHEN SYSDATETIME() < @fir_reported THEN @fir_reported ELSE SYSDATETIME() END;

      -- next FIR number of this station in this year (locked so two reviews cannot take the same number)
      SELECT @fir_no = ISNULL(MAX(fir_no), 0) + 1
      FROM firs WITH (UPDLOCK, HOLDLOCK)
      WHERE station_id = @fir_station AND fir_year = YEAR(@fir_time);

      INSERT INTO firs (station_id, incident_id, registered_by, fir_no, registered_at, narrative)
      VALUES (@fir_station, @incident_id, @fir_by, @fir_no, @fir_time,
              ISNULL(NULLIF(LTRIM(RTRIM(@fir_narrative)), ''),
                     CONCAT('FIR registered on review of incident ', @incident_id, '.')));
      SET @fir_id = SCOPE_IDENTITY();

      IF @section_ids IS NOT NULL
        INSERT INTO fir_sections (fir_id, section_id)
        SELECT DISTINCT @fir_id, TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
        FROM STRING_SPLIT(@section_ids, ',') s;

      EXEC dbo.sp_write_audit @user_id, 'OPEN_CASE', 'cases', @case_id;
      EXEC dbo.sp_write_audit @user_id, 'REGISTER_FIR', 'firs', @fir_id;
    END
    ELSE
    BEGIN
      -- 'No Investigation Required' is the daily-register entry (see v_daily_register)
      UPDATE incidents
      SET incident_status_id = CASE @outcome WHEN 'No Investigation Required' THEN 5 ELSE 6 END,
          reviewed_by = @reviewed_by, reviewed_at = SYSDATETIME(), review_reason = @reason
      WHERE incident_id = @incident_id;

      EXEC dbo.sp_write_audit @user_id, 'REVIEW_INCIDENT', 'incidents', @incident_id;
    END

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- Phase 3: add a legal section to an existing FIR (sections are often added later in real life)
CREATE OR ALTER PROCEDURE dbo.sp_add_fir_section
  @fir_id     INT,
  @section_id INT,
  @officer_id INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRY
    IF dbo.fn_is_sho_or_above(@officer_id) = 0
      THROW 50226, 'Only an SHO or senior command officer can add a section to an FIR.', 1;
    IF NOT EXISTS (SELECT 1 FROM firs WHERE fir_id = @fir_id)
      THROW 50227, 'The FIR does not exist.', 1;
    IF NOT EXISTS (SELECT 1 FROM legal_sections WHERE section_id = @section_id)
      THROW 50221, 'The legal section does not exist.', 1;
    IF EXISTS (SELECT 1 FROM fir_sections WHERE fir_id = @fir_id AND section_id = @section_id)
      THROW 50223, 'This section is already on the FIR.', 1;

    INSERT INTO fir_sections (fir_id, section_id) VALUES (@fir_id, @section_id);

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @officer_id);
    EXEC dbo.sp_write_audit @user_id, 'ADD_FIR_SECTION', 'firs', @fir_id;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO
EOF
  cp sql/03_logic/procedures_b.sql sql/03_logic/procedures_b.sql.bak
  awk -v f=/tmp/phase3_new_procs.sql '
    /CREATE OR ALTER PROCEDURE dbo.sp_review_incident/ { while ((getline l < f) > 0) print l; skip=1 }
    skip && /^GO/ { skip=0; next }
    !skip { print }' sql/03_logic/procedures_b.sql.bak > sql/03_logic/procedures_b.sql
  rm sql/03_logic/procedures_b.sql.bak
  echo "procedures_b.sql updated"
fi

if grep -q "v_daily_register" sql/03_logic/views_fir_b.sql; then
  echo "views_fir_b.sql already updated - skipping"
else
cat >> sql/03_logic/views_fir_b.sql <<'EOF'

-- Phase 3: the daily register (Roznamcha). A complaint the SHO / SP decided not to investigate
-- is written here with the reason. No FIR and no case. entry_no runs 1, 2, 3 per station and year.
CREATE OR ALTER VIEW dbo.v_daily_register
AS
SELECT ROW_NUMBER() OVER (PARTITION BY i.station_id, YEAR(i.reviewed_at)
                          ORDER BY i.reviewed_at, i.incident_id) AS entry_no,
       YEAR(i.reviewed_at) AS entry_year,
       i.incident_id,
       ps.station_name,
       cc.category_name,
       i.reported_at,
       i.reviewed_at AS entered_at,
       i.reviewed_by AS reviewed_by_officer_id,
       i.review_reason AS reason
FROM dbo.incidents i
JOIN dbo.police_stations ps ON ps.station_id = i.station_id
JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
WHERE i.incident_status_id = 5;
GO
EOF
  echo "views_fir_b.sql updated"
fi

cat > sql/06_tests/test_phase3_fir_review_b.sql <<'EOF'
-- test_phase3_fir_review_b.sql : run on casevault after a full rebuild. Expected: every row PASS (or SKIP).
-- Every test is rolled back, so the data stays as it was.
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(5), detail VARCHAR(300));

DECLARE @A INT, @B INT, @C INT, @cog INT, @non INT, @case INT, @fir INT, @n INT, @n2 INT, @msg VARCHAR(400);
DECLARE @stA INT, @maxbefore INT, @newst INT;

SELECT @A = MIN(incident_id) FROM incidents WHERE incident_status_id IN (1, 2);
SELECT @B = MIN(incident_id) FROM incidents WHERE incident_status_id IN (1, 2) AND incident_id > @A;
SELECT @C = MIN(incident_id) FROM incidents WHERE incident_status_id IN (1, 2) AND incident_id > @B;
SELECT @cog = MIN(section_id) FROM legal_sections WHERE is_cognizable = 1;
SELECT @non = MIN(section_id) FROM legal_sections WHERE is_cognizable = 0;
SELECT @stA = station_id FROM incidents WHERE incident_id = @A;

IF @A IS NULL OR @B IS NULL OR @C IS NULL OR @cog IS NULL
BEGIN
  INSERT @r (test, result, detail) VALUES ('Setup: three reviewable incidents and a cognizable section', 'FAIL', 'not found in seed data');
  SELECT * FROM @r; RETURN;
END

-- 1-4. Case Opened creates the FIR with its sections
SELECT @maxbefore = ISNULL(MAX(fir_no), 0) FROM firs WHERE station_id = @stA AND fir_year = YEAR(SYSDATETIME());
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @A, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, @cog;
SELECT @fir = fir_id FROM firs WHERE incident_id = @A;
SELECT @n = COUNT(*) FROM firs WHERE incident_id = @A AND station_id = @stA;
SELECT @n2 = COUNT(*) FROM fir_sections WHERE fir_id = @fir AND section_id = @cog;
DECLARE @no INT = (SELECT fir_no FROM firs WHERE fir_id = @fir);
DECLARE @vw INT = (SELECT COUNT(*) FROM v_fir_register WHERE incident_id = @A AND case_id = @case);
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('1 Case Opened registers one FIR at the incident station', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('FIRs found: ', @n));
INSERT @r (test, result, detail) VALUES ('2 The FIR number is the next one for that station and year', CASE WHEN @no = @maxbefore + 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('number ', @no, ', previous highest ', @maxbefore));
INSERT @r (test, result, detail) VALUES ('3 The given section is stored on the FIR', CASE WHEN @n2 = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @n2));
INSERT @r (test, result, detail) VALUES ('4 The FIR shows in the FIR register with its case', CASE WHEN @vw = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @vw));

-- 5. Case Opened without sections still creates the FIR
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @B, 'Case Opened', 1, NULL, NULL, @case OUTPUT;
SELECT @n = COUNT(*) FROM firs WHERE incident_id = @B;
SELECT @n2 = COUNT(*) FROM fir_sections fs JOIN firs f ON f.fir_id = fs.fir_id WHERE f.incident_id = @B;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('5 Without sections the FIR is still created (sections added later)', CASE WHEN @n = 1 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('FIRs ', @n, ', sections ', @n2));

-- 6. sections can be added later; a repeated section is rejected
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @B, 'Case Opened', 1, NULL, NULL, @case OUTPUT;
SELECT @fir = fir_id FROM firs WHERE incident_id = @B;
EXEC dbo.sp_add_fir_section @fir, @cog, 1;
SELECT @n = COUNT(*) FROM fir_sections WHERE fir_id = @fir AND section_id = @cog;
SET @msg = 'no error';
BEGIN TRY EXEC dbo.sp_add_fir_section @fir, @cog, 1; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('6a A section can be added to an FIR later', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @n));
INSERT @r (test, result, detail) VALUES ('6b The same section cannot be added twice', CASE WHEN @msg LIKE '%already on the FIR%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- 7. unknown section id is rejected and nothing is created
SET @msg = 'no error';
BEGIN TRY EXEC dbo.sp_review_incident @C, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, '99999'; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SELECT @n = COUNT(*) FROM firs WHERE incident_id = @C;
SELECT @n2 = incident_status_id FROM incidents WHERE incident_id = @C;
INSERT @r (test, result, detail) VALUES ('7 An unknown section id is rejected, nothing created', CASE WHEN @msg LIKE '%does not exist%' AND @n = 0 AND @n2 IN (1, 2) THEN 'PASS' ELSE 'FAIL' END, @msg);

-- 8. only non-cognizable sections: rejected
IF @non IS NULL
  INSERT @r (test, result, detail) VALUES ('8 Only non-cognizable sections are rejected', 'SKIP', 'no non-cognizable section in the seed');
ELSE
BEGIN
  SET @msg = 'no error';
  BEGIN TRY EXEC dbo.sp_review_incident @C, 'Case Opened', 1, NULL, NULL, @case OUTPUT, NULL, @non; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  SELECT @n = COUNT(*) FROM firs WHERE incident_id = @C;
  SELECT @n2 = incident_status_id FROM incidents WHERE incident_id = @C;
  INSERT @r (test, result, detail) VALUES ('8 Only non-cognizable sections are rejected', CASE WHEN @msg LIKE '%non-cognizable%' AND @n = 0 AND @n2 IN (1, 2) THEN 'PASS' ELSE 'FAIL' END, @msg);
END

-- 9. sections given with another outcome are rejected
SET @msg = 'no error';
BEGIN TRY EXEC dbo.sp_review_incident @C, 'Invalid', 1, 'x', NULL, @case OUTPUT, NULL, @cog; END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('9 Sections with an outcome other than Case Opened are rejected', CASE WHEN @msg LIKE '%only be given%' THEN 'PASS' ELSE 'FAIL' END, @msg);

-- 10. No Investigation Required = daily register entry, no FIR
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @C, 'No Investigation Required', 1, 'Minor quarrel, parties settled';
SELECT @n = COUNT(*) FROM v_daily_register WHERE incident_id = @C AND reason = 'Minor quarrel, parties settled';
SELECT @n2 = COUNT(*) FROM firs WHERE incident_id = @C;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('10 No Investigation Required appears in the daily register, with no FIR', CASE WHEN @n = 1 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT('register rows ', @n, ', FIRs ', @n2));

-- 11. station correction: the FIR follows the corrected station and is registered by an officer there
SELECT TOP 1 @newst = o.station_id FROM officers o WHERE o.station_id <> @stA ORDER BY o.station_id;
BEGIN TRANSACTION;
EXEC dbo.sp_review_incident @A, 'Case Opened', 1, NULL, NULL, @case OUTPUT, @newst;
SELECT @n = COUNT(*) FROM firs f JOIN officers o ON o.officer_id = f.registered_by
WHERE f.incident_id = @A AND f.station_id = @newst AND o.station_id = @newst;
ROLLBACK TRANSACTION;
INSERT @r (test, result, detail) VALUES ('11 With a corrected station, the FIR belongs to the new station', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('rows: ', @n));

SELECT n, test, result, detail FROM @r ORDER BY n;
GO
EOF
echo "test file written: sql/06_tests/test_phase3_fir_review_b.sql"
echo; echo "Done. Check:"; grep -n "sp_add_fir_section\|@section_ids" sql/03_logic/procedures_b.sql | head -5; grep -n "v_daily_register" sql/03_logic/views_fir_b.sql
