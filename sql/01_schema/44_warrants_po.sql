-- 44_warrants_po.sql (Member C, C2): arrest warrants + proclaimed offenders (PO / Ishtihari)
-- Courts issue warrants and declare POs; police only record them. Nothing here is ever DELETEd.
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID('dbo.arrest_warrants', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.arrest_warrants (
    warrant_id     INT IDENTITY(1,1) PRIMARY KEY,
    case_id        INT          NOT NULL,
    participant_id INT          NOT NULL,
    court_id       INT          NOT NULL,
    warrant_type   VARCHAR(25)  NOT NULL,
    issued_on      DATE         NOT NULL,
    status         VARCHAR(20)  NOT NULL CONSTRAINT df_arrest_warrants_status DEFAULT 'Active',
    recorded_by    INT          NOT NULL,
    executed_by    INT          NULL,
    executed_at    DATETIME2(0) NULL,
    note           VARCHAR(400) NULL,
    created_at     DATETIME2(0) NOT NULL CONSTRAINT df_arrest_warrants_created DEFAULT SYSDATETIME(),
    CONSTRAINT chk_warrants_type   CHECK (warrant_type IN ('Bailable', 'Non-Bailable')),
    CONSTRAINT chk_warrants_status CHECK (status IN ('Active', 'Executed', 'Recalled', 'Expired')),
    CONSTRAINT chk_warrants_executed CHECK (status <> 'Executed' OR (executed_by IS NOT NULL AND executed_at IS NOT NULL)),
    CONSTRAINT fk_warrants_cases        FOREIGN KEY (case_id)        REFERENCES dbo.cases (case_id)                    ON DELETE NO ACTION,
    CONSTRAINT fk_warrants_participants FOREIGN KEY (participant_id) REFERENCES dbo.case_participants (participant_id) ON DELETE NO ACTION,
    CONSTRAINT fk_warrants_courts       FOREIGN KEY (court_id)       REFERENCES dbo.courts (court_id)                  ON DELETE NO ACTION,
    CONSTRAINT fk_warrants_recorded_by  FOREIGN KEY (recorded_by)    REFERENCES dbo.officers (officer_id)              ON DELETE NO ACTION,
    CONSTRAINT fk_warrants_executed_by  FOREIGN KEY (executed_by)    REFERENCES dbo.officers (officer_id)              ON DELETE NO ACTION
  );
  CREATE INDEX ix_warrants_participant ON dbo.arrest_warrants (participant_id, status);
  CREATE INDEX ix_warrants_case        ON dbo.arrest_warrants (case_id);
END;
GO
IF OBJECT_ID('dbo.proclaimed_offenders', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.proclaimed_offenders (
    po_id             INT IDENTITY(1,1) PRIMARY KEY,
    person_id         INT          NOT NULL,
    case_id           INT          NOT NULL,
    court_id          INT          NOT NULL,
    warrant_id        INT          NOT NULL,
    proclamation_date DATE         NOT NULL,
    section_88_note   VARCHAR(400) NULL,
    po_status         VARCHAR(20)  NOT NULL CONSTRAINT df_po_status DEFAULT 'Active PO',
    recorded_by       INT          NOT NULL,
    created_at        DATETIME2(0) NOT NULL CONSTRAINT df_po_created DEFAULT SYSDATETIME(),
    CONSTRAINT chk_po_status CHECK (po_status IN ('Active PO', 'Arrested', 'Surrendered', 'Cancelled')),
    CONSTRAINT fk_po_persons     FOREIGN KEY (person_id)   REFERENCES dbo.persons (person_id)         ON DELETE NO ACTION,
    CONSTRAINT fk_po_cases       FOREIGN KEY (case_id)     REFERENCES dbo.cases (case_id)             ON DELETE NO ACTION,
    CONSTRAINT fk_po_courts      FOREIGN KEY (court_id)    REFERENCES dbo.courts (court_id)           ON DELETE NO ACTION,
    CONSTRAINT fk_po_warrants    FOREIGN KEY (warrant_id)  REFERENCES dbo.arrest_warrants (warrant_id) ON DELETE NO ACTION,
    CONSTRAINT fk_po_recorded_by FOREIGN KEY (recorded_by) REFERENCES dbo.officers (officer_id)       ON DELETE NO ACTION
  );
  CREATE INDEX ix_po_person ON dbo.proclaimed_offenders (person_id, po_status);
  CREATE UNIQUE INDEX uq_po_active_person_case ON dbo.proclaimed_offenders (person_id, case_id) WHERE po_status = 'Active PO';
END;
GO