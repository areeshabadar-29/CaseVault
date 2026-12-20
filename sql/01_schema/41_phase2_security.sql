-- 40_phase2_security.sql (Phase 2 — Security Hardening Schema Additions)
-- Idempotent column additions for:
--   Item 6: complaint_etags.failed_attempts and complaint_etags.locked_until (5-failure 15-min lockout)
--   Item 7: user_accounts.password_algo ('SHA256' | 'BCRYPT', default 'SHA256' for lazy migration)
SET QUOTED_IDENTIFIER ON;
GO

IF COL_LENGTH('dbo.complaint_etags', 'failed_attempts') IS NULL
BEGIN
  ALTER TABLE dbo.complaint_etags
    ADD failed_attempts TINYINT NOT NULL
      CONSTRAINT df_complaint_etags_failed_attempts DEFAULT 0;
END;
GO

IF COL_LENGTH('dbo.complaint_etags', 'locked_until') IS NULL
BEGIN
  ALTER TABLE dbo.complaint_etags
    ADD locked_until DATETIME2(0) NULL;
END;
GO

IF COL_LENGTH('dbo.user_accounts', 'password_algo') IS NULL
BEGIN
  ALTER TABLE dbo.user_accounts
    ADD password_algo VARCHAR(10) NOT NULL
      CONSTRAINT df_user_accounts_password_algo DEFAULT 'SHA256'
      CONSTRAINT chk_user_accounts_password_algo CHECK (password_algo IN ('SHA256', 'BCRYPT'));
END;
GO
