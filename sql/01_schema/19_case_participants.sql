-- 19_case_participants.sql 
CREATE TABLE case_participants (
  participant_id INT IDENTITY(1,1) PRIMARY KEY,
  case_id        INT         NOT NULL,
  person_id      INT         NOT NULL,
  role_in_case   VARCHAR(20) NOT NULL,
  CONSTRAINT chk_case_participants_role CHECK (role_in_case IN ('Complainant','Victim','Witness','Suspect')),
  CONSTRAINT uq_case_participants_person_role UNIQUE (case_id, person_id, role_in_case),
  CONSTRAINT uq_case_participants_id_role UNIQUE (participant_id, role_in_case),
  CONSTRAINT fk_case_participants_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_participants_persons FOREIGN KEY (person_id)
    REFERENCES persons (person_id) ON DELETE NO ACTION
);
GO