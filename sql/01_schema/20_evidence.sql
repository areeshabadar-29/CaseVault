-- 20_evidence.sql  (level 4)  Owner: Member C
-- Evidence is never deleted. current_holder_id is the officer who holds the item
-- now; it is changed only by a transfer (trigger/procedure), never by hand.
CREATE TABLE evidence (
  evidence_id           INT AUTO_INCREMENT PRIMARY KEY,
  case_id               INT NOT NULL,
  collected_by          INT NOT NULL,
  collected_location_id INT NULL,
  current_holder_id     INT NOT NULL,
  description           VARCHAR(500) NOT NULL,
  collected_at          DATETIME NOT NULL,
  disposition_status    ENUM('In Custody','In Lab','Sent to Court','Returned','Destroyed')
                        NOT NULL DEFAULT 'In Custody',
  CONSTRAINT chk_evidence_description CHECK (CHAR_LENGTH(TRIM(description)) > 0),
  CONSTRAINT fk_evidence_cases FOREIGN KEY (case_id)
    REFERENCES cases (case_id) ON DELETE RESTRICT,
  CONSTRAINT fk_evidence_collector FOREIGN KEY (collected_by)
    REFERENCES officers (officer_id) ON DELETE RESTRICT,
  CONSTRAINT fk_evidence_locations FOREIGN KEY (collected_location_id)
    REFERENCES locations (location_id) ON DELETE RESTRICT,
  CONSTRAINT fk_evidence_holder FOREIGN KEY (current_holder_id)
    REFERENCES officers (officer_id) ON DELETE RESTRICT
) ENGINE=InnoDB;
