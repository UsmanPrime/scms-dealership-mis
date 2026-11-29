# Smart Car Showroom Management System

![SCMS dealership operations banner](docs/assets/banner.svg)

![Technology stack including SQL Server 2022, T-SQL, Node.js and vanilla JavaScript](docs/assets/stack.svg)

We built SCMS for the FAST-NUCES Database Systems course. It follows a customer from inquiry and test drive through vehicle reservation, payment, delivery and workshop service. Staff work from the same SQL Server records, with permissions scoped to their roles and branches.

## The console

| Desktop sign-in | Mobile sign-in |
| --- | --- |
| [![Desktop sign-in with the glass panel](09_Frontend/screenshots/final-login-desktop.png)](09_Frontend/screenshots/final-login-desktop.png) | [![Mobile sign-in](09_Frontend/screenshots/final-login-mobile.png)](09_Frontend/screenshots/final-login-mobile.png) |

| Role | Main workflows | Live screenshot |
| --- | --- | --- |
| Administrator | Assign consultants, review branch performance, decide approvals and inspect audit history | [Administrator](09_Frontend/screenshots/final-dashboard-desktop.png) |
| Sales consultant | Score and track leads, schedule test drives, record trade-in valuations, make bookings and deliver settled vehicles | [Sales](09_Frontend/screenshots/final-sales-desktop.png) |
| Inventory manager | Inspect stock and reorder alerts, transfer vehicles and parts, accept trade-ins and receive approved orders | [Inventory](09_Frontend/screenshots/final-inventory-dashboard.png) |
| Workshop manager | Route jobs by bay capacity, handle urgent and overdue work, issue parts and reconcile consumption and returns | [Workshop](09_Frontend/screenshots/final-workshop-desktop.png) |
| Finance officer | Record advances, settlements and expenses, inspect invoices and ledger entries, and review financial approvals | [Finance](09_Frontend/screenshots/final-finance-dashboard.png) |

![Finance MIS with branch filters and drill-down](09_Frontend/screenshots/final-mis-desktop.png)

The five MIS reports cover sales performance, inventory and ageing, lead response and delivery, financial management, and approvals. Users can filter reports, open detail views and export CSV. The coursework also covers consultant workload, warranty jobs, trade-in intake, branch budgets, financial audit trails, and discount, stock transfer, refund and procurement approvals. [Report guide](11_MIS_Reports/README.md) · [Requirements coverage](10_Design_Rationale/Final_Requirements.md) · [Mobile stock receipt](09_Frontend/screenshots/final-receipt-mobile.png)

## Decision Support Centre

The replenishment report accounts for reservations and outstanding orders before suggesting branch transfers and purchases. Financial reconciliation compares eligible payments, receipts, refunds, trade-ins, warranty postings, stock movements and deliveries with their related records. Both reports are read-only. [Design, evidence and viva examples](11_MIS_Reports/Decision_Support.md) · [Mobile DSS](09_Frontend/screenshots/dss-mobile.png)

~~~mermaid
flowchart LR
    S["Thresholds, reservations and ordered stock"] --> R["Transfer, procure or wait recommendation"]
    F["Business records and ledger links"] --> E["Match or flag exception"]
    R --> H["Staff review and existing workflows"]
    E --> H
~~~

| Replenishment | Financial reconciliation |
| --- | --- |
| [![Inventory replenishment recommendations](09_Frontend/screenshots/dss-replenishment.png)](09_Frontend/screenshots/dss-replenishment.png) | [![Financial reconciliation detail](09_Frontend/screenshots/dss-reconciliation.png)](09_Frontend/screenshots/dss-reconciliation.png) |

## Architecture and authorization

~~~mermaid
flowchart LR
    Browser["Browser · HTML, CSS and JavaScript"]
    Issuer["Node.js issuer · sessions and API"]
    Runner["Node.js runner · restricted SQL execution"]
    DB[("SQL Server 2022")]
    Browser <-->|"Loopback HTTP and JSON"| Issuer
    Issuer <-->|"Authenticated local TLS"| Runner
    Issuer -->|"ODBC · identity and capability issuance"| DB
    Runner -->|"ODBC · parameterized role entry point"| DB
~~~

The issuer and runner use separate restricted Windows identities. SQL validates the application role, branch and operation. Each capability is short lived, bound to the actor and exact payload, and redeemed once. Passwords use bcrypt, and designated sensitive fields use SQL Server encryption. [Security and deployment guide](09_Frontend/SECURITY-VERIFY.md)

~~~mermaid
sequenceDiagram
    actor Staff
    participant Issuer as Node issuer
    participant Runner as Node runner
    participant SQL as SQL Server
    Staff->>Issuer: Submit sign-in form
    Issuer->>SQL: Look up active account
    SQL-->>Issuer: Identity and password hash
    Issuer->>Issuer: Verify bcrypt and create session
    Issuer-->>Staff: Set HTTP-only session cookie
    Staff->>Issuer: Request report or business operation
    Issuer->>SQL: Recheck account and issue payload-bound capability
    SQL-->>Issuer: Single-use capability
    Issuer->>Runner: Send capability and payload over local TLS
    Runner->>SQL: Call fixed role entry point
    SQL->>SQL: Redeem capability and run authorized SQL
    SQL-->>Runner: Rows or business error
    Runner-->>Issuer: Result
    Issuer-->>Staff: JSON response
~~~

## Dealership workflows

~~~mermaid
flowchart LR
    A["Inquiry and lead score"] --> B["Consultant assignment"]
    B --> C["Contact or test drive"]
    C --> D["Negotiation"]
    D --> E["Book and reserve vehicle"]
    D --> L["Close as Lost with reason"]
    E --> F["Record payment and invoice"]
    F --> G["Deliver settled vehicle"]
    G --> H["Vehicle eligible for aftersales service"]
~~~

~~~mermaid
flowchart TD
    subgraph Procurement
        P["Draft parts or accessory order"] --> Q["Request approval"]
        Q --> R["Approve and execute order"]
        R --> S["Receive stock against ordered line"]
        S --> T["Update stock and ledger"]
    end
    subgraph Workshop
        U["Open service job"] --> V["Route to free bay or queue job"]
        V --> W["Escalate urgent or overdue job"]
        V --> X["Issue workshop parts"]
        W --> X
        X --> Y["Record consumed and returned parts"]
        Y --> Z["Return unused units to branch stock"]
    end
~~~

The detailed diagram set covers role scope, trade-in, receiving, workshop routing, approvals and the shared MIS/DSS read path. [System architecture and business workflow diagrams](docs/Architecture_and_Workflows.md)

## Database design and evidence

The core schema has **50 tables, 472 columns and 117 foreign keys**. We mapped the ERD to relational keys and analyzed functional dependencies through BCNF. The query catalog contains **35 queries**. Booking, assignment and payment use transactions. A filtered unique index protects active vehicle bookings, and set-based triggers apply stock movements and audit financial postings. [Normalization](03_Normalization/Normalization.pdf) · [Query catalog](04_SQL/Query_Catalog.md) · [Trigger report](06_Triggers/Triggers_Report.pdf)


[Combined ERD PDF](01_ERD/ERD.pdf) · [Editable ERD master](01_ERD/ERD.drawio) · [Main conceptual ERD](01_ERD/01_Main_Conceptual_ERD.drawio) · [Relational schema PDF](02_Schema/Relational_Schema.pdf) · [Table dictionary PDF](02_Schema/Relational_Schema_Tables.pdf)

| Subject | Conceptual ERD | Logical ERD | Relational diagram |
| --- | --- | --- | --- |
| Organisation and security | [Conceptual](01_ERD/02_Organisation_and_Security.drawio) | [Logical](02_Schema/01_Logical_Organisation_and_Security.drawio) | [Tables](02_Schema/Relational_Tables/01_Organisation_and_Security.drawio) |
| Sales and CRM | [Conceptual](01_ERD/03_Sales_and_CRM.drawio) | [Logical](02_Schema/02_Logical_Sales_and_CRM.drawio) | [Tables](02_Schema/Relational_Tables/02_Sales_and_CRM.drawio) |
| Vehicles and inventory | [Conceptual](01_ERD/04_Vehicles_and_Inventory.drawio) | [Logical](02_Schema/03_Logical_Vehicles_and_Inventory.drawio) | [Tables](02_Schema/Relational_Tables/03_Vehicles_and_Inventory.drawio) |
| Workshop | [Conceptual](01_ERD/05_Workshop.drawio) | [Logical](02_Schema/04_Logical_Workshop.drawio) | [Tables](02_Schema/Relational_Tables/04_Workshop.drawio) |
| Finance, approvals and audit | [Conceptual](01_ERD/06_Finance_Approvals_and_Audit.drawio) | [Logical](02_Schema/05_Logical_Finance_Approvals_and_Audit.drawio) | [Tables](02_Schema/Relational_Tables/05_Finance_Approvals_and_Audit.drawio) |

| Check | Observed result |
| --- | --- |
| Browser and SQL workflow acceptance | Nine classroom accounts across five roles. SQL readback matched trade-in, inquiry, workshop and receiving changes. [Acceptance](10_Design_Rationale/Browser_Acceptance.md) |
| Booking concurrency | Two runs with 50 clients targeting the same vehicle each left one active booking. [Transaction report](05_Transactions/Transactions_Report.pdf) · [Core procedure reference](05_Transactions/Core_Transaction_Procedures.sql) |
| Ledger indexing | A warm-cache one-day query dropped from 53 ms to 3 ms and from 10,107 to 13 logical reads. A 120-row insert logged 14% more bytes with the index. [Indexing report](08_Indexing/Indexing_Report.pdf) · [Index coverage](08_Indexing/Index_Coverage.md) |
| View comparison | Five ordinary views returned the same rows and plan hashes as the corresponding table queries in the recorded runs. [View report](07_Views/View_Latency_Report.pdf) |

The benchmark figures describe one local SQL Server instance with generated data. The saved acceptance runs used the original verification environments. A full fresh installation on a second workstation remains unverified. Workshop escalation is staff-triggered.

## Local setup

**DBMS** SQL Server 2022 Developer. Use Windows x64, Windows PowerShell 5.1 x64, SQL Server Shared Memory, ODBC Driver 18, Node.js 24 x64 with npm, and MSYS2 x64 Perl with bcrypt support.

1. From the extracted project root in an elevated Windows PowerShell session, create two local standard accounts and run the installer as a Windows-authenticated SQL administrator. Use a new `ScmsDB_Classroom` database. Substitute `lpc:localhost` for a default instance or `lpc:localhost\YOUR_INSTANCE` for a differently named instance.

   ~~~powershell
   New-LocalUser -Name scms_class_issuer -Password (Read-Host 'Issuer Windows password' -AsSecureString)
   New-LocalUser -Name scms_class_runner -Password (Read-Host 'Runner Windows password' -AsSecureString)
   .\tools\sql\Install-Classroom.ps1 -Server 'lpc:localhost\SCMS2022' -Apply
   ~~~

   Enter a fresh master-key password at the installer prompt. The installer creates the schema and encryption objects, loads `db/10_sample_data.sql`, installs the procedures and triggers, applies `db/22_views.sql` and `db/23_indexes.sql`, then installs the guarded web bridge, MIS and DSS. It provisions the issuer and runner mappings with eight explicit grants. [Classroom installation](09_Frontend/Classroom_Launch.md) · [Standalone SQL exercises](docs/database_setup.md)

2. Install the locked backend dependencies in an administrator-controlled build location.

   ~~~powershell
   Push-Location .\tools\bench
   npm ci
   Pop-Location
   ~~~

   In the MSYS2 MSYS shell, update with `pacman -Syu` and install with `pacman -S --needed perl libxcrypt gcc-libs`. Prepare a protected runtime such as `C:\Program Files\SCMS Classroom`. Copy `09_Frontend`, `tools\bench\node_modules` and the matching MSYS2 Perl executable and DLLs under `perl\usr\bin`. Give the two standard accounts read and execute access only. Verify their effective access before starting. [Protected paths, dependency files and ACL setup](09_Frontend/PROTECTED-RUNTIME.md)

3. Open separate `powershell.exe -NoProfile` sessions as the runner and issuer. In both shells, set the same Shared Memory endpoint used by the installer and enter the same fresh random 32-byte worker key as 64 hexadecimal characters. Keep it out of files and command-line arguments.

   ~~~powershell
   Set-Location -LiteralPath 'C:\Program Files\SCMS Classroom'
   $node = 'C:\Program Files\nodejs\node.exe'
   Remove-Item Env:\NODE_OPTIONS,Env:\NODE_PATH,Env:\MSNODESQLV8_PREBUILD,Env:\SCMS_VERIFY_SESSION_SECONDS -ErrorAction SilentlyContinue
   Get-ChildItem Env: | Where-Object Name -like 'npm_config_*' | Remove-Item
   $env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
   $env:SCMS_SQL_SERVER = 'lpc:localhost\SCMS2022'
   $env:SCMS_DATABASE = 'ScmsDB_Classroom'
   $env:SCMS_WORKER_PORT = '3182'
   $env:SCMS_PORT = '3380'
   $secret = Read-Host 'Shared worker key in hex' -AsSecureString
   $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
   try { $env:SCMS_WORKER_KEY = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
   finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $secret.Dispose() }
   ~~~

   Start the runner first, then start the issuer in its separate session.

   | Session | Startup command |
   | --- | --- |
   | Runner | `& $node --no-global-search-paths .\09_Frontend\runner.js` |
   | Issuer | `& $node --no-global-search-paths .\09_Frontend\server.js` |

   Confirm both startup messages name `ScmsDB_Classroom`. Open [http://127.0.0.1:3380/](http://127.0.0.1:3380/). Stop the issuer first and clear `Env:\SCMS_WORKER_KEY` in both shells after stopping. [Live demo](12_Demo/Demo_Script.md)

Authorized evaluators can obtain the synthetic sign-ins from the private Classroom ZIP or either group member. [Classroom accounts](docs/Classroom_Accounts.md) · [Release contents](docs/Release_Contents.md)

## Repository map

| Path | Purpose |
| --- | --- |
| [01_ERD](01_ERD), [02_Schema](02_Schema), [03_Normalization](03_Normalization) | Conceptual and relational design |
| [04_SQL](04_SQL), [05_Transactions](05_Transactions), [06_Triggers](06_Triggers) | SQL, transaction and automation deliverables |
| [07_Views](07_Views), [08_Indexing](08_Indexing) | Views, execution plans and performance evidence |
| [09_Frontend](09_Frontend), [10_Design_Rationale](10_Design_Rationale), [11_MIS_Reports](11_MIS_Reports), [12_Demo](12_Demo) | Console and screenshots, design rationale, reports and live demo |
| [db](db), [tools](tools), [docs](docs) | Numbered SQL, setup and benchmark tools, architecture and classroom guides |

## Academic credits

**FAST-NUCES Islamabad · Database Systems semester project**

| Member | Final team responsibilities | Contribution |
| --- | --- | --- |
| **Usman Ibrahim (24i-2038)** | Project lead and database developer. Requirements, conceptual modeling, DDL, transactions, triggers, indexing, security, backend integration and financial reconciliation. | 50% |
| **Alishba Inam (24i-2036)** | Database and frontend developer. ERD and relational mapping, normalization, data generation, queries, views, frontend, MIS visualizations, replenishment and academic documentation. | 50% |

Both members collaborated on integration, workflows and validation. [Full contribution record](docs/Contributions.md)

We used AI assistance under the course allowance. The two original showroom photographs were generated for SCMS with OpenAI ImageGen. [Design rationale](10_Design_Rationale/Design_Rationale.pdf)
