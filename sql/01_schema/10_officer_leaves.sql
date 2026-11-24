-- 10_officer_leaves.sql
CREATE TABLE officer_leaves (
  leave_id    INT AUTO_INCREMENT PRIMARY KEY,
  officer_id  INT NOT NULL,
  approved_by INT NOT NULL,
  from_date   DATE NOT NULL,
  to_date     DATE NOT NULL,
  reason      VARCHAR(255) NOT NULL,
  CONSTRAINT chk_officer_leaves_dates CHECK (from_date <= to_date),
  CONSTRAINT fk_officer_leaves_officer FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE RESTRICT,
  CONSTRAINT fk_officer_leaves_approver FOREIGN KEY (approved_by)
    REFERENCES officers (officer_id) ON DELETE RESTRICT
) ENGINE=InnoDB;