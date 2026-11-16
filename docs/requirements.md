# Project Requirements

Source: DB_Project.docx and Deliverables_and_Rubric.docx (course handouts, copied without changes).

---

# Part 1. Project Statement (DB_Project.docx)

**Smart Car Showroom Management System**

> **Deadline:** 28<sup>th</sup> November,2026

# Instructions 

- All submissions must be made on Google Classroom.

- Groups of up to 3 members are allowed; cross-section groups are not permitted.

- Students are solely responsible for checking the final ZIP for corrupt files or viruses.

- Be prepared for a viva or any follow-up evaluation after submission.

- AI tools may be used .

- Zero marks will be awarded to students involved in plagiarism.

- Late submission is not allowed.

- The deadline will not be extended further because in the next week you will be having demos for this project.

# Smart Car Showroom Management System with Secure Transactions & Role-Based Control 

> A national automobile dealership chain operates showrooms and service workshops in multiple cities. Every day it receives thousands of customer inquiries, test-drive requests and vehicle bookings through its website, mobile app, call centre and walk-in customers. To manage sales, vehicle inventory, servicing and payments efficiently, the company plans to develop a Smart Car Showroom Management Information System (MIS).
>
> The system will be used by multiple stakeholders, including sales consultants, workshop managers, inventory managers, finance officers and administrators. It must support real-time coordination, highvolume transactions, secure data handling, analytical reporting, database-level automation and performance optimization, along with a complete frontend interface, making it a full-fledged enterpriselevel system.

# System Requirements 

## 1. Customer Inquiry & Booking 

> Customers can submit inquiries and bookings by providing:

- Preferred showroom branch (location)

- Inquiry type (test drive, purchase, trade-in, service appointment)

- Car model and variant of interest

- Time of inquiry

> The system should:

- Handle a continuous inflow of inquiries and bookings (high-frequency inserts)

- Allow real-time status tracking of each inquiry (New → Contacted → Test Drive → Negotiation → Booked → Delivered / Lost)

- Support filtering and prioritization of leads (e.g., hot leads, ready-to-buy customers)

## 2. Sales Team Management 

> The system maintains records of sales consultants, including:

- Specialization (new cars, used cars, commercial vehicles, car financing)

- Current branch

- Availability status

> Additional requirements:

- Dynamic assignment of leads based on branch and lead priority

- Real-time status updates (Available → Assigned → Busy → Completed)

- Historical tracking of consultant activities and sales performance

> **3. Vehicle & Inventory Management** The system tracks inventory such as:

- New vehicles (make, model, variant, colour, chassis/VIN number)

- Used and trade-in vehicles

- Spare parts

- Accessories (floor mats, alloy rims, dash cams)

> Enhancements:

- Branch/warehouse-wise inventory tracking

- Threshold alerts (low stock warnings for popular models and parts)

- Multi-step allocation workflows (reserve for booking → inter-branch transfer → delivery)

- Tracking of allocated vs sold/delivered vehicles and issued vs consumed parts

## 4. Service Workshop Coordination 

> Service workshops provide real-time updates about:

- Available service bays

- Vehicles currently in service

- Urgent and warranty repair jobs

> Additional features:

- Automated job assignment to workshops based on bay capacity

- Escalation handling for overdue or urgent jobs

- Workshop load balancing across branches

**5. Financial Management** The system records:

- Vehicle sale payments (full cash, bank leasing, installments) and booking advances

- Expenses (manufacturer procurement, transport, staff commissions, workshop costs)

- Trade-in valuations, parts procurement and service billing

> Enhancements:

- Transaction categorization (sale, expense, procurement, refund)

- Budget tracking per showroom branch

- Financial audit trails

## 6. High-Volume Transaction Processing 

> The system must handle a large number of concurrent operations such as:

- Inquiry and booking submissions

- Vehicle and parts allocations

- Sales consultant assignments

- Financial transactions

> Requirements:

- Concurrency control mechanisms

- Prevention of data inconsistency

- Handling of race conditions and conflicts (e.g., two customers booking the same car with the same chassis number at the same time)

## 7. Secure Transaction Requirements 

> Certain operations involve multiple dependent steps and must be treated as a single logical unit (transaction). Examples:

- Booking a vehicle and marking it as reserved in inventory

- Assigning a sales consultant and updating availability

- Recording a payment and generating the invoice

> The system must ensure:

- Atomicity, Consistency, Isolation, Durability (ACID properties)

- Rollback mechanisms in case of failure

- Proper transaction logging

**8. Role-Based Access Control (RBAC)** User roles include:

- Administrator

- Sales Consultant

- Workshop Manager

- Inventory Manager

- Finance Officer

> Requirements:

- Fine-grained access control

- Role-based permissions for CRUD operations

- Restricted data visibility per role

## 9. Approval-Based Workflow 

> Critical actions must follow an approval process. Examples:

- Discount requests above the consultant's limit

- Inter-branch vehicle transfer requests

- Financial approvals (booking refunds, large procurement orders)

> System behaviour:

- Requests stored in Pending state

- Approval/Rejection by authorized roles

- Execution only after approval

- Maintain approval history

10. **Data Security & Privacy** The system must ensure:

    - Secure authentication (login system)

    - Encrypted password storage

    - Protection of sensitive financial and customer data (CNIC, phone numbers, bank lease details)

    - Authorization checks before every critical operation

11. **MIS Reporting & Analytics** The system should generate:

    - Sales statistics by branch/model

    - Inventory utilization and stock-ageing reports

    - Lead response time and delivery time analytics

    - Financial summaries

    - Approval workflow reports

> Advanced expectations:

- Dashboard-based visualization

- Interactive filtering and drill-down analysis

## 12. Audit & Monitoring 

> The system should maintain logs of:

- User actions

- Data modifications

- Approval decisions

> Requirements:

- Full traceability

- Timestamped logs

- Support for auditing and compliance checks

## 13. Advanced Database Behaviour & Automation 

> The system must incorporate database-level intelligent mechanisms to automate operations and improve performance.

### Triggers (Event-Driven Automation) 

> The database should automatically respond to critical events such as:

- Updating vehicle and parts stock after a sale, transfer or issue

- Changing vehicle status (Available → Reserved → Sold → Delivered) and consultant status on assignment or completion

- Logging financial transactions into audit tables

- Enforcing business rules (e.g., preventing the sale of an already reserved or sold vehicle, preventing negative parts inventory)

> These triggers must ensure:

- Consistency without relying solely on application logic

- Automatic propagation of changes across related tables

- Reduction of manual intervention in critical workflows

### Views (Logical Data Abstraction & Access Control) 

> The system must define multiple database views to:

- Provide role-specific data visibility (e.g., finance officer vs sales consultant)

- Simplify complex joins for reporting and dashboards

- Restrict access to sensitive attributes (e.g., purchase cost and profit margins hidden from consultants)

> Additionally, the system should require:

- Comparative evaluation of query performance using views vs direct table queries • Identification of cases where views provide:

> o Faster response (optimized joins, pre-structured queries) o Better security and abstraction

- Measurement of query latency differences when using views versus base tables

## 14. Performance Optimization & Indexing 

> Given the high-volume nature of the system, database performance must be critically analysed. **Custom Indexing** Students must:

- Create indexes on frequently queried attributes such as:

  - Showroom branch / location o Car make and model

  - Vehicle status and inventory item type o Transaction timestamps

- Use both single-column and composite indexes (e.g., model + branch + status) **Query Performance Analysis**

> The system must include:

- Comparative analysis of queries executed with indexing vs without indexing • Measurement of query execution time and response latency • Identification of:

  - Scenarios where indexing improves performance

  - Cases where indexing may introduce overhead (e.g., inserts/updates)

## 15. Frontend Requirements 

> The system must include a complete user interface:

- Web-based dashboard for different roles • Role-specific views and functionalities • Forms for:

> o Customer inquiry and vehicle booking o Vehicle/parts requests and transfers o Financial entries

- Interactive dashboards (charts, tables)

- Real-time updates (or near real-time simulation), e.g., live stock availability per branch

> **16. Database Design Requirements** Students must design and submit:

### ERD (Entity Relationship Diagram) 

- Identify all entities

- Show relationships

- Include primary and foreign keys

### Relational Schema 

- Convert ERD into tables

- Clearly define attributes, primary keys and foreign keys

## 17. Design Rationale 

> Students must provide justification for:

- Database design decisions

- Choice of entities and relationships

- Transaction handling approach

- RBAC implementation strategy

- Indexing and performance considerations

## 18. Full-Fledged System Expectations 

> The project should be treated as a complete system, not just a database. Students must demonstrate:

- Integration of frontend + backend + database

- Realistic workflows (end-to-end: inquiry → test drive → booking → payment → delivery → aftersales service)

- Handling of concurrent operations

- Error handling and validation

- Modular and scalable design

> **19. Design Rationale (Advanced)** Students must now also justify:

- Use of triggers and their impact on automation

- Use of views for abstraction and security

- Performance comparison (views vs tables)

- Indexing strategy and observed latency improvements

- Trade-offs between read and write performance

---

# Part 2. Deliverables and Marking Rubric (Deliverables_and_Rubric.docx)

**Smart Car Showroom Management System**

> **Deliverables & Marking Rubric**

# Deliverables 

<table>
<colgroup>
<col style="width: 4%" />
<col style="width: 19%" />
<col style="width: 33%" />
<col style="width: 41%" />
</colgroup>
<thead>
<tr class="header">
<th><strong>#</strong></th>
<th><strong>Deliverable</strong></th>
<th><strong>What must be included</strong></th>
<th><strong>File(s) in ZIP</strong></th>
</tr>
</thead>
<tbody>
<tr class="odd">
<td>1</td>
<td><strong>ERD Diagram</strong></td>
<td><p>All entities (Customer, Inquiry,</p>
<p>Branch, Sales Consultant, Vehicle,</p>
<p>Part, Accessory, Workshop,</p>
<p>Service Job, Booking, Payment,</p>
<p>Approval Request, User, Role, Audit Log, etc.) with attributes, relationships, cardinality, PKs and FKs.</p></td>
<td>01_ERD/ERD.pdf (or .png)</td>
</tr>
<tr class="even">
<td>2</td>
<td><p><strong>Relational</strong></p>
<p><strong>Schema</strong></p></td>
<td>Every table converted from the ERD with attributes, data types, primary keys and foreign keys clearly marked.</td>
<td>02_Schema/Relational_Schema.pdf</td>
</tr>
<tr class="odd">
<td>3</td>
<td><strong>Normalization Steps</strong></td>
<td><p>Functional dependencies and stepby-step 1NF → 2NF → 3NF</p>
<p>(BCNF where applicable) for the main tables, with reasoning at each step.</p></td>
<td>03_Normalization/Normalization.pdf</td>
</tr>
<tr class="even">
<td>4</td>
<td><p><strong>SQL</strong></p>
<p><strong>Implementation</strong></p></td>
<td>DDL (tables, constraints), DML (realistic sample data; large data set for performance tests) and queries covering inquiries, bookings, inventory, workshops and finance.</td>
<td>04_SQL/ddl.sql, dml.sql, queries.sql</td>
</tr>
<tr class="odd">
<td>5</td>
<td><p><strong>Transaction</strong></p>
<p><strong>Handling</strong></p>
<p><strong>Demonstration</strong></p></td>
<td><p>Scripts and screenshots for: booking a vehicle + reserving stock; assigning a consultant + updating availability; recording a payment + generating an invoice. Show COMMIT, ROLLBACK on</p>
<p>failure, isolation level used and a concurrent double-booking test on the same chassis number.</p></td>
<td><p>05_Transactions/transactions.sql +</p>
<p>Transactions_Report.pdf</p></td>
</tr>
<tr class="even">
<td>6</td>
<td><p><strong>Trigger</strong></p>
<p><strong>Implementation &amp;</strong></p>
<p><strong>Use Cases</strong></p></td>
<td>Triggers for stock update on sale/transfer, vehicle and consultant status change, audit logging of financial transactions, and business rules (no sale of a reserved/sold vehicle, no negative parts stock). Each with a use case and before/after output.</td>
<td><p>06_Triggers/triggers.sql +</p>
<p>Triggers_Report.pdf</p></td>
</tr>
<tr class="odd">
<td>7</td>
<td><p><strong>View Definitions</strong></p>
<p><strong>&amp; Performance Comparison</strong></p></td>
<td>Role-specific views (e.g., consultant view hiding cost and margin), reporting views, and a latency comparison of views vs base-table queries with execution times.</td>
<td><p>07_Views/views.sql +</p>
<p>View_Latency_Report.pdf</p></td>
</tr>
<tr class="even">
<td><strong>#</strong></td>
<td><strong>Deliverable</strong></td>
<td><strong>What must be included</strong></td>
<td><strong>File(s) in ZIP</strong></td>
</tr>
<tr class="odd">
<td>8</td>
<td><p><strong>Indexing Strategy</strong></p>
<p><strong>&amp; Query</strong></p>
<p><strong>Performance</strong></p>
<p><strong>Report</strong></p></td>
<td>Single-column and composite indexes (branch, make/model, vehicle status, transaction timestamp). Execution plans (EXPLAIN) and timings with vs without indexes, plus insert/update overhead.</td>
<td><p>08_Indexing/indexes.sql +</p>
<p>Indexing_Report.pdf</p></td>
</tr>
<tr class="even">
<td>9</td>
<td><strong>Frontend Interface</strong></td>
<td>Working web app (or screens) with login, role-based dashboards, inquiry/booking, vehicle/parts request and financial entry forms, approval screens and near realtime stock updates.</td>
<td>09_Frontend/ (source code + README + screenshots)</td>
</tr>
<tr class="odd">
<td><blockquote>
<p>10</p>
</blockquote></td>
<td><strong>Design Rationale Document</strong></td>
<td>Justification of design decisions, entities and relationships, transaction approach, RBAC strategy, triggers, views, indexing and read/write trade-offs.</td>
<td>10_Design_Rationale/Design_Rationale.pdf</td>
</tr>
<tr class="even">
<td><blockquote>
<p>11</p>
</blockquote></td>
<td><strong>MIS Reports / Dashboards</strong></td>
<td>Sales by branch/model, inventory utilization and stock ageing, lead response and delivery time, financial summaries and approval workflow reports, with filters and drill-down.</td>
<td>11_MIS_Reports/ (screenshots or exported reports)</td>
</tr>
<tr class="odd">
<td><blockquote>
<p>12</p>
</blockquote></td>
<td><p><strong>System</strong></p>
<p><strong>Demonstration</strong></p></td>
<td>Short recorded or live demo of the end-to-end flow: inquiry → test drive → booking → payment → delivery → service. Optional but recommended.</td>
<td>12_Demo/demo.mp4 (or link in README)</td>
</tr>
</tbody>
</table>

# Submission Structure 

Submit one ZIP file on Google Classroom named **24I-XXXX_24I-XXXX_24I-XXXX.zip**, organised as follows:

> 01_ERD/
>
> 02_Schema/
>
> 03_Normalization/
>
> 04_SQL/
>
> 05_Transactions/
>
> 06_Triggers/

<table>
<colgroup>
<col style="width: 7%" />
<col style="width: 73%" />
<col style="width: 19%" />
</colgroup>
<thead>
<tr class="header">
<th><blockquote>
<p><strong>#</strong></p>
</blockquote></th>
<th><strong>Component</strong></th>
<th><blockquote>
<p><strong>Marks</strong></p>
</blockquote></th>
</tr>
</thead>
<tbody>
<tr class="odd">
<td><blockquote>
<p>1</p>
</blockquote></td>
<td>ERD Diagram</td>
<td><blockquote>
<p>8</p>
</blockquote></td>
</tr>
<tr class="even">
<td><blockquote>
<p>2</p>
</blockquote></td>
<td>Relational Schema</td>
<td><blockquote>
<p>5</p>
</blockquote></td>
</tr>
<tr class="odd">
<td><blockquote>
<p>3</p>
</blockquote></td>
<td>Normalization Steps</td>
<td><blockquote>
<p>7</p>
</blockquote></td>
</tr>
</tbody>
</table>

> 07_Views/
>
> 08_Indexing/
>
> 09_Frontend/
>
> 10_Design_Rationale/
>
> 11_MIS_Reports/
>
> 12_Demo (optional)/
>
> README.md (group members, roll numbers, setup and run steps, DBMS used, login credentials for each
>
> role)

# Marks Summary 

<table>
<colgroup>
<col style="width: 7%" />
<col style="width: 73%" />
<col style="width: 19%" />
</colgroup>
<thead>
<tr class="header">
<th><blockquote>
<p><strong>#</strong></p>
</blockquote></th>
<th><strong>Component</strong></th>
<th><blockquote>
<p><strong>Marks</strong></p>
</blockquote></th>
</tr>
</thead>
<tbody>
<tr class="odd">
<td><blockquote>
<p>4</p>
</blockquote></td>
<td>SQL Implementation (DDL + DML + Queries)</td>
<td><blockquote>
<p>12</p>
</blockquote></td>
</tr>
<tr class="even">
<td><blockquote>
<p>5</p>
</blockquote></td>
<td>Transaction Handling</td>
<td><blockquote>
<p>10</p>
</blockquote></td>
</tr>
<tr class="odd">
<td><blockquote>
<p>6</p>
</blockquote></td>
<td>Trigger Implementation &amp; Use Cases</td>
<td><blockquote>
<p>8</p>
</blockquote></td>
</tr>
<tr class="even">
<td><blockquote>
<p>7</p>
</blockquote></td>
<td>Views &amp; Performance Comparison</td>
<td><blockquote>
<p>8</p>
</blockquote></td>
</tr>
<tr class="odd">
<td><blockquote>
<p>8</p>
</blockquote></td>
<td>Indexing Strategy &amp; Performance Report</td>
<td><blockquote>
<p>8</p>
</blockquote></td>
</tr>
<tr class="even">
<td><blockquote>
<p>9</p>
</blockquote></td>
<td>Frontend Interface</td>
<td><blockquote>
<p>12</p>
</blockquote></td>
</tr>
<tr class="odd">
<td><blockquote>
<p>10</p>
</blockquote></td>
<td>Design Rationale Document</td>
<td><blockquote>
<p>6</p>
</blockquote></td>
</tr>
<tr class="even">
<td><blockquote>
<p>11</p>
</blockquote></td>
<td>MIS Reports / Dashboards</td>
<td><blockquote>
<p>6</p>
</blockquote></td>
</tr>
<tr class="odd">
<td><blockquote>
<p>12</p>
</blockquote></td>
<td>Viva &amp; Overall Integration</td>
<td><blockquote>
<p>10</p>
</blockquote></td>
</tr>
<tr class="even">
<td></td>
<td><strong>Total</strong></td>
<td><blockquote>
<p><strong>100</strong></p>
</blockquote></td>
</tr>
</tbody>
</table>

# Penalties 

| **Issue**                                                                                                                                                    | **Penalty**                                |
|--------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------|
|                                                                                                                                                              |                                            |
| Late submission                                                                                                                                              | Not accepted (zero)                        |
| Wrong ZIP naming convention                                                                                                                                  | −5 marks                                   |
| Corrupt files or scripts that cannot be opened/run                                                                                                           | Marks for that deliverable not awarded     |
| Member absent from viva without valid reason                                                                                                                 | Zero for that member                       |
| Cross-section group                                                                                                                                          | Submission not accepted                    |
| Specific member not able to answer a question asked from them (Every group member should be able to explain what is happening in any part of the assignment) | -5 for that student in the respective part |
