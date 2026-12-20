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

GO
-- ===== C2: warrants and proclaimed offenders (errors 50460-50469) =====
-- 50460 delete blocked | 50461 not allowed / case not found | 50462 PO needs court-issued Non-Bailable warrant
-- 50463 participant is not a suspect of the case | 50464 invalid input | 50465 active PO already exists
-- 50466 record not in a state that allows this change
CREATE OR ALTER FUNCTION dbo.fn_warrant_can_act (@officer_id INT, @case_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @ok BIT = 0;
  IF EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id AND duty_status = 'Active')
     AND dbo.fn_officer_can(@officer_id, 'warrant.record') = 1
     AND (dbo.fn_has_active_assignment(@officer_id, @case_id) = 1
          OR EXISTS (SELECT 1 FROM dbo.v_case_overview co
                     JOIN dbo.officers o ON o.officer_id = @officer_id AND o.station_id = co.station_id
                     WHERE co.case_id = @case_id))
    SET @ok = 1;
  RETURN @ok;
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_record_warrant
  @officer_id INT, @case_id INT, @participant_id INT, @court_id INT,
  @warrant_type VARCHAR(25), @issued_on DATE, @note VARCHAR(400) = NULL,
  @warrant_id INT OUTPUT
AS
BEGIN
  SET NOCOUNT ON; SET XACT_ABORT ON;
  BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.cases WHERE case_id = @case_id)
      THROW 50461, 'Case not found.', 1;
    IF dbo.fn_warrant_can_act(@officer_id, @case_id) = 0
      THROW 50461, 'Not allowed: only an Active officer with warrant.record who is assigned to the case or posted at its station can record a warrant.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.case_participants WHERE participant_id = @participant_id AND case_id = @case_id AND role_in_case = 'Suspect')
      THROW 50463, 'A warrant can only be recorded against a Suspect of this case.', 1;
    IF @court_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50464, 'A warrant is issued by a court: choose the issuing court.', 1;
    IF @warrant_type IS NULL OR @warrant_type NOT IN ('Bailable', 'Non-Bailable')
      THROW 50464, 'Warrant type must be Bailable or Non-Bailable.', 1;
    IF @issued_on IS NULL OR @issued_on > CAST(SYSDATETIME() AS DATE)
      THROW 50464, 'Warrant issue date is required and cannot be in the future.', 1;
    BEGIN TRAN;
      INSERT INTO dbo.arrest_warrants (case_id, participant_id, court_id, warrant_type, issued_on, recorded_by, note)
      VALUES (@case_id, @participant_id, @court_id, @warrant_type, @issued_on, @officer_id, @note);
      SET @warrant_id = SCOPE_IDENTITY();
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
      EXEC dbo.sp_write_audit @uid, 'WARRANT_RECORDED', 'arrest_warrants', @warrant_id;
    COMMIT;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
  END CATCH
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_update_warrant_status
  @officer_id INT, @warrant_id INT, @new_status VARCHAR(20), @note VARCHAR(400) = NULL
AS
BEGIN
  SET NOCOUNT ON; SET XACT_ABORT ON;
  BEGIN TRY
    DECLARE @case INT, @cur VARCHAR(20);
    SELECT @case = case_id, @cur = status FROM dbo.arrest_warrants WHERE warrant_id = @warrant_id;
    IF @case IS NULL THROW 50461, 'Warrant not found.', 1;
    IF dbo.fn_warrant_can_act(@officer_id, @case) = 0
      THROW 50461, 'Not allowed to update this warrant.', 1;
    IF @new_status IS NULL OR @new_status NOT IN ('Executed', 'Recalled', 'Expired')
      THROW 50464, 'New status must be Executed, Recalled or Expired (recorded from the court order or arrest).', 1;
    IF @cur <> 'Active'
      THROW 50466, 'Only an Active warrant can be changed.', 1;
    BEGIN TRAN;
      UPDATE dbo.arrest_warrants
         SET status = @new_status,
             executed_by = CASE WHEN @new_status = 'Executed' THEN @officer_id ELSE executed_by END,
             executed_at = CASE WHEN @new_status = 'Executed' THEN SYSDATETIME() ELSE executed_at END,
             note = COALESCE(NULLIF(@note, ''), note)
       WHERE warrant_id = @warrant_id;
      -- an executed warrant means the offender was arrested; a recalled/expired one cancels the PO status
      UPDATE dbo.proclaimed_offenders
         SET po_status = CASE WHEN @new_status = 'Executed' THEN 'Arrested' ELSE 'Cancelled' END
       WHERE warrant_id = @warrant_id AND po_status = 'Active PO';
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
      DECLARE @act VARCHAR(50) = CONCAT('WARRANT_', UPPER(@new_status));
      EXEC dbo.sp_write_audit @uid, @act, 'arrest_warrants', @warrant_id;
    COMMIT;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
  END CATCH
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_record_po_declaration
  @officer_id INT, @case_id INT, @participant_id INT, @proclamation_date DATE,
  @section_88_note VARCHAR(400) = NULL, @po_id INT OUTPUT
AS
BEGIN
  SET NOCOUNT ON; SET XACT_ABORT ON;
  BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.cases WHERE case_id = @case_id)
      THROW 50461, 'Case not found.', 1;
    IF dbo.fn_warrant_can_act(@officer_id, @case_id) = 0 OR dbo.fn_officer_can(@officer_id, 'po.record') = 0
      THROW 50461, 'Not allowed: recording a proclaimed offender needs po.record and a link to the case or its station.', 1;
    DECLARE @person INT = (SELECT person_id FROM dbo.case_participants
                           WHERE participant_id = @participant_id AND case_id = @case_id AND role_in_case = 'Suspect');
    IF @person IS NULL THROW 50463, 'Only a Suspect of this case can be recorded as a proclaimed offender.', 1;
    DECLARE @wid INT, @court INT, @issued DATE;
    SELECT TOP 1 @wid = warrant_id, @court = court_id, @issued = issued_on
      FROM dbo.arrest_warrants
     WHERE case_id = @case_id AND participant_id = @participant_id
       AND warrant_type = 'Non-Bailable' AND status = 'Active'
     ORDER BY issued_on DESC, warrant_id DESC;
    IF @wid IS NULL
      THROW 50462, 'A proclaimed offender can only be recorded after a court-issued Non-Bailable warrant exists for this case.', 1;
    IF @proclamation_date IS NULL OR @proclamation_date < @issued OR @proclamation_date > CAST(SYSDATETIME() AS DATE)
      THROW 50464, 'Proclamation date must be on/after the warrant date and not in the future.', 1;
    IF EXISTS (SELECT 1 FROM dbo.proclaimed_offenders WHERE person_id = @person AND case_id = @case_id AND po_status = 'Active PO')
      THROW 50465, 'This person is already an Active proclaimed offender in this case.', 1;
    BEGIN TRAN;
      INSERT INTO dbo.proclaimed_offenders (person_id, case_id, court_id, warrant_id, proclamation_date, section_88_note, recorded_by)
      VALUES (@person, @case_id, @court, @wid, @proclamation_date, @section_88_note, @officer_id);
      SET @po_id = SCOPE_IDENTITY();
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
      EXEC dbo.sp_write_audit @uid, 'PO_DECLARATION_RECORDED', 'proclaimed_offenders', @po_id;
    COMMIT;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
  END CATCH
END;
GO
CREATE OR ALTER PROCEDURE dbo.sp_update_po_status
  @officer_id INT, @po_id INT, @new_status VARCHAR(20)
AS
BEGIN
  SET NOCOUNT ON; SET XACT_ABORT ON;
  BEGIN TRY
    DECLARE @case INT, @cur VARCHAR(20), @wid INT;
    SELECT @case = case_id, @cur = po_status, @wid = warrant_id FROM dbo.proclaimed_offenders WHERE po_id = @po_id;
    IF @case IS NULL THROW 50461, 'Proclaimed offender record not found.', 1;
    IF dbo.fn_warrant_can_act(@officer_id, @case) = 0 OR dbo.fn_officer_can(@officer_id, 'po.record') = 0
      THROW 50461, 'Not allowed to update this record.', 1;
    IF @new_status IS NULL OR @new_status NOT IN ('Arrested', 'Surrendered', 'Cancelled')
      THROW 50464, 'New status must be Arrested, Surrendered or Cancelled (court cancellation is recorded, not decided, by police).', 1;
    IF @cur <> 'Active PO' THROW 50466, 'Only an Active PO record can be changed.', 1;
    BEGIN TRAN;
      UPDATE dbo.proclaimed_offenders SET po_status = @new_status WHERE po_id = @po_id;
      IF @new_status IN ('Arrested', 'Surrendered')
        UPDATE dbo.arrest_warrants SET status = 'Executed', executed_by = @officer_id, executed_at = SYSDATETIME()
         WHERE warrant_id = @wid AND status = 'Active';
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
      DECLARE @act VARCHAR(50) = CONCAT('PO_', UPPER(@new_status));
      EXEC dbo.sp_write_audit @uid, @act, 'proclaimed_offenders', @po_id;
    COMMIT;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
  END CATCH
END;
GO

GO
-- ===== C3: integrity check log (errors 50470-50479) =====
-- 50470 log is immutable | 50471 attachment not found / officer not Active | 50472 invalid hash value
CREATE OR ALTER PROCEDURE dbo.sp_log_integrity_check
  @officer_id INT, @attachment_id INT, @actual_sha256 VARCHAR(64) = NULL
AS
BEGIN
  SET NOCOUNT ON; SET XACT_ABORT ON;
  DECLARE @expected CHAR(64), @act CHAR(64), @status VARCHAR(20), @check_id INT;
  BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50471, 'Only an Active officer can run an integrity check.', 1;
    SELECT @expected = LOWER(sha256_hash) FROM dbo.media_attachments WHERE attachment_id = @attachment_id;
    IF @expected IS NULL THROW 50471, 'Attachment not found.', 1;
    SET @act = LOWER(NULLIF(LTRIM(RTRIM(@actual_sha256)), ''));
    IF @act IS NOT NULL AND (LEN(@act) <> 64 OR @act LIKE '%[^0-9a-f]%')
      THROW 50472, 'Computed SHA-256 value is not valid.', 1;
    SET @status = CASE WHEN @act IS NULL THEN 'File Missing' WHEN @act = @expected THEN 'Verified' ELSE 'Tampered' END;
    BEGIN TRAN;
      INSERT INTO dbo.attachment_integrity_logs (attachment_id, checked_by, expected_sha256, actual_sha256, status)
      VALUES (@attachment_id, @officer_id, @expected, @act, @status);
      SET @check_id = SCOPE_IDENTITY();
      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @officer_id AND is_active = 1);
      DECLARE @action VARCHAR(50) = CONCAT('INTEGRITY_', UPPER(REPLACE(@status, ' ', '_')));
      EXEC dbo.sp_write_audit @uid, @action, 'media_attachments', @attachment_id;
    COMMIT;
    SELECT l.check_id, l.attachment_id, l.status, l.expected_sha256, l.actual_sha256, l.checked_at
    FROM dbo.attachment_integrity_logs l WHERE l.check_id = @check_id;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
  END CATCH
END;
GO