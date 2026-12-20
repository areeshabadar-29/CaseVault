-- 42_phase3_schema.sql (Phase 3 — Statement Type & Configurable Challan Deadline)
-- Idempotent schema additions:
--   Item 9:  statements.statement_type ('Witness-161','Suspect-161','Complainant-161','Confession-164'),
--            statements.court_id (FK -> courts), statements.magistrate_name, and s.164 magistrate CHECK.
--   Item 10: dbo.system_settings (configurable challan_days = 14) and cases.challan_due_at.
SET QUOTED_IDENTIFIER ON;
GO

-- Item 9: statement_type, court_id, and magistrate_name on dbo.statements
IF COL_LENGTH('dbo.statements', 'statement_type') IS NULL
BEGIN
  ALTER TABLE dbo.statements
    ADD statement_type VARCHAR(25) NOT NULL
      CONSTRAINT df_statements_statement_type DEFAULT 'Witness-161'
      CONSTRAINT chk_statements_statement_type CHECK (
        statement_type IN ('Witness-161', 'Suspect-161', 'Complainant-161', 'Confession-164')
      );
END;
GO

IF COL_LENGTH('dbo.statements', 'court_id') IS NULL
BEGIN
  ALTER TABLE dbo.statements
    ADD court_id INT NULL
      CONSTRAINT fk_statements_court FOREIGN KEY REFERENCES dbo.courts (court_id) ON DELETE NO ACTION;
END;
GO

IF COL_LENGTH('dbo.statements', 'magistrate_name') IS NULL
BEGIN
  ALTER TABLE dbo.statements
    ADD magistrate_name VARCHAR(100) NULL;
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'chk_statements_confession_164_magistrate')
BEGIN
  ALTER TABLE dbo.statements
    ADD CONSTRAINT chk_statements_confession_164_magistrate CHECK (
      statement_type <> 'Confession-164'
      OR court_id IS NOT NULL
      OR (magistrate_name IS NOT NULL AND LEN(LTRIM(RTRIM(magistrate_name))) > 0)
    );
END;
GO

-- Item 10: system_settings table (holds challan_days = 14) and cases.challan_due_at
IF OBJECT_ID('dbo.system_settings', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.system_settings (
    setting_key   VARCHAR(50)  NOT NULL PRIMARY KEY,
    setting_value VARCHAR(200) NOT NULL,
    description   VARCHAR(300) NULL,
    updated_at    DATETIME2(0) NOT NULL CONSTRAINT df_system_settings_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_system_settings_key CHECK (LEN(LTRIM(RTRIM(setting_key))) > 0)
  );
END;
GO

IF COL_LENGTH('dbo.cases', 'challan_due_at') IS NULL
BEGIN
  ALTER TABLE dbo.cases
    ADD challan_due_at DATETIME2(0) NULL;
END;
GO
