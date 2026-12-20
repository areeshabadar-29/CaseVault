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

-- Task B4: 14-Day Challan SLA Compliance Scorecard (CrPC Section 173(1))
-- Complete Challan due within 14 days of FIR registration; Interim Challan window days 15-17; Overdue > 17 days.
CREATE OR ALTER VIEW dbo.v_challan_sla_scorecard AS
WITH base AS (
  SELECT c.case_id,
         f.fir_id,
         CONCAT(f.fir_no, '/', f.fir_year) AS fir_label,
         f.registered_at AS fir_registered_at,
         cs.status_name AS case_status,
         c.priority,
         cc.category_name,
         ps.station_id,
         ps.station_name,
         sd.sub_division_id,
         sd.sub_division_name,
         dv.division_id,
         dv.division_name,
         sd.district_id,
         po.officer_id AS primary_officer_id,
         po.full_name  AS primary_officer,
         po.rank_code  AS primary_officer_rank,
         fr.report_id,
         fr.report_type,
         fr.prepared_at AS challan_submitted_at,
         fr.magistrate_decision,
         CASE
           WHEN fr.report_id IS NOT NULL THEN
             CASE WHEN DATEDIFF(DAY, f.registered_at, fr.prepared_at) < 0 THEN 0
                  ELSE DATEDIFF(DAY, f.registered_at, fr.prepared_at) END
           ELSE
             CASE WHEN DATEDIFF(DAY, f.registered_at, SYSDATETIME()) < 0 THEN 0
                  ELSE DATEDIFF(DAY, f.registered_at, SYSDATETIME()) END
         END AS days_since_fir
  FROM dbo.cases c
  JOIN dbo.case_statuses cs        ON cs.status_id = c.status_id
  JOIN dbo.case_incidents ci       ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN dbo.incidents i             ON i.incident_id = ci.incident_id
  JOIN dbo.crime_categories cc     ON cc.category_id = i.category_id
  JOIN dbo.firs f                  ON f.incident_id = i.incident_id
  JOIN dbo.police_stations ps      ON ps.station_id = f.station_id
  LEFT JOIN dbo.sub_divisions sd   ON sd.sub_division_id = ps.sub_division_id
  LEFT JOIN dbo.police_divisions dv ON dv.division_id = sd.division_id
  OUTER APPLY (
    SELECT TOP 1 r.report_id, r.report_type, r.prepared_at, r.magistrate_decision
    FROM dbo.final_reports r
    WHERE r.case_id = c.case_id AND r.is_current = 1
    ORDER BY r.report_id DESC
  ) fr
  OUTER APPLY (
    SELECT TOP 1 o.officer_id, o.full_name, rk.short_code AS rank_code
    FROM dbo.case_assignments ca
    JOIN dbo.officers o ON o.officer_id = ca.officer_id
    JOIN dbo.ranks rk   ON rk.rank_id = o.rank_id
    WHERE ca.case_id = c.case_id AND ca.assignment_type = 'Primary'
    ORDER BY CASE WHEN ca.end_date IS NULL THEN 0 ELSE 1 END, ca.assignment_id DESC
  ) po
)
SELECT b.case_id,
       b.fir_id,
       b.fir_label,
       b.fir_registered_at,
       b.case_status,
       b.priority,
       b.category_name,
       b.station_id,
       b.station_name,
       b.sub_division_id,
       b.sub_division_name,
       b.division_id,
       b.division_name,
       b.district_id,
       b.primary_officer_id,
       b.primary_officer,
       b.primary_officer_rank,
       b.report_id,
       b.report_type,
       b.challan_submitted_at,
       b.magistrate_decision,
       b.days_since_fir,
       CAST(
         CASE
           WHEN b.report_id IS NOT NULL AND b.days_since_fir <= 14 THEN N'Submitted On Time (≤14d)'
           WHEN b.report_id IS NOT NULL AND b.days_since_fir > 14  THEN N'Submitted Late (>14d)'
           WHEN b.days_since_fir <= 14                             THEN N'Open On Track (≤14d)'
           WHEN b.days_since_fir BETWEEN 15 AND 17                 THEN N'Interim Window (15–17d)'
           ELSE                                                         N'Overdue (>17d)'
         END AS NVARCHAR(40)
       ) AS sla_band,
       CAST(
         CASE
           WHEN b.report_id IS NOT NULL AND b.days_since_fir <= 14 THEN 'SUBMITTED_ON_TIME'
           WHEN b.report_id IS NOT NULL AND b.days_since_fir > 14  THEN 'SUBMITTED_LATE'
           WHEN b.days_since_fir <= 14                             THEN 'OPEN_ON_TRACK'
           WHEN b.days_since_fir BETWEEN 15 AND 17                 THEN 'INTERIM_WINDOW'
           ELSE                                                         'OVERDUE'
         END AS VARCHAR(25)
       ) AS sla_code
FROM base b;
GO
