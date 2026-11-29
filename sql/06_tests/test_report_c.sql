-- test_report_c.sql  (Member C)  -  REPORT 3: evidence log and chain of custody
-- Checks v_evidence_custody_chain (the view behind report_app/reports/evidence.js) against the base tables.
-- Read-only: nothing is changed, so it can be run again at any time.
-- EXPECTED: every row of the result grid shows PASS and the last grid says "0 FAIL of 7 checks".

SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (
  step      INT IDENTITY(1,1),
  test_name VARCHAR(150) NOT NULL,
  expected  VARCHAR(80)  NOT NULL,
  actual    VARCHAR(80)  NOT NULL,
  result AS (CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END)
);

-- R1: one row per handover, plus one row for each item that was never transferred
INSERT #r (test_name, expected, actual)
VALUES ('R1 view rows = transfers + never-transferred items',
  CAST((SELECT COUNT(*) FROM evidence_transfers)
      + (SELECT COUNT(*) FROM evidence e WHERE NOT EXISTS (SELECT 1 FROM evidence_transfers t WHERE t.evidence_id = e.evidence_id)) AS VARCHAR(10)),
  CAST((SELECT COUNT(*) FROM v_evidence_custody_chain) AS VARCHAR(10)));

-- R2: every evidence item appears in the report
INSERT #r (test_name, expected, actual)
VALUES ('R2 every evidence item appears',
  CAST((SELECT COUNT(*) FROM evidence) AS VARCHAR(10)),
  CAST((SELECT COUNT(DISTINCT evidence_id) FROM v_evidence_custody_chain) AS VARCHAR(10)));

-- R3: items never transferred appear once, with no step number
INSERT #r (test_name, expected, actual)
VALUES ('R3 never-transferred items have one row with NULL step_no',
  CAST((SELECT COUNT(*) FROM evidence e WHERE NOT EXISTS (SELECT 1 FROM evidence_transfers t WHERE t.evidence_id = e.evidence_id)) AS VARCHAR(10)),
  CAST((SELECT COUNT(*) FROM v_evidence_custody_chain WHERE step_no IS NULL AND transfer_id IS NULL) AS VARCHAR(10)));

-- R4: step numbers run 1, 2, 3 ... with no gaps for every item
INSERT #r (test_name, expected, actual)
VALUES ('R4 step_no runs 1..n with no gaps', '0',
  CAST((SELECT COUNT(*) FROM (SELECT evidence_id FROM v_evidence_custody_chain
                              WHERE step_no IS NOT NULL
                              GROUP BY evidence_id
                              HAVING MIN(step_no) <> 1 OR MAX(step_no) <> COUNT(*)) x) AS VARCHAR(10)));

-- R5: the receiver of the last handover is the current holder
INSERT #r (test_name, expected, actual)
VALUES ('R5 last receiver is the current holder', '0',
  CAST((SELECT COUNT(*) FROM v_evidence_custody_chain x
        WHERE x.step_no IS NOT NULL
          AND x.step_no = (SELECT MAX(y.step_no) FROM v_evidence_custody_chain y WHERE y.evidence_id = x.evidence_id)
          AND x.to_officer_id <> x.current_holder_id) AS VARCHAR(10)));

-- R6: the chain is unbroken: each sender is the previous receiver
INSERT #r (test_name, expected, actual)
VALUES ('R6 each sender is the previous receiver', '0',
  CAST((SELECT COUNT(*) FROM (SELECT step_no, from_officer_id,
                                     LAG(to_officer_id) OVER (PARTITION BY evidence_id ORDER BY step_no) AS prev_to
                              FROM v_evidence_custody_chain
                              WHERE step_no IS NOT NULL) z
        WHERE z.step_no > 1 AND z.from_officer_id <> z.prev_to) AS VARCHAR(10)));

-- R7: the view still has every column the web page reads
INSERT #r (test_name, expected, actual)
VALUES ('R7 the 15 columns used by evidence.js exist', '15',
  CAST((SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_NAME = 'v_evidence_custody_chain'
          AND COLUMN_NAME IN ('evidence_id','case_id','evidence_description','collected_at','collected_by_id',
                              'collected_by_name','collected_location','disposition_status','current_holder_name',
                              'step_no','transferred_at','from_officer_name','to_officer_name',
                              'authorized_by_name','reason')) AS VARCHAR(10)));

-- ---------- Result ----------
SELECT step, test_name, expected, actual, result FROM #r ORDER BY step;
SELECT CONCAT(SUM(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END), ' FAIL of ', COUNT(*), ' checks') AS summary FROM #r;
DROP TABLE #r;
