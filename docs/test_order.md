# How to Run the CaseVault Test Suites

> **Important:** `build_all.sql` drops and recreates the target database. Always run full rebuilds and destructive test suites (`test_change_status_b.sql`, `test_s10_close_case_c.sql`, `test_phase15_pakistan_compliance.sql`) against a **disposable test database** (e.g., `casevault_test`) rather than an active presentation database without a backup.

## 1. Fresh Build from Repository Root
```powershell
sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql
```
*(Pass `-I` for `QUOTED_IDENTIFIER ON`, required by filtered unique indexes and persisted computed columns. Replace `.\SQLEXPRESS` with `localhost` if using the default SQL Server instance.)*

## 2. Automated SQL Test Suites (29 Suites — Run in Order)

### A. Rollback-Safe Foundation, Workflow, Dual-Wing & Security Suites (26 Suites)
1. `test_phase1_ranks.sql` — 12 ranks (distinct ASP/DSP at BPS-17), chain of command, single SHO per station
2. `test_phase2_fir_b.sql` — FIR numbering, cognizable/bailable flags, FIR register views
3. `test_phase3_fir_review_b.sql` — CrPC s.154 zero-section rejection (`50601`), non-cognizable rejection (`50222`), station correction
4. `test_phase4_summons_b.sql` — Summons issuance, appearance/non-appearance tracking, immutability
5. `test_phase5_custody_b.sql` — CrPC s.61 24h clock, s.167 15-day remand ceiling & mandatory `court_order_no` (`50610`)
6. `test_phase6_final_reports_b.sql` — Full 7-stage s.173 + Public Prosecutor pipeline, self-review guards, Operations denials
7. `test_phase8_court_b.sql` — Court hearings, adjournments, remand court attribution, magistrate decision after filing
8. `test_phase10_pakistan_b.sql` — 38 Punjab/Lahore district, station, rank, workflow, bail, JIT, and flag checks
9. `test_phase11_permissions_b.sql` — 32 RBAC matrix, dual-position Moharrir, leave block, and scope denial checks
10. `test_phase12_fyp_hierarchy_b.sql` — 6 Lahore divisions, 10 official circles, 11 stations, 12 ranks, dual-wing views
11. `test_phase13_fyp_b.sql` — Citizen E-Tag (6 status-only columns, PIN-only), 2-step Art. 18A Standing Boards, true `court_submitted_at` Challan SLA, AI section keywords
12. `test_phase14_fyp_c.sql` — PFSA lab requests (`50451–50454`)
13. `test_phase14_fyp_c2_c3.sql` — Warrants, Proclaimed Offenders (`50460–50465`), SHA-256 attachment integrity log (`50470`)
14. `test_phase1_permissions.sql` — Operations summary-only (`v_case_summary`), `IC_INV` forwarding, wing-match trigger (`50501`), disjoint Beat areas
15. `test_phase2_security.sql` — Citizen PIN lockout, bcrypt password upgrade, `SESSION_CONTEXT` audit, `cv_app`/`r_app` grants
16. `test_phase3_schema.sql` — CrPC s.161 vs s.164 (`50510–50511`), dynamic `challan_days`, `OVERDUE_CHALLAN` cleared only on actual court filing
17. `test_requirements_audit_1_to_5.sql` — SP Division scope (Model Town vs Cantt), JSON `old_value`/`new_value` audit triggers, FR-15 `case.close`, IO `fir.view`, Moharrir `incident.view_station`
18. `test_views_b.sql`, `test_triggers_b.sql`, `test_sp_assign_officer_b.sql`, `test_station_correction_b.sql`, `test_link_cases_b.sql`
19. `test_people_c.sql`, `test_holder_guard_c.sql`, `test_s9_custody_c.sql`, `test_s7_leave_evidence_c.sql`

### B. End-of-Run State-Mutating Suites (Run Last, Then Rebuild)
20. `test_change_status_b.sql` — Status transitions & full 7-stage reopen/re-close cycle
21. `test_s10_close_case_c.sql` — Open-evidence closure block (`50192`) followed by full 7-stage closure on Case 6
22. `test_phase15_pakistan_compliance.sql` — 34-check comprehensive Pakistan Police & Public Prosecution compliance suite

## 3. Live Express API & RBAC Suites (Node.js under `cv_app`)
```powershell
# Terminal 1 (start server against disposable test DB)
cd report_app
$env:DB_NAME='casevault_test'; $env:PORT='3099'; node server.js

# Terminal 2 (run all 3 live API verification suites)
cd report_app
$env:PORT='3099'; $env:API_BASE='http://localhost:3099/api'
node check_api.js        # 37 read, hierarchy, hotspot & periodic report endpoints
node check_roles.js      # 360 RBAC, scope, summary-only & Beat-area checks across 22 demo accounts
node check_compliance.js # 26 end-to-end compliance workflow checks (FIR, remand, Art. 18A, Public Prosecutor, E-Tag)
```

## 4. React Client Production Build
```powershell
cd report_app/client
npm run build
```
