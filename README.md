# CaseVault
# CaseVault

Police case management database in MySQL.

## Requirements
- Microsoft SQL Server (Express is fine) and the sqlcmd tool
- Node.js 18 or later, for the report app

## Build
Run from the repo root (replace localhost with your instance, for example .\SQLEXPRESS):

    sqlcmd -S localhost -E -C -b -I -i build_all.sql

The `-I` switch is required: persons.national_id uses a filtered unique index, which needs QUOTED_IDENTIFIER on.

## Report app
    cd report_app
    copy .env.example .env
    npm install
    node server.js
Then open http://localhost:3000. The app logs in as the least-privilege `cv_app` database user (role `r_app`). After running `build_all.sql`, set its password via `ALTER LOGIN cv_app WITH PASSWORD = '<your-strong-password>';` and configure `DB_USER=cv_app`, `DB_PASSWORD`, and `SESSION_SECRET` in `report_app/.env`.

terminal2
    cd report_app
    cd client
    npm install
    npm run dev
## Ownership
| Member | Role | Name |
| --- | --- | --- |
| A | Foundation and Security | (fill in) |
| B | Incidents and Cases | (fill in) |
| C | People and Evidence | (fill in) |

Rules: see docs/conventions.md. Work reaches main only through a pull request.