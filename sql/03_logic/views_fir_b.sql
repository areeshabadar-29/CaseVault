-- views_fir_b.sql  (Phase 2)  The FIR register: one row per FIR with its sections and its case.
CREATE OR ALTER VIEW dbo.v_fir_register
AS
SELECT f.fir_id,
       CONCAT(f.fir_no, '/', f.fir_year) AS fir_label,
       ps.station_name,
       cc.category_name,
       (SELECT STRING_AGG(CONCAT(ls.law, ' ', ls.section_no), ', ') WITHIN GROUP (ORDER BY ls.section_no)
        FROM dbo.fir_sections fs
        JOIN dbo.legal_sections ls ON ls.section_id = fs.section_id
        WHERE fs.fir_id = f.fir_id) AS sections,
       f.registered_at,
       o.full_name AS registered_by_name,
       f.incident_id,
       ci.case_id,
       cs.status_name AS case_status,
       f.delay_reason
FROM dbo.firs f
JOIN dbo.police_stations ps ON ps.station_id = f.station_id
JOIN dbo.incidents i ON i.incident_id = f.incident_id
JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
JOIN dbo.officers o ON o.officer_id = f.registered_by
LEFT JOIN dbo.case_incidents ci ON ci.incident_id = f.incident_id
LEFT JOIN dbo.cases c ON c.case_id = ci.case_id
LEFT JOIN dbo.case_statuses cs ON cs.status_id = c.status_id;
GO

-- Phase 3 & Phase 10: the daily register (Roznamcha, CrPC s.155). A non-cognizable complaint or report not
-- opened as a case is written here with the reason and Magistrate referral. entry_no runs 1, 2, 3 per station and year.
CREATE OR ALTER VIEW dbo.v_daily_register
AS
SELECT ROW_NUMBER() OVER (PARTITION BY i.station_id, YEAR(i.reviewed_at)
                          ORDER BY i.reviewed_at, i.incident_id) AS entry_no,
       YEAR(i.reviewed_at) AS entry_year,
       i.daily_register_no,
       i.incident_id,
       ps.station_id,
       ps.station_name,
       sd.sub_division_id,
       sd.district_id,
       cc.category_name,
       i.reported_at,
       i.reviewed_at AS entered_at,
       i.reviewed_by AS reviewed_by_officer_id,
       i.referred_to_magistrate,
       ct.court_name AS referred_court_name,
       i.review_reason AS reason
FROM dbo.incidents i
JOIN dbo.police_stations ps ON ps.station_id = i.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
LEFT JOIN dbo.courts ct ON ct.court_id = i.referred_court_id
WHERE i.incident_status_id = 5;
GO
