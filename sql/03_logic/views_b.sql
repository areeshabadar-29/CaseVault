-- =====================================================================
-- views_b.sql  (Member B)
-- A case has no station column: its station is the station of its Original incident.
-- Views cannot carry ORDER BY, so sort when you SELECT from them.
-- =====================================================================

-- v_open_cases_by_station: how many cases are open at each station, per status (feeds dashboards)
CREATE OR ALTER VIEW dbo.v_open_cases_by_station AS
SELECT ps.station_id,
       ps.station_name,
       cs.status_name,
       COUNT(*)           AS open_cases,
       MIN(c.opened_at)   AS oldest_opened_at
FROM cases c
JOIN case_statuses cs    ON cs.status_id = c.status_id
JOIN case_incidents ci   ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN incidents i         ON i.incident_id = ci.incident_id
JOIN police_stations ps  ON ps.station_id = i.station_id
WHERE cs.status_name <> 'Closed'
GROUP BY ps.station_id, ps.station_name, cs.status_name;
GO

-- v_case_timeline: everything that happened on a case, one row per event.
-- Use:  SELECT * FROM v_case_timeline WHERE case_id = 1 ORDER BY event_time;
CREATE OR ALTER VIEW dbo.v_case_timeline AS
SELECT c.case_id,
       c.opened_at                            AS event_time,
       CAST('Case opened' AS VARCHAR(20))     AS event_type,
       c.created_by                           AS officer_id,
       a.full_name                            AS officer_name,
       CAST('Case opened' AS VARCHAR(1200))   AS description
FROM cases c
JOIN officers a ON a.officer_id = c.created_by

UNION ALL
SELECT u.case_id, u.updated_at, CAST('Update' AS VARCHAR(20)), u.officer_id, a.full_name,
       CAST(CASE WHEN u.new_status_id IS NOT NULL
                 THEN CONCAT('[', ISNULL(os.status_name, 'new'), ' -> ', ns.status_name, '] ')
                 ELSE '' END + u.update_note AS VARCHAR(1200))
FROM investigation_updates u
JOIN officers a             ON a.officer_id = u.officer_id
LEFT JOIN case_statuses os  ON os.status_id = u.old_status_id
LEFT JOIN case_statuses ns  ON ns.status_id = u.new_status_id

UNION ALL
SELECT ca.case_id, CAST(ca.start_date AS DATETIME2(0)), CAST('Assignment' AS VARCHAR(20)), ca.assigned_by, a.full_name,
       CAST(CONCAT(ca.assignment_type, ': ', o.full_name,
                   CASE WHEN ca.end_date IS NOT NULL THEN CONCAT(' (until ', CONVERT(VARCHAR(10), ca.end_date, 23), ')') ELSE '' END)
            AS VARCHAR(1200))
FROM case_assignments ca
JOIN officers o ON o.officer_id = ca.officer_id
JOIN officers a ON a.officer_id = ca.assigned_by

UNION ALL
SELECT ci.case_id, i.reported_at, CAST('Incident linked' AS VARCHAR(20)), NULL, CAST(NULL AS VARCHAR(100)),
       CAST(CONCAT(ci.link_type, ' report: incident ', i.incident_id) AS VARCHAR(1200))
FROM case_incidents ci
JOIN incidents i ON i.incident_id = ci.incident_id

UNION ALL
SELECT c.case_id, c.closed_at, CAST('Case closed' AS VARCHAR(20)), NULL, CAST(NULL AS VARCHAR(100)),
       CAST(CONCAT('Closed: ', c.closure_outcome) AS VARCHAR(1200))
FROM cases c
WHERE c.closed_at IS NOT NULL;
GO

-- v_unassigned_cases: open cases with no active Primary investigator, oldest waiting first when sorted by days_waiting
CREATE OR ALTER VIEW dbo.v_unassigned_cases AS
SELECT c.case_id,
       cs.status_name AS case_status,
       ps.station_name,
       cc.category_name,
       c.opened_at,
       DATEDIFF(DAY, c.opened_at, SYSDATETIME()) AS days_waiting,
       ci.incident_id AS original_incident_id
FROM cases c
JOIN case_statuses cs    ON cs.status_id = c.status_id
JOIN case_incidents ci   ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN incidents i         ON i.incident_id = ci.incident_id
JOIN police_stations ps  ON ps.station_id = i.station_id
JOIN crime_categories cc ON cc.category_id = i.category_id
WHERE cs.status_name <> 'Closed'
  AND NOT EXISTS (
    SELECT 1 FROM case_assignments ca
    WHERE ca.case_id = c.case_id
      AND ca.assignment_type = 'Primary'
      AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE)));
GO

-- v_similar_incident_candidates (U10): pairs of incidents a supervisor may want to compare.
-- It only SUGGESTS (flagged, never merged). Nothing is marked or changed (the supervisor decides).
-- A pair shows up when both are the same crime category, happened within 3 days of each other, and either
-- they are in the same AREA, or the same complainant reported both (U11: stations may differ).
-- Pairs already decided (one is marked a duplicate of the other), pairs in the same case, and
-- Invalid reports are left out.
CREATE OR ALTER VIEW dbo.v_similar_incident_candidates AS
SELECT i1.incident_id AS incident_1,
       i2.incident_id AS incident_2,
       cc.category_name,
       i1.occurred_at AS occurred_at_1,
       i2.occurred_at AS occurred_at_2,
       ABS(DATEDIFF(DAY, i1.occurred_at, i2.occurred_at)) AS days_apart,
       CASE WHEN i1.complainant_id IS NOT NULL AND i1.complainant_id = i2.complainant_id THEN 1 ELSE 0 END AS same_complainant,
       CASE WHEN l1.area_id = l2.area_id THEN 1 ELSE 0 END AS same_area,
       CASE WHEN i1.location_id = i2.location_id THEN 1 ELSE 0 END AS same_location,
       CASE WHEN i1.station_id  = i2.station_id  THEN 1 ELSE 0 END AS same_station
FROM incidents i1
JOIN incidents i2        ON i2.incident_id > i1.incident_id
                        AND i2.category_id = i1.category_id
                        AND ABS(DATEDIFF(DAY, i1.occurred_at, i2.occurred_at)) <= 3
JOIN locations l1        ON l1.location_id = i1.location_id
JOIN locations l2        ON l2.location_id = i2.location_id
JOIN crime_categories cc ON cc.category_id = i1.category_id
WHERE (   (i1.complainant_id IS NOT NULL AND i1.complainant_id = i2.complainant_id)
       OR l1.area_id = l2.area_id)
  AND i1.incident_status_id <> 6 AND i2.incident_status_id <> 6
  AND ISNULL(i1.duplicate_of_incident_id, 0) <> i2.incident_id
  AND ISNULL(i2.duplicate_of_incident_id, 0) <> i1.incident_id
  AND NOT EXISTS (SELECT 1 FROM case_incidents x
                  JOIN case_incidents y ON y.case_id = x.case_id
                  WHERE x.incident_id = i1.incident_id AND y.incident_id = i2.incident_id);
GO
