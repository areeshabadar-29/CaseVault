-- 99_audit_logs.sql  (created last, level 6)
CREATE TABLE audit_logs (
  log_id     INT AUTO_INCREMENT PRIMARY KEY,
  user_id    INT NULL,
  action     VARCHAR(50) NOT NULL,
  table_name VARCHAR(64) NOT NULL,
  record_id  INT NOT NULL,
  logged_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_audit_logs_user_accounts FOREIGN KEY (user_id)
    REFERENCES user_accounts (user_id) ON DELETE RESTRICT
) ENGINE=InnoDB;