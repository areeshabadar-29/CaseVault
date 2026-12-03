-- 26_fir_sections.sql  (Phase 2)  The sections charged in each FIR (an FIR can charge several).
CREATE TABLE fir_sections (
  fir_id     INT NOT NULL,
  section_id INT NOT NULL,
  CONSTRAINT pk_fir_sections PRIMARY KEY (fir_id, section_id),
  CONSTRAINT fk_fir_sections_firs FOREIGN KEY (fir_id)
    REFERENCES firs (fir_id) ON DELETE NO ACTION,
  CONSTRAINT fk_fir_sections_legal_sections FOREIGN KEY (section_id)
    REFERENCES legal_sections (section_id) ON DELETE NO ACTION
);
GO
