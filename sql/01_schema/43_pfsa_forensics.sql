-- 41_pfsa_forensics.sql  (Task C1: PFSA forensic lab requests)
IF OBJECT_ID('dbo.pfsa_lab_requests', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.pfsa_lab_requests (
    pfsa_request_id    INT IDENTITY(1,1) PRIMARY KEY,
    evidence_id        INT           NOT NULL,
    case_id            INT           NOT NULL,
    lab_division       VARCHAR(40)   NOT NULL,
    parcel_seal_no     VARCHAR(60)   NOT NULL,
    dispatched_by      INT           NOT NULL,
    dispatched_at      DATETIME2     NOT NULL CONSTRAINT df_pfsa_dispatched_at DEFAULT SYSDATETIME(),
    status             VARCHAR(30)   NOT NULL CONSTRAINT df_pfsa_status DEFAULT 'Dispatched',
    pfsa_report_no     VARCHAR(60)   NULL,
    result_summary     VARCHAR(1000) NULL,
    report_received_at DATETIME2     NULL,
    recorded_by        INT           NULL,
    CONSTRAINT uq_pfsa_parcel_seal UNIQUE (parcel_seal_no),
    CONSTRAINT chk_pfsa_seal CHECK (LEN(LTRIM(RTRIM(parcel_seal_no))) > 0),
    CONSTRAINT chk_pfsa_division CHECK (lab_division IN
      ('DNA','Firearms & Toolmarks','Narcotics','Digital Forensics','Latent Fingerprints','Toxicology')),
    CONSTRAINT chk_pfsa_status CHECK (status IN
      ('Dispatched','Received at PFSA','Under Analysis','Report Received')),
    CONSTRAINT chk_pfsa_report_complete CHECK (status <> 'Report Received' OR
      (pfsa_report_no IS NOT NULL AND result_summary IS NOT NULL
       AND report_received_at IS NOT NULL AND recorded_by IS NOT NULL)),
    CONSTRAINT fk_pfsa_evidence   FOREIGN KEY (evidence_id)   REFERENCES dbo.evidence (evidence_id) ON DELETE NO ACTION,
    CONSTRAINT fk_pfsa_cases      FOREIGN KEY (case_id)       REFERENCES dbo.cases (case_id)       ON DELETE NO ACTION,
    CONSTRAINT fk_pfsa_dispatcher FOREIGN KEY (dispatched_by) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION,
    CONSTRAINT fk_pfsa_recorder   FOREIGN KEY (recorded_by)   REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION
  );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_pfsa_case' AND object_id = OBJECT_ID('dbo.pfsa_lab_requests'))
  CREATE NONCLUSTERED INDEX ix_pfsa_case ON dbo.pfsa_lab_requests (case_id, pfsa_request_id DESC);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_pfsa_evidence' AND object_id = OBJECT_ID('dbo.pfsa_lab_requests'))
  CREATE NONCLUSTERED INDEX ix_pfsa_evidence ON dbo.pfsa_lab_requests (evidence_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'uq_pfsa_report_no' AND object_id = OBJECT_ID('dbo.pfsa_lab_requests'))
  CREATE UNIQUE NONCLUSTERED INDEX uq_pfsa_report_no ON dbo.pfsa_lab_requests (pfsa_report_no)
    WHERE pfsa_report_no IS NOT NULL;
GO