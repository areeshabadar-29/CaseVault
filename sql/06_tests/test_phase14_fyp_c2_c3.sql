-- test_phase14_fyp_c2_c3.sql : C2 (warrants / PO) tests. Run: sqlcmd -S .\SQLEXPRESS -d casevault -E -C -b -I -i <this file>
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), expected VARCHAR(12), actual VARCHAR(12), result VARCHAR(4));
DECLARE @sho INT = (SELECT officer_id FROM dbo.user_accounts WHERE username = 'tariq.mahmood');
DECLARE @fdo INT = (SELECT officer_id FROM dbo.user_accounts WHERE username = 'fdo.gulberg');
DECLARE @court INT = (SELECT TOP 1 court_id FROM dbo.courts ORDER BY court_id);
DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @c1 INT, @p1 INT, @c2 INT, @p2 INT, @w INT, @po INT, @e INT;

-- two suspects at the SHO's station with no Active Non-Bailable warrant yet
SELECT TOP 1 @c1 = cp.case_id, @p1 = cp.participant_id
FROM dbo.case_participants cp JOIN dbo.v_case_overview co ON co.case_id = cp.case_id
JOIN dbo.officers o ON o.officer_id = @sho AND o.station_id = co.station_id
WHERE cp.role_in_case = 'Suspect'
  AND NOT EXISTS (SELECT 1 FROM dbo.arrest_warrants w WHERE w.participant_id = cp.participant_id AND w.warrant_type = 'Non-Bailable' AND w.status = 'Active')
ORDER BY cp.participant_id;
SELECT TOP 1 @c2 = cp.case_id, @p2 = cp.participant_id
FROM dbo.case_participants cp JOIN dbo.v_case_overview co ON co.case_id = cp.case_id
JOIN dbo.officers o ON o.officer_id = @sho AND o.station_id = co.station_id
WHERE cp.role_in_case = 'Suspect' AND cp.participant_id <> @p1
  AND NOT EXISTS (SELECT 1 FROM dbo.arrest_warrants w WHERE w.participant_id = cp.participant_id AND w.warrant_type = 'Non-Bailable' AND w.status = 'Active')
ORDER BY cp.participant_id DESC;
INSERT @r (test_name, expected, actual, result)
VALUES ('setup: two free suspects at SHO station found', '1', CASE WHEN @p1 IS NOT NULL AND @p2 IS NOT NULL THEN '1' ELSE '0' END, '');

-- T1 unauthorised officer
SET @e = 0; BEGIN TRY EXEC dbo.sp_record_warrant @fdo, @c1, @p1, @court, 'Bailable', @today, NULL, @w OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T1 front-desk officer cannot record a warrant', '50461', CAST(@e AS VARCHAR(12)), '');
-- T2 SHO records Bailable warrant
SET @e = 0; BEGIN TRY EXEC dbo.sp_record_warrant @sho, @c1, @p1, @court, 'Bailable', @today, 'test', @w OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T2 SHO records Bailable warrant', '0', CAST(@e AS VARCHAR(12)), '');
-- T3 PO with only a Bailable warrant
SET @e = 0; BEGIN TRY EXEC dbo.sp_record_po_declaration @sho, @c1, @p1, @today, 'test', @po OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T3 PO refused without Non-Bailable warrant', '50462', CAST(@e AS VARCHAR(12)), '');
-- T4 Non-Bailable warrant then PO
SET @e = 0; BEGIN TRY EXEC dbo.sp_record_warrant @sho, @c2, @p2, @court, 'Non-Bailable', @today, 'test', @w OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T4a SHO records Non-Bailable warrant', '0', CAST(@e AS VARCHAR(12)), '');
SET @e = 0; BEGIN TRY EXEC dbo.sp_record_po_declaration @sho, @c2, @p2, @today, 'test', @po OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T4b PO recorded after Non-Bailable warrant', '0', CAST(@e AS VARCHAR(12)), '');
-- T5 duplicate active PO
SET @e = 0; BEGIN TRY EXEC dbo.sp_record_po_declaration @sho, @c2, @p2, @today, 'test', @po OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T5 duplicate active PO refused', '50465', CAST(@e AS VARCHAR(12)), '');
-- T6/T7 delete blocked
SET @e = 0; BEGIN TRY DELETE FROM dbo.arrest_warrants WHERE warrant_id = @w; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T6 DELETE warrant blocked', '50460', CAST(@e AS VARCHAR(12)), '');
SET @e = 0; BEGIN TRY DELETE FROM dbo.proclaimed_offenders WHERE po_id = @po; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T7 DELETE PO blocked', '50460', CAST(@e AS VARCHAR(12)), '');
-- T8 recall the test warrant: PO becomes Cancelled (keeps demo data clean)
SET @e = 0; BEGIN TRY EXEC dbo.sp_update_warrant_status @sho, @w, 'Recalled', 'test cleanup'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
INSERT @r (test_name, expected, actual, result) VALUES ('T8 recall warrant', '0', CAST(@e AS VARCHAR(12)), '');
INSERT @r (test_name, expected, actual, result)
VALUES ('T8b PO cancelled by recall', 'Cancelled', ISNULL((SELECT po_status FROM dbo.proclaimed_offenders WHERE po_id = @po), '?'), '');
-- T9 seed: at least 4 Active POs
INSERT @r (test_name, expected, actual, result)
VALUES ('T9 watch-list has >= 4 Active POs', '1', CASE WHEN (SELECT COUNT(*) FROM dbo.v_watchlist WHERE po_status = 'Active PO') >= 4 THEN '1' ELSE '0' END, '');

-- ===== C3: integrity log =====
DECLARE @att INT = (SELECT TOP 1 attachment_id FROM dbo.media_attachments ORDER BY attachment_id);
IF @att IS NULL
BEGIN
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, sha256_hash, caption, uploaded_by)
  SELECT TOP 1 e.case_id, e.evidence_id, 'Document', 'test-integrity.txt',
         'TEST-' + CAST(NEWID() AS VARCHAR(36)) + '.txt', 'text/plain', 1,
         '1111111111111111111111111111111111111111111111111111111111111111', 'C3 test row', @sho
  FROM dbo.evidence e ORDER BY e.evidence_id;
  SET @att = SCOPE_IDENTITY();
END
IF @att IS NULL
  INSERT @r (test_name, expected, actual, result) VALUES ('C3 needs 1 uploaded attachment (upload one in the UI first)', '1', '0', '');
ELSE
BEGIN
  DECLARE @good VARCHAR(64) = (SELECT sha256_hash FROM dbo.media_attachments WHERE attachment_id = @att);
  DECLARE @st TABLE (check_id INT, attachment_id INT, status VARCHAR(20), expected_sha256 CHAR(64), actual_sha256 CHAR(64), checked_at DATETIME2(0));
  DELETE FROM @st; INSERT @st EXEC dbo.sp_log_integrity_check @sho, @att, @good;
  INSERT @r (test_name, expected, actual, result) VALUES ('T10 matching hash is Verified', 'Verified', ISNULL((SELECT TOP 1 status FROM @st), '?'), '');
  DELETE FROM @st; INSERT @st EXEC dbo.sp_log_integrity_check @sho, @att, '0000000000000000000000000000000000000000000000000000000000000000';
  INSERT @r (test_name, expected, actual, result) VALUES ('T11 different hash is Tampered', 'Tampered', ISNULL((SELECT TOP 1 status FROM @st), '?'), '');
  DELETE FROM @st; INSERT @st EXEC dbo.sp_log_integrity_check @sho, @att, NULL;
  INSERT @r (test_name, expected, actual, result) VALUES ('T12 missing file is File Missing', 'File Missing', ISNULL((SELECT TOP 1 status FROM @st), '?'), '');
  SET @e = 0; BEGIN TRY UPDATE dbo.attachment_integrity_logs SET status = 'Verified'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
  INSERT @r (test_name, expected, actual, result) VALUES ('T13 integrity log cannot be updated', '50470', CAST(@e AS VARCHAR(12)), '');
  SET @e = 0; BEGIN TRY DELETE FROM dbo.attachment_integrity_logs; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
  INSERT @r (test_name, expected, actual, result) VALUES ('T14 integrity log cannot be deleted', '50470', CAST(@e AS VARCHAR(12)), '');
END

UPDATE @r SET result = CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END;
SELECT n, test_name, expected, actual, result FROM @r ORDER BY n;
IF EXISTS (SELECT 1 FROM @r WHERE result = 'FAIL') THROW 50499, 'Some Member C (C2/C3) tests failed.', 1;