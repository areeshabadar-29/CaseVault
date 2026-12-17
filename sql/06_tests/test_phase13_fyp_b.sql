-- =====================================================================
-- test_phase13_fyp_b.sql (FYP Member B — Verification Suite)
-- Run with: sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase13_fyp_b.sql
-- Expected: EVERY row shows PASS (0 FAIL).
-- =====================================================================
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(150), result VARCHAR(4), detail VARCHAR(220));
DECLARE @n INT, @n2 INT, @err INT;

-- ---------------------------------------------------------------------
-- TASK B1: Read-Only Citizen E-Tag & CNIC Status Tracker
-- ---------------------------------------------------------------------

-- B1.1 Every existing Lahore incident has a seeded unique E-Tag
SELECT @n = COUNT(*) FROM dbo.complaint_etags;
SELECT @n2 = COUNT(*) FROM dbo.incidents i WHERE NOT EXISTS (SELECT 1 FROM dbo.complaint_etags ce WHERE ce.incident_id = i.incident_id);
INSERT @r VALUES (
  'B1.1 All existing Lahore incidents have seeded unique E-Tags in dbo.complaint_etags',
  CASE WHEN @n >= 335 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('etags=', @n, ', untagged_incidents=', @n2)
);

-- B1.2 v_citizen_case_tracker exposes ONLY the 9 approved privacy-safe columns
SELECT @n = COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID('dbo.v_citizen_case_tracker');
SELECT @n2 = COUNT(*) FROM sys.columns
WHERE object_id = OBJECT_ID('dbo.v_citizen_case_tracker')
  AND name IN ('pin_hash','national_id','complainant_id','suspect_name','statement_text','update_note','incident_id','case_id');
INSERT @r VALUES (
  'B1.2 v_citizen_case_tracker exposes ONLY 9 public fields (strictly hides PII, suspects, s.161, diary, pin_hash)',
  CASE WHEN @n = 9 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('total_cols=', @n, ', forbidden_cols=', @n2)
);

-- B1.3 sp_track_citizen_etag succeeds with E-Tag + CNIC last 4 digits (with or without dash)
DECLARE @track TABLE (
  etag_code VARCHAR(30), station_name VARCHAR(100), filing_date DATETIME2(0),
  incident_status VARCHAR(40), fir_no VARCHAR(30), case_status VARCHAR(40),
  assigned_io_name VARCHAR(100), assigned_io_rank VARCHAR(50), next_court_hearing_date DATE
);
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '0011';
SELECT @n = COUNT(*) FROM @track WHERE etag_code = 'LHR-GLB-2026-000001' AND fir_no = '1/2026' AND assigned_io_name IS NOT NULL AND next_court_hearing_date IS NOT NULL;
DELETE FROM @track;
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'lhr-glb-2026-000001', '001-1';
SELECT @n2 = COUNT(*) FROM @track WHERE etag_code = 'LHR-GLB-2026-000001';
INSERT @r VALUES (
  'B1.3 sp_track_citizen_etag matches valid E-Tag + complainant CNIC last 4 digits (plain & dashed)',
  CASE WHEN @n = 1 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('plain_match=', @n, ', dashed_match=', @n2)
);

-- B1.4 sp_track_citizen_etag succeeds with 6-digit receipt PIN (including anonymous complaint #13)
DELETE FROM @track;
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
SELECT @n = COUNT(*) FROM @track WHERE etag_code = 'LHR-GLB-2026-000001';
DELETE FROM @track;
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000013', '100013';
SELECT @n2 = COUNT(*) FROM @track WHERE etag_code = 'LHR-GLB-2026-000013' AND fir_no IS NULL;
INSERT @r VALUES (
  'B1.4 sp_track_citizen_etag matches valid 6-digit PIN (named and anonymous complaints)',
  CASE WHEN @n = 1 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('named_pin=', @n, ', anon_pin=', @n2)
);

-- B1.5 sp_track_citizen_etag returns 0 rows on invalid E-Tag OR wrong CNIC/PIN
DELETE FROM @track;
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '9999';
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-999999', '0011';
INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000013', '0011';
SELECT @n = COUNT(*) FROM @track;
INSERT @r VALUES (
  'B1.5 sp_track_citizen_etag returns 0 rows for wrong PIN/CNIC or nonexistent E-Tag (no enumeration)',
  CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('unexpected_rows=', @n)
);

-- B1.6 Duplicate E-Tag issuance blocked with 50403; unauthorized officer blocked with 50402
SET @err = 0;
BEGIN TRY
  EXEC dbo.sp_issue_complaint_etag @incident_id = 1, @issued_by = 19;
END TRY
BEGIN CATCH
  SET @err = ERROR_NUMBER();
END CATCH;
DECLARE @err2 INT = 0;
BEGIN TRY
  -- Officer 2 (Ayesha Khan, IO) does not hold incident.report / incident.review / register.daily
  EXEC dbo.sp_issue_complaint_etag @incident_id = 1, @issued_by = 2;
END TRY
BEGIN CATCH
  SET @err2 = ERROR_NUMBER();
END CATCH;
INSERT @r VALUES (
  'B1.6 sp_issue_complaint_etag blocks duplicate E-Tag (50403) and unauthorized officer (50402)',
  CASE WHEN @err = 50403 AND @err2 = 50402 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('dup_err=', @err, ', auth_err=', @err2)
);

-- B1.7 Front Desk incident filing -> sp_issue_complaint_etag issues unique E-Tag + 6-digit PIN & tracks live (rolled back cleanly)
DECLARE @new_inc INT = NULL, @new_etag VARCHAR(30) = NULL, @new_pin VARCHAR(6) = NULL, @hash_ok BIT = 0, @live_match INT = 0;
BEGIN TRANSACTION;
  DECLARE @fdo_id INT = (
    SELECT TOP 1 od.officer_id
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE d.short_code = 'FDO' AND od.is_current = 1 AND od.station_id = 1
  );
  EXEC dbo.sp_report_incident
    @category_id = 1, @area_id = 1, @address = 'Test B1 Liberty Chowk',
    @occurred_at = '2026-12-10T10:00:00', @reported_by = @fdo_id,
    @complainant_name = 'Bilal Tariq', @national_id = '35202-7788991-3',
    @incident_id = @new_inc OUTPUT;

  DECLARE @issue_out TABLE (etag_id INT, incident_id INT, etag_code VARCHAR(30), pin VARCHAR(6), issued_at DATETIME2(0));
  INSERT INTO @issue_out
  EXEC dbo.sp_issue_complaint_etag @incident_id = @new_inc, @issued_by = @fdo_id, @etag_code = @new_etag OUTPUT, @pin = @new_pin OUTPUT;

  IF EXISTS (
    SELECT 1 FROM dbo.complaint_etags
    WHERE incident_id = @new_inc
      AND etag_code = @new_etag
      AND pin_hash = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @new_pin), 2)
      AND pin_hash <> @new_pin
  ) SET @hash_ok = 1;

  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag @new_etag, @new_pin;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag @new_etag, '9913';
  SELECT @live_match = COUNT(*) FROM @track WHERE etag_code = @new_etag;
ROLLBACK TRANSACTION;

INSERT @r VALUES (
  'B1.7 sp_issue_complaint_etag generates E-Tag + hashed 6-digit PIN right after Front Desk filing and tracks via PIN & CNIC',
  CASE WHEN @new_etag LIKE 'LHR-GLB-%' AND LEN(@new_pin) = 6 AND @hash_ok = 1 AND @live_match = 2 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('etag=', ISNULL(@new_etag, 'NULL'), ', hash_ok=', @hash_ok, ', live_matches=', @live_match)
);

-- B1.8 DELETE on dbo.complaint_etags is blocked (error 50409)
SET @err = 0;
BEGIN TRY
  DELETE FROM dbo.complaint_etags WHERE incident_id = 1;
END TRY
BEGIN CATCH
  SET @err = ERROR_NUMBER();
END CATCH;
INSERT @r VALUES (
  'B1.8 DELETE on dbo.complaint_etags is blocked by trigger (error 50409 — append-only rule)',
  CASE WHEN @err = 50409 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('delete_err=', @err)
);

SELECT * FROM @r ORDER BY n;

IF EXISTS (SELECT 1 FROM @r WHERE result = 'FAIL')
  THROW 50400, 'One or more Member B Phase 13 SQL tests FAILED.', 1;
GO
