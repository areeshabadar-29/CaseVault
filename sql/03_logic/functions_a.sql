-- fn_is_supervisor: 1 if the officer is Active and has an active Station Commander account, else 0.
-- Called by B's and C's procedures (H5).
CREATE OR ALTER FUNCTION dbo.fn_is_supervisor (@officer_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @result BIT = 0;

  IF EXISTS (
    SELECT 1
    FROM user_accounts ua
    JOIN roles r    ON r.role_id = ua.role_id
    JOIN officers o ON o.officer_id = ua.officer_id
    WHERE ua.officer_id = @officer_id
      AND ua.is_active = 1
      AND r.role_name = 'Station Commander'
      AND o.duty_status = 'Active'
  )
    SET @result = 1;

  RETURN @result;
END;
GO