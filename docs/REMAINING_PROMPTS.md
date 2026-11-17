# Remaining Prompts for Codex

Run these in order, one phase per fresh Codex task or thread. Every prompt assumes Codex reads `AGENTS.md` automatically and can read `docs/`.

General rules for every phase:
* Start a new Codex task for each phase, so old context does not pile up.
* For design heavy phases (marked DESIGN), use your strongest model with high reasoning effort. For volume coding (marked BUILD), a faster model at normal effort is enough.
* After each phase, review the output, then push using the commands in `docs/HANDOFF.md` section 7.
* Codex never runs git.

---

## Phase 2a fix: finish the ERD (DESIGN)

Before this: install draw.io Desktop (github.com/jgraph/drawio-desktop/releases).

```
Read AGENTS.md, docs/HANDOFF.md section 6, docs/design/conceptual_model.md and docs/design/erd_layout_plan.md. The ERD generator is in tools/diagrams/ and the output is 01_ERD/ERD.drawio. Fix the known issues:

1. Replace page 7 (one crow's foot page with 649 crossings) with five crow's foot pages, one per subject area (Organisation and Security, Sales and CRM, Vehicles and Inventory, Workshop, Finance Approvals and Audit). On each page, tables from other areas and the heavily referenced tables Branch, AppUser and Employee appear as small stub boxes (header plus PK row only), repeated per page where needed, placed next to the tables that reference them, so connectors stay short. Target zero crossings per page, at most 3 with a written reason in erd_layout_plan.md.
2. Fix the overview note: record ownership links appear on the subject area pages and the crow's foot pages (HANDS_OVER on page 3, ADVISES on page 5, AppUser links on page 6).
3. Check the draw.io CLI at "C:\Program Files\draw.io\draw.io.exe". Export every page to PNG with --export --format png --page-index N, open and look at each PNG, and confirm total participation renders as two parallel lines. If shape=link does not render as a clean double line, switch to two parallel edges 4 px apart everywhere.
4. Look at pages 1, 4 and 6 in the real draw.io render and move diamonds or attributes to reduce crossings and fix any label that touches a line.
5. Run tools/diagrams/check_layout.py on all pages, fix until overlaps, through shape edges, outside page and colour counts are zero.
6. Export 01_ERD/ERD.pdf with --export --format pdf --all-pages --crop.
7. Add tools/diagrams/preview/ to .gitignore.
Print the final page list with size, entity count and crossings per page.
```

Then open `01_ERD/ERD.drawio` in draw.io yourselves, nudge anything that looks off (Arrange > Align / Distribute), export the PDF again, and do **Push 2 (Usman)**.

---

## Phase 2b: mapping, relational schema, normalization (DESIGN)

```
Read AGENTS.md, docs/design/conceptual_model.md and the page list of 01_ERD/ERD.drawio.

Part 1, mapping. Write docs/design/mapping.md applying the 7 step ER to relational mapping algorithm from Elmasri and Navathe Chapter 9 (step 1 strong entities, step 2 weak entities, step 3 binary 1:1, step 4 binary 1:N, step 5 binary M:N, step 6 multivalued attributes, step 7 n-ary) plus step 8 for specialization (state which option 8A, 8B, 8C or 8D we chose for Employee/SalesConsultant, Vehicle/UsedVehicleDetail and InventoryItem/Part/Accessory, and why). For each step list exactly which relations it produced and which FK it added. The result must be the 50 tables named in conceptual_model.md.

Part 2, schema diagram. Reuse tools/diagrams/drawio.py. Add tools/diagrams/schema_layout.py and generate 02_Schema/Relational_Schema.drawio in the textbook relational schema style: relation name on the left, one row of attribute cells, PK cells underlined, an arrow from each FK cell to the referenced PK cell, arrows routed orthogonally in the gaps between rows. One page per subject area; heavily referenced relations (Branch, AppUser, Employee) repeated as a short stub row per page to keep arrows short. Black and white only. Run check_layout.py, export PNGs, look at them, fix, then export 02_Schema/Relational_Schema.pdf with the draw.io CLI.
Then write 02_Schema/Relational_Schema.md with one table per relation: column, data type, NULL, key (PK, FK -> Table.column, UQ), constraint, description. Convert it to PDF (pandoc if available, otherwise tell us how) and append it to the diagram PDF or keep it as 02_Schema/Relational_Schema_Tables.pdf.

Part 3, normalization. Write 03_Normalization/Normalization.md for the main tables: Customer (with phones), Inquiry, Vehicle with the Make/Model/Variant catalogue, Booking, Payment and Invoice, ServiceJob and ServiceJobPart, BranchStock. For each one start from a realistic UNNORMALISED business form (the paper Vehicle Booking Form with customer details, vehicle details, consultant, branch and repeated payment lines; the workshop Job Card with repeated parts lines; a branch stock sheet). Then:
- list the functional dependencies explicitly with arrows, including partial and transitive ones
- 1NF: remove repeating groups and multivalued attributes, show the resulting relation and key
- 2NF: identify each partial dependency on the composite key and decompose
- 3NF: identify each transitive dependency and decompose
- BCNF: check every determinant is a candidate key; show at least one case where a 3NF relation is not in BCNF and decompose it, and one case where we keep 3NF on purpose and why
- small sample rows before and after each step, naming the insert, update or delete anomaly each step removes
- confirm lossless join and dependency preservation for each decomposition
End with a short section on deliberate denormalisation (for example agreed_price stored on Booking although Variant has list_price, because the price at sale time is a historical fact; stored lead_score). Convert to 03_Normalization/Normalization.pdf.

Follow the writing rules in AGENTS.md. Update the current phase in AGENTS.md to 3.
```

Viva check: Alishba explains the mapping, Usman explains normalization, then swap. Then **Push 3 (Alishba)**.

---

## Phase 3: DDL (DESIGN)

Before this: tell Codex your SQL Server instance name and login type (from the SSMS Connect screen), and your SQL Server edition (Express or Developer).

```
Read AGENTS.md, 02_Schema/Relational_Schema.md, docs/design/mapping.md and docs/design/conceptual_model.md (Sections 6 and 7).
Our server is SERVER_NAME with AUTH_TYPE authentication. Put these in db/run_all.cmd.

Write the DDL as numbered scripts in db/ and also concatenate them into 04_SQL/ddl.sql:
db/01_security_setup.sql: database master key, certificate CertScms, symmetric key SymKeyScms (AES_256)
db/02_tables.sql: all 50 tables in dependency order with PRIMARY KEY, FOREIGN KEY (explicit ON DELETE/ON UPDATE for each, mostly NO ACTION, CASCADE only for weak entities such as ServiceBay, InvoiceLine, ProcurementOrderLine), UNIQUE, CHECK, DEFAULT, NOT NULL exactly as in conceptual_model.md. Status columns use CHECK IN lists. Money DECIMAL(14,2). Timestamps DATETIME2(3) DEFAULT SYSUTCDATETIME(). Vehicle has a rowversion column. Sensitive columns VARBINARY ciphertext plus CHAR(64) SHA2_256 hash. BranchStock CHECK (qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand).
db/03_lookup_data.sql: roles, permissions, role permissions (from the Section 7 matrix), StatusTransition rows for every status machine, ApprovalPolicy rows, makes, models, variants, branches, workshops and bays
db/04_functions.sql: fn_EncryptText, fn_DecryptText, fn_HashText, fn_MaskCnic (12345-*******-1), fn_MaskPhone, fn_LeadScore (BR rules for lead scoring)
db/05_db_roles.sql: database roles db_role_admin, db_role_consultant, db_role_workshop, db_role_inventory, db_role_finance with GRANT and DENY so that consultants cannot SELECT Vehicle.purchase_cost (column level DENY) and reach data only through views and procedures; one test user per role created WITHOUT LOGIN for EXECUTE AS USER tests
Add UX_Booking_ActiveVehicle on Booking(vehicle_id) WHERE status IN ('Pending','Confirmed') here, because it is a business constraint. Only PK, UNIQUE and this filtered index here; performance indexes come in Phase 9.

Run db/run_all.cmd against our server and fix every error until it runs clean twice in a row. Then write db/tests/01_constraints_test.sql that tries 12 invalid inserts (negative stock, bad CNIC format, unknown status, duplicate chassis, second active booking on one vehicle, invalid status value, and so on), each in TRY/CATCH, printing which constraint stopped it. Run it and save the output to db/tests/01_constraints_output.txt.
Update db/errors.md, and update conceptual_model.md if anything changed. Update the current phase in AGENTS.md to 4.
```

---

## Phase 4: data (BUILD)

```
Read AGENTS.md, docs/PLAN.md section B5 and 04_SQL/ddl.sql.

1. db/10_sample_data.sql: a small hand crafted realistic data set (20 to 40 rows per main table) that tells consistent stories for the demo, for example: customer Hamza Siddiqui from Rawalpindi inquires about a Honda Civic Oriel at the Islamabad Blue Area branch, gets a test drive, books chassis NFBFE1650NR012345, pays an advance through Meezan Bank leasing, takes delivery, returns for the 1000 km service. Write five such end to end stories across different branches, plus lost leads, a rejected discount request, a pending transfer, an urgent warranty job that is overdue, and low stock parts. Sensitive fields go through the encryption and hash functions. Include application users for every role with bcrypt hashes of known passwords (generate the hashes with a small Node or Python script and list the plain passwords in docs/credentials.md for the README).
2. db/11_bulk_data.sql: set based bulk generation for performance tests using a numbers table (no cursors, no row by row WHILE loops). Volumes controlled by variables at the top: 12 branches, 300 employees, 50,000 customers, 40,000 vehicles, 300,000 inquiries, about 1,000,000 inquiry status history rows, 60,000 bookings, 500,000 financial transactions, 80,000 service jobs. Realistic distributions: Karachi and Lahore busier, Suzuki and Toyota lead unit sales, weekend and evening inquiry peaks, about 18 percent conversion, varied lost reasons, stock received dates spread over 14 months, realistic share of warranty and urgent jobs. Disable triggers during bulk load and re enable them at the end (one line explaining why).
Concatenate both into 04_SQL/dml.sql. Run the small version with a @scale variable first, verify row counts and referential integrity with a check query, then run the full version and report time taken and final row counts per table into 04_SQL/data_load_report.txt. Update the current phase in AGENTS.md to 5.
```

Then **Push 4 (Alishba)**.

---

## Phase 5: queries (BUILD)

```
Read AGENTS.md and 04_SQL/ddl.sql. Write 04_SQL/queries.sql with about 35 queries under five headings: Inquiries and Leads, Bookings and Sales, Inventory, Workshops, Finance. Each query has a one line comment with the business question in plain words (for example "Which hot leads in Lahore have not been contacted within 2 hours?").
Cover these SQL concepts from our course (chapters 6 and 7) naturally across the queries: inner and outer joins, self join, GROUP BY with HAVING, nested and correlated subqueries, EXISTS and NOT EXISTS, IN, ALL and ANY, UNION, EXCEPT, INTERSECT, CASE, CTEs including one recursive CTE, window functions (RANK, LAG, running totals), PIVOT for monthly sales by branch, ageing buckets (0 to 30, 31 to 60, 61 to 90, over 90 days), and relational division (customers who test drove every SUV variant at a branch).
Run every query, fix failures, and save the first 10 rows of each result to 04_SQL/query_results.txt. Update the current phase in AGENTS.md to 6.
```

---

## Phase 6: transactions and concurrency (DESIGN)

```
Read AGENTS.md, docs/design/conceptual_model.md (Sections 5 and 6) and docs/PLAN.md section B4.

Write db/20_procedures.sql with: usp_AuthorizeOrThrow (@user_id, @permission), usp_CreateInquiry, usp_AssignConsultant (same branch, specialization match, Available or under capacity, fewest open leads then oldest last assignment, Hot leads first; candidate row selected WITH (UPDLOCK, READPAST, ROWLOCK) so concurrent callers skip each other), usp_BookVehicle (vehicle row locked WITH (UPDLOCK, HOLDLOCK)), usp_RecordPayment (payment, ledger posting, invoice number from a SEQUENCE, invoice lines, and Reserved to Sold when fully paid, in one transaction), usp_RequestDiscount, usp_DecideApproval, usp_ExecuteApproval, usp_RequestTransfer, usp_DispatchTransfer, usp_ReceiveTransfer, usp_OpenServiceJob (same city workshop with a free bay and lowest load), usp_IssuePart, usp_EscalateOverdueJobs, usp_RefreshLeadPriority, usp_DeliverVehicle, usp_CancelBooking, usp_RecordExpense. Every procedure follows the template in AGENTS.md and calls usp_AuthorizeOrThrow first.
If the server is SQL Server Express (no Agent), schedule usp_EscalateOverdueJobs and usp_RefreshLeadPriority from the backend later instead, and note that in conceptual_model.md OQ18.

Then build 05_Transactions/transactions.sql as a demonstration script with clearly separated sections for SSMS screenshots:
T1 booking a vehicle and reserving it: COMMIT case with before and after SELECTs; failure case (vehicle already Reserved) showing ROLLBACK and that nothing changed.
T2 assigning a consultant and updating availability: COMMIT case and a forced failure midway; also SAVE TRANSACTION with a partial rollback to the savepoint.
T3 recording a payment and generating an invoice: COMMIT case, then a failure after the payment insert (invalid invoice line) proving the payment row was rolled back too.
T4 isolation levels: show the level with DBCC USEROPTIONS; dirty read under READ UNCOMMITTED, non repeatable read under READ COMMITTED, and how REPEATABLE READ, SERIALIZABLE and SNAPSHOT behave, each as a Window A and Window B pair with WAITFOR DELAY '00:00:10'. State the chosen level per procedure and why.
T5 concurrent double booking on the same chassis: first an UNSAFE version (plain SELECT then UPDATE, no hints) from two windows that lets both through (lost update, Chapter 20); then usp_BookVehicle from two windows where window B blocks on the lock and fails cleanly with the "vehicle already reserved" error; then show the filtered unique index rejects a second active booking even if the procedure is bypassed. Include a sys.dm_tran_locks query to run while window A holds the lock.
Write tools/bench/concurrent_booking.js (Node, mssql package; ask before installing) that fires 50 simultaneous usp_BookVehicle calls for one chassis from separate connections and prints how many succeeded (must be exactly 1) and the errors for the rest. Run it and save the output to 05_Transactions/concurrency_output.txt.
Write 05_Transactions/Transactions_Report.md: for each of T1 to T5 the purpose, script section, [Screenshot T1-a: before state] style placeholders, observed result, and how it maps to ACID and Chapter 20 (schedules, conflict serializability, two phase locking, lost update, dirty read). Update db/errors.md and the current phase in AGENTS.md to 7.
```

You run the two window tests in SSMS yourselves and take the screenshots. Then **Push 5 (Alishba)**.

---

## Phase 7: triggers (DESIGN)

```
Read AGENTS.md, docs/design/conceptual_model.md (Sections 5 and 6) and db/20_procedures.sql.

Write db/21_triggers.sql (copy to 06_Triggers/triggers.sql). All triggers multi row safe and set based:
trg_Booking_BlockDoubleSale (choose INSTEAD OF or AFTER and justify), trg_Booking_ReserveVehicle (Reserved on active booking, Available on cancellation), trg_Vehicle_StatusGuard (reject transitions not in StatusTransition, write VehicleStatusHistory), trg_Delivery_Propagate (vehicle, booking and inquiry Delivered, assignment Completed, consultant back to Available), trg_ConsultantAssignment_Status (Assigned, Busy, Completed, Available, with ConsultantStatusHistory), trg_StockMovement_Apply (Purchase, Sale, Issue, TransferOut, TransferIn, Adjustment; THROW a clear error naming item, branch, available and requested before stock would go negative), trg_ServiceJobPart_IssueStock (same negative stock rule), trg_BranchStock_LowStockAlert (SystemAlert open and close), trg_Payment_PostLedger, trg_FinancialTransaction_Audit and audit triggers on Payment and Invoice (old and new values as JSON with FOR JSON PATH plus app user from SESSION_CONTEXT into AuditLog), trg_ApprovalRequest_History, trg_ApprovalAction_NoSelfApproval, trg_Inquiry_StatusHistory (plus first_contact_at), and outbox triggers for BranchStock, Vehicle status, ServiceBay status and ApprovalRequest into EventOutbox.
State the database settings relied on (RECURSIVE_TRIGGERS OFF, nested triggers ON) and guard chains with TRIGGER_NESTLEVEL where needed.

Then 06_Triggers/trigger_tests.sql: one block per trigger with the use case in one comment line, a BEFORE SELECT, the action, an AFTER SELECT; for business rule triggers the failing action inside TRY/CATCH printing the error. Each block wrapped in BEGIN TRAN ... ROLLBACK so the tests can be re-run. Run it and save the output to 06_Triggers/trigger_test_output.txt.
Write 06_Triggers/Triggers_Report.md: a table of all triggers (table, event, timing, purpose, requirement served), then one section per trigger with the use case, the important code excerpt, before and after tables from the test output, and [Screenshot] placeholders. Add an honest section on the cost of triggers (hidden work on every write, harder debugging) and why we still use them. Update the current phase in AGENTS.md to 8.
```

Then **Push 6 (Usman)**.

---

## Phase 8: views and latency (BUILD, then DESIGN for the report)

```
Read AGENTS.md and 04_SQL/ddl.sql.

Write db/22_views.sql (copy to 07_Views/views.sql):
Role views: vw_Consultant_VehicleStock (no purchase_cost, no margin, masked CNIC), vw_Consultant_MyLeads, vw_Workshop_JobBoard, vw_Workshop_BayStatus, vw_Inventory_BranchStock, vw_Inventory_StockAgeing, vw_Finance_VehicleMargin, vw_Finance_LedgerSummary, vw_Admin_AuditTrail.
Reporting views: vw_Report_SalesByBranchModel, vw_Report_LeadResponseTime, vw_Report_DeliveryTime, vw_Report_InventoryUtilization, vw_Report_ApprovalWorkflow.
One indexed view vw_Indexed_MonthlySales WITH SCHEMABINDING with a unique clustered index (COUNT_BIG(*), no outer joins, all indexed view rules).
GRANT SELECT on role views to the matching database roles and prove it in 07_Views/view_security_test.sql with EXECUTE AS USER for the consultant test user: the view works, selecting purchase_cost from Vehicle fails.

Build tools/bench/view_latency.sql: 8 query pairs (view vs equivalent base table query), each run 10 times cold (DBCC DROPCLEANBUFFERS, DBCC FREEPROCCACHE, dev machine only) and 10 times warm, capturing elapsed and CPU time (SET STATISTICS TIME ON) and logical reads (SET STATISTICS IO ON) into a BenchResult table. Include the indexed view with and without NOEXPAND. Save actual plans with SET STATISTICS XML ON as .sqlplan files in 07_Views/plans/. Export aggregated results to 07_Views/view_latency_results.csv.

Then write 07_Views/View_Latency_Report.md honestly: ordinary views are expanded inline by the optimizer, so they usually give the same plan and near equal time as the base query (show the evidence); the indexed view gives the real speedup, and show its cost on inserts into base tables; views still win on security and abstraction. Results table, a bar chart (matplotlib, black and grey only) of average warm latency per pair, and [Screenshot] placeholders for SSMS plans. Update the current phase in AGENTS.md to 9.
```

---

## Phase 9: indexing (BUILD, then DESIGN for the report)

```
Read AGENTS.md, 04_SQL/queries.sql and 07_Views/views.sql.

Write db/23_indexes.sql (copy to 08_Indexing/indexes.sql):
single column: IX_Vehicle_branch_id, IX_Vehicle_status, IX_Inquiry_created_at, IX_FinancialTransaction_txn_time
composite and covering: IX_Vehicle_variant_branch_status (variant_id, branch_id, status) INCLUDE (colour, list_price), IX_Inquiry_branch_status_priority (branch_id, status, priority, created_at), IX_FinancialTransaction_branch_time (branch_id, txn_time) INCLUDE (amount, category), IX_ServiceJob_workshop_status
filtered: IX_Vehicle_Available WHERE status = 'Available'
one nonclustered columnstore index on FinancialTransaction for analytics, justified
Each index has one comment line naming the query or screen that needs it.

tools/bench/index_bench.sql:
1. drop all performance indexes; run 10 target queries (branch lookup, make and model search, status filter, timestamp range, model + branch + status) 10 times each, recording time, CPU and logical reads into BenchResult; save estimated plans with SET SHOWPLAN_XML (the SQL Server equivalent of EXPLAIN) and actual plans with SET STATISTICS XML
2. create the indexes and repeat
3. write overhead: insert 50,000 Inquiry rows and update 50,000 Vehicle status values with 0, 3 and all indexes present, recording elapsed time and pages written
4. fragmentation (sys.dm_db_index_physical_stats) and usage (sys.dm_db_index_usage_stats)
Export 08_Indexing/index_results.csv and plans into 08_Indexing/plans/.

Then write 08_Indexing/Indexing_Report.md: per query the plan operator change (scan to seek, key lookup removed by INCLUDE), reads and time before and after, results table, black and grey chart, insert and update overhead with numbers, cases where an index did not help or was ignored (low selectivity status column, small tables), and the read vs write trade off for high frequency inquiry inserts. [Screenshot] placeholders. Update the current phase in AGENTS.md to 10.
```

Then **Push 7 (Alishba)**.

---

## Phase 10: backend API (DESIGN for skeleton, BUILD for routes)

Pause OneDrive sync before npm install.

```
Read AGENTS.md and docs/HANDOFF.md section 4. Create 09_Frontend/server: Node 20, Express, TypeScript, mssql, socket.io, bcrypt, jsonwebtoken, zod, helmet, express-rate-limit, pino, dotenv. Ask before adding anything else.
- src/db/pool.ts: one pool; execProc(name, params, userId) runs EXEC sp_set_session_context 'app_user_id', @userId on the same request/connection first, then the procedure
- src/auth: login with bcrypt compare against AppUser.password_hash, lockout after 5 failed attempts stored in the database, JWT in an httpOnly SameSite=strict cookie, logout, GET /me returning role and permissions
- src/middleware/requirePermission('booking.create') reading permissions from the JWT; the stored procedures still check permissions in the database (one comment explaining defence in depth)
- src/realtime/outbox.ts: poll EventOutbox every 1500 ms using processed_at and READPAST, emit Socket.IO events to rooms per branch and role
- src/jobs: if the server is SQL Server Express, run usp_EscalateOverdueJobs every 15 minutes and usp_RefreshLeadPriority hourly
- one error format; THROW errors 50000 to 50999 mapped to friendly 4xx messages using db/errors.md
- zod validation on every write route
First build the skeleton, auth and realtime, run it, and test login for one user per role with tools/api_smoke.http.
Then add REST routes by module, calling procedures or role views only (never raw table writes): inquiries, testdrives, bookings, vehicles, transfers, stock, parts requests, workshop, payments and invoices, expenses and procurement, approvals, reports (one endpoint per MIS report with filters and a drill down parameter), audit log (admin only). Pagination and server side sorting for big lists. Document all routes in 09_Frontend/server/API.md. Update the current phase in AGENTS.md to 11.
```

---

## Phase 11: frontend design system (DESIGN)

```
Read AGENTS.md and docs/PLAN.md section B6 carefully, including the AI design tells to avoid.
Create 09_Frontend/client with React 18, Vite, TypeScript, React Router, React Query, Framer Motion, Recharts, TanStack Table, socket.io-client, lucide-react, and plain CSS Modules with CSS variables (no Tailwind, no UI kit).
First write docs/design/ui_direction.md (one page) with the decisions and stop for my approval.
After approval build only the design system and shell:
- tokens.css: "dealer floor operations console" palette (warm off white, graphite, one signal orange accent, semantic statuses), 4 px spacing scale, radius 4 to 6 px, IBM Plex Sans and IBM Plex Mono self hosted, light theme and graphite dark theme
- components: Button, IconButton, Input, Select, DatePicker wrapper, Field with validation message, Badge for statuses, DataTable (sticky header, sorting, column visibility, row click to drawer, keyboard navigation), Drawer, Modal, Tabs, Toast, Skeleton, EmptyState with a simple line illustration, KpiTile, LiveIndicator, Timeline, Kanban column and card, Stepper
- motion.ts: shared transitions (spring for drag, 180 ms ease out for drawers, row stagger on first load only, number ticker for live stock); respect prefers-reduced-motion
- AppShell: role based left navigation, top bar with branch switcher, Ctrl+K global search (chassis number, booking number, customer phone), notification bell fed by Socket.IO, user menu
- Login page: split layout, left a large SVG line drawing of a car silhouette in graphite strokes with a slow draw on animation, right the form, clear errors for wrong password and locked account
- /styleguide route showing every component
Update the current phase in AGENTS.md to 12.
```

---

## Phase 12: role screens (BUILD, one new task per group)

Group A:
```
Read AGENTS.md, docs/design/ui_direction.md and 09_Frontend/server/API.md. Use only components from 09_Frontend/client/src/components; add missing ones there in the same style.
Build the Sales Consultant area: dashboard (my hot leads, today's test drives, my conversion this month), leads Kanban with drag between statuses calling the status API with spring animation, lead detail drawer with status history timeline, new inquiry form (branch, type, channel, cascading make, model, variant, preferred time, budget, payment preference), test drive scheduling, multi step booking form (customer, vehicle picker with LIVE availability per branch and number ticker, price and discount where a discount above my limit becomes an approval request with a clear message, advance payment), and a vehicle "build sheet" card per chassis. Handle the double booking error with a friendly message and refresh the vehicle list live.
```
Group B:
```
Same rules. Build the Inventory Manager area: branch stock grid with live Socket.IO updates (cells flash briefly on change), low stock alerts panel, vehicle inventory with filters (make, model, status, branch, ageing bucket), inter branch transfer request form and tracker (Requested, Approved, Dispatched, Received stepper), parts and accessories requests and stock movement ledger, a simple SVG Pakistan map with branch dots and stock counts. Then the Admin area: users and roles, permission matrix editor (role by permission checkbox grid), audit log viewer with filters and a JSON diff of old and new values.
```
Then **Push 8 (Usman)**.

Group C:
```
Same rules. Build the Workshop Manager area: live bay board (grid of bays per workshop that fill and empty with animation), job queue with urgent and warranty filters, open job card form (customer vehicle, job type, priority, promised time; shows which workshop and bay the system chose and why), issue parts to a job (clear message when stock would go negative), overdue and escalated jobs list with escalation level, workshop load comparison across branches.
```
Group D:
```
Same rules. Build the Finance Officer area: payment entry form (cash, bank lease with lease reference, installment, card), invoice view styled like a real printed dealership invoice with a print stylesheet, expense and procurement entry, budget vs actual per branch, refund requests. Build the Approvals inbox for every authorised role: pending list, request detail with full history timeline, approve or reject with a comment, live badge count.
```

---

## Phase 13: MIS dashboards (BUILD)

```
Read AGENTS.md, docs/design/ui_direction.md, 07_Views/views.sql and the reports endpoints in API.md.
Build the MIS area: 1 Sales by branch and model, 2 Inventory utilization and stock ageing, 3 Lead response time and delivery time, 4 Financial summary (income, expenses, refunds, budget vs actual), 5 Approval workflow (volume, approval rate, average decision time, by type and approver).
Each report: filter bar (date range, branch, make and model, consultant where relevant) kept in the URL query string, KPI tiles, one or two Recharts charts using our tokens (accent for the focus series, greys for the rest), drill down from branch to model to the individual bookings or jobs with a breadcrumb back, CSV export and a print layout.
Update the current phase in AGENTS.md to 14.
```
Take screenshots or PDF exports of each report into `11_MIS_Reports/`. Then **Push 9 (Alishba)**.

---

## Phase 14: integration and README (BUILD)

```
Read AGENTS.md. Write tools/e2e_story.md: a scripted demo of inquiry, test drive, booking, payment, delivery and after sales service, listing which role logs in at each step, what to click and what changes live in a second browser window. Write tools/e2e_check.js that walks the same chain through the API and fix any break. Add error boundaries and form validation messages wherever missing.
Write the final README.md: title, members with roll numbers (Usman Ibrahim 24i-2038, Alishba Inam 24i-2036), DBMS (SQL Server 2022), prerequisites, setup (run db/run_all, environment variables, npm install and start for server and client), login credentials for each role from docs/credentials.md, folder guide matching the ZIP, demo video link placeholder. Follow the writing rules.
```

---

## Phase 15: design rationale (DESIGN)

```
Read AGENTS.md, docs/design/conceptual_model.md, docs/design/mapping.md, 03_Normalization/Normalization.md, 05_Transactions/Transactions_Report.md, 06_Triggers/Triggers_Report.md, 07_Views/View_Latency_Report.md, 08_Indexing/Indexing_Report.md.
Write 10_Design_Rationale/Design_Rationale.md (10 to 14 pages) with references to our files and measured numbers: design decisions, choice of entities and relationships (why ServiceBay is weak, why the specializations, why a separate ledger), deliberate denormalisation, transaction approach and isolation level per operation, concurrency strategy (pessimistic lock for booking, READPAST queue for assignment, filtered unique index as last defence, rowversion where used), RBAC at application and database level, data security (bcrypt, certificate protected symmetric key, hashing for lookups, masking views), triggers and their automation impact and cost, views for abstraction and security and what the latency comparison showed, indexing strategy and observed improvements, read vs write trade offs, outbox design for real time, assumptions from the open questions, limits and what we would do next. First person plural, plain, specific, no buzzwords, no dashes as sentence breaks.
```
Both of you then rewrite the introduction, conclusion and any paragraph you cannot explain in your own words. Paste screenshots into all placeholders and convert every report to PDF.

---

## Phase 16: packaging (BUILD)

```
Check the repository against this list and report every missing or broken item without inventing content:
01_ERD/ERD.pdf; 02_Schema/Relational_Schema.pdf; 03_Normalization/Normalization.pdf; 04_SQL/ddl.sql, dml.sql, queries.sql; 05_Transactions/transactions.sql and Transactions_Report.pdf; 06_Triggers/triggers.sql and Triggers_Report.pdf; 07_Views/views.sql and View_Latency_Report.pdf; 08_Indexing/indexes.sql and Indexing_Report.pdf; 09_Frontend/ source, README and screenshots; 10_Design_Rationale/Design_Rationale.pdf; 11_MIS_Reports/; 12_Demo/; root README.md with members, roll numbers, setup, DBMS and credentials for each role.
Check that no node_modules, .env, build caches or tools/diagrams/preview are included and that every PDF opens. Then create 24I-2038_24I-2036.zip containing only the submission folders and README.md.
```
Before submitting, run every SQL file top to bottom on a fresh database. Then **Push 10 (Usman)**.
