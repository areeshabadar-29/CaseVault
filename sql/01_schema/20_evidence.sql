-- 20_evidence.sql 
CREATE TABLE evidence (
  evidence_id           INT IDENTITY(1,1) PRIMARY KEY,
  case_id               INT          NOT NULL,
  collected_by          INT          NOT NULL,
  collected_location_id INT          NULL,
  current_holder_id     INT          NOT NULL,
  description           VARCHAR(500) NOT NULL,
  collected_at          DATETIME2    NOT NULL,
  disposition_status    VARCHAR(20)  NOT NULL CONSTRAINT df_evidence_disposition_status DEFAULT 'In Custody',
  CONSTRAINT chk_evidence_description CHECK (LEN(LTRIM(RTRIM(description))) > 0),
  CONSTRAINT chk_evidence_disposition CHECK (disposition_status IN ('In Custody','In Lab','Sent to Court','Returned','Destroyed')),
  CONSTRAINT fk_evidence_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_evidence_collector FOREIGN KEY (collected_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_evidence_locations FOREIGN KEY (collected_location_id)
    REFERENCES locations (location_id) ON DELETE NO ACTION,
  CONSTRAINT fk_evidence_holder FOREIGN KEY (current_holder_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO