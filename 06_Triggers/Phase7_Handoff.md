# Phase 7 handoff

We started from Alishba Inam's Push 5 on `main` at `0607aae`. This work is for Usman Ibrahim's Push 6. We kept the original Phase 6 submission and its concurrency evidence in `05_Transactions`.

## Deployment and ownership

We run `db\deploy_procedures.cmd` after the schema, permissions and any Phase 4 data load. In SSMS we open `06_Triggers/triggers.sql` on a fresh connection with SQLCMD mode off. We rebuild the submission bundle with `python -B tools/database/build_phase7.py`. The bundle compiles each SQL definition in its own batch inside one transaction. This lets SQL Server roll back the whole migration if a definition fails to compile. Nested AFTER triggers must be enabled for the booking, delivery, stock, service bay and payment chains.

We use `db/21_triggers.sql` as the trigger source and `db/20_procedures.sql` as the procedure source. The 18 public procedures and their role grants stay in place. Procedures still own settlement, dispatch, receipt, payment and invoice rows, part issues and explicit nonpayment ledger postings. A payment insert posts one ledger row. A stock movement applies its grouped quantity once. A service job part added by `usp_IssuePart` gets one Issue movement from that procedure. TransactionLog stays procedure-owned.

The approval procedure passes its decision comment through `SESSION_CONTEXT('scms_approval_comment')` for the status statement and clears the key after the statement or on error. The CHECK on ApprovalAction requires the rejection comment when the action is inserted. The actor comes from `app_user_id`. We allow the app user to be NULL when a maintenance session automatically closes a stock alert. The migration changes that one CHECK and preserves the existing tables and keys.

The four operational events are `StockChanged`, `VehicleStatusChanged`, `BayStatusChanged` and `ApprovalChanged`. Outbox rows include the branch and safe IDs or state. BranchStock uses the item ID with the branch ID. ServiceBay uses `workshop_id * 100 + bay_no` as its numeric aggregate ID and includes both IDs in the payload. SQL Server records the outbox row in the business transaction. Publishing is a later milestone.

The audit scope in this phase covers Payment, Invoice, FinancialTransaction and approval decisions. The three finance tables use allow-listed JSON fields. Payment references, payment ciphertext and hashes, and free-form ledger descriptions stay outside the audit payload. A payment update that changes only a protected reference can still produce an audit row. Ledger updates and deletes are rejected, so only committed ledger inserts have audit rows. Broader business-table auditing and login auditing remain outside this migration.

We load historical seed scripts before the Phase 7 migration. They include snapshot statuses, stock balances, history and ledger rows. The loader command rejects use after Phase 7. Use the existing read-only validation on a database with data already loaded.

## Course sources

We read the named files in `Data Base Lab.zip`, the lecture PDFs in `Data Base/Slides`, and the local copy of *Fundamentals of Database Systems*, 7th edition, by Ramez Elmasri and Shamkant B. Navathe. The original Lab 10 task sheet correctly states that SQL Server fires once per statement. We followed that sheet and its submitted T-SQL examples. Page 2 of `Triggers_SQLServer.pdf` gives a contradictory row-level description.

| Local source | SQL concept | SCMS feature | Viva explanation |
| --- | --- | --- | --- |
| Lab 7 and 8 submitted SQL. Lecture `chp_05.pdf`, integrity and referential integrity. Lecture `chp_06_07.pdf`, SQL schema, constraints and joined relations. Textbook §§6.2, 6.3 and 7.1. | PK, FK, CHECK, INNER JOIN, outer join, grouping | Match before and after rows by primary key. Validate stock quantities and group movements by branch and item. | An inner join finds both versions of an updated row. An outer join can also find an insert or a delete. |
| Lab 9 Section B tasks for course listing, enrollment output and fee adjustment, plus the submitted T-SQL. Textbook §10.4. | Stored procedures, input and output parameters, stored logic | Keep workflow authorization and the 18 procedure entry points. | A procedure takes inputs for a workflow. A trigger reacts automatically to a table statement. |
| `Lab_10_B.pdf` tasks 1 to 6 and `i242038_B_Lab10.sql`. Textbook §§7.2 and 26.1. | AFTER triggers, `inserted`, `deleted`, `EXISTS`, `SUM`, `INSERT ... SELECT` | Stock deltas, status history and audit rows | The pharmacy exercise totals several prescription rows. We total several stock movements for the same balance. |
| Lab 11 manual and Section B doctor and appointment tasks. Lecture `chp_20-Transaction-Processing-Concepts.pdf`, concurrency anomalies, ACID and SQL transaction support. Textbook §§20.2, 20.3 and 21.1. | COMMIT, ROLLBACK, SAVEPOINT, isolation and locking | Roll back payment, ledger and audit together. Hold stock and budget rows through their checks and writes. | The child rows are in the same transaction. Two writers need to agree on the same balance before either spends it. |
| Lab 9 procedure notes on limiting access. Textbook §30.2. | Database privileges, GRANT and REVOKE | Existing role grants allow selected procedure calls and deny table writes. | The finance account calls the payment procedure. Direct Payment updates are denied. |

We use SQL Server-specific details where the project needs them. These include JSON audit snapshots, session context for the actor, an outbox for committed notifications, lock hints on checked balances and one transaction for the definition changes. We found the requested ZIP, lecture materials and textbook. We did not find a separate local lecture deck devoted to database privileges. We used textbook §30.2 and the Lab 9 notes for that topic.

## Viva and demo

| Trigger and tables | What we show | Negative case and viva answer |
| --- | --- | --- |
| `trg_Booking_ReserveVehicle` on Booking with Vehicle, Inquiry and ApprovalRequest | INSERT reserves an available Civic. UPDATE to Cancelled reopens its booked inquiry and releases the car if no active booking or transfer still needs it. A join and `EXISTS` check confirm above-limit discounts. | Try to book the same Civic again. **Why also use a unique index?** It is the final database check against two active bookings for one vehicle. |
| `trg_Vehicle_StatusGuard` on Vehicle with StatusTransition, VehicleStatusHistory and EventOutbox | INSERT records Available. UPDATE records a real move such as Reserved to Sold and emits one event. | Try Available to Delivered. **What does the lookup contain?** One row for each allowed before and after pair. |
| `trg_Vehicle_LowStockAlert` on Vehicle with Branch, Variant and SystemAlert | INSERT, UPDATE or DELETE recalculates affected available counts for popular showroom variants. Reserving two cars can raise one alert. Restock can close it. | Repeat the same status update. **Why group by branch and variant?** The rule is about one branch's count for one model variant. |
| `trg_Inquiry_StatusHistory` on Inquiry with InquiryStatusHistory and SalesConsultant | INSERT records New. UPDATE from New to Contacted records history and sets first contact. A TestDrive or Negotiation can make an assigned consultant Busy. | Set Contacted twice. **How is a no-op detected?** The two statuses are equal after joining on inquiry ID. |
| `trg_ConsultantAssignment_ConsultantStatus` on ConsultantAssignment with SalesConsultant | INSERT, UPDATE or DELETE that changes an open assignment recalculates workload. Delivering the last lead can move the consultant to Completed. | Edit a detail without changing the open assignment. **Why count all open leads?** Ending one assignment may leave other work. |
| `trg_SalesConsultant_StatusHistory` on SalesConsultant with ConsultantStatusHistory | INSERT records Available. UPDATE records a real move such as Assigned to Busy. The trigger joins old and new rows by employee ID. | Try Available straight to Completed. **Why can one assignment produce two transitions?** A consultant is Assigned before becoming Busy when capacity is reached. |
| `trg_Delivery_Propagate` on Delivery with Booking, Vehicle, Inquiry and ConsultantAssignment | INSERT completes the handover for a settled sale and ends its active assignment. | Attempt a second handover or deliver an unpaid booking. **Can half the propagation commit?** A failure rolls back the delivery and its updates. |
| `trg_VehicleTransfer_StatusGuard` on VehicleTransfer with StatusTransition | INSERT starts Requested. UPDATE can move Approved to Dispatched. | Try Requested to Dispatched. **Where is transport cost posted?** The dispatch procedure keeps that write. |
| `trg_ProcurementOrder_StatusGuard` on ProcurementOrder with StatusTransition | INSERT starts Draft. UPDATE follows the configured procurement path. | Try Draft to Received. **Why use the lookup?** The next allowed state is stored as data. |
| `trg_TestDrive_StatusGuard` on TestDrive with StatusTransition | INSERT starts Scheduled. UPDATE can record InProgress or an allowed cancellation. | Try Scheduled straight to Completed. **What checks a batch?** `EXISTS` rejects it if any row makes an invalid move. |
| `trg_ServiceJob_BayStatus` on ServiceJob with ServiceBay | INSERT or UPDATE into an active bay occupies it. UPDATE or DELETE that removes the active job releases the bay. | Start a repair in an out-of-service bay. **Why keep the active-bay unique index?** It prevents two jobs occupying the same bay. |
| `trg_ServiceBay_Outbox` on ServiceBay with Workshop and EventOutbox | INSERT, status UPDATE, and DELETE emit branch-scoped bay events for the workshop board. | Repeat the same status. **How is the branch found?** The bay's workshop provides it. |
| `trg_ApprovalRequest_History` on ApprovalRequest with ApprovalAction, AppUser, AuditLog and EventOutbox | INSERT records Submitted. UPDATE records a decision, execution or cancellation. A rejection retains the actor and comment. | Decide your own request through another account for the same employee. **Why use session context?** It supplies the actor and lets the trigger read the comment during the same statement. |
| `trg_StockMovement_Apply` on StockMovement with BranchStock | INSERT sums signed quantities by branch and part. A return increases on-hand. Reserve changes reserved quantity. | Issue more than is available or delete a posted movement. **Where do fixes go?** In a new adjustment movement. |
| `trg_BranchStock_AlertAndOutbox` on BranchStock with InventoryItem, SystemAlert and EventOutbox | INSERT, UPDATE or DELETE reports a changed balance and maintains one open alert per branch and item. | Write a negative balance. **Why does it fail before the trigger?** The existing CHECK enforces nonnegative available stock first. |
| `trg_Payment_PostLedger` on Payment with Invoice, FinancialTransaction and AuditLog | INSERT posts a sale or refund once and audits the payment. Supported UPDATE or DELETE operations are audited with available snapshots. | Change the amount of a posted payment. **Why is a reference absent from JSON?** The audit projects only approved columns. |
| `trg_Invoice_Audit` on Invoice with AuditLog | INSERT, UPDATE and DELETE record the matching before and after JSON. A Paid invoice shows the status change. | Run an unchanged update. **Which side is NULL on DELETE?** The new snapshot. |
| `trg_FinancialTransaction_Audit` on FinancialTransaction with AuditLog | INSERT audits a ledger posting. UPDATE and DELETE are rejected. | Delete an expense. **How do we correct a ledger error?** Post an opposite entry linked to the original. |
| `trg_FinancialTransaction_BudgetGuard` on FinancialTransaction with BranchBudget and SystemAlert | INSERT checks net expenses for the Pakistan-time month. A batch crossing 90 percent raises a warning. | Insert two individually small expenses that together exceed the limit. **What gets locked?** The branch, category and month budget row. |

For a live demo, run the booking, payment and delivery part of the procedure suite. Then show the grouped stock adjustment and rollback case from the trigger suite. Use a rejected discount to show the approval actor and comment, then compare the public outbox payload.

### Three short demonstrations

| Trigger, purpose and tables | Normal operation and expected output | Invalid case and expected output | Viva questions |
| --- | --- | --- | --- |
| `trg_Booking_ReserveVehicle` reserves a car in Vehicle for a Booking. It joins `inserted` to Vehicle and checks discounts against ApprovalRequest with `EXISTS`. | Book the available Civic in T1. The vehicle becomes Reserved, the booking starts Pending, and the inquiry becomes Booked. | Book the same Civic again. The procedure raises 50010, and the first booking stays active. | **Why keep the unique index?** It stops two active bookings for one vehicle. **Who posts the sale?** The payment workflow settles the booking. |
| `trg_Payment_PostLedger` joins Payment to Invoice and inserts a FinancialTransaction and an AuditLog row using `INSERT ... SELECT` and `CASE`. | Post the PKR 300,000 advance in T3. The invoice becomes PartPaid, and the ledger gets one BookingAdvance entry for PKR 300,000. | Use the fixture where full payment cannot settle a car in transit. The procedure raises 50015. The failed invoice, receipt and ledger counts are all zero. | **Why is there one ledger row?** The trigger posts it and a unique index enforces one posting per payment. **Why does a failed settlement remove the audit row?** The payment, posting and audit share the transaction. |
| `trg_StockMovement_Apply` applies StockMovement rows to BranchStock. `GROUP BY` totals the change per branch and part. | Issue two parts from ten and retry the same request. The balance is eight and there is one Issue movement. | Run the two-row shortage case. The trigger raises 50030 and rolls back both movements. | **Why group by branch and item?** A statement can contain more than one movement for a balance. **What stops two sessions spending the same stock?** The trigger holds a lock on the balance through the check and update. |

The original `Deliverables and Rubric.docx` item 6 asks for use cases and before/after output. It specifies the SQL file and PDF without prescribing screenshots, the SQL client, or report sections. The original `DB Project.docx` permits AI tools and treats plagiarism separately. Submission is due on 28 November 2026 through Google Classroom.

The [report appendix](Triggers_Report.pdf) maps all seven required behaviors to actual [SQL Server output](SQL_Server_Evidence.txt). Evidence 5 to 7 adds vehicle settlement and transfer, consultant completion, ledger auditing, and parts issue and transfer. Evidence 8 and 9 separately reject Reserved and Sold vehicles when there is no active booking. Both return 50010 and make the test transaction uncommittable. No attempted booking survives rollback. The original PDF's unchanged-update example used two legacy alerts. Evidence 2 used one legacy alert and two existing stock events. Each fixture preserved its own counts.

## Verification and next milestone

```powershell
. .\tools\env\Enter-SCMS.ps1
$env:SQL_SERVER = 'lpc:localhost\SCMS2022'
.\db\deploy_procedures.cmd
sqlcmd -S $env:SQL_SERVER -E -C -I -b -d ScmsDB -i db/tests/06_triggers_test.sql
sqlcmd -S $env:SQL_SERVER -E -C -I -b -d ScmsDB -i db/tests/05_procedures_test.sql
sqlcmd -S $env:SQL_SERVER -E -C -I -b -d ScmsDB -i db/tests/02_data_validation.sql
sqlcmd -S $env:SQL_SERVER -E -C -I -b -d ScmsDB -i db/tests/04_roles_test.sql
sqlcmd -S $env:SQL_SERVER -E -C -I -b -d ScmsDB -i db/12_queries.sql
```

The trigger suite uses rollback-only fixtures. The procedure suite commits during the workflows so it can test real rollback outcomes, then removes its fixture rows. Its cleanup uses a transaction with schema locks for the two append-only guards. TransactionLog retains test outcomes and allocated sequence values can leave gaps. We run these suites serially. The original two-session and 50-client tests are Phase 6 evidence.

On 21 November 2026, SQL Server 2022 Developer 16.0.1000.6 passed both deployments, all six printed trigger checks, all 18 procedure entry points, all 29 data checks, five role checks and all 35 report batches. We confirmed 19 enabled triggers, zero queued workers and zero remaining fixture branches. A deliberately invalid deployment batch left the deployed trigger catalog unchanged. The Phase 4 loader guard returned the expected refusal. We did not rerun the concurrency benchmarks or capture new SSMS screenshots.

The final review added a database-name guard and set the deploy connection to explicit transaction mode. We corrected the effect of an unchanged stock update on an open alert from older data. We confirmed ScmsDB was online and the existing backup passed `RESTORE VERIFYONLY WITH CHECKSUM`. Two deployments of the amended bundle passed. A deliberate compile error left the procedure and trigger catalog timestamps unchanged. Starting the migration body in tempdb returned 50025. The amended trigger suite, all 18 procedure entry points and all 29 integrity checks passed. The 29 checks reported zero violations. In an isolated paired parts transfer, the source moved from eight to five units and the destination from two to five. Both movements and their events rolled back. We confirmed nine demo accounts, 19 enabled triggers and no leftover fixture branches. We reused the earlier five role checks and 35 reports.

The original concurrency tests cover booking competition and isolation. In the Phase 7 stock smoke test, two SQL Server sessions tried separate four-unit decreases against a disposable balance of five. Session B waited on A with an update-lock wait. A committed and B returned 50030. One unit and one movement remained. We removed the fixture and verified that the stock trigger was enabled. The payment evidence is serial.

The Phase 7 files for review are:

- `db/20_procedures.sql`, `db/21_triggers.sql`, `db/deploy_procedures.cmd`, `db/load_data.cmd`, `db/errors.md`
- `db/tests/05_procedures_test.sql`, `db/tests/06_triggers_test.sql`, `tools/database/build_phase7.py`
- `06_Triggers/triggers.sql`, `06_Triggers/Triggers_Report.pdf`, `06_Triggers/SQL_Server_Evidence.txt`, `06_Triggers/Phase7_Handoff.md`
- `README.md`, `docs/HANDOFF.md`, `docs/database_setup.md`, `docs/design/conceptual_model.md`

Push 6 remains uncommitted pending Usman's explicit review approval and confirmation that the configured author and committer, Usman Ibrahim <uarmy285@gmail.com>, is his verified identity. Phase 8 is the views and performance comparison milestone. It will deliver `07_Views/views.sql` and `07_Views/View_Latency_Report.pdf`, with role-specific and reporting views and measured latency against base-table queries.
