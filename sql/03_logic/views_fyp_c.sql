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