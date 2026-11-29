-- test_s7_leave_evidence_c.sql  (Member C writes, Member A runs)
-- S7: an investigator goes on leave. Cover is assigned for each open case, the evidence the
-- investigator holds is moved with a supervisor's authorization, and the cover ends when the leave ends.
--
-- Needs: a database built from build_all.sql (all seeds and all logic files, including
--        A's sp_start_leave_cover / sp_end_leave and B's sp_assign_officer).
-- Seed facts used: officer 2 (Ayesha Khan) is Primary on cases 1 and 2; officer 12 (Asad Javed) is Active
--        and is not on cases 1 or 2; officer 1 (Tariq Mahmood) is a supervisor; officer 3 is not.
--
-- EXPECTED: every row of the result grid shows PASS and the last grid says "0 FAIL".
-- RUN ONCE per fresh build: the script adds two evidence items and a leave record, and evidence is
-- never deleted, so a second run on the same database fails on the leave start date.

SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (
  step      INT IDENTITY(1,1),
  test_name VARCHAR(150) NOT NULL,
  expected  VARCHAR(80)  NOT NULL,
  actual    VARCHAR(80)  NOT NULL,
  result AS (CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END)
);

DECLARE @today DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @until DATE = DATEADD(DAY, 5, @today);
DECLARE @ev1 INT, @ev2 INT, @tid INT, @covered INT, @moved INT, @n INT;

-- ---------- Step 1: officer 2 collects evidence on both of their cases ----------
BEGIN TRY
  EXEC dbo.sp_add_evidence @case_id = 1, @collected_by = 2, @location_id = 1,
       @description = 'S7 test: bag found near the shop', @evidence_id = @ev1 OUTPUT;
  EXEC dbo.sp_add_evidence @case_id = 2, @collected_by = 2, @location_id = 2,
       @description = 'S7 test: glove found at the scene', @evidence_id = @ev2 OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('1 officer 2 collects two evidence items', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('1 officer 2 collects two evidence items', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

SET @n = (SELECT COUNT(*) FROM evidence
          WHERE evidence_id IN (@ev1, @ev2) AND current_holder_id = 2 AND disposition_status = 'In Custody');
INSERT #r (test_name, expected, actual) VALUES ('1b officer 2 holds both items', '2', CAST(@n AS VARCHAR(10)));

-- ---------- Step 2: A's procedure registers the leave and gives cover on each open case ----------
BEGIN TRY
  EXEC dbo.sp_start_leave_cover @officer_id = 2, @from_date = @today, @to_date = @until,
       @cover_officer_id = 12, @approved_by = 1, @reason = 'S7 test leave', @covered_count = @covered OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('2 cover assigned for each open case of officer 2 (count)', '2', CAST(@covered AS VARCHAR(10)));
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('2 cover assigned for each open case of officer 2 (count)', '2', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

SET @n = (SELECT COUNT(*) FROM case_assignments
          WHERE officer_id = 12 AND assignment_type = 'Temporary Cover' AND case_id IN (1, 2)
            AND (end_date IS NULL OR end_date >= @today));
INSERT #r (test_name, expected, actual) VALUES ('2b officer 12 has an active Temporary Cover row on cases 1 and 2', '2', CAST(@n AS VARCHAR(10)));

INSERT #r (test_name, expected, actual)
VALUES ('2c officer 12 now counts as assigned to case 1 (B''s function)', '1',
        CAST(dbo.fn_has_active_assignment(12, 1) AS VARCHAR(10)));

INSERT #r (test_name, expected, actual)
SELECT '2d officer 2 is On Leave', 'On Leave', duty_status FROM officers WHERE officer_id = 2;

-- ---------- Step 3: the holder is on leave, so a handover needs a supervisor ----------
BEGIN TRY
  EXEC dbo.sp_transfer_evidence @ev1, 2, 12, NULL, 'S7: no authorization', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('3 handover without a supervisor is rejected', 'error 50318', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('3 handover without a supervisor is rejected', 'error 50318', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

BEGIN TRY
  EXEC dbo.sp_transfer_evidence @ev1, 2, 12, 3, 'S7: authorized by a non-supervisor', @tid OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('3b authorization by a non-supervisor is rejected', 'error 50317', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('3b authorization by a non-supervisor is rejected', 'error 50317', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- a non-supervisor cannot move the evidence in bulk either
BEGIN TRY
  EXEC dbo.sp_move_held_evidence 2, 12, 3, 'S7: not a supervisor', @moved OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('3c bulk move by a non-supervisor is rejected', 'error 50362', 'accepted');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('3c bulk move by a non-supervisor is rejected', 'error 50362', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

SET @n = (SELECT COUNT(*) FROM evidence WHERE evidence_id IN (@ev1, @ev2) AND current_holder_id = 2);
INSERT #r (test_name, expected, actual) VALUES ('3d after the rejections officer 2 still holds both', '2', CAST(@n AS VARCHAR(10)));

-- ---------- Step 4: the supervisor moves every held item to the cover officer ----------
BEGIN TRY
  EXEC dbo.sp_move_held_evidence @from_officer_id = 2, @to_officer_id = 12, @authorized_by = 1,
       @reason = 'S7: holder on leave; supervisor authorized handover to cover', @moved_count = @moved OUTPUT;
  INSERT #r (test_name, expected, actual) VALUES ('4 supervisor moves all held evidence (count)', '2', CAST(@moved AS VARCHAR(10)));
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('4 supervisor moves all held evidence (count)', '2', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

SET @n = (SELECT COUNT(*) FROM evidence WHERE evidence_id IN (@ev1, @ev2) AND current_holder_id = 12);
INSERT #r (test_name, expected, actual) VALUES ('4b both items are now held by officer 12', '2', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM evidence_transfers
          WHERE evidence_id IN (@ev1, @ev2) AND from_officer_id = 2 AND to_officer_id = 12 AND authorized_by = 1);
INSERT #r (test_name, expected, actual) VALUES ('4c both handovers store supervisor 1 in authorized_by', '2', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM evidence WHERE current_holder_id = 2 AND disposition_status IN ('In Custody', 'In Lab'));
INSERT #r (test_name, expected, actual) VALUES ('4d officer 2 holds no open evidence any more', '0', CAST(@n AS VARCHAR(10)));

-- the chain is unbroken: the one transfer of each new item starts with the collector
SET @n = (SELECT COUNT(*) FROM v_evidence_custody_chain
          WHERE evidence_id IN (@ev1, @ev2) AND step_no = 1 AND from_officer_id = collected_by_id);
INSERT #r (test_name, expected, actual) VALUES ('4e custody chain view shows step 1 starting at the collector', '2', CAST(@n AS VARCHAR(10)));

-- every handover is audited: A's trigger (EVIDENCE_TRANSFER) and C's procedure (TRANSFER_AUTHORIZED)
SET @n = (SELECT COUNT(*) FROM audit_logs a
          JOIN evidence_transfers t ON t.transfer_id = a.record_id
          WHERE a.table_name = 'evidence_transfers' AND a.action = 'EVIDENCE_TRANSFER'
            AND t.evidence_id IN (@ev1, @ev2));
INSERT #r (test_name, expected, actual) VALUES ('4f A''s audit trigger logged both transfers', '2', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM audit_logs a
          JOIN evidence_transfers t ON t.transfer_id = a.record_id
          WHERE a.table_name = 'evidence_transfers' AND a.action = 'TRANSFER_AUTHORIZED'
            AND t.evidence_id IN (@ev1, @ev2));
INSERT #r (test_name, expected, actual) VALUES ('4g supervisor authorization logged for both transfers', '2', CAST(@n AS VARCHAR(10)));

-- ---------- Step 5: the leave ends, the cover ends, the officer is Active again ----------
BEGIN TRY
  EXEC dbo.sp_end_leave @officer_id = 2, @approved_by = 1;
  INSERT #r (test_name, expected, actual) VALUES ('5 sp_end_leave runs', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT #r (test_name, expected, actual) VALUES ('5 sp_end_leave runs', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

INSERT #r (test_name, expected, actual)
SELECT '5b officer 2 is Active again', 'Active', duty_status FROM officers WHERE officer_id = 2;

SET @n = (SELECT COUNT(*) FROM case_assignments
          WHERE officer_id = 12 AND assignment_type = 'Temporary Cover' AND case_id IN (1, 2) AND end_date = @today);
INSERT #r (test_name, expected, actual) VALUES ('5c the cover rows now end today (leave ended early)', '2', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM case_assignments
          WHERE officer_id = 12 AND assignment_type = 'Temporary Cover' AND case_id IN (1, 2));
INSERT #r (test_name, expected, actual) VALUES ('5d the two cover rows still exist', '2', CAST(@n AS VARCHAR(10)));

-- ---------- Result ----------
SELECT step, test_name, expected, actual, result FROM #r ORDER BY step;
SELECT CONCAT(SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END), ' FAIL of ', COUNT(*), ' checks') AS summary FROM #r;
DROP TABLE #r;