-- 08_locations.sql
CREATE TABLE locations (
  location_id INT IDENTITY(1,1) PRIMARY KEY,
  area_id     INT NOT NULL,
  address     VARCHAR(255) NOT NULL,
  latitude    DECIMAL(9,6) NULL,
  longitude   DECIMAL(9,6) NULL,
  CONSTRAINT fk_locations_areas FOREIGN KEY (area_id)
    REFERENCES areas (area_id) ON DELETE NO ACTION
);
GO