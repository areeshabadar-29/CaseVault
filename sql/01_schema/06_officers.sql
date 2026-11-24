CREATE TABLE officers (
  officer_id   INT AUTO_INCREMENT PRIMARY KEY,
  full_name    VARCHAR(100) NOT NULL,
  badge_number VARCHAR(20) NOT NULL,
  officer_rank VARCHAR(50) NOT NULL,
  duty_status  ENUM('Active','On Leave','Suspended','Retired') NOT NULL DEFAULT 'Active',
  station_id   INT NOT NULL,
  CONSTRAINT uq_officers_badge UNIQUE (badge_number),
  CONSTRAINT fk_officers_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE RESTRICT
) ENGINE=InnoDB;