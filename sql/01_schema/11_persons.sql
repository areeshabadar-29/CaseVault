-- 11_persons.sql  (level 0: no foreign keys)  Owner: Member C
-- One row per real-world person. What the person IS in a case (victim, witness,
-- suspect...) lives in case_participants, never here  (U40).
CREATE TABLE persons (
  person_id      INT AUTO_INCREMENT PRIMARY KEY,
  full_name      VARCHAR(100) NOT NULL,
  national_id    VARCHAR(20)  NULL,
  is_placeholder BOOLEAN      NOT NULL DEFAULT FALSE,
  -- U43: same ID twice is rejected. U44: NULL is allowed many times in a UNIQUE column.
  CONSTRAINT uq_persons_national_id UNIQUE (national_id),
  CONSTRAINT chk_persons_full_name CHECK (CHAR_LENGTH(TRIM(full_name)) > 0),
  -- an empty string '' is NOT NULL, so two of them would collide; force NULL instead
  CONSTRAINT chk_persons_national_id CHECK (national_id IS NULL OR CHAR_LENGTH(TRIM(national_id)) > 0),
  -- U42: an "Unknown Suspect" placeholder never carries a real ID
  CONSTRAINT chk_persons_placeholder_no_id CHECK (is_placeholder = FALSE OR national_id IS NULL)
) ENGINE=InnoDB;
