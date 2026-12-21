# CaseVault

Punjab Police case-management database and web application built on **Microsoft SQL Server (T-SQL)**, Node.js/Express, and React (`report_app/`).

## Requirements
- **Microsoft SQL Server** (Express or Developer Edition) and the `sqlcmd` CLI tool
- **Node.js 18+** (for the Express API and React web app in `report_app/`)

## Database Build
Run from the repository root (replace `localhost` with your instance name, e.g. `.\SQLEXPRESS`):

```powershell
sqlcmd -S localhost -E -C -b -I -i build_all.sql
```

- The `-I` switch (`QUOTED_IDENTIFIER ON`) is required because filtered unique indexes (such as `persons.national_id`) require it.
- All schema, seed, logic, view, trigger, index, and security files are idempotent and run in deterministic order (seeds run before triggers).

## Least-Privilege App Login (`cv_app` / `r_app`) Setup
`build_all.sql` runs `sql/05_security/grants_cv_app.sql`, which creates the least-privilege server login `cv_app` and database role `r_app` with:
- `EXECUTE` only on the audited stored procedures and `dbo.fn_officer_can` / `dbo.fn_get_setting_int`
- `SELECT` only on the audited views (including `dbo.v_case_summary` and `dbo.v_incident_etags`) and read-only lookup/operational tables
- **Zero** direct `INSERT`/`UPDATE`/`DELETE` table grants (all writes go through stored procedures)
- Explicit `DENY SELECT, INSERT, UPDATE, DELETE` on `dbo.user_accounts`, `dbo.complaint_etags`, and `dbo.audit_logs`

No production password is hard-coded in committed files. After running `build_all.sql`, set a strong password for `cv_app` once:

```powershell
sqlcmd -S localhost -E -C -b -I -Q "ALTER LOGIN cv_app WITH PASSWORD = '<your-strong-password>';"
```

## Environment Variables (`report_app/.env`)
Copy `report_app/.env.example` to `report_app/.env` and configure all variables:

| Variable | Description | Example |
| :--- | :--- | :--- |
| `DB_SERVER` | SQL Server host/instance | `localhost` |
| `DB_PORT` | SQL Server TCP port | `1433` |
| `DB_NAME` | Database name | `casevault` |
| `DB_USER` | Least-privilege app login | `cv_app` |
| `DB_PASSWORD` | Password set via `ALTER LOGIN cv_app` | *(your strong password)* |
| `SESSION_SECRET` | **Required** (>= 16 chars; app refuses to start if unset) | *(64-char random hex)* |
| `PORT` | HTTP server port | `3000` |

Generate a secure `SESSION_SECRET`:
```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

## Running the Web App
Terminal 1 — API & built frontend (`http://localhost:3000`):
```powershell
cd report_app
copy .env.example .env
# Edit .env with DB_USER=cv_app, DB_PASSWORD, and SESSION_SECRET
npm install
node server.js
```

Terminal 2 — React client (dev server or production build):
```powershell
cd report_app/client
npm install
npm run dev      # development with Vite HMR
# or: npm run build  (builds dist/ served directly by report_app/server.js)
```

## Running Tests
See [docs/test_order.md](docs/test_order.md) for the exact execution order. Quick commands:

```powershell
# 1. Fresh database build
sqlcmd -S localhost -E -C -b -I -i build_all.sql

# 2. Run Phase 1-3 & FYP SQL verification suites (every test prints PASS/FAIL)
sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase1_permissions.sql
sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase2_security.sql
sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase3_schema.sql
sqlcmd -S localhost -d casevault -E -C -b -I -i sql/06_tests/test_phase13_fyp_b.sql

# 3. Live Express API & 20-account RBAC verification (with server.js running)
cd report_app
node check_api.js
node check_roles.js
```

## Documentation
- [docs/police_hierarchy.md](docs/police_hierarchy.md) — 19 posts, 6 Lahore divisions, circles, stations, dual-wing chains & permission matrix
- [docs/data_dictionary.md](docs/data_dictionary.md) — Tables, columns, constraints, and views
- [docs/test_order.md](docs/test_order.md) — Full SQL, API, and frontend test guide
- [docs/conventions.md](docs/conventions.md) — Coding and schema conventions

## Ownership
| Member | Role | Name |
| --- | --- | --- |
| A | Foundation and Security | (fill in) |
| B | Legal workflow, citizen E-Tag tracker, printable documents, Challan SLA, AI section assistant (B1 to B5) | (fill in) |
| C | Forensics (PFSA), warrants and PO watch-list, SHA-256 integrity verifier, Urdu/RTL interface, mobile Beat view with GPS and voice (C1 to C5) | (fill in) |

Rules: see [docs/conventions.md](docs/conventions.md). Work reaches `main` only through a pull request.

### Troubleshooting: slow screens or "Timeout: Request failed to complete"
SQL Server Express on a low-memory laptop can starve heavy queries (`RESOURCE_SEMAPHORE`). Fix once per machine, then restart SQL Server:
```powershell
sqlcmd -S .\SQLEXPRESS -E -C -Q "EXEC sp_configure 'show advanced options',1; RECONFIGURE; EXEC sp_configure 'min server memory (MB)',768; EXEC sp_configure 'max server memory (MB)',1400; RECONFIGURE;"
sqlcmd -S .\SQLEXPRESS -d casevault -E -C -Q "ALTER DATABASE casevault SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE; EXEC sp_updatestats;"
```
The API pool and the 60-second request timeout are set in `report_app/server.js`.
