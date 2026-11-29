-- test_h6_b.sql  (Member B)  Tests dbo.fn_has_active_assignment
-- Run on a database built from build_all.sql (uses B's seed data).
-- EXPECTED: every row in the result grid shows PASS.
--   case 1: officers 2 (Primary) and 3 (Support) are active          -> 1, 1
--   case 1: officer 5 was never assigned                             -> 0
--   case 3: officer 6's assignment ended on 2026-11-06 (case closed) -> 0
--   case 5: officer 9 has a new active Primary since 2026-11-22      -> 1
--   case 5: officer 11's Support assignment ended on 2026-10-30      -> 0
--   case 6: officer 10 was reassigned away (ended); officer 11 active-> 0, 1
--   case 7: officer 4 (Primary, on leave) still holds the case       -> 1
--   case 7: officer 3 is the Temporary Cover                         -> 1
--   case 8: nobody assigned yet (unassigned case)                    -> 0
--   unknown officer, unknown case, NULL inputs                       -> 0
SET NOCOUNT ON;
SELECT t.test_name,
       t.expected,
       dbo.fn_has_active_assignment(t.officer_id, t.case_id) AS actual,
       CASE WHEN dbo.fn_has_active_assignment(t.officer_id, t.case_id) = t.expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM (VALUES
  ('Case 1: Primary officer 2 is active',         2,    1,    1),
  ('Case 1: Support officer 3 is active',         3,    1,    1),
  ('Case 1: officer 5 never assigned',            5,    1,    0),
  ('Case 3: ended assignment of officer 6',       6,    3,    0),
  ('Case 5: reopened, officer 9 active again',    9,    5,    1),
  ('Case 5: ended Support of officer 11',         11,   5,    0),
  ('Case 6: reassigned-away officer 10',          10,   6,    0),
  ('Case 6: new Primary officer 11',              11,   6,    1),
  ('Case 7: Primary officer 4 (on leave)',        4,    7,    1),
  ('Case 7: Temporary Cover officer 3',           3,    7,    1),
  ('Case 8: unassigned case, officer 2',          2,    8,    0),
  ('Unknown officer 999',                         999,  1,    0),
  ('Unknown case 999',                            2,    999,  0),
  ('NULL officer',                                NULL, 1,    0),
  ('NULL case',                                   2,    NULL, 0)
) AS t(test_name, officer_id, case_id, expected);
GO
