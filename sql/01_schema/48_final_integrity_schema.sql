-- 48_final_integrity_schema.sql (Final Compliance, Judicial Disposition & Working-Day Integrity Schema)
-- Idempotent T-SQL migration adding:
--   1. dbo.judicial_dispositions     : Append-only record of certified suspect-level AND case-level judicial orders
--   2. dbo.prosecution_reassignments : Append-only audit log of authorized Public Prosecutor reassignments
--   3. PCPSA 2006 s.9(6) Interim Report Scrutiny fields on dbo.prosecution_reviews
--   4. dbo.public_holidays & deadline_unit on dbo.transfer_standing_boards (Art. 18A working-day calculations)
--   5. Permanent overdue custody breach flags on dbo.custody_records & dbo.custody_remands (late orders never erase breaches)
SET QUOTED_IDENTIFIER ON;
GO

-- =====================================================================
-- 1. IMMUTABLE JUDICIAL DISPOSITIONS HISTORY (Suspect-level & Case-level)
-- =====================================================================
IF OBJECT_ID('dbo.judicial_dispositions', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.judicial_dispositions (
    disposition_id     INT IDENTITY(1,1) PRIMARY KEY,
    case_id            INT            NOT NULL,
    participant_id     INT            NULL,
    disposition_scope  VARCHAR(10)    NOT NULL,
    disposition_status VARCHAR(40)    NOT NULL,
    court_id           INT            NOT NULL,
    court_case_no      VARCHAR(60)    NOT NULL,
    order_date         DATE           NOT NULL,
    judgment_summary   VARCHAR(1000)  NOT NULL,
    recorded_by        INT            NOT NULL,
    recorded_at        DATETIME2(0)   NOT NULL CONSTRAINT df_jud_disp_rec_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_jud_disp_scope CHECK (
      (disposition_scope = 'Suspect' AND participant_id IS NOT NULL)
      OR (disposition_scope = 'Case' AND participant_id IS NULL)
    ),
    CONSTRAINT chk_jud_disp_status CHECK (
      disposition_status IN (
        'Under Trial', 'Pending Trial', 'Discharged', 'Cancelled by Magistrate',
        'Acquitted', 'Convicted', 'Compounded', 'Proceedings Dropped', 'Disposed by Court'
      )
    ),
    CONSTRAINT chk_jud_disp_order_no CHECK (LEN(LTRIM(RTRIM(court_case_no))) >= 3),
    CONSTRAINT chk_jud_disp_summary  CHECK (LEN(LTRIM(RTRIM(judgment_summary))) >= 5),
    CONSTRAINT fk_jud_disp_case        FOREIGN KEY (case_id)        REFERENCES dbo.cases (case_id)                    ON DELETE NO ACTION,
    CONSTRAINT fk_jud_disp_participant FOREIGN KEY (participant_id) REFERENCES dbo.case_participants (participant_id) ON DELETE NO ACTION,
    CONSTRAINT fk_jud_disp_court       FOREIGN KEY (court_id)       REFERENCES dbo.courts (court_id)                  ON DELETE NO ACTION,
    CONSTRAINT fk_jud_disp_recorded_by FOREIGN KEY (recorded_by)    REFERENCES dbo.officers (officer_id)              ON DELETE NO ACTION
  );
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_jud_disp_case' AND object_id = OBJECT_ID('dbo.judicial_dispositions'))
  CREATE INDEX ix_jud_disp_case ON dbo.judicial_dispositions (case_id, recorded_at DESC);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_jud_disp_participant' AND object_id = OBJECT_ID('dbo.judicial_dispositions'))
  CREATE INDEX ix_jud_disp_participant ON dbo.judicial_dispositions (participant_id, recorded_at DESC) WHERE participant_id IS NOT NULL;
GO

-- =====================================================================
-- 2. IMMUTABLE PROSECUTION REASSIGNMENT AUDIT LOG (PCPSA 2006)
-- =====================================================================
IF OBJECT_ID('dbo.prosecution_reassignments', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.prosecution_reassignments (
    reassignment_id    INT IDENTITY(1,1) PRIMARY KEY,
    review_id          INT           NOT NULL,
    report_id          INT           NOT NULL,
    from_prosecutor_id INT           NOT NULL,
    to_prosecutor_id   INT           NOT NULL,
    reassigned_by      INT           NOT NULL,
    reason             VARCHAR(500)  NOT NULL,
    reassigned_at      DATETIME2(0)  NOT NULL CONSTRAINT df_pros_reas_at DEFAULT SYSDATETIME(),
    CONSTRAINT chk_pros_reas_diff   CHECK (from_prosecutor_id <> to_prosecutor_id),
    CONSTRAINT chk_pros_reas_reason CHECK (LEN(LTRIM(RTRIM(reason))) >= 5),
    CONSTRAINT fk_pros_reas_review  FOREIGN KEY (review_id)          REFERENCES dbo.prosecution_reviews (review_id) ON DELETE NO ACTION,
    CONSTRAINT fk_pros_reas_report  FOREIGN KEY (report_id)          REFERENCES dbo.final_reports (report_id)       ON DELETE NO ACTION,
    CONSTRAINT fk_pros_reas_from    FOREIGN KEY (from_prosecutor_id) REFERENCES dbo.prosecutors (prosecutor_id)     ON DELETE NO ACTION,
    CONSTRAINT fk_pros_reas_to      FOREIGN KEY (to_prosecutor_id)   REFERENCES dbo.prosecutors (prosecutor_id)     ON DELETE NO ACTION,
    CONSTRAINT fk_pros_reas_by      FOREIGN KEY (reassigned_by)      REFERENCES dbo.officers (officer_id)           ON DELETE NO ACTION
  );
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_pros_reas_review' AND object_id = OBJECT_ID('dbo.prosecution_reassignments'))
  CREATE INDEX ix_pros_reas_review ON dbo.prosecution_reassignments (review_id, reassigned_at DESC);
GO

-- =====================================================================
-- 3. PCPSA 2006 SECTION 9(6) INTERIM REPORT SCRUTINY FIELDS
-- =====================================================================
IF COL_LENGTH('dbo.prosecution_reviews', 'interim_delay_assessment') IS NULL
  ALTER TABLE dbo.prosecution_reviews ADD interim_delay_assessment VARCHAR(45) NULL
    CONSTRAINT chk_pros_rev_interim_assess CHECK (
      interim_delay_assessment IS NULL
      OR interim_delay_assessment IN ('Compelling - Postpone Trial', 'Not Compelling - Commence Trial')
    );
GO
IF COL_LENGTH('dbo.prosecution_reviews', 'interim_delay_reasons') IS NULL
  ALTER TABLE dbo.prosecution_reviews ADD interim_delay_reasons VARCHAR(1000) NULL;
GO
IF COL_LENGTH('dbo.prosecution_reviews', 'court_trial_request') IS NULL
  ALTER TABLE dbo.prosecution_reviews ADD court_trial_request VARCHAR(300) NULL;
GO

-- =====================================================================
-- 4. PUBLIC HOLIDAYS & STATUTORY DEADLINE UNIT (Article 18A Working Days)
-- =====================================================================
IF OBJECT_ID('dbo.public_holidays', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.public_holidays (
    holiday_date DATE         NOT NULL PRIMARY KEY,
    holiday_name VARCHAR(120) NOT NULL,
    province     VARCHAR(50)  NOT NULL CONSTRAINT df_pub_hol_prov   DEFAULT 'Punjab',
    is_active    BIT          NOT NULL CONSTRAINT df_pub_hol_active DEFAULT 1
  );
END;
GO

IF COL_LENGTH('dbo.transfer_standing_boards', 'deadline_unit') IS NULL
  ALTER TABLE dbo.transfer_standing_boards ADD deadline_unit VARCHAR(15) NOT NULL
    CONSTRAINT df_tsb_deadline_unit DEFAULT 'Working Days'
    CONSTRAINT chk_tsb_deadline_unit CHECK (deadline_unit IN ('Working Days', 'Calendar Days'));
GO

-- =====================================================================
-- 5. PERMANENT OVERDUE CUSTODY BREACH AUDIT COLUMNS (CrPC s.61 & s.167)
-- =====================================================================
IF COL_LENGTH('dbo.custody_records', 'had_24h_breach') IS NULL
  ALTER TABLE dbo.custody_records ADD had_24h_breach BIT NOT NULL CONSTRAINT df_custody_had_breach DEFAULT 0;
GO
IF COL_LENGTH('dbo.custody_records', 'breach_hours') IS NULL
  ALTER TABLE dbo.custody_records ADD breach_hours DECIMAL(7,1) NULL
    CONSTRAINT chk_custody_breach_hrs CHECK (breach_hours IS NULL OR breach_hours >= 0);
GO
IF COL_LENGTH('dbo.custody_records', 'breach_flagged_at') IS NULL
  ALTER TABLE dbo.custody_records ADD breach_flagged_at DATETIME2(0) NULL;
GO

IF COL_LENGTH('dbo.custody_remands', 'was_overdue_before_order') IS NULL
  ALTER TABLE dbo.custody_remands ADD was_overdue_before_order BIT NOT NULL CONSTRAINT df_remand_was_overdue DEFAULT 0;
GO
IF COL_LENGTH('dbo.custody_remands', 'overdue_hours_at_order') IS NULL
  ALTER TABLE dbo.custody_remands ADD overdue_hours_at_order DECIMAL(7,1) NULL
    CONSTRAINT chk_remand_overdue_hrs CHECK (overdue_hours_at_order IS NULL OR overdue_hours_at_order >= 0);
GO
