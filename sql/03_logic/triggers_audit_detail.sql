-- triggers_audit_detail.sql (Requirements Audit Fix 3 — Rule 8 & NFR Audit)
-- Append-only AFTER INSERT, UPDATE triggers on core operational tables recording:
--   user_id, post_code (exact active post from SESSION_CONTEXT, or fallback to current designations),
--   old_value (JSON snapshot of deleted row), and new_value (JSON snapshot of inserted row).
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_cases
ON dbo.cases AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.case_id = i.case_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'cases', i.case_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.case_id = i.case_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.case_id = i.case_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_firs
ON dbo.firs AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.fir_id = i.fir_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'firs', i.fir_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.fir_id = i.fir_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.fir_id = i.fir_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_evidence
ON dbo.evidence AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.evidence_id = i.evidence_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'evidence', i.evidence_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.evidence_id = i.evidence_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.evidence_id = i.evidence_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_custody_records
ON dbo.custody_records AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.custody_id = i.custody_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'custody_records', i.custody_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.custody_id = i.custody_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.custody_id = i.custody_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_final_reports
ON dbo.final_reports AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.report_id = i.report_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'final_reports', i.report_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.report_id = i.report_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.report_id = i.report_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_statements
ON dbo.statements AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.statement_id = i.statement_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'statements', i.statement_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.statement_id = i.statement_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.statement_id = i.statement_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_bail_records
ON dbo.bail_records AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.bail_id = i.bail_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'bail_records', i.bail_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.bail_id = i.bail_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.bail_id = i.bail_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_detail_incidents
ON dbo.incidents AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @uid INT = TRY_CAST(SESSION_CONTEXT(N'user_id') AS INT);
  DECLARE @oid INT = TRY_CAST(SESSION_CONTEXT(N'officer_id') AS INT);
  IF @uid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.user_accounts WHERE user_id = @uid) SET @uid = NULL;
  DECLARE @post VARCHAR(200) = NULLIF(LTRIM(RTRIM(TRY_CAST(SESSION_CONTEXT(N'post_code') AS VARCHAR(200)))), '');
  IF @post IS NULL AND @oid IS NOT NULL
    SELECT @post = STRING_AGG(d.short_code, ',')
    FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE od.officer_id = @oid AND od.is_current = 1;

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value)
  SELECT @uid,
         CASE WHEN EXISTS (SELECT 1 FROM deleted d0 WHERE d0.incident_id = i.incident_id) THEN 'UPDATE_DETAIL' ELSE 'INSERT_DETAIL' END,
         'incidents', i.incident_id, @post,
         (SELECT d2.* FROM deleted d2 WHERE d2.incident_id = i.incident_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT i2.* FROM inserted i2 WHERE i2.incident_id = i.incident_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
  FROM inserted i;
END;
GO
