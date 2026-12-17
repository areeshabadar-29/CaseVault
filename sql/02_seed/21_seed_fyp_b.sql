-- 21_seed_fyp_b.sql (FYP Member B — Seed Data)
-- Task B1: Idempotent E-Tag seed for all existing Lahore incidents.
-- Format: LHR-<STATION_3CHAR>-<YEAR>-<6-DIGIT-INCIDENT-ID> (e.g., LHR-GLB-2026-000001).
-- Seeded 6-digit PINs are deterministic for demo/test verification: 100000 + incident_id
-- (e.g. Incident 1 -> E-Tag LHR-GLB-2026-000001, PIN 100001, Complainant CNIC last 4: 0011).
-- Only the SHA-256 hex digest is stored in pin_hash; plaintext PINs are never persisted.
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO dbo.complaint_etags (incident_id, etag_code, pin_hash, issued_at, issued_by)
SELECT i.incident_id,
       CONCAT(
         'LHR-',
         CASE i.station_id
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
           ELSE UPPER(LEFT(REPLACE(ps.station_name, ' ', ''), 3))
         END,
         '-',
         YEAR(i.reported_at),
         '-',
         RIGHT('000000' + CAST(i.incident_id AS VARCHAR(10)), 6)
       ) AS etag_code,
       CONVERT(VARCHAR(255), HASHBYTES('SHA2_256', RIGHT('000000' + CAST(100000 + (i.incident_id % 899999) AS VARCHAR(10)), 6)), 2) AS pin_hash,
       i.reported_at AS issued_at,
       i.reported_by AS issued_by
FROM dbo.incidents i
JOIN dbo.police_stations ps ON ps.station_id = i.station_id
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.complaint_etags ce WHERE ce.incident_id = i.incident_id
);
GO

-- Task B2: Seed realistic Article 18-A Change of Investigation Board records
-- Covers all 3 Standing Board tiers (SP Investigation, DIG Investigation, IGP)
-- without altering active case_assignments on Cases 1..8 (preserves all Phase 1-12 tests).
IF NOT EXISTS (SELECT 1 FROM dbo.investigation_transfers)
BEGIN
  -- 1. Pending 1st Transfer (SP Investigation Standing Board) on Case 7 (Gulberg)
  DECLARE @c7_io INT = (
    SELECT TOP 1 officer_id FROM dbo.case_assignments
    WHERE case_id = 7 AND assignment_type = 'Primary' AND end_date IS NULL
    ORDER BY assignment_id DESC
  );
  IF @c7_io IS NOT NULL
  BEGIN
    INSERT INTO dbo.investigation_transfers (
      case_id, transfer_number, board_level, requested_by_party, reason,
      from_officer_id, to_officer_id, status, requested_by, requested_at
    )
    VALUES (
      7, 1, 'SP Investigation', 'Complainant',
      'Complainant alleges slow recovery of shop CCTV footage and requests impartial IO from Gulberg Investigation Wing under Art. 18-A.',
      @c7_io, CASE WHEN @c7_io = 2 THEN 64 ELSE 2 END, 'Pending', 18, DATEADD(DAY, -2, SYSDATETIME())
    );
  END;

  -- Pick two open non-Murder Lahore cases (case_id >= 10) for 2nd (DIG Inv) and 3rd (IGP) board queues
  DECLARE @dig_case INT = (
    SELECT TOP 1 c.case_id
    FROM dbo.cases c
    JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
    JOIN dbo.incidents i ON i.incident_id = ci.incident_id
    JOIN dbo.case_assignments ca ON ca.case_id = c.case_id AND ca.assignment_type = 'Primary' AND ca.end_date IS NULL
    WHERE c.case_id >= 10 AND c.status_id <> 5 AND i.category_id <> 7
    ORDER BY c.case_id
  );

  DECLARE @igp_case INT = (
    SELECT TOP 1 c.case_id
    FROM dbo.cases c
    JOIN dbo.case_incidents ci ON ci.case_id = c.case_id AND ci.link_type = 'Original'
    JOIN dbo.incidents i ON i.incident_id = ci.incident_id
    JOIN dbo.case_assignments ca ON ca.case_id = c.case_id AND ca.assignment_type = 'Primary' AND ca.end_date IS NULL
    WHERE c.case_id >= 10 AND c.status_id <> 5 AND i.category_id <> 7 AND c.case_id <> ISNULL(@dig_case, -1)
    ORDER BY c.case_id
  );

  -- 2. Historical Approved 1st Transfer + Pending 2nd Transfer (DIG Investigation Board)
  IF @dig_case IS NOT NULL
  BEGIN
    DECLARE @dig_io INT = (
      SELECT TOP 1 officer_id FROM dbo.case_assignments
      WHERE case_id = @dig_case AND assignment_type = 'Primary' AND end_date IS NULL
      ORDER BY assignment_id DESC
    );
    INSERT INTO dbo.investigation_transfers (
      case_id, transfer_number, board_level, requested_by_party, reason,
      from_officer_id, to_officer_id, status, requested_by, requested_at, decided_by, decided_at, decision_note
    )
    VALUES (
      @dig_case, 1, 'SP Investigation', 'Complainant',
      'First change of investigation requested due to territorial dispute over witness verification.',
      CASE WHEN @dig_io = 10 THEN 6 ELSE 10 END, @dig_io, 'Approved', 14,
      DATEADD(DAY, -10, SYSDATETIME()), 5, DATEADD(DAY, -8, SYSDATETIME()),
      'District Standing Board (SP Investigation) approved 1st transfer to senior circle IO.'
    );

    INSERT INTO dbo.investigation_transfers (
      case_id, transfer_number, board_level, requested_by_party, reason,
      from_officer_id, to_officer_id, status, requested_by, requested_at
    )
    VALUES (
      @dig_case, 2, 'DIG Investigation', 'Accused',
      'Accused family submitted written petition alleging bias during interrogation; seeking Regional/Capital Board (DIG Inv) transfer.',
      @dig_io, CASE WHEN @dig_io = 6 THEN 64 ELSE 6 END, 'Pending', 15, DATEADD(DAY, -1, SYSDATETIME())
    );
  END;

  -- 3. Historical 1st & 2nd Approved Transfers + Pending 3rd Transfer (IGP Provincial Board)
  IF @igp_case IS NOT NULL
  BEGIN
    DECLARE @igp_io INT = (
      SELECT TOP 1 officer_id FROM dbo.case_assignments
      WHERE case_id = @igp_case AND assignment_type = 'Primary' AND end_date IS NULL
      ORDER BY assignment_id DESC
    );
    INSERT INTO dbo.investigation_transfers (
      case_id, transfer_number, board_level, requested_by_party, reason,
      from_officer_id, to_officer_id, status, requested_by, requested_at, decided_by, decided_at, decision_note
    )
    VALUES
    (
      @igp_case, 1, 'SP Investigation', 'Complainant',
      'Initial Art. 18-A transfer granted by District Standing Board.',
      CASE WHEN @igp_io = 7 THEN 10 ELSE 7 END, CASE WHEN @igp_io = 26 THEN 6 ELSE 26 END, 'Approved', 15,
      DATEADD(DAY, -20, SYSDATETIME()), 5, DATEADD(DAY, -18, SYSDATETIME()),
      '1st transfer approved by SP Investigation.'
    ),
    (
      @igp_case, 2, 'DIG Investigation', 'Accused',
      'Second Art. 18-A transfer granted by Regional/Capital Board (DIG Investigation).',
      CASE WHEN @igp_io = 26 THEN 6 ELSE 26 END, @igp_io, 'Approved', 14,
      DATEADD(DAY, -12, SYSDATETIME()), 62, DATEADD(DAY, -10, SYSDATETIME()),
      '2nd transfer approved by DIG Investigation Lahore.'
    );

    INSERT INTO dbo.investigation_transfers (
      case_id, transfer_number, board_level, requested_by_party, reason,
      from_officer_id, to_officer_id, status, requested_by, requested_at
    )
    VALUES (
      @igp_case, 3, 'IGP', 'Complainant',
      'Final statutory 3rd Change of Investigation petition escalated to Provincial Standing Board (IGP Punjab) under Art. 18-A.',
      @igp_io, CASE WHEN @igp_io = 64 THEN 6 ELSE 64 END, 'Pending', 18, DATEADD(HOUR, -12, SYSDATETIME())
    );
  END;
END;
GO
