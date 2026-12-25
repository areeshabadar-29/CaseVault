-- views_final_reports_b.sql  (Phase 6 & Final Pakistan Compliance)
-- Every s.173 final report with accurate 7-stage Police -> Prosecution -> Court lifecycle state.
CREATE OR ALTER VIEW dbo.v_final_reports
AS
SELECT f.report_id,
       f.case_id,
       f.report_type,
       f.report_stage,
       f.prepared_by,
       f.prepared_at,
       f.forwarded_by,
       f.forwarded_at,
       f.checked_by,
       f.checked_at,
       f.approved_by,
       f.approved_at,
       f.prosecutor_id,
       p.full_name AS prosecutor_name,
       f.submitted_to_prosecution_at,
       f.prosecution_status,
       f.prosecution_reviewed_at,
       f.court_id,
       f.court_submitted_at,
       f.court_filing_no,
       f.judicial_order_no,
       f.magistrate_decision,
       f.decided_on,
       f.is_current,
       CASE
         WHEN f.is_current = 0                                        THEN 'History (superseded or case reopened)'
         WHEN f.forwarded_at IS NULL                                  THEN 'Prepared by IO - awaiting In-Charge Investigation forwarding'
         WHEN f.checked_at IS NULL                                    THEN 'Forwarded by In-Charge Investigation - awaiting DSP Investigation review'
         WHEN f.approved_at IS NULL                                   THEN 'Reviewed by DSP Investigation - awaiting SP/DIG Investigation approval'
         WHEN f.prosecution_status = 'Not Submitted'                  THEN 'Approved by SP/DIG Investigation - awaiting submission to Public Prosecutor'
         WHEN f.prosecution_status = 'Under Scrutiny'                 THEN 'Under Public Prosecutor scrutiny (3-day PCPSA s.9 window)'
         WHEN f.prosecution_status = 'Returned for Correction'        THEN 'Returned by Public Prosecutor for correction'
         WHEN f.prosecution_status = 'Accepted for Filing'            THEN 'Accepted by Public Prosecutor - awaiting formal court filing'
         WHEN f.prosecution_status = 'Filed in Court' AND f.magistrate_decision = 'Pending' THEN 'Filed in competent court - awaiting judicial order'
         WHEN f.magistrate_decision = 'Accepted'                      THEN 'Accepted by Magistrate / Competent Court'
         ELSE                                                              'Rejected by Magistrate - further investigation ordered'
       END AS report_state,
       f.summary
FROM dbo.final_reports f
LEFT JOIN dbo.prosecutors p ON p.prosecutor_id = f.prosecutor_id;
GO
