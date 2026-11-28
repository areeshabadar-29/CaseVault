-- Composite: filter officers by station and status (Report 2, v_officer_workload)
CREATE NONCLUSTERED INDEX idx_officers_station_status ON officers (station_id, duty_status);
GO
-- UNIQUE: an officer cannot have two leave records starting the same day
CREATE UNIQUE NONCLUSTERED INDEX uq_officer_leaves_officer_from ON officer_leaves (officer_id, from_date);
GO
-- Date-range lookups of leave (Q2, v_cases_needing_cover)
CREATE NONCLUSTERED INDEX idx_officer_leaves_dates ON officer_leaves (from_date, to_date) INCLUDE (officer_id);
GO
-- History of one record (audit trail lookups)
CREATE NONCLUSTERED INDEX idx_audit_logs_table_record ON audit_logs (table_name, record_id) INCLUDE (action, logged_at);
GO
-- Recent activity (Q4, auditor view)
CREATE NONCLUSTERED INDEX idx_audit_logs_logged_at ON audit_logs (logged_at DESC);
GO
-- Foreign key columns are not indexed automatically in SQL Server
CREATE NONCLUSTERED INDEX idx_locations_area ON locations (area_id);
GO