-- views_phase1_permissions.sql (Phase 1 — Operations Command Summary-Only Case View)
-- Exposes ONLY case_id, station, status, offence/category, and opened_at (plus territorial scope IDs).
-- Strictly excludes person/officer names, statements, evidence, diary notes, and FIR narratives.
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW dbo.v_case_summary AS
SELECT c.case_id,
       ps.station_id,
       ps.station_name,
       sd.sub_division_id,
       sd.sub_division_name,
       sd.district_id,
       c.status_id,
       cs.status_name,
       cc.category_id,
       cc.category_name,
       c.opened_at
FROM dbo.cases c
JOIN dbo.case_statuses cs ON cs.status_id = c.status_id
OUTER APPLY (
  SELECT TOP 1 i.station_id, i.category_id
  FROM dbo.case_incidents ci
  JOIN dbo.incidents i ON i.incident_id = ci.incident_id
  WHERE ci.case_id = c.case_id
  ORDER BY CASE WHEN ci.link_type = 'Original' THEN 0 ELSE 1 END, i.incident_id
) orig
JOIN dbo.police_stations ps    ON ps.station_id = orig.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
JOIN dbo.crime_categories cc   ON cc.category_id = orig.category_id;
GO
