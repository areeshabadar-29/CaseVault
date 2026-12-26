-- views_pakistan_b.sql  (Phase 10, Member B)
-- Views for district hierarchy, officer directory, case overview, bail register, s.161 statements,
-- case teams/JITs, Lahore crime hotspots, and advisory system flags (naming the responsible designation).
SET QUOTED_IDENTIFIER ON;
GO

-- 1. District -> Sub-Division -> Police Station hierarchy
CREATE OR ALTER VIEW dbo.v_district_hierarchy AS
SELECT d.district_id, d.district_name, d.province, d.headquarters_city,
       d.cpo_officer_id, cpo.full_name AS cpo_name,
       sd.sub_division_id, sd.sub_division_name,
       sd.sdpo_officer_id, sdpo.full_name AS sdpo_name,
       ps.station_id, ps.station_name, ps.address, ps.phone,
       ps.sho_officer_id, sho.full_name AS sho_name,
       (SELECT COUNT(*) FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.branch = 'Investigation') AS investigation_officers,
       (SELECT COUNT(*) FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.branch = 'Operations')    AS operations_officers,
       (SELECT COUNT(*) FROM dbo.officers o WHERE o.station_id = ps.station_id AND o.branch <> 'Prosecution')  AS total_officers
FROM dbo.districts d
JOIN dbo.sub_divisions sd ON sd.district_id = d.district_id
JOIN dbo.police_stations ps ON ps.sub_division_id = sd.sub_division_id
LEFT JOIN dbo.officers cpo  ON cpo.officer_id = d.cpo_officer_id
LEFT JOIN dbo.officers sdpo ON sdpo.officer_id = sd.sdpo_officer_id
LEFT JOIN dbo.officers sho  ON sho.officer_id = ps.sho_officer_id;
GO

-- 2. Full officer directory with rank, current designation(s) aggregated (one row per officer), branch, station, sub-division, district, and caseload
CREATE OR ALTER VIEW dbo.v_officer_directory AS
SELECT o.officer_id, o.full_name, o.badge_number, o.duty_status, o.branch,
       r.rank_id, r.rank_name, r.short_code AS rank_code, r.rank_level, r.bps_scale, r.is_gazetted,
       pd.designation_id,
       COALESCE(ad.all_designations, pd.designation_name) AS designation_name,
       pd.short_code AS designation_code,
       ps.station_id, ps.station_name,
       sd.sub_division_id, sd.sub_division_name,
       dist.district_id, dist.district_name,
       mgr.full_name AS reports_to,
       ISNULL(w.open_cases, 0) AS open_cases
FROM dbo.officers o
JOIN dbo.ranks r            ON r.rank_id = o.rank_id
JOIN dbo.police_stations ps ON ps.station_id = o.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
LEFT JOIN dbo.districts dist   ON dist.district_id = sd.district_id
OUTER APPLY (
  SELECT TOP 1 d.designation_id, d.designation_name, d.short_code
  FROM dbo.officer_designations od
  JOIN dbo.designations d ON d.designation_id = od.designation_id
  WHERE od.officer_id = o.officer_id AND od.is_current = 1
  ORDER BY od.officer_designation_id
) pd
OUTER APPLY (
  SELECT STRING_AGG(d.designation_name, ' + ') WITHIN GROUP (ORDER BY od.officer_designation_id) AS all_designations
  FROM dbo.officer_designations od
  JOIN dbo.designations d ON d.designation_id = od.designation_id
  WHERE od.officer_id = o.officer_id AND od.is_current = 1
) ad
LEFT JOIN dbo.officers mgr            ON mgr.officer_id = o.reports_to_officer_id
LEFT JOIN dbo.v_officer_workload w    ON w.officer_id = o.officer_id
WHERE o.branch <> 'Prosecution';
GO

-- 3. Case overview with legal sections, cognizable/bailable flags, priority, SHO, IO, sub-division & district
CREATE OR ALTER VIEW dbo.v_case_overview AS
SELECT c.case_id, c.status_id, cs.status_name, c.priority, c.opened_at, c.closed_at, c.closure_outcome,
       c.sho_officer_id, sho.full_name AS sho_name,
       inc.incident_id, inc.category_id, inc.category_name, inc.is_serious,
       inc.station_id, inc.station_name, inc.sub_division_id, inc.sub_division_name,
       inc.district_id, inc.district_name, inc.address,
       f.fir_id, CONCAT(f.fir_no, '/', f.fir_year) AS fir_label, f.narrative,
       (SELECT STRING_AGG(CONCAT(ls.law, ' ', ls.section_no), ', ') WITHIN GROUP (ORDER BY ls.section_no)
        FROM dbo.fir_sections fs JOIN dbo.legal_sections ls ON ls.section_id = fs.section_id
        WHERE fs.fir_id = f.fir_id) AS sections,
       dbo.fn_case_is_cognizable(c.case_id) AS is_cognizable,
       dbo.fn_case_is_bailable(c.case_id)   AS is_bailable,
       po.officer_id AS primary_officer_id,
       po.full_name  AS primary_officer,
       po.rank_name  AS primary_officer_rank,
       br.decision   AS latest_bail_decision
FROM dbo.cases c
JOIN dbo.case_statuses cs ON cs.status_id = c.status_id
LEFT JOIN dbo.officers sho ON sho.officer_id = c.sho_officer_id
OUTER APPLY (
  SELECT TOP 1 i.incident_id, cc.category_id, cc.category_name, cc.is_serious,
               ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name,
               dt.district_id, dt.district_name, l.address
  FROM dbo.case_incidents ci
  JOIN dbo.incidents i        ON i.incident_id = ci.incident_id
  JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
  JOIN dbo.police_stations ps ON ps.station_id = i.station_id
  LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
  LEFT JOIN dbo.districts dt     ON dt.district_id = sd.district_id
  JOIN dbo.locations l        ON l.location_id = i.location_id
  WHERE ci.case_id = c.case_id
  ORDER BY CASE WHEN ci.link_type = 'Original' THEN 0 ELSE 1 END, i.incident_id
) inc
LEFT JOIN dbo.firs f ON f.incident_id = inc.incident_id
OUTER APPLY (
  SELECT TOP 1 o.officer_id, o.full_name, rk.rank_name
  FROM dbo.case_assignments a
  JOIN dbo.officers o ON o.officer_id = a.officer_id
  JOIN dbo.ranks rk   ON rk.rank_id = o.rank_id
  WHERE a.case_id = c.case_id AND a.assignment_type = 'Primary'
    AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE))
  ORDER BY a.assignment_id DESC
) po
OUTER APPLY (
  SELECT TOP 1 b.decision FROM dbo.bail_records b
  WHERE b.case_id = c.case_id ORDER BY b.bail_id DESC
) br;
GO

-- 4. Bail register view (court outcomes only; never decided by the system)
CREATE OR ALTER VIEW dbo.v_bail_register AS
SELECT b.bail_id, b.case_id, b.participant_id, p.full_name AS accused_name,
       b.bail_type, b.court_id, ct.court_name, ct.court_type,
       b.application_date, b.decision, b.decided_on, b.conditions_note,
       b.court_order_no, b.surety_amount, b.judge_name, b.bail_bond_verified_at,
       b.recorded_by, rec.full_name AS recorded_by_name, b.recorded_at,
       co.fir_label, co.category_name, co.station_id, co.station_name, co.sub_division_id, co.district_id
FROM dbo.bail_records b
JOIN dbo.case_participants cp ON cp.participant_id = b.participant_id
JOIN dbo.persons p            ON p.person_id = cp.person_id
JOIN dbo.courts ct            ON ct.court_id = b.court_id
JOIN dbo.officers rec         ON rec.officer_id = b.recorded_by
LEFT JOIN dbo.v_case_overview co ON co.case_id = b.case_id;
GO

-- 5. Statements (CrPC s.161 Police IO vs s.164 Judicial Magistrate) view
CREATE OR ALTER VIEW dbo.v_statements_s161 AS
SELECT s.statement_id, cp.case_id, s.participant_id, p.full_name AS participant_name, cp.role_in_case,
       s.section_ref, s.statement_type, s.recorded_by_authority, s.court_id, ct.court_name,
       s.magistrate_name, s.magistrate_order_ref,
       s.recorded_by, COALESCE(s.logged_by_officer_id, s.recorded_by) AS logged_by_officer_id,
       o.full_name AS recorded_by_name, r.rank_name AS recorded_by_rank,
       s.recorded_at, COALESCE(s.summary, LEFT(CAST(s.statement_text AS VARCHAR(MAX)), 500)) AS summary,
       s.statement_text,
       co.station_id, co.station_name, co.sub_division_id, co.district_id
FROM dbo.statements s
JOIN dbo.case_participants cp ON cp.participant_id = s.participant_id
JOIN dbo.persons p            ON p.person_id = cp.person_id
JOIN dbo.officers o           ON o.officer_id = s.recorded_by
JOIN dbo.ranks r              ON r.rank_id = o.rank_id
LEFT JOIN dbo.courts ct       ON ct.court_id = s.court_id
LEFT JOIN dbo.v_case_overview co ON co.case_id = cp.case_id;
GO

-- 6. Specialized Teams / JITs view
CREATE OR ALTER VIEW dbo.v_case_teams AS
SELECT ct.team_member_id, ct.case_id, ct.team_type, ct.team_role, ct.is_current, ct.formed_at, ct.ended_at, ct.note,
       ct.officer_id, o.full_name AS officer_name, rk.rank_name, rk.short_code AS rank_code,
       ct.sho_approved_by, sho.full_name AS sho_approver_name,
       ct.sp_approved_by,  sp.full_name  AS sp_approver_name,
       co.priority, co.category_name, co.station_id, co.station_name, co.sub_division_id, co.district_id
FROM dbo.case_teams ct
JOIN dbo.officers o   ON o.officer_id = ct.officer_id
JOIN dbo.ranks rk     ON rk.rank_id = o.rank_id
JOIN dbo.officers sho ON sho.officer_id = ct.sho_approved_by
JOIN dbo.officers sp  ON sp.officer_id = ct.sp_approved_by
LEFT JOIN dbo.v_case_overview co ON co.case_id = ct.case_id;
GO

-- 7. Advisory System Flags view
-- Flags: Late FIR, Custody >24h without Magistrate order, Remand >=15 days / overdue, Overdue summons, IO overloaded.
-- Always names the designation that must act and NEVER acts or decides by itself.
CREATE OR ALTER VIEW dbo.v_system_flags AS
-- 7a. Late FIR (registered > 24 hours after report, or delay_reason recorded)
SELECT CAST('LATE_FIR' AS VARCHAR(30)) AS flag_type,
       CAST('High' AS VARCHAR(15))     AS severity,
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('firs' AS VARCHAR(30))     AS record_table,
       f.fir_id                        AS record_id,
       ci.case_id,
       CAST('SDPO' AS VARCHAR(40))     AS action_designation,
       CAST(CONCAT('FIR ', f.fir_no, '/', f.fir_year, ' registered ',
                   DATEDIFF(HOUR, i.reported_at, f.registered_at), 'h after complaint. SDPO to review delay explanation.') AS VARCHAR(400)) AS message,
       f.registered_at                 AS flagged_at
FROM dbo.firs f
JOIN dbo.incidents i       ON i.incident_id = f.incident_id
JOIN dbo.police_stations ps ON ps.station_id = f.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
LEFT JOIN dbo.case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
WHERE DATEDIFF(HOUR, i.reported_at, f.registered_at) > 24 OR f.delay_reason IS NOT NULL

UNION ALL
-- 7b. Custody over 24 hours with no Magistrate remand order (CrPC s.61)
SELECT CAST('CUSTODY_OVER_24H' AS VARCHAR(30)),
       CAST('Critical' AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('custody_records' AS VARCHAR(30)),
       v.custody_id,
       v.case_id,
       CAST('SHO' AS VARCHAR(40)),
       CAST(CONCAT('Suspect ', p.full_name, ' held ', v.hours_held, 'h (>24h CrPC s.61) with no Magistrate order. SHO must produce before Magistrate or release immediately.') AS VARCHAR(400)),
       v.must_release_by
FROM dbo.v_custody_status v
JOIN dbo.custody_records cr ON cr.custody_id = v.custody_id
JOIN dbo.persons p          ON p.person_id = v.person_id
JOIN dbo.police_stations ps ON ps.station_id = cr.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE v.status = 'In Custody' AND v.remand_days = 0 AND SYSDATETIME() > v.must_release_by

UNION ALL
-- 7c. Remand at/over 15 days or overdue remand deadline (CrPC s.167)
SELECT CAST('REMAND_OVER_15D' AS VARCHAR(30)),
       CAST('Critical' AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('custody_records' AS VARCHAR(30)),
       v.custody_id,
       v.case_id,
       CAST('SDPO' AS VARCHAR(40)),
       CAST(CONCAT('Suspect ', p.full_name, ' physical remand at ', v.remand_days, ' day(s) (CrPC s.167 limit 15 days). SDPO to verify judicial custody transfer or release.') AS VARCHAR(400)),
       v.current_deadline
FROM dbo.v_custody_status v
JOIN dbo.custody_records cr ON cr.custody_id = v.custody_id
JOIN dbo.persons p          ON p.person_id = v.person_id
JOIN dbo.police_stations ps ON ps.station_id = cr.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE v.status = 'In Custody' AND v.remand_days > 0 AND (v.remand_days >= 15 OR SYSDATETIME() > v.current_deadline)

UNION ALL
-- 7d. Overdue summons (appear_by passed while still Issued)
SELECT CAST('OVERDUE_SUMMONS' AS VARCHAR(30)),
       CAST('High' AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('summons' AS VARCHAR(30)),
       s.summons_id,
       cp.case_id,
       CAST('Investigation Officer' AS VARCHAR(40)),
       CAST(CONCAT('Summons #', s.summons_id, ' for ', p.full_name, ' overdue since ', CONVERT(VARCHAR(10), s.appear_by, 23), '. Investigation Officer to record outcome or escalate to SHO.') AS VARCHAR(400)),
       CAST(s.appear_by AS DATETIME2(0))
FROM dbo.summons s
JOIN dbo.case_participants cp ON cp.participant_id = s.participant_id
JOIN dbo.persons p            ON p.person_id = cp.person_id
JOIN dbo.case_incidents ci    ON ci.case_id = cp.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i          ON i.incident_id = ci.incident_id
JOIN dbo.police_stations ps   ON ps.station_id = i.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE s.status = 'Issued' AND s.appear_by < CAST(SYSDATETIME() AS DATE)

UNION ALL
-- 7e. IO overloaded (>= 5 active open cases)
SELECT CAST('IO_OVERLOADED' AS VARCHAR(30)),
       CAST('Medium' AS VARCHAR(15)),
       w.station_id, w.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('officers' AS VARCHAR(30)),
       w.officer_id,
       NULL,
       CAST('SHO' AS VARCHAR(40)),
       CAST(CONCAT(w.full_name, ' currently carries ', w.open_cases, ' open cases. SHO to rebalance caseload or request SP Investigation support.') AS VARCHAR(400)),
       CAST(SYSDATETIME() AS DATETIME2(0))
FROM dbo.v_officer_workload w
JOIN dbo.police_stations ps ON ps.station_id = w.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE w.open_cases >= 5

UNION ALL
-- 7f. Overdue Challan (aligned 1-to-1 with CrPC s.173(1) 14d deadline + 3d interim window & actual court_submitted_at)
SELECT CAST('OVERDUE_CHALLAN' AS VARCHAR(30)),
       CAST(CASE WHEN DATEDIFF(DAY, f.registered_at, SYSDATETIME()) > 17 THEN 'Critical' ELSE 'High' END AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('cases' AS VARCHAR(30)),
       c.case_id,
       c.case_id,
       CAST('In-Charge Investigation' AS VARCHAR(40)),
       CAST(CONCAT('Case #', c.case_id, ' (FIR ', f.fir_no, '/', f.fir_year, ') has no court-filed s.173 report past due date ',
                   CONVERT(VARCHAR(10), COALESCE(c.challan_due_at, DATEADD(DAY, ISNULL(st_cfg.challan_days, 14), f.registered_at)), 23),
                   CASE WHEN DATEDIFF(DAY, f.registered_at, SYSDATETIME()) > 17
                        THEN ' (>17d statutory limit).'
                        ELSE ' (Interim Challan required within 3d under CrPC s.173(1)).' END,
                   ' In-Charge Investigation to expedite filing.') AS VARCHAR(400)),
       COALESCE(c.challan_due_at, DATEADD(DAY, ISNULL(st_cfg.challan_days, 14), f.registered_at))
FROM dbo.cases c
JOIN dbo.case_incidents ci     ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i           ON i.incident_id = ci.incident_id
JOIN dbo.firs f                ON f.incident_id = i.incident_id
JOIN dbo.police_stations ps    ON ps.station_id = i.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
OUTER APPLY (
  SELECT TOP 1 TRY_CAST(setting_value AS INT) AS challan_days
  FROM dbo.system_settings WHERE setting_key = 'challan_days'
) st_cfg
WHERE c.status_id NOT IN (5, 24, 25, 26, 27)
  AND CAST(COALESCE(c.challan_due_at, DATEADD(DAY, ISNULL(st_cfg.challan_days, 14), f.registered_at)) AS DATE) < CAST(SYSDATETIME() AS DATE)
  AND NOT EXISTS (
    SELECT 1 FROM dbo.final_reports fr
    WHERE fr.case_id = c.case_id
      AND fr.magistrate_decision <> 'Rejected'
      AND fr.court_submitted_at IS NOT NULL
  )

UNION ALL
-- 7f2. Permanent Custody 24h / Remand Overdue Breach Flag (never erased by a late remand or late release!)
SELECT CAST('CUSTODY_LATE_BREACH' AS VARCHAR(30)),
       CAST('Critical' AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('custody_records' AS VARCHAR(30)),
       cr.custody_id,
       cp.case_id,
       CAST('SDPO' AS VARCHAR(40)),
       CAST(CONCAT('Audited CrPC s.61/167 breach: suspect ', p.full_name, ' exceeded custody deadline by ',
                   ISNULL(cr.breach_hours, 0), 'h before late order/production/release. Permanently flagged for SDPO review.') AS VARCHAR(400)),
       COALESCE(cr.breach_flagged_at, cr.must_release_by)
FROM dbo.custody_records cr
JOIN dbo.case_participants cp  ON cp.participant_id = cr.participant_id
JOIN dbo.persons p             ON p.person_id = cp.person_id
JOIN dbo.police_stations ps    ON ps.station_id = cr.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE cr.had_24h_breach = 1

UNION ALL
-- 7g. Public Prosecutor scrutiny overdue (>3 days under PCPSA 2006 s.9(5))
SELECT CAST('PROSECUTION_OVERDUE' AS VARCHAR(30)),
       CAST('High' AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('prosecution_reviews' AS VARCHAR(30)),
       pr.review_id,
       pr.case_id,
       CAST('Public Prosecutor' AS VARCHAR(40)),
       CAST(CONCAT('Report #', pr.report_id, ' (Case #', pr.case_id, ') pending scrutiny with ', p.full_name,
                   ' past 3-day PCPSA 2006 s.9(5) deadline (due ', CONVERT(VARCHAR(10), pr.scrutiny_due_at, 23), ').') AS VARCHAR(400)),
       pr.scrutiny_due_at
FROM dbo.prosecution_reviews pr
JOIN dbo.prosecutors p         ON p.prosecutor_id = pr.prosecutor_id
JOIN dbo.case_incidents ci     ON ci.case_id = pr.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i           ON i.incident_id = ci.incident_id
JOIN dbo.police_stations ps    ON ps.station_id = i.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE pr.status = 'Under Scrutiny'
  AND SYSDATETIME() > pr.scrutiny_due_at

UNION ALL
-- 7h. Article 18A Standing Board transfer past statutory 7/7/30-day deadline
SELECT CAST('ART18A_OVERDUE' AS VARCHAR(30)),
       CAST('High' AS VARCHAR(15)),
       ps.station_id, ps.station_name, sd.sub_division_id, sd.sub_division_name, sd.district_id,
       CAST('investigation_transfers' AS VARCHAR(30)),
       t.transfer_id,
       t.case_id,
       CAST(ISNULL(t.competent_authority_role, 'DIG_INV') AS VARCHAR(40)),
       CAST(CONCAT('Art. 18A Transfer #', t.transfer_id, ' (Tier ', t.transfer_number, ', Case #', t.case_id,
                   ') past statutory decision due date ', CONVERT(VARCHAR(10), t.due_by_date, 23), '.') AS VARCHAR(400)),
       CAST(t.due_by_date AS DATETIME2(0))
FROM dbo.investigation_transfers t
JOIN dbo.case_incidents ci     ON ci.case_id = t.case_id AND ci.link_type = 'Original'
JOIN dbo.incidents i           ON i.incident_id = ci.incident_id
JOIN dbo.police_stations ps    ON ps.station_id = i.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
WHERE t.status = 'Pending'
  AND t.due_by_date IS NOT NULL
  AND CAST(SYSDATETIME() AS DATE) > t.due_by_date;
GO

-- 8. Lahore Crime Hotspots view (feeds GET /api/hotspots)
CREATE OR ALTER VIEW dbo.v_lahore_hotspots AS
SELECT l.location_id, l.address, l.latitude, l.longitude,
       a.area_id, a.area_name,
       ps.station_id, ps.station_name,
       sd.sub_division_id, sd.sub_division_name,
       sd.district_id,
       i.category_id, cc.category_name,
       COUNT(i.incident_id) AS incident_count,
       SUM(CASE WHEN c.case_id IS NOT NULL AND cs.status_name <> 'Closed' THEN 1 ELSE 0 END) AS open_cases,
       AVG(DATEPART(HOUR, i.occurred_at)) AS avg_hour
FROM dbo.incidents i
JOIN dbo.locations l        ON l.location_id = i.location_id
JOIN dbo.areas a            ON a.area_id = l.area_id
JOIN dbo.police_stations ps ON ps.station_id = i.station_id
LEFT JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
JOIN dbo.crime_categories cc ON cc.category_id = i.category_id
LEFT JOIN dbo.case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
LEFT JOIN dbo.cases c           ON c.case_id = ci.case_id
LEFT JOIN dbo.case_statuses cs  ON cs.status_id = c.status_id
WHERE l.latitude IS NOT NULL AND l.longitude IS NOT NULL
GROUP BY l.location_id, l.address, l.latitude, l.longitude,
         a.area_id, a.area_name, ps.station_id, ps.station_name,
         sd.sub_division_id, sd.sub_division_name, sd.district_id,
         i.category_id, cc.category_name;
GO
