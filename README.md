# CaseVault
# CaseVault

Police case management database in MySQL.

## Requirements
- Microsoft SQL Server (any current version) with SSMS, or the sqlcmd tool

## Build
Run from the repo root (replace localhost with your instance name if needed, such as .\SQLEXPRESS):

    sqlcmd -S localhost -E -b -i build_all.sql

This drops and recreates the casevault database, then creates all tables and loads the seed data.
In SSMS: Query menu, turn on SQLCMD Mode, open build_all.sql, run it from the repo folder.
## Ownership
| Member | Role | Name |
| --- | --- | --- |
| A | Foundation and Security | (fill in) |
| B | Incidents and Cases | (fill in) |
| C | People and Evidence | (fill in) |

Rules: see docs/conventions.md. Work reaches main only through a pull request.