-- procedures_fyp_b.sql (FYP Member B — Stored Procedures)
-- Error code range reserved for Member B: 50400 - 50449
--   Task B1 (Citizen E-Tag & CNIC Tracker): 50400 - 50409
SET QUOTED_IDENTIFIER ON;
GO

-- B1.1: Issue a unique printable Complaint E-Tag + one-time 6-digit PIN for an incident.
-- Called right after Front Desk / Duty Officer files an incident.
-- Stores ONLY the SHA-256 hash of the PIN; returns plaintext etag_code + 6-digit PIN once.
CREATE OR ALTER PROCEDURE dbo.sp_issue_complaint_etag
  @incident_id INT,
  @issued_by   INT,
  @etag_code   VARCHAR(30) = NULL OUTPUT,
  @pin         VARCHAR(6)  = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @etag_code = NULL;
  SET @pin = NULL;

  BEGIN TRY
    DECLARE @station_id INT, @station_name VARCHAR(100), @reported_at DATETIME2(0), @reported_by INT;
    SELECT @station_id = i.station_id,
           @station_name = ps.station_name,
           @reported_at = i.reported_at,
           @reported_by = i.reported_by
    FROM dbo.incidents i
    JOIN dbo.police_stations ps ON ps.station_id = i.station_id
    WHERE i.incident_id = @incident_id;

    IF @station_id IS NULL
      THROW 50401, 'Incident does not exist; cannot issue Complaint E-Tag.', 1;

    -- Must be an Active officer with complaint intake / review / register permission in this station
    IF dbo.fn_officer_can_in_station(@issued_by, 'incident.report', @station_id) = 0
       AND dbo.fn_officer_can_in_station(@issued_by, 'incident.review', @station_id) = 0
       AND dbo.fn_officer_can_in_station(@issued_by, 'register.daily', @station_id) = 0
      THROW 50402, 'Permission denied: only an authorized Front Desk Officer, Duty Officer, Muharrir, or SHO at the station can issue a Complaint E-Tag.', 1;

    IF EXISTS (SELECT 1 FROM dbo.complaint_etags WHERE incident_id = @incident_id)
      THROW 50403, 'A Complaint E-Tag has already been issued for this incident.', 1;

    DECLARE @stn_code VARCHAR(10) = CASE @station_id
      WHEN 1  THEN 'GLB'
      WHEN 2  THEN 'MDT'
      WHEN 3  THEN 'ANR'
      WHEN 4  THEN 'DHA'
      WHEN 5  THEN 'JHT'
      WHEN 6  THEN 'IQB'
      WHEN 7  THEN 'SHL'
      WHEN 8  THEN 'CNT'
      WHEN 9  THEN 'RVR'
      WHEN 10 THEN 'TWP'
      ELSE UPPER(LEFT(REPLACE(ISNULL(@station_name, 'STN'), ' ', ''), 3))
    END;

    SET @etag_code = CONCAT(
      'LHR-', @stn_code, '-', YEAR(@reported_at), '-',
      RIGHT('000000' + CAST(@incident_id AS VARCHAR(10)), 6)
    );

    -- Cryptographically random 6-digit PIN (100000..999999)
    DECLARE @rand_num INT = ABS(CAST(CAST(CRYPT_GEN_RANDOM(4) AS INT) AS BIGINT)) % 900000;
    SET @pin = RIGHT('000000' + CAST(100000 + @rand_num AS VARCHAR(10)), 6);

    DECLARE @pin_hash VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @pin), 2);
    DECLARE @now DATETIME2(0) = CAST(SYSDATETIME() AS DATETIME2(0));
    DECLARE @etag_id INT;

    BEGIN TRANSACTION;
      INSERT INTO dbo.complaint_etags (incident_id, etag_code, pin_hash, issued_at, issued_by)
      VALUES (@incident_id, @etag_code, @pin_hash, @now, @issued_by);
      SET @etag_id = SCOPE_IDENTITY();

      DECLARE @uid INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @issued_by);
      EXEC dbo.sp_write_audit @uid, 'ISSUE_ETAG', 'complaint_etags', @etag_id;
    COMMIT TRANSACTION;

    -- Return the printable E-Tag receipt and one-time PIN
    SELECT @etag_id AS etag_id,
           @incident_id AS incident_id,
           @etag_code AS etag_code,
           @pin AS pin,
           @now AS issued_at;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

-- B1.2: Read-only citizen complaint tracker lookup.
-- Verifies E-Tag + either (a) 6-digit receipt PIN (SHA-256 match) OR (b) complainant CNIC last 4 digits (or full 13-digit CNIC).
-- Returns 0 rows on ANY mismatch (invalid E-Tag or wrong CNIC/PIN) so callers return generic HTTP 404 without leaking existence.
CREATE OR ALTER PROCEDURE dbo.sp_track_citizen_etag
  @etag_code        VARCHAR(30),
  @cnic_last4_or_pin VARCHAR(30)
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @clean_etag VARCHAR(30) = UPPER(LTRIM(RTRIM(ISNULL(@etag_code, ''))));
  DECLARE @clean_cred VARCHAR(30) = LTRIM(RTRIM(ISNULL(@cnic_last4_or_pin, '')));
  DECLARE @cred_digits VARCHAR(30) = REPLACE(REPLACE(@clean_cred, '-', ''), ' ', '');

  IF LEN(@clean_etag) = 0 OR LEN(@clean_cred) = 0
  BEGIN
    SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no,
                 case_status, assigned_io_name, assigned_io_rank, next_court_hearing_date
    FROM dbo.v_citizen_case_tracker;
    RETURN;
  END;

  DECLARE @cred_hash VARCHAR(255) = CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', @clean_cred), 2);
  DECLARE @is_4digits BIT = CASE WHEN LEN(@cred_digits) = 4 AND @cred_digits NOT LIKE '%[^0-9]%' THEN 1 ELSE 0 END;
  DECLARE @is_13digits BIT = CASE WHEN LEN(@cred_digits) = 13 AND @cred_digits NOT LIKE '%[^0-9]%' THEN 1 ELSE 0 END;

  DECLARE @matched BIT = 0;

  IF EXISTS (
    SELECT 1
    FROM dbo.complaint_etags ce
    JOIN dbo.incidents i ON i.incident_id = ce.incident_id
    LEFT JOIN dbo.persons p ON p.person_id = i.complainant_id
    WHERE ce.etag_code = @clean_etag
      AND (
        -- 1. One-time 6-digit receipt PIN hash match
        ce.pin_hash = @cred_hash
        -- 2. Complainant CNIC last 4 digits match (dashes/spaces ignored)
        OR (
          @is_4digits = 1
          AND p.national_id IS NOT NULL
          AND RIGHT(REPLACE(REPLACE(p.national_id, '-', ''), ' ', ''), 4) = @cred_digits
        )
        -- 3. Full 13-digit complainant CNIC match (dashes/spaces ignored)
        OR (
          @is_13digits = 1
          AND p.national_id IS NOT NULL
          AND REPLACE(REPLACE(p.national_id, '-', ''), ' ', '') = @cred_digits
        )
        -- 4. Also check Complainant listed in incident_participants if complainant_id was NULL
        OR (
          (@is_4digits = 1 OR @is_13digits = 1)
          AND EXISTS (
            SELECT 1
            FROM dbo.incident_participants ip
            JOIN dbo.persons p2 ON p2.person_id = ip.person_id
            WHERE ip.incident_id = i.incident_id
              AND ip.role_in_incident = 'Complainant'
              AND p2.national_id IS NOT NULL
              AND (
                (@is_4digits = 1 AND RIGHT(REPLACE(REPLACE(p2.national_id, '-', ''), ' ', ''), 4) = @cred_digits)
                OR (@is_13digits = 1 AND REPLACE(REPLACE(p2.national_id, '-', ''), ' ', '') = @cred_digits)
              )
          )
        )
      )
  )
  BEGIN
    SET @matched = 1;
  END;

  IF @matched = 1
  BEGIN
    SELECT etag_code,
           station_name,
           filing_date,
           incident_status,
           fir_no,
           case_status,
           assigned_io_name,
           assigned_io_rank,
           next_court_hearing_date
    FROM dbo.v_citizen_case_tracker
    WHERE etag_code = @clean_etag;
  END
  ELSE
  BEGIN
    SELECT TOP 0 etag_code, station_name, filing_date, incident_status, fir_no,
                 case_status, assigned_io_name, assigned_io_rank, next_court_hearing_date
    FROM dbo.v_citizen_case_tracker;
  END;
END;
GO
