-- =====================================================================
-- S6  Two similar thefts, then a link between them            (owner: B, must pass)
-- EXPECTED RESULT (taskbook): separate cases; the link is stored with the smaller case ID first;
--                             the same link entered twice is rejected.
-- Every step below must show PASS. Rolled back at the end. Run it in the casevault database.
-- Note: the last check calls the procedure with a duplicate link on purpose. The procedure rolls back
-- when it rejects, so it runs LAST; the results table keeps its rows (a table variable is not rolled back).
-- =====================================================================
USE casevault;
GO
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, step VARCHAR(100), actual VARCHAR(100), result VARCHAR(4));
DECLARE @X INT, @Y INT, @c1 INT, @c2 INT, @msg VARCHAR(200), @err INT;

BEGIN TRANSACTION;

-- two similar thefts, a day apart (copies of incident 8, a theft), each opened as its own case
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, reported_at FROM incidents WHERE incident_id = 8;
SET @X = SCOPE_IDENTITY();
INSERT INTO incidents (category_id, location_id, station_id, incident_status_id, reported_by, complainant_id, occurred_at, reported_at)
SELECT category_id, location_id, station_id, 1, reported_by, complainant_id, occurred_at, DATEADD(DAY, 1, reported_at) FROM incidents WHERE incident_id = 8;
SET @Y = SCOPE_IDENTITY();

EXEC dbo.sp_review_incident @X, 'Case Opened', 21, NULL, NULL, @c1 OUTPUT, NULL, '1';
EXEC dbo.sp_review_incident @Y, 'Case Opened', 21, NULL, NULL, @c2 OUTPUT, NULL, '1';

INSERT @r VALUES ('Two separate cases exist (not one merged case)',
  CONCAT(@c1, ' and ', @c2),
  CASE WHEN @c1 IS NOT NULL AND @c2 IS NOT NULL AND @c1 <> @c2 THEN 'PASS' ELSE 'FAIL' END);

-- link them, giving the LARGER case id first on purpose
EXEC dbo.sp_link_related_cases @c2, @c1, 'Same Method', 'Suspected', 2, NULL, 'Two similar thefts in the same area';

INSERT @r VALUES ('Link stored with the smaller case id first',
  (SELECT CONCAT(case_id_1, ',', case_id_2) FROM case_relationships WHERE relationship_type = 'Same Method' AND case_id_1 IN (@c1, @c2)),
  CASE WHEN EXISTS (SELECT 1 FROM case_relationships WHERE relationship_type = 'Same Method' AND case_id_1 = @c1 AND case_id_2 = @c2) THEN 'PASS' ELSE 'FAIL' END);

-- the same link entered twice directly into the table: the UNIQUE rule rejects it
BEGIN TRY
  INSERT INTO case_relationships (case_id_1, case_id_2, identified_by, relationship_type, relationship_status, reason)
  VALUES (@c1, @c2, 2, 'Same Method', 'Suspected', 'entered again');
  SET @err = 0;
END TRY BEGIN CATCH SET @err = ERROR_NUMBER(); END CATCH
INSERT @r VALUES ('Same link inserted twice is rejected by the table (error 2627)',
  CAST(@err AS VARCHAR(20)),
  CASE WHEN @err = 2627 THEN 'PASS' ELSE 'FAIL' END);
INSERT @r VALUES ('Still only one link for the pair',
  CAST((SELECT COUNT(*) FROM case_relationships WHERE case_id_1 = @c1 AND case_id_2 = @c2) AS VARCHAR(20)),
  CASE WHEN (SELECT COUNT(*) FROM case_relationships WHERE case_id_1 = @c1 AND case_id_2 = @c2) = 1 THEN 'PASS' ELSE 'FAIL' END);

-- the same link entered twice through the procedure, in the other order: rejected with a clear message (runs last)
BEGIN TRY
  EXEC dbo.sp_link_related_cases @c1, @c2, 'Same Method', 'Suspected', 2, NULL, 'again';
  SET @msg = 'no error';
END TRY BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
INSERT @r VALUES ('Same link entered again through the procedure is rejected', @msg,
  CASE WHEN @msg LIKE 'This relationship already has that status%' THEN 'PASS' ELSE 'FAIL' END);

IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SELECT * FROM @r ORDER BY n;
GO
