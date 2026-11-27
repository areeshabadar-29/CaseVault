-- 18_incident_participants.sql  
CREATE TABLE incident_participants (
  incident_participant_id INT IDENTITY(1,1) PRIMARY KEY,
  incident_id             INT         NOT NULL,
  person_id               INT         NOT NULL,
  role_in_incident        VARCHAR(20) NOT NULL,
  CONSTRAINT chk_incident_participants_role CHECK (role_in_incident IN ('Complainant','Victim','Witness','Suspect')),
  CONSTRAINT uq_incident_participants_person_role UNIQUE (incident_id, person_id, role_in_incident),
  CONSTRAINT fk_incident_participants_incidents FOREIGN KEY (incident_id)
    REFERENCES incidents (incident_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incident_participants_persons FOREIGN KEY (person_id)
    REFERENCES persons (person_id) ON DELETE NO ACTION
);
GO