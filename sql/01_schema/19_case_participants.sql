-- 19_case_participants.sql  (level 4)  Owner: Member C
-- The role belongs to the participation, not to the person  (U40, U41).
-- Same person + same case + same role cannot repeat, but one person may be a
-- Victim in case 1 and a Suspect in case 2.
CREATE TABLE case_participants (
  participant_id INT AUTO_INCREMENT PRIMARY KEY,
  case_id        INT NOT NULL,
  person_id      INT NOT NULL,
  role_in_case   ENUM('Complainant','Victim','Witness','Suspect') NOT NULL,
  CONSTRAINT uq_case_participants_person_role UNIQUE (case_id, person_id, role_in_case),
  -- helper key so suspect_details can point at (participant_id, 'Suspect')  (U48)
  CONSTRAINT uq_case_participants_id_role UNIQUE (participant_id, role_in_case),
  CONSTRAINT fk_case_participants_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE RESTRICT,
  CONSTRAINT fk_case_participants_persons FOREIGN KEY (person_id)
    REFERENCES persons (person_id) ON DELETE RESTRICT
) ENGINE=InnoDB;
