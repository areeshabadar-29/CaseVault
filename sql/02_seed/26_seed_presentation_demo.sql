-- 26_seed_presentation_demo.sql (Comprehensive Presentation & Evaluation Demo Seed)
-- Populates rich, realistic Punjab Police (Lahore) demo records across every feature so that
-- every dashboard, case tab, media viewer, SHA-256 verifier, s.164 confession, Challan pipeline,
-- Court calendar, JIT/Team, Beat report, Handover log, and Audit Log diff is live during evaluation.
-- Matching physical files in report_app/uploads/ are generated deterministically by:
--   node report_app/seed_demo_media.js
SET QUOTED_IDENTIFIER ON;
GO

-- =====================================================================
-- 1. MEDIA ATTACHMENTS (6 genuine PNG, PDF, and WAV files with exact SHA-256 hashes)
-- =====================================================================
IF NOT EXISTS (SELECT 1 FROM dbo.media_attachments WHERE stored_filename = 'demo_case1_cctv_still.png')
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, statement_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by, uploaded_at)
  VALUES
    (1, 1, NULL, 'Photo', 'Liberty_Market_CAM04_Still.png', 'demo_case1_cctv_still.png', 'image/png', 1326, NULL,
     '072cb929df542bbdccac6ee50d85e2d162227206f2ff14657c899387001b3793',
     'Enhanced CCTV still from Liberty Market Camera CH-04 showing suspect forcing shop shutter (21:14 PKT)', 2, '2026-11-02T14:20:00');

IF NOT EXISTS (SELECT 1 FROM dbo.media_attachments WHERE stored_filename = 'demo_case1_pfsa_forensic_report.pdf')
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, statement_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by, uploaded_at)
  VALUES
    (1, 1, NULL, 'Document', 'PFSA_DF_2026_0118_Report.pdf', 'demo_case1_pfsa_forensic_report.pdf', 'application/pdf', 2260, NULL,
     'c12c68dc9c46be078fb974420a12bf83de0be137a992907d95422dc85e9a25c5',
     'Official PFSA Digital Forensics Report (Ref PFSA-DF-2026-0118) authenticating Liberty Market CCTV DVR', 2, '2026-11-08T11:45:00');

IF NOT EXISTS (SELECT 1 FROM dbo.media_attachments WHERE stored_filename = 'demo_case1_witness_s161_audio.wav')
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, statement_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by, uploaded_at)
  VALUES
    (1, NULL, 1, 'Audio', 's161_Witness_AhmedRaza_Audio.wav', 'demo_case1_witness_s161_audio.wav', 'audio/wav', 48044, 3,
     'b7621156a9fdae04b319124770c83c757e85d0ef1a2d4aa8a9def33290213941',
     'Recorded CrPC s.161 voice statement of eyewitness Muhammad Ahmed Raza at Gulberg Police Station', 2, '2026-11-02T16:10:00');

IF NOT EXISTS (SELECT 1 FROM dbo.media_attachments WHERE stored_filename = 'demo_case2_scene_photo.png')
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, statement_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by, uploaded_at)
  VALUES
    (2, 3, NULL, 'Photo', 'MM_Alam_Road_Exhibit_EV003.png', 'demo_case2_scene_photo.png', 'image/png', 1285, NULL,
     '74f8f186dcc3fef57835c96722a3dbd3521ee166ea3ccddbd3b92390f1f3339f',
     'Crime scene physical exhibit tag photograph (Evidence #3 — Victim torn jacket sealed at MM Alam Road)', 2, '2026-11-05T13:30:00');

IF NOT EXISTS (SELECT 1 FROM dbo.media_attachments WHERE stored_filename = 'demo_case2_bystander_audio.wav')
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, statement_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by, uploaded_at)
  VALUES
    (2, NULL, 4, 'Audio', 's161_Victim_HamzaTariq_Voice.wav', 'demo_case2_bystander_audio.wav', 'audio/wav', 48044, 3,
     'f0ec986d8cea011f84ef3869aa4562ac84fce69807d1a4211eb8f4a078c7dccd',
     'Recorded CrPC s.161 victim audio testimony describing armed motorcycle snatchers near MM Alam Road', 2, '2026-11-05T11:00:00');

IF NOT EXISTS (SELECT 1 FROM dbo.media_attachments WHERE stored_filename = 'demo_case4_pfsa_digital_report.pdf')
  INSERT INTO dbo.media_attachments
    (case_id, evidence_id, statement_id, media_type, original_filename, stored_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by, uploaded_at)
  VALUES
    (4, 7, NULL, 'Document', 'PFSA_AV_2026_0244_ModelTown.pdf', 'demo_case4_pfsa_digital_report.pdf', 'application/pdf', 2122, NULL,
     '52c2afe3ce21233f2f6874054e6b04143e383687ec4667659a7f122f79f231a4',
     'Official PFSA Audio-Visual Lab Report (Ref PFSA-AV-2026-0244) for Model Town shop CCTV exhibit', 6, '2026-11-12T15:15:00');
GO

-- =====================================================================
-- 2. INITIAL SHA-256 INTEGRITY VERIFICATION LOGS (4 Verified baseline checks)
-- =====================================================================
INSERT INTO dbo.attachment_integrity_logs (attachment_id, checked_by, checked_at, expected_sha256, actual_sha256, status)
SELECT ma.attachment_id,
       CASE WHEN ma.case_id = 4 THEN 6 ELSE 3 END,
       DATEADD(HOUR, 2, ma.uploaded_at),
       ma.sha256_hash,
       ma.sha256_hash,
       'Verified'
FROM dbo.media_attachments ma
WHERE ma.stored_filename IN (
  'demo_case1_cctv_still.png',
  'demo_case1_pfsa_forensic_report.pdf',
  'demo_case1_witness_s161_audio.wav',
  'demo_case2_scene_photo.png'
)
  AND NOT EXISTS (
    SELECT 1 FROM dbo.attachment_integrity_logs il WHERE il.attachment_id = ma.attachment_id
  );
GO

-- =====================================================================
-- 3. CrPC s.164 MAGISTRATE CONFESSIONS (2 realistic s.164 statements on Case 2 & Case 4)
-- =====================================================================
IF NOT EXISTS (SELECT 1 FROM dbo.statements WHERE participant_id = 6 AND statement_type = 'Confession-164')
  INSERT INTO dbo.statements
    (participant_id, recorded_by, statement_text, recorded_at, section_ref, summary, statement_type, court_id, magistrate_name)
  VALUES
    (6, 2,
     'Voluntary judicial confession recorded before Area Magistrate under CrPC s.164 after mandatory cooling-off period and removal of police custody. Accused admitted snatching mobile phone and wallet on MM Alam Road with accomplice on unregistered black 125cc motorcycle.',
     '2026-11-21T11:30:00', 'CrPC s.164',
     'Judicial confession under CrPC s.164 recorded before Judicial Magistrate Lahore',
     'Confession-164', 1, 'Judicial Magistrate Tariq Mehmood');

IF NOT EXISTS (SELECT 1 FROM dbo.statements WHERE participant_id = 10 AND statement_type = 'Confession-164')
  INSERT INTO dbo.statements
    (participant_id, recorded_by, statement_text, recorded_at, section_ref, summary, statement_type, court_id, magistrate_name)
  VALUES
    (10, 6,
     'Statement recorded before Judicial Magistrate under CrPC s.164 acknowledging altercation outside Model Town Link Road plaza and identifying the recovered mobile device.',
     '2026-11-23T12:15:00', 'CrPC s.164',
     'CrPC s.164 Magistrate statement recorded for Model Town assault case',
     'Confession-164', 1, 'Judicial Magistrate Amna Bibi');
GO

-- =====================================================================
-- 4. COURT HEARINGS (Populate Case 2, Case 4, and Case 14 Court Calendars)
-- =====================================================================
IF NOT EXISTS (SELECT 1 FROM dbo.court_hearings WHERE case_id = 2 AND purpose = 'Remand')
  INSERT INTO dbo.court_hearings (case_id, court_id, hearing_date, purpose, status, outcome_note, scheduled_by, created_at)
  VALUES (2, 1, '2026-12-28', 'Remand', 'Scheduled', NULL, 2, '2026-12-18T10:00:00');

IF NOT EXISTS (SELECT 1 FROM dbo.court_hearings WHERE case_id = 2 AND purpose = 'Bail')
  INSERT INTO dbo.court_hearings (case_id, court_id, hearing_date, purpose, status, outcome_note, scheduled_by, created_at)
  VALUES (2, 2, '2026-12-30', 'Bail', 'Scheduled', NULL, 2, '2026-12-19T14:00:00');

IF NOT EXISTS (SELECT 1 FROM dbo.court_hearings WHERE case_id = 4 AND purpose = 'Trial')
  INSERT INTO dbo.court_hearings (case_id, court_id, hearing_date, purpose, status, outcome_note, scheduled_by, created_at)
  VALUES (4, 1, '2026-12-29', 'Trial', 'Scheduled', NULL, 6, '2026-12-19T15:30:00');

IF NOT EXISTS (SELECT 1 FROM dbo.court_hearings WHERE case_id = 14 AND purpose = 'Final Report')
  INSERT INTO dbo.court_hearings (case_id, court_id, hearing_date, purpose, status, outcome_note, scheduled_by, created_at)
  VALUES (14, 1, '2026-12-12', 'Final Report', 'Held', 'Complete Challan under CrPC s.173 accepted; copies supplied to accused under s.241-A.', 7, '2026-12-05T09:00:00');
GO

-- =====================================================================
-- 5. SPECIALIZED TEAM / JIT ON CASE 2 (High Priority Robbery — Gulberg)
--    Uses Inspector Kashif Nawaz (18) so officer 26 remains free for Phase 10 automated test.
-- =====================================================================
IF NOT EXISTS (SELECT 1 FROM dbo.case_teams WHERE case_id = 2 AND officer_id = 18)
  INSERT INTO dbo.case_teams (case_id, officer_id, team_role, team_type, sho_approved_by, sp_approved_by, formed_at, is_current, note)
  VALUES (2, 18, 'Senior Co-Investigator', 'Specialized Team', 1, 5, '2026-11-06T10:30:00', 1,
          'Joint Cantt Division anti-snatching team constituted for MM Alam Road / Liberty corridor robberies.');
GO

-- =====================================================================
-- 6. CHALLAN APPROVAL PIPELINE (Live Pending Items for IC_INV, DSP_INV, SP_INV + Accepted Challan)
--    Uses Cases 19, 22, 7, 14 (none collide with Cases 1, 2, 6 used by automated SQL tests).
-- =====================================================================
-- Stage A: Case 19 (Gulberg) — Prepared by IO (3), awaiting In-Charge Investigation (64) to Forward
IF NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = 19)
  INSERT INTO dbo.final_reports
    (case_id, report_type, summary, prepared_by, prepared_at, magistrate_decision, is_current)
  VALUES
    (19, 'Challan',
     'Complete Challan prepared under CrPC s.173 with witness s.161 statements, recovered stolen property memo, and site map. Ready for In-Charge Investigation forwarding.',
     3, '2026-12-14T11:00:00', 'Pending', 1);

-- Stage B: Case 22 (Gulberg) — Forwarded by IC_INV (64), awaiting DSP Investigation Cantt (67) Review
IF NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = 22)
  INSERT INTO dbo.final_reports
    (case_id, report_type, summary, prepared_by, prepared_at, forwarded_by, forwarded_at, magistrate_decision, is_current)
  VALUES
    (22, 'Challan',
     'Challan compiled under CrPC s.173 with CDR analysis and eyewitness identification memo. Forwarded by In-Charge Investigation Gulberg for DSP Investigation circle review.',
     3, '2026-12-10T10:00:00', 64, '2026-12-12T14:30:00', 'Pending', 1);

-- Stage C: Case 7 (Gulberg, Div 1) — Reviewed by DSP_INV (67), awaiting SP Investigation (5) Approval
IF NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = 7)
  INSERT INTO dbo.final_reports
    (case_id, report_type, summary, prepared_by, prepared_at, forwarded_by, forwarded_at, checked_by, checked_at, magistrate_decision, is_current)
  VALUES
    (7, 'Challan',
     'Challan vetted by In-Charge Investigation Gulberg and DSP Investigation Cantt Circle. Pending SP Investigation (Cantt Division) final approval prior to Magistrate submission.',
     4, '2026-12-08T09:30:00', 64, '2026-12-09T15:00:00', 67, '2026-12-11T16:00:00', 'Pending', 1);

-- Stage D: Case 14 (Model Town) — Fully Approved & Magistrate Accepted Complete Challan (ready for Print Challan QR demo)
IF NOT EXISTS (SELECT 1 FROM dbo.final_reports WHERE case_id = 14)
  INSERT INTO dbo.final_reports
    (case_id, report_type, summary, prepared_by, prepared_at, forwarded_by, forwarded_at, checked_by, checked_at, approved_by, approved_at, magistrate_decision, decided_on, decision_note, court_id, is_current)
  VALUES
    (14, 'Challan',
     'Complete prosecution Challan submitted under CrPC s.173 with PFSA verification, witness s.161 statements, and recovery memos. Accepted by Area Magistrate for trial.',
     7, '2026-11-28T10:00:00', 69, '2026-11-30T11:30:00', 63, '2026-12-02T14:00:00', 62, '2026-12-04T16:15:00',
     'Accepted', '2026-12-12', 'Challan accepted by Judicial Magistrate Lahore; trial proceedings initiated.', 1, 1);
GO

-- =====================================================================
-- 7. RICH AUDIT LOGS WITH POST_CODE + OLD/NEW JSON DIFFS (Rule 7 & Rule 8 Demo)
-- =====================================================================
IF NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = 'UPDATE_DETAIL' AND post_code IS NOT NULL)
BEGIN
  DECLARE @u_fdo  INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'fdo.gulberg');
  DECLARE @u_sho  INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'tariq.mahmood');
  DECLARE @u_ic   INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'ic.inv.gulberg');
  DECLARE @u_io   INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'ayesha.khan');
  DECLARE @u_ev   INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'bilal.ahmed');
  DECLARE @u_cdo  INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'custody.gulberg');
  DECLARE @u_dsp  INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'dsp.inv.modeltown');
  DECLARE @u_sp   INT = (SELECT user_id FROM dbo.user_accounts WHERE username = 'imran.sheikh');

  INSERT INTO dbo.audit_logs (user_id, action, table_name, record_id, post_code, old_value, new_value, logged_at) VALUES
  (@u_fdo, 'INSERT_DETAIL', 'incidents', 1, 'FDO',
   NULL,
   '{"incident_id":1,"station_id":1,"category_id":1,"status":"Reported","etag_code":"LHR-GLB-2026-000001"}',
   '2026-11-01T21:45:00'),
  (@u_sho, 'INSERT_DETAIL', 'firs', 1, 'SHO',
   NULL,
   '{"fir_id":1,"fir_no":1,"fir_year":2026,"station_id":1,"sections":"PPC 379","cognizable":true}',
   '2026-11-01T22:15:00'),
  (@u_ic, 'UPDATE_DETAIL', 'cases', 1, 'IC_INV',
   '{"case_id":1,"status_id":9,"status_name":"FIR Registered","primary_officer":null}',
   '{"case_id":1,"status_id":10,"status_name":"Investigation Assigned","primary_officer":"SI Ayesha Khan"}',
   '2026-11-02T09:10:00'),
  (@u_io, 'INSERT_DETAIL', 'statements', 1, 'IO',
   NULL,
   '{"statement_id":1,"case_id":1,"statement_type":"Witness-161","section_ref":"CrPC s.161","sha256_audio":"b7621156..."}',
   '2026-11-02T16:10:00'),
  (@u_ev, 'UPDATE_DETAIL', 'evidence', 1, 'EVIDENCE',
   '{"evidence_id":1,"case_id":1,"disposition_status":"In Custody","current_holder_id":2}',
   '{"evidence_id":1,"case_id":1,"disposition_status":"In Lab","current_holder_id":3,"pfsa_seal":"LHR-PFSA-2026-1001"}',
   '2026-11-03T11:20:00'),
  (@u_cdo, 'INSERT_DETAIL', 'custody_records', 3, 'CDO',
   NULL,
   '{"custody_id":3,"participant_id":6,"station_id":1,"status":"In Custody","magistrate_deadline_hours":24}',
   '2026-11-20T18:05:00'),
  (@u_dsp, 'UPDATE_DETAIL', 'final_reports', 24, 'DSP_INV',
   '{"report_id":24,"case_id":14,"checked_by":null,"magistrate_decision":"Pending"}',
   '{"report_id":24,"case_id":14,"checked_by":63,"checked_post":"DSP_INV","magistrate_decision":"Pending"}',
   '2026-12-02T14:00:00'),
  (@u_sp, 'UPDATE_DETAIL', 'cases', 2, 'SP_INV',
   '{"case_id":2,"priority":"Normal","team_constituted":false}',
   '{"case_id":2,"priority":"High","team_constituted":true,"team_type":"Specialized Team"}',
   '2026-11-06T10:30:00');
END;
GO

-- =====================================================================
-- 8. EXTRA BEAT PATROL REPORTS & SHIFT HANDOVER NOTES (Front-Line Live Demo)
-- =====================================================================
IF NOT EXISTS (SELECT 1 FROM dbo.beat_reports WHERE officer_id = 55 AND patrol_summary LIKE '%Liberty Roundabout%')
  INSERT INTO dbo.beat_reports (area_id, station_id, officer_id, report_date, patrol_summary, risk_level)
  VALUES (1, 1, 55, '2026-12-22', 'Late-evening Dolphin/Beat patrol around Liberty Roundabout & Main Boulevard Gulberg; checked 4 suspicious unregistered motorcycles against PO watch-list.', 'High');

IF NOT EXISTS (SELECT 1 FROM dbo.beat_reports WHERE officer_id = 71 AND patrol_summary LIKE '%Kalma Chowk%')
  INSERT INTO dbo.beat_reports (area_id, station_id, officer_id, report_date, patrol_summary, risk_level)
  VALUES (2, 1, 71, '2026-12-22', 'Peak-hour patrol near Kalma Chowk underpass & Barkat Market commercial belt; all shops closing on schedule, zero street snatching reported.', 'Medium');

IF NOT EXISTS (SELECT 1 FROM dbo.duty_handover_notes WHERE officer_id = 53 AND note LIKE '%24-hour Magistrate production%')
  INSERT INTO dbo.duty_handover_notes (station_id, shift_name, officer_id, note)
  VALUES (1, 'Evening Shift (16:00-00:00)', 53, 'Handing over to Night Duty Officer: 1 accused in lock-up (Case 2, 24-hour Magistrate production scheduled 09:00); Liberty Market beat alerted for evening patrol.');
GO
