-- Q1 (DISTINCT, IN, LIKE, ORDER BY): which senior ranks exist at each station
SELECT DISTINCT ps.station_name, rk.rank_name
FROM officers o
JOIN ranks rk ON rk.rank_id = o.rank_id
JOIN police_stations ps ON ps.station_id = o.station_id
WHERE rk.rank_name IN ('Superintendent', 'Inspector', 'Sub-Inspector')
  AND ps.station_name LIKE '%Police Station'
ORDER BY ps.station_name, rk.rank_name;
GO

-- Q2 (BETWEEN, CASE, DATEDIFF, date function): leave records this quarter and their state today
SELECT o.full_name, l.from_date, l.to_date,
       DATEDIFF(DAY, l.from_date, l.to_date) + 1 AS days_off,
       CASE WHEN CAST(SYSDATETIME() AS DATE) BETWEEN l.from_date AND l.to_date THEN 'Current'
            WHEN l.to_date < CAST(SYSDATETIME() AS DATE) THEN 'Past'
            ELSE 'Upcoming' END AS leave_state
FROM officer_leaves l
JOIN officers o ON o.officer_id = l.officer_id
WHERE l.from_date BETWEEN '2026-10-01' AND '2026-12-31'
ORDER BY l.from_date;
GO

-- Q3 (RIGHT JOIN, GROUP BY, ORDER BY): every station with the number of officers who are not Active,
-- including stations with none (the RIGHT JOIN keeps them with 0)
SELECT ps.station_name, COUNT(o.officer_id) AS officers_not_active
FROM officers o
RIGHT JOIN police_stations ps ON ps.station_id = o.station_id AND o.duty_status <> 'Active'
GROUP BY ps.station_name
ORDER BY officers_not_active DESC, ps.station_name;
GO

-- Q4 (UNION, TOP, ORDER BY): the 10 most recent events across leave and audit history
SELECT TOP 10 *
FROM (
  SELECT l.from_date AS event_date, CONCAT('Leave: ', o.full_name) AS event
  FROM officer_leaves l JOIN officers o ON o.officer_id = l.officer_id
  UNION
  SELECT CAST(a.logged_at AS DATE), CONCAT('Audit: ', a.action, ' on ', a.table_name)
  FROM audit_logs a
) AS recent
ORDER BY event_date DESC, event;
GO