-- triggers_final_reports.sql  (Phase 6, Phase 10 & Final Pakistan Compliance)
-- Enforces complete 7-stage CrPC s.173 + PCPSA 2006 pipeline integrity at the database table level.
CREATE OR ALTER TRIGGER dbo.trg_final_reports_rules ON dbo.final_reports
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;

  -- 50320: content of a report, and forward/review/approve/filing/decision once made, cannot be altered
  IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.report_id = i.report_id
             WHERE i.case_id <> d.case_id OR i.report_type <> d.report_type OR i.prepared_by <> d.prepared_by
                OR i.prepared_at <> d.prepared_at OR i.summary <> d.summary OR i.report_stage <> d.report_stage
                OR (d.forwarded_at IS NOT NULL AND (i.forwarded_by <> d.forwarded_by OR i.forwarded_at <> d.forwarded_at))
                OR (d.checked_at IS NOT NULL AND (i.checked_by <> d.checked_by OR i.checked_at <> d.checked_at))
                OR (d.approved_at IS NOT NULL AND (i.approved_by <> d.approved_by OR i.approved_at <> d.approved_at))
                OR (d.court_submitted_at IS NOT NULL AND (i.court_submitted_at <> d.court_submitted_at OR ISNULL(i.court_filing_no,'') <> ISNULL(d.court_filing_no,'')))
                OR (d.magistrate_decision <> 'Pending' AND i.magistrate_decision <> d.magistrate_decision))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50320, 'A final report cannot be altered once recorded. Only In-Charge Investigation forwarding, DSP Investigation review, SP/DIG Investigation approval, Public Prosecutor scrutiny/filing, Magistrate decision, and superseding are permitted.', 1;
  END;

  -- 50602: DSP/SP Investigation review requires prior In-Charge Investigation forwarding
  IF EXISTS (SELECT 1 FROM inserted i WHERE i.checked_at IS NOT NULL AND i.forwarded_at IS NULL)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50602, 'Workflow bypass blocked: a final report cannot be reviewed before In-Charge Investigation forwards it.', 1;
  END;

  -- 50603: SP/DIG approval requires prior review; submission to prosecution requires prior SP/DIG approval
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE (i.approved_at IS NOT NULL AND i.checked_at IS NULL)
                OR (i.submitted_to_prosecution_at IS NOT NULL AND i.approved_at IS NULL))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50603, 'Workflow bypass blocked: SP/DIG Investigation approval requires prior review, and Public Prosecutor submission requires prior SP/DIG approval.', 1;
  END;

  -- 50605: Court filing requires Public Prosecutor acceptance/filing status and prior approval
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.court_submitted_at IS NOT NULL
               AND (i.approved_at IS NULL OR i.prosecution_status <> 'Filed in Court'))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50605, 'Workflow bypass blocked: court_submitted_at can only be set after Public Prosecutor scrutiny and formal filing in court.', 1;
  END;

  -- 50606: Magistrate decision requires SP/DIG approval AND formal court filing via Public Prosecutor
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.magistrate_decision <> 'Pending'
               AND (i.approved_at IS NULL OR i.court_submitted_at IS NULL OR i.prosecution_status <> 'Filed in Court'))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50606, 'Workflow bypass blocked: a Magistrate decision requires completed police approval, Public Prosecutor scrutiny, and formal court filing.', 1;
  END;

  -- 50621: Magistrate decision MUST carry a non-empty judicial_order_no, competent court_id, and decided_on
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.magistrate_decision <> 'Pending'
               AND (i.court_id IS NULL
                    OR i.decided_on IS NULL
                    OR i.judicial_order_no IS NULL
                    OR LEN(LTRIM(RTRIM(i.judicial_order_no))) < 3))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50621, 'Magistrate decision requires a competent court_id, decided_on date, and non-empty judicial_order_no (at least 3 characters).', 1;
  END;

  -- 50318: Magistrate decision date cannot precede the court filing date
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.magistrate_decision <> 'Pending'
               AND i.court_submitted_at IS NOT NULL
               AND i.decided_on < CAST(i.court_submitted_at AS DATE))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50318, 'Magistrate decision date cannot precede the date the report was filed in court.', 1;
  END;

  -- 50321: reviewer must be an Active DSP Investigation / SP Investigation / DIG Investigation with finalreport.review
  IF EXISTS (SELECT 1 FROM inserted i
             WHERE i.checked_by IS NOT NULL
               AND dbo.fn_officer_can(i.checked_by, 'finalreport.review') = 0)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50321, 'A final report must be reviewed by an Active DSP Investigation, SP Investigation, or DIG Investigation with finalreport.review permission.', 1;
  END;
END;
GO
