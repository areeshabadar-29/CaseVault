-- 24_legal_sections.sql  (Phase 2)
-- Master list of the sections of law an FIR can charge (for example PPC 379 theft).
CREATE TABLE legal_sections (
  section_id    INT IDENTITY(1,1) PRIMARY KEY,
  law           VARCHAR(10) NOT NULL,
  section_no    VARCHAR(15) NOT NULL,
  offence_title VARCHAR(150) NOT NULL,
  is_cognizable BIT NOT NULL,   -- cognizable: police may register an FIR and investigate without a magistrate's order
  is_bailable   BIT NOT NULL,
  CONSTRAINT chk_legal_sections_law CHECK (law IN ('PPC','CrPC','Other')),
  CONSTRAINT uq_legal_sections UNIQUE (law, section_no)
);
GO
