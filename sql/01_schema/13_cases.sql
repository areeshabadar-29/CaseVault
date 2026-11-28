-- 13_cases.sql
-- A case is a formal investigation. Its station comes from its Original incident (U30),
-- so there is no station column here.
CREATE TABLE cases (
  case_id         INT IDENTITY(1,1) PRIMARY KEY,
  status_id       INT NOT NULL,
  created_by      INT NOT NULL,
  opened_at       DATETIME2(0) NOT NULL CONSTRAINT df_cases_opened_at DEFAULT SYSDATETIME(),
  closed_at       DATETIME2(0) NULL,
  closure_outcome VARCHAR(30)  NULL,
  -- U31: a case cannot be closed before it was opened
  CONSTRAINT chk_cases_dates CHECK (closed_at IS NULL OR closed_at >= opened_at),
  -- an outcome only makes sense once the case has a closing time
  CONSTRAINT chk_cases_outcome_needs_close CHECK (closure_outcome IS NULL OR closed_at IS NOT NULL),
  CONSTRAINT fk_cases_case_statuses FOREIGN KEY (status_id)
    REFERENCES case_statuses (status_id) ON DELETE NO ACTION,
  CONSTRAINT fk_cases_creator FOREIGN KEY (created_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
