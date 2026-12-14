-- =====================================================================
-- reports_b.sql  (Member B)  -  REPORT 1: cases by status
-- Counts the cases OPENED inside a date range, one row per status (zero counts included).
-- Optional filters: station (the station of the case's Original incident), crime category, status.
-- A custom range with from > to is rejected. Day / week / month / bi-weekly / annual are wrappers
-- that work out the dates and call the same procedure.
-- Read-only: no transaction needed, nothing is changed.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_report_cases_by_status
  @from_date   DATE,
  @to_date     DATE,
  @station_id  INT = NULL,
  @category_id INT = NULL,
  @status_id   INT = NULL
AS
BEGIN
  SET NOCOUNT ON;

  IF @from_date IS NULL OR @to_date IS NULL
    THROW 50300, 'Both a start date and an end date are required.', 1;
  IF @from_date > @to_date
    THROW 50301, 'The start date is after the end date.', 1;

  SELECT cs.status_id,
         cs.status_name,
         COUNT(x.case_id) AS case_count,
         CAST(100.0 * COUNT(x.case_id) / NULLIF(SUM(COUNT(x.case_id)) OVER (), 0) AS DECIMAL(5,1)) AS percent_of_total
  FROM case_statuses cs
  LEFT JOIN (
      SELECT c.case_id, c.status_id
      FROM cases c
      JOIN case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
      JOIN incidents i       ON i.incident_id = ci.incident_id
      WHERE c.opened_at >= @from_date
        AND c.opened_at <  DATEADD(DAY, 1, @to_date)
        AND (@station_id  IS NULL OR i.station_id  = @station_id)
        AND (@category_id IS NULL OR i.category_id = @category_id)
  ) x ON x.status_id = cs.status_id
  WHERE (@status_id IS NULL OR cs.status_id = @status_id)
  GROUP BY cs.status_id, cs.status_name
  ORDER BY cs.status_id;
END;
GO

-- Wrapper: Day | Week | Month | Bi-weekly | Annual around a reference date (default: today)
--   Week      = Monday to Sunday of that week
--   Month     = first to last day of that month
--   Bi-weekly = the 14 days ending on the reference date
--   Annual    = 1 January to 31 December of that year
CREATE OR ALTER PROCEDURE dbo.sp_report_cases_by_status_period
  @period         VARCHAR(10),
  @reference_date DATE = NULL,
  @station_id     INT = NULL,
  @category_id    INT = NULL,
  @status_id      INT = NULL
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @ref DATE = ISNULL(@reference_date, CAST(SYSDATETIME() AS DATE));
  DECLARE @from DATE, @to DATE;

  IF @period = 'Day'
    SELECT @from = @ref, @to = @ref;
  ELSE IF @period = 'Week'
  BEGIN
    SET @from = DATEADD(DAY, -(DATEDIFF(DAY, '19000101', @ref) % 7), @ref);   -- 1 Jan 1900 was a Monday
    SET @to   = DATEADD(DAY, 6, @from);
  END
  ELSE IF @period = 'Month'
    SELECT @from = DATEFROMPARTS(YEAR(@ref), MONTH(@ref), 1), @to = EOMONTH(@ref);
  ELSE IF @period = 'Bi-weekly'
    SELECT @from = DATEADD(DAY, -13, @ref), @to = @ref;
  ELSE IF @period = 'Annual'
    SELECT @from = DATEFROMPARTS(YEAR(@ref), 1, 1), @to = DATEFROMPARTS(YEAR(@ref), 12, 31);
  ELSE
    THROW 50302, 'Period must be Day, Week, Month, Bi-weekly or Annual.', 1;

  EXEC dbo.sp_report_cases_by_status @from, @to, @station_id, @category_id, @status_id;
END;
GO

-- =====================================================================
-- REPORT 4: Incidents & FIRs summary by crime category (Member B)
-- Counts incidents REPORTED inside a date range, one row per crime category
-- (zero counts included), with cognizable/non-cognizable split, FIRs registered,
-- cases opened, pending SHO review, and % of total.
-- Supports arbitrary custom ranges (e.g. 16 days from X to Y) plus Day / Week /
-- Bi-weekly / Month / Annual period presets.
-- =====================================================================
CREATE OR ALTER PROCEDURE dbo.sp_report_incidents_summary
  @from_date   DATE,
  @to_date     DATE,
  @station_id  INT = NULL,
  @category_id INT = NULL
AS
BEGIN
  SET NOCOUNT ON;

  IF @from_date IS NULL OR @to_date IS NULL
    THROW 50300, 'Both a start date and an end date are required.', 1;
  IF @from_date > @to_date
    THROW 50301, 'The start date is after the end date.', 1;

  SELECT cc.category_id,
         cc.category_name,
         COUNT(x.incident_id) AS total_incidents,
         SUM(CASE WHEN x.is_cognizable = 1 THEN 1 ELSE 0 END) AS cognizable_count,
         SUM(CASE WHEN x.is_cognizable = 0 THEN 1 ELSE 0 END) AS non_cognizable_count,
         COUNT(x.fir_id) AS firs_registered,
         COUNT(x.case_id) AS cases_opened,
         SUM(CASE WHEN x.status_name = 'Reported' THEN 1 ELSE 0 END) AS pending_review,
         CAST(100.0 * COUNT(x.incident_id) / NULLIF(SUM(COUNT(x.incident_id)) OVER (), 0) AS DECIMAL(5,1)) AS percent_of_total
  FROM crime_categories cc
  LEFT JOIN (
      SELECT i.incident_id,
             i.category_id,
             i.is_cognizable,
             ist.status_name,
             f.fir_id,
             ci.case_id
      FROM incidents i
      JOIN incident_statuses ist ON ist.incident_status_id = i.incident_status_id
      LEFT JOIN firs f           ON f.incident_id = i.incident_id
      LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
      WHERE i.reported_at >= @from_date
        AND i.reported_at <  DATEADD(DAY, 1, @to_date)
        AND (@station_id IS NULL OR i.station_id = @station_id)
  ) x ON x.category_id = cc.category_id
  WHERE (@category_id IS NULL OR cc.category_id = @category_id)
  GROUP BY cc.category_id, cc.category_name
  ORDER BY total_incidents DESC, cc.category_id;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_report_incidents_summary_period
  @period         VARCHAR(10),
  @reference_date DATE = NULL,
  @station_id     INT = NULL,
  @category_id    INT = NULL
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @ref DATE = ISNULL(@reference_date, CAST(SYSDATETIME() AS DATE));
  DECLARE @from DATE, @to DATE;

  IF @period = 'Day'
    SELECT @from = @ref, @to = @ref;
  ELSE IF @period = 'Week'
  BEGIN
    SET @from = DATEADD(DAY, -(DATEDIFF(DAY, '19000101', @ref) % 7), @ref);
    SET @to   = DATEADD(DAY, 6, @from);
  END
  ELSE IF @period = 'Month'
    SELECT @from = DATEFROMPARTS(YEAR(@ref), MONTH(@ref), 1), @to = EOMONTH(@ref);
  ELSE IF @period = 'Bi-weekly'
    SELECT @from = DATEADD(DAY, -13, @ref), @to = @ref;
  ELSE IF @period = 'Annual'
    SELECT @from = DATEFROMPARTS(YEAR(@ref), 1, 1), @to = DATEFROMPARTS(YEAR(@ref), 12, 31);
  ELSE
    THROW 50302, 'Period must be Day, Week, Month, Bi-weekly or Annual.', 1;

  EXEC dbo.sp_report_incidents_summary @from, @to, @station_id, @category_id;
END;
GO
