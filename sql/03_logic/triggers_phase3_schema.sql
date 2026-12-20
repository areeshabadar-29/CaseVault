-- triggers_phase3_schema.sql (Phase 3 — Configurable Settings Helper & Challan Deadline Triggers)
-- Uses dbo.system_settings ('challan_days', default 14) so the deadline is never hard-coded.
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION dbo.fn_get_setting_int (
  @setting_key VARCHAR(50),
  @default_val INT
)
RETURNS INT
AS
BEGIN
  DECLARE @v INT = NULL;
  SELECT @v = TRY_CAST(setting_value AS INT)
  FROM dbo.system_settings
  WHERE setting_key = @setting_key;
  RETURN ISNULL(@v, @default_val);
END;
GO

-- When an FIR is registered (or its registered_at is set), set cases.challan_due_at = registered_at + challan_days
CREATE OR ALTER TRIGGER dbo.trg_firs_set_challan_due
ON dbo.firs
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

  DECLARE @days INT = dbo.fn_get_setting_int('challan_days', 14);

  UPDATE c
  SET c.challan_due_at = DATEADD(DAY, @days, i.registered_at)
  FROM dbo.cases c
  JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN inserted i            ON i.incident_id = ci.incident_id
  WHERE i.registered_at IS NOT NULL;
END;
GO

-- Safety net: if a case_incidents Original link is inserted after the FIR already existed, set challan_due_at
CREATE OR ALTER TRIGGER dbo.trg_case_incidents_set_challan_due
ON dbo.case_incidents
AFTER INSERT
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT EXISTS (SELECT 1 FROM inserted WHERE link_type = 'Original') RETURN;

  DECLARE @days INT = dbo.fn_get_setting_int('challan_days', 14);

  UPDATE c
  SET c.challan_due_at = DATEADD(DAY, @days, f.registered_at)
  FROM dbo.cases c
  JOIN inserted ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
  JOIN dbo.firs f  ON f.incident_id = ci.incident_id
  WHERE c.challan_due_at IS NULL
    AND f.registered_at IS NOT NULL;
END;
GO
