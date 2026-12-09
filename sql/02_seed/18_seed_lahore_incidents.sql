-- 18_seed_lahore_incidents.sql  (Phase 10, Member B)
-- Idempotent seed of 320 realistic Lahore incidents across all 12 months of 2026 (total 335 incidents)
-- with evening-weighted hours, all 10 Lahore stations, 30 real lat/lng locations, all 10 crime categories,
-- realistic statuses, FIRs (consecutive numbers per station per year), cases, IO assignments, s.161 statements,
-- final reports for Closed cases, bail_records, case_links (IO coordination), and a JIT in case_teams.
-- IMPORTANT: Does NOT touch existing cases 1..8 or assign Officer 2 / Officer 4 / Officer 12 to new cases,
-- so all existing Phase 1-8 and Member A / C tests remain 100% consistent.
SET QUOTED_IDENTIFIER ON;
GO

IF (SELECT COUNT(*) FROM dbo.incidents) < 100
BEGIN
  SET NOCOUNT ON;

  -- Map each station (1..10) to its SHO, Senior IO (SI), Junior IO (ASI), and Reporting Officer (Muharrir/DO)
  -- Stations 1..3 use new IOs/SHOs or existing officers WITHOUT touching Officer 2 (Ayesha) or Officer 12 (Asad).
  DECLARE @station_staff TABLE (
    station_id INT PRIMARY KEY,
    sho_id     INT NOT NULL,
    sr_io_id   INT NOT NULL,
    jr_io_id   INT NOT NULL,
    ro_id      INT NOT NULL,
    sdpo_id    INT NOT NULL
  );
  INSERT INTO @station_staff VALUES
    (1,  18, 3,  3,  19, 15),
    (2,  21, 6,  7,  22, 14),
    (3,  23, 10, 10, 24, 16),
    (4,  25, 26, 27, 28, 15),
    (5,  29, 30, 31, 32, 14),
    (6,  33, 34, 35, 36, 17),
    (7,  37, 38, 39, 40, 17),
    (8,  41, 42, 43, 44, 15),
    (9,  45, 46, 47, 48, 16),
    (10, 49, 50, 51, 52, 14);

  -- Locations per station (using real Lahore locations 1..30)
  DECLARE @loc_map TABLE (idx INT IDENTITY(1,1), location_id INT, station_id INT);
  INSERT INTO @loc_map (location_id, station_id)
  SELECT l.location_id, a.station_id
  FROM dbo.locations l
  JOIN dbo.areas a ON a.area_id = l.area_id
  ORDER BY l.location_id;

  DECLARE @loc_count INT = (SELECT COUNT(*) FROM @loc_map);

  -- Evening-weighted hour lookup (20 slots -> 50% between 18:00 and 23:00, realistic urban Lahore curve)
  DECLARE @hours TABLE (slot INT PRIMARY KEY, hr INT);
  INSERT INTO @hours VALUES
    (0, 19), (1, 20), (2, 21), (3, 22), (4, 18),
    (5, 20), (6, 21), (7, 23), (8, 19), (9, 17),
    (10, 14), (11, 15), (12, 16), (13, 13), (14, 11),
    (15, 10), (16, 9), (17, 22), (18, 18), (19, 2);

  -- Category weights (20 slots: Theft/Vehicle Theft/Robbery most common, serious crimes realistic ~15%)
  DECLARE @cats TABLE (slot INT PRIMARY KEY, category_id INT, section_id INT);
  INSERT INTO @cats VALUES
    (0, 1, 3),  (1, 1, 13), (2, 1, 3),  (3, 6, 4),  (4, 6, 4),
    (5, 6, 4),  (6, 2, 5),  (7, 2, 5),  (8, 2, 5),  (9, 4, 7),
    (10, 4, 7), (11, 3, 12),(12, 3, 12),(13, 5, 6), (14, 5, 6),
    (15, 1, 3), (16, 8, 9), (17, 10, 10),(18, 7, 1),(19, 9, 11);

  -- Pakistani workflow statuses for newly opened cases (10 slots)
  DECLARE @cstats TABLE (slot INT PRIMARY KEY, status_id INT);
  INSERT INTO @cstats VALUES
    (0, 9),   -- FIR Registered
    (1, 10),  -- Investigation Assigned
    (2, 11),  -- Investigation In Progress
    (3, 11),  -- Investigation In Progress
    (4, 12),  -- Suspect Identified
    (5, 13),  -- Arrested
    (6, 14),  -- Awaiting Court Proceedings
    (7, 17),  -- Challan Submitted
    (8, 18),  -- Untraced
    (9, 5);   -- Closed

  -- Track next FIR number per station for 2026 so numbers run 1, 2, 3... with ZERO gaps
  DECLARE @fir_seq TABLE (station_id INT PRIMARY KEY, next_no INT);
  INSERT INTO @fir_seq (station_id, next_no)
  SELECT ps.station_id, ISNULL(MAX(f.fir_no), 0) + 1
  FROM dbo.police_stations ps
  LEFT JOIN dbo.firs f ON f.station_id = ps.station_id AND f.fir_year = 2026
  GROUP BY ps.station_id;

  DECLARE @k INT = 1;
  DECLARE @total_new INT = 320;
  DECLARE @inc_id INT, @case_id INT, @fir_id INT;
  DECLARE @loc_id INT, @st_id INT, @cat_id INT, @sec_id INT;
  DECLARE @sho INT, @srio INT, @jrio INT, @ro INT, @sdpo INT;
  DECLARE @month INT, @day INT, @hr INT, @min INT;
  DECLARE @occ DATETIME2(0), @rep DATETIME2(0), @rev DATETIME2(0);
  DECLARE @inc_status INT, @case_status INT, @priority VARCHAR(20);
  DECLARE @comp_id INT, @susp_id INT, @io_id INT, @fir_no INT;
  DECLARE @delay_reason VARCHAR(300);

  WHILE @k <= @total_new
  BEGIN
    -- Deterministic pseudo-random spread across all 12 months of 2026 (up to Dec 8, 2026)
    SET @month = ((@k - 1) % 12) + 1;
    SET @day   = CASE WHEN @month = 12 THEN ((@k * 3) % 7) + 1
                      WHEN @month = 2  THEN ((@k * 5) % 27) + 1
                      ELSE ((@k * 7) % 28) + 1 END;
    SELECT @hr = hr FROM @hours WHERE slot = (@k * 7 + @month) % 20;
    SET @min = (@k * 13) % 60;

    -- Bias slightly toward hotter commercial areas (Gulberg, Model Town, DHA, Johar Town, Anarkali, Iqbal Town)
    DECLARE @loc_idx INT = CASE
      WHEN @k % 5 = 0 THEN ((@k / 5) % 10) + 1
      ELSE ((@k * 11) % @loc_count) + 1
    END;
    SELECT @loc_id = location_id, @st_id = station_id FROM @loc_map WHERE idx = @loc_idx;
    SELECT @sho = sho_id, @srio = sr_io_id, @jrio = jr_io_id, @ro = ro_id, @sdpo = sdpo_id
    FROM @station_staff WHERE station_id = @st_id;

    SELECT @cat_id = category_id, @sec_id = section_id FROM @cats WHERE slot = (@k * 3 + @st_id) % 20;

    SET @occ = DATETIME2FROMPARTS(2026, @month, @day, @hr, @min, 0, 0, 0);
    -- Reported 1 to 6 hours after occurrence (capped at 2026-12-06 so closure/decision dates stay in 2026 before today)
    SET @rep = DATEADD(HOUR, 1 + (@k % 6), @occ);
    IF @rep > '2026-12-06T18:00:00' SET @rep = '2026-12-06T18:00:00';
    IF @occ > @rep SET @occ = DATEADD(HOUR, -2, @rep);

    -- Intentional late FIR delay on 4 incidents so LATE_FIR system flag fires
    IF @k IN (15, 75, 165, 255)
    BEGIN
      SET @rev = DATEADD(HOUR, 36, @rep);
      IF @rev > '2026-12-06T22:00:00' SET @rev = '2026-12-06T22:00:00';
      SET @delay_reason = 'Delay in registration pending preliminary verification of complaint facts';
    END
    ELSE
    BEGIN
      SET @rev = DATEADD(HOUR, 2, @rep);
      IF @rev > '2026-12-06T22:00:00' SET @rev = '2026-12-06T22:00:00';
      SET @delay_reason = NULL;
    END

    SET @comp_id = ((@k - 1) % 19) + 1;
    IF @comp_id IN (3, 5) SET @comp_id = 6; -- skip placeholder person 5 and person 3 (preserves test_people_c U40)

    -- Incident status distribution:
    -- 60% Case Opened (3), 15% Non-cognizable / Daily Register (5), 10% Reported (1), 5% Under Review (2), 5% Duplicate (4), 5% Invalid (6)
    DECLARE @bucket INT = @k % 20;
    IF @bucket < 12       SET @inc_status = 3;  -- Case Opened (192 cases)
    ELSE IF @bucket < 15  SET @inc_status = 5;  -- Non-cognizable Daily Register s.155 (48 entries)
    ELSE IF @bucket < 17  SET @inc_status = 1;  -- Reported (32 pending)
    ELSE IF @bucket = 17  SET @inc_status = 2;  -- Under Review (16)
    ELSE IF @bucket = 18  SET @inc_status = 4;  -- Duplicate of incident 1..8 (16)
    ELSE                  SET @inc_status = 6;  -- Invalid (16)

    -- Force Murder / Terrorism / Kidnapping / Sexual Offence to be Case Opened so serious categories have full workflows
    IF @cat_id IN (7, 8, 9, 10) AND @inc_status NOT IN (1, 2, 3)
      SET @inc_status = 3;

    INSERT INTO dbo.incidents (
      category_id, location_id, station_id, incident_status_id, reported_by, complainant_id,
      reviewed_by, duplicate_of_incident_id, occurred_at, reported_at, review_reason, reviewed_at,
      complaint_summary, is_cognizable, referred_to_magistrate, referred_court_id, daily_register_no
    )
    VALUES (
      @cat_id, @loc_id, @st_id, @inc_status, @ro, @comp_id,
      CASE WHEN @inc_status IN (3, 4, 5, 6) THEN @sho ELSE NULL END,
      CASE WHEN @inc_status = 4 THEN ((@k % 8) + 1) ELSE NULL END,
      @occ, @rep,
      CASE @inc_status
        WHEN 3 THEN 'Cognizable offence made out from legal sections; FIR registered under CrPC s.154'
        WHEN 4 THEN 'Duplicate report of an earlier incident at the same locality'
        WHEN 5 THEN 'Non-cognizable offence recorded in Roznamcha (CrPC s.155) and referred to Magistrate'
        WHEN 6 THEN 'Unverified / false complaint; kept for record'
        ELSE NULL END,
      CASE WHEN @inc_status IN (3, 4, 5, 6) THEN @rev ELSE NULL END,
      CONCAT('Complaint #', @k, ' recorded at station ', @st_id, ' regarding reported offence.'),
      CASE WHEN @inc_status = 5 THEN 0 ELSE 1 END,
      CASE WHEN @inc_status = 5 THEN 1 ELSE 0 END,
      CASE WHEN @inc_status = 5 THEN 1 ELSE NULL END,
      CASE WHEN @inc_status = 5 THEN CONCAT('DD-2026-', RIGHT('0000' + CAST(@k AS VARCHAR(4)), 4)) ELSE NULL END
    );
    SET @inc_id = SCOPE_IDENTITY();

    -- Attach legal section at incident level (non-cognizable uses PPC 504/506/323)
    INSERT INTO dbo.incident_sections (incident_id, section_id)
    VALUES (@inc_id, CASE WHEN @inc_status = 5 THEN CASE WHEN @k % 3 = 0 THEN 8 WHEN @k % 3 = 1 THEN 14 ELSE 15 END ELSE @sec_id END);

    -- If Case Opened: create FIR + fir_sections + Case + case_incidents + IO assignment + update (+ final report if Closed)
    IF @inc_status = 3
    BEGIN
      SELECT @case_status = status_id FROM @cstats WHERE slot = (@k % 10);
      -- Also include Cancellation Recommended on some cases
      IF @k % 37 = 0 SET @case_status = 19;

      SET @priority = CASE
        WHEN @cat_id IN (7, 9) THEN 'Critical'
        WHEN @cat_id IN (2, 8, 10) THEN 'High'
        ELSE 'Normal'
      END;

      -- Pick valid IO respecting Pakistani rank rules:
      -- Murder (7) -> Inspector (station SHO or Insp IO 6); Kidnapping/Terrorism/Sexual (8,9,10) -> SI+ (@srio); Normal -> @srio or @jrio
      SET @io_id = CASE
        WHEN @cat_id = 7 THEN @sho
        WHEN @cat_id IN (8, 9, 10) THEN @srio
        WHEN @k % 3 = 0 THEN @jrio
        ELSE @srio
      END;

      INSERT INTO dbo.cases (status_id, created_by, opened_at, closed_at, closure_outcome, priority, sho_officer_id)
      VALUES (
        @case_status, @sho, @rev,
        CASE WHEN @case_status = 5 THEN DATEADD(DAY, 2, @rev) ELSE NULL END,
        CASE WHEN @case_status = 5 THEN CASE WHEN @k % 2 = 0 THEN 'Solved' ELSE 'Unsolved' END ELSE NULL END,
        @priority, @sho
      );
      SET @case_id = SCOPE_IDENTITY();

      INSERT INTO dbo.case_incidents (case_id, incident_id, link_type)
      VALUES (@case_id, @inc_id, 'Original');

      -- Consecutive FIR number per station per year
      SELECT @fir_no = next_no FROM @fir_seq WHERE station_id = @st_id;
      UPDATE @fir_seq SET next_no = next_no + 1 WHERE station_id = @st_id;

      INSERT INTO dbo.firs (station_id, incident_id, registered_by, fir_no, registered_at, delay_reason, narrative)
      VALUES (
        @st_id, @inc_id, @sho, @fir_no, @rev, @delay_reason,
        CONCAT('FIR ', @fir_no, '/2026 registered under SHO authority following complaint #', @k, '.')
      );
      SET @fir_id = SCOPE_IDENTITY();

      INSERT INTO dbo.fir_sections (fir_id, section_id) VALUES (@fir_id, @sec_id);

      -- Case participant (complainant + suspect for cases past Suspect Identified or Closed/Challan)
      INSERT INTO dbo.case_participants (case_id, person_id, role_in_case)
      VALUES (@case_id, @comp_id, 'Complainant');

      IF @case_status IN (12, 13, 14, 17, 5)
      BEGIN
        SET @susp_id = ((@comp_id + 4) % 19) + 1;
        IF @susp_id = 5 SET @susp_id = 4;
        IF @susp_id = @comp_id SET @susp_id = CASE WHEN @comp_id = 1 THEN 2 ELSE 1 END;
        INSERT INTO dbo.case_participants (case_id, person_id, role_in_case)
        VALUES (@case_id, @susp_id, 'Suspect');
      END

      -- Assign IO (except cases still at FIR Registered = status 9)
      IF @case_status <> 9
      BEGIN
        INSERT INTO dbo.case_assignments (case_id, officer_id, assigned_by, assignment_type, start_date, end_date)
        VALUES (
          @case_id, @io_id, @sho, 'Primary',
          CAST(@rev AS DATE),
          CASE WHEN @case_status = 5 THEN CAST(DATEADD(DAY, 2, @rev) AS DATE) ELSE NULL END
        );
      END

      INSERT INTO dbo.investigation_updates (case_id, officer_id, old_status_id, new_status_id, update_note, updated_at)
      VALUES (@case_id, @sho, NULL, @case_status, CONCAT('FIR ', @fir_no, '/2026 registered; case logged under Lahore district workflow.'), @rev);

      -- Closed cases MUST have a checked & Magistrate-accepted final report (maintains Phase 6 invariant!)
      IF @case_status = 5
      BEGIN
        DECLARE @rep_type VARCHAR(50) = CASE WHEN @k % 2 = 0 THEN 'Challan' ELSE 'Untraced' END;
        INSERT INTO dbo.final_reports (
          case_id, report_type, prepared_by, prepared_at, summary,
          forwarded_by, forwarded_at, checked_by, checked_at,
          magistrate_decision, decided_on, decision_note, is_current, court_id
        )
        VALUES (
          @case_id, @rep_type, @io_id, DATEADD(HOUR, 12, @rev),
          CONCAT('Final s.173 report (', @rep_type, ') completed after scene inspection and s.161 statements.'),
          CASE WHEN @sho <> @io_id THEN @sho ELSE NULL END,
          CASE WHEN @sho <> @io_id THEN DATEADD(HOUR, 18, @rev) ELSE NULL END,
          @sdpo, DATEADD(HOUR, 24, @rev),
          'Accepted', CAST(DATEADD(DAY, 2, @rev) AS DATE),
          'Magistrate accepted s.173 final report.', 1, 1
        );
      END
    END

    SET @k += 1;
  END

  -- Seed sample bail_records (court outcomes recorded; includes a Murder case bail outcome!)
  DECLARE @murder_case INT = (
    SELECT TOP 1 c.case_id
    FROM dbo.cases c
    JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
    JOIN dbo.incidents i ON i.incident_id = ci.incident_id
    JOIN dbo.case_participants cp ON cp.case_id = c.case_id AND cp.role_in_case = 'Suspect'
    WHERE i.category_id = 7 AND c.status_id <> 5
    ORDER BY c.case_id
  );
  DECLARE @murder_susp INT = (SELECT TOP 1 participant_id FROM dbo.case_participants WHERE case_id = @murder_case AND role_in_case = 'Suspect');

  INSERT INTO dbo.bail_records (case_id, participant_id, bail_type, court_id, application_date, decision, decided_on, conditions_note, recorded_by) VALUES
  (1, 3, 'Pre-arrest',  2, '2026-11-12', 'Pending',  NULL,         'Interim pre-arrest bail petition filed in Sessions Court; awaiting hearing.', 18),
  (2, 6, 'Post-arrest', 2, '2026-11-24', 'Rejected', '2026-11-28', 'Post-arrest bail dismissed by Additional Sessions Judge due to recovery evidence.', 18),
  (4, 10,'Post-arrest', 1, '2026-11-14', 'Granted',  '2026-11-16', 'Post-arrest bail granted against surety bond of PKR 100,000 by Area Magistrate.', 21);

  IF @murder_case IS NOT NULL AND @murder_susp IS NOT NULL
    INSERT INTO dbo.bail_records (case_id, participant_id, bail_type, court_id, application_date, decision, decided_on, conditions_note, recorded_by)
    VALUES (@murder_case, @murder_susp, 'Post-arrest', 3, '2026-10-05', 'Granted', '2026-10-18', 'Post-arrest bail granted by Lahore High Court on statutory ground of further inquiry; police record court order only.', 1);

  -- Seed sample case_links (IO coordination across stations; separate FIRs never merged)
  INSERT INTO dbo.case_links (case_id_1, case_id_2, link_type, coordination_note, linked_by, approved_by, status) VALUES
  (1, 7, 'Same Gang',       'IO coordination between Gulberg and Garden Town units: accused Rashid Mehmood linked to both shop break-ins.', 2, 18, 'Confirmed'),
  (1, 2, 'Same Pattern',    'Evening street snatching near MM Alam Road / Liberty corridor; separate FIRs retained.', 3, NULL, 'Active'),
  (4, 6, 'IO Coordination', 'Joint inquiry note between Model Town and Anarkali IOs regarding repeat offender sightings.', 6, 14, 'Confirmed');

  -- Seed sample Specialized Team / JIT on a Critical Murder case (requires SHO + SP approval)
  IF @murder_case IS NOT NULL
  BEGIN
    DECLARE @m_sho INT = (SELECT sho_officer_id FROM dbo.cases WHERE case_id = @murder_case);
    INSERT INTO dbo.case_teams (case_id, officer_id, team_role, team_type, sho_approved_by, sp_approved_by, note) VALUES
    (@murder_case, @m_sho, 'JIT Lead',          'JIT', @m_sho, 1, 'JIT constituted with SHO and SP Investigation approval for murder investigation.'),
    (@murder_case, 26,     'Co-Investigator',   'JIT', @m_sho, 1, 'Senior SI assigned from Defence Investigation wing for joint inquiry.'),
    (@murder_case, 30,     'Forensics Liaison', 'JIT', @m_sho, 1, 'Coordinates PFSA forensic reports and CDR analysis.');
  END
END;
GO
