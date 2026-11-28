-- 17_investigation_updates.sql
-- Case timeline and status history. Rows are added, never edited or deleted.
CREATE TABLE investigation_updates (
  update_id     INT IDENTITY(1,1) PRIMARY KEY,
  case_id       INT NOT NULL,
  officer_id    INT NOT NULL,              -- the person who actually made the update (U33)
  old_status_id INT NULL,
  new_status_id INT NULL,
  update_note   VARCHAR(1000) NOT NULL,
  updated_at    DATETIME2(0) NOT NULL CONSTRAINT df_investigation_updates_at DEFAULT SYSDATETIME(),
  -- a plain note has no status; a status change must really change the status
  CONSTRAINT chk_investigation_updates_status CHECK (
    (old_status_id IS NULL AND new_status_id IS NULL)
    OR (new_status_id IS NOT NULL AND (old_status_id IS NULL OR old_status_id <> new_status_id))),
  CONSTRAINT fk_investigation_updates_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_investigation_updates_officer FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_investigation_updates_old_status FOREIGN KEY (old_status_id)
    REFERENCES case_statuses (status_id) ON DELETE NO ACTION,
  CONSTRAINT fk_investigation_updates_new_status FOREIGN KEY (new_status_id)
    REFERENCES case_statuses (status_id) ON DELETE NO ACTION
);
GO
