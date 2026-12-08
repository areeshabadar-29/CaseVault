# How to run the tests

Some tests open or close cases and do not roll back, which pollutes later tests. Always run on a fresh rebuild, in this order:

1. Phase tests: `test_phase1_ranks`, then `test_phase2_fir_b`, `test_phase3_fir_review_b`, `test_phase4_summons_b`, `test_phase5_custody_b`, `test_phase6_final_reports_b`, `test_phase8_court_b`.
2. `test_report_b`, `test_views_b`, `test_triggers_b`, `test_sp_assign_officer_b`.
3. All the remaining tests.
4. Last: `test_change_status_b`, then `test_s10_close_case_c`.

Rebuild: regenerate `../combined_test.sql` from `build_all.sql`, reload it in SSMS, execute, select `casevault`. The `Msg 4606` at the end of the build is a known harmless message.
