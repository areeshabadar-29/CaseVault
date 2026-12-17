-- 21_seed_fyp_b.sql (FYP Member B — Seed Data)
-- Task B1: Idempotent E-Tag seed for all existing Lahore incidents.
-- Format: LHR-<STATION_3CHAR>-<YEAR>-<6-DIGIT-INCIDENT-ID> (e.g., LHR-GLB-2026-000001).
-- Seeded 6-digit PINs are deterministic for demo/test verification: 100000 + incident_id
-- (e.g. Incident 1 -> E-Tag LHR-GLB-2026-000001, PIN 100001, Complainant CNIC last 4: 0011).
-- Only the SHA-256 hex digest is stored in pin_hash; plaintext PINs are never persisted.
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO dbo.complaint_etags (incident_id, etag_code, pin_hash, issued_at, issued_by)
SELECT i.incident_id,
       CONCAT(
         'LHR-',
         CASE i.station_id
           WHEN 1  THEN 'GLB'
           WHEN 2  THEN 'MDT'
           WHEN 3  THEN 'ANR'
           WHEN 4  THEN 'DHA'
           WHEN 5  THEN 'JHT'
           WHEN 6  THEN 'IQB'
           WHEN 7  THEN 'SHL'
           WHEN 8  THEN 'CNT'
           WHEN 9  THEN 'RVR'
           WHEN 10 THEN 'TWP'
           ELSE UPPER(LEFT(REPLACE(ps.station_name, ' ', ''), 3))
         END,
         '-',
         YEAR(i.reported_at),
         '-',
         RIGHT('000000' + CAST(i.incident_id AS VARCHAR(10)), 6)
       ) AS etag_code,
       CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', RIGHT('000000' + CAST(100000 + (i.incident_id % 899999) AS VARCHAR(10)), 6)), 2) AS pin_hash,
       i.reported_at AS issued_at,
       i.reported_by AS issued_by
FROM dbo.incidents i
JOIN dbo.police_stations ps ON ps.station_id = i.station_id
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.complaint_etags ce WHERE ce.incident_id = i.incident_id
);
GO
