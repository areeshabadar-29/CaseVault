-- 09_user_accounts.sql
CREATE TABLE user_accounts (
  user_id       INT AUTO_INCREMENT PRIMARY KEY,
  officer_id    INT NOT NULL,
  role_id       INT NOT NULL,
  username      VARCHAR(50) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  CONSTRAINT uq_user_accounts_username UNIQUE (username),
  CONSTRAINT fk_user_accounts_officers FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE RESTRICT,
  CONSTRAINT fk_user_accounts_roles FOREIGN KEY (role_id)
    REFERENCES roles (role_id) ON DELETE RESTRICT
) ENGINE=InnoDB;