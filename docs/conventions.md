# Conventions
- Database: Microsoft SQL Server (T-SQL), run from SSMS or sqlcmd.
- Names: snake_case. Tables plural (officers), primary keys `<table_singular>_id` as `INT IDENTITY(1,1)`.
- Foreign keys: `fk_<child>_<parent>`. Other constraints: `chk_`, `uq_`, `idx_` prefixes; defaults `df_<table>_<column>`.
- Default `ON DELETE NO ACTION` (SQL Server's RESTRICT). Nothing is deleted; use status changes.
- Statuses: lookup tables, except officers.duty_status (VARCHAR with CHECK).
- Booleans are `BIT`, timestamps are `DATETIME2` with `SYSDATETIME()`. Reserved words in square brackets, for example `[rank]`.
- Every file ends with `GO`. One file per table in sql/01_schema, numbered in create order.
- Never edit another member's table file. Request changes via an issue titled `Change request: table.column`.
- Never commit to main directly. Rebuild from build_all.sql before every push.