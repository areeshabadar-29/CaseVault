-- =====================================================================
-- queries_b.sql  (Member B)  -  run in the casevault database, one query at a time (select it, F5)
-- Q1 self-join | Q2 GROUP BY + HAVING | Q3 subquery | Q4 EXISTS / NOT EXISTS | Q5 window function | Q6 CTE
-- Each has a short "why" for the viva.
-- =====================================================================
USE casevault;
GO

-- ---------------------------------------------------------------------
-- Q1 SELF-JOIN: pairs of incidents reported at the same location.
-- Why: the same table (incidents) is joined to itself; i1.incident_id < i2.incident_id lists each pair once
--      and never pairs an incident with itself. SHOs and SDPOs use this to spot repeat problem places.
-- ---------------------------------------------------------------------
SELECT i1.incident_id AS incident_1,
       i2.incident_id AS incident_2,
       l.address,
       cc1.category_name AS category_1,
       cc2.category_name AS category_2,
       ABS(DATEDIFF(DAY, i1.occurred_at, i2.occurred_at)) AS days_apart
FROM incidents i1
JOIN incidents i2         ON i2.location_id = i1.location_id
                         AND i2.incident_id > i1.incident_id
JOIN locations l          ON l.location_id = i1.location_id
JOIN crime_categories cc1 ON cc1.category_id = i1.category_id
JOIN crime_categories cc2 ON cc2.category_id = i2.category_id
ORDER BY l.address, i1.incident_id;
GO

-- ---------------------------------------------------------------------
-- Q2 GROUP BY + HAVING: station and crime category combinations with at least 2 incidents.
-- Why: WHERE filters rows BEFORE grouping; HAVING filters the groups AFTER counting, which is the only
--      place a COUNT can be tested. COUNT(c.case_id) counts only incidents that became a case.
-- ---------------------------------------------------------------------
SELECT ps.station_name,
       cc.category_name,
       COUNT(i.incident_id)  AS incidents_reported,
       COUNT(ci.case_id)     AS became_cases
FROM incidents i
JOIN police_stations ps  ON ps.station_id = i.station_id
JOIN crime_categories cc ON cc.category_id = i.category_id
LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
GROUP BY ps.station_name, cc.category_name
HAVING COUNT(i.incident_id) >= 2
ORDER BY incidents_reported DESC, ps.station_name;
GO

-- ---------------------------------------------------------------------
-- Q3 SUBQUERY: cases with more investigation updates than the average case.
-- Why: the inner SELECT works out the average once (a scalar subquery); the outer query compares each
--      case's count with it. The average is not hard-coded, so it stays right as data grows.
-- ---------------------------------------------------------------------
SELECT u.case_id,
       COUNT(*) AS update_count,
       (SELECT AVG(x.cnt * 1.0)
        FROM (SELECT COUNT(*) AS cnt FROM investigation_updates GROUP BY case_id) AS x) AS average_updates
FROM investigation_updates u
GROUP BY u.case_id
HAVING COUNT(*) > (SELECT AVG(x.cnt * 1.0)
                   FROM (SELECT COUNT(*) AS cnt FROM investigation_updates GROUP BY case_id) AS x)
ORDER BY update_count DESC;
GO

-- ---------------------------------------------------------------------
-- Q4a EXISTS: cases that received at least one duplicate report.
-- Why: EXISTS only asks "is there a matching row?" and stops at the first one. It does not multiply the
--      case rows when a case has several duplicates (a JOIN would).
-- ---------------------------------------------------------------------
SELECT c.case_id, cs.status_name, c.opened_at
FROM cases c
JOIN case_statuses cs ON cs.status_id = c.status_id
WHERE EXISTS (SELECT 1 FROM case_incidents ci
              WHERE ci.case_id = c.case_id AND ci.link_type = 'Duplicate Report')
ORDER BY c.case_id;
GO

-- Q4b NOT EXISTS: Active officers with no current assignment (available to take a case).
SELECT o.officer_id, o.full_name, rk.rank_name, ps.station_name
FROM officers o
JOIN ranks rk ON rk.rank_id = o.rank_id
JOIN police_stations ps ON ps.station_id = o.station_id
WHERE o.duty_status = 'Active'
  AND NOT EXISTS (SELECT 1 FROM case_assignments ca
                  WHERE ca.officer_id = o.officer_id
                    AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE)))
ORDER BY ps.station_name, o.full_name;
GO

-- ---------------------------------------------------------------------
-- Q5 WINDOW FUNCTION: each case's updates numbered in order, with the gap since the previous update.
-- Why: ROW_NUMBER and LAG look at neighbouring rows WITHOUT collapsing them (GROUP BY would). PARTITION BY
--      restarts the numbering for every case; ORDER BY sets the order inside it.
-- ---------------------------------------------------------------------
SELECT u.case_id,
       ROW_NUMBER() OVER (PARTITION BY u.case_id ORDER BY u.updated_at) AS step_no,
       u.updated_at,
       DATEDIFF(HOUR, LAG(u.updated_at) OVER (PARTITION BY u.case_id ORDER BY u.updated_at), u.updated_at) AS hours_since_previous,
       COUNT(*) OVER (PARTITION BY u.case_id) AS updates_in_case,
       LEFT(u.update_note, 60) AS note
FROM investigation_updates u
ORDER BY u.case_id, step_no;
GO

-- ---------------------------------------------------------------------
-- Q6 CTE: how many days each case waited for its first assignment.
-- Why: the CTE gives the "first assignment per case" step a name, so the final SELECT reads in plain order.
--      LEFT JOIN keeps cases that were never assigned (NULL days).
-- ---------------------------------------------------------------------
WITH first_assignment AS (
  SELECT case_id, MIN(start_date) AS first_assigned
  FROM case_assignments
  GROUP BY case_id
)
SELECT c.case_id,
       cs.status_name,
       c.opened_at,
       fa.first_assigned,
       DATEDIFF(DAY, CAST(c.opened_at AS DATE), fa.first_assigned) AS days_to_first_assignment
FROM cases c
JOIN case_statuses cs          ON cs.status_id = c.status_id
LEFT JOIN first_assignment fa  ON fa.case_id = c.case_id
ORDER BY days_to_first_assignment DESC, c.case_id;
GO

-- ---------------------------------------------------------------------
-- Q6b RECURSIVE CTE (bonus): every case connected to case 1 through related-case links, directly or via others.
-- Why: a recursive CTE repeats its second SELECT until no new cases appear. The relationship is stored once
--      (smaller id first), so both directions are unioned. Depth stops cycles, MAXRECURSION is a safety limit.
-- ---------------------------------------------------------------------
WITH links AS (
  SELECT case_id_1 AS a, case_id_2 AS b FROM case_relationships WHERE relationship_status <> 'Disproved'
  UNION ALL
  SELECT case_id_2, case_id_1 FROM case_relationships WHERE relationship_status <> 'Disproved'
),
network AS (
  SELECT CAST(1 AS INT) AS case_id, 0 AS depth
  UNION ALL
  SELECT l.b, n.depth + 1
  FROM network n
  JOIN links l ON l.a = n.case_id
  WHERE n.depth < 5
)
SELECT case_id, MIN(depth) AS steps_from_case_1
FROM network
GROUP BY case_id
ORDER BY steps_from_case_1, case_id
OPTION (MAXRECURSION 10);
GO

-- ---------------------------------------------------------------------
-- Q1b SELF-JOIN (taskbook version): each duplicate incident joined to its ORIGINAL incident.
-- Why: duplicate_of_incident_id points back into the same table, so incidents is joined to itself:
--      d is the duplicate, o is the original. An INNER JOIN lists only incidents that are duplicates.
-- ---------------------------------------------------------------------
SELECT d.incident_id AS duplicate_incident,
       o.incident_id AS original_incident,
       d.reported_at AS duplicate_reported_at,
       o.reported_at AS original_reported_at,
       DATEDIFF(HOUR, o.reported_at, d.reported_at) AS hours_later,
       d.review_reason
FROM incidents d
JOIN incidents o ON o.incident_id = d.duplicate_of_incident_id
ORDER BY d.incident_id;
GO

-- ---------------------------------------------------------------------
-- Q5b WINDOW FUNCTION (taskbook version): rank officers by the number of cases they closed as Primary.
-- Why: RANK() orders officers by their count without collapsing rows, and gives equal officers the same
--      rank (ties), leaving a gap after them. LEFT JOINs keep officers with zero closed cases (rank last).
-- ---------------------------------------------------------------------
SELECT o.officer_id,
       o.full_name,
       COUNT(DISTINCT c.case_id) AS cases_closed,
       RANK() OVER (ORDER BY COUNT(DISTINCT c.case_id) DESC) AS rank_no
FROM officers o
LEFT JOIN case_assignments ca ON ca.officer_id = o.officer_id AND ca.assignment_type = 'Primary'
LEFT JOIN cases c             ON c.case_id = ca.case_id AND c.status_id = 5
GROUP BY o.officer_id, o.full_name
ORDER BY rank_no, o.full_name;
GO
