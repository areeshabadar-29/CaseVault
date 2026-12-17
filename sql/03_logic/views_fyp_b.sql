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

-- Task B2: Article 18-A Police Order 2002 — Change of Investigation Board View
CREATE OR ALTER VIEW dbo.v_investigation_transfers AS
SELECT t.transfer_id,
       t.case_id,
       t.transfer_number,
       t.board_level,
       t.requested_by_party,
       t.reason,
       t.from_officer_id,
       fo.full_name  AS from_officer_name,
       frk.short_code AS from_officer_rank,
       t.to_officer_id,
       tio.full_name  AS to_officer_name,
       trk.short_code AS to_officer_rank,
       t.status,
       t.requested_by,
       reqo.full_name AS requested_by_name,
       t.requested_at,
       t.decided_by,
       deco.full_name AS decided_by_name,
       drk.short_code AS decided_by_rank,
       t.decided_at,
       t.decision_note,
       co.fir_label,
       co.category_name,
       co.priority,
       co.status_name AS case_status,
       co.station_id,
       co.station_name,
       co.sub_division_id,
       co.sub_division_name,
       co.district_id
FROM dbo.investigation_transfers t
JOIN dbo.v_case_overview co    ON co.case_id = t.case_id
LEFT JOIN dbo.officers fo      ON fo.officer_id = t.from_officer_id
LEFT JOIN dbo.ranks frk        ON frk.rank_id = fo.rank_id
LEFT JOIN dbo.officers tio     ON tio.officer_id = t.to_officer_id
LEFT JOIN dbo.ranks trk        ON trk.rank_id = tio.rank_id
JOIN dbo.officers reqo         ON reqo.officer_id = t.requested_by
LEFT JOIN dbo.officers deco    ON deco.officer_id = t.decided_by
LEFT JOIN dbo.ranks drk        ON drk.rank_id = deco.rank_id;
GO
