# Conventions
- Names: snake_case. Tables plural (officers), primary keys `<table_singular>_id`.
- Foreign keys: `fk_<child>_<parent>`. Other constraints: `chk_`, `uq_`, `idx_` prefixes.
- Default `ON DELETE RESTRICT`. Nothing is deleted; use status changes.
- Engine InnoDB, utf8mb4. Statuses: lookup tables, except officers.duty_status (ENUM).
- One file per table in sql/01_schema, numbered in create order.
- Never edit another member's table file. Request changes via an issue titled `Change request: table.column`.
- Never commit to main directly. Rebuild from build_all.sql before every push.