-- views_courts_b.sql  (Phase 8)
-- Court calendar: every hearing with its court, and how many days away it is.
CREATE OR ALTER VIEW dbo.v_court_calendar
AS
SELECT h.hearing_id, h.case_id, c.court_name, c.court_type, h.hearing_date, h.purpose, h.status,
       CASE WHEN h.status = 'Scheduled' THEN DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), h.hearing_date) END AS days_until,
       h.previous_hearing_id, h.outcome_note
FROM dbo.court_hearings h
JOIN dbo.courts c ON c.court_id = h.court_id;
GO
