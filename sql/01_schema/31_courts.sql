-- 31_courts.sql  (Phase 8)
-- Courts and their hearings. A hearing belongs to a case and a court. When a hearing is adjourned,
-- the next hearing is a new row that points back at the old one (nothing is overwritten).
-- court_id is added (optional) to final_reports and custody_remands: the court of the magistrate's decision.
CREATE TABLE courts (
  court_id   INT IDENTITY(1,1) PRIMARY KEY,
  court_name VARCHAR(100) NOT NULL,
  court_type VARCHAR(20)  NOT NULL,
  city       VARCHAR(50)  NOT NULL,
  CONSTRAINT chk_courts_type CHECK (court_type IN ('Magistrate', 'Sessions', 'High Court')),
  CONSTRAINT uq_courts_name UNIQUE (court_name)
);
GO

CREATE TABLE court_hearings (
  hearing_id          INT IDENTITY(1,1) PRIMARY KEY,
  case_id             INT           NOT NULL,
  court_id            INT           NOT NULL,
  hearing_date        DATE          NOT NULL,
  purpose             VARCHAR(20)   NOT NULL,
  status              VARCHAR(20)   NOT NULL CONSTRAINT df_hearings_status DEFAULT 'Scheduled',
  outcome_note        VARCHAR(300)  NULL,
  scheduled_by        INT           NOT NULL,
  previous_hearing_id INT           NULL,
  created_at          DATETIME2(0)  NOT NULL CONSTRAINT df_hearings_created_at DEFAULT SYSDATETIME(),
  CONSTRAINT chk_hearings_purpose CHECK (purpose IN ('Remand', 'Bail', 'Final Report', 'Trial', 'Judgment', 'Other')),
  CONSTRAINT chk_hearings_status  CHECK (status IN ('Scheduled', 'Held', 'Adjourned', 'Cancelled')),
  -- a hearing that is no longer Scheduled has a note saying what happened
  CONSTRAINT chk_hearings_note CHECK (status = 'Scheduled' OR (outcome_note IS NOT NULL AND LEN(LTRIM(RTRIM(outcome_note))) > 0)),
  CONSTRAINT fk_hearings_cases   FOREIGN KEY (case_id)      REFERENCES cases (case_id)       ON DELETE NO ACTION,
  CONSTRAINT fk_hearings_courts  FOREIGN KEY (court_id)     REFERENCES courts (court_id)     ON DELETE NO ACTION,
  CONSTRAINT fk_hearings_officer FOREIGN KEY (scheduled_by) REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_hearings_previous FOREIGN KEY (previous_hearing_id) REFERENCES court_hearings (hearing_id) ON DELETE NO ACTION
);
GO
CREATE INDEX ix_hearings_case ON court_hearings (case_id, hearing_date);
GO

ALTER TABLE final_reports   ADD court_id INT NULL CONSTRAINT fk_final_reports_courts   REFERENCES courts (court_id);
GO
ALTER TABLE custody_remands ADD court_id INT NULL CONSTRAINT fk_custody_remands_courts REFERENCES courts (court_id);
GO
