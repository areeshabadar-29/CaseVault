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

-- Task B5: Seed additional key Pakistani PPC sections (397 & 489-F) and map EVERY legal section
-- to weighted English & Roman-Urdu crime phrases for deterministic offline AI section assistance.
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '397')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES ('PPC', '397', 'Robbery or dacoity with deadly weapon / attempt to cause death or grievous hurt', 1, 0);
IF NOT EXISTS (SELECT 1 FROM dbo.legal_sections WHERE law = 'PPC' AND section_no = '489-F')
  INSERT INTO dbo.legal_sections (law, section_no, offence_title, is_cognizable, is_bailable)
  VALUES ('PPC', '489-F', 'Dishonestly issuing a cheque (cheque dishonour)', 1, 0);
GO

DECLARE @kw TABLE (law VARCHAR(20), section_no VARCHAR(20), term VARCHAR(80), lang VARCHAR(20), wt DECIMAL(4,2));
INSERT INTO @kw (law, section_no, term, lang, wt) VALUES
  -- PPC 302: Murder (Qatl-e-amd)
  ('PPC', '302', 'murder',              'English',    4.50),
  ('PPC', '302', 'qatal',               'Roman-Urdu', 4.50),
  ('PPC', '302', 'qatl',                'Roman-Urdu', 4.50),
  ('PPC', '302', 'killed',              'English',    3.80),
  ('PPC', '302', 'shot dead',           'English',    4.80),
  ('PPC', '302', 'homicide',            'English',    4.50),
  ('PPC', '302', 'dead body',           'English',    3.50),
  ('PPC', '302', 'laash',               'Roman-Urdu', 3.80),
  ('PPC', '302', 'fatal gunshot',       'English',    4.20),
  ('PPC', '302', 'maut ke ghat',        'Roman-Urdu', 4.00),

  -- PPC 324: Attempt to commit qatl-e-amd
  ('PPC', '324', 'attempt to murder',   'English',    4.80),
  ('PPC', '324', 'qatilana hamla',      'Roman-Urdu', 4.80),
  ('PPC', '324', 'opened fire',         'English',    4.00),
  ('PPC', '324', 'firing',              'Both',       3.20),
  ('PPC', '324', 'goli mari',           'Roman-Urdu', 4.20),
  ('PPC', '324', 'gunshot injury',      'English',    4.00),
  ('PPC', '324', 'stabbed',             'English',    3.60),
  ('PPC', '324', 'chaku',               'Roman-Urdu', 3.40),
  ('PPC', '324', 'tried to kill',       'English',    4.40),

  -- PPC 379: Theft
  ('PPC', '379', 'theft',               'English',    3.80),
  ('PPC', '379', 'chori',               'Roman-Urdu', 3.80),
  ('PPC', '379', 'stolen',              'English',    3.20),
  ('PPC', '379', 'pickpocket',          'English',    4.00),
  ('PPC', '379', 'jaib katri',          'Roman-Urdu', 4.00),
  ('PPC', '379', 'bag stolen',          'English',    3.60),
  ('PPC', '379', 'mobile theft',        'English',    3.80),
  ('PPC', '379', 'steal',               'English',    2.80),

  -- PPC 381-A: Theft of a motor vehicle
  ('PPC', '381-A', 'motorbike',         'English',    3.60),
  ('PPC', '381-A', 'motorcycle',        'English',    3.80),
  ('PPC', '381-A', 'motor vehicle',     'English',    4.20),
  ('PPC', '381-A', 'car theft',         'English',    4.60),
  ('PPC', '381-A', 'bike stolen',       'English',    4.60),
  ('PPC', '381-A', 'gadi chori',        'Roman-Urdu', 4.60),
  ('PPC', '381-A', 'vehicle stolen',    'English',    4.50),
  ('PPC', '381-A', 'honda 125',         'Both',       3.50),
  ('PPC', '381-A', 'cd 70',             'Both',       3.50),
  ('PPC', '381-A', 'rickshaw',          'Both',       3.00),

  -- PPC 392: Robbery
  ('PPC', '392', 'robbery',             'English',    4.60),
  ('PPC', '392', 'snatched',            'English',    4.20),
  ('PPC', '392', 'snatching',           'English',    4.20),
  ('PPC', '392', 'dacoity',             'English',    4.00),
  ('PPC', '392', 'daketi',              'Roman-Urdu', 4.20),
  ('PPC', '392', 'looted',              'English',    3.80),
  ('PPC', '392', 'loot',                'Both',       3.50),
  ('PPC', '392', 'gunpoint',            'English',    4.00),
  ('PPC', '392', 'pistol',              'Both',       3.40),
  ('PPC', '392', 'asla ke zor',         'Roman-Urdu', 4.40),
  ('PPC', '392', 'street crime',        'English',    3.20),
  ('PPC', '392', 'bandook',             'Roman-Urdu', 3.40),

  -- PPC 397: Robbery or dacoity with deadly weapon / gunpoint
  ('PPC', '397', 'gunpoint',            'English',    4.60),
  ('PPC', '397', 'pistol',              'Both',       3.80),
  ('PPC', '397', 'deadly weapon',       'English',    4.80),
  ('PPC', '397', 'armed robbery',       'English',    4.80),
  ('PPC', '397', 'dacoity',             'English',    4.20),
  ('PPC', '397', 'daketi',              'Roman-Urdu', 4.20),
  ('PPC', '397', 'asla',                'Roman-Urdu', 3.60),
  ('PPC', '397', 'kalashnikov',         'Both',       4.20),
  ('PPC', '397', 'snatched',            'English',    2.80),

  -- PPC 420: Cheating and fraud
  ('PPC', '420', 'fraud',               'English',    4.60),
  ('PPC', '420', 'cheating',            'English',    4.60),
  ('PPC', '420', 'dhoka',               'Roman-Urdu', 4.50),
  ('PPC', '420', 'scam',                'English',    4.20),
  ('PPC', '420', 'jaalsazi',            'Roman-Urdu', 4.40),
  ('PPC', '420', 'forgery',             'English',    3.80),
  ('PPC', '420', 'fake',                'English',    2.60),
  ('PPC', '420', 'deceived',            'English',    3.50),
  ('PPC', '420', 'ponzi',               'English',    4.00),

  -- PPC 489-F: Cheque dishonour
  ('PPC', '489-F', 'cheque dishonour',  'English',    5.00),
  ('PPC', '489-F', 'dishonoured cheque','English',    5.00),
  ('PPC', '489-F', 'bounced cheque',    'English',    4.80),
  ('PPC', '489-F', 'cheque bounce',     'English',    4.80),
  ('PPC', '489-F', 'bogus cheque',      'English',    4.50),
  ('PPC', '489-F', 'cheque',            'Both',       3.80),
  ('PPC', '489-F', 'bank cheque',       'English',    4.20),

  -- PPC 457: Lurking house-trespass or house-breaking by night
  ('PPC', '457', 'burglary',            'English',    4.60),
  ('PPC', '457', 'house breaking',      'English',    4.80),
  ('PPC', '457', 'nakab zani',          'Roman-Urdu', 4.80),
  ('PPC', '457', 'broke locks',         'English',    4.20),
  ('PPC', '457', 'taala tora',          'Roman-Urdu', 4.40),
  ('PPC', '457', 'break-in',            'English',    4.20),
  ('PPC', '457', 'trespass',            'English',    3.50),
  ('PPC', '457', 'at night',            'English',    2.40),

  -- PPC 504: Intentional insult
  ('PPC', '504', 'insult',              'English',    4.40),
  ('PPC', '504', 'gali galoch',         'Roman-Urdu', 4.60),
  ('PPC', '504', 'verbal abuse',        'English',    4.40),
  ('PPC', '504', 'abuse',               'English',    3.20),
  ('PPC', '504', 'provocation',         'English',    3.80),
  ('PPC', '504', 'badtameezi',          'Roman-Urdu', 4.00),

  -- PPC 365: Kidnapping / Abduction
  ('PPC', '365', 'kidnapping',          'English',    4.80),
  ('PPC', '365', 'abduction',           'English',    4.80),
  ('PPC', '365', 'aghwa',               'Roman-Urdu', 4.80),
  ('PPC', '365', 'abducted',            'English',    4.60),
  ('PPC', '365', 'kidnapped',           'English',    4.60),
  ('PPC', '365', 'ransom',              'English',    4.20),
  ('PPC', '365', 'tawan',               'Roman-Urdu', 4.20),
  ('PPC', '365', 'forcibly taken',      'English',    4.00),
  ('PPC', '365', 'missing child',       'English',    3.60),

  -- PPC 376: Sexual offence / Rape
  ('PPC', '376', 'rape',                'English',    5.00),
  ('PPC', '376', 'sexual assault',      'English',    4.80),
  ('PPC', '376', 'sexual offence',      'English',    4.60),
  ('PPC', '376', 'ziadti',              'Roman-Urdu', 4.80),
  ('PPC', '376', 'molestation',         'English',    4.20),

  -- ATA-7: Terrorism
  ('Other', 'ATA-7', 'terrorism',       'English',    5.00),
  ('Other', 'ATA-7', 'dehshatgardi',    'Roman-Urdu', 5.00),
  ('Other', 'ATA-7', 'bomb',            'English',    4.80),
  ('Other', 'ATA-7', 'explosive',       'English',    4.80),
  ('Other', 'ATA-7', 'blast',           'English',    4.60),
  ('Other', 'ATA-7', 'dhamaka',         'Roman-Urdu', 4.60),
  ('Other', 'ATA-7', 'bhatta',          'Roman-Urdu', 4.20),
  ('Other', 'ATA-7', 'grenade',         'English',    4.60),
  ('Other', 'ATA-7', 'terrorist',       'English',    4.80),

  -- PPC 337-A: Shajjah / physical hurt during assault
  ('PPC', '337-A', 'shajjah',           'Roman-Urdu', 4.80),
  ('PPC', '337-A', 'assault',           'English',    4.00),
  ('PPC', '337-A', 'head injury',       'English',    4.50),
  ('PPC', '337-A', 'fracture',          'English',    4.20),
  ('PPC', '337-A', 'bleeding',          'English',    3.60),
  ('PPC', '337-A', 'zakhmi',            'Roman-Urdu', 4.20),
  ('PPC', '337-A', 'danda',             'Roman-Urdu', 3.80),
  ('PPC', '337-A', 'rod attack',        'English',    4.20),
  ('PPC', '337-A', 'mlc',               'Both',       3.60),

  -- PPC 380: Theft in dwelling house or shop
  ('PPC', '380', 'house theft',         'English',    4.60),
  ('PPC', '380', 'shop theft',          'English',    4.60),
  ('PPC', '380', 'ghar mein chori',     'Roman-Urdu', 4.80),
  ('PPC', '380', 'dukan mein chori',    'Roman-Urdu', 4.80),
  ('PPC', '380', 'jewellery stolen',    'English',    4.20),
  ('PPC', '380', 'gold stolen',         'English',    4.20),
  ('PPC', '380', 'cash counter',        'English',    3.80),
  ('PPC', '380', 'dwelling',            'English',    3.80),
  ('PPC', '380', 'shop',                'English',    2.20),

  -- PPC 506: Criminal intimidation
  ('PPC', '506', 'criminal intimidation','English',   4.80),
  ('PPC', '506', 'dhamki',              'Roman-Urdu', 4.60),
  ('PPC', '506', 'threat',              'English',    4.20),
  ('PPC', '506', 'threatened',          'English',    4.20),
  ('PPC', '506', 'blackmail',           'English',    4.00),
  ('PPC', '506', 'threatening',         'English',    4.00),

  -- PPC 323: Voluntarily causing simple hurt
  ('PPC', '323', 'simple hurt',         'English',    4.80),
  ('PPC', '323', 'slap',                'English',    4.20),
  ('PPC', '323', 'thappar',             'Roman-Urdu', 4.40),
  ('PPC', '323', 'jhagra',              'Roman-Urdu', 4.20),
  ('PPC', '323', 'scuffle',             'English',    4.00),
  ('PPC', '323', 'fist fight',          'English',    4.00),
  ('PPC', '323', 'maar peet',           'Roman-Urdu', 4.20);

INSERT INTO dbo.legal_section_keywords (section_id, keyword_term, language_tag, weight)
SELECT ls.section_id, k.term, k.lang, k.wt
FROM @kw k
JOIN dbo.legal_sections ls ON ls.law = k.law AND ls.section_no = k.section_no
WHERE NOT EXISTS (
  SELECT 1 FROM dbo.legal_section_keywords x
  WHERE x.section_id = ls.section_id AND x.keyword_term = k.term
);
GO
