-- test_holder_guard_c.sql  (Member C)
-- trg_evidence_holder_guard: evidence.current_holder_id may only change through a recorded
-- transfer. A direct UPDATE to any other officer is rejected with error 50351.
--
-- Needs: a database built from build_all.sql (all seeds and all logic files).
-- Seed facts used: evidence 7 (case 4) is held by officer 6; officers 3 and 7 are Active.
--
-- EXPECTED: every row of the result grid shows PASS and the last grid says "0 FAIL of 6 checks".
-- Every change is rolled back, so this can be run again on the same database.

SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (
  step      INT IDENTITY(1,1),
  test_name VARCHAR(150) NOT NULL,
  expected  VARCHAR(80)  NOT NULL,
  actual    VARCHAR(80)  NOT NULL,
  result AS (CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END)
);

DECLARE @holder_before    INT = (SELECT current_holder_id FROM evidence WHERE evidence_id = 7);
DECLARE @transfers_before INT = (SELECT COUNT(*) FROM evidence_transfers);
DECLARE @actual VARCHAR(80);

-- G1: a direct UPDATE of the holder, with no transfer, is rejected
SET @actual = 'accepted';
BEGIN TRY
  BEGIN TRANSACTION;
  UPDATE evidence SET current_holder_id = 3 WHERE evidence_id = 7;
END TRY
BEGIN CATCH
  SET @actual = CONCAT('error ', ERROR_NUMBER());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT #r (test_name, expected, actual)
VALUES ('G1 direct holder change without a transfer', 'error 50351', @actual);

-- G2: the holder did not change
INSERT #r (test_name, expected, actual)
VALUES ('G2 evidence 7 still has the same holder', CAST(@holder_before AS VARCHAR(10)),
        CAST((SELECT current_holder_id FROM evidence WHERE evidence_id = 7) AS VARCHAR(10)));

-- G3: writing the same holder back is not a change, so it is allowed
SET @actual = 'ok';
BEGIN TRY
  BEGIN TRANSACTION;
  UPDATE evidence SET current_holder_id = current_holder_id WHERE evidence_id = 7;
END TRY
BEGIN CATCH
  SET @actual = CONCAT('error ', ERROR_NUMBER());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT #r (test_name, expected, actual)
VALUES ('G3 writing the same holder back is allowed', 'ok', @actual);

-- G4: a recorded transfer moves the holder (the guard lets it through)
SET @actual = NULL;
BEGIN TRY
  BEGIN TRANSACTION;
  INSERT INTO evidence_transfers (evidence_id, from_officer_id, to_officer_id, authorized_by, reason)
  VALUES (7, @holder_before, 7, NULL, 'holder guard test');
  SET @actual = CAST((SELECT current_holder_id FROM evidence WHERE evidence_id = 7) AS VARCHAR(10));
END TRY
BEGIN CATCH
  SET @actual = CONCAT('error ', ERROR_NUMBER());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT #r (test_name, expected, actual)
VALUES ('G4 a recorded transfer changes the holder to officer 7', '7', COALESCE(@actual, 'null'));

-- G5 and G6: everything was rolled back
INSERT #r (test_name, expected, actual)
VALUES ('G5 holder of evidence 7 is back to the original', CAST(@holder_before AS VARCHAR(10)),
        CAST((SELECT current_holder_id FROM evidence WHERE evidence_id = 7) AS VARCHAR(10)));
INSERT #r (test_name, expected, actual)
VALUES ('G6 evidence_transfers has the same number of rows', CAST(@transfers_before AS VARCHAR(10)),
        CAST((SELECT COUNT(*) FROM evidence_transfers) AS VARCHAR(10)));

-- ---------- Result ----------
SELECT step, test_name, expected, actual, result FROM #r ORDER BY step;
SELECT CONCAT(SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END), ' FAIL of ', COUNT(*), ' checks') AS summary FROM #r;
DROP TABLE #r;
