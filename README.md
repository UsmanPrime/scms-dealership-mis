# Smart Car Showroom Management System

We built SCMS for the FAST-NUCES Database Systems course. A dealership needs to carry one inquiry through vehicle reservation, payment, delivery and aftersales service. SCMS links those operations in SQL Server so staff can share the same records across branches and managers can reconcile stock and receipts.

![SCMS dealership operations banner](docs/assets/banner.svg)

![Sales dashboard from the SQL-backed console](09_Frontend/screenshots/push9-sales-dashboard.png)

## Dealership workflows

| Role | Work in the console |
| --- | --- |
| Administrator | Assign leads, review approvals, maintain display details, inspect audits and open management reports. |
| Sales consultant | Contact leads, schedule test drives, reserve a vehicle by chassis, request discounts and deliver settled bookings. |
| Inventory manager | Inspect stock and reorder alerts, request transfers and procurement, and process approved transfers. |
| Workshop manager | Inspect branch jobs and bays, open service work and issue parts. |
| Finance officer | Review invoices, post advances and settlements, record expenses and review financial approvals. |

Five management reports cover sales by branch and model, inventory utilization and ageing, lead response and delivery times, finance, and approvals. Each report supports summary and detail views. Filters and CSV export use data returned by the backend. [Live report evidence](11_MIS_Reports/README.md)

## Database and application

The browser uses HTML, CSS and JavaScript. Node.js serves the application and JSON API and checks the staff session before requesting SQL work. A separate Node.js runner sends parameterized SQL requests using ODBC Driver 18 through the native mssql/msnodesqlv8 adapter. During booking the SQL procedure checks the actor and vehicle. A trigger reserves the vehicle in the same transaction. The browser refreshes from the committed database state. The verified academic runtime uses two restricted Windows identities and a local authenticated TLS channel.

SQL Server 2022 Developer stores the business data. Our [ERD](01_ERD/ERD.pdf) shows the dealership entities and relationships. The [relational schema](02_Schema/Relational_Schema.pdf) maps those relationships to keys. The [typed table reference](02_Schema/Relational_Schema_Tables.pdf) and the [normalization report](03_Normalization/Normalization.pdf) explain the physical design and dependencies.

- [SQL source](db) defines tables, constraints, seed data, 35 queries, functions and stored procedures. Booking, consultant assignment and payment commit their dependent updates together. A filtered unique index backs up the booking check for one active reservation per vehicle.
- [Triggers](06_Triggers/Triggers_Report.pdf) propagate operational status and stock changes and audit selected financial events. [Role views](07_Views/View_Latency_Report.pdf) give roles access to the appropriate rows and columns.
- The issuer authenticates staff with salted bcrypt password hashes. SQL capabilities bind the signed-in actor, role and exact operation to a short-lived, single-use token. The runner invokes a fixed SQL entry point. Database grants and scope checks limit what each role can do. Selected identity and lease fields use database encryption.
- Our [design rationale](10_Design_Rationale/Design_Rationale.pdf) explains the choices and their costs.

## Procurement receiving

The isolated receiving revision adds partial parts and accessory receipts and VIN-by-VIN receipt for existing vehicle orders. SQL keeps the order, inventory, audit and final procurement posting in one transaction. We validated receiving on the disposable SQL Server and restricted browser build. See the [procurement evidence](05_Transactions/Procurement_Receiving_Evidence.md). The earlier measurements and protected console acceptance describe their original test runs.

## Saved measurements

- Two 50-client tests attempted to book the same synthetic vehicle. Each produced one active reservation and 49 expected rejections. [Transaction report](05_Transactions/Transactions_Report.pdf)
- Five ordinary views returned the same rows and plan hashes as equivalent base-table queries in 11 warmed runs per form. The small timing differences varied by query. [View report](07_Views/View_Latency_Report.pdf)
- The one-day ledger query fell from 53 to 3 ms in median server elapsed time and from 10,107 to 13 logical reads. A separate 120-row ledger insert test logged 14% more bytes. These are local warm-cache measurements for one dataset and filter. [Indexing report](08_Indexing/Indexing_Report.pdf)
- The protected console verification covered nine demo accounts, five role homes and five reports reconciled against SQL and browser CSV output. [Acceptance record](12_Demo/PUSH10-Verification.md)

## Run locally

Use a dedicated Windows course instance with SQL Server 2022, SSMS or sqlcmd, and ODBC Driver 18. Set the intended server, provision the local database master-key secret and follow the numbered setup order. Load sample or bulk data before deploying the operational triggers. [Database setup](docs/database_setup.md)

For the web console, use the approved verification clone and restricted Windows accounts described in the [console guide](09_Frontend/README.md). The locked Node dependencies are in tools/bench. The protected launch also requires a reviewed Node x64 and Perl runtime and a separately provisioned TLS key. Obtain the role demo credentials from the team through the private academic handoff. The [live demo script](12_Demo/Demo_Script.md) follows the inquiry through service.

The optional browser-only showcase is a separate local artifact. It uses JavaScript fixtures and simulates a smaller workflow. The screenshots and SQL measurements above come from the academic implementation.

## Limits and credits

The browser refreshes operational screens by polling. The database records outbox events for future delivery. Budget editing and historical stock snapshots are outside the browser interface. The saved protected acceptance predates the receipt operation. The protected Windows setup was verified on the team machine. A clean installation on a second machine and the Azure SQL port remain unverified.

Usman Ibrahim (24i-2038) and Alishba Inam (24i-2036) built SCMS for FAST-NUCES. Usman led modelling, DDL and trigger work and reviewed the protected console integration. Alishba led data generation, queries, transactions, views and indexing. We both explain the full system. We used AI assistance during development and portfolio preparation under the course allowance.
