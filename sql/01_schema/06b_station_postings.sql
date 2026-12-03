-- 06b_station_postings.sql  (Phase 1)
-- Which officer holds which post (SHO, Investigation Officer ...) at a station, and for how long.
-- SHO is a post, not a rank: an Inspector or Sub-Inspector is usually posted as SHO.
CREATE TABLE station_postings (
  posting_id INT IDENTITY(1,1) PRIMARY KEY,
  officer_id INT NOT NULL,
  station_id INT NOT NULL,
  post       VARCHAR(30) NOT NULL,
  from_date  DATE NOT NULL,
  to_date    DATE NULL,
  CONSTRAINT chk_station_postings_post CHECK (post IN ('SHO','Investigation Officer','Muharrir','Duty Officer')),
  CONSTRAINT chk_station_postings_dates CHECK (to_date IS NULL OR to_date >= from_date),
  CONSTRAINT fk_station_postings_officers FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_station_postings_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION
);
-- A station can have only one current SHO (current = no end date).
CREATE UNIQUE INDEX ux_station_postings_one_current_sho
  ON station_postings (station_id) WHERE post = 'SHO' AND to_date IS NULL;
GO
