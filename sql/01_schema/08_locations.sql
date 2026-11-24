CREATE TABLE locations (
  location_id  INT AUTO_INCREMENT PRIMARY KEY,
  area_id      INT NOT NULL,
  address_line VARCHAR(255) NOT NULL,
  latitude     DECIMAL(9,6) NULL,
  longitude    DECIMAL(9,6) NULL,
  CONSTRAINT fk_locations_areas FOREIGN KEY (area_id)
    REFERENCES areas (area_id) ON DELETE RESTRICT
) ENGINE=InnoDB;