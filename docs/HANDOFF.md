# SCMS Project Handoff

## Push 10 final integration

We published the six reviewed frontend files in `D:\SCMS-WebVerifyRuntime` and started both restricted processes. The loopback console at `http://127.0.0.1:3080` reads and writes only `localhost\SCMS2022 / ScmsDB_WebVerify`. We matched all five live MIS responses and CSVs to clone SQL and captured five live Edge screenshots before the tagged workflow smoke. The existing verifier passed all nine accounts and five role dashboards, and the restricted runner passed 23 SQL checks and the timeout and reconnect checks. Live `ScmsDB` still has 39,000 deliveries and zero web procedures. See the [MIS guide](../11_MIS_Reports/README.md) and the [final verification record](../12_Demo/PUSH10-Verification.md).

This file brings a new assistant (ChatGPT or Codex) up to date on our Database Systems project. Read it fully before doing anything.

## Push 9 application handoff

We deployed the reviewed bridge only to `ScmsDB_WebVerify` and prepared `D:\SCMS-WebVerifyRuntime` after approval. Both restricted Windows accounts passed the application-file checks. The protected HTTP regression and Edge run passed all nine demo logins and the financed purchase-to-service path. The [Push 9 evidence](../09_Frontend/PUSH9-EVIDENCE.md) records the outcomes and remaining acceptance checks. The live counts matched the baseline.

Finalization moved both restricted processes to the signed Node 24.22.3 binary inside the protected runtime. The runner passed 23 individual SQL checks. The final smoke passed the audited Admin edits, browser pagination and approval, and the financed purchase-to-service reconciliation. The separate Edge expiry test passed and the disposable ACL rehearsal restored the saved permissions. We retained ten genuine screenshots and left the console on loopback. We documented the unmeasured interval between capability consumption and dispatch.

We installed the corrected bridge on `localhost\SCMS2022 / ScmsDB_WebVerify`. We ran the existing transaction, trigger, view and index batches through a clone-pinned connection. The clone has 19 enabled triggers, five views and both Phase 9 indexes. Its pre-existing table counts and application account fingerprint matched before and after deployment. The runner has five fixed execution entry points. The issuer has identity lookup and capability issuance. The application runs as two Windows processes, and SQL consumes operation-bound capabilities before the business transaction starts. The live database remains on Push 8. The [console guide](../09_Frontend/README.md) gives the remaining real-account security and workflow checks.

We used the published Push 8 baseline at `47399b91aad996e9fe624d6d74a8abd86b5221c2`. We added a single Node web process and a separate application access script. We reused the existing SQL driver, role grants, reports and transaction procedures. The browser uses plain HTML, CSS and JavaScript. Setup, the dedicated Windows database identity, the test commands and the demo steps are in the [console guide](../09_Frontend/README.md).

The application bridge delegates protected calls to the database role for the signed-in user. We tested both workshop accounts in sequence through the HTTP API on a one-connection pool. We checked the reused SQL session, the cleared context and a denied cross-branch part issue. The main workshop account has an empty board because its branch has no open jobs. The Peshawar account has seeded open work and is the better choice for the viva.

On a restored copy of ScmsDB, we passed all nine demo logins, the sales-to-service lifecycle, the vehicle transfer approval cycle, parts order approval, stock transfers and part issues. A payment retry caused one ledger posting, a parts transfer retry caused two paired movements, and a part issue retry caused one issue movement. Edge verified the inquiry form, sales chart filtering and an automatic stock update. We removed the verification database after the run. Our live catalog, permission and row-count comparison matched the Push 8 evidence, including all nine accounts and all index definitions.

Any future live deployment requires separate database-owner approval. The console supports Administrator edits for branch display names and employee first and last names. Staff accounts remain an inspection screen. Procurement receiving, budget screens, full MIS reporting, final rationale and packaging remain outside this push. The team assigned Push 9 to Usman based on actual work and review responsibility. We leave the separate untracked Phase 6 replay file outside Push 9.

## Phase 9 handoff, 21 November 2026

We started from published Push 7 at `bbc561d89dde11e191ebfc68d517f2848185a445`. The contribution plan in [PLAN.md](PLAN.md) assigns indexing to Alishba Inam (24i-2036, `alishba-1805`). Push 8 awaits her approval and our manual commit and push.

We added two nonclustered indexes in `db/23_indexes.sql` and copied the script to [08_Indexing/indexes.sql](../08_Indexing/indexes.sql). The composite Vehicle index supports available stock by branch and variant. The single key on FinancialTransaction supports timestamp ranges. We tested an item type index and rolled it back after the plan and logical reads stayed the same. The [indexing report](../08_Indexing/Indexing_Report.pdf) contains the exact read queries, measured plans and write results.

We deployed the submission script twice on `localhost\SCMS2022` and verified the existing backup with `RESTORE VERIFYONLY WITH CHECKSUM`. We compared all read results, the 101 previous index definitions, constraints, SQL permissions and row counts across 50 tables. All 19 triggers remained enabled and all nine demo accounts matched the baseline. The existing view, booking, payment and stock checks passed. The write fixtures rolled back. SQL Server can consume identity and sequence values during rollback.

We kept the raw SQL, STATISTICS outputs, actual `.sqlplan` files, catalog snapshots and run summary in `D:\SCMS_Local\temp\phase9-20261121-154552`. The existing untracked Phase 6 replay script stays outside Push 8.

## Phase 8 handoff, 21 November 2026

We started from published Phase 7 at `74652841010853a6f42c2a971263f11dca8d4bff`. The contribution plan assigns Phase 8 to Alishba Inam. Push 7 awaits technical review and her approval of the contributor identity and authorship.

We added five ordinary views in `db/22_views.sql` and copied that file to `07_Views/views.sql`. They cover consultant vehicle availability, a finance ledger summary, delivered sales by branch and model, branch item stock, and the branch-scoped workshop board. The [Phase 8 report](../07_Views/View_Latency_Report.pdf) records the role grants, SQL examples, actual outputs, measurement protocol and actual plan observations. See [database setup](database_setup.md#phase-8-views) for reproduction.

We deployed the submission SQL twice on ScmsDB and verified the prior backup with RESTORE VERIFYONLY. All 25 role-to-view checks matched the grant matrix. All 25 direct sensitive reads were denied. The workshop board matched the branch scope. Report totals reconciled. The 42 Phase 7 EXECUTE grants still matched the SQL source across 18 public entries. Booking, payment and stock movement passed a rollback smoke test. We created no permanent benchmark fixtures. The five benchmark pairs returned equal rows and identical physical plan hashes on the loaded data. The benchmark used warm cache and ordinary views. Indexing work remains outside Phase 8.

The existing untracked Phase 6 replay script remains separate from Push 7.

## Phase 7 handoff, 21 November 2026

Push 5 is on `main` at `0607aae`, authored by Alishba Inam. Phase 7 has 19 triggers and 18 verified procedure entry points. We recorded the deployment and rollback checks, 29 integrity checks, five earlier role checks, 35 earlier report batches, and the two-session stock result. The [Phase 7 report](../06_Triggers/Triggers_Report.pdf) and [SQL Server evidence](../06_Triggers/SQL_Server_Evidence.txt) cover all seven Deliverable 6 behaviors from the original DOCX rubric. The original project DOCX permits AI tools and penalizes plagiarism separately. It specifies submission through Google Classroom by 28 November 2026.

Push 6 awaits Usman's explicit review approval and verified identity confirmation. Outbox publishing and broader auditing remain deferred. Phase 8 is next after review. It requires `07_Views/views.sql` and `07_Views/View_Latency_Report.pdf`, including role-specific and reporting views and measured latency against base-table queries. See the [Phase 7 handoff](../06_Triggers/Phase7_Handoff.md) for deployment, verification and viva notes. The sections below record the earlier phases.

## Current handoff, 18 November 2026

Phase 2b Push 3 was completed by Alishba, commit 004d8c2, as reported by the team. Phase 3 is implemented and executed on the separate SQL Server 2022 Developer instance `localhost\SCMS2022`, version 16.0.1000.6. The existing SQL Server 2025 Express lab instance remains intact. We detected SSMS 22.9.1 at `D:\tools\SQL Server Management Studio\Common7\IDE\SSMS.exe`. We use Windows authentication and the existing ODBC sqlcmd.

Two complete deployments exited 0. Live validation confirms 50 tables, 472 physical columns, 50 primary keys, 117 trusted foreign keys, 202 CHECKs, 101 defaults and 24 filtered unique indexes. All 102 permissions and 234 exact grants match the approved manifest. All 24 invalid constraint tests passed. Encryption, normalized hashing, masking, lead scoring and explicit permission tests for all five database roles passed. The execution ledger is `db/tests/phase3_execution.json`. The report is `04_SQL/Phase3_Execution_Report.md`. Setup and secret provisioning are in `docs/database_setup.md`.

No conceptual model change was needed. Phases 6 to 8 still supply procedures, triggers and scoped role views. BR12's account versus employee self-approval issue remains recorded for review. SQL Server Agent is installed for SCMS2022 but stopped. No jobs were created. SSMS screenshot placeholders are explicit in the report. The database scripts and SSMS verification script executed against the actual engine. Screenshots remain a presentation task.

Phase 4 data was loaded on the same SCMS2022 instance. The schema deployment and data load have separate commands. We use `db/load_data.cmd` in demo, 1 percent or full mode. The numbered DML sources are copied into `04_SQL/dml.sql`. The local setup guide has the exact mode names and SSMS commands.

The five demo stories trace a leased Civic sale with first service, a discounted Corolla sale, a lost Swift lead, a pending transfer and an overdue warranty job. The final audit measured 60,000 distinct booked inquiries (20.00 percent) and 39,000 delivered inquiries (13.00 percent) across 300,000 inquiries. No inquiry has repeated bookings. We kept the booking and vehicle links. The workshop extension added parts to 3,144 existing closed repair and warranty jobs and posted their warranty costs. The ledger now has 501,825 rows and 3,146 jobs have parts. The full DML is rerunnable. See `04_SQL/data_load_report.txt` and `db/tests/02_data_validation_output.txt` for the load evidence.

Alishba Inam (`alishba-1805`) completed Push 4 in commit `66b39f4`, as reported by the team. The commit covered DDL, database roles, sample and bulk data. We keep the five pushes per member plan. Both members should be ready to explain the DDL, batch checkpoints and finance reconciliation. Older progress paragraphs below describe the historical Phase 2b handoff.

We completed Phase 5 on the same SQL Server 2022 Developer instance. All 35 query batches succeeded. We verified 32 nonempty results and three valid empty results. The existing data audit passed 29 checks with zero violations. The canonical SQL is `db/12_queries.sql` and its submission copy is `04_SQL/queries.sql`. The catalog, result samples, actual plan summaries and seven SSMS screenshots are in `04_SQL/`. Phase 6 is implemented and verified. Push 5 remains pending for Alishba with the message `Queries, transactions and concurrency tests`.

Phase 6 adds 18 procedure entry points and eight private helpers in `db/20_procedures.sql`. The deployment command ran twice successfully and preserved invoice numbering. The 18-entry-point suite passed. We demonstrated all five isolation levels with distinct SQL Server sessions. The booking race showed a waiting update lock and a single commit. Each of two 50-client runs produced one booking and 49 rejections with 50010. All 29 integrity checks and 35 Phase 5 query batches passed again. The fixture rows were removed. Transaction outcomes remain in TransactionLog.

Phase 7 starts from `05_Transactions/Phase7_Integration_Contract.md`. Move procedure side effects and add their replacement triggers in the same migration. BR12 now checks both account and employee identity. The report, output files and SSMS replay steps are in `05_Transactions/`.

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
| Scripts | Schema scripts 00 to 05 run by `db/run_all.cmd` or `db/run_all.sh`. Phase 4 is opt-in through `db/load_data.cmd`. Both use sqlcmd (`-b -I -C -f 65001`). Every script after 00 starts with `USE ScmsDB; GO`. No sqlcmd only syntax so SSMS can run them. Re-runnable (DROP IF EXISTS, CREATE OR ALTER). Submission SQL files are copies built from `db/`. |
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
| 2a ERD | Complete and pushed by Usman, commit 2471d2e (reported by the team). | `01_ERD/ERD.drawio` and `01_ERD/ERD.pdf`, 11 validated pages. Actual PNGs in ignored previews. Generation, coverage and export validators in `tools/diagrams/`. |
| 2b Mapping and normalization | Complete, Push 3 by Alishba, commit 004d8c2 (team reported). | Mapping, five schema pages, full dictionary and normalization report. See docs/design/phase2b_validation.md. |
| 3 DDL | Complete, executed twice and validated on SQL Server 2022. | `04_SQL/Phase3_Execution_Report.md` |
| 4 Data generation | Complete and audited | `04_SQL/Data_Generation_Report.md`, `04_SQL/data_load_report.txt` |
| 5 Queries | Complete, 35 of 35 executed and verified | `04_SQL/queries.sql`, `04_SQL/query_results.txt`, `04_SQL/Query_Catalog.md`, `04_SQL/SSMS_Evidence/` |
| 6 to 16 | Not started | Prompts in `docs/REMAINING_PROMPTS.md` |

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
8. The team reports Phase 2a pushed by Usman in commit 2471d2e. Phase 2b is now implemented and awaiting review before Push 3 by Alishba. No Git command was run by the coding agent.

## Phase 2b handoff

We produced docs/design/mapping.md, 02_Schema/Relational_Schema.drawio and its five-page PDF, 02_Schema/Relational_Schema.md and its full dictionary PDF, and 03_Normalization/Normalization.md and PDF. Option 8A retains superclass and subclass relations in all three specializations. Weak entities keep their owner-plus-partial composite keys. No n-ary relation was invented. The schema reconciles 50 relations, 472 columns, 117 FK constraints and 118 component arrows, with zero layout failures or crossings on all five pages.

All three PDFs passed validation, and actual PNGs and report samples were inspected. The six normalization examples include lossless join reasoning, dependency preservation, sample anomalies and a separate 3NF-but-not-BCNF teaching example. Inquiry's stored priority dependency is acknowledged rather than misclassified. Rebuilding commands and full results are in docs/design/phase2b_validation.md.

The conceptual model changed: seven monetary types widened to DECIMAL(14,2), and the existing GRANTS.granted_at timestamp definition was made explicit. Re-upload the model to ChatGPT project sources. No entity, relationship, column or key count changed. R03 and the four nullable 1:1 uniqueness corrections remain intact. The final Phase 2b correction resolved Permission.crud_type and BR43 wording. The details below are required input for Phase 3. Phase 3 requires the actual SQL Server instance name, login type, edition and Agent availability. No Phase 3 DDL was written or executed. Push 3 remains pending for Alishba. The five-push-per-member plan is unchanged.

## Final Phase 2b correction

Section 7 of conceptual_model.md now gives 102 atomic permission codes with one CRUD classification each. Compound manage permissions expand only into each role's former CRUD letters. The five roles receive 102, 32, 25, 37 and 38 grants respectively, in Administrator, SalesConsultant, WorkshopManager, InventoryManager and FinanceOfficer order. There are 234 RolePermission seed pairs. docs/design/permission_seed_manifest.json is deterministic and separates seed columns from runtime scope policy. It includes the former matrix as evidence; tools/diagrams/permission_catalog.py and check_final_correction.py reject unintended grant expansion.

Read docs/design/authorization_scopes.md before implementing roles, views or procedures. SESSION_CONTEXT identifies the account; procedures and views must additionally enforce own/branch predicates, state restrictions, masked projections and phone-only decryption. A RolePermission pair alone never proves row-level authorization. Preserve restricted costs, customer PII and finance access. The existing BR12 rule compares accounts, not employees; whether two accounts for one employee should also be barred from self approval is a future policy question, not a change made here.

Read docs/design/constraint_audit.md and its machine-readable inventory before Phase 3. All 224 nonempty dictionary conditions are classified. Same-row CHECKs need explicit NULL guards and field-specific signs. Keys, FKs and filtered unique indexes are separate mechanisms. Cross-row sums, policy checks, stock/ledger propagation and workflow guards remain for the transaction and trigger phases. Sensitive input is validated before encryption; JSON syntax alone does not prove that a payload omits secrets. ServiceJobPart consumed quantity now explicitly requires >= 0 as well as the existing sum bound. No column, type, key, relationship or FK structure changed.

The final-correction validator passes with 46 entities, 111 relationships, 50 tables, 472 columns, 117 FKs and 118 schema arrows. It compares the physical signature and tests 75 NULL/sign combinations without executing SQL Server. Independent coverage, layout, normalization and actual PDF checks pass. ERD and schema diagrams and normalization artifacts are byte-identical to the accepted outputs; only the affected dictionary PDF was regenerated and its new appendix inspected. Rebuild commands and exact PDF results are in docs/design/phase2b_validation.md. The model changed again and must be re-uploaded to ChatGPT project sources. Phase 2b remains implementation complete and ready for review before Alishba's Push 3. Phase 3 is next and has not started.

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

## SCMS Storage Policy

We keep the E: repository and submission files in place. We use `D:\SCMS_Local` for local work and reuse `D:\tools`. Load `tools/env/Enter-SCMS.ps1` before running SCMS tasks. See the [storage policy](SCMS_Storage_Policy.md) and [migration report](SCMS_Storage_Migration_Report.md). Push 5 still belongs to Alishba.
