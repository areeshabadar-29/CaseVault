CREATE OR ALTER VIEW dbo.v_analytics_cases_by_status AS
SELECT cs.status_id AS sort_order, cs.status_name, COUNT(c.case_id) AS case_count
FROM case_statuses cs
LEFT JOIN cases c ON c.status_id = cs.status_id
GROUP BY cs.status_id, cs.status_name;
GO

CREATE OR ALTER VIEW dbo.v_analytics_cases_per_month AS
SELECT CONVERT(VARCHAR(7), opened_at, 120) AS period_month, COUNT(*) AS cases_opened
FROM cases
GROUP BY CONVERT(VARCHAR(7), opened_at, 120);
GO

CREATE OR ALTER VIEW dbo.v_analytics_incidents_by_category AS
SELECT cc.category_name, COUNT(i.incident_id) AS incident_count
FROM crime_categories cc
LEFT JOIN incidents i ON i.category_id = cc.category_id
GROUP BY cc.category_id, cc.category_name;
GO

CREATE OR ALTER VIEW dbo.v_analytics_evidence_by_disposition AS
SELECT disposition_status, COUNT(*) AS item_count
FROM evidence
GROUP BY disposition_status;
GO

-- The station of a case comes from its Original incident (a case has no station column)
CREATE OR ALTER VIEW dbo.v_analytics_cases_by_station AS
SELECT ps.station_name,
       SUM(CASE WHEN cs.status_name <> 'Closed' THEN 1 ELSE 0 END) AS open_cases,
       SUM(CASE WHEN cs.status_name = 'Closed'  THEN 1 ELSE 0 END) AS closed_cases
FROM police_stations ps
LEFT JOIN incidents i       ON i.station_id = ps.station_id
LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
LEFT JOIN cases c           ON c.case_id = ci.case_id
LEFT JOIN case_statuses cs  ON cs.status_id = c.status_id
GROUP BY ps.station_id, ps.station_name;
GO

CREATE OR ALTER VIEW dbo.v_analytics_kpis AS
SELECT
  (SELECT COUNT(*) FROM cases c JOIN case_statuses s ON s.status_id = c.status_id
    WHERE s.status_name <> 'Closed')                          AS open_cases,
  (SELECT COUNT(*) FROM v_unassigned_cases)                   AS unassigned_cases,
  (SELECT COUNT(*) FROM incidents)                            AS total_incidents,
  (SELECT COUNT(*) FROM evidence)                             AS evidence_items,
  (SELECT COUNT(*) FROM officers WHERE duty_status = 'On Leave') AS officers_on_leave;
GO