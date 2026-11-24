CREATE TABLE police_stations (
  station_id   INT AUTO_INCREMENT PRIMARY KEY,
  station_name VARCHAR(100) NOT NULL,
  address      VARCHAR(255) NULL,
  phone        VARCHAR(20) NULL,
  CONSTRAINT uq_police_stations_name UNIQUE (station_name)
) ENGINE=InnoDB;
