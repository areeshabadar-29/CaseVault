-- fn_case_has_open_evidence (H7): 1 while any evidence item of the case is not yet
-- Returned, Sent to Court or Destroyed, else 0. B's sp_change_case_status calls it before closing a case (U27).
CREATE OR ALTER FUNCTION dbo.fn_case_has_open_evidence (@case_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @result BIT = 0;

  IF EXISTS (
    SELECT 1
    FROM evidence
    WHERE case_id = @case_id
      AND disposition_status NOT IN ('Returned','Sent to Court','Destroyed')
  )
    SET @result = 1;

  RETURN @result;
END;
GO