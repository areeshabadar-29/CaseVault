-- 02_police_stations.sql
CREATE TABLE police_stations (
  station_id   INT IDENTITY(1,1) PRIMARY KEY,
  station_name VARCHAR(100) NOT NULL,
  address      VARCHAR(255) NULL,
  phone        VARCHAR(20) NULL,
  CONSTRAINT uq_police_stations_name UNIQUE (station_name)
);
GO