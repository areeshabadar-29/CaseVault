-- test_phase1_ranks.sql : run after a full rebuild. Expected: every row PASS.
SET NOCOUNT ON;
DECLARE @r TABLE (id INT IDENTITY(1,1), test VARCHAR(100), result VARCHAR(4), detail VARCHAR(300));
DECLARE @n INT, @total INT;

SELECT @n = COUNT(*) FROM ranks;
INSERT @r (test, result, detail) VALUES ('12 ranks are seeded (incl. distinct ASP and DSP at BPS-17)', CASE WHEN @n = 12 THEN 'PASS' ELSE 'FAIL' END, CONCAT('found ', @n));

INSERT @r (test, result, detail)
SELECT 'Constable is level 1 and Inspector General is level 11',
  CASE WHEN (SELECT rank_level FROM ranks WHERE rank_name = 'Constable') = 1
        AND (SELECT rank_level FROM ranks WHERE rank_name = 'Inspector General') = 11 THEN 'PASS' ELSE 'FAIL' END, '';

SELECT @n = COUNT(*) FROM officers o JOIN ranks r ON r.rank_id = o.rank_id;
SELECT @total = COUNT(*) FROM officers;
INSERT @r (test, result, detail) VALUES ('Every officer has a valid rank', CASE WHEN @n = @total THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of ', @total));

SELECT @n = COUNT(*)
FROM officers o JOIN ranks ro ON ro.rank_id = o.rank_id
JOIN officers s ON s.officer_id = o.reports_to_officer_id JOIN ranks rs ON rs.rank_id = s.rank_id
WHERE rs.rank_level <= ro.rank_level;
INSERT @r (test, result, detail) VALUES ('Nobody reports to an officer of equal or lower rank', CASE WHEN @n = 0 THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' violations'));

SELECT @n = COUNT(*) FROM police_stations ps
WHERE (SELECT COUNT(*) FROM station_postings sp WHERE sp.station_id = ps.station_id AND sp.post = 'SHO' AND sp.to_date IS NULL) = 1;
SELECT @total = COUNT(*) FROM police_stations;
INSERT @r (test, result, detail) VALUES ('Every station has exactly one current SHO', CASE WHEN @n = @total THEN 'PASS' ELSE 'FAIL' END, CONCAT(@n, ' of ', @total, ' stations'));

-- Rejections. Each one runs in its own transaction, because the trigger rolls the transaction back.
BEGIN TRANSACTION;
BEGIN TRY
  UPDATE officers SET reports_to_officer_id = 4 WHERE officer_id = 3;   -- both are Sub-Inspectors
  INSERT @r (test, result, detail) VALUES ('Reporting officer of equal rank is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Reporting officer of equal rank is rejected', CASE WHEN ERROR_NUMBER() = 50202 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO station_postings (officer_id, station_id, post, from_date, to_date)
  VALUES (8, 2, 'SHO', '2025-01-01', '2025-12-31');                    -- officer 8 is an Assistant Sub-Inspector
  INSERT @r (test, result, detail) VALUES ('Assistant Sub-Inspector cannot be SHO', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Assistant Sub-Inspector cannot be SHO', CASE WHEN ERROR_NUMBER() = 50200 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO station_postings (officer_id, station_id, post, from_date)
  VALUES (3, 2, 'Investigation Officer', '2026-01-01');                -- officer 3 belongs to station 1
  INSERT @r (test, result, detail) VALUES ('Officer cannot be posted at another station', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('Officer cannot be posted at another station', CASE WHEN ERROR_NUMBER() = 50201 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

BEGIN TRANSACTION;
BEGIN TRY
  INSERT INTO station_postings (officer_id, station_id, post, from_date)
  VALUES (3, 1, 'SHO', '2026-06-01');                                  -- station 1 already has a current SHO
  INSERT @r (test, result, detail) VALUES ('A second current SHO is rejected', 'FAIL', 'no error was raised');
END TRY
BEGIN CATCH
  INSERT @r (test, result, detail) VALUES ('A second current SHO is rejected', CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT test, result, detail FROM @r ORDER BY id;
SELECT SUM(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END) AS passed, COUNT(*) AS total FROM @r;
