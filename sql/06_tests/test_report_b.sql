-- =====================================================================
-- TEST: Report 1 (sp_report_cases_by_status and the period wrapper)
-- EXPECTED RESULT: every row shows PASS. Run in the casevault database.
-- Seed facts: 8 cases, all opened in Oct-Nov 2026; case 3 is the only Closed one.
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(90), actual VARCHAR(200), result VARCHAR(4));
DECLARE @t TABLE (status_id INT, status_name VARCHAR(40), case_count INT, percent_of_total DECIMAL(5,1));
DECLARE @msg VARCHAR(200);

-- errors
BEGIN TRY EXEC dbo.sp_report_cases_by_status '2026-12-01', '2026-11-01'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('From after To rejected', @msg, CASE WHEN @msg LIKE 'The start date is after the end date%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_report_cases_by_status NULL, '2026-11-01'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Missing date rejected', @msg, CASE WHEN @msg LIKE 'Both a start date%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_report_cases_by_status_period 'Decade'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Unknown period rejected', @msg, CASE WHEN @msg LIKE 'Period must be%' THEN 'PASS' ELSE 'FAIL' END);

-- full range
DECLARE @expected_statuses INT = (SELECT COUNT(*) FROM case_statuses);
DECLARE @expected_cases    INT = (SELECT COUNT(*) FROM cases WHERE opened_at >= '2026-01-01' AND opened_at < '2027-01-01');
DECLARE @expected_closed   INT = (SELECT COUNT(*) FROM cases WHERE status_id = 5 AND opened_at >= '2026-01-01' AND opened_at < '2027-01-01');
INSERT @t EXEC dbo.sp_report_cases_by_status '2026-01-01', '2026-12-31';
INSERT @r VALUES ('Full range: all status rows returned (zero counts included)', CAST((SELECT COUNT(*) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM @t) = @expected_statuses THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Full range: counts add up to total 2026 cases', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = @expected_cases THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Full range: Closed count matches cases table', CAST((SELECT case_count FROM @t WHERE status_name = 'Closed') AS VARCHAR(20)),
  CASE WHEN (SELECT case_count FROM @t WHERE status_name = 'Closed') = @expected_closed THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Full range: percentages add up to about 100', CAST((SELECT SUM(percent_of_total) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(percent_of_total) FROM @t) BETWEEN 99.5 AND 100.5 THEN 'PASS' ELSE 'FAIL' END);

-- status filter
DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status '2026-01-01', '2026-12-31', NULL, NULL, 5;
INSERT @r VALUES ('Status filter returns only that status', CAST((SELECT COUNT(*) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM @t) = 1 AND (SELECT status_name FROM @t) = 'Closed' THEN 'PASS' ELSE 'FAIL' END);

-- station filter: sum of per-station totals = overall total
DECLARE @sum_stations INT = 0, @s INT;
DECLARE st CURSOR LOCAL FAST_FORWARD FOR SELECT station_id FROM police_stations;
OPEN st; FETCH NEXT FROM st INTO @s;
WHILE @@FETCH_STATUS = 0
BEGIN
  DELETE FROM @t;
  INSERT @t EXEC dbo.sp_report_cases_by_status '2026-01-01', '2026-12-31', @s;
  SET @sum_stations += (SELECT ISNULL(SUM(case_count), 0) FROM @t);
  FETCH NEXT FROM st INTO @s;
END
CLOSE st; DEALLOCATE st;
INSERT @r VALUES ('Station filter: all stations together match total 2026 cases', CAST(@sum_stations AS VARCHAR(20)),
  CASE WHEN @sum_stations = @expected_cases THEN 'PASS' ELSE 'FAIL' END);

-- empty range
DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status '2020-01-01', '2020-01-31';
INSERT @r VALUES ('Empty range: all counts 0, no error', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = 0 THEN 'PASS' ELSE 'FAIL' END);

-- wrappers
DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status_period 'Annual', '2026-06-15';
INSERT @r VALUES ('Annual 2026 matches total 2026 cases', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = @expected_cases THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status_period 'Day', '2020-01-01';
INSERT @r VALUES ('Day with no cases = 0', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = 0 THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status_period 'Month', '2026-11-15';
DECLARE @nov INT = (SELECT COUNT(*) FROM cases WHERE opened_at >= '2026-11-01' AND opened_at < '2026-12-01');
INSERT @r VALUES ('Month (Nov 2026) matches the cases table', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = @nov THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status_period 'Week', '2026-11-26';   -- Thursday: week is Mon 23 Nov to Sun 29 Nov
DECLARE @wk INT = (SELECT COUNT(*) FROM cases WHERE opened_at >= '2026-11-23' AND opened_at < '2026-11-30');
INSERT @r VALUES ('Week (Mon 23 - Sun 29 Nov) matches the cases table', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = @wk THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status_period 'Bi-weekly', '2026-11-29';   -- 16 Nov to 29 Nov
DECLARE @bw INT = (SELECT COUNT(*) FROM cases WHERE opened_at >= '2026-11-16' AND opened_at < '2026-11-30');
INSERT @r VALUES ('Bi-weekly (16 - 29 Nov) matches the cases table', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = @bw THEN 'PASS' ELSE 'FAIL' END);

-- Custom 16-day range on Cases by Status (2026-06-01 to 2026-06-16)
DELETE FROM @t;
INSERT @t EXEC dbo.sp_report_cases_by_status '2026-06-01', '2026-06-16';
DECLARE @c16 INT = (SELECT COUNT(*) FROM cases WHERE opened_at >= '2026-06-01' AND opened_at < '2026-06-17');
INSERT @r VALUES ('Cases custom 16-day range (Jun 1-16) matches cases table', CAST((SELECT SUM(case_count) FROM @t) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(case_count) FROM @t) = @c16 THEN 'PASS' ELSE 'FAIL' END);

-- Report 4: Incidents & FIRs summary by crime category
DECLARE @inc TABLE (
  category_id INT, category_name VARCHAR(100), total_incidents INT,
  cognizable_count INT, non_cognizable_count INT, firs_registered INT,
  cases_opened INT, pending_review INT, percent_of_total DECIMAL(5,1)
);

BEGIN TRY EXEC dbo.sp_report_incidents_summary '2026-06-20', '2026-06-01'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Incidents report: From after To rejected', @msg, CASE WHEN @msg LIKE 'The start date is after the end date%' THEN 'PASS' ELSE 'FAIL' END);

BEGIN TRY EXEC dbo.sp_report_incidents_summary_period 'Quarter'; SET @msg='no error'; END TRY BEGIN CATCH SET @msg=ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Incidents report: Unknown period rejected', @msg, CASE WHEN @msg LIKE 'Period must be%' THEN 'PASS' ELSE 'FAIL' END);

INSERT @inc EXEC dbo.sp_report_incidents_summary '2026-06-01', '2026-06-16';
DECLARE @i16 INT = (SELECT COUNT(*) FROM incidents WHERE reported_at >= '2026-06-01' AND reported_at < '2026-06-17');
INSERT @r VALUES ('Incidents custom 16-day range (Jun 1-16) matches incidents table', CAST((SELECT SUM(total_incidents) FROM @inc) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(total_incidents) FROM @inc) = @i16 AND (SELECT COUNT(*) FROM @inc) = (SELECT COUNT(*) FROM crime_categories) THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @inc;
INSERT @inc EXEC dbo.sp_report_incidents_summary_period 'Day', '2026-06-15';
DECLARE @id1 INT = (SELECT COUNT(*) FROM incidents WHERE reported_at >= '2026-06-15' AND reported_at < '2026-06-16');
INSERT @r VALUES ('Incidents Day report matches incidents table', CAST((SELECT SUM(total_incidents) FROM @inc) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(total_incidents) FROM @inc) = @id1 THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @inc;
INSERT @inc EXEC dbo.sp_report_incidents_summary_period 'Week', '2026-06-17'; -- Mon Jun 15 - Sun Jun 21
DECLARE @iwk INT = (SELECT COUNT(*) FROM incidents WHERE reported_at >= '2026-06-15' AND reported_at < '2026-06-22');
INSERT @r VALUES ('Incidents Week report matches incidents table', CAST((SELECT SUM(total_incidents) FROM @inc) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(total_incidents) FROM @inc) = @iwk THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @inc;
INSERT @inc EXEC dbo.sp_report_incidents_summary_period 'Bi-weekly', '2026-06-17'; -- Jun 4 - Jun 17
DECLARE @ibw INT = (SELECT COUNT(*) FROM incidents WHERE reported_at >= '2026-06-04' AND reported_at < '2026-06-18');
INSERT @r VALUES ('Incidents Bi-weekly report matches incidents table', CAST((SELECT SUM(total_incidents) FROM @inc) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(total_incidents) FROM @inc) = @ibw THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @inc;
INSERT @inc EXEC dbo.sp_report_incidents_summary_period 'Month', '2026-06-17';
DECLARE @imo INT = (SELECT COUNT(*) FROM incidents WHERE reported_at >= '2026-06-01' AND reported_at < '2026-07-01');
INSERT @r VALUES ('Incidents Month report matches incidents table', CAST((SELECT SUM(total_incidents) FROM @inc) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(total_incidents) FROM @inc) = @imo THEN 'PASS' ELSE 'FAIL' END);

DELETE FROM @inc;
INSERT @inc EXEC dbo.sp_report_incidents_summary_period 'Annual', '2026-06-17';
DECLARE @iyr INT = (SELECT COUNT(*) FROM incidents WHERE reported_at >= '2026-01-01' AND reported_at < '2027-01-01');
INSERT @r VALUES ('Incidents Annual 2026 report matches incidents table', CAST((SELECT SUM(total_incidents) FROM @inc) AS VARCHAR(20)),
  CASE WHEN (SELECT SUM(total_incidents) FROM @inc) = @iyr THEN 'PASS' ELSE 'FAIL' END);

SELECT * FROM @r ORDER BY n;

-- Look at the reports themselves:
EXEC dbo.sp_report_cases_by_status '2026-10-01', '2026-11-30';
EXEC dbo.sp_report_incidents_summary '2026-06-01', '2026-06-16';
GO
