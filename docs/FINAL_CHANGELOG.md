# CaseVault — Final Pakistan Compliance Changelog (`fix/final-pakistan-compliance`)

All changes below were developed, tested against a clean disposable SQL Server database (`casevault_test`), and verified across SQL, Express API, and React production builds without modifying the user's live `casevault` database or untracked presentation assets.

---

## 1. New SQL Schema, Seed, Logic & Test Files Added

| File | Purpose |
| :--- | :--- |
| `sql/01_schema/47_pakistan_compliance_schema.sql` | Distinct `ASP`/`DSP` rank support (`cadre`), `districts` metadata (`is_capital_city`, `total_stations_in_district`), `officer_designations.is_additional_charge`, `dbo.police_posts`, `dbo.prosecutors`, `dbo.prosecution_reviews` (3-day persisted `scrutiny_due_at`, filtered unique open index), `dbo.transfer_standing_boards`, `final_reports` 7-stage & `report_stage` columns, `legal_sections` `is_compoundable`/`schedule_note`, `custody_records`/`custody_remands`/`bail_records` attribution & jail columns, `suspect_details` per-suspect states, `cases` judicial disposition fields, `statements` s.161 vs s.164 attribution fields. |
| `sql/02_seed/27_seed_pakistan_compliance.sql` | Distinct `ASP` rank (BPS-17, level 6) + rank cadres; official Punjab Police Lahore Directory mappings (10 Circles, 11 representative stations of 84, Old vs New Anarkali, Defence Area (A), South Cantt, Gulberg → Model Town Div); 5 Police Posts; distinct Investigation-Wing SI/Inspector IC_INVs across all 11 stations; synthetic officers 72–82 & logins (`adpp.lahore`, `ddpp.lahore`, `sdpo.gulberg`, `dsp.inv.gulberg`, `sp.inv.cantt`, `sp.ops.cantt`, `sho.oldanarkali`, etc.); `PROSECUTOR` role/designation/permissions; CrPC Second Schedule fixes (`PPC 420` bailable, `337-A(i)` vs `337-A(ii)`, `506-II`, `395`, `365-A` + English/Roman-Urdu keywords); case statuses 20–27; 3 Capital City Lahore Art. 18A Standing Boards; full compliance backfill of legacy seed rows. |
| `sql/03_logic/procedures_prosecution_b.sql` | `sp_submit_to_prosecution`, `sp_prosecutor_review_report`, `sp_resubmit_to_prosecution`, `sp_file_report_in_court`, `sp_record_judicial_disposition` (error range `50603–50625`). |
| `sql/03_logic/triggers_pakistan_compliance.sql` | `trg_prosecution_reviews_no_delete` (`50609`), `trg_prosecution_reviews_rules` (`50608`), `trg_transfer_boards_no_delete` (`50619`), `trg_statements_authority_separation` (`50625`), `trg_cases_compliance_guards` (`50620`/`50621`), plus JSON audit detail triggers on `prosecution_reviews` & `investigation_transfers`. |
| `sql/06_tests/test_phase15_pakistan_compliance.sql` | 34-assertion positive & negative compliance verification suite covering every legal, jurisdictional, workflow, and trigger rule introduced on this branch. |
| `report_app/check_compliance.js` | 26-assertion end-to-end HTTP API compliance test suite (0-section FIR block, verified remand guard, bail/verdict status guards, 2-step Art. 18A Standing Board flow, complete 7-stage s.173 + Public Prosecutor Return → Resubmit → Accept → File → Magistrate → Judicial Disposition cycle, FR-34 E-Tag status-only check). |

---

## 2. Modified SQL Files

| File | Summary of Changes |
| :--- | :--- |
| `build_all.sql` | Registered `47_pakistan_compliance_schema.sql`, `27_seed_pakistan_compliance.sql`, `procedures_prosecution_b.sql`, and `triggers_pakistan_compliance.sql` in dependency order. |
| `sql/02_seed/00_seed_ranks.sql` | Updated Punjab Police pay scales to current BPS-7 (Constable), BPS-9 (Head Constable), BPS-11 (ASI), BPS-14 (SI), BPS-16 (Inspector), BPS-17 (DSP/ASP). |
| `sql/03_logic/procedures_b.sql` | `sp_review_incident`: blocked zero-section FIR registration (`50601`) and persisted `@delay_reason`; `sp_change_case_status`: blocked whole-case Bail status (`50620`), blocked judicial verdicts (`50621`), enforced approved+filed final report & Magistrate acceptance for closure, allowed transitions involving statuses `18–27`. |
| `sql/03_logic/procedures_final_reports_b.sql` | Enforced strict 7-stage sequential gatekeeping (`50602` check-without-forward, `50606` magistrate-without-approval-and-court-filing), added `@report_stage` (`Complete`/`Interim`/`Supplementary`) with history preservation, removed stale SHO/SDPO wording. |
| `sql/03_logic/procedures_custody_b.sql` | `sp_grant_remand`: enforced mandatory Magistrate/Court AND `court_order_no` (`50610`); `sp_start_custody` & `sp_end_custody`: stored lock-up ref, prison name, jail warrant no, release type, and synced `suspect_details.custody_state`. |
| `sql/03_logic/procedures_pakistan_b.sql` | Extended bail application & decision procedures with `court_order_no`, `surety_amount`, `judge_name`, syncing `suspect_details.bail_state` independently from case status. |
| `sql/03_logic/procedures_fyp_b.sql` | Rebuilt Article 18A procedures around 3-member `transfer_standing_boards`, added `sp_record_board_recommendation`, enforced board recommendation before decision (`50615`), Capital City Competent Authorities (`DIG_INV`, `CPO`, `IGP`), previous-decision escalation (including rejections), and incoming IO rank ≥ outgoing IO rank (`50616`). |
| `sql/03_logic/triggers_b.sql` | Updated `trg_cases_status_transition` to allow legal transitions into prosecution and judicial statuses (`18–27`). |
| `sql/03_logic/triggers_custody.sql` | Enforced mandatory Magistrate/Court AND `court_order_no` (`50610`) directly at table trigger level on `custody_remands`. |
| `sql/03_logic/triggers_final_reports.sql` | Enforced 7-stage sequential integrity & immutability directly on `final_reports` (`50602`/`50603`/`50605`/`50606`). |
| `sql/03_logic/views_fyp_b.sql` | Trimmed `v_citizen_case_tracker` to 6 FR-34 status-only columns; updated `v_investigation_transfers` with board columns; fixed `v_challan_sla_scorecard` to compute SLA strictly from `court_submitted_at` with ASCII labels; added `v_prosecution_queue`. |
| `sql/03_logic/views_final_reports_b.sql` | Exposed full 7-stage report lifecycle state with ASCII labels, prosecutor details, and filing references. |
| `sql/03_logic/views_fyp_hierarchy_b.sql` | Updated `v_lahore_command_hierarchy` and related hierarchy views for 10 circles, 11 stations, and `total_stations_in_district`. |
| `sql/03_logic/views_pakistan_b.sql` | Updated `OVERDUE_CHALLAN` to anchor on `court_submitted_at`, added `PROSECUTION_OVERDUE` and `ART18A_OVERDUE` advisory flags. |
| `sql/03_logic/views_custody_b.sql` | Exposed lock-up register, remand court order ref, prison, jail warrant, and release type columns. |
| `sql/05_security/grants_cv_app.sql` | Granted least-privilege `SELECT`/`EXECUTE` to `r_app` on new tables (`police_posts`, `prosecutors`, `prosecution_reviews`, `transfer_standing_boards`), views (`v_prosecution_queue`), and procedures (`sp_submit_to_prosecution`, `sp_prosecutor_review_report`, `sp_resubmit_to_prosecution`, `sp_file_report_in_court`, `sp_record_judicial_disposition`, `sp_record_board_recommendation`). |

### Member C Files Adjusted (Minimal & Strictly Documented)
| File | Why Adjustment Was Required |
| :--- | :--- |
| `sql/03_logic/procedures_c.sql` | Extended `sp_record_statement` with optional `@magistrate_order_ref` and automatic `recorded_by_authority` (`'Police IO (CrPC s.161)'` vs `'Judicial Magistrate (CrPC s.164)'`) + `logged_by_officer_id` so judicial s.164 confessions are never misattributed to police officers. All existing callers remain 100% backward compatible. |
| `sql/06_tests/test_s10_close_case_c.sql` | Updated Case 6 (New Anarkali PS, City Division) closure test to use in-scope `SHO New Anarkali (23)` instead of Model Town Division's `SP (5)`, and execute the lawful 7-stage s.173 + Public Prosecutor filing chain before closing Case 6. |

### Legacy SQL Tests Updated to Match Authentic Rules (Zero Rules Weakened)
- `test_phase1_ranks.sql`, `test_phase3_fir_review_b.sql`, `test_phase4_summons_b.sql`, `test_phase5_custody_b.sql`, `test_phase6_final_reports_b.sql`, `test_phase8_court_b.sql`, `test_phase10_pakistan_b.sql`, `test_phase11_permissions_b.sql`, `test_phase12_fyp_hierarchy_b.sql`, `test_phase13_fyp_b.sql`, `test_phase1_permissions.sql`, `test_phase3_schema.sql`, `test_requirements_audit_1_to_5.sql`, `test_station_correction_b.sql`, `test_change_status_b.sql`.

---

## 3. Express API & React Frontend Changes

| File | Summary of Changes |
| :--- | :--- |
| `report_app/api.js` | Added Prosecutor endpoints (`/prosecutors`, `/prosecution/queue`, `/final-reports/:id/submit-prosecution`, `/prosecution/:reviewId/review`, `/final-reports/:id/resubmit-prosecution`, `/final-reports/:id/file-court`), Judicial Disposition endpoint (`/cases/:id/judicial-disposition`), returned `code: 50601` on 0-section FIR pre-check, wired new custody/remand/bail/statement/hierarchy/police-post/prosecutor fields across routes. |
| `report_app/routes_fyp_b.js` | Added `GET /api/transfers/boards` and `POST /api/transfers/:id/recommend`; updated `getHeaderAndEtag` for FR-34 6-column `v_citizen_case_tracker`. |
| `report_app/check_api.js` & `report_app/check_roles.js` | Updated station counts (`11`), added `sdpo.gulberg` and `adpp.lahore` role matrices, aligned Division/Circle scope guards with official Lahore Directory (`360/360` checks across `22` accounts). |
| `report_app/client/src/App.jsx` & `Login.jsx` | Added Public Prosecutor (`PROSECUTOR`) dashboard header/wing badge and updated synthetic demo login reference list. |
| `report_app/client/src/pages/Dashboard.jsx` | Built complete **Public Prosecutor Dashboard** (3-day scrutiny queue, Return/Accept/File modals), upgraded **Article 18A Standing Board** UI to 2-step Board Recommendation → Competent Authority Order, updated Challan SLA labels, fixed missing `PfsaQueue` and `PrintDocuments` runtime imports. |
| `report_app/client/src/pages/CaseDetail.jsx` | Added 7-stage s.173 + Public Prosecutor scrutiny trail & actions, **Judicial Disposition** card & modal, per-suspect independent `custody_state`/`bail_state`/`judicial_outcome` display, mandatory remand `court_order_no`, jail/release exit inputs, bail order/surety/judge fields, s.161 vs Judicial Magistrate s.164 attribution badges, and 2-step Art. 18A board workflow. |
| `report_app/client/src/pages/Hierarchy.jsx` | Displayed 11-of-84 representative Lahore disclaimer, 10 official circles, Police Posts (Chaukis) table, and 12 ranks with distinct ASP/DSP BPS-17 & cadre column. |
| `report_app/client/src/pages/Incidents.jsx` | Added FIR delay explanation input, cognizable section guard, and PIN-only receipt confirmation text. |
| `report_app/client/src/PrintDocuments.jsx`, `locales/ur.js`, `styles.css` | Updated printable 7-stage Challan cover sheet, added Urdu translations for new compliance labels, fixed `.cv-dossier-panel` CSS animation fill-mode to prevent fixed modal clipping. |

---

## 4. Documentation Created & Updated

- **Created:** `docs/PAKISTAN_POLICE_COMPLIANCE.md`, `docs/FINAL_EVALUATION_REPORT.md`, `docs/VIVA_PREPARATION.md`, `docs/DEMO_SCRIPT.md`, `docs/TEST_VERIFICATION_REPORT.md`, `docs/FINAL_CHANGELOG.md`.
- **Updated:** `docs/police_hierarchy.md`, `docs/case_workflow.md`, `docs/test_order.md`, `docs/seed_counts.md`.
