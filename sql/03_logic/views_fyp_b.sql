-- views_fyp_b.sql (FYP Member B — Read-Only Views)
-- Task B1: Public privacy-filtered citizen status tracker view.
-- Strictly hides suspect names, witness s.161 statements, confidential IO diary notes,
-- internal flags, complainant PII, and PIN hashes.
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW dbo.v_citizen_case_tracker AS
SELECT ce.etag_code,
       ps.station_name,
       i.reported_at AS filing_date,
       ist.status_name AS incident_status,
       CASE
         WHEN f.fir_id IS NOT NULL THEN CONCAT(f.fir_no, '/', f.fir_year)
         ELSE NULL
       END AS fir_no,
       cs.status_name AS case_status,
       po.full_name AS assigned_io_name,
       po.rank_name AS assigned_io_rank,
       nh.next_court_hearing_date
FROM dbo.complaint_etags ce
JOIN dbo.incidents i          ON i.incident_id = ce.incident_id
JOIN dbo.police_stations ps   ON ps.station_id = i.station_id
JOIN dbo.incident_statuses ist ON ist.incident_status_id = i.incident_status_id
LEFT JOIN dbo.firs f          ON f.incident_id = i.incident_id
LEFT JOIN dbo.case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
LEFT JOIN dbo.cases c         ON c.case_id = ci.case_id
LEFT JOIN dbo.case_statuses cs ON cs.status_id = c.status_id
OUTER APPLY (
  SELECT TOP 1 o.full_name, rk.rank_name
  FROM dbo.case_assignments a
  JOIN dbo.officers o ON o.officer_id = a.officer_id
  JOIN dbo.ranks rk   ON rk.rank_id = o.rank_id
  WHERE a.case_id = c.case_id
    AND a.assignment_type = 'Primary'
    AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE))
  ORDER BY a.assignment_id DESC
) po
OUTER APPLY (
  SELECT MIN(h.hearing_date) AS next_court_hearing_date
  FROM dbo.court_hearings h
  WHERE h.case_id = c.case_id
    AND h.status = 'Scheduled'
) nh;
GO
