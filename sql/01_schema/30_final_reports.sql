-- 30_final_reports.sql  (Phase 6)
-- The police conclusion of an investigation (CrPC s.173):
--   Challan      = enough evidence, the accused is sent to court
--   Cancellation = no offence or a false case
--   Untraced     = the offender could not be found
-- A senior officer checks it, then the magistrate decides. A reopened case makes the old report history
-- (is_current = 0); nothing is deleted. A case has only one live report at a time; a rejected report
-- does not count, so the police can submit a new one.
CREATE TABLE final_reports (
  report_id          INT IDENTITY(1,1) PRIMARY KEY,
  case_id            INT           NOT NULL,
  report_type        VARCHAR(20)   NOT NULL,
  prepared_by        INT           NOT NULL,
  prepared_at        DATETIME2(0)  NOT NULL CONSTRAINT df_final_reports_prepared_at DEFAULT SYSDATETIME(),
  summary            VARCHAR(1000) NOT NULL,
  checked_by         INT           NULL,
  checked_at         DATETIME2(0)  NULL,
  magistrate_decision VARCHAR(10)  NOT NULL CONSTRAINT df_final_reports_decision DEFAULT 'Pending',
  decided_on         DATE          NULL,
  decision_note      VARCHAR(300)  NULL,
  is_current         BIT           NOT NULL CONSTRAINT df_final_reports_current DEFAULT 1,
  CONSTRAINT chk_final_reports_type    CHECK (report_type IN ('Challan', 'Cancellation', 'Untraced')),
  CONSTRAINT chk_final_reports_summary CHECK (LEN(LTRIM(RTRIM(summary))) > 0),
  CONSTRAINT chk_final_reports_decision CHECK (magistrate_decision IN ('Pending', 'Accepted', 'Rejected')),
  -- checked by a different officer, and not before it was prepared
  CONSTRAINT chk_final_reports_checked CHECK (
    (checked_by IS NULL AND checked_at IS NULL)
    OR (checked_by IS NOT NULL AND checked_at IS NOT NULL AND checked_by <> prepared_by AND checked_at >= prepared_at)),
  -- the magistrate decides only after the check
  CONSTRAINT chk_final_reports_decided CHECK (
    (magistrate_decision = 'Pending' AND decided_on IS NULL)
    OR (magistrate_decision <> 'Pending' AND decided_on IS NOT NULL AND checked_at IS NOT NULL)),
  CONSTRAINT fk_final_reports_cases   FOREIGN KEY (case_id)     REFERENCES cases (case_id)       ON DELETE NO ACTION,
  CONSTRAINT fk_final_reports_prep    FOREIGN KEY (prepared_by) REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_final_reports_checker FOREIGN KEY (checked_by)  REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
-- one live (not rejected, not history) report per case
CREATE UNIQUE INDEX ux_final_reports_one_live ON final_reports (case_id)
  WHERE is_current = 1 AND magistrate_decision <> 'Rejected';
GO
