-- 45_integrity_checks.sql (Member C, C3): append-only log of SHA-256 integrity checks on media attachments
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID('dbo.attachment_integrity_logs', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.attachment_integrity_logs (
    check_id        INT IDENTITY(1,1) PRIMARY KEY,
    attachment_id   INT          NOT NULL,
    checked_by      INT          NOT NULL,
    checked_at      DATETIME2(0) NOT NULL CONSTRAINT df_integrity_checked_at DEFAULT SYSDATETIME(),
    expected_sha256 CHAR(64)     NOT NULL,
    actual_sha256   CHAR(64)     NULL,
    status          VARCHAR(20)  NOT NULL,
    CONSTRAINT chk_integrity_status CHECK (status IN ('Verified', 'Tampered', 'File Missing')),
    CONSTRAINT chk_integrity_consistent CHECK (
      (status = 'Verified'     AND actual_sha256 = expected_sha256) OR
      (status = 'Tampered'     AND actual_sha256 IS NOT NULL AND actual_sha256 <> expected_sha256) OR
      (status = 'File Missing' AND actual_sha256 IS NULL)),
    CONSTRAINT fk_integrity_attachment FOREIGN KEY (attachment_id) REFERENCES dbo.media_attachments (attachment_id) ON DELETE NO ACTION,
    CONSTRAINT fk_integrity_officer    FOREIGN KEY (checked_by)    REFERENCES dbo.officers (officer_id)             ON DELETE NO ACTION
  );
  CREATE INDEX ix_integrity_attachment ON dbo.attachment_integrity_logs (attachment_id, checked_at DESC);
END;
GO