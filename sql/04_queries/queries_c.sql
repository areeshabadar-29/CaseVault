-- queries_c.sql  
--People and Evidence: 5 queries
-- Run on a database built from build_all.sql (seeds 01-09 loaded). Every query only reads data.
-- Each query names the clauses it demonstrates, for docs/clause_checklist.md.

-- =====================================================================
-- Q1  The same person across several cases (U40, U41)
-- Clauses: SELECT, JOIN, WHERE, GROUP BY, HAVING, COUNT(DISTINCT), MIN, MAX, self-join, ORDER BY
-- =====================================================================
-- Q1a: suspects who are a suspect in more than one case (GROUP BY ... HAVING).
-- Placeholder persons ("Unknown Suspect") are left out: they are not one real person.
SELECT p.person_id,
       p.full_name,
       COUNT(DISTINCT cp.case_id) AS cases_as_suspect,
       MIN(cp.case_id)            AS first_case,
       MAX(cp.case_id)            AS last_case
FROM case_participants cp
JOIN persons p ON p.person_id = cp.person_id
WHERE cp.role_in_case = 'Suspect'
  AND p.is_placeholder = 0
GROUP BY p.person_id, p.full_name
HAVING COUNT(DISTINCT cp.case_id) > 1
ORDER BY cases_as_suspect DESC, p.full_name;
GO
SELECT name FROM sys.tables ORDER BY name;
-- Q1b: self-join of case_participants. Pairs of cases that share one person, with the role in each
-- (one person can be a victim in one case and a suspect in another).
SELECT p.full_name,
       a.case_id      AS case_a,
       a.role_in_case AS role_in_case_a,
       b.case_id      AS case_b,
       b.role_in_case AS role_in_case_b
FROM case_participants a
JOIN case_participants b ON b.person_id = a.person_id
                        AND b.case_id   > a.case_id
JOIN persons p           ON p.person_id = a.person_id
WHERE p.is_placeholder = 0
ORDER BY p.full_name, a.case_id, b.case_id;
GO

-- =====================================================================
-- Q2  Evidence that has never been transferred (custody gap check)
-- Clauses: LEFT JOIN, IS NULL, COALESCE, DATEDIFF, CASE, multi-table join, ORDER BY
-- =====================================================================
SELECT e.evidence_id,
       e.case_id,
       e.description,
       e.disposition_status,
       oc.full_name                                    AS collected_by,
       oh.full_name                                    AS held_by,
       COALESCE(l.address, 'Scene not recorded')       AS collected_at_location,
       DATEDIFF(DAY, e.collected_at, SYSDATETIME())    AS days_since_collected,
       CASE WHEN e.collected_by = e.current_holder_id
            THEN 'Still with the collector' ELSE 'Holder differs from collector' END AS note
FROM evidence e
LEFT JOIN evidence_transfers t ON t.evidence_id = e.evidence_id
JOIN officers oc               ON oc.officer_id = e.collected_by
JOIN officers oh               ON oh.officer_id = e.current_holder_id
LEFT JOIN locations l          ON l.location_id = e.collected_location_id
WHERE t.transfer_id IS NULL
ORDER BY e.evidence_id;
GO

-- =====================================================================
-- Q3  Walk one custody chain from the first handover to the last (recursive CTE)
-- Clauses: WITH (common table expression), recursive CTE, UNION ALL, ROW_NUMBER, JOIN, string functions
-- Change @evidence_id to look at another item. Evidence 1 has three handovers.
-- A chain is unbroken when every handover starts with the officer who received the one before it:
-- the recursion only continues while that is true, so a broken chain stops early and
-- steps_found is smaller than total_transfers.
-- =====================================================================
DECLARE @evidence_id INT = 1;

WITH ordered AS (
  SELECT t.transfer_id, t.evidence_id, t.from_officer_id, t.to_officer_id, t.transferred_at, t.reason,
         ROW_NUMBER() OVER (PARTITION BY t.evidence_id ORDER BY t.transferred_at, t.transfer_id) AS n
  FROM evidence_transfers t
  WHERE t.evidence_id = @evidence_id
),
chain AS (
  -- anchor: the first handover
  SELECT o.n, o.transfer_id, o.from_officer_id, o.to_officer_id, o.transferred_at, o.reason,
         CAST(ofr.full_name + ' -> ' + otr.full_name AS VARCHAR(1000)) AS path
  FROM ordered o
  JOIN officers ofr ON ofr.officer_id = o.from_officer_id
  JOIN officers otr ON otr.officer_id = o.to_officer_id
  WHERE o.n = 1
  UNION ALL
  -- recursion: the next handover must start with the officer who received the previous one
  SELECT o.n, o.transfer_id, o.from_officer_id, o.to_officer_id, o.transferred_at, o.reason,
         CAST(c.path + ' -> ' + otr.full_name AS VARCHAR(1000))
  FROM ordered o
  JOIN chain c      ON o.n = c.n + 1 AND o.from_officer_id = c.to_officer_id
  JOIN officers otr ON otr.officer_id = o.to_officer_id
)
SELECT c.n                                      AS step_no,
       c.transfer_id,
       c.transferred_at,
       c.reason,
       c.path,
       COUNT(*) OVER ()                         AS steps_found,
       (SELECT COUNT(*) FROM evidence_transfers WHERE evidence_id = @evidence_id) AS total_transfers
FROM chain c
ORDER BY c.n
OPTION (MAXRECURSION 100);
GO

-- =====================================================================
-- Q4  Transfers numbered per evidence item, with the time each handover took
-- Clauses: window functions ROW_NUMBER, COUNT OVER, LAG, PARTITION BY, DATEDIFF, JOIN
-- =====================================================================
SELECT t.evidence_id,
       ROW_NUMBER() OVER (PARTITION BY t.evidence_id ORDER BY t.transferred_at, t.transfer_id) AS transfer_no,
       COUNT(*)     OVER (PARTITION BY t.evidence_id)                                          AS total_transfers,
       t.transfer_id,
       ofr.full_name AS from_officer,
       otr.full_name AS to_officer,
       t.transferred_at,
       DATEDIFF(HOUR,
                LAG(t.transferred_at) OVER (PARTITION BY t.evidence_id ORDER BY t.transferred_at, t.transfer_id),
                t.transferred_at) AS hours_since_previous_handover
FROM evidence_transfers t
JOIN officers ofr ON ofr.officer_id = t.from_officer_id
JOIN officers otr ON otr.officer_id = t.to_officer_id
ORDER BY t.evidence_id, transfer_no;
GO

-- =====================================================================
-- Q5  Suspects not yet questioned, in cases that still hold evidence
-- Clauses: subquery in WHERE, EXISTS, NOT EXISTS, IN, multi-table join, ORDER BY
-- =====================================================================
SELECT c.case_id,
       p.full_name        AS suspect,
       sd.alias,
       sd.suspect_status
FROM case_participants cp
JOIN persons p           ON p.person_id = cp.person_id
JOIN suspect_details sd  ON sd.participant_id = cp.participant_id
JOIN cases c             ON c.case_id = cp.case_id
WHERE cp.role_in_case = 'Suspect'
  AND NOT EXISTS (SELECT 1
                  FROM statements s
                  WHERE s.participant_id = cp.participant_id)
  AND EXISTS (SELECT 1
              FROM evidence e
              WHERE e.case_id = cp.case_id
                AND e.disposition_status IN ('In Custody', 'In Lab'))
ORDER BY c.case_id, p.full_name;
GO