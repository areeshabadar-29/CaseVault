-- 25_firs.sql  (Phase 2)
-- First Information Report. One FIR per incident; the number is unique per station per year (like 142/2026).
-- Only a cognizable offence gets an FIR, so there is no is_cognizable column here: it is read from the sections.
SET QUOTED_IDENTIFIER ON;
GO
CREATE TABLE firs (
  fir_id        INT IDENTITY(1,1) PRIMARY KEY,
  station_id    INT NOT NULL,
  incident_id   INT NOT NULL,
  registered_by INT NOT NULL,
  fir_no        INT NOT NULL,
  registered_at DATETIME2(0) NOT NULL CONSTRAINT df_firs_registered_at DEFAULT SYSDATETIME(),
  fir_year      AS YEAR(registered_at) PERSISTED,      -- calculated, so it can never disagree with the date
  delay_reason  VARCHAR(300) NULL,                     -- why the report came late, if it did
  narrative     VARCHAR(1000) NOT NULL,
  CONSTRAINT chk_firs_no CHECK (fir_no > 0),
  CONSTRAINT uq_firs_incident UNIQUE (incident_id),
  CONSTRAINT uq_firs_number UNIQUE (station_id, fir_year, fir_no),
  CONSTRAINT fk_firs_police_stations FOREIGN KEY (station_id)
    REFERENCES police_stations (station_id) ON DELETE NO ACTION,
  CONSTRAINT fk_firs_incidents FOREIGN KEY (incident_id)
    REFERENCES incidents (incident_id) ON DELETE NO ACTION,
  CONSTRAINT fk_firs_officers FOREIGN KEY (registered_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
