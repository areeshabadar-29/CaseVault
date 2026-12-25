# CaseVault — Automated Test & Verification Report

All tests below were executed live against a fresh, disposable SQL Server Express database (`casevault_test` on `.\SQLEXPRESS`), an isolated Express API instance (`DB_NAME=casevault_test PORT=3099`), and the React/Vite client build pipeline — leaving the user's live `casevault` database untouched.

---

## 1. Executive Verification Totals

| Verification Layer | Suite / Target | Passed | Failed | Status |
| :--- | :--- | :---: | :---: | :---: |
| **SQL Schema, Seed, Logic & Security Build** | `build_all.sql` (137 SQL files) | **137** | **0** | **PASS** |
| **SQL Unit, Workflow, Trigger & RBAC Tests** | 29 SQL test suites (`sql/06_tests/`) | **480** | **0** | **PASS** |
| **Express API Read, Hierarchy & Periodic Reports** | `report_app/check_api.js` | **37** | **0** | **PASS** |
| **Express API 22-Account RBAC & Scope Matrix** | `report_app/check_roles.js` | **360** | **0** | **PASS** |
| **Express API End-to-End Compliance Workflows** | `report_app/check_compliance.js` | **26** | **0** | **PASS** |
| **React + Vite Production Bundle Build** | `cd report_app/client && npm run build` | **106 modules** | **0** | **PASS** |
| **Terminology & Data Integrity Audit** | 0 generic non-statutory role label hits; 8 DB integrity queries | **9** | **0** | **PASS** |
| **TOTAL AUTOMATED ASSERTIONS** | **All Layers Combined** | **903** | **0** | **100% PASS** |

---

## 2. Complete SQL Test Suite Breakdown (29 Suites — 480 PASS, 0 FAIL)

| # | Test File | Assertions Passed | Failed | Key Rules Verified |
| :---: | :--- | :---: | :---: | :--- |
| 1 | `test_phase1_ranks.sql` | 9 | 0 | 12 ranks (distinct ASP/DSP at BPS-17), chain of command, single current SHO |
| 2 | `test_phase2_fir_b.sql` | 14 | 0 | FIR numbering per station/year, cognizable/bailable flags, FIR register views |
| 3 | `test_phase3_fir_review_b.sql` | 12 | 0 | Zero-section FIR blocked (`50601`), non-cognizable blocked (`50222`), station correction |
| 4 | `test_phase4_summons_b.sql` | 16 | 0 | Summons issuance, appearance/cancellation tracking, immutability |
| 5 | `test_phase5_custody_b.sql` | 24 | 0 | CrPC s.61 24h clock, s.167 15-day remand ceiling with verified `court_order_no` |
| 6 | `test_phase6_final_reports_b.sql` | 20 | 0 | Full 7-stage s.173 + Public Prosecutor filing, self-check/Operations denials |
| 7 | `test_phase8_court_b.sql` | 18 | 0 | Court hearings, adjournments, remand court attribution, magistrate decision after filing |
| 8 | `test_phase10_pakistan_b.sql` | 38 | 0 | Lahore structure (11 stations), workflow statuses, Murder bail, JITs, advisory flags |
| 9 | `test_phase11_permissions_b.sql` | 32 | 0 | Punjab Police RBAC matrix, dual-position Moharrir, leave block, scope isolation |
| 10 | `test_phase12_fyp_hierarchy_b.sql` | 11 | 0 | 6 Lahore divisions (1,772 km²), 10 official circles, 11 stations, 12 ranks |
| 11 | `test_phase13_fyp_b.sql` | 19 | 0 | FR-34 6-column E-Tag tracker, 2-step Art. 18A Standing Boards, true `court_submitted_at` SLA, AI keywords |
| 12 | `test_phase14_fyp_c.sql` | 12 | 0 | PFSA forensic lab request chain (`50451–50454`) |
| 13 | `test_phase14_fyp_c2_c3.sql` | 17 | 0 | Warrants & Proclaimed Offenders (`50460–50465`), SHA-256 attachment integrity log (`50470`) |
| 14 | `test_phase1_permissions.sql` | 16 | 0 | Operations summary-only (`v_case_summary`), `IC_INV` forwarding, wing-match trigger (`50501`), Beat isolation |
| 15 | `test_phase2_security.sql` | 14 | 0 | Citizen PIN-only lockout, bcrypt upgrade, `SESSION_CONTEXT` audit, `cv_app`/`r_app` grants |
| 16 | `test_phase3_schema.sql` | 10 | 0 | CrPC s.161 vs s.164 (`50510–50511`), dynamic `challan_days`, `OVERDUE_CHALLAN` cleared only on court filing |
| 17 | `test_requirements_audit_1_to_5.sql` | 6 | 0 | SP Division scope (Model Town vs Cantt), JSON `old_value`/`new_value` audit triggers, FR-15 `case.close`, IO `fir.view`, Moharrir `incident.view_station` |
| 18 | `test_views_b.sql` | 9 | 0 | Core reporting & overview views |
| 19 | `test_triggers_b.sql` | 11 | 0 | Duplicate chains, status transitions, active officer guards |
| 20 | `test_sp_assign_officer_b.sql` | 14 | 0 | Primary/Support IO assignment & leave coverage |
| 21 | `test_station_correction_b.sql` | 5 | 0 | Jurisdictional station correction & `CORRECT_STATION` audit |
| 22 | `test_link_cases_b.sql` | 11 | 0 | Related-case coordination without merging FIRs |
| 23 | `test_people_c.sql` | 19 | 0 | Persons, participants, suspects & statements |
| 24 | `test_holder_guard_c.sql` | 6 | 0 | Evidence holder custody guards |
| 25 | `test_s9_custody_c.sql` | 30 | 0 | Evidence transfer chain & immutability |
| 26 | `test_s7_leave_evidence_c.sql` | 21 | 0 | Officer leave transfer & evidence disposition checks |
| 27 | `test_change_status_b.sql` | 16 | 0 | Case status state-machine & 7-stage reopen/re-close cycle |
| 28 | `test_s10_close_case_c.sql` | 16 | 0 | Open-evidence closure block (`50192`) + compliant Case 6 closure |
| 29 | **`test_phase15_pakistan_compliance.sql`** | **34** | **0** | BPS scales, distinct ASP/DSP, official Lahore directory & 11/11 wing-pure IC_INVs, CrPC Sch. II, zero-section FIR block (`50601`), 7-stage Public Prosecutor Return/Resubmit/Accept/File (`50602–50609`), verified remand (`50610`), multi-suspect bail/custody independence (`50620`), judicial dispositions (`50621–50622`), s.161 vs s.164 attribution (`50625`), Capital City Art. 18A 3-tier Standing Boards (`50615–50616`, `50411`, `50414`) |

---

## 3. Express API Verification Summary (423 PASS, 0 FAIL)

- **`check_api.js` (37/37 PASS):** Verified login as `ccpo.lahore`, `/me`, `/me/permissions`, `/dashboard`, `/hierarchy` (6 divisions, 11 stations), `/analytics`, `/hotspots` (6 divisions, 11 stations), `/flags`, `/incidents`, `/fir`, `/register`, `/cases`, `/summons`, `/custody`, `/bail`, `/court`, `/evidence`, `/officers`, `/audit`, `/lookups`, `/reports`, and Day / Week / Bi-weekly / Month / Annual / Custom 16-day reports across cases, incidents, evidence, and workload.
- **`check_roles.js` (360/360 PASS across 22 demo accounts):** Verified allowed HTTP `200`, forbidden HTTP `403`, unauthenticated HTTP `401`, cross-station/cross-division/cross-circle IDOR HTTP `404`, Operations summary-only case isolation (`sdpo.gulberg`, `sp.operations`, `dig.ops.lahore`), `sdpo.cantt` blocked from Gulberg Case 1 (`404`), `sp.operations` (Model Town Div) allowed on Gulberg Case 1 & Model Town Case 4 while blocked on City Div Case 6 (`404`), `adpp.lahore` granted `/prosecution/queue` & `/prosecutors` while denied police writes (`403`), and disjoint Beat areas (`beat.gulberg` vs `beat.gardentown`).
- **`check_compliance.js` (26/26 PASS):** Verified live HTTP flows for 11-station/10-circle/5-post/12-rank hierarchy, 3 Capital City Art. 18A Standing Boards, zero-section FIR blocked (`400/50601`), valid cognizable FIR registered (`200`), whole-case bail status blocked (`400/50620`), judicial verdict via police status blocked (`400/50621`), unattributed remand blocked (`400/50610`), Art. 18A decision before board recommendation blocked (`400/50615`) → board recommendation (`200`) → DIG Inv speaking order (`200`), full 7-stage s.173 pipeline with skip-forward (`400/50602`), skip-approval (`400/50603`), non-prosecutor review (`403`), defect-less return (`400/50604`), Cycle 1 Return → Cycle 2 Resubmit → Accept → premature magistrate order blocked (`400/50606`) → Court Filing (`200`) → Magistrate Accepted (`200`) → Certified Judicial Disposition (`200`), and FR-34 status-only Citizen E-Tag tracking (`200`, 6 keys only).

---

## 4. Database Structural & Data-Integrity Audit Queries (0 Violations)

| Integrity Audit Check | Violations |
| :--- | :---: |
| Active `officer_designations` where officer `rank_level < designation.min_rank_level` | **0** |
| Active `officer_designations` with NULL required `station_id` / `sub_division_id` / `division_id` | **0** |
| Officers reporting to equal or lower `rank_level` (`reports_to_officer_id`) | **0** |
| `final_reports` with `magistrate_decision <> 'Pending'` missing `approved_at` or `court_submitted_at` | **0** |
| `custody_remands` missing `court_order_no` or Court/Magistrate identification | **0** |
| `cases` rows holding deprecated whole-case Bail status (`status_id IN (15, 16)`) | **0** |
| `legal_sections` missing weighted AI keywords in `legal_section_keywords` | **0** |
| Active `user_accounts` missing a current designation in `officer_designations` | **0** |
| Police stations (`11/11`) with Operations Inspector+ SHO and distinct Investigation SI+ IC_INV | **11 / 11 compliant** |

---

## 5. Reproducible Commands

```powershell
# 1. Build clean database (use a disposable test database, not an unbacked live demo DB)
sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql

# 2. Run new compliance SQL suite
sqlcmd -S .\SQLEXPRESS -d casevault -E -C -b -I -i sql/06_tests/test_phase15_pakistan_compliance.sql

# 3. Start API server and run all 3 live API verification scripts
cd report_app
node server.js          # Terminal 1
node check_api.js       # Terminal 2
node check_roles.js     # Terminal 2
node check_compliance.js # Terminal 2

# 4. Build React frontend production bundle
cd report_app/client
npm run build
```
