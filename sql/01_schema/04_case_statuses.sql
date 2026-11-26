-- 04_case_statuses.sql
CREATE TABLE case_statuses (
  status_id   INT IDENTITY(1,1) PRIMARY KEY,
  status_name VARCHAR(40) NOT NULL,
  CONSTRAINT uq_case_statuses_name UNIQUE (status_name)
);
GO