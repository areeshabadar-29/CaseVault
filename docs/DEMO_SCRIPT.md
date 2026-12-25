# CaseVault — 12–15 Minute Live Evaluation & Demonstration Script

> **Goal:** Walk examiners through the complete criminal-case lifecycle of a Pakistani (Punjab / Lahore) Police Station while actively demonstrating **relational integrity, ACID transactions, triggers, RBAC scope isolation, junction tables, Public Prosecutor scrutiny, Article 18A Standing Boards, evidence chain of custody, periodic reports, and public E-Tag tracking**.
>
> **Note:** All demo accounts use password **`Pass@1234`** and represent **synthetic academic personas**.

---

## Pre-Demo Checklist (2 Minutes Before Examiners Arrive)

1. Confirm SQL Server (`.\SQLEXPRESS`) is running and database `casevault` is freshly built (if needed, run `sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql` on a clean demo instance).
2. Start backend API:
   ```powershell
   cd report_app
   node server.js
   ```
3. Open `http://localhost:3000` in Chrome (production build served cleanly from `report_app/client/dist`, or `http://localhost:5173` if using Vite dev mode).
4. Keep **two tabs** ready: Tab 1 = CaseVault Officer Portal (`/`); Tab 2 = Citizen E-Tag Status Tracker (`/track` or Login footer button).

---

## Minute-by-Minute Live Walkthrough (14 Minutes)

### Act 1: Organizational Hierarchy, Lahore Directory & Dual-Wing Architecture (Minutes 0:00 – 2:00)
- **Login as:** `ccpo.lahore` (**CCPO Lahore — District Read-Only Executive**)
- **Open:** **Command Hierarchy (6 Divs)** + click **Urdu / اردو** toggle briefly to show full RTL bilingual UI, then return to English.
- **Show & Say to Professor:**
  1. Point out the **6 Lahore Divisions** (`1,772 km²` total) and note the honest badge: **11 representative stations out of ~84** in Capital City Lahore across **10 official SDPO Circles** plus **5 Police Posts (Chaukis)**.
  2. Click **Model Town Division** → point out **Gulberg Police Station** in **Gulberg Circle** (with **ASP Hira Salman** as SDPO Operations in a separate Circle Office, **Inspector Tariq Mahmood** as Operations SHO, and **Inspector Adeel Akram** as Investigation Wing In-Charge Investigation).
  3. Click **Rank Ladder** tab → point out accurate **Punjab Police BPS scales** (`Constable BPS-7`, `HC BPS-9`, `ASI BPS-11`, `SI BPS-14`, `Inspector BPS-16`) and **distinct ASP (PSP/CSS) & DSP (Provincial) both at BPS-17, level 6**.
  4. **DBMS Point:** Explain 3NF normalization (`provinces → districts → police_divisions → sub_divisions → police_stations → areas → locations`) and the `trg_officer_designations_wing_match` trigger (`50501`) enforcing Police Order 2002 Art. 18 separation.

### Act 2: Complaint Intake, E-Tag Receipt & Zero-Section FIR Guard (Minutes 2:00 – 4:30)
- **Sign out → Login as:** `fdo.gulberg` (**Constable — Front Desk Officer, Gulberg PS**)
- **Show RBAC:** Notice sidebar shows **ONLY** `Dashboard` and `Incidents` (zero access to Cases, Custody, Evidence, or Audit).
- **Action:** Click **+ Report Incident** → record a **Robbery** complaint in **Gulberg (Area 1)** with a synthetic complainant name & CNIC → click Submit.
  - **Capture the generated E-Tag Code & 6-Digit PIN** (e.g., `LHR-GLB-2026-000340` / PIN `xxxxxx`).
  - **DBMS Point:** `sp_report_incident` executes in a single **ACID transaction** (`persons` CNIC deduplication + `locations` + `incidents` + `incident_participants` junction + `complaint_etags` salted `SHA2_256(etag+pin)`).
- **Sign out → Login as:** `tariq.mahmood` (**Inspector — SHO Gulberg, Operations Wing**)
- **Open:** **Incidents** → click **Review** on the new complaint.
- **LIVE NEGATIVE TRIGGER/PROC DEMO (Impressive!):**
  1. First try selecting **Case Opened (Register FIR)** with **NO legal sections** → **BLOCKED (`Error 50601`)**: *"At least one cognizable legal section (CrPC Second Schedule) must be attached before registering an FIR."*
  2. Optionally try selecting a **non-cognizable section** (`PPC 504` or `PPC 337-A(i)`) → **BLOCKED (`Error 50222`)**: explains it must go to Daily Register (CrPC s.155).
  3. Click **AI Suggest PPC Sections** → select **PPC 392 (Robbery — Cognizable, Non-bailable)**, add a delay note if applicable, and click **Register FIR**.
  - **DBMS Point:** `sp_review_incident` acquires `UPDLOCK, HOLDLOCK` to assign the next `(station_id, fir_year, fir_no)`, populates the `fir_sections` junction table, fires `trg_firs_set_challan_due` (auto-computing `challan_due_at = registered_at + 14 days` from `system_settings`), and logs an immutable FIR (`trg_firs_block_delete` prevents deletion forever).

### Act 3: Moharrir Register Book & Investigation Wing Assignment (Minutes 4:30 – 6:00)
- **Sign out → Login as:** `clerk.gulberg` (**Head Constable — Dual Position: Front Desk + Moharrir**)
- **Show Dual-Position Switcher** in the top bar (one officer holding two positions under PPR 1934 Ch. 22!).
- **Action:** Record the FIR Register Book number (`FIR-REG-GLB-2026-...`) on the new FIR, and point out **Daily Register (Roznamcha s.155)** and **Register XIX Property**.
- **Sign out → Login as:** `ic.inv.gulberg` (**Inspector Adeel Akram — In-Charge Investigation, Gulberg PS**)
- **Open:** The newly created **Case** → click **Assign IO** → assign **SI Ayesha Khan (`ayesha.khan`)** as **Primary IO**.
  - **Mention Rank Rules:** Mention `sp_assign_officer` blocks Constables/HCs (`50355`), blocks ASIs on serious offences (`50356`), and blocks solo SIs on Murder (`50357`, requiring Inspector+ or an SP-approved JIT).

### Act 4: Investigation Execution, Multi-Suspect Custody/Bail & Evidence Chain (Minutes 6:00 – 9:00)
- **Sign out → Login as:** `ayesha.khan` (**Sub-Inspector — Assigned Investigation Officer**)
- **Open:** The new Case (or showcase rich pre-seeded **Case 2** alongside it).
- **Show the Vertical Case Dossier Rail & Top Progress Stepper:**
  1. **Status & Diary:** Move case to `Under Investigation`, log a **Case Diary** entry, and click **Identify Suspect** to add **two suspects** (Suspect A & Suspect B).
  2. **Statements (CrPC s.161 vs s.164):** Record a **s.161 Witness Statement** (`Police IO (CrPC s.161)`), and show how **s.164 Confessions** are strictly attributed to `Judicial Magistrate (CrPC s.164)` with `magistrate_order_ref` (never attributed to police).
  3. **Custody, Verified Remand & Multi-Suspect Bail Separation:**
     - Place **Suspect A** into lock-up custody (`24-hour s.61 clock` auto-computed via persisted column `must_release_by`).
     - **LIVE NEGATIVE DEMO:** Try recording remand **without a `court_order_no`** → **BLOCKED (`50610`)**! Then supply `court_order_no = 'REM-JM-2026-88'` and `3 days` → accepted!
     - On **Suspect B**, record a **Pre-arrest Bail Granted** court order in **Bail Records** (`court_order_no`, `surety_amount`, `judge_name`).
     - **Point out the Suspect Table:** Suspect A shows **`Police Custody`**, while Suspect B shows **`Pre-arrest Granted`** — and the parent Case status NEVER gets corrupted into `"Bail Granted"` (blocked by `50620`)!
  4. **Evidence, PFSA Forensics & SHA-256 Integrity (on Case 2):** Show the **Evidence & Media** section — Malkhana custody transfers (`evidence_transfers`), PFSA Lab submission (`seal_number`), and **Verify SHA-256** integrity log (`attachment_integrity_logs`).
  5. **Prepare s.173 Final Report:** Prepare a **Complete Challan** on the new case (or transition Suspect A to Judicial Custody with Camp Jail + Jail Warrant No first).

### Act 5: 7-Stage Challan Pipeline & Independent Public Prosecutor Scrutiny (Minutes 9:00 – 11:30)
- **Step 2 (`ic.inv.gulberg`):** Click **Forward to DSP Investigation** on the Challan.
- **Step 3 (`dsp.inv.gulberg`):** Review the Challan (mention that skipping Step 2 is blocked with `50602`, and Operations SDPO `sdpo.gulberg` gets **403 / 50312** and sees only case summaries!).
- **Step 4 (`imran.sheikh` — SP Investigation, Model Town Division):** Click **Approve Challan**, then click **Submit to Public Prosecutor (ADPP Kamran Ali)**.
  - **DBMS Point:** Explain that SP Imran Sheikh is strictly **Division-scoped** (Model Town Division = Gulberg + Model Town), and submitting before approval is blocked (`50603`).
- **Step 5 & 6 (`adpp.lahore` — Assistant District Public Prosecutor, Independent Prosecution Service):**
  - Open the **Public Prosecutor Dashboard** → show the **3-day statutory scrutiny queue (`v_prosecution_queue`)**.
  - Demonstrate **Return for Correction (Cycle 1)** with written deficiencies under PCPSA 2006 s.9(5) → resubmit as `ic.inv.gulberg` (Cycle 2) → as `adpp.lahore`, click **Accept for Filing**, then click **File in Competent Court** with `court_filing_no = 'DPP-LHR-2026-991'`.
  - **DBMS Point:** Show how `court_submitted_at` is set ONLY here — updating the real **CrPC s.173 Challan SLA Scorecard**!
- **Step 7 (`adpp.lahore` or `ic.inv.gulberg`):** Record Magistrate **Accepted** (`judicial_order_no`) → record **Certified Judicial Disposition (`Under Trial` / `Acquitted`)** via the **Judicial Disposition** card (pointing out that ordinary police status changes block judicial verdicts with `50621`).

### Act 6: Article 18A Standing Boards, Reports & Citizen E-Tag Tracker (Minutes 11:30 – 14:00)
1. **Article 18A Standing Boards (`dig.inv.lahore` / `imran.sheikh`):** Open the **Article 18A Change of Investigation** panel on Dashboard → show the **3 authentic Capital City Lahore Standing Boards** (District → `DIG_INV` 7d; Regional/Capital → `CCPO` 7d; Provincial → `IGP` 30d) and explain the 2-step **Board Recommendation (`50615`) → Competent Authority Speaking Order** plus **incoming IO rank ≥ outgoing IO rank (`50616`)**.
2. **Periodic Reports & Audit Log (`ccpo.lahore` or `zainab.iqbal` Auditor):**
   - Open **Reports** → run a **Custom 16-Day Range** or **Bi-weekly** report and click **Export CSV**.
   - Open **Audit Log** → show JSON `old_value` / `new_value` snapshots + `post_code` captured automatically by `AFTER` triggers!
3. **Citizen E-Tag Tracker (Tab 2 — Unauthenticated Public Page):**
   - Enter the E-Tag & 6-digit PIN from Act 2 (or seeded `LHR-GLB-2026-000001` / PIN `100001`).
   - **Point out Privacy (FR-34):** Shows ONLY 6 safe status fields — **zero PII, zero IO name/rank, zero hearing date** — protected by 5-failure lockout!

---

## Quick Demo Account Cheat Sheet (All Synthetic — Password: `Pass@1234`)

| Role / Post | Username | Scope / Wing |
| :--- | :--- | :--- |
| Front Desk Officer (Constable) | `fdo.gulberg` | Gulberg PS (Operations) |
| Dual: Front Desk + Moharrir (HC) | `clerk.gulberg` | Gulberg PS (Operations) |
| SHO Gulberg (Inspector) | `tariq.mahmood` | Gulberg PS (Operations) |
| In-Charge Investigation Gulberg (Insp) | `ic.inv.gulberg` | Gulberg PS (Investigation) |
| Investigation Officer (SI) | `ayesha.khan` | Assigned Cases (Investigation) |
| Custody Duty Officer (HC) | `custody.gulberg` | Gulberg Lock-Up (Operations) |
| Evidence Custodian (SI) | `bilal.ahmed` | Gulberg Malkhana (Support) |
| SDPO Gulberg Circle (ASP) | `sdpo.gulberg` | Gulberg Circle (Operations — Summary Only) |
| DSP Investigation Gulberg (DSP) | `dsp.inv.gulberg` | Gulberg Circle (Investigation) |
| SP Investigation Model Town Div (SP) | `imran.sheikh` | Model Town Division (Investigation) |
| SP Operations Model Town Div (SP) | `sp.operations` | Model Town Division (Operations — Summary Only) |
| **Public Prosecutor (ADPP)** | **`adpp.lahore`** | **Lahore Prosecution Dept (Independent)** |
| DIG Investigation Lahore (DIG) | `dig.inv.lahore` | Lahore District (Investigation + Art. 18A Tier 1) |
| CCPO Lahore (Addl IG / DIG) | `ccpo.lahore` | Lahore District (Executive + Art. 18A Tier 2) |
| IGP Punjab (IG) | `igp.punjab` | Punjab Province (Executive + Art. 18A Tier 3) |
| Auditor (Read-Only) | `zainab.iqbal` | District Audit Log (Read-Only) |
| Administrator | `nadia.hussain` | System Accounts & Designations |
