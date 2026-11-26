-- 03_crime_categories.sql
CREATE TABLE crime_categories (
  category_id   INT IDENTITY(1,1) PRIMARY KEY,
  category_name VARCHAR(100) NOT NULL,
  description   VARCHAR(255) NULL,
  CONSTRAINT uq_crime_categories_name UNIQUE (category_name)
);
GO