-- functions_permissions_b.sql  (Phase 11, Member B)
-- Data-driven permission and scope enforcement functions.
-- Single source of truth used by SQL procedures, triggers, API can(code) middleware, and UI /api/me/permissions.
SET QUOTED_IDENTIFIER ON;
GO

-- Resolve a case's police station (from its Original incident)
CREATE OR ALTER FUNCTION dbo.fn_case_station_id (@case_id INT)
RETURNS INT
AS
BEGIN
  DECLARE @st INT = NULL;
  SELECT TOP 1 @st = i.station_id
  FROM dbo.case_incidents ci
  JOIN dbo.incidents i ON i.incident_id = ci.incident_id
  WHERE ci.case_id = @case_id
  ORDER BY CASE WHEN ci.link_type = 'Original' THEN 0 ELSE 1 END, i.incident_id;
  RETURN @st;
END;
GO

-- dbo.fn_officer_can(@officer_id, @permission_code)
-- Returns 1 when the officer is Active, holds a current designation that grants @permission_code,
-- AND meets that designation's minimum rank level. Returns 0 otherwise (including On Leave, Suspended, Retired).
CREATE OR ALTER FUNCTION dbo.fn_officer_can (
  @officer_id      INT,
  @permission_code VARCHAR(60)
)
RETURNS BIT
AS
BEGIN
  IF @officer_id IS NULL OR @permission_code IS NULL RETURN 0;

  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks rk                  ON rk.rank_id = o.rank_id
    JOIN dbo.officer_designations od   ON od.officer_id = o.officer_id AND od.is_current = 1
    JOIN dbo.designations d            ON d.designation_id = od.designation_id
    JOIN dbo.designation_permissions dp ON dp.designation_id = d.designation_id
    JOIN dbo.permissions p             ON p.permission_id = dp.permission_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND p.code = @permission_code
      AND (d.min_rank_level IS NULL OR rk.rank_level >= d.min_rank_level)
  )
    RETURN 1;

  RETURN 0;
END;
GO

-- dbo.fn_officer_in_scope(@officer_id, @target_station_id)
-- Returns 1 when an Active officer's current designation scope covers @target_station_id:
--   System / District -> same district (or NULL district)
--   Sub-Division      -> same sub_division_id
--   Station           -> same station_id
CREATE OR ALTER FUNCTION dbo.fn_officer_in_scope (
  @officer_id        INT,
  @target_station_id INT
)
RETURNS BIT
AS
BEGIN
  IF @officer_id IS NULL RETURN 0;
  IF @target_station_id IS NULL
    RETURN CASE WHEN EXISTS (SELECT 1 FROM dbo.officers WHERE officer_id = @officer_id AND duty_status = 'Active') THEN 1 ELSE 0 END;

  DECLARE @t_sd INT, @t_div INT, @t_dist INT;
  SELECT @t_sd = ps.sub_division_id, @t_div = sd.division_id, @t_dist = sd.district_id
  FROM dbo.police_stations ps
  LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
  WHERE ps.station_id = @target_station_id;

  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
    JOIN dbo.designations d          ON d.designation_id = od.designation_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND (
        d.scope_level = 'Province'
        OR (d.scope_level IN ('District', 'System') AND (od.district_id IS NULL OR @t_dist IS NULL OR od.district_id = @t_dist))
        OR (d.scope_level = 'Division' AND (od.division_id IS NULL OR od.division_id = @t_div))
        OR (d.scope_level = 'Sub-Division' AND od.sub_division_id = @t_sd)
        OR (d.scope_level = 'Station' AND COALESCE(od.station_id, o.station_id) = @target_station_id)
      )
  )
    RETURN 1;

  RETURN 0;
END;
GO

-- dbo.fn_officer_can_in_station(@officer_id, @permission_code, @target_station_id)
-- Combined check: officer is Active, holds a current designation with sufficient rank granting @permission_code,
-- AND that designation's scope covers @target_station_id.
CREATE OR ALTER FUNCTION dbo.fn_officer_can_in_station (
  @officer_id        INT,
  @permission_code   VARCHAR(60),
  @target_station_id INT
)
RETURNS BIT
AS
BEGIN
  IF @officer_id IS NULL OR @permission_code IS NULL RETURN 0;

  DECLARE @t_sd INT = NULL, @t_div INT = NULL, @t_dist INT = NULL;
  IF @target_station_id IS NOT NULL
    SELECT @t_sd = ps.sub_division_id, @t_div = sd.division_id, @t_dist = sd.district_id
    FROM dbo.police_stations ps
    LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
    WHERE ps.station_id = @target_station_id;

  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks rk                   ON rk.rank_id = o.rank_id
    JOIN dbo.officer_designations od    ON od.officer_id = o.officer_id AND od.is_current = 1
    JOIN dbo.designations d             ON d.designation_id = od.designation_id
    JOIN dbo.designation_permissions dp ON dp.designation_id = d.designation_id
    JOIN dbo.permissions p              ON p.permission_id = dp.permission_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND p.code = @permission_code
      AND (d.min_rank_level IS NULL OR rk.rank_level >= d.min_rank_level)
      AND (
        @target_station_id IS NULL
        OR d.scope_level = 'Province'
        OR (d.scope_level IN ('District', 'System') AND (od.district_id IS NULL OR @t_dist IS NULL OR od.district_id = @t_dist))
        OR (d.scope_level = 'Division' AND (od.division_id IS NULL OR od.division_id = @t_div))
        OR (d.scope_level = 'Sub-Division' AND od.sub_division_id = @t_sd)
        OR (d.scope_level = 'Station' AND COALESCE(od.station_id, o.station_id) = @target_station_id)
      )
  )
    RETURN 1;

  RETURN 0;
END;
GO

-- dbo.fn_beat_area_id(@officer_id)
-- Returns the assigned beat area_id for an Active Beat Officer (NULL otherwise).
CREATE OR ALTER FUNCTION dbo.fn_beat_area_id (@officer_id INT)
RETURNS INT
AS
BEGIN
  IF @officer_id IS NULL RETURN NULL;
  DECLARE @area INT = NULL;
  SELECT TOP 1 @area = od.area_id
  FROM dbo.officers o
  JOIN dbo.officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
  JOIN dbo.designations d          ON d.designation_id = od.designation_id
  WHERE o.officer_id = @officer_id
    AND o.duty_status = 'Active'
    AND d.short_code = 'BEAT'
  ORDER BY od.officer_designation_id DESC;
  RETURN @area;
END;
GO

-- dbo.fn_officer_in_beat_area(@officer_id, @area_id)
-- Returns 1 only when the Active Beat Officer is explicitly assigned to @area_id (fails closed if area_id is NULL).
CREATE OR ALTER FUNCTION dbo.fn_officer_in_beat_area (
  @officer_id INT,
  @area_id    INT
)
RETURNS BIT
AS
BEGIN
  IF @officer_id IS NULL OR @area_id IS NULL RETURN 0;
  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
    JOIN dbo.designations d          ON d.designation_id = od.designation_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND d.short_code = 'BEAT'
      AND od.area_id = @area_id
  )
    RETURN 1;
  RETURN 0;
END;
GO
