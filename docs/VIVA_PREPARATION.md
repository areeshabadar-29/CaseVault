# CaseVault — Viva Preparation Guide (60 Professor Questions & Answers)

> Prepared for Final DBMS Evaluation & Viva Defense. Every answer is anchored directly to the real SQL Server schema, stored procedures, triggers, views, indexes, and verified Punjab Police / Pakistani criminal procedure law implemented in CaseVault.

---

## Section A: Pakistani Police Hierarchy, Lahore Geography & Ranks (Q1–Q12)

**Q1. What is the difference between Rank and Designation (Position) in Punjab Police?**
**A:** Under **Punjab Police Rules 1934 (Chapter 22)**, **Rank** (`dbo.ranks`) is an officer's permanent service grade and pay scale (e.g., Constable BPS-7, SI BPS-14, Inspector BPS-16, DSP/ASP BPS-17), whereas **Designation / Position** (`dbo.designations` + `dbo.officer_designations`) is the functional post held at a given station, circle, division, or district (e.g., SHO, In-Charge Investigation, Moharrir, SDPO, Beat Officer). One officer can hold multiple positions (e.g., Head Constable holding both Front Desk Officer and Moharrir, or an SI holding IO plus Acting In-Charge Investigation as an additional charge), and every position enforces a `min_rank_level`.

**Q2. How are the Operations Wing and Investigation Wing separated, and under what law?**
**A:** Under **Police Order, 2002 (Article 18)**, police work is split into two independent chains of command:
- **Operations Wing** (law & order, patrol, complaint intake, s.154 FIR registration, lock-up custody): `IGP → CCPO → DIG Operations → SP Operations (Division) → SDPO (ASP/DSP Circle) → SHO (Inspector, Police Station) → DO / FDO / Moharrir / CDO / Beat Officer`.
- **Investigation Wing** (evidence, case diaries, s.161 statements, PFSA forensics, s.173 challans, JITs): `IGP → CCPO → DIG Investigation → SP Investigation (Division) → DSP Investigation (Circle) → In-Charge Investigation (Police Station) → Investigation Officer (IO)`.
CaseVault enforces this in SQL via `officers.wing`, `trg_officer_designations_wing_match` (`50501`), and `v_case_summary` (restricting Operations command at Circle/Division/District to case summaries only).

**Q3. Where does an SDPO (DSP/ASP) work — inside the police station or in a separate office?**
**A:** An SDPO does **not** sit inside a police station. The **SHO (Inspector)** commands the Police Station (Thana), whereas the **SDPO (ASP or DSP)** sits in a dedicated **SDPO Circle Office** (`sub_divisions.sdpo_office_address`) overseeing a Circle (Sub-Division) comprising multiple police stations.

**Q4. Explain the complete Punjab Police rank ladder from IGP down to Constable with BPS pay scales.**
**A:**
1. **IGP / PPO** — Level 11, **BPS-22** (Provincial Police Chief, CPO Mall Road Lahore)
2. **Addl IG** — Level 10, **BPS-21** (CCPO Lahore / Wing Chief)
3. **DIG** — Level 9, **BPS-20** (DIG Operations / DIG Investigation / RPO)
4. **SSP** — Level 8, **BPS-19** (SSP Operations / SSP Investigation / CTO)
5. **SP** — Level 7, **BPS-18** (Divisional SP Operations / SP Investigation / DPO)
6. **ASP (PSP/CSS) & DSP (Provincial/Promotee)** — Both Level 6, **BPS-17** (Gazetted boundary; SDPO / DSP Investigation)
7. **Inspector** — Level 5, **BPS-16** (SHO / In-Charge Investigation)
8. **Sub-Inspector (SI)** — Level 4, **BPS-14** (Serious Crime IO / Acting IC Inv)
9. **Assistant Sub-Inspector (ASI)** — Level 3, **BPS-11** (General Crime IO — minimum IO rank)
10. **Head Constable (HC)** — Level 2, **BPS-9** (Moharrir / Lock-Up Custody Officer / Shift Duty Officer)
11. **Constable** — Level 1, **BPS-7** (Beat Officer / Front Desk Officer / Guard)

**Q5. Why are ASP and DSP stored as two separate rows in `dbo.ranks` both at `rank_level = 6`?**
**A:** An **ASP (Assistant Superintendent of Police)** is a directly recruited CSS / Police Service of Pakistan (PSP) officer, while a **DSP (Deputy Superintendent of Police)** is promoted from Inspector or recruited via provincial service. Both hold **BPS-17** and equivalent command seniority (`rank_level = 6`, `is_gazetted = 1`) as SDPOs. We dropped the old `uq_ranks_level` unique constraint and added `ranks.cadre` so ASP and DSP are accurately represented as distinct ranks without breaking `rank_level`-based authorization.

**Q6. How large is Lahore Police District, how many Divisions and Police Stations does it actually have, and how many are seeded in CaseVault?**
**A:** Lahore District covers **1,772 km²** split into **6 Police Divisions**: Cantt (`512 km²`), Model Town (`275 km²`), City (`105 km²`), Iqbal Town (`142 km²`), Civil Lines (`118 km²`), and Saddar (`620 km²`). In reality, Capital City Police Lahore has approximately **84 police stations** (recorded in `districts.total_stations_in_district = 84`). CaseVault seeds **11 representative stations** across **10 official circles** plus **6 Police Posts (Chaukis)**, explicitly documented as a representative dataset.

**Q7. Which Division and Circle does Gulberg Police Station belong to? What about Old Anarkali vs New Anarkali, and South Cantt?**
**A:** Per the official Punjab Police Lahore Directory and the **Lahore Police Annual Report 2024–25**:
- **Gulberg PS** → **Gulberg Circle**, **Model Town Division** (NOT Cantt Division).
- **New Anarkali PS** → **Islampura Circle**, **City Division**.
- **Old Anarkali PS** → **Mozang Circle**, **Civil Lines Division**.
- **Defence Area (A) PS** → **Defence Circle**, **Cantt Division**; **South Cantt PS** → **Barki Circle**, **Cantt Division** *(reconciled to the 2024–25 Lahore Police report; older static directory pages grouped it under Sarwar Road / Cantt Circle)*.
- **Shalimar PS** → **Gujjarpura Circle**, **Civil Lines Division**; **Ravi Road PS** → **Shafiqabad Circle**, **City Division**.
- **Iqbal Town PS** → **Muslim Town Circle**, **Iqbal Town Division**; **Johar Town PS & Township PS** → **Township Circle**, **Saddar Division**.

**Q8. What is the difference between a Police Station (Thana), a Police Post (Chauki), and a Beat Area?**
**A:** A **Police Station** (`police_stations`) is legally notified under CrPC s.4(1)(s) to register FIRs under s.154 and maintain statutory registers. A **Police Post / Chauki** (`police_posts`) is a subordinate outpost under a parent Police Station (e.g., Liberty Market Chauki under Gulberg PS) for local patrol and rapid response — it does **not** independently maintain an FIR register. A **Beat Area** (`areas`) is a patrol sector inside a station's territory assigned to a Beat Constable (`officer_designations.area_id`).

**Q9. What is the difference between DPO, CPO, CCPO, RPO, and IGP/PPO?**
**A:** In an ordinary district, the district police chief is the **DPO** (District Police Officer, SP/SSP), reporting to an **RPO** (Regional Police Officer, DIG). In a City District, the chief is the **CPO** (City Police Officer). In Lahore — Punjab's Capital City District — the chief is the **CCPO** (Capital City Police Officer, Addl IG), who exercises **RPO-equivalent powers** under Police Order 2002 Art. 2(iii) and reports directly to the **IGP / PPO** (Inspector General / Provincial Police Officer, BPS-22).

**Q10. Who is the Moharrir (Station Clerk) and what registers do they maintain?**
**A:** The **Moharrir** (typically a Head Constable, BPS-9) is the record-keeper of the Police Station under Punjab Police Rules Ch. 22. In CaseVault they manage: (1) the **Daily Diary / Roznamcha** (including CrPC s.155 non-cognizable entries), (2) the **FIR Register Book** (entering book numbers after SHO authorization), and (3) **Register XIX / Malkhana Property Records** (`case_property_records`). They cannot register an FIR independently or assign IOs.

**Q11. Does every police station have identical staffing in real life and in CaseVault?**
**A:** No. Busy urban stations like Gulberg PS have dedicated Front Desk, Duty Officer, Custody Duty Officer, separate Beat Officers, Moharrir, Evidence Custodian, SHO, IC Investigation, and multiple IOs. Smaller stations often combine roles or use **additional charges** (`officer_designations.is_additional_charge = 1`), such as an SI serving as both IO and Acting In-Charge Investigation (modeled on Old Anarkali and Stations 5–10).

**Q12. Why does CaseVault avoid generic Western role titles and require exact Punjab Police designations everywhere?**
**A:** Generic corporate or Western oversight titles have no legal standing in Punjab Police. Using exact statutory designations everywhere in SQL, error text, API responses, UI labels, and documentation (**SHO**, **In-Charge Investigation**, **SDPO**, **DSP Investigation**, **SP Investigation**, **DIG Investigation**, **CCPO**, **IGP**) ensures legal and administrative precision.

---

## Section B: Criminal Procedure, CrPC, PPC & Public Prosecution Law (Q13–Q25)

**Q13. What determines whether a complaint becomes an FIR (CrPC s.154) or a Daily Register entry (CrPC s.155)?**
**A:** Strictly the **applicable legal sections** (`legal_sections.is_cognizable`) derived from the **Second Schedule of the CrPC, 1898** — never the complaint's free-text title. If at least one cognizable section is attached, the SHO registers an FIR under s.154. If all sections are non-cognizable (e.g., PPC 504 or PPC 337-A(i)), `sp_review_incident` blocks FIR registration (`50222`) and directs entry into the **Daily Register (Roznamcha)** under s.155 with Magistrate referral. Attempting to open an FIR with zero sections is blocked with error **`50601`**.

**Q14. Does a "non-bailable" offence mean the accused can NEVER get bail?**
**A:** **No!** Under **CrPC s.497 and s.498**, "bailable" means bail is claimed as a matter of right (e.g., PPC 420 Cheating), while "non-bailable" (e.g., PPC 302 Murder, PPC 392 Robbery) means bail is **discretionary with the competent court** (Magistrate, Sessions Judge, or High Court). CaseVault explicitly allows recording a court's Pre-arrest or Post-arrest bail order even for Murder, and NEVER decides bail itself — it only records the court's certified order in `bail_records`.

**Q15. Explain the CrPC s.61 24-hour rule and the CrPC s.167 15-day physical remand limit.**
**A:** Under **CrPC s.61**, police cannot detain an arrested person without a Magistrate's order for more than **24 hours** (computed persisted column `custody_records.must_release_by = DATEADD(HOUR, 24, arrested_at)`). Under **CrPC s.167**, if investigation cannot finish in 24 hours, the suspect is produced before a Magistrate who may authorize **physical police remand** up to a cumulative maximum of **15 days** (`trg_custody_remands_rules` blocks >15 cumulative days). After that, the suspect must be released or transferred to **Judicial Custody** (e.g., District/Camp Jail Lahore with `jail_warrant_no`).

**Q16. Can a police officer grant themselves remand in CaseVault?**
**A:** **No.** `sp_grant_remand` and `trg_custody_remands_rules` enforce error **`50610`** requiring BOTH a verified **Court / Magistrate** AND a written **Court Order Number (`court_order_no`)** for every remand entry. Remand orders are immutable once recorded (`50284`).

**Q17. What happens if a suspect is held beyond 24 hours without remand? Does the system delete the record?**
**A:** Never! Deleting or hiding unlawful detention would destroy legal accountability. CaseVault records the actual arrest and exit times immutably, flags `CUSTODY_OVER_24H` in `v_system_flags` naming the responsible designation (`SHO`), and preserves the full audit trail.

**Q18. Walk through the exact 7-stage CrPC s.173 Final Report & Public Prosecutor lifecycle in CaseVault.**
**A:**
1. **Assigned IO prepares** Complete / Interim / Supplementary report (`sp_prepare_final_report`).
2. **In-Charge Investigation forwards** (`sp_forward_final_report`; IO cannot self-forward `50358`).
3. **DSP Investigation / SP Investigation reviews** (`sp_check_final_report`; skipping forwarding blocked with **`50602`**; Operations SDPO/SP_OPS blocked with `50312`).
4. **SP Investigation / DIG Investigation approves** (`sp_approve_final_report`; self-approval blocked `50369`).
5. **Independent Public Prosecutor Scrutiny (PCPSA 2006 s.9):** Approved report is submitted to an ADPP/DDPP (`sp_submit_to_prosecution`; skipping approval blocked with **`50603`**) with an automatic **3-day statutory scrutiny deadline** (`scrutiny_due_at`). The Prosecutor either **Returns for Correction** with written defects (`s.9(5)`) — prompting IO/IC_INV resubmission in Cycle `N+1` — or **Accepts for Filing**.
6. **Formal Court Filing (PCPSA 2006 s.9(4)):** Public Prosecutor files the accepted report in the competent court with `court_filing_no` (`sp_file_report_in_court`), setting the authoritative `court_submitted_at`.
7. **Judicial Order & Disposition:** Magistrate acceptance/rejection is recorded (`sp_record_magistrate_decision`; bypassing approval or court filing is blocked with **`50606`**), and trial outcomes (`Under Trial`, `Acquitted`, `Convicted`, `Cancelled by Magistrate`, `Disposed by Court`) are recorded separately via `sp_record_judicial_disposition`.

**Q19. Why is the Public Prosecutor separate from the Police Department under Punjab law?**
**A:** Under the **Punjab Criminal Prosecution Service Act, 2006**, prosecutors (ADPP, DDPP, DPP) belong to the independent **Public Prosecution Department**, NOT Punjab Police. They independently scrutinize police challans under s.9 to prevent weak or defective prosecutions from clogging courts. In CaseVault, `PROSECUTOR` accounts cannot alter police investigation steps or FIRs, and police officers cannot perform `prosecution.review` or `prosecution.file_court` (`50604`/`50605`).

**Q20. How does the 14-day CrPC s.173 Challan deadline work, and what bug did we fix?**
**A:** Under **CrPC s.173(1)**, police must submit a Challan within **14 days** of FIR registration, or an **Interim Challan within 3 further days** (days 15–17) through the Public Prosecutor. Previously, `v_challan_sla_scorecard` mistakenly used `prepared_at` as submission date, making drafted-but-unfiled reports look "on time." We fixed both `v_challan_sla_scorecard` and `OVERDUE_CHALLAN` in `v_system_flags` to anchor strictly on **`court_submitted_at`** (actual filing by the Public Prosecutor in court) and added `report_stage` (`Complete`, `Interim`, `Supplementary`) preserving history (`is_current = 0`).

**Q21. Explain Article 18A (Change of Investigation) in Capital City Lahore.**
**A:** Under **Police Order 2002 Art. 18A** (Punjab Amendment Act XXI of 2013), an aggrieved party can request transfer of investigation up to **3 tiers**, where each tier separates a **3-member Standing Board** (which hears parties and records a written recommendation) from the **Competent Final Authority** (which issues the speaking order):
- **Tier 1 — District Standing Board** (SP Chair + 2 DSPs, 7-day window) → Order by **Head of District Investigation Branch (`DIG_INV` in Lahore)**.
- **Tier 2 — Regional / Capital Standing Board** (SP/SSP Chair + 2 SPs, 7-day window) → Order by **CCPO Lahore (`CPO`, exercising RPO powers)**.
- **Tier 3 — Provincial Standing Review Board** (DIG Chair + 2 SP+ members, 30-day window) → Final order by **IGP Punjab**.
Escalation follows **previous application decisions** (even a Rejected Tier 1 escalates to Tier 2), deciding before board deliberation is blocked (`50615`), and the incoming IO **cannot be junior in rank** to the outgoing IO (`50616`).

**Q22. What is the legal difference between a CrPC s.161 statement and a CrPC s.164 confession?**
**A:** A **s.161 statement** is recorded by the **Investigation Officer** during police inquiry (unsigned, used for contradiction in court). A **s.164 statement/confession** can **ONLY be recorded by a Judicial Magistrate** after legal warnings and reflection time. In CaseVault, `statements.recorded_by_authority` and trigger `trg_statements_authority_separation` (`50625`) strictly attribute s.164 rows to `'Judicial Magistrate (CrPC s.164)'` with `magistrate_order_ref`, while `logged_by_officer_id` records which officer uploaded the certified judicial copy.

**Q23. Why can't a case be marked "Bail Granted" when one suspect gets bail?**
**A:** Because a single criminal case frequently has **multiple suspects** in completely different states (e.g., Suspect A in Police Custody, Suspect B on Pre-arrest Bail, Suspect C absconding/PO). Marking the entire case "Bail Granted" corrupts case reporting and investigation state. CaseVault blocks `Bail Granted`/`Bail Rejected` as whole-case statuses (`50620`) and tracks `custody_state`, `bail_state`, and `judicial_outcome` per individual suspect on `suspect_details`.

**Q24. What happens if an FIR recommends "Cancellation" or "Untraced"? Does that close the case?**
**A:** **No!** Police cannot unilaterally cancel an FIR. Cancellation and Untraced reports must go through the full 7-stage approval, Public Prosecutor scrutiny, and court filing, and `sp_change_case_status` refuses closing (`50365`) until the **Magistrate's `Accepted` order** is recorded. Moreover, Untraced cases remain reopenable (`status_id = 6`) if new evidence emerges, and FIRs are **never deleted** (`50351`).

**Q25. What is a Proclaimed Offender (PO) under CrPC s.87/88, and how does CaseVault track it?**
**A:** When an accused evades arrest warrants, the court publishes a proclamation under **CrPC s.87** (30-day appearance notice) and may attach property under **s.88**, declaring them a **Proclaimed Offender (PO)**. CaseVault tracks warrants (`arrest_warrants`) and POs (`proclaimed_offenders`, `v_watchlist`) with court references and triggers preventing premature PO declaration without an unexecuted warrant.

---

## Section C: Database Architecture, ERD, Normalization & Constraints (Q26–Q38)

**Q26. How does CaseVault implement 3-Tier Architecture and the ANSI-SPARC 3-Schema Architecture?**
**A:**
- **3-Tier Physical Architecture:** (1) Presentation Tier: React + Vite SPA (`report_app/client/`); (2) Application Logic Tier: Node.js + Express REST API (`report_app/api.js`, `routes_fyp_b.js`, `routes_fyp_c.js`); (3) Data Tier: Microsoft SQL Server (`casevault` database).
- **ANSI-SPARC 3-Schema Architecture:** (1) **External Level:** 42 role-tailored views (`v_case_summary` for Operations command, `v_citizen_case_tracker` 6-column public view, `v_auditor_activity` ownership-chained audit view, `v_prosecution_queue`, `v_challan_sla_scorecard`); (2) **Conceptual Level:** 66 normalized base tables, 190 FKs, 136 CHECK constraints, and business rules; (3) **Internal Level:** SQL Server clustered B-tree PKs, non-clustered covering/filtered indexes (`144` total indexes), and `.mdf`/`.ldf` filegroup storage.

**Q27. Explain 1NF, 2NF, and 3NF in CaseVault with concrete table examples.**
**A:**
- **1NF (Atomic values, no repeating groups):** Multiple PPC sections per FIR are stored as atomic rows in `fir_sections` (not a comma-separated string column); multiple prosecution scrutiny cycles are atomic rows in `prosecution_reviews`.
- **2NF (No partial dependency on composite keys):** In `fir_sections(fir_id, section_id)`, offence title and bailability live in `legal_sections(section_id)`, not repeated in `fir_sections`; in `case_incidents(case_id, incident_id)`, `link_type` depends on the entire composite key.
- **3NF (No transitive dependency on non-key attributes):** `police_stations` holds `sub_division_id` (not `division_name` or `district_name`); `locations` holds `area_id`, which points to `police_stations`; `officers` holds `rank_id` (not `bps_scale` or `rank_name`).

**Q28. Did you use any intentional denormalization, and how do you guarantee consistency?**
**A:** Yes — two deliberate, controlled cases:
1. `suspect_details.custody_state` & `bail_state`: avoids expensive `OUTER APPLY` scans on case dashboards, updated atomically inside `sp_start_custody`, `sp_end_custody`, `sp_record_bail_application`, and `sp_record_bail_decision`.
2. `final_reports.prosecution_status` & `court_submitted_at`: mirrored atomically inside the same transaction as `prosecution_reviews` writes in `procedures_prosecution_b.sql`, powering sub-millisecond SLA views.

**Q29. What happens if we alter the data type of a column (e.g., changing `INT` to `VARCHAR` or shrinking `VARCHAR(50)` to `VARCHAR(10)`)?**
**A:** Three immediate consequences in SQL Server:
1. **Referential Integrity Breakage:** Changing a PK/FK type (`officer_id INT` → `VARCHAR`) fails unless all referencing foreign keys (up to 25+ FKs referencing `officers`) are dropped and recreated with the exact matching type.
2. **Data Truncation / Conversion Errors:** Shrinking a `VARCHAR` below existing data lengths fails immediately (`Msg 8152` / `Msg 2628`), and converting `DATETIME2` to `VARCHAR` breaks range indexing, `DATEDIFF` SLA math, and `CHECK (occurred_at <= reported_at)`.
3. **Storage & Index Bloat:** Replacing `INT` (4 bytes) with `VARCHAR` or `NVARCHAR` widens every clustered PK and every non-clustered index key (SQL Server includes the clustered key in every non-clustered index), degrading join performance and cache density.

**Q30. Why did you use `DATETIME2(0)` instead of `DATETIME`, `DECIMAL(9,6)` for GPS coordinates, and `NVARCHAR` for statements?**
**A:**
- `DATETIME2(0)` uses 6 bytes (less than legacy `DATETIME`'s 8 bytes), has exact 1-second precision (no `.003`/`.007` rounding quirks), and supports year `0001–9999`.
- `DECIMAL(9,6)` provides exact fixed-point GPS accuracy (~11 cm precision) without IEEE-754 `FLOAT` binary rounding drift.
- `NVARCHAR` supports Unicode Urdu/Nastaliq script in statements, diary notes, and bilingual fields without codepage corruption.

**Q31. Give examples of Filtered Unique Indexes in CaseVault and why they are superior to plain unique constraints.**
**A:**
- `ux_one_current_sho ON station_postings(station_id) WHERE post = 'SHO' AND to_date IS NULL` — guarantees at most **one active SHO per station** while permitting unlimited historical SHO postings (`to_date IS NOT NULL`).
- `ux_pros_rev_one_open ON prosecution_reviews(report_id) WHERE status = 'Under Scrutiny'` — allows unlimited returned/historical scrutiny cycles per report, while guaranteeing **at most one open scrutiny cycle** at a time.
- `ux_cases_one_active_primary ON case_assignments(case_id) WHERE assignment_type = 'Primary' AND end_date IS NULL` — enforces exactly one active Primary IO while keeping full transfer history.

**Q32. Why does `sqlcmd` require the `-I` flag (`SET QUOTED_IDENTIFIER ON`) in CaseVault?**
**A:** SQL Server requires `QUOTED_IDENTIFIER ON` for any DML operation (`INSERT`, `UPDATE`, `DELETE`) affecting tables with **filtered indexes**, **computed columns** (`must_release_by`, `scrutiny_due_at`), or indexed views. Legacy `sqlcmd` defaults to `QUOTED_IDENTIFIER OFF` unless `-I` is passed (causing `Msg 1934`).

**Q33. What is a Persisted Computed Column? Give two real examples in CaseVault.**
**A:** A column whose expression is automatically calculated and physically stored on disk (allowing indexing and fast reads without manual sync):
- `custody_records.must_release_by AS (DATEADD(HOUR, 24, arrested_at)) PERSISTED` (CrPC s.61 deadline).
- `prosecution_reviews.scrutiny_due_at AS (DATEADD(DAY, 3, submitted_at)) PERSISTED` (PCPSA 2006 s.9 3-day scrutiny deadline).

**Q34. How do you prevent duplicate FIR numbers within a station/year under concurrent requests?**
**A:** `firs` has a composite unique constraint on `(station_id, fir_year, fir_no)`, and `sp_review_incident` acquires `WITH (UPDLOCK, HOLDLOCK)` when computing `ISNULL(MAX(fir_no), 0) + 1`, serializing concurrent FIR registrations for the same station/year.

**Q35. How does CaseVault guarantee that duplicate incidents never spawn duplicate criminal cases or duplicate chains?**
**A:** Two layers: `sp_mark_duplicate` validates no chains (`50128`) and links duplicate reports via `case_incidents (link_type = 'Duplicate Report')`, backed by table triggers `trg_incidents_duplicate_rules` (`50200–50202`) and `trg_case_incidents_no_case_for_duplicate` (`50203–50204`).

**Q36. Why are `case_links` kept separate from merging FIRs?**
**A:** Under Pakistani criminal procedure, two separate registered FIRs are **never merged or deleted**. `dbo.case_links` (storing `case_id_1 < case_id_2` via CHECK constraint to prevent inverted duplicates) supports cross-station IO coordination (same gang, same modus operandi) while preserving each FIR's legal identity.

**Q37. How is the database structured to prevent data deletion across critical legal records?**
**A:** Instead of `DELETE`, CaseVault uses soft lifecycle state transitions (`is_current = 0`, `to_date`, `end_date`, `disposition_status`) backed by `AFTER DELETE` rollback triggers on `firs` (`50351`), `officer_designations` (`50350`), `prosecution_reviews` (`50609`), `transfer_standing_boards` (`50619`), `complaint_etags` (`50409`), `investigation_transfers` (`50419`), `pfsa_lab_requests`, `arrest_warrants`, `proclaimed_offenders`, and `attachment_integrity_logs`.

**Q38. What are candidate keys vs primary keys vs composite keys in CaseVault?**
**A:** Surrogate `INT IDENTITY` keys (`case_id`, `fir_id`, `officer_id`) serve as **Primary Keys** for compact joins, while natural **Candidate Keys** (`UNIQUE` constraints) prevent real-world duplication: `officers.badge_number`, `user_accounts.username`, `complaint_etags.etag_code`, `persons.national_id` (filtered non-NULL), `pfsa_lab_requests.seal_number`, and **Composite Keys** like `firs(station_id, fir_year, fir_no)` and `fir_sections(fir_id, section_id)`.

---

## Section D: Stored Procedures, Triggers, Transactions, Views & Indexes (Q39–Q47)

**Q39. What is `EXEC` in SQL Server, and why does CaseVault route writes through stored procedures instead of raw `INSERT`/`UPDATE`?**
**A:** `EXEC` (`EXECUTE`) invokes a pre-compiled stored procedure with strongly typed parameters (e.g., `EXEC dbo.sp_review_incident ...`). Routing all mutations through 75 stored procedures guarantees: (1) centralized RBAC & scope checks (`fn_officer_can_in_station`), (2) atomic multi-table ACID transactions (e.g., opening a case inserts `firs`, `fir_sections`, `cases`, `case_incidents`, `investigation_updates`, and `audit_logs` all-or-nothing), (3) immunity to SQL injection via parameterized calls, and (4) consistent audit logging.

**Q40. What types of triggers exist in SQL Server, and which ones does CaseVault use?**
**A:** SQL Server supports `AFTER` triggers (`INSERT`, `UPDATE`, `DELETE`) and `INSTEAD OF` triggers (no `BEFORE` triggers). CaseVault uses **64 `AFTER` triggers** (`0` disabled) organized into 4 patterns:
1. **Immutability / No-Delete Guards** (`trg_firs_block_delete`, `trg_prosecution_reviews_no_delete`, `trg_final_reports_no_edit`).
2. **State-Machine / Legal Invariant Guards** (`trg_cases_status_transition`, `trg_cases_compliance_guards`, `trg_custody_remands_rules`, `trg_statements_authority_separation`, `trg_officer_designations_wing_match`).
3. **Automatic Derivation Triggers** (`trg_firs_set_challan_due` reading dynamic `system_settings.challan_days`).
4. **JSON Audit Snapshot Triggers** (`trg_audit_detail_*` writing `old_value` and `new_value` via `FOR JSON PATH` into `audit_logs`).

**Q41. If stored procedures already validate business rules, why duplicate key rules in triggers?**
**A:** **Defense-in-Depth!** Stored procedures guard the application path, while triggers guard the **table itself** — so even if a DBA, migration script, or compromised app session runs a raw `UPDATE` or `DELETE` directly in SSMS, the database still refuses illegal transitions (`50210`), whole-case bail status (`50620`), unattributed remands (`50610`), wing mismatches (`50501`), or FIR deletions (`50351`).

**Q42. How do `SET XACT_ABORT ON` and `BEGIN TRY ... BEGIN CATCH` ensure ACID rollback?**
**A:** `SET XACT_ABORT ON` instructs SQL Server to immediately abort the entire transaction on any runtime error (including constraint violations or timeouts), and `BEGIN CATCH` checks `IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; THROW;` so partial multi-table writes can NEVER commit half-finished data.

**Q43. Explain the difference between Scalar Functions and Table-Valued Functions / Views in CaseVault.**
**A:** CaseVault defines **20 functions** (`fn_officer_can`, `fn_officer_in_scope`, `fn_officer_can_in_station`, `fn_add_working_days`, `fn_case_station_id`, `fn_has_active_assignment`, `fn_case_has_open_evidence`, `fn_get_setting_int`, etc.) returning scalar `BIT`/`INT`/`DATE` decisions reusable across every procedure and view, alongside **42 views** encapsulating complex multi-table joins (`v_case_overview`, `v_challan_sla_scorecard`, `v_lahore_command_hierarchy`, `v_system_flags`, `v_prosecution_queue`, `v_auditor_activity`) for consistent reporting and API queries.

**Q44. How does `dbo.fn_officer_can_in_station` combine rank, duty status, designation, permission, and geography in one single source of truth?**
**A:** It checks in one query that: (1) the officer's `duty_status = 'Active'` (blocks `On Leave`, `Suspended`, `Retired`), (2) the officer holds a current `officer_designations` row (`is_current = 1`) whose `designation` grants `@permission_code` in `designation_permissions`, (3) the officer's `rank_level >= designation.min_rank_level`, AND (4) the target `@station_id` falls inside the designation's `scope_level` (`Station` → `station_id`, `Sub-Division` → `sub_division_id`, `Division` → `division_id`, `District`/`Province`/`System` → district/global). Both T-SQL procedures and the Express API middleware call this exact same function!

**Q45. How do indexes accelerate analytical and dashboard queries in CaseVault?**
**A:** CaseVault defines **144 indexes** (`66` clustered PKs + `78` targeted non-clustered and filtered indexes in `indexes_a.sql`, `indexes_c.sql`, and schema files) on high-frequency join/filter keys: `(station_id, occurred_at)` on `incidents` for period reports and evening-hour analytics, `(case_id, is_current)` on `final_reports`, `(prosecutor_id, status)` on `prosecution_reviews`, `(case_id, disposition_scope)` on `judicial_dispositions`, `(status, custody_id)` on `custody_records`, and `(table_name, record_id, logged_at)` on `audit_logs`.

**Q46. How does your Periodic Reporting engine support Day, Week, Bi-weekly, Month, Annual, and Custom-Range (e.g., 16-day) reports?**
**A:** The Express reporting engine (`report_app/reports/` + `runScopedReport`) resolves presets (`Day`, `Week`, `Bi-weekly`, `Month`, `Annual`) or arbitrary `date_from`..`date_to` ranges into parameterized SQL Server `DATETIME2` bounds, executes role-scoped queries against `incidents`, `cases`, `evidence`, and `officers` (preventing cross-station/cross-division leaks and blocking Operations command from `evidence` reports), and exports sanitized CSV (neutralizing spreadsheet formula injection `=`, `+`, `-`, `@`).

**Q47. How does `v_system_flags` work? Does the system ever auto-close cases or auto-grant bail?**
**A:** Never! `v_system_flags` is strictly **advisory**: it flags `LATE_FIR` (`SDPO`), `CUSTODY_OVER_24H` (`SHO`), `REMAND_OVER_15D` (`SDPO`), `OVERDUE_SUMMONS` (`Investigation Officer`), `OVERDUE_CHALLAN` (`In-charge Investigation`), `PROSECUTION_OVERDUE` (`Public Prosecutor`), `ART18A_OVERDUE` (`DIG Investigation / CCPO`), and `IO_OVERLOADED` (`SHO`). Every row names the exact designation that must act; the software never takes unilateral legal decisions.

---

## Section E: Security, RBAC, Privacy & Scenario-Based Defense (Q48–Q55)

**Q48. How does CaseVault defend against SQL Injection and IDOR (Insecure Direct Object Reference)?**
**A:**
- **SQL Injection:** Every SQL call in `report_app/` uses strict `mssql` parameterized inputs (`req.input('name', sql.Int, val)`) and stored procedures; zero user input is ever concatenated into SQL strings.
- **IDOR:** Every `GET /api/cases/:id/*` and write endpoint checks `scopeFilter` / `canAccessCase` (for stations, circles, divisions, and IO active assignments), returning `404` for out-of-scope cases so attackers cannot even confirm whether an out-of-jurisdiction `case_id` exists.

**Q49. How are user passwords and Citizen E-Tag PINs protected?**
**A:** User passwords use **bcrypt** (with automatic lazy migration from legacy SHA-256 demo hashes on first login, tracked in `user_accounts.password_algo`), login endpoints are **rate-limited**, and Citizen E-Tag receipts use a **6-digit salted `SHA2_256(etag_code + pin)`** hash with a **5-failure lockout** (`failed_attempts`, `locked_until`). CNIC last-4 lookup is completely disabled.

**Q50. Why does the Citizen E-Tag Tracker hide the IO's name, rank, and next court hearing date?**
**A:** Per **FR-34** and victim/investigator safety best practices, unauthenticated public tracking exposes **only 6 status fields** (`etag_code`, `station_name`, `filing_date`, `incident_status`, `fir_no`, `case_status`) via `dbo.v_citizen_case_tracker`. Revealing IO names or hearing dates publicly risks witness intimidation and investigator targeting.

**Q51. Scenario: An SHO tries to review an Investigation Officer's Challan or view another station's case. What happens?**
**A:** Two independent guards block both:
- Reviewing a Challan requires `finalreport.review` (granted only to `DSP_INV`, `SP_INV`, `DIG_INV` — NOT `SHO` or `SDPO`), so both the API (`403`) and `sp_check_final_report` (`50312`) reject it.
- Accessing another station's case is blocked by `scopeFilter` (`404`) on read and `fn_officer_can_in_station` (`50361`) on write.

**Q52. Scenario: An IO on a Murder case (PPC 302) goes on leave, and the SHO tries to assign a Constable or ASI as replacement. What happens?**
**A:** First, `sp_record_officer_leave` requires designating a valid cover officer before approving leave; while `duty_status = 'On Leave'`, `fn_officer_can` immediately returns `0` for the officer on leave. Second, `sp_assign_officer` rejects a Constable (`50355`: minimum ASI), rejects an ASI on serious crimes (`50356`: minimum SI), and rejects a solo SI on Murder (`50357`: requires **Inspector+** or an approved **JIT**!).

**Q53. Scenario: Suspect A is arrested and sent to Camp Jail, while Suspect B in the same FIR obtains Pre-arrest Bail from Sessions Court. How does CaseVault handle this?**
**A:** `custody_records` records Suspect A's arrest, verified Magistrate remand (`court_order_no`), and exit to `'Sent to Judicial Custody'` (`Camp Jail Lahore`, `jail_warrant_no`), updating ONLY Suspect A's `suspect_details.custody_state = 'Judicial Custody'`. Independently, `bail_records` records Suspect B's Sessions Court Pre-arrest Bail `'Granted'` order (`court_order_no`, `surety_amount`), updating ONLY Suspect B's `suspect_details.bail_state = 'Pre-arrest Granted'`. The parent `cases` row stays cleanly in active investigation without distortion.

**Q54. Scenario: A complainant is unhappy with the IO and asks for a Change of Investigation; the Tier 1 Board rejects it. What happens next?**
**A:** Tier 1 goes to the **District Standing Board** (SP Chair + 2 DSPs) for written recommendation (`sp_record_board_recommendation`), then **DIG Investigation Lahore** issues the speaking order (`Rejected`). Because our escalation tracks **previous application decisions** (not just approvals), the complainant's second application automatically escalates to **Tier 2 — Regional / Capital Standing Board** (SP/SSP Chair + 2 SPs) with final order by **CCPO Lahore** (and if still aggrieved, **Tier 3 — Provincial Standing Review Board** → **IGP Punjab**). A 4th application is blocked (`50411`).

**Q55. Scenario: A case was closed 18 months ago as Untraced, and forensic DNA evidence from PFSA now matches a suspect. What happens?**
**A:** Historical records are never deleted. An authorized **SHO or SP Investigation** reopens the case (`Closed → Reopened` via `sp_change_case_status`, audited in `audit_logs` with JSON diff), which automatically archives the prior final report (`is_current = 0`) so a fresh investigation, arrest, Challan, Public Prosecutor scrutiny, and court filing can proceed while keeping the complete 18-month historical audit trail intact.

---

## Section F: Deep Legal Compliance & Database Integrity Edge Cases (Q56–Q60)

**Q56. Scenario: A case has two suspects — Suspect A is acquitted under CrPC s.249-A while trial continues against Suspect B. Does CaseVault close the case?**
**A:** **No!** `sp_record_judicial_disposition` writes an immutable `Suspect`-scoped order to `dbo.judicial_dispositions`, sets ONLY Suspect A's `suspect_details.judicial_outcome = 'Acquitted'`, leaves the parent case `'Under Trial'` (`status_id = 23`), and preserves active IO assignments. Attempting whole-case disposal while Suspect B remains undecided is rejected with error **`50624`**. If Suspect B is later convicted, uniform whole-case `Acquitted` or `Convicted` is blocked (`50624`) and the mixed-verdict case closes cleanly as **`Disposed by Court`**.

**Q57. How does CaseVault enforce PCPSA 2006 Section 9(6) and prevent one prosecutor from hijacking another prosecutor's assigned challan?**
**A:** Three database controls work together:
1. `sp_submit_to_prosecution` verifies district/division scope (`50607`, blocking e.g. submitting a Model Town Div report to a Cantt Div ADPP).
2. `sp_prosecutor_review_report` and `sp_file_report_in_court` verify the actor is the currently assigned prosecutor (`50607`); another prosecutor cannot silently hijack it. Only a senior prosecutor (**DDPP, DPP, Addl PG, or PG**) may call `sp_reassign_prosecutor` (`50607`), which logs an immutable row in `dbo.prosecution_reassignments`.
3. Under **PCPSA 2006 s.9(6)**, accepting an **Interim** s.173 report requires mandatory `interim_delay_assessment` (`'Compelling - Postpone Trial'` vs `'Not Compelling - Commence Trial'`) and written `interim_delay_reasons` (`50604`).

**Q58. How does CaseVault calculate Article 18A working days across weekends and Punjab public holidays?**
**A:** Instead of naive `DATEADD(DAY, 7, ...)`, `dbo.fn_add_working_days(@start_date, @working_days)` advances day-by-day skipping Saturday/Sunday (using locale-independent `DATEDIFF(DAY, '19000101', @d) % 7 IN (5, 6)`, immune to `SET DATEFIRST`) AND active rows in `dbo.public_holidays` (e.g., Quaid-e-Azam Day Dec 25, Pakistan Day Mar 23, Independence Day Aug 14). Tiers 1 & 2 use **7 working days**, while Tier 3 uses **30 calendar days**. For example, a Tier 1 application filed Friday `2026-12-18` computes `due_by_date = 2026-12-30` (skipping two weekends + Dec 25).

**Q59. If an IO files an on-time Interim Challan on Day 15 and later prepares a Complete Challan on Day 22, does the case suddenly show as Overdue?**
**A:** **No!** `v_challan_sla_scorecard` tracks `first_court_submitted_at` across ALL non-rejected reports for the case (`OUTER APPLY ... ORDER BY court_submitted_at ASC`). Because the Day-15 Interim was lawfully filed within the 17-day statutory window (`interim_filed_on_time = 1`, `statutory_deadline_met = 1`), superseding it (`is_current = 0`) with a Day-22 Complete Challan preserves historical compliance (`SUBMITTED_ON_TIME`) and produces `0` `OVERDUE_CHALLAN` flags. Conversely, an unfiled >17d case stays `OVERDUE` even if currently `Under Scrutiny`.

**Q60. How does `GET /api/audit` work when the application SQL login (`cv_app` / `r_app`) has `DENY SELECT` on `dbo.audit_logs`?**
**A:** Through **SQL Server Ownership Chaining**: both `dbo.audit_logs` and `dbo.v_auditor_activity` are owned by `dbo`. Granting `r_app` `SELECT` on `dbo.v_auditor_activity` (which projects `log_id, username, action, table_name, record_id, post_code, old_value, new_value, logged_at`) while maintaining `DENY SELECT, INSERT, UPDATE, DELETE` on `dbo.audit_logs` and `dbo.user_accounts` allows authorized roles (`audit.view`) to view full audit JSON diffs without ever exposing raw password hashes or direct table access to `cv_app`.
