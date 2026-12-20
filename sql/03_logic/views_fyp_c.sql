-- views_fyp_c.sql  (Member C, FYP phase)
CREATE OR ALTER VIEW dbo.v_pfsa_requests
AS
SELECT p.pfsa_request_id, p.case_id, p.evidence_id,
       e.description          AS evidence_description,
       e.disposition_status   AS evidence_status,
       p.lab_division, p.parcel_seal_no, p.status,
       p.dispatched_at, p.dispatched_by, od.full_name AS dispatched_by_name,
       p.pfsa_report_no, p.result_summary, p.report_received_at,
       orr.full_name          AS recorded_by_name,
       DATEDIFF(DAY, p.dispatched_at, COALESCE(p.report_received_at, SYSDATETIME())) AS days_at_lab,
       co.station_id, co.sub_division_id, co.district_id
FROM dbo.pfsa_lab_requests p
JOIN dbo.evidence e            ON e.evidence_id = p.evidence_id
JOIN dbo.officers od           ON od.officer_id = p.dispatched_by
LEFT JOIN dbo.officers orr     ON orr.officer_id = p.recorded_by
LEFT JOIN dbo.v_case_overview co ON co.case_id = p.case_id;
GO
GO
-- ===== C2: warrants and watch-list views =====
CREATE OR ALTER VIEW dbo.v_arrest_warrants AS
SELECT w.warrant_id, w.case_id, co.fir_label, co.station_id, co.station_name, co.sub_division_id, co.district_id,
       w.participant_id, p.person_id, p.full_name, p.national_id,
       w.court_id, ct.court_name, w.warrant_type, w.issued_on, w.status, w.note,
       ro.full_name AS recorded_by_name, w.executed_at, eo.full_name AS executed_by_name,
       CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.proclaimed_offenders po
                              WHERE po.warrant_id = w.warrant_id AND po.po_status = 'Active PO') THEN 1 ELSE 0 END AS BIT) AS has_active_po
FROM dbo.arrest_warrants w
JOIN dbo.case_participants cp ON cp.participant_id = w.participant_id
JOIN dbo.persons p            ON p.person_id = cp.person_id
JOIN dbo.courts ct            ON ct.court_id = w.court_id
JOIN dbo.officers ro          ON ro.officer_id = w.recorded_by
LEFT JOIN dbo.officers eo     ON eo.officer_id = w.executed_by
LEFT JOIN dbo.v_case_overview co ON co.case_id = w.case_id;
GO
CREATE OR ALTER VIEW dbo.v_watchlist AS
SELECT po.po_id, po.person_id, p.full_name, p.national_id, po.case_id, co.fir_label,
       co.station_id, co.station_name, co.sub_division_id, co.district_id,
       po.court_id, ct.court_name, po.proclamation_date, po.po_status, po.section_88_note,
       po.warrant_id, w.issued_on AS warrant_issued_on
FROM dbo.proclaimed_offenders po
JOIN dbo.persons p             ON p.person_id = po.person_id
JOIN dbo.courts ct             ON ct.court_id = po.court_id
JOIN dbo.arrest_warrants w     ON w.warrant_id = po.warrant_id
LEFT JOIN dbo.v_case_overview co ON co.case_id = po.case_id;
GO