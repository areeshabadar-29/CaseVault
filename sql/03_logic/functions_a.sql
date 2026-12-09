-- fn_is_sho_or_above: 1 if the officer is Active and holds a current command designation (SHO, SDPO, SP)
-- with sufficient rank, else 0. Called by B's and C's procedures (H5).
CREATE OR ALTER FUNCTION dbo.fn_is_sho_or_above (@officer_id INT)
RETURNS BIT
AS
BEGIN
  DECLARE @result BIT = 0;

  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
    JOIN dbo.officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
    JOIN dbo.designations d ON d.designation_id = od.designation_id
    WHERE o.officer_id = @officer_id
      AND o.duty_status = 'Active'
      AND d.short_code IN ('SHO', 'SDPO', 'SP_INV', 'SP_OPS')
      AND (d.min_rank_level IS NULL OR rk.rank_level >= d.min_rank_level)
  )
    SET @result = 1;

  RETURN @result;
END;
GO
