-- 40_ai_section_keywords.sql (FYP Member B — Task B5: Human-in-the-Loop AI PPC Legal Section Recommender)
-- Maps each row in dbo.legal_sections to English & Roman-Urdu crime phrases with deterministic weights
-- so the advisory recommender works 100% offline during viva and keeps the human SHO in charge.
-- Idempotent: safe to re-run via build_all.sql anytime.
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('dbo.legal_section_keywords', 'U') IS NULL
BEGIN
  CREATE TABLE dbo.legal_section_keywords (
    keyword_id   INT IDENTITY(1,1) PRIMARY KEY,
    section_id   INT          NOT NULL,
    keyword_term VARCHAR(80)  NOT NULL,
    language_tag VARCHAR(20)  NOT NULL CONSTRAINT df_lsk_lang   DEFAULT 'English',
    weight       DECIMAL(4,2) NOT NULL CONSTRAINT df_lsk_weight DEFAULT 1.00,
    CONSTRAINT chk_lsk_term   CHECK (LEN(LTRIM(RTRIM(keyword_term))) >= 2),
    CONSTRAINT chk_lsk_lang   CHECK (language_tag IN ('English', 'Roman-Urdu', 'Both')),
    CONSTRAINT chk_lsk_weight CHECK (weight > 0 AND weight <= 10.00),
    CONSTRAINT uq_lsk_section_term UNIQUE (section_id, keyword_term),
    CONSTRAINT fk_lsk_section FOREIGN KEY (section_id)
      REFERENCES dbo.legal_sections (section_id) ON DELETE NO ACTION
  );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_lsk_section' AND object_id = OBJECT_ID('dbo.legal_section_keywords'))
  CREATE NONCLUSTERED INDEX ix_lsk_section ON dbo.legal_section_keywords (section_id);
GO
