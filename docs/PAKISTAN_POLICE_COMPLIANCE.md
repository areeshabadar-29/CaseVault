# CaseVault — Pakistan Police (Punjab / Lahore) Legal & Organizational Compliance Reference

> **Scope Statement:** CaseVault models the criminal-case investigation lifecycle of the **Punjab Police** in **Capital City Police District Lahore** using **11 representative police stations out of approximately 84 stations** across all 6 Lahore Police Divisions, alongside the independent **Punjab Public Prosecution Service**. It does **not** claim nationwide statutory coverage (Sindh, KP, Balochistan, and ICT have distinct police laws/amendments), does **not** connect to live court or NADRA registries (all order references and identities are synthetic academic records), and clearly separates statutory law, departmental SOPs, and academic simplifications.

---

## 1. Authoritative Legal & Organizational Sources Consulted

| Source | Relevance to CaseVault | Official Source |
| :--- | :--- | :--- |
| **Police Order, 2002** (as amended in Punjab, incl. Punjab Amendment Act XXI of 2013) | Dual-wing separation of **Operations** and **Investigation** (Art. 18), Capital City Police Officer (CCPO) RPO-equivalent command (Art. 2(iii), Art. 14–15), and 3-tier **Change of Investigation Standing Boards** (Art. 18A: 7 working days for Tiers 1–2, 30 days for Tier 3). | https://punjablaws.gov.pk/ · https://punjabpolice.gov.pk/ |
| **Punjab Police Rules, 1934** (Chapters 22, 24, 25, 26) | Separation of **Rank** from **Position (Designation)**, Police Station registers (Daily Diary / Roznamcha, Register I FIR Book, Register XIX Malkhana Case Property), Moharrir, Duty Officer, Beat Officer, and Lock-Up rules. | https://punjabpolice.gov.pk/ |
| **Code of Criminal Procedure, 1898 (CrPC)** | s.61 (24-hour custody limit), s.154 (cognizable FIR), s.155 (non-cognizable Roznamcha & Magistrate referral), s.161 (police statements), s.164 (judicial confessions recorded strictly by a Magistrate), s.167 (15-day physical remand ceiling & Magistrate court orders), s.173 (14-day complete + 3-day interim Challan submission), s.497/498 (court bail even in non-bailable offences), **Second Schedule** (cognizable/bailable/compoundable classification). | https://pakistancode.gov.pk/ |
| **Pakistan Penal Code, 1860 (PPC)** | Offence definitions and statutory classification verified against CrPC Second Schedule: PPC 302, 324, 337-A(i) vs 337-A(ii), 365, 365-A, 376, 379, 380, 381-A, 392, 395, 397, 420, 457, 489-F, 504, 506, 506-II, plus Anti-Terrorism Act 1997 s.7. | https://pakistancode.gov.pk/ |
| **Punjab Criminal Prosecution Service (Constitution, Functions and Powers) Act, 2006 (PCPSA 2006)** | Independent **Public Prosecutor** scrutiny of s.173 police reports (s.9), 3-day statutory scrutiny window, written return for defects (s.9(5)), **mandatory interim-report delay evaluation & trial postponement/commencement recommendation (s.9(6))**, and formal filing of accepted reports in competent court (s.9(4), s.10). | https://ppd.punjab.gov.pk/ · https://punjablaws.gov.pk/ |
| **Punjab Police Lahore Directory & Lahore Police Annual Report 2024–25** | Authentic Lahore Capital City Police **6 Divisions → 10 SDPO Circles → 11 representative Police Stations** jurisdictional mapping, including explicit reconciliation of **South Cantt Police Station → Barki Circle (Cantt Division)** per the 2024–25 report. | https://www.punjabpolice.gov.pk/LahoreDirectory |
| **Punjab Police Rank & Pay Scale Notifications** | Revised Punjab Police Basic Pay Scales (BPS): Constable **BPS-7**, Head Constable **BPS-9**, ASI **BPS-11**, SI **BPS-14**, Inspector **BPS-16**, distinct **ASP** (PSP/CSS) & **DSP** (Provincial/Promotee) at **BPS-17**, SP **BPS-18**, SSP **BPS-19**, DIG **BPS-20**, Addl IG **BPS-21**, IGP/PPO **BPS-22**. | https://punjabpolice.gov.pk/ |

---

## 2. Authentic Lahore District Hierarchy & Source Reconciliation

Capital City Police Lahore spans **1,772 km²** under the **Capital City Police Officer (CCPO Lahore)**, exercising District and Regional command beneath the **Inspector General of Police Punjab (IGP / PPO)** at **Central Police Office (CPO) Mall Road, Lahore**. Lahore comprises **6 Police Divisions**, each split into Operations and Investigation wings, covering approximately **84 police stations** across its sub-divisions (circles). CaseVault seeds **11 representative stations** across **10 official circles** and **6 Police Posts (Chaukis)**, storing `districts.total_stations_in_district = 84` so no dashboard or report implies that Lahore has only 11 stations.

### Source Reconciliation Note — South Cantt Police Station
- Older static pages on `punjabpolice.gov.pk/LahoreDirectory` grouped South Cantt under Sarwar Road / generic Cantt Circle.
- The **official Lahore Police Annual Report 2024–25** maps **South Cantt Police Station** under **Barki Circle (Cantt Division)**.
- **Implemented Decision (`28_seed_final_compliance.sql`):** CaseVault follows the newer **2024–25 Lahore Police structure**, mapping `South Cantt Police Station` (`station_id = 8`) to **`Barki Circle`** (`sub_division_id = 2`, Cantt Division) with subordinate **`Walton / Nadirabad Police Post (Chauki)`**, and documents both references transparently.

### Verified Division → Circle → Representative Police Station Mapping

| Station ID | Representative Police Station | Official Circle (Sub-Division) | Official Lahore Division | Operations SHO (Inspector) | Investigation IC_INV (SI / Inspector) |
| :---: | :--- | :--- | :--- | :--- | :--- |
| 1 | **Gulberg Police Station** | Gulberg Circle | Model Town Division | Inspector Tariq Mahmood (`#1`) | Inspector Adeel Akram (`#64`) |
| 2 | **Model Town Police Station** | Model Town Circle | Model Town Division | Inspector Naveed Akram (`#21`) | Inspector Usman Ghani (`#69`) |
| 3 | **New Anarkali Police Station** | Islampura Circle | City Division | Inspector Rashid Minhas (`#23`) | Inspector Faisal Mehmood (`#70`) |
| 4 | **Defence Area (A) Police Station** | Defence Circle | Cantt Division | Inspector Sohail Abbas (`#25`) | SI Hamza Gillani (`#26`) |
| 5 | **Johar Town Police Station** | Township Circle | Saddar Division | Inspector Nasir Javed (`#29`) | SI Adeel Shoukat (`#30`, Addl Charge) |
| 6 | **Iqbal Town Police Station** | Muslim Town Circle | Iqbal Town Division | Inspector Khalid Pervaiz (`#33`) | SI Faisal Nadeem (`#34`, Addl Charge) |
| 7 | **Shalimar Police Station** | Gujjarpura Circle | Civil Lines Division | Inspector Ghulam Mustafa (`#37`) | SI Shakeel Ahmed (`#38`, Addl Charge) |
| 8 | **South Cantt Police Station** | **Barki Circle** *(2024–25)* | Cantt Division | Inspector Mazhar Iqbal (`#41`) | SI Yasir Arafat (`#42`, Addl Charge) |
| 9 | **Ravi Road Police Station** | Shafiqabad Circle | City Division | Inspector Tanveer Ahmed (`#45`) | SI Waqas Bhatti (`#46`, Addl Charge) |
| 10 | **Township Police Station** | Township Circle | Saddar Division | Inspector Atif Majeed (`#49`) | SI Danish Raza (`#50`, Addl Charge) |
| 11 | **Old Anarkali Police Station** | Mozang Circle | Civil Lines Division | Inspector Kamran Akram (`#75`) | SI Sadia Parveen (`#76`, Addl Charge) |

### Seeded Police Posts (Chaukis — `dbo.police_posts` — 6 Rows)
1. Liberty Market Police Post (Chauki) — under Gulberg PS
2. Barkat Market Police Post (Chauki) — under Gulberg PS
3. Model Town Link Road Police Post — under Model Town PS
4. DHA Phase-5 Commercial Police Post — under Defence Area (A) PS
5. Jain Mandir / Mall Road Police Post — under Old Anarkali PS
6. Walton / Nadirabad Police Post (Chauki) — under South Cantt PS (Barki Circle)

---

## 3. Ranks, Cadres, Typical Workplaces & Independent Public Prosecution Service

CaseVault strictly separates **Rank** (`dbo.ranks`), **Wing** (`officers.wing`), **Position/Designation** (`dbo.designations` + `dbo.officer_designations`), **Geographic Scope**, and **Application Permissions**.

| `rank_id` | Rank | Code | Level | BPS | Gazetted | Cadre | Typical Office / Workplace |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 1 | Constable | `CONST` | 1 | **7** | No | Lower Subordinate | Police Station Beat / Front Desk / Police Post (Chauki) |
| 2 | Head Constable | `HC` | 2 | **9** | No | Lower Subordinate | Station Moharrir Desk / Lock-Up / Shift Duty Officer |
| 3 | Assistant Sub-Inspector | `ASI` | 3 | **11** | No | Upper Subordinate | Station Investigation Room / Police Post In-Charge |
| 4 | Sub-Inspector | `SI` | 4 | **14** | No | Upper Subordinate | Station Investigation Branch (Serious Crime IO / Acting IC Inv) |
| 5 | Inspector | `INSP` | 5 | **16** | No | Upper Subordinate | Police Station SHO Office (Ops) / In-Charge Investigation Office |
| 6 | Deputy Superintendent of Police | `DSP` | 6 | **17** | **Yes** | Provincial / Promotee | SDPO Circle Office (separate from thana) / Circle Investigation Office |
| 12 | Assistant Superintendent of Police | `ASP` | 6 | **17** | **Yes** | PSP / CSS Gazetted | SDPO Circle Office (equivalent seniority to DSP at level 6, BPS-17) |
| 7 | Superintendent of Police | `SP` | 7 | **18** | **Yes** | PSP / Gazetted | Divisional HQ (SP Operations / SP Investigation) / DPO |
| 8 | Senior Superintendent of Police | `SSP` | 8 | **19** | **Yes** | PSP / Gazetted | District HQ (SSP Operations / SSP Investigation / CTO) |
| 9 | Deputy Inspector General | `DIG` | 9 | **20** | **Yes** | PSP / Senior Gazetted | Capital City Wing HQ (DIG Operations / DIG Investigation) / RPO |
| 10 | Additional Inspector General | `ADDL_IG` | 10 | **21** | **Yes** | PSP / Senior Gazetted | Capital City Police HQ (CCPO Lahore) / CPO Branch Chief |
| 11 | Inspector General of Police | `IG` | 11 | **22** | **Yes** | PSP / Provincial Chief | Central Police Office (CPO), Mall Road, Lahore (IGP / PPO) |

**Departmental Separation of Public Prosecutors (PCPSA 2006):**
- Under the **Punjab Criminal Prosecution Service Act, 2006**, Public Prosecutors (`ADPP`, `DDPP`, `DPP`, `PG`) belong to the **independent Public Prosecution Department**, NOT Punjab Police.
- In CaseVault, prosecutors live in `dbo.prosecutors` (`3` seeded synthetic prosecutors: Model Town Div ADPP `adpp.lahore`, Cantt Div ADPP `adpp.cantt`, and District DDPP `ddpp.lahore`), are excluded from `v_officer_directory` and police station/district headcounts, have `reports_to_officer_id = NULL`, and render in the UI strictly as **Public Prosecution Service** with prosecutor rank, court office, bar license, and `station_name = NULL`.
- *(Shared Authentication Identity Note: Internals retain a linked `officers` row with `branch = 'Prosecution'` solely to satisfy unified `user_accounts` / `SESSION_CONTEXT` foreign keys across audit triggers without duplicating the authentication stack.)*

---

## 4. Deep Legal & Integrity Controls Implemented

1. **Multi-Suspect Judicial Outcomes Separated from Whole-Case Disposal (`2.1`):**
   - `dbo.judicial_dispositions` stores an immutable append-only history of every certified court order (`disposition_scope = 'Suspect'` vs. `'Case'`).
   - Acquitting or convicting Suspect A updates ONLY Suspect A's `suspect_details.judicial_outcome` and keeps the parent case `'Under Trial'` with active IO assignments untouched while Suspect B remains pending.
   - Whole-case disposal (`Acquitted` / `Convicted` / `Disposed by Court`) is rejected (`50624`) while any named suspect remains undecided; altering an already-decided suspect's terminal verdict is blocked (`50624`); mixed-verdict cases (e.g., Suspect A Acquitted, Suspect B Convicted) reject uniform `Acquitted`/`Convicted` (`50624`) and close cleanly via `'Disposed by Court'`.
2. **Magistrate Decision & Court Order Verification (`2.2`):**
   - `sp_record_magistrate_decision`, `trg_final_reports_rules`, `sp_record_judicial_disposition`, and `trg_judicial_dispositions_rules` enforce mandatory non-empty `judicial_order_no` / `court_case_no` (`50621`/`50622`), competent court consistency (`50623`), and `decided_on / judgment_date >= court_submitted_at` (`50318`/`50623`).
   - All prosecution and court-controlled statuses (`20..27`) are blocked on `sp_change_case_status` (`50621`) so ordinary police actions can never skip prosecution or fabricate judicial outcomes.
   - *Honesty Note:* CaseVault enforces non-empty certified order numbers and logical consistency at DB + API levels, but does not verify synthetic numbers against an external live court registry (CFMIS).
3. **Public Prosecutor Scope, Ownership, Reassignment & PCPSA 2006 s.9(6) (`2.3`):**
   - District/division jurisdiction enforced on `sp_submit_to_prosecution` (`50607` — e.g., Cantt Div ADPP cannot receive a Model Town Div challan).
   - Assigned prosecutor ownership enforced on `sp_prosecutor_review_report` and `sp_file_report_in_court` (`50607` — silent takeover by another prosecutor is blocked).
   - Formal senior reassignment (`sp_reassign_prosecutor` → immutable `dbo.prosecution_reassignments`) is restricted to `DDPP`, `DPP`, `Additional Prosecutor General`, or `Prosecutor General` (`50607`) with written reason and full audit logging.
   - **PCPSA 2006 s.9(6):** Accepting an `Interim` s.173 report requires mandatory evaluation of investigation delay (`interim_delay_assessment`: `'Compelling - Postpone Trial'` vs `'Not Compelling - Commence Trial'`) and written `interim_delay_reasons` (`50604`).
4. **Article 18A Statutory Working Days, Holidays, Active Board Quorum & Wing Checks (`2.4`):**
   - Added `dbo.public_holidays` (12 seeded 2026–2027 Punjab/Pakistan holidays) and locale-independent `dbo.fn_add_working_days(@start_date, @working_days)` skipping Saturday, Sunday, and active holidays.
   - Tiers 1 & 2 (`District Standing Board` → `DIG_INV`; `Regional/Capital Standing Board` → `CCPO`) calculate **7 working days** (`deadline_unit = 'Working Days'`); Tier 3 (`Provincial Standing Review Board` → `IGP`) uses **30 calendar days**.
   - Enforces active board + active Chairperson + active quorum (`>= 2` sitting members, `50617`), Investigation Wing eligibility on incoming IO (`50618`), incoming IO rank `>=` outgoing IO rank (`50616`), conflict-of-interest checks (`50413`), and previous-decision escalation including rejections.
5. **Historical CrPC s.173 Challan SLA & System Flags Consistency (`2.5`):**
   - `v_challan_sla_scorecard` computes `first_court_submitted_at` across all non-rejected reports per case so a timely `Interim` filing within 17 days (`interim_filed_on_time = 1`, `statutory_deadline_met = 1`) is **permanently preserved** even after being superseded (`is_current = 0`) by a later `Complete` or `Supplementary` report.
   - Unfiled cases >17 days past FIR remain flagged `sla_code = 'OVERDUE'` (`is_statutorily_overdue = 1`) **regardless of current review stage** (`Under Scrutiny` / `Returned for Correction`), keeping Dashboard SLA and `v_system_flags` (`OVERDUE_CHALLAN`) 100% aligned.
6. **CrPC s.61/167 Custody Overdue Breach Preservation & Bail Order Integrity (`2.7`):**
   - Recording a late remand, late Magistrate production, or late release after the 24-hour / remand deadline **never erases** the historical overdue breach: `custody_records.had_24h_breach`, `breach_hours`, `custody_remands.was_overdue_before_order`, and advisory flag `CUSTODY_LATE_BREACH` persist permanently.
   - `sp_grant_remand` rejects `'Judicial Remand'` (`50611`) and `order_date < arrested_at` (`50610`); `'Sent to Judicial Custody'` requires BOTH `judicial_prison_name` AND `jail_warrant_no` (`50611`); `sp_record_bail_decision` requires non-empty `court_order_no` (`50621`).

---

## 5. Statutory Requirements vs. Departmental Practice vs. Academic Simplifications

| Category | Examples in CaseVault |
| :--- | :--- |
| **Statutory Requirements (Non-Negotiable Law)** | 24-hour custody limit (CrPC s.61); 15-day physical remand maximum with Magistrate order (CrPC s.167); cognizable legal section required for FIR (CrPC s.154); non-cognizable Roznamcha referral (CrPC s.155); s.164 confessions recorded only by a Magistrate; 14-day + 3-day interim Challan SLA (CrPC s.173); Public Prosecutor scrutiny, 3-day return & s.9(6) interim delay review (PCPSA 2006 s.9–10); dual Operations/Investigation wing separation (Police Order 2002 Art. 18); 3-tier Article 18A Standing Boards (7 working days Tiers 1–2, 30 days Tier 3) & incoming IO rank parity. |
| **Departmental Practice (Punjab Police SOPs)** | In-Charge Investigation as primary station owner of IO assignment & Challan forwarding (SHO retaining assignment override); Inspector+ / JIT requirement on Murder (PPC 302); SI+ requirement on serious categories; PFSA sealed-parcel lab tracking; Citizen E-Tag receipt with 6-digit PIN; Operations command receiving case summaries only (`v_case_summary`). |
| **Academic Simplifications (Honest Scope)** | 11 representative Lahore stations seeded out of ~84 total; synthetic officer, prosecutor, citizen, and court-order records (no live NADRA/PSRMS/PFSA/CFMIS API integration); deterministic offline English/Roman-Urdu keyword recommender for PPC section suggestions; local filesystem attachment storage with SHA-256 verification; shared `officers`/`user_accounts` internal auth FK for prosecutors; SQL Server least-privilege `r_app` view/proc isolation without SQL Server Row-Level Security (`CREATE SECURITY POLICY`) on remaining read tables. |
