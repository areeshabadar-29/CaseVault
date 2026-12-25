-- sp_add_evidence: only an officer with an active assignment on the case may collect evidence.
-- The collector becomes the first holder. Returns the new evidence_id in an OUT parameter.
CREATE OR ALTER PROCEDURE dbo.sp_add_evidence
  @case_id      INT,
  @collected_by INT,
  @location_id  INT,            -- NULL when the scene is unknown
  @description  VARCHAR(500),
  @evidence_id  INT OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @evidence_id = NULL;

  BEGIN TRY
    IF @description IS NULL OR LEN(LTRIM(RTRIM(@description))) = 0
      THROW 50301, 'Evidence needs a description.', 1;
    IF NOT EXISTS (SELECT 1 FROM cases WHERE case_id = @case_id)
      THROW 50302, 'Case not found.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @collected_by AND duty_status = 'Active')
      THROW 50303, 'The collecting officer must exist and be Active.', 1;
    IF dbo.fn_has_active_assignment(@collected_by, @case_id) = 0
      THROW 50304, 'Only an officer with an active assignment on the case may collect evidence.', 1;
    IF @location_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM locations WHERE location_id = @location_id)
      THROW 50305, 'Location not found.', 1;

    BEGIN TRANSACTION;

    INSERT INTO evidence (case_id, collected_by, collected_location_id, current_holder_id,
                          description, collected_at, disposition_status)
    VALUES (@case_id, @collected_by, @location_id, @collected_by,
            @description, SYSDATETIME(), 'In Custody');
    SET @evidence_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @collected_by AND is_active = 1);
    EXEC dbo.sp_write_audit @user_id, 'EVIDENCE_ADDED', 'evidence', @evidence_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @evidence_id = NULL;
    THROW;
  END CATCH
END;
GO

-- sp_transfer_evidence: one handover in one transaction (custody rules 3 and 4).
--   * the sender must be the current holder, so the chain is never broken
--   * the receiver must be Active
--   * if the holder is not Active (for example on leave) an SHO or senior command officer must authorize it
-- The evidence_transfers triggers re-check the rules and update current_holder_id.
-- A's trigger trg_evidence_transfers_audit writes the audit row for the transfer itself;
-- this procedure sets SESSION_CONTEXT so that row carries the right user, and it adds a
-- TRANSFER_AUTHORIZED audit row when an SHO or senior command officer authorized the handover.
CREATE OR ALTER PROCEDURE dbo.sp_transfer_evidence
  @evidence_id     INT,
  @from_officer_id INT,
  @to_officer_id   INT,
  @authorized_by   INT,           -- NULL for a normal handover
  @reason          VARCHAR(255),
  @transfer_id     INT OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @transfer_id = NULL;

  DECLARE @prev_context SQL_VARIANT = SESSION_CONTEXT(N'user_id');

  BEGIN TRY
    IF @reason IS NULL OR LEN(LTRIM(RTRIM(@reason))) = 0
      THROW 50311, 'A transfer needs a reason.', 1;
    IF @from_officer_id = @to_officer_id
      THROW 50312, 'An officer cannot transfer evidence to themselves.', 1;

    BEGIN TRANSACTION;

    -- lock the evidence row so two handovers of the same item cannot interleave
    DECLARE @holder INT, @status VARCHAR(20);
    SELECT @holder = current_holder_id, @status = disposition_status
    FROM evidence WITH (UPDLOCK, HOLDLOCK)
    WHERE evidence_id = @evidence_id;

    IF @holder IS NULL
      THROW 50313, 'Evidence not found.', 1;
    IF @status IN ('Returned','Sent to Court','Destroyed')
      THROW 50314, 'This evidence already has a final disposition and can no longer be transferred.', 1;
    IF @holder <> @from_officer_id
      THROW 50315, 'The sender is not the current holder of this evidence.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @to_officer_id AND duty_status = 'Active')
      THROW 50316, 'The receiving officer must exist and be Active.', 1;
    IF @authorized_by IS NOT NULL AND dbo.fn_is_sho_or_above(@authorized_by) = 0
      THROW 50317, 'authorized_by must be an Active SHO, SDPO, or senior command officer.', 1;
    IF @authorized_by IS NULL
       AND EXISTS (SELECT 1 FROM officers WHERE officer_id = @holder AND duty_status <> 'Active')
      THROW 50318, 'The holder is not Active (for example on leave): an SHO or senior command officer must authorize this transfer.', 1;

    DECLARE @acting_user INT = COALESCE(
      (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @authorized_by   AND is_active = 1),
      (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @from_officer_id AND is_active = 1));
    EXEC sys.sp_set_session_context @key = N'user_id', @value = @acting_user;

    INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, transferred_at, reason)
    VALUES (@evidence_id, @from_officer_id, @to_officer_id, @authorized_by, SYSDATETIME(), @reason);

    -- the insert is done by the INSTEAD OF trigger, so SCOPE_IDENTITY() is empty here
    SELECT @transfer_id = MAX(transfer_id) FROM evidence_transfers WHERE evidence_id = @evidence_id;

    IF @authorized_by IS NOT NULL
      EXEC dbo.sp_write_audit @acting_user, 'TRANSFER_AUTHORIZED', 'evidence_transfers', @transfer_id;

    COMMIT TRANSACTION;
    EXEC sys.sp_set_session_context @key = N'user_id', @value = @prev_context;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    EXEC sys.sp_set_session_context @key = N'user_id', @value = @prev_context;
    SET @transfer_id = NULL;
    THROW;
  END CATCH
END;
GO

-- sp_record_statement: only an officer with an active assignment on the participant's case
-- may record a CrPC s.161 statement or log/attach a certified Magistrate-recorded CrPC s.164 confession.
-- Statements are never edited; a correction is a new row (U47).
CREATE OR ALTER PROCEDURE dbo.sp_record_statement
  @participant_id       INT,
  @officer_id           INT,
  @statement_text       NVARCHAR(MAX),
  @statement_id         INT = NULL OUTPUT,
  @statement_type       VARCHAR(25)  = 'Witness-161',
  @court_id             INT          = NULL,
  @magistrate_name      VARCHAR(100) = NULL,
  @magistrate_order_ref VARCHAR(80)  = NULL
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @statement_id = NULL;

  BEGIN TRY
    IF @statement_text IS NULL OR LEN(LTRIM(RTRIM(@statement_text))) = 0
      THROW 50321, 'A statement cannot be empty.', 1;

    SET @statement_type = ISNULL(NULLIF(LTRIM(RTRIM(@statement_type)), ''), 'Witness-161');
    IF @statement_type NOT IN ('Witness-161', 'Suspect-161', 'Complainant-161', 'Confession-164')
      THROW 50510, 'Statement type must be Witness-161, Suspect-161, Complainant-161, or Confession-164.', 1;

    DECLARE @clean_mag VARCHAR(100) = NULLIF(LTRIM(RTRIM(@magistrate_name)), '');
    DECLARE @clean_ref VARCHAR(80)  = NULLIF(LTRIM(RTRIM(@magistrate_order_ref)), '');
    IF @court_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.courts WHERE court_id = @court_id)
      THROW 50330, 'The court does not exist.', 1;
    IF @statement_type = 'Confession-164' AND @court_id IS NULL AND @clean_mag IS NULL
      THROW 50511, 'A CrPC s.164 confession is recorded solely by a Judicial Magistrate; specify the Magistrate or Court whose certified record is being logged.', 1;

    DECLARE @case_id INT = (SELECT case_id FROM case_participants WHERE participant_id = @participant_id);
    IF @case_id IS NULL
      THROW 50322, 'Participant not found.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50323, 'The logging officer must exist and be Active.', 1;
    IF dbo.fn_has_active_assignment(@officer_id, @case_id) = 0
      THROW 50324, 'Only an officer assigned to the case may record a s.161 statement or attach a certified s.164 judicial statement.', 1;

    DECLARE @sec_ref VARCHAR(20) = CASE WHEN @statement_type = 'Confession-164' THEN 'CrPC s.164' ELSE 'CrPC s.161' END;
    DECLARE @rec_auth VARCHAR(40) = CASE WHEN @statement_type = 'Confession-164' THEN 'Judicial Magistrate (CrPC s.164)' ELSE 'Police IO (CrPC s.161)' END;

    BEGIN TRANSACTION;

    INSERT INTO statements
      (participant_id, recorded_by, logged_by_officer_id, recorded_by_authority, statement_text, recorded_at,
       section_ref, statement_type, court_id, magistrate_name, magistrate_order_ref)
    VALUES
      (@participant_id, @officer_id, @officer_id, @rec_auth, @statement_text, SYSDATETIME(),
       @sec_ref, @statement_type, @court_id, @clean_mag, @clean_ref);
    SET @statement_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @officer_id AND is_active = 1);
    EXEC dbo.sp_write_audit @user_id, 'STATEMENT_RECORDED', 'statements', @statement_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @statement_id = NULL;
    THROW;
  END CATCH
END;
GO

-- sp_set_evidence_disposition: moves an item through its life (In Custody, In Lab, then a
-- final Sent to Court, Returned or Destroyed). Needed so a case can be closed (U27, S10).
-- The current holder or an SHO/command officer may change it; Destroyed needs an SHO/command officer.
CREATE OR ALTER PROCEDURE dbo.sp_set_evidence_disposition
  @evidence_id INT,
  @new_status  VARCHAR(20),
  @officer_id  INT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    IF @new_status NOT IN ('In Custody','In Lab','Sent to Court','Returned','Destroyed')
      THROW 50331, 'Unknown disposition status.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @officer_id AND duty_status = 'Active')
      THROW 50332, 'The officer must exist and be Active.', 1;

    BEGIN TRANSACTION;

    DECLARE @holder INT, @old_status VARCHAR(20);
    SELECT @holder = current_holder_id, @old_status = disposition_status
    FROM evidence WITH (UPDLOCK, HOLDLOCK)
    WHERE evidence_id = @evidence_id;

    IF @holder IS NULL
      THROW 50333, 'Evidence not found.', 1;
    IF @old_status IN ('Returned','Sent to Court','Destroyed')
      THROW 50334, 'A final disposition cannot be changed.', 1;
    IF @new_status = @old_status
      THROW 50335, 'The evidence already has this status.', 1;
    IF @officer_id <> @holder AND dbo.fn_is_sho_or_above(@officer_id) = 0
      THROW 50336, 'Only the current holder or an SHO/command officer may change the disposition.', 1;
    IF @new_status = 'Destroyed' AND dbo.fn_is_sho_or_above(@officer_id) = 0
      THROW 50337, 'Only an SHO or senior command officer may mark evidence as Destroyed.', 1;

    UPDATE evidence SET disposition_status = @new_status WHERE evidence_id = @evidence_id;

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM user_accounts WHERE officer_id = @officer_id AND is_active = 1);
    EXEC dbo.sp_write_audit @user_id, 'EVIDENCE_DISPOSITION', 'evidence', @evidence_id;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- sp_move_held_evidence: moves every open evidence item (In Custody or In Lab) held by one officer
-- to another officer, with an SHO or senior command officer's authorization. Used when an investigator goes on leave (S7).
-- It loops over the items with a cursor and calls sp_transfer_evidence for each, so every handover is
-- validated, written to the chain and audited exactly like a single transfer. All or nothing.
-- Error numbers 50361-50363 belong to Member C.
CREATE OR ALTER PROCEDURE dbo.sp_move_held_evidence
  @from_officer_id INT,
  @to_officer_id   INT,
  @authorized_by   INT,                    -- must be an Active SHO or senior command officer
  @reason          VARCHAR(255),
  @moved_count     INT OUTPUT              -- how many items were moved
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @moved_count = 0;

  BEGIN TRY
    IF @from_officer_id = @to_officer_id
      THROW 50361, 'The two officers must be different.', 1;
    IF @authorized_by IS NULL OR dbo.fn_is_sho_or_above(@authorized_by) = 0
      THROW 50362, 'Only an Active SHO or senior command officer can authorize moving held evidence.', 1;
    IF NOT EXISTS (SELECT 1 FROM officers WHERE officer_id = @to_officer_id AND duty_status = 'Active')
      THROW 50363, 'The receiving officer must exist and be Active.', 1;

    BEGIN TRANSACTION;

    DECLARE @evidence_id INT, @transfer_id INT;

    -- STATIC: the list is fixed before the loop starts, so the transfers below cannot change it
    DECLARE ev_cur CURSOR LOCAL STATIC FORWARD_ONLY READ_ONLY FOR
      SELECT evidence_id
      FROM evidence
      WHERE current_holder_id = @from_officer_id
        AND disposition_status IN ('In Custody', 'In Lab')
      ORDER BY evidence_id;

    OPEN ev_cur;
    FETCH NEXT FROM ev_cur INTO @evidence_id;
    WHILE @@FETCH_STATUS = 0
    BEGIN
      EXEC dbo.sp_transfer_evidence @evidence_id, @from_officer_id, @to_officer_id,
                                    @authorized_by, @reason, @transfer_id OUTPUT;
      SET @moved_count += 1;
      FETCH NEXT FROM ev_cur INTO @evidence_id;
    END
    CLOSE ev_cur;
    DEALLOCATE ev_cur;

    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @moved_count = 0;
    THROW;
  END CATCH
END;
GO