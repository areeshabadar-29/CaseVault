# How to Run the Tests

Some tests open or close cases permanently (`test_s7_leave_evidence_c`, `test_s10_close_case_c`), so always run on a fresh rebuild in this order:

1. **Fresh rebuild from repo root:**
   ```powershell
   sqlcmd -S localhost -E -C -b -I -i build_all.sql
   ```
   *(If `report_app/server.js` connects to SQL Server Express on TCP 1433, also rebuild `.\SQLEXPRESS` with `sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql`. `-I` is required for filtered unique indexes.)*

2. **Phase tests (in order):**
   `test_phase1_ranks.sql`, `test_phase2_fir_b.sql`, `test_phase3_fir_review_b.sql`, `test_phase4_summons_b.sql`, `test_phase5_custody_b.sql`, `test_phase6_final_reports_b.sql`, `test_phase8_court_b.sql`, `test_phase10_pakistan_b.sql`, `test_phase11_permissions_b.sql`.

3. **Core logic, view & report tests:**
   `test_report_b.sql`, `test_views_b.sql`, `test_triggers_b.sql`, `test_sp_assign_officer_b.sql`, `test_h5_a.sql`, `test_h6_b.sql`, `test_holder_guard_c.sql`, `test_link_cases_b.sql`, `test_people_c.sql`, `test_report_c.sql`, `test_review_duplicate_b.sql`, `test_s1_duplicate_no_case_b.sql`, `test_s2_duplicate_open_case_b.sql`, `test_s3_duplicate_closed_case_b.sql`, `test_s5_no_investigation_b.sql`, `test_s6_related_cases_b.sql`, `test_s7_leave_evidence_c.sql`, `test_s9_custody_c.sql`, `test_security_a.sql`, `test_station_correction_b.sql`.

4. **Last (destructive / case-closing tests):**
   `test_change_status_b.sql`, then `test_s10_close_case_c.sql`.

5. **API Role & Permission Matrix Verification (Node.js):**
   ```powershell
   cd report_app
   node server.js      # in terminal 1
   node check_roles.js # in terminal 2 (verifies all 15 demo accounts: 200 allowed vs 403 forbidden)
   ```

6. **React Client Production Build:**
   ```powershell
   cd report_app/client
   npm run build
   ```
