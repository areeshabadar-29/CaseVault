-- views_final_reports_b.sql  (Phase 6)
-- Every final report with where it stands.
CREATE OR ALTER VIEW dbo.v_final_reports
AS
SELECT f.report_id, f.case_id, f.report_type, f.prepared_by, f.prepared_at,
       f.forwarded_by, f.forwarded_at,
       f.checked_by, f.checked_at,
       f.approved_by, f.approved_at,
       f.magistrate_decision, f.decided_on, f.is_current,
       CASE WHEN f.is_current = 0 THEN 'History (case was reopened)'
            WHEN f.checked_at IS NULL AND f.forwarded_at IS NULL THEN 'Waiting for check'
            WHEN f.checked_at IS NULL AND f.forwarded_at IS NOT NULL THEN 'Forwarded by SHO, awaiting SDPO review'
            WHEN f.magistrate_decision = 'Pending' AND f.approved_at IS NULL THEN 'Checked, waiting for the magistrate'
            WHEN f.magistrate_decision = 'Pending' AND f.approved_at IS NOT NULL THEN 'Approved by SP, waiting for the magistrate'
            WHEN f.magistrate_decision = 'Accepted' THEN 'Accepted by the magistrate'
            ELSE 'Rejected by the magistrate' END AS report_state,
       f.summary
FROM dbo.final_reports f;
GO
