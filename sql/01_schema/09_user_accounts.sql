-- 09_user_accounts.sql
CREATE TABLE user_accounts (
  user_id       INT IDENTITY(1,1) PRIMARY KEY,
  officer_id    INT NOT NULL,
  role_id       INT NOT NULL,
  username      VARCHAR(50) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  is_active     BIT NOT NULL CONSTRAINT df_user_accounts_active DEFAULT 1,
  CONSTRAINT uq_user_accounts_username UNIQUE (username),
  CONSTRAINT fk_user_accounts_officers FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_user_accounts_roles FOREIGN KEY (role_id)
    REFERENCES roles (role_id) ON DELETE NO ACTION
);
GO