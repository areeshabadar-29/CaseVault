-- functions_b.sql  (Member B)
-- H6: dbo.fn_has_active_assignment(@officer_id, @case_id)
-- Returns 1 when the officer has an ACTIVE assignment on the case, otherwise 0.
-- Active = end_date is empty, or the end date is today or later (the same rule A's
-- v_officer_workload uses). Primary, Support and Temporary Cover all count.
-- Wrong or empty inputs (unknown officer, unknown case, NULL) return 0, never an error.
--
-- How to call (the dbo. prefix is required for scalar functions):
--   SELECT dbo.fn_has_active_assignment(@officer_id, @case_id);
--   IF dbo.fn_has_active_assignment(@officer_id, @case_id) = 0 THROW 50010, 'Officer is not assigned to this case', 1;
CREATE OR ALTER FUNCTION dbo.fn_has_active_assignment (@officer_id INT, @case_id INT)
RETURNS BIT
AS
BEGIN
  RETURN CASE WHEN EXISTS (
           SELECT 1
           FROM case_assignments
           WHERE officer_id = @officer_id
             AND case_id    = @case_id
             AND (end_date IS NULL OR end_date >= CAST(SYSDATETIME() AS DATE)))
         THEN 1 ELSE 0 END;
END;
GO
