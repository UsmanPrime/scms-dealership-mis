# SCMS Project Handoff

This file brings a new assistant (ChatGPT or Codex) up to date on our Database Systems project. Read it fully before doing anything.

## 1. Project and team

* Project: Smart Car Showroom Management Information System (SCMS), Database Systems semester project, FAST NUCES Islamabad.
* Group (two members only): Usman Ibrahim 24i-2038, Alishba Inam 24i-2036.
* Deadline: 28 November 2026. Late submission gets zero. Demos and viva follow in the next week.
* Submission: one ZIP named exactly `24I-2038_24I-2036.zip` (a wrong name costs 5 marks).
* Viva rule: every member must be able to explain every part. Each question a member cannot answer costs that member 5 marks. Prefer simple solutions we can defend over clever ones.
* AI tools are allowed by the instructor. Plagiarism gets zero, so the repo stays private until after the demos.

## 2. Source documents (in the repo)

* `docs/requirements.md`: full text of the project statement and the deliverables and rubric. This is the authority on what is required.
* `docs/PLAN.md`: the master plan (stack, entity list, flows, data, UI direction, schedule, viva questions). Its Part D prompts were written for Claude Code; the updated versions for Codex are in `docs/REMAINING_PROMPTS.md`.
* `docs/design/conceptual_model.md`: the single source of truth for entities, attributes, relationships, status machines, business rules (BR01 to BR43), roles and permissions, and open questions (OQ1 to OQ20). Every later phase builds from it and updates it if the schema changes.
* `docs/design/erd_layout_plan.md`: grid layout plan for the ERD pages.
* `docs/viva/phase1_notes.md`: plain explanation of the model plus viva Q&A.
* `AGENTS.md` (copy of `CLAUDE.md`): durable rules for any coding agent working in the repo.
* Course material: Elmasri and Navathe slides and chapters (ch 1 to 7 SQL, ch 9 ER to relational mapping, ch 14 normalization, ch 20 transactions) and Lecture 8 on keys. The ERD notation and the normalization steps must follow these.

## 3. Rubric (100 marks)

ERD 8, Relational schema 5, Normalization 7, SQL (DDL, DML, queries) 12, Transactions 10, Triggers 8, Views and latency 8, Indexing 8, Frontend 12, Design rationale 6, MIS dashboards 6, Viva and integration 10.

Required ZIP folders: `01_ERD/ 02_Schema/ 03_Normalization/ 04_SQL/ 05_Transactions/ 06_Triggers/ 07_Views/ 08_Indexing/ 09_Frontend/ 10_Design_Rationale/ 11_MIS_Reports/ 12_Demo/` and a root `README.md` (members, roll numbers, setup and run steps, DBMS, login credentials for each role).

## 4. Fixed technical decisions

| Area | Decision |
|---|---|
| DBMS | SQL Server 2022 (same as the course lab), database `ScmsDB`, T-SQL only, SSMS for screenshots |
| Scripts | Numbered scripts in `db/` run by `db/run_all.cmd` or `db/run_all.sh` with sqlcmd (`-b -I -C -f 65001`). Every script after 00 starts with `USE ScmsDB; GO`. No sqlcmd only syntax so SSMS can run them. Re-runnable (DROP IF EXISTS, CREATE OR ALTER). Submission SQL files are copies built from `db/`. |
| Database options | ALLOW_SNAPSHOT_ISOLATION ON, READ_COMMITTED_SNAPSHOT OFF (discussed in transactions phase) |
| Naming | PascalCase singular tables, snake_case columns, PK_, FK_Child_Parent, CK_, UQ_, DF_, IX_, UX_, trg_Table_Purpose, usp_Verb_Noun, vw_Audience_Subject, fn_Name |
| Procedures | SET NOCOUNT ON; SET XACT_ABORT ON; TRY, BEGIN TRAN, COMMIT; CATCH: rollback when XACT_STATE() <> 0, then log to TransactionLog AFTER the rollback, then THROW. Custom errors 50000 to 50999 listed in `db/errors.md`. |
| Triggers | Multi row safe and set based on inserted/deleted, never scalar variables from inserted |
| App user in DB | SESSION_CONTEXT key `app_user_id`, set by the backend on the same connection before each procedure call |
| Security | bcrypt password hashes; CNIC, phones, lease reference encrypted with a symmetric key (AES_256) protected by a certificate, plus SHA2_256 hash columns for lookups; masked views; SQL Server database roles with column level DENY (consultants cannot see purchase_cost) |
| Concurrency | Booking: UPDLOCK, HOLDLOCK on the vehicle row plus filtered unique index `UX_Booking_ActiveVehicle` (one active booking per vehicle). Consultant assignment: UPDLOCK, READPAST queue pattern. |
| Real time | Triggers write to `EventOutbox`; backend polls every 1 to 2 s and pushes via Socket.IO |
| Backend | Node.js 20, Express, TypeScript, mssql, socket.io, bcrypt, jsonwebtoken (httpOnly cookie), zod, helmet |
| Frontend | React 18, Vite, TypeScript, React Router, React Query, Framer Motion, Recharts, TanStack Table, CSS Modules with CSS variables (no Tailwind, no UI kit) |
| UI direction | "Dealer floor operations console": warm off white, graphite, ONE signal orange accent, semantic status colours only; IBM Plex Sans + IBM Plex Mono; dense ERP style tables, drawers, Kanban lead pipeline, live bay board, ticking stock numbers. Avoid AI design tells: purple/blue gradients, glassmorphism, glows, gradient text, emoji labels, uppercase tracked micro labels everywhere, pulsing dots, identical card grids. |
| Diagrams | draw.io, black and white only, 1 px black stroke, white fill, Helvetica, no shadows or rounded corners. ERD in Chen notation with (min,max) as in Elmasri and Navathe; relational schema in textbook style (row of attribute cells, PK underlined, FK arrows). |
| Data context | Pakistan: Islamabad, Rawalpindi, Lahore, Karachi, Peshawar, Multan, Faisalabad; Toyota, Honda, Suzuki, Hyundai, KIA, Changan, MG, Haval; PKR; CNIC 12345-1234567-1; banks Meezan, HBL, MCB, Alfalah, UBL. Bulk volumes for performance tests (about 300k inquiries, 1M status history rows, 500k ledger rows). |
| Writing | Plain natural English, short sentences, first person plural, as careful students. No em dashes, no en dashes, no dash used as a sentence break, no marketing words, no emoji. |

## 5. Progress so far

| Phase | Status | Output |
|---|---|---|
| 0 Skeleton | Done | Folders, `CLAUDE.md`, `db/00_create_database.sql`, `db/run_all.*`, `db/errors.md`, `.gitignore`, `README.md` placeholder |
| 1 Conceptual model | Done, pushed (Push 1 by Usman) | `conceptual_model.md`: 46 entity types (24 core, 22 supporting), 50 tables after mapping (adds CustomerPhone, RolePermission, BranchStock, ServiceJobPart), 111 relationships (3 identifying: HAS_BAY, CONTAINS, ITEMISES; 1 unary REVERSES), 9 status machines, BR01 to BR43, 20 open questions with assumptions |
| 2a ERD | Implementation complete, awaiting review before Push 2 by Usman. NOT pushed. | `01_ERD/ERD.drawio` and `01_ERD/ERD.pdf`, 11 validated pages. Actual PNGs in ignored previews. Generation, coverage and export validators in `tools/diagrams/`. |
| 2b to 16 | Not started | Prompts in `docs/REMAINING_PROMPTS.md` |

Key modelling decisions already made: weak entities ServiceBay (owner Workshop, partial key bay_no), InvoiceLine, ProcurementOrderLine; specializations Employee to SalesConsultant (disjoint, partial), Vehicle to UsedVehicleDetail (partial), InventoryItem to Part and Accessory (disjoint, total); ApprovalPolicy table for thresholds; SystemAlert as one alert inbox; StatusTransition lookup used by status guard triggers; self approval blocked by trg_ApprovalAction_NoSelfApproval (not a CHECK); negative stock blocked in trg_StockMovement_Apply and trg_ServiceJobPart_IssueStock with a CHECK on BranchStock as safety net; Reserved to Sold done in usp_RecordPayment when payments reach net payable or a lease disbursement is recorded; Delivered only via usp_DeliverVehicle.

Assumptions to confirm with the instructor if possible: OQ1 approval thresholds, OQ12 lease disbursement clears the balance, OQ15 Administrator approves discounts. OQ18 assumes SQL Server Agent for scheduled jobs; Agent does not exist in SQL Server Express, so check the edition before Phase 6.

## 6. Phase 2a validation and review

1. We installed official draw.io Desktop 32.6.10 x64 portable at `D:\tools\drawio\draw.io.exe`. Its ZIP SHA-256 matches the official release digest. Downloads stay in `D:\tools\downloads`. The dedicated validation environment is `D:\tools\python-venvs\scms-diagrams`.
2. The ERD now has six Chen/EER pages followed by five logical subject pages. All five logical pages have zero crossings. They contain 50 complete tables, 117 FK connectors and 117 explicitly labelled reference stubs. The ServiceJob to ServiceBay connector names both composite FK columns.
3. Coverage validation confirms all 46 conceptual entities, 24 core entities and 111 documented relationships. These comprise 108 detailed diamonds, three specializations and the unary REVERSES relationship. All three identifying relationships and all participation values are checked.
4. We visually inspected all 11 actual draw.io PNGs. Total participation renders cleanly with `shape=link`. The final PDF has 11 valid pages, is 879876 bytes and passes content, page order and clipping checks.
5. The layout checker reports no overlapping shapes, edges through unrelated shapes, outside-page content, colour violations or label conflicts. Chen crossing counts are 12, 0, 1, 9, 0 and 14. There are 59 advisory Chen spacing warnings. They are retained openly in the report; no logical crossing exception is needed.
6. The overview ownership note is fixed. `tools/diagrams/preview/` is now ignored. Rebuilding and detailed page counts are in `docs/design/erd_layout_plan.md`.
7. Verified model inconsistencies and later-prompt mismatches are recorded in `docs/design/phase2a_review.md`. The approved correction preserves OQ2: AppUser.employee_id is not UNIQUE, and R03 is AppUser (1,1) to Employee (0,N), N:1. R02, R70, R95 and R107 now declare UNIQUE where not NULL on their nullable FKs. All 19 remaining 1:1 relationships were audited with no further omissions. Phase 3 must use filtered unique indexes with WHERE column IS NOT NULL for nullable uniqueness. The conceptual model changed and must be re-uploaded to ChatGPT project sources. Future mapping, DDL, account seeding and authentication assumptions must follow it. Other settled decisions are unchanged.
8. Phase 2a implementation is complete and ready for review. Push 2 remains pending for Usman. Phase 2b is next and has not started. No Git command was run by the coding agent.

## 7. Git workflow

Repo: `https://github.com/UsmanPrime/scms-dealership-mis` (private). Both GitHub accounts are logged into the gh CLI on one machine. The repo lives inside OneDrive (folder set to "Always keep on this device"; pause OneDrive sync during npm install). The coding agent must NEVER run git; we commit and push ourselves.

Usman:
```
gh auth switch --user UsmanPrime
git add -A
git -c user.name="Usman Ibrahim" -c user.email="uarmy285@gmail.com" commit -m "MESSAGE"
git push
```
Alishba:
```
gh auth switch --user alishba-1805
git add -A
git -c user.name="Alishba Inam" -c user.email="I242036@isb.nu.edu.pk" commit -m "MESSAGE"
git push
```

Push plan (5 each):

| Push | After phase | By | Message |
|---|---|---|---|
| 1 | 0 + 1 | Usman | Project structure and conceptual data model (DONE) |
| 2 | 2a | Usman | ER diagram in Chen and crow's foot notation |
| 3 | 2b | Alishba | Relational mapping, schema diagram and normalization |
| 4 | 3 + 4 | Alishba | DDL, database roles and sample plus bulk data |
| 5 | 5 + 6 | Alishba | Queries, transactions and concurrency tests |
| 6 | 7 | Usman | Triggers with use cases and test output |
| 7 | 8 + 9 | Alishba | Views, indexes and performance benchmarks |
| 8 | 10 + 11 + 12 A/B | Usman | API, design system, sales, inventory and admin screens |
| 9 | 12 C/D + 13 | Alishba | Workshop, finance, approvals and MIS dashboards |
| 10 | 14 to 16 | Usman | Integration, design rationale and README |

## 8. Schedule

| Day | Date | Work |
|---|---|---|
| 2 | Tue 17 Nov | Fix ERD, Push 2; Phase 2b, Push 3 |
| 3 | Wed 18 Nov | Phases 3 and 4, Push 4 |
| 4 | Thu 19 Nov | Phases 5 and 6 with SSMS screenshots, Push 5; Phase 7, Push 6 |
| 5 | Fri 20 Nov | Phases 8 and 9, Push 7; start Phase 10 |
| 6 | Sat 21 Nov | Phases 10 and 11 |
| 7 to 8 | 22 to 23 Nov | Phase 12 A to D, Pushes 8 and 9 |
| 9 | Tue 24 Nov | Phases 13 and 14 |
| 10 | Wed 25 Nov | Phase 15, convert reports to PDF, paste screenshots |
| 11 | Thu 26 Nov | Demo video, viva drill |
| 12 | Fri 27 Nov | Clean database rerun, Phase 16, submit a day early |
