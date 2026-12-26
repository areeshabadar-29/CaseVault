-- views_custody_b.sql  (Phase 5 & Final Pakistan Compliance — CrPC s.61 & s.167)
-- Every custody with its deadline. The deadline is arrested time + 24 hours, or the end of the last remand.
-- Late remand/production/release permanently preserves had_24h_breach & breach_hours — never silently erased.
CREATE OR ALTER VIEW dbo.v_custody_status
AS
SELECT x.custody_id, x.participant_id, x.case_id, x.person_id, x.station_name,
       x.lockup_register_no, x.delay_exception_reason, x.judicial_prison_name,
       x.jail_warrant_no, x.release_type,
       x.had_24h_breach, x.breach_hours, x.breach_flagged_at,
       x.arrested_at, x.must_release_by, x.remand_days, x.current_deadline, x.status, x.ended_at,
       CAST(DATEDIFF(MINUTE, x.arrested_at, COALESCE(x.ended_at, SYSDATETIME())) / 60.0 AS DECIMAL(7,1)) AS hours_held,
       CASE WHEN x.status = 'In Custody'
            THEN CAST(DATEDIFF(MINUTE, SYSDATETIME(), x.current_deadline) / 60.0 AS DECIMAL(7,1)) END AS hours_left,
       CASE WHEN x.status = 'In Custody' AND SYSDATETIME() > x.current_deadline THEN 'OVERDUE: release, produce or get remand now'
            WHEN x.status = 'In Custody' AND x.remand_days > 0 AND x.had_24h_breach = 1
                 THEN CONCAT('Under remand until ', CONVERT(VARCHAR(16), x.current_deadline, 120), ' (24h breach flagged)')
            WHEN x.status = 'In Custody' AND x.remand_days > 0
                 THEN CONCAT('Under remand until ', CONVERT(VARCHAR(16), x.current_deadline, 120))
            WHEN x.status = 'In Custody' THEN 'Within 24 hours'
            WHEN x.ended_at > x.current_deadline OR x.had_24h_breach = 1 THEN 'Ended after the deadline'
            ELSE 'Ended in time' END AS deadline_state
FROM (SELECT c.custody_id, c.participant_id, cp.case_id, cp.person_id, ps.station_name,
             c.lockup_register_no, c.delay_exception_reason, c.judicial_prison_name,
             c.jail_warrant_no, c.release_type,
             c.had_24h_breach, c.breach_hours, c.breach_flagged_at,
             c.arrested_at, c.must_release_by, c.status, c.ended_at,
             ISNULL(rm.total_days, 0) AS remand_days,
             CASE WHEN rm.last_until IS NOT NULL AND rm.last_until > c.must_release_by
                  THEN rm.last_until ELSE c.must_release_by END AS current_deadline
      FROM dbo.custody_records c
      JOIN dbo.case_participants cp ON cp.participant_id = c.participant_id
      JOIN dbo.police_stations ps ON ps.station_id = c.station_id
      OUTER APPLY (SELECT SUM(r.days_granted) AS total_days, MAX(r.remand_until) AS last_until
                   FROM dbo.custody_remands r WHERE r.custody_id = c.custody_id) rm) x;
GO
