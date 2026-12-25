-- =====================================================================
-- test_phase12_fyp_hierarchy_b.sql (FYP Phase 1 — Dual-Wing & 6-Division Lahore)
-- Run with: sqlcmd -S localhost -d casevault -E -C -I -i sql/06_tests/test_phase12_fyp_hierarchy_b.sql
-- Expected: EVERY row shows PASS.
-- =====================================================================
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(140), result VARCHAR(4), detail VARCHAR(200));
DECLARE @n INT, @n2 INT, @area DECIMAL(10,2);

-- 1. Provincial CPO & IGP Punjab
SELECT @n = COUNT(*) FROM dbo.provinces pr JOIN dbo.officers o ON o.officer_id = pr.igp_officer_id JOIN dbo.ranks rk ON rk.rank_id = o.rank_id WHERE pr.province_name = 'Punjab' AND rk.rank_level = 11;
INSERT @r VALUES ('1.1 Punjab Province seeded at CPO Mall Road headed by IGP (rank 11, BPS-22)', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('matched=', @n));

-- 2. Lahore District 1,772 km^2 + DIG Operations & DIG Investigation
SELECT @n = COUNT(*) FROM dbo.districts WHERE district_id = 1 AND area_sq_km = 1772.00 AND dig_ops_officer_id IS NOT NULL AND dig_inv_officer_id IS NOT NULL;
INSERT @r VALUES ('1.2 Lahore District has 1,772 km^2 area + DIG Operations & DIG Investigation wings', CASE WHEN @n = 1 THEN 'PASS' ELSE 'FAIL' END, CONCAT('matched=', @n));

-- 3. All 6 Real Lahore Police Divisions summing to 1,772.00 km^2
SELECT @n = COUNT(*), @area = SUM(area_sq_km) FROM dbo.police_divisions WHERE district_id = 1 AND sp_ops_officer_id IS NOT NULL AND sp_inv_officer_id IS NOT NULL;
INSERT @r VALUES ('1.3 All 6 real Lahore Police Divisions seeded with SP Ops + SP Inv totaling 1,772 km^2', CASE WHEN @n = 6 AND @area = 1772.00 THEN 'PASS' ELSE 'FAIL' END, CONCAT('divisions=', @n, ', total_area=', @area));

-- 4. SDPO Circle Offices (DSP/ASP residence/workplace) & Dual-Wing DSPs (10 official Lahore circles)
SELECT @n = COUNT(*) FROM dbo.sub_divisions WHERE division_id IS NOT NULL AND sdpo_office_address IS NOT NULL AND sdpo_officer_id IS NOT NULL AND dsp_inv_officer_id IS NOT NULL;
INSERT @r VALUES ('1.4 All 10 SDPO Circles linked to Divisions with real SDPO Circle Office addresses & DSP Ops/Inv', CASE WHEN @n = 10 THEN 'PASS' ELSE 'FAIL' END, CONCAT('circles=', @n));

-- 5. All 11 representative Lahore Police Stations (of 84) have GPS coordinates, area_sq_km, SHO (Ops) & In-Charge Investigation
SELECT @n = COUNT(*) FROM dbo.police_stations WHERE latitude IS NOT NULL AND longitude IS NOT NULL AND area_sq_km > 0 AND sho_officer_id IS NOT NULL AND ic_inv_officer_id IS NOT NULL;
INSERT @r VALUES ('1.5 All 11 representative Lahore Police Stations have GPS coords, area_sq_km, SHO (Ops) & I/C Investigation', CASE WHEN @n = 11 THEN 'PASS' ELSE 'FAIL' END, CONCAT('stations=', @n));

-- 6. All 12 ranks carry typical_office & distinct ASP (rank_id = 12) and DSP (rank_id = 6) at BPS-17
SELECT @n = COUNT(*) FROM dbo.ranks WHERE typical_office IS NOT NULL AND equivalent_title IS NOT NULL;
SELECT @n2 = COUNT(*) FROM dbo.ranks WHERE short_code IN ('ASP', 'DSP') AND bps_scale = 17 AND rank_level = 6;
INSERT @r VALUES ('1.6 All 12 ranks carry workplace office metadata and distinct ASP/DSP at BPS-17 (level 6)', CASE WHEN @n = 12 AND @n2 = 2 THEN 'PASS' ELSE 'FAIL' END, CONCAT('ranks=', @n, ', asp_dsp=', @n2));

-- 7. Dual-Wing RBAC Separation (Police Order 2002 Art. 18)
INSERT @r VALUES ('2.1 In-Charge Investigation (64) CAN assign IOs & forward challans in Gulberg, CANNOT register FIRs (Ops only)',
  CASE WHEN dbo.fn_officer_can_in_station(64, 'case.assign', 1) = 1
        AND dbo.fn_officer_can_in_station(64, 'finalreport.forward', 1) = 1
        AND dbo.fn_officer_can(64, 'fir.register') = 0
        AND dbo.fn_officer_can(64, 'incident.review') = 0 THEN 'PASS' ELSE 'FAIL' END,
  'IC_INV Investigation Wing isolation');

INSERT @r VALUES ('2.2 DSP Investigation Model Town (63) CAN review Model Town (2) challans, DENIED in Gulberg (1) & SP approve',
  CASE WHEN dbo.fn_officer_can_in_station(63, 'finalreport.review', 2) = 1
        AND dbo.fn_officer_can_in_station(63, 'finalreport.review', 1) = 0
        AND dbo.fn_officer_can(63, 'finalreport.approve') = 0 THEN 'PASS' ELSE 'FAIL' END,
  'DSP_INV sub-division scope');

INSERT @r VALUES ('2.3 DIG Investigation (62) CAN approve challans & create JITs across Lahore; DIG Ops (61) & IGP (60) are read-only oversight',
  CASE WHEN dbo.fn_officer_can(62, 'finalreport.approve') = 1 AND dbo.fn_officer_can(62, 'team.create') = 1
        AND dbo.fn_officer_can(61, 'district.read') = 1 AND dbo.fn_officer_can(61, 'fir.register') = 0
        AND dbo.fn_officer_can(60, 'district.read') = 1 AND dbo.fn_officer_can(60, 'audit.view') = 1
        AND dbo.fn_officer_can(60, 'case.assign') = 0 THEN 'PASS' ELSE 'FAIL' END,
  'DIG & IGP executive separation');

-- 8. Phase 1 Views return complete expected rows (11 representative stations across 6 divisions)
SELECT @n = COUNT(*) FROM dbo.v_lahore_command_hierarchy;
SELECT @n2 = COUNT(*) FROM dbo.v_wing_comparison;
INSERT @r VALUES ('3.1 v_lahore_command_hierarchy (11 stations) and v_wing_comparison (6 divisions) return complete datasets',
  CASE WHEN @n = 11 AND @n2 = 6 THEN 'PASS' ELSE 'FAIL' END, CONCAT('hierarchy=', @n, ', divisions=', @n2));

SELECT @n = COUNT(*) FROM dbo.v_station_map_markers WHERE latitude BETWEEN 31.3 AND 31.7 AND longitude BETWEEN 74.1 AND 74.5;
INSERT @r VALUES ('3.2 v_station_map_markers returns all 11 stations with valid Lahore GPS coordinates',
  CASE WHEN @n = 11 THEN 'PASS' ELSE 'FAIL' END, CONCAT('valid_markers=', @n));

SELECT * FROM @r ORDER BY n;
GO
