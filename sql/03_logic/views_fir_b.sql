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
