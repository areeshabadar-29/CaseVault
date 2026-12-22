-- 46_audit_detail.sql (Requirements Audit Fix 3 — Rule 8 & NFR Audit)
-- Extends append-only dbo.audit_logs with post_code (designation used), old_value (JSON), and new_value (JSON).
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.audit_logs', 'post_code') IS NULL
  ALTER TABLE dbo.audit_logs ADD post_code VARCHAR(200) NULL;
IF COL_LENGTH('dbo.audit_logs', 'old_value') IS NULL
  ALTER TABLE dbo.audit_logs ADD old_value NVARCHAR(MAX) NULL;
IF COL_LENGTH('dbo.audit_logs', 'new_value') IS NULL
  ALTER TABLE dbo.audit_logs ADD new_value NVARCHAR(MAX) NULL;
GO
