-- v_cases_needing_cover: open cases whose only active investigator is on leave (rule U34)
CREATE OR ALTER VIEW dbo.v_cases_needing_cover AS
SELECT c.case_id, cs.status_name AS case_status, o.officer_id AS officer_on_leave,
       o.full_name AS officer_name, ca.assignment_type
FROM cases c
JOIN case_statuses cs    ON cs.status_id = c.status_id
JOIN case_assignments ca ON ca.case_id = c.case_id
                        AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE))
JOIN officers o          ON o.officer_id = ca.officer_id AND o.duty_status = 'On Leave'
WHERE cs.status_name <> 'Closed'
  AND NOT EXISTS (
    SELECT 1 FROM case_assignments ca2
    JOIN officers o2 ON o2.officer_id = ca2.officer_id
    WHERE ca2.case_id = c.case_id
      AND (ca2.end_date IS NULL OR ca2.end_date >= CAST(SYSDATETIME() AS DATE))
      AND o2.duty_status = 'Active');
GO

-- v_officer_workload: open cases per officer, split by assignment type (feeds Report 2)
CREATE OR ALTER VIEW dbo.v_officer_workload AS
SELECT o.officer_id, o.full_name, ps.station_id, ps.station_name, o.duty_status,
       COUNT(c.case_id) AS open_cases,
       SUM(CASE WHEN c.case_id IS NOT NULL AND ca.assignment_type = 'Primary' THEN 1 ELSE 0 END) AS primary_cases,
       SUM(CASE WHEN c.case_id IS NOT NULL AND ca.assignment_type = 'Support' THEN 1 ELSE 0 END) AS support_cases,
       SUM(CASE WHEN c.case_id IS NOT NULL AND ca.assignment_type = 'Temporary Cover' THEN 1 ELSE 0 END) AS cover_cases
FROM officers o
JOIN police_stations ps       ON ps.station_id = o.station_id
LEFT JOIN case_assignments ca ON ca.officer_id = o.officer_id
                             AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE))
LEFT JOIN cases c             ON c.case_id = ca.case_id
                             AND c.status_id <> (SELECT status_id FROM case_statuses WHERE status_name = 'Closed')
GROUP BY o.officer_id, o.full_name, ps.station_id, ps.station_name, o.duty_status;
GO

-- v_auditor_activity: role view for the Auditor and r_app. Shows who did what (including
-- post_code and structured JSON old/new snapshots) via ownership chaining while hiding
-- password hashes and allowing DENY SELECT on dbo.audit_logs / dbo.user_accounts.
CREATE OR ALTER VIEW dbo.v_auditor_activity AS
SELECT al.log_id, ua.username, al.action, al.table_name, al.record_id,
       al.post_code, al.old_value, al.new_value, al.logged_at
FROM audit_logs al
LEFT JOIN user_accounts ua ON ua.user_id = al.user_id;
GO