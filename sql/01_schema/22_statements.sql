-- 22_statements.sql  (level 5)  Owner: Member C
-- U47: a statement is never edited or deleted; a correction is a NEW row.
-- TEXT (not VARCHAR) because a statement has no fixed maximum length.
CREATE TABLE statements (
  statement_id   INT AUTO_INCREMENT PRIMARY KEY,
  participant_id INT NOT NULL,
  recorded_by    INT NOT NULL,
  statement_text TEXT NOT NULL,
  recorded_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT chk_statements_text CHECK (CHAR_LENGTH(TRIM(statement_text)) > 0),
  CONSTRAINT fk_statements_case_participants FOREIGN KEY (participant_id)
    REFERENCES case_participants (participant_id) ON DELETE RESTRICT,
  CONSTRAINT fk_statements_officers FOREIGN KEY (recorded_by)
    REFERENCES officers (officer_id) ON DELETE RESTRICT
) ENGINE=InnoDB;
