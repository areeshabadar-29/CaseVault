-- 12_incidents.sql
-- An incident is a raw report. It is NOT a case (a supervisor decides that).
SET QUOTED_IDENTIFIER ON;
GO

CREATE TABLE incidents (
  incident_id              INT IDENTITY(1,1) PRIMARY KEY,
  category_id              INT NOT NULL,
  location_id              INT NOT NULL,
  station_id               INT NOT NULL,
  incident_status_id       INT NOT NULL,
  reported_by              INT NOT NULL,
  complainant_id           INT NULL,          -- U12: unknown / anonymous complainant allowed
  reviewed_by              INT NULL,
  duplicate_of_incident_id INT NULL,          -- self-reference to the original report
  occurred_at              DATETIME2(0) NOT NULL,
  reported_at              DATETIME2(0) NOT NULL CONSTRAINT df_incidents_reported_at DEFAULT SYSDATETIME(),
  review_reason            VARCHAR(500) NULL,
  reviewed_at              DATETIME2(0) NULL,
  -- U13: a crime cannot occur after it was reported
  CONSTRAINT chk_incidents_dates CHECK (occurred_at <= reported_at),
  -- U4: an incident cannot be a duplicate of itself
  CONSTRAINT chk_incidents_not_self_duplicate CHECK (duplicate_of_incident_id IS NULL OR duplicate_of_incident_id <> incident_id),
  -- reviewer and review time are recorded together or not at all
  CONSTRAINT chk_incidents_review_pair CHECK (
    (reviewed_by IS NULL AND reviewed_at IS NULL) OR (reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL)),
  CONSTRAINT fk_incidents_crime_categories FOREIGN KEY (category_id)
    REFERENCES crime_categories (category_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_locations FOREIGN KEY (location_id)
    REFERENCES locations (location_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_incident_statuses FOREIGN KEY (incident_status_id)
    REFERENCES incident_statuses (incident_status_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_reporter FOREIGN KEY (reported_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_persons FOREIGN KEY (complainant_id)
    REFERENCES persons (person_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_reviewer FOREIGN KEY (reviewed_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_incidents_original FOREIGN KEY (duplicate_of_incident_id)
    REFERENCES incidents (incident_id) ON DELETE NO ACTION
);
GO
