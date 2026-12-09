-- 15_case_assignments.sql
-- Assignment history. Rows are never deleted: an assignment is ended with end_date (U23).
SET QUOTED_IDENTIFIER ON;
GO

CREATE TABLE case_assignments (
  assignment_id   INT IDENTITY(1,1) PRIMARY KEY,
  case_id         INT NOT NULL,
  officer_id      INT NOT NULL,
  assigned_by     INT NOT NULL,
  leave_id        INT NULL,                 -- only for Temporary Cover
  assignment_type VARCHAR(20) NOT NULL,
  start_date      DATE NOT NULL,
  end_date        DATE NULL,                -- NULL = still active
  CONSTRAINT chk_case_assignments_type CHECK (assignment_type IN ('Primary','Support','Temporary Cover')),
  CONSTRAINT chk_case_assignments_dates CHECK (end_date IS NULL OR end_date >= start_date),
  -- Temporary Cover must point at a leave, other types must not
  CONSTRAINT chk_case_assignments_cover_leave CHECK (
    (assignment_type = 'Temporary Cover' AND leave_id IS NOT NULL)
    OR (assignment_type <> 'Temporary Cover' AND leave_id IS NULL)),
  CONSTRAINT fk_case_assignments_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_assignments_officer FOREIGN KEY (officer_id)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_assignments_assigner FOREIGN KEY (assigned_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_assignments_leave FOREIGN KEY (leave_id)
    REFERENCES officer_leaves (leave_id) ON DELETE NO ACTION
);
GO
-- U18/U29: one case has at most ONE active Primary investigator, even if two
-- command officers assign at the same moment (the second insert fails).
CREATE UNIQUE INDEX uq_case_assignments_one_active_primary
  ON case_assignments (case_id)
  WHERE assignment_type = 'Primary' AND end_date IS NULL;
GO
-- The same officer cannot have two active assignments on one case.
CREATE UNIQUE INDEX uq_case_assignments_one_active_per_officer
  ON case_assignments (case_id, officer_id)
  WHERE end_date IS NULL;
GO
