-- 36_media_attachments.sql (Member B)
-- Stores immutable forensic metadata and SHA-256 integrity hashes for digital files
-- (photos, scanned PDFs, CCTV clips, and recorded voice audio) attached to either
-- physical/digital evidence items OR CrPC s.161 statements.
-- Binary files live outside SQL Server in report_app/uploads/ to keep casevault.mdf lean,
-- while SQL Server enforces relational ownership, exclusive-arc integrity, and tamper detection.

IF OBJECT_ID('dbo.media_attachments', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.media_attachments (
    attachment_id     INT IDENTITY(1,1) PRIMARY KEY,
    case_id           INT          NOT NULL REFERENCES dbo.cases(case_id),
    evidence_id       INT          NULL     REFERENCES dbo.evidence(evidence_id),
    statement_id      INT          NULL     REFERENCES dbo.statements(statement_id),
    media_type        VARCHAR(20)  NOT NULL
      CONSTRAINT chk_media_type CHECK (media_type IN ('Photo', 'Document', 'Audio', 'Video')),
    original_filename VARCHAR(255) NOT NULL,
    stored_filename   VARCHAR(255) NOT NULL UNIQUE,
    mime_type         VARCHAR(100) NOT NULL,
    file_size_bytes   BIGINT       NOT NULL
      CONSTRAINT chk_media_size CHECK (file_size_bytes > 0),
    duration_seconds  INT          NULL
      CONSTRAINT chk_media_duration CHECK (duration_seconds IS NULL OR duration_seconds >= 0),
    sha256_hash       CHAR(64)     NOT NULL,
    caption           VARCHAR(300) NULL,
    uploaded_by       INT          NOT NULL REFERENCES dbo.officers(officer_id),
    uploaded_at       DATETIME2    NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT chk_media_target CHECK (
      (evidence_id IS NOT NULL AND statement_id IS NULL) OR
      (evidence_id IS NULL AND statement_id IS NOT NULL)
    )
  );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_media_attachments_case' AND object_id = OBJECT_ID('dbo.media_attachments'))
  CREATE NONCLUSTERED INDEX ix_media_attachments_case
    ON dbo.media_attachments (case_id, uploaded_at DESC)
    INCLUDE (evidence_id, statement_id, media_type, original_filename);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_media_attachments_evidence' AND object_id = OBJECT_ID('dbo.media_attachments'))
  CREATE NONCLUSTERED INDEX ix_media_attachments_evidence
    ON dbo.media_attachments (evidence_id)
    WHERE evidence_id IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_media_attachments_statement' AND object_id = OBJECT_ID('dbo.media_attachments'))
  CREATE NONCLUSTERED INDEX ix_media_attachments_statement
    ON dbo.media_attachments (statement_id)
    WHERE statement_id IS NOT NULL;
GO
