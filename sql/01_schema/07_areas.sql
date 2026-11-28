-- 07_areas.sql
CREATE TABLE areas (
  area_id    INT IDENTITY(1,1) PRIMARY KEY,
  area_name  VARCHAR(100) NOT NULL,
  station_id INT NOT NULL,
  CONSTRAINT uq_areas_name UNIQUE (area_name),
  CONSTRAINT fk_areas_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION
);
GO