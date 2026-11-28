-- 22_statements.sql  
CREATE TABLE statements (
  statement_id   INT IDENTITY(1,1) PRIMARY KEY,
  participant_id INT         NOT NULL,
  recorded_by    INT         NOT NULL,
  statement_text NVARCHAR(MAX) NOT NULL,
  recorded_at    DATETIME2   NOT NULL CONSTRAINT df_statements_recorded_at DEFAULT SYSDATETIME(),
  CONSTRAINT chk_statements_text CHECK (LEN(LTRIM(RTRIM(statement_text))) > 0),
  CONSTRAINT fk_statements_case_participants FOREIGN KEY (participant_id)
    REFERENCES case_participants (participant_id) ON DELETE NO ACTION,
  CONSTRAINT fk_statements_officers FOREIGN KEY (recorded_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO