-- fn_is_sho_or_above: 1 if the officer is Active and has an active command role (SHO, SDPO, SP, DPO/CPO), else 0.
-- Called by B's and C's procedures (H5).
CREATE OR ALTER FUNCTION dbo.fn_is_sho_or_above (@officer_id INT)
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
      AND r.role_name IN ('SHO', 'SDPO', 'SP', 'DPO/CPO', 'Station Commander')
      AND o.duty_status = 'Active'
  )
    SET @result = 1;

  RETURN @result;
END;
GO
