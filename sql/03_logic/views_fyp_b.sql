-- views_fyp_b.sql (FYP Member B — Read-Only Views, upgraded for Final Pakistan Compliance)
-- Task B1: Public privacy-filtered citizen status tracker view (status-only per FR-34).
-- Task B2: Article 18A Standing Boards & Investigation Transfers view.
-- Task B4: Accurate CrPC Section 173 Challan SLA Scorecard (uses ACTUAL court_submitted_at, never prepared_at!).
-- Prosecution Queue View: Public Prosecutor scrutiny inbox with 3-day PCPSA 2006 s.9(5) SLA tracking.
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
       cs.status_name AS case_status
FROM dbo.complaint_etags ce
JOIN dbo.incidents i          ON i.incident_id = ce.incident_id
JOIN dbo.police_stations ps   ON ps.station_id = i.station_id
JOIN dbo.incident_statuses ist ON ist.incident_status_id = i.incident_status_id
LEFT JOIN dbo.firs f          ON f.incident_id = i.incident_id
LEFT JOIN dbo.case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
LEFT JOIN dbo.cases c         ON c.case_id = ci.case_id
LEFT JOIN dbo.case_statuses cs ON cs.status_id = c.status_id;
GO

-- Task B2: Article 18A Police Order 2002 — Standing Board & Investigation Transfer View
CREATE OR ALTER VIEW dbo.v_investigation_transfers AS
SELECT t.transfer_id,
       t.case_id,
       t.transfer_number,
       t.board_level,
       t.board_id,
       b.board_name,
       b.chairperson_officer_id,
       ch.full_name  AS chairperson_name,
       b.member_1_officer_id,
       m1.full_name  AS member_1_name,
       b.member_2_officer_id,
       m2.full_name  AS member_2_name,
       COALESCE(t.competent_authority_role, b.competent_authority_role) AS competent_authority_role,
       b.competent_authority_title,
       b.statutory_days,
       t.due_by_date,
       CASE WHEN t.status = 'Pending' AND t.due_by_date IS NOT NULL AND CAST(SYSDATETIME() AS DATE) > t.due_by_date THEN 1 ELSE 0 END AS is_overdue,
       t.previous_transfer_id,
       t.previous_io_rank_level,
       t.board_recommendation,
       t.board_recommendation_note,
       t.board_recommended_by,
       recbo.full_name AS board_recommended_by_name,
       t.board_recommended_at,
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
JOIN dbo.v_case_overview co              ON co.case_id = t.case_id
LEFT JOIN dbo.transfer_standing_boards b ON b.board_id = t.board_id
LEFT JOIN dbo.officers ch                ON ch.officer_id = b.chairperson_officer_id
LEFT JOIN dbo.officers m1                ON m1.officer_id = b.member_1_officer_id
LEFT JOIN dbo.officers m2                ON m2.officer_id = b.member_2_officer_id
LEFT JOIN dbo.officers recbo             ON recbo.officer_id = t.board_recommended_by
LEFT JOIN dbo.officers fo                ON fo.officer_id = t.from_officer_id
LEFT JOIN dbo.ranks frk                  ON frk.rank_id = fo.rank_id
LEFT JOIN dbo.officers tio               ON tio.officer_id = t.to_officer_id
LEFT JOIN dbo.ranks trk                  ON trk.rank_id = tio.rank_id
JOIN dbo.officers reqo                   ON reqo.officer_id = t.requested_by
LEFT JOIN dbo.officers deco              ON deco.officer_id = t.decided_by
LEFT JOIN dbo.ranks drk                  ON drk.rank_id = deco.rank_id;
GO

-- Task B4: Accurate CrPC Section 173 Challan SLA Compliance Scorecard
-- Uses ACTUAL court_submitted_at (filed via Public Prosecutor in competent court), NEVER prepared_at!
-- Complete Challan due within 14 days of FIR registration; Interim Challan window days 15-17 (3-day extension); Overdue > 17 days.
CREATE OR ALTER VIEW dbo.v_challan_sla_scorecard AS
WITH base AS (
  SELECT c.case_id,
         f.fir_id,
         CONCAT(f.fir_no, '/', f.fir_year) AS fir_label,
         f.registered_at AS fir_registered_at,
         c.challan_due_at,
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
         fr.report_stage,
         fr.prepared_at,
         fr.forwarded_at,
         fr.checked_at,
         fr.approved_at,
         fr.submitted_to_prosecution_at,
         fr.prosecution_status,
         fr.prosecution_reviewed_at,
         fr.court_submitted_at,
         fr.court_submitted_at AS challan_submitted_at,
         fr.court_filing_no,
         fr.magistrate_decision,
         pros.full_name AS prosecutor_name,
         CASE
           WHEN fr.prepared_at IS NOT NULL THEN
             CASE WHEN DATEDIFF(DAY, f.registered_at, fr.prepared_at) < 0 THEN 0
                  ELSE DATEDIFF(DAY, f.registered_at, fr.prepared_at) END
           ELSE NULL
         END AS days_to_prepare,
         CASE
           WHEN fr.court_submitted_at IS NOT NULL THEN
             CASE WHEN DATEDIFF(DAY, f.registered_at, fr.court_submitted_at) < 0 THEN 0
                  ELSE DATEDIFF(DAY, f.registered_at, fr.court_submitted_at) END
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
    SELECT TOP 1 r.report_id, r.report_type, r.report_stage, r.prepared_at, r.forwarded_at,
                 r.checked_at, r.approved_at, r.prosecutor_id, r.submitted_to_prosecution_at,
                 r.prosecution_status, r.prosecution_reviewed_at, r.court_submitted_at,
                 r.court_filing_no, r.magistrate_decision
    FROM dbo.final_reports r
    WHERE r.case_id = c.case_id AND r.is_current = 1
    ORDER BY r.report_id DESC
  ) fr
  LEFT JOIN dbo.prosecutors pros ON pros.prosecutor_id = fr.prosecutor_id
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
       b.challan_due_at,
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
       b.report_stage,
       b.prepared_at,
       b.forwarded_at,
       b.checked_at,
       b.approved_at,
       b.submitted_to_prosecution_at,
       b.prosecution_status,
       b.prosecution_reviewed_at,
       b.court_submitted_at,
       b.challan_submitted_at,
       b.court_filing_no,
       b.prosecutor_name,
       b.magistrate_decision,
       b.days_to_prepare,
       b.days_since_fir,
       CAST(
         CASE
           WHEN b.court_submitted_at IS NOT NULL AND b.days_since_fir <= 14 THEN N'Filed in Court On Time (<=14d)'
           WHEN b.court_submitted_at IS NOT NULL AND b.days_since_fir BETWEEN 15 AND 17 AND b.report_stage = 'Interim' THEN N'Interim Filed Within 17d'
           WHEN b.court_submitted_at IS NOT NULL THEN N'Filed in Court Late (>14d)'
           WHEN b.prosecution_status = 'Under Scrutiny'          THEN N'Under Prosecutor Scrutiny'
           WHEN b.prosecution_status = 'Returned for Correction' THEN N'Returned by Prosecutor'
           WHEN b.prosecution_status = 'Accepted for Filing'     THEN N'Accepted - Pending Court Filing'
           WHEN b.report_id IS NOT NULL AND b.approved_at IS NULL THEN N'In Police Review Pipeline'
           WHEN b.days_since_fir <= 14                           THEN N'Open On Track (<=14d)'
           WHEN b.days_since_fir BETWEEN 15 AND 17               THEN N'Interim Window (15-17d)'
           ELSE                                                       N'Overdue (>17d)'
         END AS NVARCHAR(45)
       ) AS sla_band,
       CAST(
         CASE
           WHEN b.court_submitted_at IS NOT NULL AND b.days_since_fir <= 14 THEN 'SUBMITTED_ON_TIME'
           WHEN b.court_submitted_at IS NOT NULL AND b.days_since_fir BETWEEN 15 AND 17 AND b.report_stage = 'Interim' THEN 'SUBMITTED_ON_TIME'
           WHEN b.court_submitted_at IS NOT NULL THEN 'SUBMITTED_LATE'
           WHEN b.prosecution_status IN ('Under Scrutiny', 'Accepted for Filing') THEN 'UNDER_PROSECUTION'
           WHEN b.prosecution_status = 'Returned for Correction' THEN 'RETURNED_PROSECUTOR'
           WHEN b.days_since_fir <= 14                           THEN 'OPEN_ON_TRACK'
           WHEN b.days_since_fir BETWEEN 15 AND 17               THEN 'INTERIM_WINDOW'
           ELSE                                                       'OVERDUE'
         END AS VARCHAR(25)
       ) AS sla_code
FROM base b;
GO

-- Public Prosecutor Scrutiny Queue View (PCPSA 2006 s.9 & s.10)
CREATE OR ALTER VIEW dbo.v_prosecution_queue AS
SELECT pr.review_id,
       pr.report_id,
       pr.case_id,
       pr.cycle_no,
       pr.prosecutor_id,
       p.full_name        AS prosecutor_name,
       p.prosecutor_rank,
       p.office_name      AS prosecutor_office,
       pr.submitted_by,
       subo.full_name     AS submitted_by_name,
       pr.submitted_at,
       pr.scrutiny_due_at,
       DATEDIFF(HOUR, SYSDATETIME(), pr.scrutiny_due_at) AS hours_to_scrutiny_due,
       CASE WHEN pr.status = 'Under Scrutiny' AND SYSDATETIME() > pr.scrutiny_due_at THEN 1 ELSE 0 END AS is_scrutiny_overdue,
       pr.status,
       pr.reviewed_at,
       pr.deficiencies_note,
       pr.correction_note,
       pr.review_remarks,
       pr.court_id,
       ct.court_name,
       pr.court_filing_no,
       pr.filed_in_court_at,
       fr.report_type,
       fr.report_stage,
       fr.summary         AS report_summary,
       fr.magistrate_decision,
       co.fir_label,
       co.category_name,
       co.sections,
       co.priority,
       co.status_name     AS case_status,
       co.station_id,
       co.station_name,
       co.sub_division_id,
       co.sub_division_name,
       co.district_id,
       co.primary_officer
FROM dbo.prosecution_reviews pr
JOIN dbo.final_reports fr    ON fr.report_id = pr.report_id
JOIN dbo.prosecutors p       ON p.prosecutor_id = pr.prosecutor_id
JOIN dbo.officers subo       ON subo.officer_id = pr.submitted_by
JOIN dbo.v_case_overview co  ON co.case_id = pr.case_id
LEFT JOIN dbo.courts ct      ON ct.court_id = pr.court_id;
GO
