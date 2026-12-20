-- views_phase2_security.sql (Phase 2 — Item 8 Least-Privilege Views)
-- Exposes non-sensitive E-Tag metadata (etag_code, incident_id, issued_at, issued_by)
-- while strictly hiding pin_hash, failed_attempts, and locked_until so r_app can DENY SELECT on dbo.complaint_etags.
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW dbo.v_incident_etags AS
SELECT ce.etag_id,
       ce.incident_id,
       ce.etag_code,
       ce.issued_at,
       ce.issued_by
FROM dbo.complaint_etags ce;
GO
