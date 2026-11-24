CREATE TABLE incident_statuses (
  incident_status_id INT AUTO_INCREMENT PRIMARY KEY,
  status_name        VARCHAR(40) NOT NULL,
  CONSTRAINT uq_incident_statuses_name UNIQUE (status_name)
) ENGINE=InnoDB;