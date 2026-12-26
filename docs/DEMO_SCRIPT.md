# CaseVault — 12–15 Minute Live Evaluation & Demonstration Script

> **Goal:** Walk examiners through the complete criminal-case lifecycle of a Pakistani (Punjab / Lahore) Police Station and the independent Public Prosecution Service while actively demonstrating **relational integrity, ACID transactions, triggers, least-privilege `r_app` RBAC, multi-suspect judicial verdicts, PCPSA 2006 s.9(6), Article 18A working-day Standing Boards, historical Challan SLA, evidence custody, periodic reports, and public E-Tag tracking**.
>
> **Note:** All demo accounts use password **`Pass@1234`** and represent **synthetic academic personas**.

---

## Pre-Demo Checklist (2 Minutes Before Examiners Arrive)

1. Ensure SQL Server (`.\SQLEXPRESS`, Mixed Mode) is running and the target demo database is built (`sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql` on a clean/backed-up demo DB).
2. Start backend API (serving the freshly built React bundle from `report_app/client/dist`):
   ```powershell
   cd report_app
   node server.js
   ```
3. Open `http://localhost:3000` in Chrome.
4. Keep **two tabs** ready: Tab 1 = CaseVault Portal (`/`); Tab 2 = Citizen E-Tag Status Tracker (`/#/track`).

---

## Minute-by-Minute Live Walkthrough (14 Minutes)

### Act 1: Organizational Hierarchy, Lahore 2024–25 Reconciliation & Dual-Wing Architecture (Minutes 0:00 – 2:00)
- **Login as:** `ccpo.lahore` (**CCPO Lahore — District Read-Only Executive**)
- **Open:** **Command Hierarchy (6 Divs)** + click **اردو / EN** toggle briefly to show full RTL bilingual UI, then return to English.
- **Show & Explain:**
  1. Point out the **6 Lahore Divisions** (`1,772 km²`), the honest **`11 / 84 Stations`** representative-dataset badge, **10 official SDPO Circles** (noting **South Cantt PS → Barki Circle** reconciled to the **Lahore Police Annual Report 2024–25**), and **6 Police Posts (Chaukis)**.
  2. Click **Model Town Division** → point out **Gulberg Police Station** in **Gulberg Circle** (Operations SHO Inspector Tariq Mahmood vs. Investigation In-Charge Inspector Adeel Akram; ASP Hira Salman at separate SDPO Circle Office).
  3. Click **Complete Rank Ladder** → point out accurate **Punjab Police BPS scales** (`Constable BPS-7`, `HC BPS-9`, `ASI BPS-11`, `SI BPS-14`, `Inspector BPS-16`, distinct **ASP** & **DSP** both at **BPS-17 / level 6**).
  4. **DBMS Point:** Explain 3NF normalization and `trg_officer_designations_wing_match` (`50501`) enforcing Police Order 2002 Art. 18 separation.

### Act 2: Complaint Intake, E-Tag Receipt & Zero-Section FIR Guard (Minutes 2:00 – 4:00)
- **Sign out → Login as:** `fdo.gulberg` (**Constable — Front Desk Officer, Gulberg PS**)
- **Action:** Click **+ Report Incident** → record a **Robbery** complaint in **Gulberg** with synthetic complainant name & CNIC → capture the generated **E-Tag Code & 6-Digit PIN**.
- **Sign out → Login as:** `tariq.mahmood` (**Inspector — SHO Gulberg, Operations Wing**)
- **LIVE NEGATIVE DEMO:**
  1. Open **Complaints & Incidents** → **Review** → try **Case Opened (Register FIR)** with **NO legal sections** → **BLOCKED (`50601`)**!
  2. Try a **non-cognizable section** (`PPC 504`) → **BLOCKED (`50222`)**, directing to Daily Register (CrPC s.155).
  3. Click **AI Suggest PPC Sections** → select **PPC 392 (Robbery — Cognizable, Non-bailable)** → click **Register FIR**.
  - **DBMS Point:** `sp_review_incident` uses `UPDLOCK, HOLDLOCK` to serialize `(station_id, fir_year, fir_no)`, populates `fir_sections`, fires `trg_firs_set_challan_due` (`+14d`), and blocks FIR deletion forever (`50351`).

### Act 3: Moharrir Register Book, IO Assignment & Redesigned Digital Case Dossier (Minutes 4:00 – 6:30)
- **Sign out → Login as:** `clerk.gulberg` (**Dual Post: Front Desk + Moharrir**) → show dual-position switcher & enter FIR Register Book number.
- **Sign out → Login as:** `ic.inv.gulberg` (**Inspector Adeel Akram — In-Charge Investigation**) → open the new Case → click **Assign Primary IO** → assign **SI Ayesha Khan (`ayesha.khan`)**.
- **Sign out → Login as:** `ayesha.khan` (**Sub-Inspector — Assigned IO**) → open **Case 2** (or the new Case) to showcase the redesigned **Digital Case Dossier**:
  1. Point out the compact executive header, context-aware **Primary Action**, **5-stage Legal Lifecycle** (`FIR → Investigation → Prosecution → Court → Disposition`), **Associated Parallel Workflow Chips** (Custody/Bail/Evidence — NOT mandatory linear prerequisites), **6 horizontal tabs** (`Overview`, `Investigation`, `Evidence`, `Custody & Bail`, `Prosecution`, `Court`), and clean **2-column Overview**.
  2. Click **Investigation** → show Case Diary, **CrPC s.161 vs Judicial Magistrate s.164** attribution, and **Identify Two Suspects** (`Suspect A` & `Suspect B`).
  3. Click **Evidence** → show Malkhana chain of custody, PFSA forensics, and SHA-256 verification.

### Act 4: Multi-Suspect Custody, Late-Breach Preservation & Independent Bail (Minutes 6:30 – 8:30)
- Click **Custody & Bail** tab as `ayesha.khan`:
  1. Place **Suspect A** into lock-up (`24h s.61` computed persisted column `must_release_by`).
  2. **LIVE NEGATIVE DEMO:** Try recording remand **without `court_order_no`** → **BLOCKED (`50610`)**! Provide `court_order_no` → accepted. Mention that recording a late remand after 24h **permanently preserves** `had_24h_breach = 1` & `CUSTODY_LATE_BREACH` flag (never concealed!).
  3. Transfer Suspect A to **Sent to Judicial Custody** (explain mandatory prison + `jail_warrant_no` `50611`).
  4. Record **Pre-arrest Bail Granted** (`court_order_no`, `surety_amount`) for **Suspect B** — show that the parent Case status stays cleanly in Investigation (setting whole-case Bail status is blocked with `50620`!).

### Act 5: 7-Stage CrPC s.173 Pipeline, Independent Public Prosecutor & PCPSA 2006 s.9(6) (Minutes 8:30 – 11:30)
- **Stage 1 (`ayesha.khan`):** Open **Prosecution** tab → prepare an **Interim Challan** (`Complete` / `Interim` / `Supplementary`).
- **Stages 2–4:** `ic.inv.gulberg` **Forwards** → `dsp.inv.gulberg` **Reviews** (skip-forward blocked `50602`; Operations SDPO `sdpo.gulberg` sees **Summary Visibility Only**) → `imran.sheikh` (SP Inv, Model Town Div) **Approves** and **Submits to Model Town ADPP (`adpp.lahore`)** (mention Cantt Div ADPP `adpp.cantt` is blocked cross-division with `50607`!).
- **Stage 5–6 (`ddpp.lahore` — District Public Prosecutor, Independent Prosecution Service):**
  - **Point out topbar:** Displays **`Public Prosecution Service`** + Office + Bar License with **NO police station / NO police rank**!
  - Show **Formal Senior Reassignment** (DDPP taking over from ADPP with written audit row in `prosecution_reassignments`; silent hijack blocked with `50607`!).
  - Show **PCPSA 2006 s.9(6) Interim Scrutiny:** Accepting an Interim report requires evaluating investigation delay (`Compelling - Postpone Trial` vs `Not Compelling - Commence Trial`, `50604`) — or returning for correction (`s.9(5)`).
  - Click **File in Competent Court** (`court_filing_no`) → sets authoritative `court_submitted_at`, turning the **Historical Challan SLA Banner** green (`On-Time Interim Preserved` even if a Complete Challan is later drafted!).
- **Stage 7 (Court Tab — Multi-Suspect Judicial Verdicts):**
  - Record Magistrate **Accepted** (`judicial_order_no` mandatory `50621`, date `>= court_submitted_at` `50318`).
  - Open **Court** tab → click **Record Suspect Verdict** → **Acquit Suspect A ONLY** (`court_case_no`)!
  - **WOW MOMENT FOR EXAMINERS:** Show that **Suspect A** becomes **`Acquitted`**, while **Suspect B** stays **`Pending Trial`**, the parent case stays **`Under Trial`** (NOT closed!), active IO assignments stay open, and trying to prematurely close the whole case is blocked (`50624`)! Then convict Suspect B and close the mixed-verdict case via **`Disposed by Court`**, displaying all **3 immutable rows** in **`Certified Judicial Orders History`**!

### Act 6: Article 18A Working-Day Standing Boards, Audit Log & Citizen E-Tag (Minutes 11:30 – 14:00)
1. **Article 18A Standing Boards (`dig.inv.lahore`):** Show the 3 Capital City Standing Boards (Tiers 1–2 compute **7 working days** skipping weekends & `dbo.public_holidays` via `fn_add_working_days`; Tier 3 uses 30 calendar days; Investigation Wing check `50618`, active quorum `50617`, 2-step Board Recommendation → Competent Authority Speaking Order).
2. **Audit Log & Periodic Reports (`zainab.iqbal` Auditor or `ccpo.lahore`):**
   - Show **Audit Log** (served safely via `v_auditor_activity` under least-privilege `r_app` with `DENY SELECT ON dbo.audit_logs` intact!) displaying structured JSON `old_value`/`new_value` snapshots + `post_code`.
   - Show **Reports** → run a **Custom 16-Day Range** or **Bi-weekly** report & Export CSV.
3. **Citizen E-Tag Tracker (Tab 2 — `#/track`):**
   - Enter `LHR-GLB-2026-000001` / PIN `100001` → prove FR-34 privacy (**6 status fields only**: zero PII, zero IO name/rank, zero hearing date, 5-attempt lockout).

---

## Quick Synthetic Demo Account Cheat Sheet (Password: `Pass@1234`)

| Role / Post | Username | Scope / Department |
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
| **ADPP Model Town Div** | **`adpp.lahore`** | **Public Prosecution Service (Model Town Div)** |
| **ADPP Cantt Div** | **`adpp.cantt`** | **Public Prosecution Service (Cantt Div)** |
| **DDPP Lahore (Senior Prosecutor)** | **`ddpp.lahore`** | **Public Prosecution Service (District + Reassign)** |
| DIG Investigation Lahore (DIG) | `dig.inv.lahore` | Lahore District (Investigation + Art. 18A Tier 1) |
| CCPO Lahore (Addl IG / DIG) | `ccpo.lahore` | Lahore District (Executive + Art. 18A Tier 2) |
| IGP Punjab (IG) | `igp.punjab` | Punjab Province (Executive + Art. 18A Tier 3) |
| Auditor (Read-Only) | `zainab.iqbal` | District Audit Log (Read-Only via `v_auditor_activity`) |
| Administrator | `nadia.hussain` | System Accounts & Designations |
