-- 06_officers.sql
CREATE TABLE officers (
  officer_id   INT IDENTITY(1,1) PRIMARY KEY,
  station_id   INT NOT NULL,
  full_name    VARCHAR(100) NOT NULL,
  badge_number VARCHAR(20) NOT NULL,
  [rank]       VARCHAR(50) NOT NULL,
  duty_status  VARCHAR(20) NOT NULL CONSTRAINT df_officers_duty_status DEFAULT 'Active',
  CONSTRAINT uq_officers_badge UNIQUE (badge_number),
  CONSTRAINT chk_officers_duty_status CHECK (duty_status IN ('Active','On Leave','Suspended','Retired')),
  CONSTRAINT fk_officers_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION
);
GO