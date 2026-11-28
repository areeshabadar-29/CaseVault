-- Load test only: 50,000 audit rows (audit rows cannot be deleted, so rebuild the database afterwards)
INSERT INTO audit_logs (user_id, action, table_name, record_id)
SELECT TOP 50000 NULL, 'BULK', 'cases', ABS(CHECKSUM(NEWID())) % 1000 + 1
FROM sys.all_objects a CROSS JOIN sys.all_objects b;
GO
SET STATISTICS IO ON;

-- BEFORE
DROP INDEX idx_audit_logs_table_record ON audit_logs;
SELECT action, logged_at FROM audit_logs WHERE table_name = 'cases' AND record_id = 42;

-- AFTER
CREATE NONCLUSTERED INDEX idx_audit_logs_table_record ON audit_logs (table_name, record_id) INCLUDE (action, logged_at);
SELECT action, logged_at FROM audit_logs WHERE table_name = 'cases' AND record_id = 42;

SET STATISTICS IO OFF;