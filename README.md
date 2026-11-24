# Smart Car Showroom Management System

**Database Systems semester project · FAST NUCES**

Usman Ibrahim (24i-2038) and Alishba Inam (24i-2036)

We built a dealership console for branches that share leads, vehicles, parts and workshop capacity. It follows a customer from inquiry through delivery and service. SQL Server keeps reservations, receipts and stock movements consistent when staff work at the same time.

![Administrator sales dashboard](09_Frontend/screenshots/push9-sales-dashboard.png)

## What the system covers

- Inquiry capture, consultant assignment, first contact and test drives.
- Chassis-level booking, advance and lease settlement, invoicing and delivery.
- Workshop jobs, bay status, parts issues and inter-branch transfers.
- Refund, discount, transfer and procurement approvals with a decision history.
- Five MIS families with branch and date filters, record detail and CSV export. The [report guide](11_MIS_Reports/README.md) includes exported clone results.
- Transaction, trigger, view and index evidence. The [design rationale](10_Design_Rationale/Design_Rationale.pdf) explains our choices and measured trade-offs.

| Role | Main work |
| --- | --- |
| Administrator | Assign inquiries, maintain branch and employee display data, review approvals, audit and MIS |
| Sales consultant | Manage scoped leads and test drives, book available vehicles, record deliveries |
| Inventory manager | Review stock, issue transfer and procurement requests, act on authorized inventory approvals |
| Workshop manager | Work within the assigned branch, open jobs, review bays and issue parts |
| Finance officer | Review invoices, enter payments and expenses, review eligible approvals and reports |

## Architecture

The browser uses HTML, CSS and JavaScript. A Node.js issuer serves the console and authenticates classroom users. The separate Node.js runner uses ODBC Driver 18 and Windows authentication to call a fixed, role-specific SQL entry point. SQL binds the application actor and operation to a short-lived, single-use capability. It checks role, row scope and business rules before protected operations. Passwords use salted hashes. The database encrypts selected customer and lease fields. The browser receives only the fields exposed by the relevant interface.

The database engine is SQL Server 2022 Developer, compatibility level 160. The historical full dataset contains 50,000 customers, 40,000 vehicles, 300,000 inquiries, 60,000 bookings, 80,000 jobs and 501,825 ledger postings. The verification clone contains the same seed base plus retained workflow fixtures. All displayed values are classroom demonstration data.

## Set up the database

1. Use Windows, SQL Server 2022 Developer, SSMS and SQLCMD with ODBC Driver 18. Use a dedicated course instance for a new build. Confirm the target before running scripts containing `USE ScmsDB`.
2. From the repository, load the local storage settings with `. .\tools\env\Enter-SCMS.ps1`. Review [database setup](docs/database_setup.md) and [storage policy](docs/SCMS_Storage_Policy.md) when working on the team machine.
3. Provision the private `db/security.local.sql` as described in the database setup guide. Set `SQL_SERVER` if the development instance differs from `localhost\SCMS2022`. Run `db\run_all.cmd` for numbered DDL, lookups, functions and roles. The scripts expect an authorized Windows SQL login.
4. Run `db\load_data.cmd sample` on the new development database. Use `small` for a scaled bulk seed or `full` for a deliberate performance rebuild. Run `db\deploy_procedures.cmd` to apply the combined Phase 7 procedure and trigger batch, then run `db/22_views.sql` and `db/23_indexes.sql` in order. The submitted SQL and evidence are in folders 04 to 08.
5. Use the ordinary database for the schema and SQL exercises. The application bridge has a separate setup and approval boundary.

## Run the protected demo

`ScmsDB` is the protected live project database. The console connects only to `ScmsDB_WebVerify` through the explicitly mapped issuer and runner Windows identities. Follow the [frontend guide](09_Frontend/README.md), [identity setup](09_Frontend/SECURITY-VERIFY.md) and [protected launch instructions](09_Frontend/PROTECTED-RUNTIME.md).

The dependencies are pinned in `tools/bench/package.json` and its lockfile. On a separate build directory, use a verified Node 24.22.3 x64 binary and run `npm ci` from `tools/bench` after reviewing the lockfile and approved native driver. Pause OneDrive sync before an install under OneDrive. The protected publication layout expects the reviewed packages at `tools/bench/node_modules` relative to the protected root. Only the issuer receives the separately supplied classroom fixture. The package excludes classroom credentials, shared keys and installed dependencies.

After the Push 9 bridge is installed in the authorized clone, use `tools/sql/Deploy-Mis.ps1 -CheckOnly` to compile and roll back the two MIS SQL definitions. Run it again without the switch to deploy. Publish the reviewed frontend files with administrator-controlled access. Use separate restricted sessions to start `runner.js` and then `server.js` with the protected Node executable and `--no-global-search-paths`. Both processes use the same ephemeral worker key. Open `http://127.0.0.1:3080` once both checks pass.

We verified the final six-file publication in `D:\SCMS-WebVerifyRuntime`. The runner uses `USMAN-PC\scms_web_runner_test` on port 3082; the issuer uses `USMAN-PC\scms_web_issuer_test` on port 3080. Both connect to `localhost\SCMS2022 / ScmsDB_WebVerify` and bind to loopback. The [acceptance record](12_Demo/PUSH10-Verification.md) records the live browser, workflow and SQL checks. The [MIS guide](11_MIS_Reports/README.md) links the five live screenshots.

The package contains source and locked dependency metadata. A clean-room build of the two protected identities and runtime was outside this final verification. Reviewers can use the PDFs, SQL scripts and screenshots independently of the local console.

## Demonstrate and verify

Follow the [live demo script](12_Demo/Demo_Script.md) for the inquiry, test drive, booking, payment, delivery, workshop and MIS sequence. Use private classroom credentials at the console and capture evidence after sign-in.

Run `node --check 09_Frontend/app.js`, `node --check 09_Frontend/mis.js` and `node --check 09_Frontend/server.js` for source checks. The [frontend guide](09_Frontend/README.md) describes the protected runner and HTTP verification commands. The [MIS guide](11_MIS_Reports/README.md) describes SQL reconciliation and date and scope semantics.

## Files and contributions

| Location | Contents |
| --- | --- |
| `01_ERD` to `03_Normalization` | Conceptual diagram, relational schema and normalization |
| `04_SQL` to `08_Indexing` | Implemented SQL and measured evidence |
| `09_Frontend` | Console, issuer and runner, security setup and screenshots |
| `10_Design_Rationale` to `12_Demo` | Design decisions, MIS evidence and demo instructions |
| `db` and `tools` | Numbered SQL, deployment and verification entry points |

Usman led the modelling, DDL and trigger work and reviewed the protected console integration. Alishba led data generation, query, transaction, view and indexing work. Both review the demo and explain the full design.

## Limits

The browser refreshes operational lists by polling. EventOutbox records committed events, and a separate event-delivery service remains future work. Procurement receiving and budget editing have no browser forms. Historical branch stock snapshots and a dedicated approval-priority field are unavailable. The capability-consumption-to-dispatch disconnect window has no separate timing measurement. See the rationale for what was verified and what remains open.

## Portfolio description

Built a SQL Server 2022 dealership MIS covering sales, inventory, finance and workshop operations. Implemented transaction-safe vehicle reservation and payment workflows, a role-based Node.js console, and five SQL-backed management reports. Measured concurrency behavior, view latency and index read/write trade-offs.
