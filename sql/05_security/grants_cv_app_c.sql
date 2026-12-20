-- grants_cv_app_c.sql  (Member C: C1 PFSA, C2 warrants/PO, C3 integrity)
-- Grants the least-privilege app role r_app read access to Member C views/tables and
-- EXECUTE on Member C procedures/functions. Safe to run many times. No INSERT/UPDATE/DELETE is granted.
USE casevault;
GO
DECLARE @s NVARCHAR(MAX) = N'';
SELECT @s += CASE
               WHEN o.type IN ('V', 'U', 'IF', 'TF') THEN N'GRANT SELECT ON '
               WHEN o.type IN ('P', 'FN')            THEN N'GRANT EXECUTE ON '
             END + QUOTENAME(SCHEMA_NAME(o.schema_id)) + N'.' + QUOTENAME(o.name) + N' TO r_app;' + CHAR(10)
FROM sys.objects o
WHERE o.type IN ('V', 'U', 'IF', 'TF', 'P', 'FN')
  AND o.is_ms_shipped = 0
  AND (o.name LIKE '%warrant%' OR o.name LIKE '%watchlist%' OR o.name LIKE '%proclaimed%'
       OR o.name LIKE '%pfsa%'  OR o.name LIKE '%integrity%');
PRINT @s;
EXEC (@s);
GO