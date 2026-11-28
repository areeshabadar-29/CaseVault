-- 01_roles.sql
CREATE TABLE roles (
  role_id     INT IDENTITY(1,1) PRIMARY KEY,
  role_name   VARCHAR(50) NOT NULL,
  description VARCHAR(255) NULL,
  CONSTRAINT uq_roles_role_name UNIQUE (role_name)
);
GO