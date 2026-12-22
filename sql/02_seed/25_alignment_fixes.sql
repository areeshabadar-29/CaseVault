-- 25_alignment_fixes.sql (Requirements Audit Fixes 1 & 5)
-- Idempotent alignment patch safe on both fresh builds and existing databases:
--   1. Enforce Division scope on SP_OPS and SP_INV designations + backfill division_id on all active SP postings.
--   2. Remove case.close from DSP_INV and DIG_INV (per Access Matrix & FR-15; SHO, IC_INV, SP_INV retain close).
--   3. Add incident.view_station permission and grant to MOHARRIR so standalone Moharrirs can read station incidents.
--   4. Grant fir.view to IO so Investigation Officers can read the FIR register list.
SET QUOTED_IDENTIFIER ON;
GO

-- 1. SP posts are Division-scoped
UPDATE dbo.designations
SET scope_level = 'Division'
WHERE short_code IN ('SP_OPS', 'SP_INV')
  AND scope_level <> 'Division';
GO

-- 1b. Ensure every current SP_OPS / SP_INV posting has an explicit division_id (fail-closed Division scope)
UPDATE od
SET od.division_id = CASE
    WHEN od.officer_id = 5  THEN 1 -- SP Imran Sheikh (SP Investigation, Cantt Division)
    WHEN od.officer_id = 56 THEN 2 -- SP Tahir Abbas (SP Operations, Model Town Division)
    ELSE COALESCE(sd.division_id, 1)
  END
FROM dbo.officer_designations od
JOIN dbo.designations d        ON d.designation_id = od.designation_id
JOIN dbo.officers o            ON o.officer_id = od.officer_id
LEFT JOIN dbo.police_stations ps ON ps.station_id = COALESCE(od.station_id, o.station_id)
LEFT JOIN dbo.sub_divisions sd   ON sd.sub_division_id = COALESCE(od.sub_division_id, ps.sub_division_id)
WHERE d.short_code IN ('SP_OPS', 'SP_INV')
  AND od.is_current = 1
  AND od.division_id IS NULL;
GO

-- 2. DSP_INV and DIG_INV cannot close cases (Access Matrix Section 5 & FR-15)
DELETE dp
FROM dbo.designation_permissions dp
JOIN dbo.designations d ON d.designation_id = dp.designation_id
JOIN dbo.permissions p  ON p.permission_id = dp.permission_id
WHERE d.short_code IN ('DSP_INV', 'DIG_INV')
  AND p.code = 'case.close';
GO

-- 3. New permission so standalone Moharrir can read own station's incidents (without opening cases)
IF NOT EXISTS (SELECT 1 FROM dbo.permissions WHERE code = 'incident.view_station')
  INSERT INTO dbo.permissions (code, description)
  VALUES ('incident.view_station', 'View all incidents of own police station (Moharrir register intake)');

INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM dbo.designations d
CROSS JOIN dbo.permissions p
WHERE d.short_code = 'MOHARRIR'
  AND p.code = 'incident.view_station'
  AND NOT EXISTS (
    SELECT 1 FROM dbo.designation_permissions x
    WHERE x.designation_id = d.designation_id AND x.permission_id = p.permission_id
  );
GO

-- 4. Grant fir.view to Investigation Officer (IO) so IOs can read the FIR register
INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM dbo.designations d
CROSS JOIN dbo.permissions p
WHERE d.short_code = 'IO'
  AND p.code = 'fir.view'
  AND NOT EXISTS (
    SELECT 1 FROM dbo.designation_permissions x
    WHERE x.designation_id = d.designation_id AND x.permission_id = p.permission_id
  );
GO
