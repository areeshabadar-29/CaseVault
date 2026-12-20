-- test_phase14_fyp_c.sql  (Member C)
-- Expected: every row in the final grid says PASS.
-- Run on a freshly built database. It adds a few test rows (seal numbers start with TEST-).
SET NOCOUNT ON;
DECLARE @r TABLE (id INT IDENTITY, test VARCHAR(80), expected VARCHAR(20), got VARCHAR(20));
DECLARE @cust INT = (SELECT officer_id FROM dbo.user_accounts WHERE username = 'bilal.ahmed');
DECLARE @fdo  INT = (SELECT officer_id FROM dbo.user_accounts WHERE username = 'fdo.gulberg');
DECLARE @case INT = (SELECT TOP 1 case_id FROM dbo.cases ORDER BY case_id);
DECLARE @ev INT, @closed_ev INT, @req INT, @err INT, @st VARCHAR(30);
DECLARE @seal VARCHAR(60) = 'TEST-' + CAST(NEWID() AS VARCHAR(36));

INSERT INTO dbo.evidence (case_id, collected_by, current_holder_id, description, collected_at, disposition_status)
VALUES (@case, @cust, @cust, 'Test parcel for PFSA', SYSDATETIME(), 'In Custody');
SET @ev = SCOPE_IDENTITY();
SELECT TOP 1 @closed_ev = evidence_id FROM dbo.evidence WHERE disposition_status IN ('Returned','Destroyed','Sent to Court');

-- 1 create works
SET @err = 0;
BEGIN TRY EXEC dbo.sp_create_pfsa_request @ev, 'DNA', @seal, @cust, @req OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
SELECT @st = status FROM dbo.pfsa_lab_requests WHERE pfsa_request_id = @req;
INSERT @r VALUES ('1 create request', 'Dispatched', ISNULL(@st, 'ERR ' + CAST(@err AS VARCHAR(10))));

-- 2 duplicate seal number
SET @err = 0; DECLARE @tmp INT;
BEGIN TRY EXEC dbo.sp_create_pfsa_request @ev, 'DNA', @seal, @cust, @tmp OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('2 duplicate seal number', '50452', CAST(@err AS VARCHAR(20)));

-- 3 evidence not In Custody
SET @err = 0;
BEGIN TRY EXEC dbo.sp_create_pfsa_request @closed_ev, 'DNA', 'TEST-X1', @cust, @tmp OUTPUT; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('3 evidence not In Custody', '50451', CAST(@err AS VARCHAR(20)));

-- 4 officer without authority
SET @err = 0;
BEGIN TRY EXEC dbo.sp_update_pfsa_status @req, 'Received at PFSA', @fdo; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('4 officer without authority', '50450', CAST(@err AS VARCHAR(20)));

-- 5 status moves forward
EXEC dbo.sp_update_pfsa_status @req, 'Under Analysis', @cust;
SELECT @st = status FROM dbo.pfsa_lab_requests WHERE pfsa_request_id = @req;
INSERT @r VALUES ('5 forward status move', 'Under Analysis', @st);

-- 6 status cannot go backwards
SET @err = 0;
BEGIN TRY EXEC dbo.sp_update_pfsa_status @req, 'Received at PFSA', @cust; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('6 backwards status move', '50457', CAST(@err AS VARCHAR(20)));

-- 7 Report Received needs report number and summary
SET @err = 0;
BEGIN TRY EXEC dbo.sp_update_pfsa_status @req, 'Report Received', @cust; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('7 mark received without report', '50453', CAST(@err AS VARCHAR(20)));

SET @err = 0;
BEGIN TRY EXEC dbo.sp_record_pfsa_report @req, 'TEST-REP-' , '', @cust; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('8 blank result summary', '50453', CAST(@err AS VARCHAR(20)));

-- 9 record the report
DECLARE @repno VARCHAR(60) = 'TEST-REP-' + CAST(NEWID() AS VARCHAR(36));
EXEC dbo.sp_record_pfsa_report @req, @repno, 'No foreign DNA found on the item.', @cust;
SELECT @st = status FROM dbo.pfsa_lab_requests WHERE pfsa_request_id = @req;
INSERT @r VALUES ('9 record report', 'Report Received', @st);

-- 10 report cannot be overwritten
SET @err = 0;
BEGIN TRY EXEC dbo.sp_record_pfsa_report @req, 'TEST-REP-OTHER', 'Changed text', @cust; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('10 overwrite blocked', '50454', CAST(@err AS VARCHAR(20)));

-- 11 delete is blocked
SET @err = 0;
BEGIN TRY DELETE FROM dbo.pfsa_lab_requests WHERE pfsa_request_id = @req; END TRY
BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES ('11 delete blocked', '50455', CAST(@err AS VARCHAR(20)));

-- 12 seed rows
INSERT @r VALUES ('12 eight seeded requests at least', 'PASS',
  CASE WHEN (SELECT COUNT(*) FROM dbo.pfsa_lab_requests WHERE parcel_seal_no LIKE 'LHR-PFSA-2026-%') >= 8 THEN 'PASS' ELSE 'FAIL' END);

SELECT id, test, expected, got, CASE WHEN expected = got THEN 'PASS' ELSE 'FAIL' END AS result FROM @r ORDER BY id;
GO