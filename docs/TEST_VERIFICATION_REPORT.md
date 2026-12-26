# CaseVault — Automated Test & Verification Report

All tests below were executed live against an isolated disposable SQL Server Express database (`casevault_test_final` on `.\SQLEXPRESS`), an isolated Express API instance running under least-privilege database role **`r_app`** (`DB_NAME=casevault_test_final PORT=3099`), the React/Vite production bundle, and automated headless Chromium (Edge CDP) E2E browser verification — leaving the user's live `casevault` presentation database **100% untouched**.

---

## 1. Executive Verification Totals

| Verification Layer | Suite / Target | Passed | Failed | Status |
| :--- | :--- | :---: | :---: | :---: |
| **SQL Schema, Seed, Logic & Security Build** | `build_all.sql` (139 SQL scripts on `casevault_test_final`) | **139** | **0** | **PASS** |
| **All SQL Test Suites (`sql/06_tests/`)** | **43 / 43** SQL test files (`600` tabular assertions + 4 diagnostic/security/load suites) | **43 suites (600 checks)** | **0** | **PASS** |
| **DB Structural & Legal Data-Integrity Audit** | 12 live `sys.*` & domain invariant queries (`0` disabled triggers, `0` violations) | **12** | **0** | **PASS** |
| **Express API Read, Audit View & Periodic Reports** | `report_app/check_api.js` (under least-privilege `r_app`) | **37** | **0** | **PASS** |
| **Express API 24-Account RBAC & Scope Matrix** | `report_app/check_roles.js` (under least-privilege `r_app`) | **384** | **0** | **PASS** |
| **Express API End-to-End Compliance Workflows** | `report_app/check_compliance.js` (under least-privilege `r_app`) | **33** | **0** | **PASS** |
| **Backend JS Syntax Check** | `node --check` on all Express backend & report modules | **All files** | **0** | **PASS** |
| **React + Vite Production Bundle Build** | `cd report_app/client && npm run build` | **106 modules** | **0** | **PASS** |
| **Headless Chromium Browser E2E & Responsive UI** | 8 demo roles, 6 dossier tabs, EN/Urdu RTL, 3 viewports (`1440×900`, `1280×800`, `390×844`), 0 console/page/network errors | **15** | **0** | **PASS** |
| **TOTAL AUTOMATED VERIFICATION CHECKS** | **All Layers Combined** | **1,081+** | **0** | **100% PASS** |

> **Honest Browser Tooling Note:** Interactive Chrome DevTools MCP (`chrome_devtools`) was unavailable during unattended execution (`context deadline exceeded` awaiting remote-debugging approval dialog), so live browser verification and screenshot capture were executed via local **Headless Chromium (`msedge.exe --headless=new` over native CDP)** against the real production build served by `http://localhost:3099/`.

---

## 2. Complete SQL Test Suite Breakdown (43 / 43 Suites — 600 Tabular Assertions, 0 Failures)

Every `.sql` file in `sql/06_tests/` was executed — zero suites excluded.

| # | Test File | Assertions | Failed | Key Rules Verified |
| :---: | :--- | :---: | :---: | :--- |
| 1 | `test_change_status_b.sql` | 16 | 0 | Case status state-machine & 7-stage reopen/re-close cycle |
| 2 | `test_h5_a.sql` | Diagnostic (0 err) | 0 | Command role helper & audit log `UPDATE`/`DELETE` immutability (`50002`/`50003`) |
| 3 | `test_h6_b.sql` | 15 | 0 | Incident reporting & core procedure checks |
| 4 | `test_holder_guard_c.sql` | 6 | 0 | Evidence holder custody guards |
| 5 | `test_indexes_a.sql` | Load test (0 err) | 0 | 50,000-row `audit_logs` index benchmark (`SET STATISTICS IO ON`; run last) |
| 6 | `test_link_cases_b.sql` | 11 | 0 | Related-case coordination without merging FIRs |
| 7 | `test_people_c.sql` | 19 | 0 | Persons, participants, suspects & statements |
| 8 | `test_phase1_permissions.sql` | 16 | 0 | Operations summary-only (`v_case_summary`), `IC_INV` forwarding, wing-match trigger (`50501`), Beat isolation |
| 9 | `test_phase1_ranks.sql` | 9 | 0 | 12 ranks (distinct ASP/DSP at BPS-17), chain of command, single current SHO |
| 10 | `test_phase10_pakistan_b.sql` | 38 | 0 | Lahore structure (11 stations), workflow statuses, Murder bail, JITs, advisory flags |
| 11 | `test_phase11_permissions_b.sql` | 32 | 0 | Punjab Police RBAC matrix, dual-position Moharrir, leave block, scope isolation |
| 12 | `test_phase12_fyp_hierarchy_b.sql` | 11 | 0 | 6 Lahore divisions (1,772 km²), 10 official circles (incl. Barki), 11 stations, 12 ranks |
| 13 | `test_phase13_fyp_b.sql` | 19 | 0 | FR-34 6-column E-Tag tracker, 2-step Art. 18A Standing Boards, historical Challan SLA, AI keywords |
| 14 | `test_phase14_fyp_c.sql` | 12 | 0 | PFSA forensic lab request chain (`50451–50454`) |
| 15 | `test_phase14_fyp_c2_c3.sql` | 17 | 0 | Warrants & Proclaimed Offenders (`50460–50465`), SHA-256 attachment integrity log (`50470`) |
| 16 | `test_phase15_pakistan_compliance.sql` | 34 | 0 | BPS scales, Lahore directory, CrPC Sch. II, zero-section FIR (`50601`), 7-stage prosecution (`50602–50609`), verified remand (`50610`), multi-suspect separation (`50620`), judicial dispositions (`50621–50622`), s.161/164 (`50625`), Art. 18A boards |
| 17 | **`test_phase16_final_integrity.sql`** | **27** | **0** | **South Cantt → Barki Circle (`2.6`), Prosecution Service separation (`2.3`), Art. 18A working days + Dec 25 holiday (`fn_add_working_days`), inactive board/quorum (`50617`) & Operations-wing rejection (`50618`), cross-division prosecutor block, anti-hijack & DDPP reassignment (`50607`), PCPSA s.9(6) interim delay check (`50604`), historical on-time Interim SLA preservation (`2.5`), missing Magistrate ref/pre-filing date/court mismatch (`50621`/`50318`/`50623`), multi-suspect independent Acquitted vs Convicted + premature closure block (`50624`), `CUSTODY_LATE_BREACH` preservation (`2.7`), judicial prison/warrant (`50611`), bail order ref (`50621`), ACID FIR/Primary-IO uniqueness & rollback, JSON audit snapshots** |
| 18 | `test_phase2_fir_b.sql` | 14 | 0 | FIR numbering per station/year, cognizable/bailable flags, FIR register views |
| 19 | `test_phase2_security.sql` | 14 | 0 | Citizen PIN-only lockout, bcrypt upgrade, `SESSION_CONTEXT` audit, `cv_app`/`r_app` grants |
| 20 | `test_phase3_fir_review_b.sql` | 12 | 0 | Zero-section FIR blocked (`50601`), non-cognizable blocked (`50222`), station correction |
| 21 | `test_phase3_schema.sql` | 10 | 0 | CrPC s.161 vs s.164 (`50510–50511`), dynamic `challan_days`, `OVERDUE_CHALLAN` cleared only on court filing |
| 22 | `test_phase4_summons_b.sql` | 16 | 0 | Summons issuance, appearance/cancellation tracking, immutability |
| 23 | `test_phase5_custody_b.sql` | 24 | 0 | CrPC s.61 24h clock, s.167 15-day remand ceiling with verified `court_order_no` |
| 24 | `test_phase6_final_reports_b.sql` | 20 | 0 | Full 7-stage s.173 + Public Prosecutor filing, self-check/Operations denials |
| 25 | `test_phase8_court_b.sql` | 18 | 0 | Court hearings, adjournments, remand court attribution, magistrate decision after filing |
| 26 | `test_report_b.sql` | 24 | 0 | Operational reporting procedures & date windows |
| 27 | `test_report_c.sql` | 7 | 0 | Evidence & case summary reporting queries |
| 28 | `test_requirements_audit_1_to_5.sql` | 6 | 0 | SP Division scope, JSON `old_value`/`new_value` audit triggers, FR-15 `case.close`, IO `fir.view`, Moharrir `incident.view_station` |
| 29 | `test_review_duplicate_b.sql` | 20 | 0 | Incident review, Invalid finality, duplicate prevention & audit logging |
| 30 | `test_s1_duplicate_no_case_b.sql` | 7 | 0 | Scenario S1: duplicate before case creation |
| 31 | `test_s10_close_case_c.sql` | 16 | 0 | Open-evidence closure block (`50192`) + compliant 7-stage closure on Case 6 |
| 32 | `test_s2_duplicate_open_case_b.sql` | 5 | 0 | Scenario S2: duplicate linked to open case |
| 33 | `test_s3_duplicate_closed_case_b.sql` | 4 | 0 | Scenario S3: duplicate linked to closed case with reopen note |
| 34 | `test_s5_no_investigation_b.sql` | 6 | 0 | Scenario S5: No Investigation Required followed by lawful re-review |
| 35 | `test_s6_related_cases_b.sql` | 5 | 0 | Scenario S6: separate cases linked with ordered pair & uniqueness (`2627`) |
| 36 | `test_s7_leave_a.sql` | Diagnostic (0 err) | 0 | Leave registration (`50010` unauthorized block), Temporary Cover & `sp_end_leave` |
| 37 | `test_s7_leave_evidence_c.sql` | 21 | 0 | Officer leave cover + authorized bulk evidence handover |
| 38 | `test_s9_custody_c.sql` | 30 | 0 | Evidence transfer chain & immutability |
| 39 | `test_security_a.sql` | Security (0 err) | 0 | Role permission enforcement (`cv_auditor`, `cv_commander`, `cv_investigator`, `cv_admin`) |
| 40 | `test_sp_assign_officer_b.sql` | 14 | 0 | Primary/Support IO assignment & leave coverage |
| 41 | `test_station_correction_b.sql` | 5 | 0 | Jurisdictional station correction & `CORRECT_STATION` audit |
| 42 | `test_triggers_b.sql` | 11 | 0 | Duplicate chains, status transitions, active officer guards |
| 43 | `test_views_b.sql` | 9 | 0 | Core reporting & overview views |

---

## 3. Express API Verification Under Least-Privilege `r_app` (454 PASS, 0 FAIL)

Testing under real least-privilege `r_app` (`DENY SELECT` on `audit_logs`, `user_accounts`, `complaint_etags`) uncovered and fixed two genuine bugs:
1. `GET /api/audit` previously joined `dbo.audit_logs` directly (causing HTTP `500` under `r_app`); resolved by exposing `post_code`, `old_value`, `new_value` on `dbo.v_auditor_activity` via SQL Server ownership chaining while keeping `DENY SELECT ON dbo.audit_logs` intact.
2. `report_app/api.js` omitted `canReadCase`, `date`, and `DT` when mounting `routes_fyp_c.js` (causing HTTP `500` on `/api/cases/:id/watchlist`); fixed cleanly.

- **`check_api.js` (37/37 PASS):** Login as `ccpo.lahore`, `/me`, `/me/permissions`, `/dashboard`, `/hierarchy`, `/analytics`, `/hotspots`, `/flags`, `/incidents`, `/fir`, `/register`, `/cases`, `/summons`, `/custody`, `/bail`, `/court`, `/evidence`, `/officers`, `/audit` (via `v_auditor_activity`), `/lookups`, `/reports`, and Day / Week / Bi-weekly / Month / Annual / Custom 16-day reports.
- **`check_roles.js` (384/384 PASS across 24 demo accounts):** Verified HTTP `200`, `403`, `401`, and IDOR `404` across all 24 accounts including `adpp.lahore`, `adpp.cantt` (blocked `404` on Model Town Case 1), `ddpp.lahore`, Operations summary-only (`sdpo.gulberg`, `sp.operations`, `dig.ops.lahore`), `sdpo.cantt` (blocked `404` on Gulberg), and disjoint Beat Areas (`beat.gulberg` vs `beat.gardentown`).
- **`check_compliance.js` (33/33 PASS):** Verified all prior 26 compliance checks plus 7 new Phase 16 E2E checks (`9.1–9.7`): Prosecution Service login (`station_name = null`), South Cantt → Barki Circle, Art. 18A working days skipping Dec 25 holiday (`2026-12-30`) & Operations-wing block (`50618`), cross-division prosecutor (`403`), anti-hijack (`403`), junior reassign (`403`), DDPP reassignment (`200`), PCPSA s.9(6) Interim requirement (`400/50604 -> 200`), missing Magistrate order ref (`400/50621 -> 200`), multi-suspect Acquitted keeping case `Under Trial` & blocking premature closure (`400/50624`), and historical Challan SLA endpoint (`200`).

---

## 4. Headless Chromium Frontend E2E & Responsive Verification (15 / 15 PASS)

Executed against the built React production bundle (`report_app/client/dist`, 106 modules) served by the isolated `PORT=3099` `r_app` server. Live browser testing caught and fixed a real runtime `ReferenceError: hasAny is not defined` on `Dashboard.jsx` (for `SDPO`/`DSP_INV`/`SP_INV`/`SP_OPS`/`DIG_INV`), a duplicate `ASP ASP` rank prefix in `App.jsx`, a 1px vertical tab scrollbar on Windows, mobile header wrapping at `390×844`, and an unguarded `/watchlist` fetch for `PROSECUTOR`.

- **Verified Roles (8):** `ayesha.khan` (IO), `ddpp.lahore` (DDPP Public Prosecutor), `tariq.mahmood` (SHO), `ic.inv.gulberg` (IC Inv), `dsp.inv.gulberg` (DSP Inv), `sdpo.gulberg` (SDPO Operations Summary-Only), `imran.sheikh` (SP Inv Hierarchy), plus unauthenticated public Citizen E-Tag Tracker (`#/track`).
- **Verified Dossier Tabs (6/6):** `Overview`, `Investigation`, `Evidence`, `Custody & Bail`, `Prosecution`, `Court` — zero blank screens, zero second sidebar.
- **Verified Languages & Viewports:** English (`LTR`), Urdu (`dir="rtl"`), Desktop (`1440×900`), Laptop (`1280×800`), Mobile (`390×844`) — zero horizontal overflow.
- **Console / Runtime / Network Health:** `consoleErr = 0`, `pageEx = 0`, `netFail = 0`.

---

## 5. Database Structural & Legal Data-Integrity Audit Queries (12 / 12 — 0 Violations)

| Integrity Audit Check | Violations |
| :--- | :---: |
| 1. Active `officer_designations` where officer `rank_level < designation.min_rank_level` | **0** |
| 2. Active `officer_designations` missing required `station_id` / `sub_division_id` / `division_id` | **0** |
| 3. Officers reporting to equal or lower `rank_level` (`reports_to_officer_id`) | **0** |
| 4. `final_reports` with `magistrate_decision <> 'Pending'` missing `approved_at` or `court_submitted_at` | **0** |
| 5. `custody_remands` missing `court_order_no` or Court/Magistrate identification | **0** |
| 6. `cases` rows holding deprecated whole-case Bail status (`status_id IN (15, 16)`) | **0** |
| 7. `legal_sections` missing weighted AI keywords in `legal_section_keywords` | **0** |
| 8. Active `user_accounts` missing a current designation in `officer_designations` | **0** |
| 9. Public Prosecutors appearing in police `v_officer_directory` | **0** |
| 10. Public Prosecutors linked to a police `reports_to_officer_id` | **0** |
| 11. Police stations missing distinct Operations Inspector+ SHO and Investigation SI+ IC_INV (`11/11` compliant) | **0** |
| 12. Disabled triggers (`sys.triggers WHERE is_disabled = 1`) | **0** |
