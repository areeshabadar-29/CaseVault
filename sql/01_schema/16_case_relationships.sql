-- 16_case_relationships.sql
-- Related cases stay separate (U22). A link is only a recorded connection.
CREATE TABLE case_relationships (
  relationship_id     INT IDENTITY(1,1) PRIMARY KEY,
  case_id_1           INT NOT NULL,
  case_id_2           INT NOT NULL,
  identified_by       INT NOT NULL,
  approved_by         INT NULL,
  relationship_type   VARCHAR(30) NOT NULL,
  relationship_status VARCHAR(20) NOT NULL,
  reason              VARCHAR(500) NOT NULL,
  -- U20: smaller case id always first, so 101-102 and 102-101 cannot both exist
  CONSTRAINT chk_case_relationships_order CHECK (case_id_1 < case_id_2),
  CONSTRAINT chk_case_relationships_status CHECK (relationship_status IN ('Suspected','Confirmed','Disproved')),
  -- a Confirmed link must have an approving SHO, SDPO, or SP
  CONSTRAINT chk_case_relationships_confirmed CHECK (relationship_status <> 'Confirmed' OR approved_by IS NOT NULL),
  CONSTRAINT uq_case_relationships_pair UNIQUE (case_id_1, case_id_2, relationship_type),
  CONSTRAINT fk_case_relationships_case1 FOREIGN KEY (case_id_1)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_relationships_case2 FOREIGN KEY (case_id_2)
    REFERENCES cases (case_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_relationships_identifier FOREIGN KEY (identified_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION,
  CONSTRAINT fk_case_relationships_approver FOREIGN KEY (approved_by)
    REFERENCES officers (officer_id) ON DELETE NO ACTION
);
GO
