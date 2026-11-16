# Smart Car Showroom MIS: Master Plan and Claude Code Prompt Pack

Group: Usman Ibrahim (24i-2038), Alishba Inam (24i-2036)
Deadline: 28 November 2026 (no extension, demos the week after)
Submission ZIP name: `24I-2038_24I-2036.zip` (wrong name costs 5 marks, so the third `24I-XXXX` slot in the template is simply dropped)

---

## Part A. What the rubric is really asking for

| # | Deliverable | Marks | What earns the full marks (my reading) |
|---|---|---|---|
| 1 | ERD | 8 | Every entity named in the rubric, attributes, (min,max) cardinality, PKs, FKs, readable |
| 2 | Relational Schema | 5 | Chapter 9 mapping, data types, PK underlined, FK arrows |
| 3 | Normalization | 7 | Real FDs, step by step 1NF, 2NF, 3NF, BCNF with reasoning on the MAIN tables |
| 4 | SQL (DDL, DML, queries) | 12 | Constraints everywhere, realistic data, a LARGE data set, queries for all five areas |
| 5 | Transactions | 10 | 3 named transactions, COMMIT and ROLLBACK shown, isolation level stated, concurrent double booking test on the same chassis |
| 6 | Triggers | 8 | Stock, status, audit, business rules, each with use case and before/after output |
| 7 | Views and latency | 8 | Role views, reporting views, measured timings view vs base table |
| 8 | Indexing | 8 | Single and composite, execution plans, timings with and without, insert/update overhead |
| 9 | Frontend | 12 | Login, role dashboards, all forms, approval screens, live stock |
| 10 | Design Rationale | 6 | Justify every decision, including read vs write trade offs |
| 11 | MIS Dashboards | 6 | Five report families with filters and drill down |
| 12 | Viva and integration | 10 | Both members can explain ANY part. Each unanswered question costs that student 5 marks |

The last row matters most for how you work. AI tools are allowed, but both of you have to be able to defend every trigger, every isolation level choice and every index. So the plan below has a viva checkpoint at the end of every phase.

---

## Part B. Key technical decisions (decided once, used everywhere)

### B1. Stack

| Layer | Choice | Why it is defensible in the viva |
|---|---|---|
| DBMS | Microsoft SQL Server 2022 Developer Edition + SSMS | Same as your lab, triggers with `inserted`/`deleted`, real execution plans, indexed views, snapshot isolation |
| Backend | Node.js 20 + Express + `mssql` driver + Socket.IO | Calls stored procedures, so the database logic stays in the database |
| Frontend | React 18 + Vite + TypeScript, Framer Motion, Recharts, TanStack Table, React Query | Heavy, animated, but standard and explainable |
| Auth | bcrypt (cost 12) password hashes, JWT in httpOnly cookie | Encrypted password storage requirement |
| Sensitive data | CNIC, phone, bank lease reference encrypted in SQL Server with a symmetric key (AES_256) protected by a certificate, plus a SHA2_256 hash column for lookups, plus masked views | Satisfies requirement 10 at DATABASE level, which is what a DB course wants to see |
| Real time | Outbox pattern: triggers write to `EventOutbox`, backend polls every 1 to 2 s and pushes through Socket.IO | A stock change made directly in SSMS shows up live in the browser. Excellent demo moment |

### B2. Diagram notation (matches your book and slides)

* **ERD**: Elmasri/Navathe Chen notation exactly as in Chapter 3 and 4 slides. Rectangles for entities, diamonds for relationships, ovals for attributes, key attribute underlined, weak entity in double rectangle with identifying relationship in double diamond, partial key with dashed underline, multivalued in double oval, derived in dashed oval, (min,max) on every edge, EER specialization circle with `d` or `o` for subclasses.
* Because 30+ entities with all attributes in one Chen diagram becomes unreadable, the ERD PDF has:
  * Page 1: Overall ERD (all entities and relationships, key attributes only)
  * Pages 2 to 6: one page per subject area with every attribute (Sales and CRM, Inventory, Workshop, Finance and Approvals, Security and Audit)
  * Page 7: Logical ERD in crow's foot (IE) notation with PK and FK markers on every table. This covers the rubric line "PKs and FKs" which Chen notation does not show by itself
* **Relational schema**: Chapter 9 style (Figure 5.7 / 9.2 style): each relation as a row of attribute boxes, PK underlined, arrows from each FK to the PK it references. Plus a data type table per relation.
* Style rules for every diagram: black 1 px stroke, white fill, no colour, no shadows, no rounded corners, no gradients, one font (Helvetica or Times New Roman, 11 or 12 pt), 10 px grid, orthogonal connectors, no crossing lines where avoidable, generous whitespace, A3 landscape pages.

### B3. Entity list (the schema everything builds on)

Subject area 1, Organisation and Security
1. `Branch` (showroom, workshop or warehouse site; city; monthly budget)
2. `Employee` (superclass)
3. `SalesConsultant` (subclass of Employee: specialization, availability status, discount limit %, commission rate)
4. `AppUser` (login account for an employee, password hash, lockout counters)
5. `Role`, 6. `Permission`, 7. `RolePermission` (M:N, fine grained CRUD permissions such as `booking.create`, `vehicle.cost.read`)

Subject area 2, Sales and CRM
8. `Customer` (CNIC and phone encrypted + hash)
9. `Inquiry` (branch, type, channel, variant of interest, status, priority, lead score, timestamps)
10. `InquiryStatusHistory` (every status change, drives lead response time analytics)
11. `ConsultantAssignment` (historical tracking of who handled which lead, outcome)
12. `TestDrive`
13. `TradeInValuation`
14. `Booking` (agreed price, discount, status)
15. `Delivery`

Subject area 3, Vehicles and Inventory
16. `Make`, 17. `VehicleModel`, 18. `Variant` (normalised catalogue: engine, transmission, fuel, list price)
19. `Vehicle` (chassis/VIN UNIQUE, engine no, colour, year, condition New/Used/TradeIn, current branch, status, purchase cost, received date for ageing, `rowversion`)
20. `UsedVehicleDetail` (subclass: mileage, previous owner, inspection grade)
21. `VehicleStatusHistory`
22. `VehicleTransfer` (inter branch, linked to approval)
23. `InventoryItem` (superclass), 24. `Part`, 25. `Accessory` (subclasses: floor mats, alloy rims, dash cams)
26. `BranchStock` (branch x item: qty on hand, qty reserved, reorder level, CHECK qty >= 0)
27. `StockMovement` (Purchase, Issue, Sale, TransferOut, TransferIn, Adjustment)
28. `StockAlert` (threshold alerts generated by trigger)
29. `Supplier`, 30. `ProcurementOrder`, 31. `ProcurementOrderLine`

Subject area 4, Workshop
32. `Workshop`
33. `ServiceBay` (WEAK entity, partial key `bay_no`, owner Workshop. Shows the book concept directly)
34. `CustomerVehicle` (cars brought in for service, may link to a sold `Vehicle`)
35. `ServiceJob` (type Periodic/Repair/Warranty/Accident, priority, status, promised time, escalation level)
36. `ServiceJobPart` (M:N with attributes qty and unit price; trigger deducts stock)

Subject area 5, Finance, Approvals, Audit
37. `Payment` (Advance, Full, Installment, Refund; Cash, BankLease, Installment, Card)
38. `Invoice`, 39. `InvoiceLine`
40. `FinancialTransaction` (ledger: Sale, Expense, Procurement, Refund with sub categories Transport, Commission, Workshop)
41. `BranchBudget` (branch x month x category)
42. `ApprovalRequest` (Discount, Transfer, Refund, Procurement; Pending, Approved, Rejected, Executed)
43. `ApprovalAction` (approval history)
44. `AuditLog` (table, operation, key, old JSON, new JSON, app user from `SESSION_CONTEXT`, timestamp)
45. `TransactionLog` (stored procedure name, outcome Committed/RolledBack, error)
46. `EventOutbox` (for real time)
47. `VehicleStatusTransition` (lookup of allowed status moves, used by trigger)

That is around 45 tables. Heavy, but every one of them is justified by a line in the requirements, which is exactly what the Design Rationale needs to say.

### B4. Business flows mapped to database objects

| Flow | Stored procedure | Triggers that fire | Isolation / locking |
|---|---|---|---|
| Inquiry intake (high frequency) | `usp_CreateInquiry` | `trg_Inquiry_StatusHistory`, outbox | READ COMMITTED, narrow inserts, no heavy indexes on hot insert path |
| Auto assign lead | `usp_AssignConsultant` | `trg_Assignment_ConsultantStatus` | `UPDLOCK, READPAST` queue pattern so two assigners never pick the same consultant |
| Book vehicle + reserve | `usp_BookVehicle` | `trg_Booking_BlockDoubleSale`, `trg_Booking_ReserveVehicle`, `trg_Vehicle_StatusGuard` | `UPDLOCK, HOLDLOCK` on the vehicle row, plus filtered UNIQUE index on `Booking(vehicle_id) WHERE status IN ('Pending','Confirmed')` as last line defence |
| Payment + invoice | `usp_RecordPayment` | `trg_Payment_PostLedger`, `trg_FinTxn_Audit` | SERIALIZABLE on invoice number generation (or a SEQUENCE, explain both) |
| Discount above limit | `usp_RequestDiscount`, `usp_DecideApproval` | `trg_ApprovalAction_History` | Execution happens only inside `usp_DecideApproval` after status is Approved |
| Inter branch transfer | `usp_RequestTransfer`, `usp_DispatchTransfer`, `usp_ReceiveTransfer` | stock and status triggers | |
| Service job | `usp_OpenServiceJob` (picks workshop with free bay and lowest load in the city), `usp_IssuePart`, `usp_EscalateOverdueJobs` | `trg_ServiceJobPart_IssueStock`, `trg_BranchStock_NoNegative`, `trg_BranchStock_LowAlert` | |
| Delivery | `usp_DeliverVehicle` | `trg_Delivery_Propagate` (vehicle Delivered, booking Delivered, inquiry Delivered, consultant Completed) | |

Every procedure uses `SET XACT_ABORT ON`, `BEGIN TRY / BEGIN TRAN / COMMIT`, and in `CATCH` does `IF XACT_STATE() <> 0 ROLLBACK`, then writes to `TransactionLog` AFTER the rollback (a log row written inside the transaction would be rolled back too; good viva point).

### B5. Realistic data (makes the project feel local and unique)

* Cities: Islamabad, Rawalpindi, Lahore, Karachi, Peshawar, Multan, Faisalabad
* Makes and models sold in Pakistan: Toyota (Corolla, Yaris, Fortuner, Hilux), Honda (City, Civic, HR V), Suzuki (Alto, Cultus, Swift, Bolan), Hyundai (Tucson, Elantra), KIA (Sportage, Picanto, Sorento), Changan (Alsvin), MG (HS), Haval (H6)
* Prices in PKR, CNIC format `12345-1234567-1`, phone `03xx-xxxxxxx`, banks for leasing (Meezan, HBL, MCB, Bank Alfalah, UBL)
* Volumes for performance tests: 12 branches, 300 employees, 50,000 customers, 40,000 vehicles, 300,000 inquiries, 1,000,000 inquiry status history rows, 60,000 bookings, 500,000 financial transactions, 80,000 service jobs. Generated set based in T-SQL (numbers table + `CROSS JOIN` + `ABS(CHECKSUM(NEWID()))`) so it loads in minutes, with date skew (more recent activity, weekend peaks) so charts look real.

### B6. UI direction (so it does not look AI generated)

The usual AI tells to avoid: purple/blue gradients, glassmorphism, glowing cards, emoji in labels, gradient text, every card the same size, "Welcome back!" hero, uppercase tracked micro labels everywhere, random pulsing dots.

Direction: **"Dealer floor operations console"**. Think of the internal software a real dealership group uses, made with care.
* Palette: warm off white paper background, graphite text, ONE accent (signal orange like a workshop safety colour) used only for actions and alerts, plus semantic green/amber/red only for statuses. Dark mode as graphite.
* Type: one sans for UI (Inter or IBM Plex Sans), a monospace (IBM Plex Mono or JetBrains Mono) for chassis numbers, invoice numbers, PKR amounts in tables.
* Dense, information first layouts like a real ERP: tables with sticky headers, keyboard shortcuts, filters as chips, side drawers for record details.
* Animation with a purpose: lead pipeline Kanban with drag and drop and spring physics, vehicle status timeline that animates through Available, Reserved, Sold, Delivered, workshop bay grid where bays fill and empty live, stock numbers that tick when another user changes them, shared layout transitions between list row and detail drawer, skeleton loaders, toast notifications from Socket.IO events, a subtle "live" indicator.
* Signature details: a vehicle "build sheet" card per chassis, a branch map of Pakistan with stock counts, invoice preview that looks like a real printed invoice.

### B7. Team split (both still learn everything)

| Area | Lead | Must still be able to explain |
|---|---|---|
| ERD, schema, normalization, DDL, triggers | Usman | Alishba |
| DML/data generator, transactions, concurrency test, views, indexing reports | Alishba | Usman |
| Backend + frontend | Split by role dashboards (Usman: Sales, Inventory, Admin; Alishba: Workshop, Finance, MIS) | each other |
| Rationale, README, demo video | Together | both |

Each person commits their own work from their own GitHub account in a shared private repo. That gives a genuine history and it is the best viva preparation there is.

---

## Part C. How to use Claude Code efficiently

### C1. Model choice

| Use | Model | When |
|---|---|---|
| Design and anything that must be correct the first time | **Opus 5.5** | ER design, schema mapping, normalization, DDL, triggers, transactions and concurrency, auth/RBAC, real time architecture, the design system, debugging that Sonnet failed twice on, final review |
| Volume coding | **Sonnet 5.5** | Seed data generator, queries.sql, benchmark harnesses, API routes, frontend pages after the design system exists, charts, report writing drafts |
| Small mechanical tasks | **Haiku 5.5** | README formatting, renaming, ZIP folder checks, converting markdown to PDF commands, fixing lint |
| Not needed | Fable 5.2 | Overkill and expensive for this project |

Switch with `/model` inside Claude Code.

### C2. When to start fresh

* **One Claude Code session per phase.** At the end of a phase: run its checks, commit, then `/clear`. The next session starts by reading `CLAUDE.md` and `docs/PLAN.md`, which is why those two files exist.
* If a single phase runs long (frontend), use `/compact` once, and `/clear` after every page group.
* Start every big phase in **plan mode** (Shift+Tab), read the plan, correct it, then let it execute. Correcting a plan costs far fewer tokens than correcting code.
* Never paste the PDFs or slides into Claude Code. The requirements live once in `docs/requirements.md`.
* Ask for edits to specific files, not "rewrite everything".
* Use this claude.ai Project (where the slides and book are) for questions about theory, normalization reasoning checks and viva practice. Use Claude Code only for building. Start a fresh chat in the Project for each new theory topic.

### C3. Setup before Prompt 1

1. Install SQL Server 2022 Developer, SSMS, `sqlcmd`, Node 20, Git, draw.io Desktop (it has a command line exporter).
2. Create a database login for development and note the server name.
3. `mkdir scms && cd scms && git init`, create a private GitHub repo, add both members.
4. Put this file into the repo as `docs/PLAN.md` and put the original `DB_Project.docx` text into `docs/requirements.md` (copy and paste the text, it is short).
5. Open Claude Code in the `scms` folder.

---

## Part D. The prompts (run in order)

Each prompt says which model to use and whether to `/clear` first. Copy the block as is.

### Phase 0. Repository skeleton and CLAUDE.md  (Opus 5.5, fresh session)

```
Read docs/PLAN.md and docs/requirements.md fully. This is our university Database Systems semester project (SQL Server 2022, T-SQL), group of two: Usman Ibrahim 24i-2038 and Alishba Inam 24i-2036.

Do the following and nothing else:
1. Create the folder layout that matches the required submission ZIP:
   01_ERD/ 02_Schema/ 03_Normalization/ 04_SQL/ 05_Transactions/ 06_Triggers/ 07_Views/ 08_Indexing/ 09_Frontend/ 10_Design_Rationale/ 11_MIS_Reports/ 12_Demo/
   plus working folders: db/ (numbered migration scripts we actually run), tools/diagrams/, tools/bench/, docs/design/, docs/viva/
2. Write CLAUDE.md at the root, under 120 lines, containing only durable rules:
   - DBMS is SQL Server 2022, database name ScmsDB, scripts must run top to bottom in SSMS and with sqlcmd without errors, every script is re-runnable (DROP IF EXISTS / CREATE OR ALTER)
   - naming: PascalCase table names singular (Vehicle, ServiceJob), snake_case columns (vehicle_id, chassis_no), constraint names PK_Table, FK_Child_Parent, CK_Table_rule, UQ_Table_cols, IX_Table_cols, trg_Table_Purpose, usp_Verb_Noun, vw_Audience_Subject
   - every procedure: SET NOCOUNT ON; SET XACT_ABORT ON; TRY/CATCH; ROLLBACK when XACT_STATE() <> 0; log to TransactionLog after rollback; THROW with error numbers in 50000 to 50999 documented in db/errors.md
   - every trigger must be multi row safe (set based on inserted/deleted, never scalar variables from inserted)
   - SESSION_CONTEXT key 'app_user_id' carries the logged in user into triggers
   - report writing rules: plain natural English, short sentences, no em dashes or en dashes, no marketing words, no emoji, write like careful students
   - code style: comments only where the reason is not obvious, no banner comments, no AI style headers
   - where diagrams live and the black and white diagram style rules from PLAN.md section B2
   - ask before adding any new library
3. Create db/00_create_database.sql that creates ScmsDB with ALLOW_SNAPSHOT_ISOLATION ON and READ_COMMITTED_SNAPSHOT OFF (we will discuss and demonstrate this choice later), and db/run_all.cmd plus db/run_all.sh that run every numbered script in order with sqlcmd using variables for server and auth.
4. A root .gitignore and a placeholder README.md with only the group names and "work in progress".
Do not design any tables yet. Show me the tree when finished.
```
Then commit. `/clear`.

### Phase 1. Conceptual design and data dictionary  (Opus 5.5, plan mode, fresh session)

```
Read CLAUDE.md, docs/PLAN.md (especially B3 and B4) and docs/requirements.md.

Produce docs/design/conceptual_model.md. This is the single source of truth for the ERD, the schema and the DDL, so be precise. For every entity in PLAN.md B3 (add or merge entities only if you justify it in a "Changes from plan" section at the top):
- name, one sentence purpose, which requirement number(s) it serves
- strong, weak (with partial key and owner) or subclass (with superclass, disjoint or overlapping, total or partial)
- every attribute with: kind (simple, composite, multivalued, derived, key), SQL Server data type, NULL or NOT NULL, default, CHECK rule, and whether it is sensitive (encrypted or masked)
- natural keys and the surrogate key we use, with the reason

Then a Relationships section: a table with relationship name (verb, as in the book: WORKS_AT, PLACES, HANDLES, RESERVES, ...), the participating entities, degree, (min,max) on EACH side with a one line real world justification like the slide "Every department has at least 4 employees", and any relationship attributes.

Then a Status Machines section: allowed transitions for Inquiry (New, Contacted, TestDrive, Negotiation, Booked, Delivered, Lost), Consultant (Available, Assigned, Busy, Completed then back to Available), Vehicle (Available, Reserved, InTransit, Sold, Delivered, plus back to Available on booking cancellation), ServiceJob, ApprovalRequest, VehicleTransfer.

Then a Business Rules section numbered BR01, BR02 ... (example: BR01 a vehicle can have at most one active booking; BR02 parts stock can never be negative; BR03 a discount above the consultant's discount_limit_pct needs an Approved ApprovalRequest before the booking is confirmed). For each rule say where it is enforced: constraint, trigger, procedure or application, and why that layer.

Use Pakistani context from PLAN.md B5. Do not write SQL yet. Do not create diagrams yet. Keep the writing plain, no em dashes.
```
Viva checkpoint: both members read the file together and challenge every (min,max). Edit it by hand where you disagree. Commit. `/clear`.

### Phase 2a. ERD in draw.io  (Opus 5.5, fresh session)

```
Read CLAUDE.md and docs/design/conceptual_model.md. Build the ERD as draw.io files. Quality of layout is the main goal; this must look like a careful human drew it in draw.io.

Approach:
1. Write tools/diagrams/drawio.py, a small Python helper (standard library only) that emits valid uncompressed draw.io XML (mxfile > diagram > mxGraphModel). Helpers: entity(x,y,name,weak=False), relationship(x,y,name,identifying=False), attribute(x,y,name,key=False,partial=False,multivalued=False,derived=False), isa_circle(x,y,'d' or 'o'), edge(src,dst,label=None,total=False) where total participation is a double line (draw it as two parallel edges or use the double line style draw.io supports). Fixed sizes: entity 140x50, relationship diamond 130x70, attribute ellipse width from text length, height 36.
2. Style for every shape: strokeColor=#000000; fillColor=#FFFFFF; fontColor=#000000; strokeWidth=1; no shadow; rounded=0; fontFamily=Helvetica; fontSize=12 (attributes 11). Key attributes use fontStyle=4 (underline). Partial keys use a dashed underline drawn as a short dashed line under the text. Edges: endArrow=none, orthogonalEdgeStyle only where a straight line is impossible, otherwise straight. (min,max) labels placed near the entity end of each edge, fontSize=11, with a white label background so lines never strike through text.
3. Write tools/diagrams/erd_layout.py which holds the coordinates explicitly. Before writing coordinates, plan each page on a 20 px grid in a comment-free table in docs/design/erd_layout_plan.md: which entity goes in which grid cell, which side each relationship sits on, so no two edges cross and no attribute oval overlaps another shape. Minimum gaps: 60 px between attribute ovals and other shapes, 120 px between an entity and its relationship diamond. Attributes fan out evenly on the free side of their entity.
4. Pages (A3 landscape each, one draw.io file 01_ERD/ERD.drawio with multiple pages):
   Page 1 Overview: all entities and relationships with (min,max), key attributes only, specialization circles.
   Pages 2 to 6: one subject area each (Organisation and Security, Sales and CRM, Vehicles and Inventory, Workshop, Finance Approvals and Audit) with ALL attributes from conceptual_model.md; entities from other areas appear as a plain rectangle at the page edge so cross area relationships are still shown.
   Page 7 Logical ERD in crow's foot notation: each table a two column box (PK/FK marker, column name) with PK and FK markers, crow's foot connectors from FK to PK, still black and white.
   Each page gets a small plain title block at the bottom right: page title, "Smart Car Showroom MIS", group roll numbers, notation note "Chen notation with (min,max), Elmasri and Navathe".
5. Run the scripts to generate 01_ERD/ERD.drawio. Then, if the drawio command line is installed, export 01_ERD/ERD.pdf with --export --format pdf --all-pages --crop; otherwise tell me the exact export steps in draw.io Desktop.
6. Write a self check script tools/diagrams/check_layout.py that parses the XML and reports any overlapping shape bounding boxes and any edge that passes through a shape it is not connected to. Run it and fix the coordinates until it reports zero problems.
No colours anywhere. No legends with colour. No icons.
```
After it finishes: open `ERD.drawio` in draw.io yourselves and nudge anything that looks off (Arrange > Align, Distribute). Small human adjustments are what make it look hand made. Export the PDF. Commit. `/clear`.

### Phase 2b. Relational schema and normalization  (Opus 5.5, fresh session)

```
Read CLAUDE.md, docs/design/conceptual_model.md and look at 01_ERD/ERD.drawio page list.

Part 1, mapping. Write docs/design/mapping.md that applies the 7 step ER to relational mapping algorithm from Elmasri and Navathe Chapter 9 (step 1 strong entities, step 2 weak entities, step 3 binary 1:1, step 4 binary 1:N, step 5 binary M:N, step 6 multivalued attributes, step 7 n-ary) plus step 8 for specialization (state which option 8A, 8B, 8C or 8D we chose for Employee/SalesConsultant, Vehicle/UsedVehicleDetail and InventoryItem/Part/Accessory, and why). For each step list exactly which relations it produced and which FK it added.

Part 2, schema diagram. Using tools/diagrams/drawio.py, add tools/diagrams/schema_layout.py and generate 02_Schema/Relational_Schema.drawio in the textbook relational schema style: relation name on the left, a single row of attribute cells, PK cells underlined, an arrow from each FK cell to the referenced PK cell, arrows routed orthogonally in the gaps between rows so they do not cross text. Split over pages by subject area like the ERD. Black and white only. Run tools/diagrams/check_layout.py on it. Then generate 02_Schema/Relational_Schema.md with one table per relation: column, data type, NULL, key (PK, FK -> Table.column, UQ), constraint, description. Convert to PDF with pandoc if available.

Part 3, normalization. Write 03_Normalization/Normalization.md for the main tables: Customer, Inquiry, Vehicle (with catalogue), Booking, Payment/Invoice, ServiceJob/ServiceJobPart, BranchStock. For each one start from a realistic UNNORMALISED form the business actually uses (for example the paper "Vehicle Booking Form" with customer details, vehicle details, consultant, branch, repeated payment lines; the "Job Card" for workshop with repeated parts lines). Then:
- list the functional dependencies explicitly with arrows, including partial and transitive ones
- 1NF: remove repeating groups and multivalued attributes, show the resulting relation and its key
- 2NF: identify each partial dependency on the composite key and decompose
- 3NF: identify each transitive dependency and decompose
- BCNF: check every determinant is a candidate key; show at least one case where a 3NF relation is not BCNF and decompose it, and one case where we deliberately keep 3NF and why
- show small sample rows before and after each step, and name the anomaly (insert, update, delete) each step removes
- confirm lossless join and dependency preservation for each decomposition
Explain the reasoning in plain student English, no em dashes. End with a short note on where we denormalise on purpose (for example storing agreed_price on Booking even though Variant has list_price, because the price at time of sale is a historical fact) so the Design Rationale can reference it.
```
Viva checkpoint: Alishba explains the mapping, Usman explains normalization, then swap. Use a fresh chat in this claude.ai Project to quiz each other ("ask me 10 viva questions on Chapter 14 using our Normalization.md"). Commit. `/clear`.

### Phase 3. DDL  (Opus 5.5, fresh session)

```
Read CLAUDE.md, 02_Schema/Relational_Schema.md and docs/design/conceptual_model.md (business rules section).

Write the DDL as numbered scripts in db/ and also concatenate them into 04_SQL/ddl.sql:
db/01_security_setup.sql  master key, certificate CertScms, symmetric key SymKeyScms (AES_256)
db/02_tables.sql          all tables in dependency order with PRIMARY KEY, FOREIGN KEY (explicit ON DELETE/ON UPDATE choice for each, mostly NO ACTION, CASCADE only where the child is a weak entity like ServiceBay), UNIQUE, CHECK, DEFAULT, NOT NULL. Status columns use CHECK IN lists. Money as DECIMAL(14,2). Timestamps DATETIME2(3) DEFAULT SYSUTCDATETIME(). Vehicle gets a rowversion column. Sensitive columns are VARBINARY for ciphertext plus a CHAR(64) SHA2_256 hash column for exact lookups.
db/03_lookup_data.sql     roles, permissions, role_permissions, vehicle status transitions, makes/models/variants, branches
db/04_functions.sql       fn_EncryptText, fn_DecryptText helpers, fn_MaskCnic (shows 12345-*******-1), fn_LeadScore
db/05_db_roles.sql        SQL Server database roles db_role_admin, db_role_consultant, db_role_workshop, db_role_inventory, db_role_finance with GRANT/DENY so that consultants cannot SELECT Vehicle.purchase_cost (column level DENY) and can only reach data through views and procedures. Create one test database user per role WITHOUT LOGIN so we can prove it with EXECUTE AS USER.
Add a filtered unique index UX_Booking_ActiveVehicle on Booking(vehicle_id) WHERE status IN ('Pending','Confirmed') in this phase because it is a constraint, not a performance index. Put only PK/UNIQUE indexes here; performance indexes come in Phase 8.

Then run db/run_all with sqlcmd against my local server (ask me for the server name and auth) and fix every error until it runs clean twice in a row. Finally write db/tests/01_constraints_test.sql that tries 10 invalid inserts (negative stock, bad CNIC format, unknown status, duplicate chassis, etc.) each inside TRY/CATCH and prints which constraint stopped it.
```
Commit. `/clear`.

### Phase 4. Data generation (DML)  (Sonnet 5.5, fresh session)

```
Read CLAUDE.md, docs/PLAN.md section B5 and 04_SQL/ddl.sql.

Write two DML layers:
1. db/10_sample_data.sql: a small, hand crafted, realistic data set (about 20 to 40 rows per main table) that tells consistent stories we can use in the demo: for example customer Hamza Siddiqui from Rawalpindi inquires about a Honda Civic Oriel at the Islamabad Blue Area branch, gets a test drive, books chassis NFBFE1650NR012345, pays an advance through Meezan Bank leasing, takes delivery, returns for the 1000 km service. Write five such end to end stories across different branches, plus lost leads, a rejected discount, a pending transfer, an urgent warranty job that is overdue. Sensitive fields go through the encryption function.
2. db/11_bulk_data.sql: set based bulk generation for performance tests using a numbers table (no cursors, no WHILE loops row by row). Volumes from PLAN.md B5, all controlled by variables at the top so we can run a small version first. Realistic distributions: Karachi and Lahore branches get more traffic, Suzuki and Toyota dominate unit sales, inquiries peak on weekends and evenings, about 18 percent of inquiries convert to bookings, lost reasons vary, stock received dates spread over 14 months so stock ageing has a long tail, service jobs have a realistic share of warranty and urgent jobs. Disable the performance relevant triggers during bulk load with DISABLE TRIGGER and re enable them at the end, and explain why in one line.
Concatenate both into 04_SQL/dml.sql. Run the small version, check row counts and referential integrity with a verification query, then run the full version and report the time it took and the final row counts per table.
```
Commit. `/clear`.

### Phase 5. Queries  (Sonnet 5.5, fresh session)

```
Read CLAUDE.md and 04_SQL/ddl.sql. Write 04_SQL/queries.sql with about 35 queries, grouped under five headings: Inquiries and Leads, Bookings and Sales, Inventory, Workshops, Finance. Each query has a one line comment with the business question in plain words (for example "Which hot leads in Lahore have not been contacted within 2 hours?").
Cover the SQL concepts from our course chapters 6 and 7 deliberately and spread them naturally: inner and outer joins, self join, GROUP BY with HAVING, nested and correlated subqueries, EXISTS and NOT EXISTS, IN, ALL/ANY, UNION/EXCEPT/INTERSECT, CASE, CTEs including one recursive CTE, window functions (RANK, LAG, running totals), PIVOT for monthly sales by branch, date arithmetic for ageing buckets (0 to 30, 31 to 60, 61 to 90, 90 plus days), and division (customers who test drove every SUV variant at a branch). Run every query against the database, fix any that fail, and save the first 10 rows of output for each in 04_SQL/query_results.txt.
```
Commit. `/clear`.

### Phase 6. Transactions and concurrency  (Opus 5.5, fresh session)

```
Read CLAUDE.md, docs/design/conceptual_model.md (status machines and business rules) and PLAN.md section B4.

Write db/20_procedures.sql with: usp_CreateInquiry, usp_AssignConsultant (auto assignment: same branch, specialization matches the inquiry type, status Available, lowest open workload then oldest last_assigned_at, hot leads first; select the consultant WITH (UPDLOCK, READPAST, ROWLOCK) so concurrent callers skip each other's locked rows), usp_BookVehicle, usp_RecordPayment (records payment, posts ledger, generates invoice number from a SEQUENCE and invoice lines in one transaction), usp_RequestDiscount, usp_DecideApproval (approve or reject; on approve it executes the underlying action in the same transaction and marks the request Executed), usp_RequestTransfer, usp_DispatchTransfer, usp_ReceiveTransfer, usp_OpenServiceJob (chooses the workshop in the same city with a free bay and the lowest active_jobs/total_bays ratio), usp_IssuePart, usp_EscalateOverdueJobs, usp_DeliverVehicle, usp_CancelBooking (with refund approval).
Every procedure follows the CLAUDE.md template and first calls a small usp_AuthorizeOrThrow @user_id, @permission so authorization is checked in the database before every critical operation.

Then build 05_Transactions/transactions.sql as a demonstration script with clearly separated sections that we will run in SSMS and screenshot:
T1 booking a vehicle and reserving stock: successful COMMIT with before/after SELECTs; then a failure case (vehicle already Reserved) showing ROLLBACK and that nothing changed.
T2 assigning a consultant and updating availability: COMMIT case and a forced failure in the middle (use SAVE TRANSACTION and a partial rollback to the savepoint as an extra).
T3 recording a payment and generating an invoice: COMMIT case, then a failure after the payment insert (invalid invoice line) proving the payment row was rolled back too (atomicity).
T4 isolation levels: show the current level with DBCC USEROPTIONS, demonstrate a dirty read under READ UNCOMMITTED, a non repeatable read under READ COMMITTED, and how REPEATABLE READ, SERIALIZABLE and SNAPSHOT behave, each as a two window script (Window A and Window B blocks with WAITFOR DELAY '00:00:10'). State our chosen level per procedure and why.
T5 the concurrent double booking test on the same chassis number: first an UNSAFE version of the booking logic (plain SELECT then UPDATE, no hints) run from two windows at the same time, which lets both bookings through and shows the lost update anomaly from Chapter 20; then our real usp_BookVehicle from two windows, where window B blocks on the UPDLOCK/HOLDLOCK and then fails cleanly with error 50010 "vehicle already reserved"; then show that even if the procedure were bypassed, the filtered unique index rejects the second active booking. Include the queries to look at sys.dm_tran_locks while window A holds the lock.
Also write tools/bench/concurrent_booking.js (Node, mssql package) that fires 50 simultaneous usp_BookVehicle calls for one chassis from separate connections and prints how many succeeded (must be exactly 1) and the error for the rest. Run it and save the output to 05_Transactions/concurrency_output.txt.

Finally write 05_Transactions/Transactions_Report.md: for each of T1 to T5 the purpose, the script section, a placeholder like [Screenshot T1-a: before state] where we will paste SSMS screenshots, the observed result, and how it maps to ACID and to Chapter 20 concepts (schedules, conflict serializability, two phase locking, lost update, dirty read). Plain English, no em dashes.
```
You run the two window tests yourselves in SSMS and take the screenshots (Claude Code cannot see SSMS). Viva checkpoint: both of you must be able to explain why `READPAST` is used for assignment but `HOLDLOCK` for booking. Commit. `/clear`.

### Phase 7. Triggers  (Opus 5.5, fresh session)

```
Read CLAUDE.md, docs/design/conceptual_model.md business rules and db/20_procedures.sql.

Write db/21_triggers.sql (also copied to 06_Triggers/triggers.sql). All triggers multi row safe and set based. Required:
- trg_Booking_BlockDoubleSale (INSTEAD OF INSERT or AFTER INSERT, choose and justify): reject any booking whose vehicle is Reserved, Sold or Delivered
- trg_Booking_ReserveVehicle: Vehicle to Reserved on active booking, back to Available on cancellation
- trg_Vehicle_StatusGuard: reject any status change not allowed by VehicleStatusTransition; write VehicleStatusHistory rows
- trg_Delivery_Propagate: vehicle Delivered, booking Delivered, inquiry Delivered, consultant assignment Completed and consultant back to Available
- trg_Assignment_ConsultantStatus: consultant Assigned on new assignment, Busy when the inquiry moves to TestDrive or Negotiation, Completed then Available on close
- trg_StockMovement_Apply: apply Purchase, Sale, Issue, TransferOut, TransferIn to BranchStock
- trg_ServiceJobPart_IssueStock: inserting parts on a job card creates Issue movements
- trg_BranchStock_NoNegative: block any change that would make qty_on_hand or available qty negative with a clear error
- trg_BranchStock_LowStockAlert: create a StockAlert when qty falls below reorder_level and close it when restocked
- trg_Payment_PostLedger and trg_FinancialTransaction_Audit: every insert, update or delete on Payment, Invoice, FinancialTransaction writes AuditLog with old and new values as JSON (FOR JSON PATH) and the app user from SESSION_CONTEXT
- trg_ApprovalRequest_History: every status change writes ApprovalAction
- trg_Inquiry_StatusHistory: history row plus first_contacted_at when status first leaves New
- outbox triggers that insert compact events into EventOutbox for BranchStock, Vehicle status, ServiceBay status and ApprovalRequest
Watch for trigger recursion and nested trigger chains; state the database settings we rely on (RECURSIVE_TRIGGERS OFF, nested triggers ON) and guard with TRIGGER_NESTLEVEL where needed.

Then write 06_Triggers/trigger_tests.sql: one block per trigger with the use case in one comment line, a BEFORE SELECT, the action, an AFTER SELECT, and for the business rule triggers the failing action inside TRY/CATCH printing the error. Each block wrapped in BEGIN TRAN ... ROLLBACK so the tests can be re run. Run it and save the text output to 06_Triggers/trigger_test_output.txt.
Write 06_Triggers/Triggers_Report.md: a table of all triggers (table, event, timing, purpose, requirement served), then one section per trigger with the use case, the code excerpt that matters, before and after tables from the test output, and a [Screenshot] placeholder. Add a short honest section on the cost of triggers (hidden work on every insert, harder debugging) and why we still use them. Plain English, no em dashes.
```
Commit. `/clear`.

### Phase 8. Views and latency comparison  (Sonnet 5.5 for build, switch to Opus 5.5 for the report analysis, fresh session)

```
Read CLAUDE.md and 04_SQL/ddl.sql.

Write db/22_views.sql (copy to 07_Views/views.sql):
Role views: vw_Consultant_VehicleStock (no purchase_cost, no margin, CNIC masked), vw_Consultant_MyLeads, vw_Workshop_JobBoard, vw_Workshop_BayStatus, vw_Inventory_BranchStock, vw_Inventory_StockAgeing, vw_Finance_VehicleMargin, vw_Finance_LedgerSummary, vw_Admin_AuditTrail.
Reporting views: vw_Report_SalesByBranchModel, vw_Report_LeadResponseTime, vw_Report_DeliveryTime, vw_Report_InventoryUtilization, vw_Report_ApprovalWorkflow.
One INDEXED view: vw_Indexed_MonthlySales WITH SCHEMABINDING plus a unique clustered index (respect all indexed view rules, COUNT_BIG(*), no outer joins) because this is the case where a view is genuinely faster.
GRANT SELECT on role views to the matching database roles from db/05_db_roles.sql and prove the security in 07_Views/view_security_test.sql using EXECUTE AS USER for the consultant test user: selecting from vw_Consultant_VehicleStock works, selecting purchase_cost from Vehicle fails.

Then build tools/bench/view_latency.sql: for 8 query pairs (view vs the equivalent base table query), run each 10 times with DBCC DROPCLEANBUFFERS and DBCC FREEPROCCACHE for cold runs and without them for warm runs (dev machine only), capture elapsed and CPU time with SET STATISTICS TIME ON and logical reads with SET STATISTICS IO ON, and store the results into a BenchResult table so we can aggregate averages. Include the indexed view pair with and without NOEXPAND. Run it and export the aggregated results to 07_Views/view_latency_results.csv.
```
Then `/model` to Opus 5.5 in the same session:
```
Using 07_Views/view_latency_results.csv and the actual execution plans (capture them with SET STATISTICS XML ON for each pair and save the .sqlplan files to 07_Views/plans/), write 07_Views/View_Latency_Report.md. Be honest about what the numbers show: ordinary views are expanded inline by the optimizer so they usually produce the same plan and near equal time as the base query, and say so with evidence; the indexed view is where real speedup happens and show its cost on inserts into the base tables; views win on security and abstraction even when they do not win on speed. Include a results table, a simple bar chart (matplotlib, black and grey only) of average warm latency per pair, and [Screenshot] placeholders for the SSMS plan comparison. Plain English, no em dashes.
```
Commit. `/clear`.

### Phase 9. Indexing  (Sonnet 5.5 build, Opus 5.5 report, fresh session)

```
Read CLAUDE.md, 04_SQL/queries.sql and 07_Views/views.sql.

Write db/23_indexes.sql (copy to 08_Indexing/indexes.sql):
single column: IX_Vehicle_branch_id, IX_Vehicle_status, IX_Inquiry_created_at, IX_FinancialTransaction_txn_time
composite and covering: IX_Vehicle_variant_branch_status (variant_id, branch_id, status) INCLUDE (colour, list_price), IX_Inquiry_branch_status_priority (branch_id, status, priority, created_at), IX_FinancialTransaction_branch_time (branch_id, txn_time) INCLUDE (amount, category), IX_ServiceJob_workshop_status
filtered: IX_Vehicle_Available WHERE status = 'Available'
one nonclustered columnstore index on FinancialTransaction for analytics, justified.
Each index has a one line comment naming the query in queries.sql or the screen that needs it.

Then tools/bench/index_bench.sql that:
1. drops all performance indexes, runs 10 target queries (branch lookup, make/model search, status filter, timestamp range, model + branch + status) 10 times each and records time, CPU, logical reads into BenchResult, and saves each estimated plan with SET SHOWPLAN_XML (SQL Server's equivalent of EXPLAIN) and actual plan with SET STATISTICS XML
2. creates the indexes, repeats the same runs
3. write overhead test: inserts 50,000 Inquiry rows and updates 50,000 Vehicle status values with 0, 3 and all indexes present, recording elapsed time and the number of pages written
4. checks fragmentation with sys.dm_db_index_physical_stats and index usage with sys.dm_db_index_usage_stats
Run it and export 08_Indexing/index_results.csv and the plans into 08_Indexing/plans/.
```
Then `/model` to Opus 5.5:
```
Write 08_Indexing/Indexing_Report.md from 08_Indexing/index_results.csv and the plans: one section per query with the plan operator change (Table Scan or Clustered Index Scan to Index Seek, key lookup removed by INCLUDE columns), reads and time before and after, a results table, a chart (black and grey matplotlib), a section on insert and update overhead with numbers, a section on cases where an index did not help or the optimizer ignored it (low selectivity status column, small tables), and the read vs write trade off for our high frequency inquiry inserts. [Screenshot] placeholders for SSMS plans. Plain English, no em dashes.
```
Viva checkpoint: each of you explains one seek vs scan plan from the screenshots. Commit. `/clear`.

### Phase 10. Backend API  (Opus 5.5 for skeleton/auth/realtime, then Sonnet 5.5 for routes, fresh session)

```
Read CLAUDE.md and docs/PLAN.md section B1. Create 09_Frontend/server (Node 20, Express, TypeScript, mssql, socket.io, bcrypt, jsonwebtoken, zod, helmet, express-rate-limit, pino). Ask before adding anything else.

Architecture:
- src/db/pool.ts: one connection pool; a helper execProc(name, params, userId) that opens a request on a single connection, runs EXEC sp_set_session_context 'app_user_id', @userId first, then the procedure, so every trigger audit row knows the real app user
- src/auth: login with bcrypt compare against AppUser.password_hash, lockout after 5 failed attempts (stored in the database), JWT in an httpOnly SameSite=strict cookie, logout, /me returning role and permission list
- src/middleware/requirePermission('booking.create') reading permissions from the JWT, AND the stored procedures still check permissions in the database (defence in depth, explain this in a code comment once)
- src/realtime/outbox.ts: polls EventOutbox every 1500 ms using a processed_at column and READPAST, emits Socket.IO events to rooms per branch and per role
- consistent error format; SQL Server THROW errors 50000 to 50999 mapped to friendly 4xx messages using db/errors.md
- input validation with zod on every write route
Build the skeleton, auth and realtime first, run it, and test login for one user of each role with a script tools/api_smoke.http. Seed users with real bcrypt hashes: admin, consultant.isb, consultant.lhr, workshop.khi, inventory.isb, finance.hq, with passwords we will list in the README.
```
Then `/model` Sonnet 5.5:
```
Add the REST routes grouped by module, each calling the stored procedures or role views (never raw table access for writes): inquiries (create, list with filters and priority, status change, assign), testdrives, bookings, vehicles (search, detail, status history), transfers, stock (branch stock, movements, alerts), parts requests, workshop (jobs, bays, issue parts, escalate), payments and invoices, expenses and procurement, approvals (my pending, decide, history), reports (one endpoint per MIS report with filter params and a drill down param), audit log (admin only). Add pagination and server side sorting for big tables. Write a short API list in 09_Frontend/server/API.md.
```
Commit. `/clear`.

### Phase 11. Frontend design system  (Opus 5.5, fresh session)

```
Read CLAUDE.md and docs/PLAN.md section B6 carefully, including the list of AI design tells to avoid.

Create 09_Frontend/client with React 18, Vite, TypeScript, React Router, React Query, Framer Motion, Recharts, TanStack Table, socket.io-client, and plain CSS Modules with CSS variables (no Tailwind, no UI kit, so the look is our own).

Build only the design system and the shell in this session:
- tokens.css: the "dealer floor operations console" palette (warm off white, graphite, one signal orange accent, semantic statuses), spacing scale on 4 px, radius 4 to 6 px, two fonts (IBM Plex Sans and IBM Plex Mono, self hosted), light and graphite dark theme
- components: Button, IconButton (use one icon set, Lucide, stroke 1.5), Input, Select, DatePicker wrapper, Field with validation message, Badge for statuses, DataTable (sticky header, sorting, column visibility, row click to drawer, keyboard navigation), Drawer, Modal, Tabs, Toast, Skeleton, EmptyState with a plain illustration made of simple line shapes, KPI tile, LiveIndicator, Timeline, Kanban column and card, Stepper for multi step forms
- motion.ts: a small set of shared transitions (spring for drag, 180 ms ease out for drawers, stagger for table rows on first load only, number ticker for live stock); respect prefers-reduced-motion
- AppShell: left navigation that changes per role, top bar with branch switcher, global search (Ctrl+K) for chassis number, customer phone hash, booking number, notification bell fed by Socket.IO, user menu
- Login page: split layout, left side a large line drawing of a car silhouette in graphite strokes built in SVG with a slow draw on animation, right side the form; show clear errors for wrong password and locked account
- a /styleguide route showing every component so we can review consistency
Before writing code, write docs/design/ui_direction.md (one page) with the decisions, and show it to me for approval.
```
Review the style guide in the browser yourselves. Change anything that feels generic. Commit. `/clear`.

### Phase 12. Role dashboards and forms  (Sonnet 5.5, one fresh session per group below)

Group A (Usman):
```
Read CLAUDE.md, docs/design/ui_direction.md and 09_Frontend/server/API.md. Use only components from 09_Frontend/client/src/components; if one is missing, add it there in the same style.
Build the Sales Consultant area: dashboard (my hot leads, today's test drives, my conversion this month, targets), Leads Kanban with drag between statuses that calls the status API and animates, lead detail drawer with timeline of InquiryStatusHistory, new inquiry form (branch, type, channel, make, model, variant cascading selects, preferred time), test drive scheduling, multi step booking form (customer, vehicle picker showing LIVE availability per branch with the number ticker, price and discount where a discount above my limit automatically becomes an approval request with a clear message, advance payment), and a "vehicle build sheet" card for any chassis. Handle the 50010 double booking error with a friendly message and refresh the vehicle list live.
```
Group B (Usman):
```
Same rules. Build the Inventory Manager area: branch stock grid with live updates over Socket.IO (cells flash briefly on change), low stock alerts panel, vehicle inventory with filters (make, model, status, branch, ageing bucket), inter branch transfer request form and transfer tracker (Requested, Approved, InTransit, Received stepper), parts and accessories requests and stock movements ledger, a Pakistan branch map (simple SVG outline with branch dots and counts, no external map service). Then the Admin area: users and roles management, permission matrix editor (role x permission checkbox grid), audit log viewer with filters and JSON diff of old vs new values.
```
Group C (Alishba):
```
Same rules. Build the Workshop Manager area: live bay board (grid of bays per workshop that fill and empty with animation as jobs start and finish), job queue with urgent and warranty filters, open job card form (customer vehicle, type, priority, promised time; shows which workshop and bay the system assigned and why), issue parts to a job (blocks with a clear message if stock would go negative), overdue and escalated jobs list with escalation level, workshop load comparison across branches.
```
Group D (Alishba):
```
Same rules. Build the Finance Officer area: payment entry form (cash, bank leasing with lease reference, installments with a schedule preview, card), invoice view that looks like a real printed dealership invoice with a print stylesheet, expense and procurement entry, budget vs actual per branch, refund requests. Build the Approvals inbox for every authorised role: pending list, request detail with the full history timeline, approve or reject with a comment, live badge count.
```
After each group: click through every screen with each role, note bugs, fix in the same session, commit, `/clear`.

### Phase 13. MIS dashboards  (Sonnet 5.5, fresh session)

```
Read CLAUDE.md, docs/design/ui_direction.md, 07_Views/views.sql and the reports endpoints in API.md.
Build the MIS area (Admin and Finance, read only for others where allowed): 
1 Sales by branch and model, 2 Inventory utilization and stock ageing, 3 Lead response time and delivery time, 4 Financial summary (income, expenses, refunds, budget vs actual), 5 Approval workflow (volume, approval rate, average decision time, by type and approver).
Each report: a filter bar (date range, branch, make/model, consultant where relevant) kept in the URL query string, KPI tiles, one or two charts in Recharts using our tokens (accent for the focus series, greys for the rest, no rainbow palettes), and drill down: clicking a bar or row goes from branch to model to the list of individual bookings or jobs, with a breadcrumb back. Export to CSV and a print to PDF layout for each report.
```
Then take screenshots or PDF exports of each report into `11_MIS_Reports/`. Commit. `/clear`.

### Phase 14. Integration, end to end flow, README  (Sonnet 5.5, fresh session)

```
Read CLAUDE.md. Write tools/e2e_story.md: a scripted demo of the full flow inquiry, test drive, booking, payment, delivery, after sales service, listing which role logs in at each step, what to click and what should change live in another browser window. Then walk through the API calls for that story with a script tools/e2e_check.js and fix any break in the chain. Add global error boundaries and form level validation messages wherever missing.
Write the final README.md: project title, group members with roll numbers (Usman Ibrahim 24i-2038, Alishba Inam 24i-2036), DBMS used (SQL Server 2022), prerequisites, setup steps (run db/run_all, environment variables, npm install and start for server and client), login credentials for each role, folder guide matching the ZIP structure, and a link placeholder for the demo video. Plain English, no em dashes.
```
Commit. `/clear`.

### Phase 15. Design Rationale  (Opus 5.5, fresh session)

```
Read CLAUDE.md, docs/design/conceptual_model.md, docs/design/mapping.md, 03_Normalization/Normalization.md, 05_Transactions/Transactions_Report.md, 06_Triggers/Triggers_Report.md, 07_Views/View_Latency_Report.md, 08_Indexing/Indexing_Report.md.
Write 10_Design_Rationale/Design_Rationale.md (about 10 to 14 pages) covering, with references to our own files and measured numbers: database design decisions, choice of entities and relationships (why ServiceBay is weak, why the specializations, why a separate ledger table), where we denormalised and why, transaction handling approach and isolation level per operation, concurrency strategy (pessimistic locking for booking, READPAST queue for assignment, filtered unique index as last defence, optimistic rowversion where used), RBAC at both application and database level, data security (bcrypt, column encryption with certificate protected symmetric key, hashing for lookups, masking views), triggers and their impact on automation and their cost, views for abstraction and security and what the latency comparison showed, indexing strategy and observed improvements, read vs write trade offs, real time outbox design, scalability limits and what we would do next. Write it the way two careful students would: first person plural, plain, specific, no buzzwords, no em dashes.
```
Then BOTH of you read it and rewrite at least the introduction, conclusion and any paragraph you could not explain in your own words. Convert all `.md` reports to PDF (pandoc or print from VS Code markdown preview), paste screenshots into the placeholders first.

### Phase 16. Packaging and final check  (Haiku 5.5, fresh session)

```
Check the repository against this checklist and report every missing or broken item, do not invent content:
01_ERD/ERD.pdf, 02_Schema/Relational_Schema.pdf, 03_Normalization/Normalization.pdf, 04_SQL/ddl.sql dml.sql queries.sql, 05_Transactions/transactions.sql Transactions_Report.pdf, 06_Triggers/triggers.sql Triggers_Report.pdf, 07_Views/views.sql View_Latency_Report.pdf, 08_Indexing/indexes.sql Indexing_Report.pdf, 09_Frontend/ source + README + screenshots, 10_Design_Rationale/Design_Rationale.pdf, 11_MIS_Reports/, 12_Demo/, README.md at root with members, roll numbers, setup, DBMS, credentials for each role.
Check no node_modules, .env secrets or build caches are included. Check every PDF opens (file size above zero, valid header). Then create 24I-2038_24I-2036.zip from the submission folders only.
```
Before submitting: on a clean database run `ddl.sql`, `dml.sql`, `queries.sql`, `transactions.sql`, `triggers.sql`, `views.sql`, `indexes.sql` top to bottom. Scripts that cannot run get zero for that deliverable.

---

## Part E. 12 day schedule

| Day | Date | Work | Owner |
|---|---|---|---|
| 1 | Mon 16 Nov | Setup, Phase 0, Phase 1, review conceptual model together | both |
| 2 | Tue 17 Nov | Phase 2a ERD, hand polishing in draw.io | Usman |
| 2 | Tue 17 Nov | Phase 2b schema + normalization | Alishba |
| 3 | Wed 18 Nov | Phase 3 DDL, Phase 4 data | Usman, Alishba |
| 4 | Thu 19 Nov | Phase 5 queries, Phase 6 transactions + SSMS screenshots | Alishba |
| 4 | Thu 19 Nov | Phase 7 triggers + screenshots | Usman |
| 5 | Fri 20 Nov | Phase 8 views, Phase 9 indexing + reports | Alishba |
| 5 | Fri 20 Nov | Phase 10 backend | Usman |
| 6 | Sat 21 Nov | Phase 11 design system (review together) | both |
| 7 to 8 | 22 to 23 Nov | Phase 12 groups A, B | Usman |
| 7 to 8 | 22 to 23 Nov | Phase 12 groups C, D | Alishba |
| 9 | Tue 24 Nov | Phase 13 MIS, Phase 14 integration | both |
| 10 | Wed 25 Nov | Phase 15 rationale, convert reports, screenshots | both |
| 11 | Thu 26 Nov | Demo video, swap roles and viva drill | both |
| 12 | Fri 27 Nov | Clean database rerun, Phase 16, submit a day early | both |

Buffer: 28 Nov is only a safety margin. Late submission is zero.

---

## Part F. Viva preparation (worth 10 marks plus the per question penalty)

After each phase, in a FRESH chat inside this claude.ai Project (the book and slides are attached there), ask:
"Here is our [file]. Ask me 10 viva questions an examiner would ask about it, one at a time, and grade my answers against the textbook."

Questions you must both be able to answer without notes:
1. Why is ServiceBay a weak entity and what is its partial key?
2. Which mapping option did you use for each specialization and why?
3. Show one partial dependency and one transitive dependency from your tables.
4. Which isolation level does usp_BookVehicle run at, which lock hints, and what happens if two people book the same chassis at the same moment?
5. Why do you log to TransactionLog after ROLLBACK and not before?
6. Why are your triggers set based and what breaks if they are not?
7. Why did the normal view perform the same as the base query but the indexed view did not?
8. Why did the composite index order (variant, branch, status) matter? What happened to insert time?
9. How does a consultant get blocked from seeing purchase_cost at the database level, not just the UI?
10. How does a stock change made in SSMS appear in the browser?
