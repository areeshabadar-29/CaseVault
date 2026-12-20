-- 23_seed_phase3_settings_backfill.sql (Phase 3 — Seed challan_days Setting & Backfill challan_due_at)
-- Idempotent seed & backfill run BEFORE triggers in build_all.sql.
SET QUOTED_IDENTIFIER ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.system_settings WHERE setting_key = 'challan_days')
BEGIN
  INSERT INTO dbo.system_settings (setting_key, setting_value, description)
  VALUES ('challan_days', '14', 'CrPC s.173(1) statutory deadline (in days) from FIR registration to Challan submission');
END;
GO

-- Backfill cases.challan_due_at for every existing case that has an Original FIR
DECLARE @challan_days INT = ISNULL(
  (SELECT TRY_CAST(setting_value AS INT) FROM dbo.system_settings WHERE setting_key = 'challan_days'),
  14
);

UPDATE c
SET c.challan_due_at = DATEADD(DAY, @challan_days, f.registered_at)
FROM dbo.cases c
JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
JOIN dbo.firs f            ON f.incident_id = ci.incident_id
WHERE c.challan_due_at IS NULL;
GO
