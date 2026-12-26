# How to Run the CaseVault Test Suites

> **Important Safety Rule:** `build_all.sql` drops and recreates the target database. **Never** run a destructive rebuild or state-mutating test suite against an active presentation database without a verified backup. Always execute full builds and automated test suites against an isolated disposable database (e.g., `casevault_test_final`).

## 1. Fresh Build from Repository Root (Disposable Test Database)
```powershell
# Default rebuild (targets database configured in sql/00_create_database.sql):
sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql
```
*(Pass `-I` for `QUOTED_IDENTIFIER ON`, required by filtered unique indexes and persisted computed columns. When targeting an isolated disposable database name such as `casevault_test_final`, rewrite `USE casevault` references on temporary copies before running `sqlcmd -d casevault_test_final`.)*

## 2. All 43 Automated SQL Test Suites (`sql/06_tests/`)

### A. Rollback-Safe Foundation, Workflow, Dual-Wing & Security Suites (38 Suites — Run First)
1. `test_change_status_b.sql` — Case status transitions & full 7-stage reopen/re-close cycle
2. `test_h5_a.sql` — Command role helper & audit log immutability (`50002`/`50003`)
3. `test_h6_b.sql` — Incident intake & core helper validation
4. `test_holder_guard_c.sql` — Evidence holder transfer authorization guards
5. `test_link_cases_b.sql` — Related-case coordination without merging FIRs
6. `test_people_c.sql` — Persons, participants, suspects & statements
7. `test_phase1_permissions.sql` — Operations summary-only (`v_case_summary`), `IC_INV` forwarding, wing-match trigger (`50501`), Beat isolation
8. `test_phase1_ranks.sql` — 12 ranks (distinct ASP/DSP at BPS-17), chain of command, single current SHO
9. `test_phase10_pakistan_b.sql` — 38 Punjab/Lahore district, station, rank, workflow, bail, JIT, and flag checks
10. `test_phase11_permissions_b.sql` — 32 RBAC matrix, dual-position Moharrir, leave block, and scope denial checks
11. `test_phase12_fyp_hierarchy_b.sql` — 6 Lahore divisions, 10 official circles (incl. Barki Circle), 11 stations, 12 ranks
12. `test_phase13_fyp_b.sql` — FR-34 6-column E-Tag tracker, 2-step Art. 18A Standing Boards, historical `first_court_submitted_at` Challan SLA, AI keywords
13. `test_phase14_fyp_c.sql` — PFSA forensic lab request chain (`50451–50454`)
14. `test_phase14_fyp_c2_c3.sql` — Warrants, Proclaimed Offenders (`50460–50465`), SHA-256 attachment integrity log (`50470`)
15. `test_phase2_fir_b.sql` — FIR numbering per station/year, cognizable/bailable flags, FIR register views
16. `test_phase2_security.sql` — Citizen PIN lockout, bcrypt upgrade, `SESSION_CONTEXT` audit, `cv_app`/`r_app` least-privilege grants
17. `test_phase3_fir_review_b.sql` — CrPC s.154 zero-section rejection (`50601`), non-cognizable rejection (`50222`), station correction
18. `test_phase3_schema.sql` — CrPC s.161 vs s.164 (`50510–50511`), dynamic `challan_days`, `OVERDUE_CHALLAN` cleared only on court filing
19. `test_phase4_summons_b.sql` — Summons issuance, appearance/non-appearance tracking, immutability
20. `test_phase5_custody_b.sql` — CrPC s.61 24h clock, s.167 15-day remand ceiling & mandatory `court_order_no` (`50610`)
21. `test_phase6_final_reports_b.sql` — Full 7-stage s.173 + Public Prosecutor pipeline, self-review guards, Operations denials
22. `test_phase8_court_b.sql` — Court hearings, adjournments, remand court attribution, magistrate decision after filing
23. `test_report_b.sql` & `test_report_c.sql` — Periodic & operational reporting queries
24. `test_requirements_audit_1_to_5.sql` — SP Division scope, JSON `old_value`/`new_value` audit triggers, FR-15 `case.close`, IO `fir.view`, Moharrir `incident.view_station`
25. `test_review_duplicate_b.sql` — Incident review, Invalid finality & duplicate linking rules
26. `test_s1_duplicate_no_case_b.sql`, `test_s2_duplicate_open_case_b.sql`, `test_s3_duplicate_closed_case_b.sql` — Duplicate incident scenarios S1–S3
27. `test_s5_no_investigation_b.sql` & `test_s6_related_cases_b.sql` — Re-review and related-case scenarios S5–S6
28. `test_s7_leave_a.sql` — Leave registration, cover assignment & leave termination
29. `test_s9_custody_c.sql` — Evidence transfer chain & immutability
30. `test_security_a.sql` — SQL Server role permissions (`cv_auditor`, `cv_commander`, `cv_investigator`, `cv_admin`)
31. `test_sp_assign_officer_b.sql`, `test_station_correction_b.sql`, `test_triggers_b.sql`, `test_views_b.sql` — Core logic & trigger guards

### B. State-Mutating & Load Suites (5 Suites — Run Last, Then Rebuild Disposable DB)
32. `test_s7_leave_evidence_c.sql` — Officer leave cover + authorized bulk evidence handover (21 assertions)
33. `test_s10_close_case_c.sql` — Open-evidence closure block (`50192`) + compliant 7-stage closure on Case 6 (16 assertions)
34. `test_phase15_pakistan_compliance.sql` — 34-assertion Pakistan Police & Public Prosecution compliance suite
35. **`test_phase16_final_integrity.sql`** — 27-assertion final integrity suite: multi-suspect judicial outcomes (`50624`), mandatory Magistrate/judgment references (`50621`/`50623`), prosecutor jurisdiction & anti-hijack ownership + DDPP reassignment (`50607`), PCPSA 2006 s.9(6) interim delay scrutiny (`50604`), Art. 18A working-day & holiday calculator (`fn_add_working_days`), board quorum & Investigation Wing guards (`50617`/`50618`), historical Challan SLA preservation, permanent custody overdue breach flags (`CUSTODY_LATE_BREACH`), judicial prison/warrant requirements (`50611`), and ACID uniqueness/rollback checks
36. `test_indexes_a.sql` — 50,000-row `audit_logs` index seek vs. table scan benchmark (`SET STATISTICS IO ON`; run last before rebuilding)

## 3. Live Express API & Least-Privilege `r_app` Verification Suites
```powershell
# Terminal 1 (start isolated Express server under least-privilege r_app user)
cd report_app
$env:DB_NAME='casevault_test_final'; $env:PORT='3099'; node server.js

# Terminal 2 (run all 3 live HTTP API suites)
cd report_app
$env:PORT='3099'; $env:API_BASE='http://localhost:3099/api'
node check_api.js        # 37 read, hierarchy, audit view & periodic report endpoints
node check_roles.js      # 384 RBAC, scope, summary-only & Beat-area checks across 24 demo accounts
node check_compliance.js # 33 end-to-end compliance workflow checks (incl. multi-suspect, PCPSA s.9(6), Art. 18A working days)
```

## 4. React Client Production Build & Browser E2E Verification
```powershell
cd report_app/client
npm run build
```
Then open `http://localhost:3099/` to verify all redesigned Digital Case Dossier tabs (`Overview`, `Investigation`, `Evidence`, `Custody & Bail`, `Prosecution`, `Court`), English/Urdu RTL toggle, responsive viewports (`1440×900`, `1280×800`, `390×844`), and role-specific views.
