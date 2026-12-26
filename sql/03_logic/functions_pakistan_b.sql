-- functions_pakistan_b.sql  (Phase 10, Member B)
-- Authority, rank, designation, and legal-section classification helpers for the Pakistani police hierarchy.
SET QUOTED_IDENTIFIER ON;
GO

-- Active officer's rank level (1 = Constable ... 11 = IG; 0 if inactive or not found)
CREATE OR ALTER FUNCTION dbo.fn_officer_rank_level (@officer_id INT)
RETURNS TINYINT
AS
BEGIN
  DECLARE @lvl TINYINT = 0;
  SELECT @lvl = r.rank_level
  FROM dbo.officers o
  JOIN dbo.ranks r ON r.rank_id = o.rank_id
  WHERE o.officer_id = @officer_id AND o.duty_status = 'Active';
  RETURN ISNULL(@lvl, 0);
END;
GO

-- Officer's current designation name
CREATE OR ALTER FUNCTION dbo.fn_officer_designation (@officer_id INT)
RETURNS VARCHAR(60)
AS
BEGIN
  DECLARE @name VARCHAR(60) = NULL;
  SELECT TOP 1 @name = d.designation_name
  FROM dbo.officer_designations od
  JOIN dbo.designations d ON d.designation_id = od.designation_id
  WHERE od.officer_id = @officer_id AND od.is_current = 1
  ORDER BY od.officer_designation_id DESC;
  RETURN @name;
END;
GO

-- 1 if Active officer is a Reporting Officer / Muharrir, Duty Officer, or SHO+ (may record complaints / draft FIRs)
CREATE OR ALTER FUNCTION dbo.fn_is_reporting_officer (@officer_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @ok BIT = 0;
  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND (
        EXISTS (
          SELECT 1
          FROM dbo.officer_designations od
          JOIN dbo.designations d ON d.designation_id = od.designation_id
          WHERE od.officer_id = o.officer_id AND od.is_current = 1
            AND d.designation_name IN ('Reporting Officer / Muharrir', 'Duty Officer', 'SHO', 'SDPO', 'SP Investigation', 'SP Operations', 'DPO/CPO')
        )
        OR EXISTS (
          SELECT 1
          FROM dbo.user_accounts ua
          JOIN dbo.roles r ON r.role_id = ua.role_id
          WHERE ua.officer_id = o.officer_id AND ua.is_active = 1
            AND r.role_name IN ('Reporting Officer', 'SHO', 'SDPO', 'SP', 'DPO/CPO')
        )
      )
  )
    SET @ok = 1;
  RETURN @ok;
END;
GO

-- 1 if Active officer holds SDPO / DSP-or-above gazetted command authority (rank_level >= 6)
CREATE OR ALTER FUNCTION dbo.fn_is_sdpo_or_above (@officer_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @ok BIT = 0;
  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND rk.rank_level >= 6
      AND (
        EXISTS (
          SELECT 1 FROM dbo.user_accounts ua JOIN dbo.roles r ON r.role_id = ua.role_id
          WHERE ua.officer_id = o.officer_id AND ua.is_active = 1
            AND r.role_name IN ('SDPO', 'SP', 'DPO/CPO', 'SHO')
        )
        OR EXISTS (
          SELECT 1 FROM dbo.officer_designations od JOIN dbo.designations d ON d.designation_id = od.designation_id
          WHERE od.officer_id = o.officer_id AND od.is_current = 1
            AND d.designation_name IN ('SDPO', 'SP Investigation', 'SP Operations', 'DPO/CPO')
        )
      )
  )
    SET @ok = 1;
  RETURN @ok;
END;
GO

-- 1 if Active officer is SP level or above (rank_level >= 7; required for JIT / Specialized Team approval)
CREATE OR ALTER FUNCTION dbo.fn_is_sp_or_above (@officer_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @ok BIT = 0;
  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND rk.rank_level >= 7
  )
    SET @ok = 1;
  RETURN @ok;
END;
GO

-- Derived cognizable flag for a case from its legal sections (never from complaint title)
CREATE OR ALTER FUNCTION dbo.fn_case_is_cognizable (@case_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @flag BIT = NULL;
  SELECT @flag = CASE WHEN MAX(CAST(ls.is_cognizable AS INT)) = 1 THEN 1 ELSE 0 END
  FROM dbo.case_incidents ci
  JOIN dbo.firs f ON f.incident_id = ci.incident_id
  JOIN dbo.fir_sections fs ON fs.fir_id = f.fir_id
  JOIN dbo.legal_sections ls ON ls.section_id = fs.section_id
  WHERE ci.case_id = @case_id AND ci.link_type = 'Original';
  RETURN ISNULL(@flag, 1);
END;
GO

-- Derived bailable flag for a case from its legal sections (if any section is non-bailable, returns 0)
CREATE OR ALTER FUNCTION dbo.fn_case_is_bailable (@case_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @flag BIT = NULL;
  SELECT @flag = CASE WHEN MIN(CAST(ls.is_bailable AS INT)) = 1 THEN 1 ELSE 0 END
  FROM dbo.case_incidents ci
  JOIN dbo.firs f ON f.incident_id = ci.incident_id
  JOIN dbo.fir_sections fs ON fs.fir_id = f.fir_id
  JOIN dbo.legal_sections ls ON ls.section_id = fs.section_id
  WHERE ci.case_id = @case_id AND ci.link_type = 'Original';
  RETURN ISNULL(@flag, 0);
END;
GO

-- Locale-independent working-day calculator for Police Order 2002 Art. 18A (Tiers 1 & 2: 7 working days).
-- Skips Saturday & Sunday (using 1900-01-01 = Monday so @@DATEFIRST cannot alter results) and active dbo.public_holidays.
CREATE OR ALTER FUNCTION dbo.fn_add_working_days (
  @start_date   DATE,
  @working_days INT
)
RETURNS DATE
AS
BEGIN
  IF @start_date IS NULL RETURN NULL;
  IF @working_days IS NULL OR @working_days <= 0 RETURN @start_date;

  DECLARE @d DATE = @start_date;
  DECLARE @added INT = 0;

  WHILE @added < @working_days
  BEGIN
    SET @d = DATEADD(DAY, 1, @d);
    -- 1900-01-01 was Monday (0): Sat=5, Sun=6 regardless of @@DATEFIRST
    IF (DATEDIFF(DAY, '19000101', @d) % 7) NOT IN (5, 6)
       AND NOT EXISTS (SELECT 1 FROM dbo.public_holidays WHERE holiday_date = @d AND is_active = 1)
    BEGIN
      SET @added = @added + 1;
    END;
  END;

  RETURN @d;
END;
GO
