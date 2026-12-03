-- 06_officers.sql  (changed in Phase 1: the text column [rank] became rank_id, and reports_to_officer_id was added)
CREATE TABLE officers (
  officer_id           INT IDENTITY(1,1) PRIMARY KEY,
  station_id           INT NOT NULL,
  rank_id              INT NOT NULL,
  reports_to_officer_id INT NULL,
  full_name            VARCHAR(100) NOT NULL,
  badge_number         VARCHAR(20) NOT NULL,
  duty_status          VARCHAR(20) NOT NULL CONSTRAINT df_officers_duty_status DEFAULT 'Active',
  CONSTRAINT uq_officers_badge UNIQUE (badge_number),
  CONSTRAINT chk_officers_duty_status CHECK (duty_status IN ('Active','On Leave','Suspended','Retired')),
  CONSTRAINT chk_officers_not_own_boss CHECK (reports_to_officer_id IS NULL OR reports_to_officer_id <> officer_id),
  CONSTRAINT fk_officers_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION,
  CONSTRAINT fk_officers_ranks FOREIGN KEY (rank_id)
    REFERENCES ranks (rank_id) ON DELETE NO ACTION,
  CONSTRAINT fk_officers_reports_to FOREIGN KEY (reports_to_officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
