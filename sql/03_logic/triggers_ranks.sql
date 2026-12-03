-- triggers_ranks.sql  (Phase 1)
-- Rule 1: an officer must report to somebody of a HIGHER rank.
CREATE OR ALTER TRIGGER dbo.trg_officers_chain_of_command ON dbo.officers
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF NOT (UPDATE(rank_id) OR UPDATE(reports_to_officer_id)) RETURN;
  IF EXISTS (
    SELECT 1
    FROM dbo.officers o
    JOIN dbo.ranks ro ON ro.rank_id = o.rank_id
    JOIN dbo.officers s ON s.officer_id = o.reports_to_officer_id
    JOIN dbo.ranks rs ON rs.rank_id = s.rank_id
    WHERE rs.rank_level <= ro.rank_level
      AND (o.officer_id IN (SELECT officer_id FROM inserted)
        OR s.officer_id IN (SELECT officer_id FROM inserted)))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50202, 'An officer must report to someone of a higher rank.', 1;
  END
END;
GO

-- Rule 2: an officer can only be posted at his own station.
-- Rule 3: an SHO must be a Sub-Inspector or higher.
CREATE OR ALTER TRIGGER dbo.trg_station_postings_rules ON dbo.station_postings
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.officers o ON o.officer_id = i.officer_id
             WHERE o.station_id <> i.station_id)
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50201, 'An officer can only be posted at his own station.', 1;
  END
  IF EXISTS (SELECT 1 FROM inserted i
             JOIN dbo.officers o ON o.officer_id = i.officer_id
             JOIN dbo.ranks r ON r.rank_id = o.rank_id
             WHERE i.post = 'SHO'
               AND r.rank_level < (SELECT rank_level FROM dbo.ranks WHERE rank_name = 'Sub-Inspector'))
  BEGIN
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW 50200, 'An SHO must be a Sub-Inspector or higher.', 1;
  END
END;
GO
