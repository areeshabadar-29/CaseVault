-- 14_case_incidents.sql
-- Junction table: many incidents (reports) can feed one case.
SET QUOTED_IDENTIFIER ON;
GO

CREATE TABLE case_incidents (
  case_id     INT NOT NULL,
  incident_id INT NOT NULL,
  link_type   VARCHAR(20) NOT NULL,
  CONSTRAINT pk_case_incidents PRIMARY KEY (case_id, incident_id),
  CONSTRAINT chk_case_incidents_link_type CHECK (link_type IN ('Original','Duplicate Report')),
  CONSTRAINT fk_case_incidents_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_incidents_incidents FOREIGN KEY (incident_id)
    REFERENCES incidents (incident_id) ON DELETE NO ACTION
);
GO
-- Every case has exactly one Original incident (U30 uses it to find the station)
CREATE UNIQUE INDEX uq_case_incidents_one_original
  ON case_incidents (case_id)
  WHERE link_type = 'Original';
GO
