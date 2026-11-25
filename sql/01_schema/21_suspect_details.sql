-- 21_suspect_details.sql  (level 5)  Owner: Member C
-- One-to-one with case_participants: participant_id is PRIMARY KEY and FOREIGN KEY.
-- U48: only a participant whose role is Suspect can have a row. role_in_case is a
-- guard column: it must be 'Suspect' and the composite FK forces it to match the
-- participant's real role, so a Victim or Witness is rejected by the database.
CREATE TABLE suspect_details (
  participant_id INT PRIMARY KEY,
  role_in_case   ENUM('Complainant','Victim','Witness','Suspect') NOT NULL DEFAULT 'Suspect',
  alias          VARCHAR(100) NULL,
  suspect_status ENUM('Suspected','Arrested','Released','Cleared','Charged')
                 NOT NULL DEFAULT 'Suspected',
  CONSTRAINT chk_suspect_details_role CHECK (role_in_case = 'Suspect'),
  CONSTRAINT fk_suspect_details_case_participants FOREIGN KEY (participant_id, role_in_case)
    REFERENCES case_participants (participant_id, role_in_case) ON DELETE RESTRICT
) ENGINE=InnoDB;
