# CaseVault

Punjab Police & Independent Public Prosecution case-management database and full-stack web application built on **Microsoft SQL Server (T-SQL)**, **Node.js / Express**, and **React / Vite** (`report_app/`).

> **Academic Scope Statement:** CaseVault models the criminal-case lifecycle of **Punjab Police** in **Capital City Police District Lahore** (`1,772 km²`, 6 Divisions, 10 official SDPO Circles, **11 representative police stations out of ~84**, and 6 Police Posts / Chaukis) alongside the independent **Punjab Public Prosecution Service (PCPSA 2006)**. All demo accounts, officers, prosecutors, citizens, and court references are **synthetic academic datasets**.

---

## Verified Database Architecture (`build_all.sql` — 139 Scripts)
- **66** normalized user tables (`66` primary keys, **190** foreign keys, **136** CHECK constraints, **33** UNIQUE constraints)
- **42** views (including `v_case_summary`, `v_citizen_case_tracker`, `v_challan_sla_scorecard`, `v_prosecution_queue`, `v_auditor_activity`, `v_system_flags`, `v_lahore_command_hierarchy`)
- **75** stored procedures (`SET XACT_ABORT ON`, savepoint-safe transactions, `UPDLOCK/HOLDLOCK` concurrency control)
- **20** user-defined functions (including `fn_officer_can_in_station` and `fn_add_working_days` with `dbo.public_holidays`)
- **64** active triggers (`0` disabled) enforcing immutability, workflow gates, dual-wing separation, and JSON `old_value`/`new_value` audit snapshots
- **144** indexes (`66` clustered PKs + `78` non-clustered/filtered indexes)

---

## Requirements
- **Microsoft SQL Server** (Express or Developer Edition; Mixed Mode SQL auth enabled for `cv_app`) and the `sqlcmd` CLI tool
- **Node.js 18+** (for the Express API and React web app in `report_app/`)

## Database Build
Run from the repository root (replace `.\SQLEXPRESS` with your instance name):

> **Warning:** `build_all.sql` drops and recreates the target database. Always back up any live presentation database before rebuilding, or build into a separate disposable database when running automated test suites.

```powershell
sqlcmd -S .\SQLEXPRESS -E -C -b -I -i build_all.sql
```

- The `-I` switch (`QUOTED_IDENTIFIER ON`) is required for filtered unique indexes and persisted computed columns.
- All 139 schema, seed, logic, view, trigger, index, and security scripts execute in deterministic dependency order.

## Least-Privilege App Login (`cv_app` / `r_app`) Setup
`build_all.sql` executes `sql/05_security/grants_cv_app.sql` and `sql/05_security/grants_cv_app_c.sql`, configuring server login `cv_app` and database role `r_app` with:
- `EXECUTE` only on audited stored procedures and helper functions
- `SELECT` only on audited views (including `dbo.v_case_summary`, `dbo.v_incident_etags`, `dbo.v_auditor_activity`, `dbo.v_prosecution_queue`) and operational read tables
- **Zero** direct `INSERT`/`UPDATE`/`DELETE` table permissions (every write routes through audited stored procedures)
- Explicit `DENY SELECT, INSERT, UPDATE, DELETE` on `dbo.user_accounts`, `dbo.complaint_etags`, and `dbo.audit_logs` (the `/api/audit` route reads safely via `dbo.v_auditor_activity` ownership chaining)

Set a strong password for `cv_app` once after building:
```powershell
sqlcmd -S .\SQLEXPRESS -E -C -b -I -Q "ALTER LOGIN cv_app WITH PASSWORD = '<your-strong-password>';"
```

## Environment Variables (`report_app/.env`)
Copy `report_app/.env.example` to `report_app/.env` and configure:

| Variable | Description | Example |
| :--- | :--- | :--- |
| `DB_SERVER` | SQL Server host/instance | `localhost` |
| `DB_PORT` | SQL Server TCP port | `1433` |
| `DB_NAME` | Database name | `casevault` |
| `DB_USER` | Least-privilege app login | `cv_app` |
| `DB_PASSWORD` | Password set via `ALTER LOGIN cv_app` | *(your strong password)* |
| `SESSION_SECRET` | **Required** (`>= 16` chars; app refuses to start if unset) | *(64-char random hex)* |
| `PORT` | HTTP server port | `3000` |

Generate a secure `SESSION_SECRET`:
```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

## Running the Web Application
Terminal 1 — Express API & built React frontend (`http://localhost:3000`):
```powershell
cd report_app
copy .env.example .env
# Edit .env with DB_USER=cv_app, DB_PASSWORD, and SESSION_SECRET
npm install
node server.js
```

Terminal 2 — React client (development server or production build):
```powershell
cd report_app/client
npm install
npm run dev      # development with Vite HMR
# or: npm run build  (builds dist/ served directly by report_app/server.js)
```

## Running Automated Verification Suites
See [docs/test_order.md](docs/test_order.md) and [docs/TEST_VERIFICATION_REPORT.md](docs/TEST_VERIFICATION_REPORT.md) for full details. Quick commands against a disposable test database:

```powershell
# 1. SQL Verification Suites (43/43 suites in sql/06_tests/)
sqlcmd -S .\SQLEXPRESS -d casevault_test_final -E -C -b -I -i sql/06_tests/test_phase15_pakistan_compliance.sql
sqlcmd -S .\SQLEXPRESS -d casevault_test_final -E -C -b -I -i sql/06_tests/test_phase16_final_integrity.sql

# 2. Live Express API & 24-Account RBAC Verification (with server.js running under r_app)
cd report_app
node check_api.js        # 37/37 read, audit view, hierarchy & periodic report endpoints
node check_roles.js      # 384/384 RBAC, scope, summary-only & Beat-area checks across 24 demo accounts
node check_compliance.js # 33/33 end-to-end compliance, multi-suspect, PCPSA s.9(6) & Art. 18A checks
```

## Documentation Index
- [docs/PAKISTAN_POLICE_COMPLIANCE.md](docs/PAKISTAN_POLICE_COMPLIANCE.md) — Verified legal references, Lahore Directory reconciliation, statutory vs. SOP vs. academic scope
- [docs/FINAL_EVALUATION_REPORT.md](docs/FINAL_EVALUATION_REPORT.md) — Comprehensive DBMS audit, rubric scoring, architecture review & known limitations
- [docs/TEST_VERIFICATION_REPORT.md](docs/TEST_VERIFICATION_REPORT.md) — Exact live SQL, API, least-privilege `r_app`, and headless Chromium browser E2E test results
- [docs/FINAL_CHANGELOG.md](docs/FINAL_CHANGELOG.md) — Complete itemized changelog across SQL, API, React Digital Case Dossier UI, tests & docs
- [docs/VIVA_PREPARATION.md](docs/VIVA_PREPARATION.md) — 60 professor viva questions & statutory/DBMS answers
- [docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md) — 12–15 minute live evaluation walkthrough & synthetic demo account sheet
- [docs/police_hierarchy.md](docs/police_hierarchy.md) — Dual-wing Lahore hierarchy, independent Public Prosecution Service, 12 ranks & 20 designations
- [docs/case_workflow.md](docs/case_workflow.md) — 5-stage primary lifecycle, 7-stage s.173/PCPSA prosecution pipeline & error code reference (`50601–50625`)
- [docs/seed_counts.md](docs/seed_counts.md) — Exact verified row counts across all 66 tables
- [docs/test_order.md](docs/test_order.md) — Ordered execution guide for all 43 SQL suites, 3 API suites & React build

## Team Contributions (From Git History)
| Member | Contributor | Focus Areas |
| :---: | :--- | :--- |
| **A** | Umm-e-Aimen | Core relational schema, indexes, SQL Server logins/roles, auditor/analytics views & core security tests |
| **B** | areeshabadar-29 | Punjab Police dual-wing Lahore hierarchy, RBAC engine, FIR/custody/remand/bail/s.173/Art. 18A/Public Prosecutor procedures & triggers, E-Tag tracker, historical Challan SLA, AI section assistant, Express API, redesigned Digital Case Dossier UI & compliance test suites |
| **C** | Manahil Amin | Evidence & Malkhana chain-of-custody, officer leave cover, s.161/s.164 statements, PFSA forensics, Warrants & Proclaimed Offenders, SHA-256 integrity verification, Urdu/RTL localization & mobile beat view |

### Troubleshooting: SQL Server Express Memory Tuning
If SQL Server Express on a low-memory laptop experiences query memory pressure (`RESOURCE_SEMAPHORE`), configure once and restart the SQL Server service:
```powershell
sqlcmd -S .\SQLEXPRESS -E -C -Q "EXEC sp_configure 'show advanced options',1; RECONFIGURE; EXEC sp_configure 'min server memory (MB)',768; EXEC sp_configure 'max server memory (MB)',1400; RECONFIGURE;"
sqlcmd -S .\SQLEXPRESS -d casevault -E -C -Q "ALTER DATABASE casevault SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE; EXEC sp_updatestats;"
```
