# CaseVault — Pakistan Police (Punjab / Lahore) Legal & Organizational Compliance Reference

> **Scope Statement:** CaseVault models the criminal-case investigation lifecycle of the **Punjab Police** in **Capital City Police District Lahore** using **11 representative police stations out of approximately 84 stations** across all 6 Lahore Police Divisions. It does **not** claim nationwide statutory coverage (Sindh, KP, Balochistan, and ICT have distinct police statutes/amendments), and all demo logins, officer accounts, and citizen records are **synthetic academic datasets** created strictly for DBMS instruction and evaluation.

---

## 1. Authoritative Legal & Organizational Sources Consulted

| Source | Relevance to CaseVault | Reference URL / Citation |
| :--- | :--- | :--- |
| **Police Order, 2002** (as amended in Punjab, incl. Punjab Amendment Act XXI of 2013) | Dual-wing separation of **Operations** and **Investigation** (Art. 18), Capital City Police Officer (CCPO) structure (Art. 2(iii), Art. 14–15), and 3-tier **Change of Investigation Standing Boards** (Art. 18A). | `punjablaws.gov.pk` / `punjabpolice.gov.pk` |
| **Punjab Police Rules, 1934** (Chapters 22, 24, 25, 26) | Separation of **Rank** from **Position (Designation)**, Police Station registers (Daily Diary / Roznamcha, Register I FIR Book, Register XIX Malkhana Case Property), Moharrir, Duty Officer, Beat Officer, and Lock-Up rules. | `punjabpolice.gov.pk` |
| **Code of Criminal Procedure, 1898 (CrPC)** | s.61 (24-hour custody limit), s.154 (cognizable FIR), s.155 (non-cognizable Roznamcha & Magistrate referral), s.161 (police witness statements), s.164 (judicial confessions recorded strictly by a Magistrate), s.167 (15-day physical remand ceiling & Magistrate court orders), s.173 (14-day + 3-day interim Challan submission), s.497/498 (court bail even in non-bailable offences), **Second Schedule** (cognizable/bailable/compoundable classification). | `pakistancode.gov.pk` |
| **Pakistan Penal Code, 1860 (PPC)** | Offence definitions and statutory classification verified against CrPC Second Schedule: PPC 302, 324, 337-A(i) vs 337-A(ii), 365, 365-A, 376, 379, 380, 381-A, 392, 395, 397, 420, 457, 489-F, 504, 506, 506-II, plus Anti-Terrorism Act 1997 s.7. | `pakistancode.gov.pk` |
| **Punjab Criminal Prosecution Service (Constitution, Functions and Powers) Act, 2006 (PCPSA 2006)** | Independent **Public Prosecutor** scrutiny of s.173 police reports (s.9), 3-day statutory scrutiny window, written return for defects (s.9(5)), resubmission, and formal filing of accepted reports in competent court (s.9(4), s.10). | `ppd.punjab.gov.pk` / `punjablaws.gov.pk` |
| **Punjab Police Official Lahore Directory** | Authentic Lahore Capital City Police **6 Divisions → Circles (SDPOs) → Police Stations** jurisdictional mapping (e.g., Gulberg in Gulberg Circle / Model Town Division; Old Anarkali in Mozang Circle / Civil Lines Division vs New Anarkali in Islampura Circle / City Division; Defence Area (A) in Defence Circle / Cantt Division; South Cantt in Cantt Circle / Cantt Division). | `https://www.punjabpolice.gov.pk/LahoreDirectory` |
| **Punjab Police Rank & Pay Scale Notifications** | Revised Punjab Police Basic Pay Scales (BPS): Constable **BPS-7**, Head Constable **BPS-9**, ASI **BPS-11**, SI **BPS-14**, Inspector **BPS-16**, distinct **ASP** (PSP/CSS) & **DSP** (Provincial/Promotee) at **BPS-17**, SP **BPS-18**, SSP **BPS-19**, DIG **BPS-20**, Addl IG **BPS-21**, IGP/PPO **BPS-22**. | `https://punjabpolice.gov.pk/` |

---

## 2. Authentic Lahore District Hierarchy & Directory Mapping

Capital City Police Lahore spans **1,772 km²** under the **Capital City Police Officer (CCPO Lahore)**, exercising District and Regional command beneath the **Inspector General of Police Punjab (IGP / PPO)** at **Central Police Office (CPO) Mall Road, Lahore**. Lahore is divided into **6 Police Divisions**, each split into Operations and Investigation wings, covering approximately **84 police stations** across its sub-divisions (circles). CaseVault seeds **11 representative stations** across **10 official circles** and **5 Police Posts (Chaukis)**, with metadata on `dbo.districts` (`is_capital_city = 1`, `total_stations_in_district = 84`) so no report or dashboard ever implies that Lahore consists of only 11 stations.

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
| 8 | **South Cantt Police Station** | Cantt Circle | Cantt Division | Inspector Mazhar Iqbal (`#41`) | SI Yasir Arafat (`#42`, Addl Charge) |
| 9 | **Ravi Road Police Station** | Shafiqabad Circle | City Division | Inspector Tanveer Ahmed (`#45`) | SI Waqas Bhatti (`#46`, Addl Charge) |
| 10 | **Township Police Station** | Township Circle | Saddar Division | Inspector Atif Majeed (`#49`) | SI Danish Raza (`#50`, Addl Charge) |
| 11 | **Old Anarkali Police Station** | Mozang Circle | Civil Lines Division | Inspector Kamran Akram (`#75`) | SI Sadia Parveen (`#76`, Addl Charge) |

### Seeded Police Posts (Chaukis — `dbo.police_posts`)
1. Liberty Market Police Post (Chauki) — under Gulberg PS
2. Barkat Market Police Post (Chauki) — under Gulberg PS
3. Model Town Link Road Police Post — under Model Town PS
4. DHA Phase-5 Commercial Police Post — under Defence Area (A) PS
5. Jain Mandir / Mall Road Police Post — under Old Anarkali PS

---

## 3. Ranks, Cadres, Typical Workplaces & Non-Uniform Staffing

CaseVault strictly separates **Rank** (`dbo.ranks`), **Wing** (`officers.wing`), **Position/Designation** (`dbo.designations` + `dbo.officer_designations`), **Geographic Scope** (`beat_area`, `station`, `sub_division`, `division`, `district`, `province`), and **Application Permissions** (`dbo.permissions` + `dbo.designation_permissions`).

| `rank_id` | Rank | Code | Level | BPS | Gazetted | Cadre | Typical Office / Workplace |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 1 | Constable | `CONST` | 1 | **7** | No | Lower Subordinate | Police Station Beat / Front Desk / Police Post (Chauki) |
| 2 | Head Constable | `HC` | 2 | **9** | No | Lower Subordinate | Station Moharrir Desk / Lock-Up / Shift Duty Officer |
| 3 | Assistant Sub-Inspector | `ASI` | 3 | **11** | No | Upper Subordinate | Station Investigation Room / Police Post In-Charge |
| 4 | Sub-Inspector | `SI` | 4 | **14** | No | Upper Subordinate | Station Investigation Branch (Serious Crime IO / Acting IC Inv) |
| 5 | Inspector | `INSP` | 5 | **16** | No | Upper Subordinate | Police Station SHO Office (Ops) / In-Charge Investigation Office |
| 6 | Deputy Superintendent of Police | `DSP` | 6 | **17** | **Yes** | Provincial / Promotee Gazetted | SDPO Circle Office (separate from thana) / Circle Investigation Office |
| 12 | Assistant Superintendent of Police | `ASP` | 6 | **17** | **Yes** | PSP / CSS Gazetted | SDPO Circle Office (equivalent seniority to DSP at level 6, BPS-17) |
| 7 | Superintendent of Police | `SP` | 7 | **18** | **Yes** | PSP / Gazetted | Divisional HQ (SP Operations / SP Investigation) / DPO |
| 8 | Senior Superintendent of Police | `SSP` | 8 | **19** | **Yes** | PSP / Gazetted | District HQ (SSP Operations / SSP Investigation / CTO) |
| 9 | Deputy Inspector General | `DIG` | 9 | **20** | **Yes** | PSP / Senior Gazetted | Capital City Wing HQ (DIG Operations / DIG Investigation) / RPO |
| 10 | Additional Inspector General | `ADDL_IG` | 10 | **21** | **Yes** | PSP / Senior Gazetted | Capital City Police HQ (CCPO Lahore) / CPO Branch Chief |
| 11 | Inspector General of Police | `IG` | 11 | **22** | **Yes** | PSP / Provincial Chief | Central Police Office (CPO), Mall Road, Lahore (IGP / PPO) |

**Staffing & Posting Realism:**
- Police stations do **not** have uniform headcounts (e.g., flagship Gulberg PS has dedicated Front Desk, Duty Officer, Custody Duty Officer, two disjoint Beat Officers, Moharrir, Evidence Custodian, SHO, IC Investigation, and multiple IOs; smaller stations combine posts via `officer_designations.is_additional_charge = 1` or multi-position assignments like `clerk.gulberg` holding both `FDO` and `MOHARRIR`).
- **SDPOs (ASP/DSP) do not reside inside a police station** — they operate out of dedicated **SDPO Circle Offices** (`sub_divisions.sdpo_office_address`) overseeing multiple stations in their circle.
- Historical postings are never deleted (`trg_officer_designations_block_delete`, `50350`), preserving `from_date`, `to_date`, `is_current`, and `is_additional_charge`.

---

## 4. Complete 7-Stage Criminal Case & Public Prosecution Workflow

```
1. Complaint Intake (FDO / DO / Moharrir) -> sp_report_incident + Complaint E-Tag (6-digit salted PIN)
   ↓
2. SHO Legal Classification (CrPC s.154 vs s.155) -> sp_review_incident
   • Cognizable section(s) REQUIRED (zero-section FIR blocked: 50601; non-cognizable-only blocked: 50222)
   • Non-cognizable -> Daily Register (Roznamcha, CrPC s.155) + Magistrate referral
   • Delay explanation captured on firs.delay_reason
   ↓
3. Investigation Wing Execution (Police Order 2002 Art. 18)
   • In-Charge Investigation assigns IO (ASI+ normal, SI+ serious, Insp+/JIT Murder)
   • Assigned IO records case diary, s.161 statements (Police IO), attaches certified s.164 Judicial
     Magistrate confessions (with magistrate_order_ref), collects evidence -> Malkhana -> PFSA lab,
     issues summons, arrests suspects (24h s.61 clock), obtains Magistrate physical remand (<=15d s.167,
     mandatory court_order_no + court/Magistrate: 50610), records per-suspect bail in bail_records
   ↓
4. Internal 4-Tier Police Final Report (CrPC s.173 — Complete / Interim / Supplementary)
   Stage 1: Assigned IO prepares (sp_prepare_final_report)
   Stage 2: In-Charge Investigation forwards (sp_forward_final_report; self-forward blocked: 50358)
   Stage 3: DSP Investigation / SP Investigation reviews (sp_check_final_report; skip-forward blocked: 50602)
   Stage 4: SP Investigation / DIG Investigation approves (sp_approve_final_report; self-approve blocked: 50369)
   ↓
5. Independent Public Prosecutor Scrutiny (PCPSA 2006 s.9 & s.10)
   Stage 5: Investigation Wing submits approved report to ADPP/DDPP (sp_submit_to_prosecution; skip-approval blocked: 50603)
            -> 3-day statutory scrutiny deadline computed automatically (prosecution_reviews.scrutiny_due_at)
            -> Prosecutor (ADPP/DDPP) either:
               (a) Returns for Correction with written defects (PCPSA s.9(5)) -> IO/IC_INV resubmits (Cycle N+1)
               (b) Accepts for Filing (sp_prosecutor_review_report; non-prosecutor blocked: 50604)
   ↓
6. Formal Court Filing (PCPSA 2006 s.9(4))
   Stage 6: Public Prosecutor formally files accepted report in competent court with court_filing_no
            (sp_file_report_in_court) -> sets final_reports.court_submitted_at (TRUE CrPC s.173 SLA anchor!)
   ↓
7. Judicial Outcome & Certified Court Disposition
   Stage 7: Magistrate order recorded (sp_record_magistrate_decision; bypass before filing blocked: 50606)
            Trial / Verdict recorded ONLY via sp_record_judicial_disposition (Under Trial, Cancelled by Magistrate,
            Acquitted, Convicted, Disposed by Court — blocked on sp_change_case_status with 50621!)
```

---

## 5. Key Legal Compliance Corrections Implemented

1. **CrPC Second Schedule Accuracy:** Fixed `PPC 420` (Cheating) to **Cognizable & Bailable**; split generic `PPC 337-A` into `PPC 337-A(i)` (Shajjah-i-khafifah: **Non-cognizable, Bailable**) and `PPC 337-A(ii)` (Shajjah-i-mudihah: **Cognizable, Non-bailable**); added `PPC 395`, `PPC 365-A`, `PPC 506-II` with `is_compoundable` and `schedule_note`, and mapped all new sections to English/Roman-Urdu AI assistant keywords. Non-bailable offences explicitly note that courts may still grant bail under CrPC s.497/498.
2. **CrPC s.61 & s.167 Custody & Remand Integrity:** `sp_grant_remand` and `trg_custody_remands_rules` reject any remand missing Magistrate/Court identification OR `court_order_no` (`50610`). Police lock-up entries store `lockup_register_no`; judicial custody transfers store `judicial_prison_name`, `jail_warrant_no`, and `release_type`.
3. **Multi-Suspect Status Separation:** Setting whole-case status to `Bail Granted` or `Bail Rejected` is blocked at both procedure and trigger levels (`50620`). Individual suspect custody (`custody_state`), bail (`bail_state`), and judicial verdicts (`judicial_outcome`) are tracked per suspect on `suspect_details`, `custody_records`, and `bail_records`.
4. **Authentic Capital City Lahore Article 18A Standing Boards:** Modeled 3 standing boards in `dbo.transfer_standing_boards` with 3 distinct sitting officers (`chairperson`, `member_1`, `member_2`) separate from the Competent Final Decision Authority:
   - **Tier 1 — District Standing Board** (SP Chair + 2 DSPs, 7-day statutory window) → Final Speaking Order by **Head of District Investigation Branch (`DIG_INV`)**.
   - **Tier 2 — Regional / Capital Standing Board** (SP/SSP Chair + 2 SPs, 7-day window) → Final Speaking Order by **CCPO Lahore (`CPO`, exercising RPO powers under Art. 2(iii))**.
   - **Tier 3 — Provincial Standing Review Board** (DIG Chair + 2 SP+ members, 30-day window) → Final Speaking Order by **IGP Punjab (`IGP`)**.
   - Enforces board recommendation before decision (`50615`), escalation based on previous application decisions (including rejections!), incoming IO rank ≥ outgoing IO rank (`50616`), and no self-approval (`50413`).
5. **True CrPC s.173 Challan SLA:** `v_challan_sla_scorecard` and `v_system_flags` (`OVERDUE_CHALLAN`) now measure compliance strictly against actual **`court_submitted_at`** (set only when the Public Prosecutor files in court), NOT `prepared_at`. Interim and Supplementary reports preserve prior history (`is_current = 0`).
6. **CrPC s.161 vs s.164 Statement Attribution:** `statements.recorded_by_authority` and trigger `trg_statements_authority_separation` (`50625`) ensure police entries are attributed to `'Police IO (CrPC s.161)'`, while s.164 confessions are strictly attributed to `'Judicial Magistrate (CrPC s.164)'` with `magistrate_order_ref` and `logged_by_officer_id` recording which officer uploaded the certified judicial copy.

---

## 6. Statutory Requirements vs. Departmental Practice vs. Academic Simplifications

| Category | Examples in CaseVault |
| :--- | :--- |
| **Statutory Requirements (Non-Negotiable Law)** | 24-hour custody limit (CrPC s.61); 15-day physical remand maximum with Magistrate order (CrPC s.167); cognizable legal section required for FIR (CrPC s.154); non-cognizable Roznamcha referral (CrPC s.155); s.164 confessions recorded only by a Magistrate; 14-day + 3-day interim Challan SLA (CrPC s.173); Public Prosecutor scrutiny & 3-day return/filing workflow (PCPSA 2006 s.9–10); dual Operations/Investigation wing separation (Police Order 2002 Art. 18); 3-tier Article 18A Standing Boards & incoming IO rank parity. |
| **Departmental Practice (Punjab Police SOPs)** | In-Charge Investigation as primary station owner of IO assignment & Challan forwarding (SHO retaining assignment override); Inspector+ / JIT requirement on Murder (PPC 302); SI+ requirement on serious categories (Kidnapping, Terrorism, Sexual Offences); PFSA sealed-parcel lab tracking; Citizen E-Tag receipt with 6-digit PIN; Operations command receiving case summaries only (`v_case_summary`). |
| **Academic Simplifications (Honest Scope)** | 11 representative Lahore stations seeded out of ~84 total; synthetic officer, prosecutor, and citizen records (not live HRMIS/NADRA feeds); deterministic offline English/Roman-Urdu keyword recommender for PPC section suggestions (human-in-the-loop, never auto-registers); local filesystem attachment storage with SHA-256 verification instead of external object storage; application-layer session JWT + database stored-procedure RBAC without SQL Server Row-Level Security (RLS) policies on raw `SELECT` grants. |
