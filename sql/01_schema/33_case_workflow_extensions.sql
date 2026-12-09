-- 33_case_workflow_extensions.sql  (Phase 10, Member B)
-- Idempotent workflow extensions for Pakistani criminal procedure (CrPC s.154, s.155, s.161, s.173):
--   incidents: complaint_summary, is_cognizable (from legal sections), s.155 magistrate referral fields
--   incident_sections: sections attached at complaint / initial review time
--   cases: priority (Normal, High, Critical) and sho_officer_id (the SHO responsible)
--   statements: section_ref (CrPC s.161) and summary
--   final_reports: forwarded_by / forwarded_at (SHO forwarding before SDPO review) & extended outcomes
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Extend incidents for complaints & s.155 non-cognizable daily register referrals
IF COL_LENGTH('dbo.incidents', 'complaint_summary') IS NULL
  ALTER TABLE dbo.incidents ADD complaint_summary VARCHAR(1000) NULL;
GO
IF COL_LENGTH('dbo.incidents', 'is_cognizable') IS NULL
  ALTER TABLE dbo.incidents ADD is_cognizable BIT NULL;
GO
IF COL_LENGTH('dbo.incidents', 'referred_to_magistrate') IS NULL
  ALTER TABLE dbo.incidents ADD referred_to_magistrate BIT NOT NULL CONSTRAINT df_incidents_referred DEFAULT 0;
GO
IF COL_LENGTH('dbo.incidents', 'referred_court_id') IS NULL
  ALTER TABLE dbo.incidents ADD referred_court_id INT NULL
    CONSTRAINT fk_incidents_referred_court REFERENCES dbo.courts (court_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.incidents', 'daily_register_no') IS NULL
  ALTER TABLE dbo.incidents ADD daily_register_no VARCHAR(30) NULL;
GO

-- 2. Sections linked to an incident at complaint / initial review time (drives cognizable classification)
IF OBJECT_ID('dbo.incident_sections', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.incident_sections (
    incident_id INT NOT NULL,
    section_id  INT NOT NULL,
    CONSTRAINT pk_incident_sections PRIMARY KEY (incident_id, section_id),
    CONSTRAINT fk_incident_sections_incident FOREIGN KEY (incident_id)
      REFERENCES dbo.incidents (incident_id) ON DELETE NO ACTION,
    CONSTRAINT fk_incident_sections_section FOREIGN KEY (section_id)
      REFERENCES dbo.legal_sections (section_id) ON DELETE NO ACTION
  );
END;
GO

-- 3. Extend cases with investigation priority and responsible SHO
IF COL_LENGTH('dbo.cases', 'priority') IS NULL
  ALTER TABLE dbo.cases ADD priority VARCHAR(20) NOT NULL
    CONSTRAINT df_cases_priority DEFAULT 'Normal'
    CONSTRAINT chk_cases_priority CHECK (priority IN ('Normal', 'High', 'Critical'));
GO
IF COL_LENGTH('dbo.cases', 'sho_officer_id') IS NULL
  ALTER TABLE dbo.cases ADD sho_officer_id INT NULL
    CONSTRAINT fk_cases_sho FOREIGN KEY (sho_officer_id) REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO

-- 4. Extend statements for CrPC s.161 metadata & summary (keeps Member C's columns untouched)
IF COL_LENGTH('dbo.statements', 'section_ref') IS NULL
  ALTER TABLE dbo.statements ADD section_ref VARCHAR(20) NOT NULL CONSTRAINT df_statements_section_ref DEFAULT 'CrPC s.161';
GO
IF COL_LENGTH('dbo.statements', 'summary') IS NULL
  ALTER TABLE dbo.statements ADD summary VARCHAR(500) NULL;
GO

-- 5. Extend final_reports for SHO forwarding step and Pakistani s.173 outcomes
IF COL_LENGTH('dbo.final_reports', 'forwarded_by') IS NULL
  ALTER TABLE dbo.final_reports ADD forwarded_by INT NULL
    CONSTRAINT fk_final_reports_forwarded_by REFERENCES dbo.officers (officer_id) ON DELETE NO ACTION;
GO
IF COL_LENGTH('dbo.final_reports', 'forwarded_at') IS NULL
  ALTER TABLE dbo.final_reports ADD forwarded_at DATETIME2(0) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_final_reports_forwarded' AND parent_object_id = OBJECT_ID('dbo.final_reports'))
  ALTER TABLE dbo.final_reports ADD CONSTRAINT chk_final_reports_forwarded CHECK (
    (forwarded_by IS NULL AND forwarded_at IS NULL)
    OR (forwarded_by IS NOT NULL AND forwarded_at IS NOT NULL AND forwarded_by <> prepared_by AND forwarded_at >= prepared_at));
GO

-- Widen report_type to support 'Cancellation Recommended' and 'Insufficient Evidence Against a Suspect'
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.final_reports') AND name = 'report_type' AND max_length < 50)
BEGIN
  IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_final_reports_type' AND parent_object_id = OBJECT_ID('dbo.final_reports'))
    ALTER TABLE dbo.final_reports DROP CONSTRAINT chk_final_reports_type;
  ALTER TABLE dbo.final_reports ALTER COLUMN report_type VARCHAR(50) NOT NULL;
  ALTER TABLE dbo.final_reports ADD CONSTRAINT chk_final_reports_type CHECK (
    report_type IN ('Challan', 'Cancellation', 'Cancellation Recommended', 'Untraced', 'Insufficient Evidence', 'Insufficient Evidence Against a Suspect'));
END;
GO
