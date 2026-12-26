-- triggers_pakistan_compliance.sql (Final Pakistan Police & Criminal Justice Compliance Triggers)
-- Database-level enforcement of:
--   1. Immutable & append-only prosecution_reviews, prosecution_reassignments & judicial_dispositions
--   2. Append-only transfer_standing_boards (no DELETE)
--   3. Strict CrPC s.161 vs s.164 statement authority attribution
--   4. Separation of whole-case status from individual suspect bail & judicial trial verdicts
--   5. Detailed JSON before/after audit trails with SESSION_CONTEXT post_code & user_id attribution
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Prosecution reviews: append-only (no DELETE) + immutability once Returned for Correction or Filed in Court
CREATE OR ALTER TRIGGER dbo.trg_prosecution_reviews_no_delete
ON dbo.prosecution_reviews
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50609, 'Deletion denied: Public Prosecutor scrutiny records are permanent statutory records under PCPSA 2006 and cannot be deleted.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_prosecution_reviews_rules
ON dbo.prosecution_reviews
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  -- Finalized prosecution scrutiny outcomes ('Returned for Correction' or 'Filed in Court') are immutable
  IF EXISTS (SELECT 1 FROM deleted d WHERE d.status IN ('Returned for Correction', 'Filed in Court'))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50608, 'A finalized prosecution scrutiny decision (Returned for Correction or Filed in Court) cannot be altered. Record a new scrutiny cycle instead.', 1;
  END;

  -- Cannot jump directly from 'Under Scrutiny' to 'Filed in Court' without being 'Accepted for Filing' first
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN deleted d ON d.review_id = i.review_id
    WHERE d.status = 'Under Scrutiny' AND i.status = 'Filed in Court'
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50605, 'A police report must be Accepted for Filing by the Public Prosecutor before it can be marked Filed in Court.', 1;
  END;

  -- Submitted report must have prior SP/DIG Investigation approval
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN dbo.final_reports fr ON fr.report_id = i.report_id
    WHERE fr.approved_at IS NULL
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50603, 'A final report cannot enter Public Prosecutor scrutiny without prior SP Investigation or DIG Investigation approval.', 1;
  END;
END;
GO

-- 1b. Prosecution reassignments: append-only & immutable
CREATE OR ALTER TRIGGER dbo.trg_prosecution_reassignments_no_modify
ON dbo.prosecution_reassignments
INSTEAD OF UPDATE, DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50609, 'Prosecution reassignment records are immutable audit history and cannot be updated or deleted.', 1;
END;
GO

-- 1c. Judicial dispositions: append-only & immutable (certified court orders are never overwritten or deleted)
CREATE OR ALTER TRIGGER dbo.trg_judicial_dispositions_no_modify
ON dbo.judicial_dispositions
INSTEAD OF UPDATE, DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50609, 'Judicial disposition records are permanent court-order history and cannot be updated or deleted.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_judicial_dispositions_rules
ON dbo.judicial_dispositions
AFTER INSERT
AS
BEGIN
  SET NOCOUNT ON;

  -- Must have a filed final report and order_date >= court filing date
  IF EXISTS (
    SELECT 1 FROM inserted i
    WHERE NOT EXISTS (
      SELECT 1 FROM dbo.final_reports fr
      WHERE fr.case_id = i.case_id
        AND fr.court_submitted_at IS NOT NULL
        AND fr.prosecution_status = 'Filed in Court'
    )
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50622, 'Judicial disposition requires a formally filed final report in court first.', 1;
  END;

  IF EXISTS (
    SELECT 1 FROM inserted i
    WHERE i.order_date > CAST(SYSDATETIME() AS DATE)
       OR i.order_date < (
         SELECT MIN(CAST(fr.court_submitted_at AS DATE))
         FROM dbo.final_reports fr
         WHERE fr.case_id = i.case_id AND fr.court_submitted_at IS NOT NULL
       )
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50623, 'Judicial order date cannot precede the court filing date or be in the future.', 1;
  END;
END;
GO

-- 2. Transfer Standing Boards: never delete statutory board configurations
CREATE OR ALTER TRIGGER dbo.trg_transfer_boards_no_delete
ON dbo.transfer_standing_boards
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50619, 'Deletion denied: Article 18A Standing Board records cannot be deleted. Mark is_active = 0 instead.', 1;
END;
GO

-- 3. Statements: enforce CrPC s.161 (Police IO) vs CrPC s.164 (Judicial Magistrate) authority separation
CREATE OR ALTER TRIGGER dbo.trg_statements_authority_separation
ON dbo.statements
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  IF EXISTS (
    SELECT 1 FROM inserted i
    WHERE (i.statement_type = 'Confession-164' AND i.recorded_by_authority <> 'Judicial Magistrate (CrPC s.164)')
       OR (i.statement_type <> 'Confession-164' AND i.recorded_by_authority <> 'Police IO (CrPC s.161)')
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50625, 'Statement authority mismatch: CrPC s.164 confessions must be attributed to Judicial Magistrate (CrPC s.164), while s.161 statements are recorded by Police IO (CrPC s.161).', 1;
  END;
END;
GO

-- 4. Cases: block whole-case Bail Granted/Rejected status updates & block unverified judicial verdict statuses
CREATE OR ALTER TRIGGER dbo.trg_cases_compliance_guards
ON dbo.cases
AFTER UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  -- Whole-case status must never be set to Bail Granted (15) or Bail Rejected (16)
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN deleted d ON d.case_id = i.case_id
    WHERE i.status_id <> d.status_id AND i.status_id IN (15, 16)
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50620, 'Case status cannot be set to Bail Granted or Bail Rejected. Bail is tracked per suspect in bail_records and suspect_details.', 1;
  END;

  -- Judicial disposition statuses (24..27) require certified court_case_no and judicial_court_id
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN deleted d ON d.case_id = i.case_id
    WHERE i.status_id <> d.status_id
      AND i.status_id IN (24, 25, 26, 27)
      AND (i.judicial_court_id IS NULL OR i.court_case_no IS NULL OR LEN(LTRIM(RTRIM(i.court_case_no))) < 3)
  )
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50621, 'Judicial disposition statuses (Cancelled by Magistrate, Acquitted, Convicted, Disposed by Court) require a certified court reference via sp_record_judicial_disposition.', 1;
  END;
END;
GO

-- 5. Detailed JSON before/after audit triggers (using SESSION_CONTEXT post_code + user_id attribution)
CREATE OR ALTER TRIGGER dbo.trg_audit_detail_prosecution_reviews
ON dbo.prosecution_reviews
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.review_id = i.review_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'prosecution_reviews',
         i.review_id,
         @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.review_id = i.review_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.review_id = i.review_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_investigation_transfers
ON dbo.investigation_transfers
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.transfer_id = i.transfer_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'investigation_transfers',
         i.transfer_id,
         @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.transfer_id = i.transfer_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.transfer_id = i.transfer_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_judicial_dispositions
ON dbo.judicial_dispositions
AFTER INSERT
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         'INSERT_DETAIL',
         'judicial_dispositions',
         i.disposition_id,
         @post,
         NULL,
         (SELECT i2.* FROM inserted i2 WHERE i2.disposition_id = i.disposition_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO
