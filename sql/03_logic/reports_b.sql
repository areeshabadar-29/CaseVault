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
