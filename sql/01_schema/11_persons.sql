-- 11_persons.sql  
SET QUOTED_IDENTIFIER ON;
GO

CREATE TABLE persons (
  person_id      INT IDENTITY(1,1) PRIMARY KEY,
  full_name      VARCHAR(100) NOT NULL,
  national_id    VARCHAR(20)  NULL,
  is_placeholder BIT          NOT NULL CONSTRAINT df_persons_is_placeholder DEFAULT 0,
  CONSTRAINT chk_persons_full_name CHECK (LEN(LTRIM(RTRIM(full_name))) > 0),
  CONSTRAINT chk_persons_national_id CHECK (national_id IS NULL OR LEN(LTRIM(RTRIM(national_id))) > 0),
  CONSTRAINT chk_persons_placeholder_no_id CHECK (is_placeholder = 0 OR national_id IS NULL)
);
GO
CREATE UNIQUE INDEX uq_persons_national_id
  ON persons (national_id)
  WHERE national_id IS NOT NULL;
GO