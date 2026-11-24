CREATE TABLE case_statuses (
  status_id   INT AUTO_INCREMENT PRIMARY KEY,
  status_name VARCHAR(40) NOT NULL,
  CONSTRAINT uq_case_statuses_name UNIQUE (status_name)
) ENGINE=InnoDB;