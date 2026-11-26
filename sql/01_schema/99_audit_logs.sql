-- 99_audit_logs.sql
CREATE TABLE audit_logs (
  log_id     INT IDENTITY(1,1) PRIMARY KEY,
  user_id    INT NULL,
  action     VARCHAR(50) NOT NULL,
  table_name VARCHAR(128) NOT NULL,
  record_id  INT NOT NULL,
  logged_at  DATETIME2 NOT NULL CONSTRAINT df_audit_logs_logged_at DEFAULT SYSDATETIME(),
  CONSTRAINT fk_audit_logs_user_accounts FOREIGN KEY (user_id)
    REFERENCES user_accounts (user_id) ON DELETE NO ACTION
);
GO