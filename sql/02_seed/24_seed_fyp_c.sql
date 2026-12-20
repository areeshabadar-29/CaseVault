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