-- 38_citizen_etags.sql (FYP Member B — Task B1: Read-Only Citizen E-Tag & CNIC Status Tracker)
-- Stores one unique printable E-Tag receipt and one-way SHA-256 hashed 6-digit PIN per incident.
-- Idempotent: safe to re-run via build_all.sql anytime.
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.complaint_etags', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.complaint_etags (
    etag_id     INT IDENTITY(1,1) PRIMARY KEY,
    incident_id INT          NOT NULL,
    etag_code   VARCHAR(30)  NOT NULL,
    pin_hash    VARCHAR(255) NOT NULL,
    issued_at   DATETIME2(0) NOT NULL CONSTRAINT df_complaint_etags_issued_at DEFAULT SYSDATETIME(),
    issued_by   INT          NOT NULL,
    CONSTRAINT uq_complaint_etags_incident UNIQUE (incident_id),
    CONSTRAINT uq_complaint_etags_code     UNIQUE (etag_code),
    CONSTRAINT chk_complaint_etags_code    CHECK (LEN(LTRIM(RTRIM(etag_code))) >= 8),
    CONSTRAINT chk_complaint_etags_hash    CHECK (LEN(LTRIM(RTRIM(pin_hash))) >= 32),
    CONSTRAINT fk_complaint_etags_incident FOREIGN KEY (incident_id)
      REFERENCES dbo.incidents (incident_id) ON DELETE NO ACTION,
    CONSTRAINT fk_complaint_etags_officer  FOREIGN KEY (issued_by)
      REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO
