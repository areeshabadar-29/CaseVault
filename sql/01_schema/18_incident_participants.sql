-- 18_incident_participants.sql  (level 4)  Owner: Member C
-- U45: a person's involvement is kept at incident level, before any case exists.
CREATE TABLE incident_participants (
  incident_participant_id INT AUTO_INCREMENT PRIMARY KEY,
  incident_id             INT NOT NULL,
  person_id               INT NOT NULL,
  role_in_incident        ENUM('Complainant','Victim','Witness','Suspect') NOT NULL,
  CONSTRAINT uq_incident_participants_person_role UNIQUE (incident_id, person_id, role_in_incident),
  CONSTRAINT fk_incident_participants_incidents FOREIGN KEY (incident_id)
    REFERENCES incidents (incident_id) ON DELETE RESTRICT,
  CONSTRAINT fk_incident_participants_persons FOREIGN KEY (person_id)
    REFERENCES persons (person_id) ON DELETE RESTRICT
) ENGINE=InnoDB;
