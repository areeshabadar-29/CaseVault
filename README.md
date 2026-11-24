# CaseVault
# CaseVault

Police case management database in MySQL.

## Requirements
- MySQL 8.0.16 or later (CHECK constraints and recursive CTEs)
- Engine InnoDB, character set utf8mb4

## Build
Run from the repo root:

    mysql -u root -p -e "DROP DATABASE IF EXISTS casevault; CREATE DATABASE casevault CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;"
    mysql -u root -p casevault < build_all.sql

## Ownership
| Member | Role | Name |
| --- | --- | --- |
| A | Foundation and Security | (fill in) |
| B | Incidents and Cases | (fill in) |
| C | People and Evidence | (fill in) |

Rules: see docs/conventions.md. Work reaches main only through a pull request.