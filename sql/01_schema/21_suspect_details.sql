-- 21_suspect_details.sql 
CREATE TABLE suspect_details (
  participant_id INT         NOT NULL PRIMARY KEY,
  role_in_case   VARCHAR(20) NOT NULL CONSTRAINT df_suspect_details_role DEFAULT 'Suspect',
  alias          VARCHAR(100) NULL,
  suspect_status VARCHAR(20) NOT NULL CONSTRAINT df_suspect_details_status DEFAULT 'Suspected',
  CONSTRAINT chk_suspect_details_role CHECK (role_in_case = 'Suspect'),
  CONSTRAINT chk_suspect_details_status CHECK (suspect_status IN ('Suspected','Arrested','Released','Cleared','Charged')),
  CONSTRAINT fk_suspect_details_case_participants FOREIGN KEY (participant_id, role_in_case)
    REFERENCES case_participants (participant_id, role_in_case) ON DELETE NO ACTION
);
GO