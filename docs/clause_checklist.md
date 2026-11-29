# Clause checklist

Which SQL clauses each query demonstrates. Every query is read-only.

## Member C: sql/04_queries/queries_c.sql

| Query | What it answers | Clauses demonstrated |
| --- | --- | --- |
| Q1a | Suspects in more than one case | SELECT, JOIN, WHERE, GROUP BY, HAVING, COUNT(DISTINCT), MIN, MAX, ORDER BY |
| Q1b | Pairs of cases that share one person | self-join, JOIN, WHERE, ORDER BY |
| Q2 | Evidence that was never transferred | LEFT JOIN, IS NULL, COALESCE, DATEDIFF, CASE, multi-table join, ORDER BY |
| Q3 | Custody chain from first handover to last | WITH (CTE), recursive CTE, UNION ALL, ROW_NUMBER, JOIN, string concatenation, OPTION (MAXRECURSION) |
| Q4 | Transfers numbered per item, hours between handovers | window functions ROW_NUMBER, COUNT OVER, LAG, PARTITION BY, DATEDIFF, JOIN |
| Q5 | Suspects not yet questioned, in cases still holding evidence | subquery in WHERE, NOT EXISTS, EXISTS, IN, multi-table join, ORDER BY |
### Data changes and transactions (Member C)
INSERT, UPDATE and BEGIN TRANSACTION / COMMIT / ROLLBACK are shown in `sql/03_logic/procedures_c.sql` (sp_add_evidence, sp_transfer_evidence, sp_record_statement, sp_set_evidence_disposition). DELETE is demonstrated by `sql/03_logic/triggers_c.sql`, which refuses every DELETE on evidence, evidence_transfers and statements (test: `sql/06_tests/test_s9_custody_c.sql`).

## Member A: sql/04_queries/queries_a.sql
(Member A adds this section.)

## Member B: sql/04_queries/queries_b.sql
(Member B adds this section.)