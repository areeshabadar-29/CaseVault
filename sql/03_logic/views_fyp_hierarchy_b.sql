-- views_fyp_hierarchy_b.sql (FYP Phase 1)
-- Powers the 7-tier IGP -> CCPO -> 6 Divisions -> SDPO Circle Offices -> Dual-Wing Police Stations
-- Command Hierarchy Explorer, Operations vs. Investigation Wing Scorecard, and Interactive Lahore Map.
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Full 7-tier command hierarchy from Punjab Province (IGP) down to each Police Station (Thana)
CREATE OR ALTER VIEW dbo.v_lahore_command_hierarchy AS
SELECT pr.province_id,
       pr.province_name,
       pr.cpo_address,
       igp.full_name     AS igp_name,
       dt.district_id,
       dt.district_name,
       dt.is_capital_city,
       dt.regional_office_name,
       dt.total_stations_in_district,
       dt.area_sq_km     AS district_area_sq_km,
       dt.population_est AS district_population,
       dt.hq_address     AS district_hq_address,
       cpo.full_name     AS cpo_name,
       dops.full_name    AS dig_ops_name,
       dinv.full_name    AS dig_inv_name,
       dv.division_id,
       dv.division_name,
       dv.area_sq_km     AS division_area_sq_km,
       dv.population_est AS division_population,
       dv.division_hq_address,
       spops.full_name   AS sp_ops_name,
       spinv.full_name   AS sp_inv_name,
       sd.sub_division_id,
       sd.sub_division_name,
       sd.sdpo_office_address,
       sd.area_sq_km     AS circle_area_sq_km,
       sdpo.full_name    AS sdpo_ops_name,
       dspi.full_name    AS dsp_inv_name,
       ps.station_id,
       ps.station_name,
       ps.address        AS station_address,
       ps.phone          AS station_phone,
       ps.area_sq_km     AS station_area_sq_km,
       ps.latitude,
       ps.longitude,
       sho.full_name     AS sho_ops_name,
       ici.full_name     AS ic_inv_name,
       (SELECT COUNT(*) FROM dbo.police_posts pp WHERE pp.station_id = ps.station_id AND pp.is_active = 1)   AS police_post_count,
       (SELECT COUNT(*) FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.wing = 'Operations')    AS ops_officers,
       (SELECT COUNT(*) FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.wing = 'Investigation') AS inv_officers,
       (SELECT COUNT(*) FROM dbo.incidents i WHERE i.station_id = ps.station_id)                             AS incident_count,
       (SELECT COUNT(*) FROM dbo.firs f WHERE f.station_id = ps.station_id)                                  AS fir_count,
       (SELECT COUNT(*) FROM dbo.v_case_overview co WHERE co.station_id = ps.station_id AND co.status_name <> 'Closed') AS open_cases,
       (SELECT COUNT(*) FROM dbo.v_case_overview co WHERE co.station_id = ps.station_id AND co.status_name = 'Closed')  AS closed_cases
FROM dbo.police_stations ps
JOIN dbo.sub_divisions sd      ON sd.sub_division_id = ps.sub_division_id
JOIN dbo.police_divisions dv   ON dv.division_id = sd.division_id
JOIN dbo.districts dt          ON dt.district_id = dv.district_id
LEFT JOIN dbo.provinces pr     ON pr.province_id = dt.province_id
LEFT JOIN dbo.officers igp     ON igp.officer_id = pr.igp_officer_id
LEFT JOIN dbo.officers cpo     ON cpo.officer_id = dt.cpo_officer_id
LEFT JOIN dbo.officers dops    ON dops.officer_id = dt.dig_ops_officer_id
LEFT JOIN dbo.officers dinv    ON dinv.officer_id = dt.dig_inv_officer_id
LEFT JOIN dbo.officers spops   ON spops.officer_id = dv.sp_ops_officer_id
LEFT JOIN dbo.officers spinv   ON spinv.officer_id = dv.sp_inv_officer_id
LEFT JOIN dbo.officers sdpo    ON sdpo.officer_id = sd.sdpo_officer_id
LEFT JOIN dbo.officers dspi    ON dspi.officer_id = sd.dsp_inv_officer_id
LEFT JOIN dbo.officers sho     ON sho.officer_id = ps.sho_officer_id
LEFT JOIN dbo.officers ici     ON ici.officer_id = ps.ic_inv_officer_id;
GO

-- 2. Operations Wing vs. Investigation Wing Division Scorecard (with crimes per sq km)
CREATE OR ALTER VIEW dbo.v_wing_comparison AS
SELECT dv.division_id,
       dv.district_id,
       dv.division_name,
       dv.area_sq_km,
       dv.population_est,
       dv.division_hq_address,
       spops.full_name AS sp_ops_name,
       spinv.full_name AS sp_inv_name,
       COUNT(DISTINCT sd.sub_division_id) AS circle_count,
       COUNT(DISTINCT ps.station_id)      AS station_count,
       (SELECT COUNT(*) FROM dbo.officers o
        JOIN dbo.police_stations ps2 ON ps2.station_id = o.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id AND o.wing = 'Operations') AS ops_officers,
       (SELECT COUNT(*) FROM dbo.officers o
        JOIN dbo.police_stations ps2 ON ps2.station_id = o.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id AND o.wing = 'Investigation') AS inv_officers,
       (SELECT COUNT(*) FROM dbo.incidents i
        JOIN dbo.police_stations ps2 ON ps2.station_id = i.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id) AS total_incidents,
       (SELECT COUNT(*) FROM dbo.incidents i
        JOIN dbo.police_stations ps2 ON ps2.station_id = i.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id AND i.incident_status_id = 5) AS daily_register_entries,
       (SELECT COUNT(*) FROM dbo.firs f
        JOIN dbo.police_stations ps2 ON ps2.station_id = f.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id) AS firs_registered,
       (SELECT COUNT(*) FROM dbo.v_case_overview co
        JOIN dbo.police_stations ps2 ON ps2.station_id = co.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id AND co.status_name <> 'Closed') AS open_cases,
       (SELECT COUNT(*) FROM dbo.v_case_overview co
        JOIN dbo.police_stations ps2 ON ps2.station_id = co.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id AND co.status_name = 'Closed') AS closed_cases,
       (SELECT COUNT(DISTINCT fr.case_id) FROM dbo.final_reports fr
        JOIN dbo.v_case_overview co ON co.case_id = fr.case_id
        JOIN dbo.police_stations ps2 ON ps2.station_id = co.station_id
        JOIN dbo.sub_divisions sd2 ON sd2.sub_division_id = ps2.sub_division_id
        WHERE sd2.division_id = dv.division_id AND fr.report_type = 'Challan' AND fr.court_submitted_at IS NOT NULL) AS challans_filed
FROM dbo.police_divisions dv
LEFT JOIN dbo.sub_divisions sd   ON sd.division_id = dv.division_id
LEFT JOIN dbo.police_stations ps ON ps.sub_division_id = sd.sub_division_id
LEFT JOIN dbo.officers spops     ON spops.officer_id = dv.sp_ops_officer_id
LEFT JOIN dbo.officers spinv     ON spinv.officer_id = dv.sp_inv_officer_id
GROUP BY dv.division_id, dv.district_id, dv.division_name, dv.area_sq_km, dv.population_est,
         dv.division_hq_address, spops.full_name, spinv.full_name;
GO

-- 3. Police Station GPS Map Markers (for Interactive Leaflet Lahore Map)
CREATE OR ALTER VIEW dbo.v_station_map_markers AS
SELECT h.station_id,
       h.station_name,
       h.station_address,
       h.station_phone,
       h.station_area_sq_km,
       h.latitude,
       h.longitude,
       h.division_id,
       h.division_name,
       h.sub_division_id,
       h.sub_division_name,
       h.sdpo_office_address,
       h.district_id,
       h.sho_ops_name,
       h.ic_inv_name,
       h.sdpo_ops_name,
       h.dsp_inv_name,
       h.ops_officers,
       h.inv_officers,
       h.incident_count,
       h.fir_count,
       h.open_cases,
       h.closed_cases,
       CAST(CASE WHEN h.station_area_sq_km > 0 THEN h.incident_count / h.station_area_sq_km ELSE 0 END AS DECIMAL(8,2)) AS crimes_per_sq_km
FROM dbo.v_lahore_command_hierarchy h
WHERE h.latitude IS NOT NULL AND h.longitude IS NOT NULL;
GO
