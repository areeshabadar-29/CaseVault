-- 22_seed_fyp_c.sql  (Member C seeds. C1 now; C2 appends warrants below)
IF NOT EXISTS (SELECT 1 FROM dbo.pfsa_lab_requests)
BEGIN
  INSERT INTO dbo.pfsa_lab_requests
    (evidence_id, case_id, lab_division, parcel_seal_no, dispatched_by, dispatched_at, status,
     pfsa_report_no, result_summary, report_received_at, recorded_by)
  SELECT e.evidence_id, e.case_id, v.lab_division, v.seal, e.collected_by,
         DATEADD(DAY, v.d_dispatch, e.collected_at), v.status, v.report_no, v.summary,
         CASE WHEN v.status = 'Report Received' THEN DATEADD(DAY, v.d_report, e.collected_at) END,
         CASE WHEN v.status = 'Report Received' THEN e.collected_by END
  FROM (VALUES
    (1,  'Digital Forensics',      'LHR-PFSA-2026-0001', 1, 'Under Analysis',  NULL, NULL, NULL),
    (2,  'Firearms & Toolmarks',   'LHR-PFSA-2026-0002', 1, 'Dispatched',      NULL, NULL, NULL),
    (3,  'DNA',                    'LHR-PFSA-2026-0003', 2, 'Received at PFSA',NULL, NULL, NULL),
    (4,  'Digital Forensics',      'LHR-PFSA-2026-0004', 1, 'Report Received', 'PFSA-DF-2026-0415',
         'Video authenticated, no editing detected. Three persons visible in frames 112 to 340.', 9),
    (5,  'Latent Fingerprints',    'LHR-PFSA-2026-0005', 1, 'Report Received', 'PFSA-LF-2026-0388',
         'Two usable fingerprint marks developed. One mark matches a suspect on record.', 7),
    (7,  'Digital Forensics',      'LHR-PFSA-2026-0006', 2, 'Received at PFSA',NULL, NULL, NULL),
    (10, 'Firearms & Toolmarks',   'LHR-PFSA-2026-0007', 2, 'Under Analysis',  NULL, NULL, NULL),
    (12, 'Latent Fingerprints',    'LHR-PFSA-2026-0008', 1, 'Dispatched',      NULL, NULL, NULL)
  ) AS v (evidence_id, lab_division, seal, d_dispatch, status, report_no, summary, d_report)
  JOIN dbo.evidence e ON e.evidence_id = v.evidence_id;
END;
GO

GO
-- ===== C2: permissions =====
INSERT INTO dbo.permissions (code, description)
SELECT v.code, v.description
FROM (VALUES
  ('warrant.view',    'View arrest warrants and proclaimed offenders in my scope'),
  ('warrant.record',  'Record arrest warrants issued by a court'),
  ('po.record',       'Record proclaimed-offender declarations and status changes'),
  ('watchlist.check', 'Check a CNIC against the active proclaimed-offender watch-list')
) AS v(code, description)
WHERE NOT EXISTS (SELECT 1 FROM dbo.permissions p WHERE p.code = v.code);
GO
WITH matrix(desig_code, perm_code) AS (
  SELECT 'SHO','warrant.view' UNION ALL SELECT 'SHO','warrant.record' UNION ALL SELECT 'SHO','po.record' UNION ALL SELECT 'SHO','watchlist.check' UNION ALL
  SELECT 'IC_INV','warrant.view' UNION ALL SELECT 'IC_INV','warrant.record' UNION ALL SELECT 'IC_INV','po.record' UNION ALL SELECT 'IC_INV','watchlist.check' UNION ALL
  SELECT 'IO','warrant.view' UNION ALL SELECT 'IO','warrant.record' UNION ALL SELECT 'IO','po.record' UNION ALL SELECT 'IO','watchlist.check' UNION ALL
  SELECT 'SDPO','warrant.view' UNION ALL SELECT 'SDPO','watchlist.check' UNION ALL
  SELECT 'DSP_INV','warrant.view' UNION ALL SELECT 'DSP_INV','watchlist.check' UNION ALL
  SELECT 'SP_INV','warrant.view' UNION ALL SELECT 'SP_INV','watchlist.check' UNION ALL
  SELECT 'SP_OPS','warrant.view' UNION ALL SELECT 'SP_OPS','watchlist.check' UNION ALL
  SELECT 'DIG_OPS','warrant.view' UNION ALL SELECT 'DIG_OPS','watchlist.check' UNION ALL
  SELECT 'DIG_INV','warrant.view' UNION ALL SELECT 'DIG_INV','watchlist.check' UNION ALL
  SELECT 'CPO','warrant.view' UNION ALL SELECT 'CPO','watchlist.check' UNION ALL
  SELECT 'IGP','warrant.view' UNION ALL SELECT 'IGP','watchlist.check' UNION ALL
  SELECT 'BEAT','watchlist.check'
)
INSERT INTO dbo.designation_permissions (designation_id, permission_id)
SELECT d.designation_id, p.permission_id
FROM matrix m
JOIN dbo.designations d ON d.short_code = m.desig_code
JOIN dbo.permissions  p ON p.code = m.perm_code
WHERE NOT EXISTS (SELECT 1 FROM dbo.designation_permissions dp
                  WHERE dp.designation_id = d.designation_id AND dp.permission_id = p.permission_id);
GO
-- ===== C2: 6 warrants + 4 Active POs =====
IF NOT EXISTS (SELECT 1 FROM dbo.arrest_warrants)
BEGIN
  DECLARE @t DATE = CAST(SYSDATETIME() AS DATE);
  INSERT INTO dbo.arrest_warrants (case_id, participant_id, court_id, warrant_type, issued_on, status, recorded_by, executed_by, executed_at, note) VALUES
   (1,  3, 1, 'Non-Bailable', DATEADD(DAY, -40, @t), 'Active',   2, NULL, NULL, 'Suspect absconding after bail hearing notice'),
   (4, 10, 2, 'Non-Bailable', DATEADD(DAY, -35, @t), 'Active',   2, NULL, NULL, 'Released earlier; failed to appear'),
   (5, 12, 1, 'Non-Bailable', DATEADD(DAY, -30, @t), 'Active',   2, NULL, NULL, 'Charged suspect not traceable at known address'),
   (7, 15, 2, 'Non-Bailable', DATEADD(DAY, -25, @t), 'Active',   2, NULL, NULL, 'Second case against same suspect'),
   (2,  6, 1, 'Bailable',     DATEADD(DAY, -20, @t), 'Executed', 2, 2, DATEADD(DAY, -10, SYSDATETIME()), 'Arrested and bail bond furnished'),
   (6, 14, 2, 'Non-Bailable', DATEADD(DAY, -15, @t), 'Recalled', 2, NULL, NULL, 'Court recalled warrant after suspect appeared');
  INSERT INTO dbo.proclaimed_offenders (person_id, case_id, court_id, warrant_id, proclamation_date, section_88_note, recorded_by)
  SELECT cp.person_id, w.case_id, w.court_id, w.warrant_id, DATEADD(DAY, 7, w.issued_on),
         'Proclamation under CrPC s.87 published; attachment of property under s.88 pending.', 2
  FROM dbo.arrest_warrants w
  JOIN dbo.case_participants cp ON cp.participant_id = w.participant_id
  WHERE w.warrant_type = 'Non-Bailable' AND w.status = 'Active';
END;
GO