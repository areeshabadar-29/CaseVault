# How to Run the Tests

Some tests permanently mutate or close seeded cases (`test_s7_leave_evidence_c.sql`, `test_s10_close_case_c.sql`), so always run on a fresh rebuild in the order below:

1. **Fresh rebuild from repo root:**
   ```powershell
   sqlcmd -S localhost -E -C -b -I -i build_all.sql
   ```
   *(Pass `-I` for `QUOTED_IDENTIFIER ON`, required by filtered unique indexes. If running against SQL Server Express, replace `localhost` with `.\SQLEXPRESS`.)*

2. **Phase & Feature SQL Tests (all roll back cleanly; pass `-d casevault`):**
   - Foundation & Workflow Phases:
     `test_phase1_ranks.sql`, `test_phase2_fir_b.sql`, `test_phase3_fir_review_b.sql`, `test_phase4_summons_b.sql`, `test_phase5_custody_b.sql`, `test_phase6_final_reports_b.sql`, `test_phase8_court_b.sql`, `test_phase10_pakistan_b.sql`, `test_phase11_permissions_b.sql`
   - Dual-Wing Hierarchy & Member B FYP Suites:
     `test_phase12_fyp_hierarchy_b.sql`, `test_phase13_fyp_b.sql`
      - Member C FYP Suites:
     - `test_phase14_fyp_c.sql` — PFSA lab requests: custody check (50451), unique seal number, report completeness (50453) and finalized-report lock (50454)
     - `test_phase14_fyp_c2_c3.sql` — warrants and Proclaimed Offenders (50460 to 50465), delete blocks, watch-list, and the SHA-256 integrity log (Verified, Tampered, File Missing; immutable, 50470)completeness (50453) and finalized-report lock (50454)
     - `test_phase14_fyp_c2_c3.sql` — warrants and Proclaimed Offenders (50460 to 50465), delete blocks, watch-list, and the SHA-256 integrity log (Verified, Tampered, File Missing; immutable, 50470)
   - Requirement-Alignment Verification Suites (Phases 1–3):
     - `test_phase1_permissions.sql` — Operations vs. Investigation separation, `IC_INV` forwarding owner, `v_case_summary`, wing-match trigger (`50501`), and two-Beat-Officer `od.area_id` isolation
     - `test_phase2_security.sql` — Citizen E-Tag PIN-only & 5-failure lockout/unlock, lazy salted PIN hash upgrade, `user_accounts.password_algo`, bcrypt-only user/password procedures, `sp_write_audit` `SESSION_CONTEXT` fallback, and `cv_app`/`r_app` `DENY`/`GRANT` enforcement
     - `test_phase3_schema.sql` — `statements.statement_type` & CrPC s.164 magistrate/court guard (`50510`/`50511`), `system_settings` (`challan_days = 14`), `cases.challan_due_at` backfill & trigger, and `OVERDUE_CHALLAN` before/on/after due-date boundaries

   Example command:
   ```powershell
   sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase1_permissions.sql
   sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase2_security.sql
   sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase3_schema.sql
   sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase14_fyp_c.sql
   sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase14_fyp_c2_c3.sql
   ```

3. **Core Logic, View, Trigger & Report Tests:**
   `test_h5_a.sql`, `test_h6_b.sql`, `test_holder_guard_c.sql`, `test_indexes_a.sql`, `test_link_cases_b.sql`, `test_people_c.sql`, `test_report_b.sql`, `test_report_c.sql`, `test_review_duplicate_b.sql`, `test_s1_duplicate_no_case_b.sql`, `test_s2_duplicate_open_case_b.sql`, `test_s3_duplicate_closed_case_b.sql`, `test_s5_no_investigation_b.sql`, `test_s6_related_cases_b.sql`, `test_s7_leave_evidence_c.sql`, `test_s9_custody_c.sql`, `test_security_a.sql`, `test_sp_assign_officer_b.sql`, `test_station_correction_b.sql`, `test_triggers_b.sql`, `test_views_b.sql`.

   *(Note: legacy Member A script `test_s7_leave_a.sql` predates the seeded assignment of Officer 3 on Case 1 and throws `50107`; leave coverage is verified by `test_s7_leave_evidence_c.sql` and `test_sp_assign_officer_b.sql`.)*

4. **Last (destructive / case-closing tests — rebuild after running):**
   `test_change_status_b.sql`, then `test_s10_close_case_c.sql`, then run `build_all.sql` again to restore clean seed state.

5. **Live Express API & 20-Account RBAC Matrix Verification (Node.js under `cv_app`):**
   ```powershell
   cd report_app
   node server.js      # Terminal 1 (requires DB_USER=cv_app, DB_PASSWORD, SESSION_SECRET in .env)
   node check_api.js   # Terminal 2 — verifies all read & report endpoints
   node check_roles.js # Terminal 2 — verifies 316 RBAC, summary-only & Beat-area checks across 20 demo accounts
   ```

6. **React Client Production Build:**
   ```powershell
   cd report_app/client
   npm run build
   ```
