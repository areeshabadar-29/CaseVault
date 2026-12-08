-- 15_seed_final_reports.sql  (Phase 6)
-- Case 3 is Closed (Unsolved): its untraced report was checked and accepted by the magistrate.
-- Case 5 was closed on 30 Oct and reopened on 22 Nov: its old report is history (is_current = 0).
INSERT INTO final_reports (case_id, report_type, prepared_by, prepared_at, summary, checked_by, checked_at, magistrate_decision, decided_on, decision_note, is_current) VALUES
 (3, 'Untraced',     5, '2026-11-05T10:00:00', 'The offender could not be traced after full inquiry.',
     1, '2026-11-05T15:00:00', 'Accepted', '2026-11-06', 'Magistrate accepted the untraced report.', 1),
 (5, 'Cancellation', 5, '2026-10-29T10:00:00', 'On inquiry no offence was made out.',
     1, '2026-10-29T16:00:00', 'Accepted', '2026-10-30', 'Magistrate accepted the cancellation report.', 0);
GO
