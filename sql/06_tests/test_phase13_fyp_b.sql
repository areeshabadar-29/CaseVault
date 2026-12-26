-- =====================================================================
-- test_phase13_fyp_b.sql (FYP Member B — Verification Suite)
-- Run with: sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase13_fyp_b.sql
-- Expected: EVERY row shows PASS (0 FAIL).
-- =====================================================================
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (n INT IDENTITY, test_name VARCHAR(150), result VARCHAR(4), detail VARCHAR(220));
DECLARE @n INT, @n2 INT, @err INT;

-- ---------------------------------------------------------------------
-- TASK B1: Read-Only Citizen E-Tag & CNIC Status Tracker
-- ---------------------------------------------------------------------

-- B1.1 Every existing Lahore incident has a seeded unique E-Tag
SELECT @n = COUNT(*) FROM dbo.complaint_etags;
SELECT @n2 = COUNT(*) FROM dbo.incidents i WHERE NOT EXISTS (SELECT 1 FROM dbo.complaint_etags ce WHERE ce.incident_id = i.incident_id);
INSERT @r VALUES (
  'B1.1 All existing Lahore incidents have seeded unique E-Tags in dbo.complaint_etags',
  CASE WHEN @n >= 335 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('etags=', @n, ', untagged_incidents=', @n2)
);

-- B1.2 v_citizen_case_tracker exposes ONLY the 6 approved privacy-safe status-only columns (FR-34)
SELECT @n = COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID('dbo.v_citizen_case_tracker');
SELECT @n2 = COUNT(*) FROM sys.columns
WHERE object_id = OBJECT_ID('dbo.v_citizen_case_tracker')
  AND name IN ('pin_hash','national_id','complainant_id','suspect_name','statement_text','update_note','incident_id','case_id','assigned_io_name','assigned_io_rank','next_court_hearing_date');
INSERT @r VALUES (
  'B1.2 v_citizen_case_tracker exposes ONLY 6 public status-only fields (FR-34: hides PII, IO name/rank, hearing date, pin_hash)',
  CASE WHEN @n = 6 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('total_cols=', @n, ', forbidden_cols=', @n2)
);

-- B1.3 Phase 2 security: CNIC last-4 path is REMOVED; only 6-digit receipt PIN is accepted
DECLARE @track TABLE (
  etag_code VARCHAR(30), station_name VARCHAR(100), filing_date DATETIME2(0),
  incident_status VARCHAR(40), fir_no VARCHAR(30), case_status VARCHAR(40)
);
BEGIN TRANSACTION;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '0011';
  SELECT @n = COUNT(*) FROM @track;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'lhr-glb-2026-000001', '001-1';
  SELECT @n2 = COUNT(*) FROM @track;
ROLLBACK TRANSACTION;
INSERT @r VALUES (
  'B1.3 sp_track_citizen_etag rejects CNIC last-4 path (PIN-only enforcement)',
  CASE WHEN @n = 0 AND @n2 = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('cnic4_rows=', @n, ', dashed_rows=', @n2)
);

-- B1.4 sp_track_citizen_etag succeeds with 6-digit receipt PIN (including anonymous complaint #13) and lazily upgrades hash
BEGIN TRANSACTION;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '100001';
  SELECT @n = COUNT(*) FROM @track WHERE etag_code = 'LHR-GLB-2026-000001' AND fir_no = '1/2026' AND case_status IS NOT NULL;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000013', '100013';
  SELECT @n2 = COUNT(*) FROM @track WHERE etag_code = 'LHR-GLB-2026-000013' AND fir_no IS NULL;
ROLLBACK TRANSACTION;
INSERT @r VALUES (
  'B1.4 sp_track_citizen_etag matches valid 6-digit PIN (named and anonymous complaints)',
  CASE WHEN @n = 1 AND @n2 = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('named_pin=', @n, ', anon_pin=', @n2)
);

-- B1.5 sp_track_citizen_etag returns 0 rows on invalid E-Tag OR wrong PIN
BEGIN TRANSACTION;
  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000001', '999999';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-999999', '100001';
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag 'LHR-GLB-2026-000013', '100001';
  SELECT @n = COUNT(*) FROM @track;
ROLLBACK TRANSACTION;
INSERT @r VALUES (
  'B1.5 sp_track_citizen_etag returns 0 rows for wrong PIN or nonexistent E-Tag (no enumeration)',
  CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('unexpected_rows=', @n)
);

-- B1.6 Duplicate E-Tag issuance blocked with 50403; unauthorized officer blocked with 50402
SET @err = 0;
BEGIN TRY
  EXEC dbo.sp_issue_complaint_etag @incident_id = 1, @issued_by = 19;
END TRY
BEGIN CATCH
  SET @err = ERROR_NUMBER();
END CATCH;
DECLARE @err2 INT = 0;
BEGIN TRY
  -- Officer 2 (Ayesha Khan, IO) does not hold incident.report / incident.review / register.daily
  EXEC dbo.sp_issue_complaint_etag @incident_id = 1, @issued_by = 2;
END TRY
BEGIN CATCH
  SET @err2 = ERROR_NUMBER();
END CATCH;
INSERT @r VALUES (
  'B1.6 sp_issue_complaint_etag blocks duplicate E-Tag (50403) and unauthorized officer (50402)',
  CASE WHEN @err = 50403 AND @err2 = 50402 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('dup_err=', @err, ', auth_err=', @err2)
);

-- B1.7 Front Desk incident filing -> sp_issue_complaint_etag issues unique E-Tag + 6-digit PIN & tracks live (rolled back cleanly)
DECLARE @new_inc INT = NULL, @new_etag VARCHAR(30) = NULL, @new_pin VARCHAR(6) = NULL, @hash_ok BIT = 0, @live_match INT = 0;
BEGIN TRANSACTION;
  DECLARE @fdo_id INT = (
    SELECT TOP 1 od.officer_id
    FROM dbo.officer_designations od
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE d.short_code = 'FDO' AND od.is_current = 1 AND od.station_id = 1
  );
  EXEC dbo.sp_report_incident
    @category_id = 1, @area_id = 1, @address = 'Test B1 Liberty Chowk',
    @occurred_at = '2026-12-10T10:00:00', @reported_by = @fdo_id,
    @complainant_name = 'Bilal Tariq', @national_id = '35202-7788991-3',
    @incident_id = @new_inc OUTPUT;

  DECLARE @issue_out TABLE (etag_id INT, incident_id INT, etag_code VARCHAR(30), pin VARCHAR(6), issued_at DATETIME2(0));
  INSERT INTO @issue_out
  EXEC dbo.sp_issue_complaint_etag @incident_id = @new_inc, @issued_by = @fdo_id, @etag_code = @new_etag OUTPUT, @pin = @new_pin OUTPUT;

  IF EXISTS (
    SELECT 1 FROM dbo.complaint_etags
    WHERE incident_id = @new_inc
      AND etag_code = @new_etag
      AND pin_hash = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', CONCAT(@new_etag, @new_pin)), 2)
      AND pin_hash <> @new_pin
  ) SET @hash_ok = 1;

  DELETE FROM @track;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag @new_etag, @new_pin;
  INSERT INTO @track EXEC dbo.sp_track_citizen_etag @new_etag, '9913';
  SELECT @live_match = COUNT(*) FROM @track WHERE etag_code = @new_etag;
ROLLBACK TRANSACTION;

INSERT @r VALUES (
  'B1.7 sp_issue_complaint_etag generates E-Tag + salted SHA2_256(etag+pin) right after Front Desk filing and tracks via PIN only',
  CASE WHEN @new_etag LIKE 'LHR-GLB-%' AND LEN(@new_pin) = 6 AND @hash_ok = 1 AND @live_match = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('etag=', ISNULL(@new_etag, 'NULL'), ', hash_ok=', @hash_ok, ', live_matches=', @live_match)
);

-- B1.8 DELETE on dbo.complaint_etags is blocked (error 50409)
SET @err = 0;
BEGIN TRY
  DELETE FROM dbo.complaint_etags WHERE incident_id = 1;
END TRY
BEGIN CATCH
  SET @err = ERROR_NUMBER();
END CATCH;
INSERT @r VALUES (
  'B1.8 DELETE on dbo.complaint_etags is blocked by trigger (error 50409 — append-only rule)',
  CASE WHEN @err = 50409 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('delete_err=', @err)
);

-- ---------------------------------------------------------------------
-- TASK B2: Article 18-A Police Order 2002 — Change of Investigation Board
-- ---------------------------------------------------------------------

-- B2.1 Seeded Art. 18-A transfers cover all 3 authentic Standing Board tiers
SELECT @n = COUNT(DISTINCT board_level) FROM dbo.investigation_transfers WHERE status = 'Pending';
INSERT @r VALUES (
  'B2.1 Seeded Art. 18-A queue has Pending petitions across all 3 Standing Board tiers (District, Regional, Standing Review)',
  CASE WHEN @n = 3 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('pending_boards=', @n)
);

-- B2.2 Auto-computes 1->District Standing Board (DIG_INV), 2->Regional Standing Board (CCPO/CPO), 3->Standing Review Board (IGP) and blocks 4th with 50411
DECLARE @tid1 INT, @tid2 INT, @tid3 INT, @tid4 INT;
DECLARE @tn1 TINYINT, @tn2 TINYINT, @tn3 TINYINT;
DECLARE @bl1 VARCHAR(40), @bl2 VARCHAR(40), @bl3 VARCHAR(40);
DECLARE @err_4th INT = 0;
DECLARE @old_closed INT = 0, @new_active INT = 0, @audit_cnt INT = 0;
DECLARE @test_case INT = (
  SELECT TOP 1 c.case_id FROM dbo.cases c
  JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN dbo.incidents i ON i.incident_id = ci.incident_id
  JOIN dbo.police_stations ps ON ps.station_id = i.station_id
  JOIN dbo.sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
  JOIN dbo.case_assignments ca ON ca.case_id = c.case_id AND ca.assignment_type = 'Primary' AND ca.end_date IS NULL
  JOIN dbo.officers o ON o.officer_id = ca.officer_id
  JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
  WHERE c.case_id >= 12 AND c.status_id <> 5 AND i.category_id NOT IN (7, 8, 9, 10)
    AND rk.rank_level <= 4
    AND NOT EXISTS (SELECT 1 FROM dbo.investigation_transfers it WHERE it.case_id = c.case_id)
  ORDER BY c.case_id
);

BEGIN TRANSACTION;
  -- Pick 3 distinct active SI/Inspector IOs (rank >= current IO rank, not board members) and in-scope SHO as requester
  DECLARE @req_sho INT = (SELECT sho_officer_id FROM dbo.cases WHERE case_id = @test_case);
  DECLARE @cur_io INT = (SELECT TOP 1 officer_id FROM dbo.case_assignments WHERE case_id = @test_case AND assignment_type = 'Primary' AND end_date IS NULL);
  DECLARE @ioA INT = CASE WHEN @cur_io = 2  THEN 6  ELSE 2  END; -- SI
  DECLARE @ioB INT = CASE WHEN @cur_io = 10 THEN 26 ELSE 10 END; -- SI
  DECLARE @ioC INT = CASE WHEN @cur_io = 64 THEN 69 ELSE 64 END; -- Inspector

  -- Tier 1 -> District Standing Board (Chair SP 5 recommends) -> Competent Authority DIG Investigation (62)
  EXEC dbo.sp_request_investigation_transfer @test_case, 'Complainant', '1st Art. 18A petition test', @req_sho, @ioA, @tid1 OUTPUT, @tn1 OUTPUT, @bl1 OUTPUT;
  EXEC dbo.sp_record_board_recommendation @tid1, 'Recommend Approve', 5, 'District Standing Board verified grounds under Art. 18A(2).';
  EXEC dbo.sp_decide_investigation_transfer @tid1, 'Approved', 62, 'DIG Investigation speaking order approving 1st transfer', @ioA;

  -- Verify atomic close of old Primary IO + insert of new Primary IO + audit_logs entry
  SELECT @old_closed = COUNT(*) FROM dbo.case_assignments WHERE case_id = @test_case AND officer_id = @cur_io AND assignment_type = 'Primary' AND end_date = CAST(SYSDATETIME() AS DATE);
  SELECT @new_active = COUNT(*) FROM dbo.case_assignments WHERE case_id = @test_case AND officer_id = @ioA AND assignment_type = 'Primary' AND end_date IS NULL;
  SELECT @audit_cnt = COUNT(*) FROM dbo.audit_logs WHERE action = 'DECIDE_INV_TRANSFER' AND table_name = 'investigation_transfers' AND record_id = @tid1;

  -- Tier 2 -> Regional/Capital Standing Board (Chair SP 74 recommends) -> Competent Authority CCPO Lahore (13)
  EXEC dbo.sp_request_investigation_transfer @test_case, 'Accused', '2nd Art. 18A petition test', @req_sho, @ioB, @tid2 OUTPUT, @tn2 OUTPUT, @bl2 OUTPUT;
  EXEC dbo.sp_record_board_recommendation @tid2, 'Recommend Approve', 74, 'Regional/Capital Standing Board verified grounds under Art. 18A(3).';
  EXEC dbo.sp_decide_investigation_transfer @tid2, 'Approved', 13, 'CCPO Lahore speaking order approving 2nd transfer', @ioB;

  -- Tier 3 -> Provincial Standing Review Board (Chair DIG 61 recommends) -> Competent Authority IGP Punjab (60)
  EXEC dbo.sp_request_investigation_transfer @test_case, 'Complainant', '3rd Art. 18A petition test', @req_sho, @ioC, @tid3 OUTPUT, @tn3 OUTPUT, @bl3 OUTPUT;
  EXEC dbo.sp_record_board_recommendation @tid3, 'Recommend Approve', 61, 'Provincial Standing Review Board verified grounds under Art. 18A(4).';
  EXEC dbo.sp_decide_investigation_transfer @tid3, 'Approved', 60, 'IGP Punjab final speaking order approving 3rd transfer', @ioC;

  -- 4th Transfer MUST fail with error 50411
  BEGIN TRY
    EXEC dbo.sp_request_investigation_transfer @test_case, 'Officer', '4th transfer must be blocked', @req_sho, @ioC, @tid4 OUTPUT;
  END TRY
  BEGIN CATCH
    SET @err_4th = ERROR_NUMBER();
  END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES (
  'B2.2 sp_request_investigation_transfer maps 1->District, 2->Regional, 3->Standing Review Board and blocks 4th with 50411',
  CASE WHEN @tn1 = 1 AND @bl1 = 'District Standing Board'
        AND @tn2 = 2 AND @bl2 = 'Regional Standing Board'
        AND @tn3 = 3 AND @bl3 = 'Standing Review Board'
        AND @err_4th = 50411 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('t1=', @tn1, '/', @bl1, ', t2=', @tn2, '/', @bl2, ', t3=', @tn3, '/', @bl3, ', err4=', @err_4th)
);

INSERT @r VALUES (
  'B2.3 sp_decide_investigation_transfer atomically closes old Primary IO, inserts new Primary IO, and writes audit_logs',
  CASE WHEN @old_closed >= 1 AND @new_active = 1 AND @audit_cnt = 1 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('old_closed=', @old_closed, ', new_active=', @new_active, ', audit=', @audit_cnt)
);

-- B2.4 Authority & rank checks AFTER board recommendation (SDPO/SP denied Tier 1, DIG denied Tier 2, DIG denied Tier 3 -> error 50414)
DECLARE @e_sdpo INT = 0, @e_sp2 INT = 0, @e_dig3 INT = 0;
DECLARE @p1 INT = (SELECT TOP 1 transfer_id FROM dbo.investigation_transfers WHERE transfer_number = 1 AND status = 'Pending');
DECLARE @p2 INT = (SELECT TOP 1 transfer_id FROM dbo.investigation_transfers WHERE transfer_number = 2 AND status = 'Pending');
DECLARE @p3 INT = (SELECT TOP 1 transfer_id FROM dbo.investigation_transfers WHERE transfer_number = 3 AND status = 'Pending');

BEGIN TRANSACTION;
  IF EXISTS (SELECT 1 FROM dbo.investigation_transfers WHERE transfer_id = @p1 AND board_recommendation IS NULL)
    EXEC dbo.sp_record_board_recommendation @p1, 'Recommend Approve', 5, 'Test deliberation T1';
  BEGIN TRY EXEC dbo.sp_decide_investigation_transfer @p1, 'Approved', 15, 'DSP cannot decide Tier 1', 2; END TRY BEGIN CATCH SET @e_sdpo = ERROR_NUMBER(); END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
  IF EXISTS (SELECT 1 FROM dbo.investigation_transfers WHERE transfer_id = @p2 AND board_recommendation IS NULL)
    EXEC dbo.sp_record_board_recommendation @p2, 'Recommend Approve', 74, 'Test deliberation T2';
  BEGIN TRY EXEC dbo.sp_decide_investigation_transfer @p2, 'Approved', 62, 'DIG cannot decide Tier 2 (CCPO required)', 6; END TRY BEGIN CATCH SET @e_sp2  = ERROR_NUMBER(); END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
  IF EXISTS (SELECT 1 FROM dbo.investigation_transfers WHERE transfer_id = @p3 AND board_recommendation IS NULL)
    EXEC dbo.sp_record_board_recommendation @p3, 'Recommend Approve', 61, 'Test deliberation T3';
  BEGIN TRY EXEC dbo.sp_decide_investigation_transfer @p3, 'Approved', 62, 'DIG cannot decide Tier 3 (IGP required)', 64; END TRY BEGIN CATCH SET @e_dig3 = ERROR_NUMBER(); END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES (
  'B2.4 Capital City Competent Authority enforced: SDPO denied Tier 1, DIG denied Tier 2 (CCPO) & Tier 3 (IGP) (all 50414)',
  CASE WHEN @e_sdpo = 50414 AND @e_sp2 = 50414 AND @e_dig3 = 50414 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('sdpo=', @e_sdpo, ', dig_on_2nd=', @e_sp2, ', dig_on_3rd=', @e_dig3)
);

-- B2.5 Self-approval blocked with error 50413 (DIG Inv 62 requests, Board 5 recommends, DIG Inv 62 tries to decide own request)
DECLARE @e_self INT = 0;
BEGIN TRANSACTION;
  DECLARE @self_tid INT;
  EXEC dbo.sp_request_investigation_transfer @test_case, 'Officer', 'DIG files request then tries to self-approve', 62, 64, @self_tid OUTPUT;
  EXEC dbo.sp_record_board_recommendation @self_tid, 'Recommend Approve', 5, 'Board deliberation for self-approval test';
  BEGIN TRY
    EXEC dbo.sp_decide_investigation_transfer @self_tid, 'Approved', 62, 'Self-approval attempt', 64;
  END TRY
  BEGIN CATCH
    SET @e_self = ERROR_NUMBER();
  END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r VALUES (
  'B2.5 Self-approval blocked by sp_decide_investigation_transfer with error 50413',
  CASE WHEN @e_self = 50413 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('self_approve_err=', @e_self)
);

-- B2.6 Murder rank rule enforced on Approved transfer (blocks SI without Inspector+ JIT with error 50415 or rank parity 50616)
DECLARE @e_murder INT = 0;
DECLARE @murder_no_jit INT = (
  SELECT TOP 1 c.case_id FROM dbo.cases c
  JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN dbo.incidents i ON i.incident_id = ci.incident_id
  WHERE i.category_id = 7 AND c.status_id NOT IN (5, 24, 25, 26, 27)
    AND NOT EXISTS (SELECT 1 FROM dbo.case_teams ct WHERE ct.case_id = c.case_id AND ct.is_current = 1)
    AND NOT EXISTS (SELECT 1 FROM dbo.investigation_transfers it WHERE it.case_id = c.case_id AND it.status = 'Pending')
  ORDER BY c.case_id
);
IF @murder_no_jit IS NOT NULL
BEGIN
  BEGIN TRANSACTION;
    DECLARE @mtid INT;
    DECLARE @m_sho INT = (SELECT sho_officer_id FROM dbo.cases WHERE case_id = @murder_no_jit);
    -- Request without pre-assigning to_officer_id, then attempt approving with Investigation Wing SI (Officer 2 Ayesha Khan, rank_level 4)
    EXEC dbo.sp_request_investigation_transfer @murder_no_jit, 'Complainant', 'Murder rank guard test', @m_sho, NULL, @mtid OUTPUT;
    EXEC dbo.sp_record_board_recommendation @mtid, 'Recommend Approve', 5, 'Board deliberation for murder rank guard test';
    BEGIN TRY
      EXEC dbo.sp_decide_investigation_transfer @mtid, 'Approved', 62, 'Attempt assigning SI to Murder case', 2;
    END TRY
    BEGIN CATCH
      SET @e_murder = ERROR_NUMBER();
    END CATCH;
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END;

INSERT @r VALUES (
  'B2.6 Murder (PPC 302) rank rule & Art. 18A parity enforced on approval (SI blocked without Inspector+ JIT: 50415/50616)',
  CASE WHEN @murder_no_jit IS NOT NULL AND @e_murder IN (50415, 50616) THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('murder_case=', ISNULL(@murder_no_jit, 0), ', err=', @e_murder)
);

-- B2.7 Append-only & immutability triggers block UPDATE on decided transfer (50418) and DELETE (50419)
DECLARE @e_upd INT = 0, @e_del INT = 0;
DECLARE @decided_tid INT = (SELECT TOP 1 transfer_id FROM dbo.investigation_transfers WHERE status = 'Approved');
BEGIN TRY
  UPDATE dbo.investigation_transfers SET decision_note = 'Tampered note' WHERE transfer_id = @decided_tid;
END TRY
BEGIN CATCH
  SET @e_upd = ERROR_NUMBER();
END CATCH;
BEGIN TRY
  DELETE FROM dbo.investigation_transfers WHERE transfer_id = @decided_tid;
END TRY
BEGIN CATCH
  SET @e_del = ERROR_NUMBER();
END CATCH;

INSERT @r VALUES (
  'B2.7 Triggers enforce immutability of decided board orders (50418) and block DELETE (50419)',
  CASE WHEN @e_upd = 50418 AND @e_del = 50419 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('upd_err=', @e_upd, ', del_err=', @e_del)
);

-- ---------------------------------------------------------------------
-- TASK B4: 14-Day Challan SLA Compliance Scorecard (CrPC s.173)
-- ---------------------------------------------------------------------

-- B4.1 v_challan_sla_scorecard covers FIR-linked cases across all 6 Lahore Divisions & >=10 stations
DECLARE @sla_total INT, @sla_divs INT, @sla_stns INT;
SELECT @sla_total = COUNT(*), @sla_divs = COUNT(DISTINCT division_id), @sla_stns = COUNT(DISTINCT station_id)
FROM dbo.v_challan_sla_scorecard;
INSERT @r VALUES (
  'B4.1 v_challan_sla_scorecard covers FIR cases across all 6 Lahore Divisions and >=10 Police Stations',
  CASE WHEN @sla_total >= 150 AND @sla_divs = 6 AND @sla_stns >= 10 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('cases=', @sla_total, ', divs=', @sla_divs, ', stations=', @sla_stns)
);

-- B4.2 Every row has non-negative days_since_fir and exact CrPC s.173 historical SLA band classification using REAL first_court_submitted_at (0 invalid rows)
DECLARE @sla_bad INT;
SELECT @sla_bad = COUNT(*)
FROM dbo.v_challan_sla_scorecard
WHERE days_since_fir < 0
   OR sla_band NOT IN (
     N'Filed in Court On Time (<=14d)',
     N'Interim Filed Within 17d',
     N'Filed in Court Late (>14d)',
     N'Overdue (>17d) - Under Prosecutor',
     N'Overdue (>17d) - Returned by Prosecutor',
     N'Under Prosecutor Scrutiny',
     N'Returned by Prosecutor',
     N'Accepted - Pending Court Filing',
     N'In Police Review Pipeline',
     N'Open On Track (<=14d)',
     N'Interim Window (15-17d)',
     N'Overdue (>17d)'
   )
   OR (first_court_submitted_at IS NOT NULL AND statutory_deadline_met = 1 AND sla_code <> 'SUBMITTED_ON_TIME')
   OR (first_court_submitted_at IS NOT NULL AND statutory_deadline_met = 0 AND sla_code <> 'SUBMITTED_LATE')
   OR (first_court_submitted_at IS NULL AND elapsed_days_since_fir > 17 AND sla_code <> 'OVERDUE')
   OR (first_court_submitted_at IS NULL AND elapsed_days_since_fir <= 17 AND ISNULL(prosecution_status, 'Not Submitted') IN ('Under Scrutiny','Accepted for Filing') AND sla_code <> 'UNDER_PROSECUTION')
   OR (first_court_submitted_at IS NULL AND elapsed_days_since_fir <= 17 AND ISNULL(prosecution_status, 'Not Submitted') = 'Returned for Correction' AND sla_code <> 'RETURNED_PROSECUTOR')
   OR (first_court_submitted_at IS NULL AND elapsed_days_since_fir <= 14 AND ISNULL(prosecution_status, 'Not Submitted') NOT IN ('Under Scrutiny','Accepted for Filing','Returned for Correction') AND sla_code <> 'OPEN_ON_TRACK')
   OR (first_court_submitted_at IS NULL AND elapsed_days_since_fir BETWEEN 15 AND 17 AND ISNULL(prosecution_status, 'Not Submitted') NOT IN ('Under Scrutiny','Accepted for Filing','Returned for Correction') AND sla_code <> 'INTERIM_WINDOW');
INSERT @r VALUES (
  'B4.2 v_challan_sla_scorecard days_since_fir & SLA bands match real court_submitted_at CrPC s.173 rules with 0 misclassifications',
  CASE WHEN @sla_bad = 0 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('bad_rows=', @sla_bad)
);

-- ---------------------------------------------------------------------
-- TASK B5: Human-in-the-Loop AI PPC Legal Section Recommender & Case Graph
-- ---------------------------------------------------------------------

-- B5.1 Every row in dbo.legal_sections has weighted keywords mapped in dbo.legal_section_keywords
DECLARE @ls_total INT, @ls_unmapped INT, @kw_total INT, @kw_urdu INT;
SELECT @ls_total = COUNT(*) FROM dbo.legal_sections;
SELECT @ls_unmapped = COUNT(*) FROM dbo.legal_sections ls
WHERE NOT EXISTS (SELECT 1 FROM dbo.legal_section_keywords k WHERE k.section_id = ls.section_id);
SELECT @kw_total = COUNT(*),
       @kw_urdu = SUM(CASE WHEN language_tag IN ('Roman-Urdu', 'Both') THEN 1 ELSE 0 END)
FROM dbo.legal_section_keywords;

INSERT @r VALUES (
  'B5.1 Every legal_sections row has English & Roman-Urdu crime keywords mapped in dbo.legal_section_keywords',
  CASE WHEN @ls_total >= 17 AND @ls_unmapped = 0 AND @kw_total >= 100 AND @kw_urdu >= 20 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('sections=', @ls_total, ', unmapped=', @ls_unmapped, ', keywords=', @kw_total, ', roman_urdu=', @kw_urdu)
);

-- B5.2 Key Task Book terms (dacoity, snatching, pistol, chori, qatal, abduction, cheque dishonour) are mapped cleanly
SELECT @n = COUNT(DISTINCT keyword_term)
FROM dbo.legal_section_keywords
WHERE keyword_term IN ('dacoity', 'snatching', 'pistol', 'chori', 'qatal', 'abduction', 'cheque dishonour');
INSERT @r VALUES (
  'B5.2 Core English & Roman-Urdu crime phrases (dacoity, snatching, pistol, chori, qatal, abduction, cheque dishonour) exist',
  CASE WHEN @n = 7 THEN 'PASS' ELSE 'FAIL' END,
  CONCAT('matched_core_terms=', @n, '/7')
);

SELECT * FROM @r ORDER BY n;

IF EXISTS (SELECT 1 FROM @r WHERE result = 'FAIL')
  THROW 50400, 'One or more Member B Phase 13 SQL tests FAILED.', 1;
GO
