# SCMS Design Rationale

Usman Ibrahim (24i-2038) and Alishba Inam (24i-2036) · FAST NUCES

## Business problem and scope

We designed SCMS for a dealership group with several branches and a shared vehicle, parts and service operation. A consultant needs to know whether a particular chassis can be promised. A workshop manager needs to know whether the branch has an available part. Finance needs to trace a receipt back to an invoice and a ledger entry. Management needs comparable results across locations.

We followed a purchase from inquiry through assignment, first contact, test drive, booking, payment, delivery and service. We included approval routing where an action changes money or moves inventory across branches. Inventory and finance have different responsibilities, and a decision has to identify the person who made it.

The historical bulk dataset had 50,000 customers, 300,000 inquiries, 40,000 vehicles, 60,000 bookings, 80,000 jobs and 501,825 financial postings. It lets us demonstrate how query plans and locks behave under realistic row counts. Its money values represent classroom fixtures.

```text
Inquiry → Consultant assignment → Test drive → Booking
                                                 ↓
Service job ← Customer vehicle ← Delivery ← Invoice and payment
```

The repository includes twelve course components. We keep the conceptual, relational and physical layers visible so that a reviewer can trace a choice from the ERD to SQL and the browser.

## Conceptual model and identity

We separated Customer and Inquiry because a person can visit a branch repeatedly or contact several channels. Inquiry is the unit of follow-up. Its status history shows when progress actually happened. ConsultantAssignment gives the consultant relationship its own start and end times. This supports reassignment without rewriting the earlier assignment.

We use Make, VehicleModel and Variant for the catalogue. Vehicle is one physical unit. Its chassis is unique, and the surrogate vehicle ID keeps references short. The same variant can have many physical vehicles at several branches. Booking references the actual vehicle so that two requests for the same model can succeed if they reserve different chassis.

Delivery has one booking and can create a CustomerVehicle for workshop use. We separate the customer vehicle record from the showroom stock representation. It identifies the vehicle in the service context and supports a workshop history. The Branch table gives stock, bookings, ledger entries and budgets a common reporting dimension.

Internal numeric keys support joins. Business keys such as branch code, booking reference, chassis number and invoice number remain unique where the business uses them to identify a record. We retain those keys for support and reconciliation.

## Weak entities, specialization and mapping

We map weak entities with the parent key and a local discriminator. A ServiceBay uses workshop ID and bay number. An InvoiceLine uses invoice ID and line number. A ProcurementOrderLine uses its order and line number. “Bay 2” or “line 1” has meaning within its parent record. These composite keys also prevent two rows with the same local number.

SalesConsultant extends Employee through a shared employee key. It stores details such as availability separately from general employee data. UsedVehicleDetail extends Vehicle so a new vehicle needs no used-car detail row. Part and Accessory specialize InventoryItem and retain a common stock and movement interface. We use separate subtype relationships because their attributes and operational rules differ.

We map the Role to Permission relationship through RolePermission and represent branch item balances through BranchStock. The latter uses one row per branch and item. StockMovement records the history of deltas. This allows a point lookup for an operation and a separate trail for reconstruction.

We map multivalued customer phones to child rows. A single field containing several numbers would complicate validation, masking and selective updates. The relational diagram and mapping notes document the remaining one-to-many and optional one-to-one cases.

## Normalization and business rules

We separate repeating values into rows for first normal form. We keep line-level attributes in line relations and header-level attributes in their parent for second normal form. We keep make names, employee names and branch contact details on their own entities for third normal form. The normalization report gives the functional dependencies and worked decompositions.

Some repeated values are facts from an event. A booking stores the quoted and agreed price because the current catalogue price can change after booking. A financial posting keeps an amount and direction because those describe the recorded cash movement. Stock balances can be checked against stock movements. That choice adds a consistency obligation to the update path.

Foreign keys require valid owners. Unique keys prevent duplicate chassis, invoice references and duplicate posting links. Filtered uniqueness enforces only one non-cancelled active booking per vehicle where applicable. Check constraints handle row-local rules such as positive payment amounts and valid status values. Triggers check allowed transitions and selected cross-row rules.

Vehicle states distinguish Available, Reserved, Sold and Delivered. Pending and confirmed bookings have different cash and delivery consequences. A cancelled booking releases the vehicle when the cancellation rules permit it. Payment-trigger actions and the surrounding procedure run together, so a failure rolls back the state changes they made.

## Transactions and the booking race

We wrap related writes in short procedures. SET XACT_ABORT and TRY/CATCH give the operation a consistent error path. We roll back open transactions before writing a failure log so the diagnostic row can survive. Assignment changes keep assignment history and availability synchronized. The SAVEPOINT demonstration shows a partial rollback inside a wider transaction.

The booking procedure locks the target Vehicle key before it tests availability and makes the reservation. In the controlled pair, the first connection held the key X lock and the second waited for its U lock. The DMV recorded LCK_M_U and a 3,838 ms wait. After the first commit, the second attempt returned 50010.

| Run | Clients | Committed | Rejected with 50010 | Other errors |
| --- | ---: | ---: | ---: | ---: |
| 1 | 50 | 1 | 49 | 0 |
| 2 | 50 | 1 | 49 | 0 |

We used distinct SQL sessions. Each run left one active booking, one Reserved vehicle and zero payment and ledger records on the fixture. Observed attempts took 62 to 86 ms. The controlled lock wait and the two bursts answer different questions. The burst says what happened on one chassis in those runs. It gives no general throughput guarantee.

The isolation experiment also compared reads under the standard locking levels and SNAPSHOT. For the booking path, we use focused locking for the invariant. We keep transactions short to limit wait time and avoid holding locks across form interaction.

## Financial consistency and approvals

A payment belongs to an invoice. The procedure can create the invoice and its lines before it inserts the receipt. The payment trigger posts exactly one ledger row per payment ID. A unique filtered key guards that relationship. Receipt references support safe retry and distinguish a repeated request from a conflicting reuse.

We store positive amounts and use direction for ledger sign. Sale receipts are positive inflow. Expense and procurement postings are outflow. A refund reduces receipts. A reversal has the opposite direction. The invoiced value of delivered sales and net cash answer different questions, so the MIS displays both with their own labels.

Discount, refund, transfer and procurement requests reference the relevant business record. ApprovalAction preserves decisions and state changes. The decision path checks both account and employee, so a second account for the same employee cannot approve that employee's request. Execution checks the authorized workflow state.

Outstanding invoice balance uses invoice total less signed payments and excludes Void invoices. Budget comparisons use documented expense categories and complete months. The current seed has no outstanding invoice balance in the final extract. That is a finding in this snapshot, and the query still returns outstanding rows when supported by the transaction data.

## Access control and encrypted fields

Browser navigation reflects the signed-in role. SQL repeats authorization before sensitive operations and applies branch or ownership scope where required. Consulting accounts see their own sales results. Workshop managers see their assigned branch's open jobs. Reports depend on explicit company-report permissions and the allowed role list.

The web database uses two restricted Windows identities. The issuer authenticates users and can ask SQL to issue an operation capability. The runner can execute the fixed role entry points. The login keys and SQL grants are documented in the frontend setup. The runner resolves the role associated with the previously issued capability before dispatch.

```text
Browser → Issuer → Identity and capability SQL
             ↓
        TLS runner → Fixed role entry → SQL procedure
```

The login checks a salted bcrypt hash with cost 12. SQL Server encrypts selected fields using a certificate-protected AES-256 symmetric key. Views and output schemas avoid unnecessary sensitive fields. The browser sessions are held in memory. The loopback classroom configuration, Windows protection and SQL mapping are part of the observed boundary.

## Capability boundary and cancellation

We bound the capability to an actor, role, credential version, expiry and exact operation payload. SQL consumes it before it starts the protected operation. The issuer and runner have separate grants. Their protected copy holds reviewed executable and dependency bytes. The launcher uses the pinned Node executable and a locked-down module and executable search path.

Our web verification run checked the separate Windows accounts and the seven public grants. A valid request succeeded. Modified, expired, wrong-role and replayed requests were denied in that run. Two concurrent redemptions produced one success and one rejection. A committed transfer could be retried with the existing transfer reference without creating extra movements.

We observed a real runner cancellation while business SQL waited on a stock lock. No stock movement posted and a subsequent protected read succeeded. We also observed a client disconnect after a committed operation. That case kept the two transfer postings. We did not isolate or time a disconnect after consumption and before dispatch. The consumed token cannot be reused. When the client does not know the outcome, we look up the receipt, transfer reference or booking state first.

The final MIS uses the existing read entry and adds no public grants. The protected browser regression depends on an administrator-published runtime and the two separate process launches.

## Trigger automation and update delivery

The 19 operational triggers respond to persisted changes. We use inserted and deleted as row sets because one statement can touch several records. The important categories are vehicle and consultant history, parts stock movement and alerts, payment postings and finance audit, status validation and outbox records.

Stock changes follow the movement path so a transfer updates both sides in one transaction. Quantity checks prevent issues below available stock. Audit and history rows can identify changes that apply to several records. The session context carries the application actor. A caller-supplied form field does not determine the audit identity.

EventOutbox records committed domain events alongside their business data. The application refreshes the relevant operational pages every eight seconds while visible. This is the near-real-time behavior we demonstrated. A delivery service could read the outbox and notify subscribed browsers later. Such a service would need durable checkpoints, retry and deduplication.

Triggers make invariants apply to every supported entry point, including set-based operations. They can also increase write cost and make a transaction harder to debug. We keep their responsibilities bounded and use SQL regression scripts to show before and after effects.

## Views and latency evidence

We created five ordinary views for consultant stock, finance ledger, sales by branch and model, branch stock and the workshop board. Views centralize common joins, field projection and scope. The consultant view omits purchase costs. The workshop board includes an application actor and branch check.

| Query | View median | Equivalent base query median |
| --- | ---: | ---: |
| Available vehicles | 13.587 ms | 14.047 ms |
| Monthly cash ledger | 78.956 ms | 77.795 ms |
| Delivered sales | 176.063 ms | 177.496 ms |
| Open workshop jobs | 37.189 ms | 40.405 ms |

We alternated 11 warm executions per form. Each pair returned the same rows and the same actual execution plan hash. The six-row branch stock query fell below observed timer resolution at the median. These observations support using views for reuse, semantics and access boundaries. The optimizer expanded the ordinary view into the defining query.

The final MIS reuses the branch stock view. Reports that need event dates, enquiry cohorts, decision times or invoice-level detail use explicit joins to the corresponding facts. The sales screen presents delivery-month results for the filtered booking cohort. The leads screen shows the outcome of the filtered inquiry cohort.

## Indexing evidence and write overhead

We retained a Vehicle index on current branch, status and variant and a FinancialTransaction index on posting timestamp. The Vehicle index matches a frequent branch availability predicate. The timestamp index supports selective ledger date ranges. An item type candidate did not improve the tested branch stock plan, so we rolled it back.

| Read case | Median before / after | Logical reads before / after |
| --- | --- | --- |
| Branch vehicle stock | 9 / 3 ms | 1,696 / 974 |
| Branch make and model | 10 / 1 ms | 1,414 / 692 |
| Status only | 9 / 7 ms | 728 / 280 |
| Ledger date range | 53 / 3 ms | 10,107 / 13 |

The ledger plan changed from a clustered scan to a range seek. The status-only workload still read 40,000 index entries because branch is the lead key. Its lower reads came from the narrower access path. The matching branch stock query read 161 vehicle rows with the new index.

At the write workload median, logged bytes rose from 121,144 to 142,620 for vehicle inserts, from 103,860 to 143,700 for vehicle updates and from 137,296 to 156,496 for ledger inserts. Timing varied, and six baseline ledger insert samples were below the timer's resolution. We use the logged bytes and the observed plans to explain the trade-off.

## Management reporting and next steps

We separate date cohorts from current state. Sales reports count non-cancelled bookings and actual completed deliveries. The inventory report excludes delivered vehicles from current committed stock and uses receipt dates for ageing. Parts and bay capacity are present-day snapshots. Lead response prefers first contact and can fall back to a Contacted history event. Approval priority uses a positive policy threshold because the schema has no explicit priority field.

Finance groups the signed ledger by branch, month and category, and reconciles payments at invoice grain. Invoice value and cash totals can differ because of payment timing, refunds and non-vehicle transactions. Report KPIs use the total row for the filtered dataset. Drill-down displays bounded pages and does not expose CNICs, phones or payment instruments.

The application benefits from keeping the current workflow small. Procurement receiving, budget editing, historical inventory snapshots and event delivery remain candidates for later work. For larger workloads we would measure demand first. Persisted daily aggregates or replicated analytical data could protect the booking workload from large historic scans. We would define freshness guarantees and reconcile materialized totals to the source.

Reviewers can use the exported clone evidence and the existing browser captures independently of the local runtime. The live walkthrough requires the protected Windows and SQL identities and an approved publication of the final assets.

![Administrator console](../09_Frontend/screenshots/final-dashboard-desktop.png)

## Team and work division

We split the deliverables evenly and reviewed each other's parts so that both of us can explain the whole system.

| Usman Ibrahim (24i-2038) | Alishba Inam (24i-2036) |
| --- | --- |
| Conceptual model and project structure | Relational mapping, schema diagram and normalization |
| ERD in Chen and crow's foot notation | DDL, database roles, sample and bulk data |
| Stored triggers, auditing and event outbox | Report queries, transactions and concurrency tests |
| Role-based web application and its verification | Role views and the view latency study |
| MIS dashboards, design rationale and final integration | Indexing and query performance analysis |

## Decision support and release architecture

The original requirements cover low-stock alerts, audit trails and management reporting. MIS describes recorded activity. The two additional DSS procedures interpret that data through fixed SQL rules. Replenishment proposes actions after considering reservations and incoming orders. Reconciliation flags differences between related business records. Both reuse guarded report reads and leave the persistent schema and transaction procedures unchanged. [Architecture and workflows](../docs/Architecture_and_Workflows.md) · [DSS design and results](../11_MIS_Reports/Decision_Support.md)
