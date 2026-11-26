-- 05_incident_statuses.sql
CREATE TABLE incident_statuses (
  incident_status_id INT IDENTITY(1,1) PRIMARY KEY,
  status_name        VARCHAR(40) NOT NULL,
  CONSTRAINT uq_incident_statuses_name UNIQUE (status_name)
);
GO