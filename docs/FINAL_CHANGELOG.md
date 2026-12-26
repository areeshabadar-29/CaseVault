# CaseVault — Final Compliance, Database Integrity & Dossier UI Changelog (`fix/final-compliance-integrity-dossier`)

All changes below were built, tested against a clean isolated disposable SQL Server Express database (`casevault_test_final` under least-privilege `r_app`), verified across all 43 SQL test suites, all 3 Express API suites, React production builds, and 15 headless Chromium browser E2E checks — leaving the user's live `casevault` database and untracked presentation assets untouched.

---

## 1. Phase 16 Final Integrity & Compliance Additions (Beyond `a272e12`)

### New SQL Schema, Seed & Test Files
| File | Purpose |
| :--- | :--- |
| `sql/01_schema/48_final_integrity_schema.sql` | Adds immutable `dbo.judicial_dispositions` (separating `Suspect` vs `Case` certified verdicts), immutable `dbo.prosecution_reassignments` (senior prosecutor reassignment audit trail), `dbo.public_holidays` (Punjab/Pakistan statutory holidays), PCPSA 2006 s.9(6) interim delay scrutiny columns on `prosecution_reviews` (`interim_delay_assessment`, `interim_delay_reasons`, `court_trial_request`), `transfer_standing_boards.deadline_unit`, and permanent overdue custody breach tracking (`custody_records.had_24h_breach`, `breach_hours`, `breach_flagged_at`; `custody_remands.was_overdue_before_order`, `overdue_hours_at_order`). |
| `sql/02_seed/28_seed_final_compliance.sql` | Seeds 12 Punjab/Pakistan public holidays (2026–2027), configures `Working Days` on Art. 18A Tiers 1–2 and `Calendar Days` on Tier 3, reconciles **South Cantt Police Station → Barki Circle (Cantt Division)** per Lahore Police 2024–25 report + adds Walton/Nadirabad Police Post, detaches prosecutors from police `reports_to_officer_id`, adds `adpp.cantt` (`prosecutor_id=3`, Cantt Div), grants `prosecution.reassign`, and backfills existing judicial dispositions. |
| `sql/06_tests/test_phase16_final_integrity.sql` | 27-assertion positive & negative SQL suite covering Phases 2.1–2.7 plus ACID uniqueness, rollback, and JSON audit snapshots. |

### Updated SQL Logic, Views, Triggers & Least-Privilege Security
| File | Summary of Changes |
| :--- | :--- |
| `build_all.sql` | Registered `48_final_integrity_schema.sql` and `28_seed_final_compliance.sql` (139 total scripts). |
| `sql/03_logic/functions_pakistan_b.sql` | Added locale-independent `dbo.fn_add_working_days(@start_date, @working_days)` skipping Sat/Sun and active `dbo.public_holidays`. |
| `sql/03_logic/procedures_prosecution_b.sql` | Enforced district/division prosecutor scope (`50607`), anti-hijack assigned-prosecutor ownership (`50607`), senior-only `sp_reassign_prosecutor` (`DDPP/DPP/PG`), mandatory PCPSA 2006 s.9(6) interim delay assessment (`50604`), and full multi-suspect vs. whole-case separation in `sp_record_judicial_disposition` (`50623` date check, `50624` premature closure & mixed-verdict guards). |
| `sql/03_logic/procedures_final_reports_b.sql` & `triggers_final_reports.sql` | Mandatory `judicial_order_no` (`50621`), court consistency (`50623`), and `decided_on >= CAST(court_submitted_at AS DATE)` (`50318`). |
| `sql/03_logic/procedures_b.sql` | Blocked all prosecution/court statuses (`20..27`) on `sp_change_case_status` (`50621`). |
| `sql/03_logic/procedures_fyp_b.sql` | Wired `fn_add_working_days` + optional `@filed_date`, active board & quorum checks (`50617`), Investigation Wing eligibility (`50618`), conflict-of-interest checks, and savepoint-safe nested transactions across all 3 Art. 18A procedures. |
| `sql/03_logic/procedures_custody_b.sql`, `triggers_custody.sql`, `procedures_roles_b.sql`, `views_custody_b.sql` | Permanent `had_24h_breach` / `breach_hours` preservation on late remand, production, or release; mandatory `judicial_prison_name` + `jail_warrant_no` (`50611`); `order_date >= arrested_at` (`50610`); blocked `'Judicial Remand'` in `sp_grant_remand` (`50611`). |
| `sql/03_logic/procedures_pakistan_b.sql` | Enforced mandatory `court_order_no` (`50621`) and non-future decision date on `sp_record_bail_decision`. |
| `sql/03_logic/triggers_pakistan_compliance.sql` | Immutability/no-delete (`50609`) & insert validation (`50622`/`50623`) on `judicial_dispositions` and `prosecution_reassignments`; fixed `SESSION_CONTEXT('post_code')` & `user_accounts` validation on JSON audit triggers. |
| `sql/03_logic/views_fyp_b.sql` | Rebuilt `v_challan_sla_scorecard` around historical `first_court_submitted_at` so timely superseded `Interim` filings stay compliant while unfiled >17d cases stay `OVERDUE` regardless of review stage; enriched `v_prosecution_queue` and `v_investigation_transfers`. |
| `sql/03_logic/views_pakistan_b.sql` | Excluded `branch = 'Prosecution'` from `v_officer_directory` & police headcounts; aligned `OVERDUE_CHALLAN` with CrPC s.173(1) 14d/17d filing; added `CUSTODY_LATE_BREACH` advisory flag. |
| `sql/03_logic/views_fyp_hierarchy_b.sql` | Updated `challans_filed` to count distinct court-filed Challans. |
| `sql/03_logic/views_a.sql` | Added `post_code`, `old_value`, `new_value` to `dbo.v_auditor_activity` so `/api/audit` works under least-privilege `r_app` without lifting `DENY SELECT ON dbo.audit_logs`. |
| `sql/03_logic/procedures_app_b.sql` | Updated `sp_app_login` & `sp_admin_list_users` to expose Prosecution Service identity (`prosecutor_rank`, `prosecutor_office`, `prosecutor_bar_license`, `station_name = NULL`). |
| `sql/05_security/grants_cv_app.sql` | Added least-privilege `SELECT`/`EXECUTE` grants to `r_app` on new tables, function `fn_add_working_days`, and `sp_reassign_prosecutor`. |

### Backend API, Redesigned Digital Case Dossier UI & Runtime Bug Fixes
| File | Summary of Changes |
| :--- | :--- |
| `report_app/api.js` | Mapped SQL `50607` → HTTP `403`; queried `v_auditor_activity` only in `/audit` (fixing `500` under `r_app`); passed `date`, `canReadCase`, `DT` into `routes_fyp_c` (fixing `500` on `/cases/:id/watchlist`, `/warrants`, `/proclaimed-offenders`); added `POST /prosecution/:reviewId/reassign`, PCPSA s.9(6) params, multi-suspect `judicialDispositions` & `challanSla` on `GET /cases/:id`, and API-level order-ref validation. |
| `report_app/routes_fyp_b.js` | Mapped `50607` → `403`; wired `deadline_unit` & `filed_date` on Art. 18A routes and historical SLA columns on `/analytics/challan-sla`. |
| `report_app/client/src/pages/CaseDetail.jsx` & `styles.css` | Redesigned into a clean **Digital Case Dossier** workspace: compact navy/gold header with breadcrumb, context-aware Primary Action & `Actions ▾` menu, 5-stage legal lifecycle (`FIR → Investigation → Prosecution → Court → Disposition`) + associated parallel workflow chips, **6 horizontal tabs** (`Overview`, `Investigation`, `Evidence`, `Custody & Bail`, `Prosecution`, `Court`) replacing the second full-height sidebar, 2-column Overview, Historical SLA banner, PCPSA s.9(6) & Reassignment audit trail, separate **Individual Suspect Verdicts** vs. **Whole-Case Judicial Disposition** UI, immutable judicial orders history, guarded `<CasePoBanner>`, clean Urdu RTL & mobile (`390×844`) responsive layout. |
| `report_app/client/src/pages/Dashboard.jsx` | Fixed runtime crash (`ReferenceError: hasAny is not defined` on SDPO/DSP/SP/DIG dashboards); added prosecutor assignment ownership check, PCPSA s.9(6) fields, and DDPP Reassign modal. |
| `report_app/client/src/App.jsx`, `Login.jsx`, `locales/ur.js` | Displayed independent Public Prosecution Service topbar identity (`station_name = NULL`), fixed duplicate `ASP ASP` rank prefix, updated login copy for Punjab Police & Public Prosecution Service, and added Urdu translations for new dossier controls. |
| `report_app/check_roles.js` & `check_compliance.js` | Expanded RBAC matrix to **24 accounts / 384 checks** (adding `ddpp.lahore` & `adpp.cantt` cross-division guard) and extended compliance E2E suite to **33 checks** (`9.1–9.7`). |
| `sql/06_tests/*.sql` | Aligned all legacy suites (`test_phase5/6/8/10/11/13/15`, `test_phase2_security`, `test_requirements_audit_1_to_5`, `test_review_duplicate_b`, `test_s5/s6/s7/s10`) so **43 / 43 SQL test suites pass cleanly** without weakening a single statutory guard. |

---

## 2. Prior Compliance Milestone Summary (`a272e12` — Preserved)
- Verified Punjab Police BPS-7..22 scales and distinct `ASP` (PSP/CSS) & `DSP` (Provincial) both at BPS-17 (`00_seed_ranks.sql`, `47_pakistan_compliance_schema.sql`, `27_seed_pakistan_compliance.sql`).
- Corrected Lahore Directory mappings across 6 Divisions, 10 official SDPO Circles, 11 representative stations (out of 84), Old vs. New Anarkali, Defence Area (A), Police Posts, and 11/11 wing-pure SHO vs. IC_INV pairs.
- Added Public Prosecutor workflow (`dbo.prosecutors`, `dbo.prosecution_reviews`), 7-stage s.173 gatekeeping (`50602–50606`), zero-section FIR block (`50601`), CrPC Second Schedule fixes (`PPC 420` bailable, `337-A(i)` vs `337-A(ii)`), 3-member Art. 18A Standing Boards, CrPC s.161 vs. s.164 authority separation (`50625`), and FR-34 status-only Citizen E-Tag tracker.
