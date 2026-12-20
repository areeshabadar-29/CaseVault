-- procedures_fyp_c.sql  (Member C, FYP phase). Error codes 50450 - 50499.
-- Task C1 (PFSA): 50450 not allowed, 50451 evidence not In Custody, 50452 seal number,
--   50453 report number/summary missing, 50454 report already final, 50455 delete blocked,
--   50456 not found, 50457 bad status move, 50458 unknown lab division, 50459 report number reused.

-- Who may act on PFSA requests: an Active Evidence Custodian, or an Active officer assigned to the case.
CREATE OR ALTER FUNCTION dbo.fn_pfsa_can_act (@officer_id INT, @case_id INT)
RETURNS BIT
AS
BEGIN
  IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id AND duty_status = 'Active') RETURN 0;
  IF dbo.fn_officer_can(@officer_id, 'evidence.custody') = 1 RETURN 1;
  IF dbo.fn_has_active_assignment(@officer_id, @case_id) = 1 RETURN 1;
  RETURN 0;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_create_pfsa_request
  @evidence_id     INT,
  @lab_division    VARCHAR(40),
  @parcel_seal_no  VARCHAR(60),
  @dispatched_by   INT,
  @pfsa_request_id INT OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @pfsa_request_id = NULL;

  BEGIN TRY
    DECLARE @case_id INT, @disp VARCHAR(20), @msg NVARCHAR(200);
    DECLARE @seal VARCHAR(60) = LTRIM(RTRIM(@parcel_seal_no));

    SELECT @case_id = case_id, @disp = disposition_status FROM dbo.evidence WHERE evidence_id = @evidence_id;
    IF @case_id IS NULL
      THROW 50456, 'Evidence item not found.', 1;
    IF dbo.fn_pfsa_can_act(@dispatched_by, @case_id) = 0
      THROW 50450, 'Only an Active Evidence Custodian or the investigating officer assigned to this case may send exhibits to PFSA.', 1;
    IF @disp <> 'In Custody'
    BEGIN
      SET @msg = CONCAT('Only evidence that is In Custody can be sent to PFSA. This item is ', @disp, '.');
      THROW 50451, @msg, 1;
    END
    IF @lab_division IS NULL OR @lab_division NOT IN
       ('DNA','Firearms & Toolmarks','Narcotics','Digital Forensics','Latent Fingerprints','Toxicology')
      THROW 50458, 'Choose a valid PFSA lab division.', 1;
    IF @seal IS NULL OR @seal = ''
      THROW 50452, 'A parcel seal number is required.', 1;
    IF EXISTS (SELECT 1 FROM dbo.pfsa_lab_requests WHERE parcel_seal_no = @seal)
      THROW 50452, 'This parcel seal number is already used. Seal numbers must be unique.', 1;

    BEGIN TRANSACTION;

    INSERT INTO dbo.pfsa_lab_requests (evidence_id, case_id, lab_division, parcel_seal_no, dispatched_by, dispatched_at, status)
    VALUES (@evidence_id, @case_id, @lab_division, @seal, @dispatched_by, SYSDATETIME(), 'Dispatched');
    SET @pfsa_request_id = SCOPE_IDENTITY();

    DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @dispatched_by AND is_active = 1);
    EXEC dbo.sp_write_audit @uid, 'PFSA_REQUEST_CREATED', 'pfsa_lab_requests', @pfsa_request_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @pfsa_request_id = NULL;
    THROW;
  END CATCH
END;
GO

-- Moves a request forward: Dispatched -> Received at PFSA -> Under Analysis. Never backwards.
-- "Report Received" is only possible through sp_record_pfsa_report (it needs a report number and summary).
CREATE OR ALTER PROCEDURE dbo.sp_update_pfsa_status
  @pfsa_request_id INT,
  @new_status      VARCHAR(30),
  @officer_id      INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    DECLARE @case_id INT, @old VARCHAR(30);
    SELECT @case_id = case_id, @old = status FROM dbo.pfsa_lab_requests WHERE pfsa_request_id = @pfsa_request_id;
    IF @case_id IS NULL
      THROW 50456, 'PFSA request not found.', 1;
    IF dbo.fn_pfsa_can_act(@officer_id, @case_id) = 0
      THROW 50450, 'Only an Active Evidence Custodian or the investigating officer assigned to this case may update a PFSA request.', 1;
    IF @old = 'Report Received'
      THROW 50454, 'The PFSA report is already final. The status cannot change any more.', 1;
    IF @new_status = 'Report Received'
      THROW 50453, 'A request can only be marked Report Received together with the PFSA report number and the result summary.', 1;
    IF @new_status IS NULL OR @new_status NOT IN ('Dispatched','Received at PFSA','Under Analysis')
      THROW 50457, 'Unknown status.', 1;

    DECLARE @old_rank INT = CASE @old WHEN 'Dispatched' THEN 1 WHEN 'Received at PFSA' THEN 2 WHEN 'Under Analysis' THEN 3 END;
    DECLARE @new_rank INT = CASE @new_status WHEN 'Dispatched' THEN 1 WHEN 'Received at PFSA' THEN 2 WHEN 'Under Analysis' THEN 3 END;
    IF @new_rank <= @old_rank
      THROW 50457, 'The status can only move forward: Dispatched, Received at PFSA, Under Analysis.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.pfsa_lab_requests SET status = @new_status WHERE pfsa_request_id = @pfsa_request_id;
    DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
    EXEC dbo.sp_write_audit @uid, 'PFSA_STATUS_UPDATED', 'pfsa_lab_requests', @pfsa_request_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_record_pfsa_report
  @pfsa_request_id INT,
  @pfsa_report_no  VARCHAR(60),
  @result_summary  VARCHAR(1000),
  @officer_id      INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    DECLARE @case_id INT, @old VARCHAR(30);
    DECLARE @no VARCHAR(60) = LTRIM(RTRIM(@pfsa_report_no));
    DECLARE @sum VARCHAR(1000) = LTRIM(RTRIM(@result_summary));

    SELECT @case_id = case_id, @old = status FROM dbo.pfsa_lab_requests WHERE pfsa_request_id = @pfsa_request_id;
    IF @case_id IS NULL
      THROW 50456, 'PFSA request not found.', 1;
    IF dbo.fn_pfsa_can_act(@officer_id, @case_id) = 0
      THROW 50450, 'Only an Active Evidence Custodian or the investigating officer assigned to this case may record a PFSA report.', 1;
    IF @old = 'Report Received'
      THROW 50454, 'A PFSA report is already recorded for this request. It cannot be overwritten.', 1;
    IF @no IS NULL OR @no = '' OR @sum IS NULL OR @sum = ''
      THROW 50453, 'The PFSA report number and the result summary are both required.', 1;
    IF EXISTS (SELECT 1 FROM dbo.pfsa_lab_requests WHERE pfsa_report_no = @no)
      THROW 50459, 'This PFSA report number is already recorded on another request.', 1;

    BEGIN TRANSACTION;
    UPDATE dbo.pfsa_lab_requests
       SET status = 'Report Received', pfsa_report_no = @no, result_summary = @sum,
           report_received_at = SYSDATETIME(), recorded_by = @officer_id
     WHERE pfsa_request_id = @pfsa_request_id;
    DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
    EXEC dbo.sp_write_audit @uid, 'PFSA_REPORT_RECORDED', 'pfsa_lab_requests', @pfsa_request_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO