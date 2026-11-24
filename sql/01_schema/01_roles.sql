CREATE TABLE roles (
  role_id     INT AUTO_INCREMENT PRIMARY KEY,
  role_name   VARCHAR(50) NOT NULL,
  description VARCHAR(255) NULL,
  CONSTRAINT uq_roles_role_name UNIQUE (role_name)
) ENGINE=InnoDB;