# SCMS Transaction Report

Usman Ibrahim (24i-2038) and Alishba Inam (24i-2036)  
FAST NUCES Islamabad, Database Systems, Phase 6

## 1. Database and deployment

We tested against SQL Server 2022 Developer 16.0.1000.6 on `localhost\SCMS2022`, database `ScmsDB`, with Windows integrated authentication. We used shared memory for the local Node connections. `ALLOW_SNAPSHOT_ISOLATION` was ON and `READ_COMMITTED_SNAPSHOT` was OFF. The enabled filtered index `UX_Booking_ActiveVehicle` admits at most one Pending or Confirmed booking per vehicle. SQL Server Agent was installed and stopped. We verified the encryption round trip, checked all nine documented passwords against the stored bcrypt hashes, and used the existing application roles for permission checks.

The versioned deployment ran twice with exit code zero. Both reads of the invoice sequence returned the same value. The procedure deployment runs independently of the schema runner and data loader. Evidence is in [deployment_output.txt](deployment_output.txt).

| Workflow | Entry points |
|---|---|
| Authorization | usp_AuthorizeOrThrow |
| Inquiries and leads | usp_CreateInquiry, usp_AssignConsultant, usp_RefreshLeadPriority |
| Booking and sale | usp_BookVehicle, usp_RecordPayment, usp_DeliverVehicle, usp_CancelBooking |
| Approvals | usp_RequestDiscount, usp_DecideApproval, usp_ExecuteApproval |
| Vehicle transfers | usp_RequestTransfer, usp_DispatchTransfer, usp_ReceiveTransfer |
| Workshop | usp_OpenServiceJob, usp_IssuePart, usp_EscalateOverdueJobs |
| Finance | usp_RecordExpense |

We grant the 18 entry points to the eligible SQL roles. Eight private procedures share writes and checks across those entry points. The private procedures have no application EXECUTE grants.

| Internal procedures | Job inside the transaction |
|---|---|
| usp_WriteTransactionOutcome | Records a sanitized outcome. |
| usp_CheckExpenseBudget | Locks the budget row and calculates Pakistan calendar month spending. |
| usp_CreateApprovalRequest, usp_ApplyApproval, usp_LockApprovalTarget | Create and apply approvals while preserving action history and a common lock order. |
| usp_EncryptLeaseReference | Opens the existing symmetric key under its owner for this operation. |
| usp_SettleBooking, usp_ReleaseCancelledBooking | Apply shared sale settlement and cancellation changes. |

## 2. ACID and transaction design

**Atomicity.** The payment, invoice and ledger changes share a transaction. The deliberate T3 failure removed all of them, and the failure log survived. A successful outcome is inserted with the business changes, so it commits with them.

**Consistency.** We check transition prerequisites, permissions, outstanding balances and available stock in the procedure. Constraints still protect row rules and keys. T5 showed the filtered index rejecting a direct duplicate.

**Isolation.** We use read committed for normal procedure calls. We take update locks before choosing resources that another session could change. Booking takes `UPDLOCK, HOLDLOCK` on the vehicle key and holds the lock until the transaction ends. T5 shows the second update lock waiting for the first transaction.

**Durability.** T1 showed a committed booking and reservation. T5's verification ran after commit on an independent connection as well as in the original session. A failure outcome is written after rollback in a fresh statement. We tested persistence between sessions. We did not restart the database service.

A schedule interleaves reads and writes from separate transactions. Conflicting operations touch the same item and at least one is a write. A conflict-serializable schedule has the same ordering of conflicting operations as some serial schedule. In the T5 safe case, both requests use the same vehicle key. B waits and checks the state after A, which is equivalent to A then B. Two-phase locking acquires locks in a growing phase and releases them in a shrinking phase. On the contested key, the procedure holds the update or exclusive lock until the transaction ends. Normal read committed queries can release read locks earlier.

A consultant assignment uses `READPAST` with `UPDLOCK, ROWLOCK` on queue and candidate rows. Another assignment can skip a locked row and try the next candidate. Row locks reduce interference, while the open-assignment index and workload check preserve the bounds. The queue ranks Hot before Warm before Cold. Choice within the branch prefers specialization, then low workload, then the oldest previous assignment. Completed consultants stay in that state until release or reassignment.

## 3. T1 Booking and reservation

We used `transactions.sql`, section T1. The before query read `Vehicle.status` for an eligible synthetic car and returned Available. We called `usp_BookVehicle`. The after query joined Vehicle, Booking and Inquiry. It returned Reserved, Pending and Booked. A second procedure call returned **50010**. The active booking count stayed at one.

The outcome query returned a Committed row and a separate RolledBack row with 50010 and the actor. The test fixture cleanup removed the reservation. This demonstrates atomicity and consistency across tables. See [05_procedures_output.txt](../db/tests/05_procedures_output.txt), T1.

## 4. T2 Consultant assignment and SAVEPOINT

The before query in T2 read the fixture consultant in Completed with capacity four. `usp_AssignConsultant` assigned the Hot lead. The after join returned Assigned with one open lead. The destination branch had no eligible consultant. The call left the lead unassigned and raised LeadUnassigned.

We started a second transaction and called the same procedure for another lead. We selected the newly written assignment, then attempted a history insert with an invalid test reason. The CHECK failed with **547**. With `XACT_ABORT ON`, `XACT_STATE()` returned **-1**. We rolled the outer transaction back and verified that the second assignment never committed and the consultant state was unchanged.

In a separate committable transaction, we inserted step 1, saved a point and inserted step 2. The before read showed both rows with `XACT_STATE() = 1`. We rolled back to the savepoint and committed. The after read showed only step 1. This distinguishes full rollback from partial rollback in a committable transaction. See [05_procedures_output.txt](../db/tests/05_procedures_output.txt), T2.

## 5. T3 Payment and invoice atomicity

The T3 before query found no invoice. A PKR 300,000 advance on a PKR 6,000,000 booking produced a PartPaid invoice and one Sale / BookingAdvance / In ledger entry for PKR 300,000. Reusing the same receipt returned the original payment. An overrun returned **50017**. The final cash payment settled the booking, and delivery then succeeded once. The second delivery returned **50015**.

For the rollback case, we dispatched a second reserved fixture to its selling branch. The booking still had PKR 5,460,000 due. The procedure inserted the invoice header, payment, ledger row and invoice lines before settlement checked the vehicle's state. Since the vehicle was InTransit, settlement returned **50015** and the CATCH rolled back. Afterward we read the unchanged balance, no fully-paid timestamp, and zero invoice headers, lines, attempted payments and related ledger rows. The durable log showed RolledBack, 50015 and the authenticated actor.

After receiving the vehicle, we tested the refund path. The cancellation request required approval and created no refund before a decision. Approval posted one positive Refund amount with direction Out and released the vehicle. The suite also tested a lease advance followed by a valid encrypted disbursement that cleared the balance. See [05_procedures_output.txt](../db/tests/05_procedures_output.txt), T3.

## 6. T4 Isolation levels

We started a reader and a writer on separate SQL Server connections. Each pair selected the initial counter or range count, applied a competing write, repeated the reader's query and selected the final committed value. Each reader reported its SQL Server isolation setting. The timed writer statement spans its lock wait when one occurred.

| Level | First read | Second read | Final committed value | Actual behavior |
|---|---:|---:|---:|---|
| READ UNCOMMITTED | 10 | 11 | 10 | Dirty read. The writer rolled its update back. |
| READ COMMITTED | 20 | 21 | 21 | Non-repeatable read. The writer committed between reads. |
| REPEATABLE READ | 30 | 30 | 31 | The shared key lock held the writer for 2,733 ms. |
| SERIALIZABLE | 1 row | 1 row | 2 rows | The indexed range had granted RangeS-S locks. The insert waited 2,754 ms. |
| SNAPSHOT | 50 | 50 | 51 | The writer committed while the reader was open. The stale reader update returned 3960. |

A dirty read observes a value that can roll back. A non-repeatable read changes an existing row's result across two reads. A phantom changes which rows satisfy a predicate. The primary-key range in the SERIALIZABLE test let SQL Server lock both existing keys and the gaps that could admit matching inserts. SNAPSHOT gave A earlier committed versions while permitting B's update. Its write conflict aborted A's attempted stale update. This result does not make SNAPSHOT equivalent to serializable locking for arbitrary multi-row invariants. We restored read committed and removed the scratch data. See [session_output.txt](sessions/session_output.txt) and the [window instructions](sessions/README.md).

## 7. T5 Concurrent double booking

In the unsafe scratch schedule, the two sessions both read 100. B wrote 120, then A wrote 110 from its stale read. A serial increment of 10 and 20 would yield 130. The missing 20 is a lost update. These writes affected only the disposable counter.

In the safe pair, we started with an Available fixture and ran `usp_BookVehicle` in both windows. A kept its transaction open after the procedure wrote the reservation. The DMV capture showed A with its granted Vehicle KEY X lock and B's Vehicle KEY U request waiting. `sys.dm_exec_requests` reported `LCK_M_U` and 3,838 ms of waiting at capture. After A committed, B returned **50010**. The database showed exactly one active booking and a Reserved vehicle.

We then bypassed the procedure for one direct INSERT in a separate test transaction. SQL Server returned **2601** and named `UX_Booking_ActiveVehicle`. The count stayed one. The fixture was removed after the test. See [session_output.txt](sessions/session_output.txt), T5.

## 8. Fifty-client benchmark

We opened 50 independent Windows-authenticated SQL Server sessions and checked that their SPIDs were distinct before launching the booking requests. We ran the benchmark twice with new vehicles and inquiries. Each run logged 50 starts, finishes, messages, result codes and durations.

| Run | Committed | Rejected with 50010 | Other errors | SQL verification |
|---|---:|---:|---:|---|
| 1 | 1 | 49 | 0 | Reserved, 1 active booking, 0 payments, 0 ledger posts |
| 2 | 1 | 49 | 0 | Reserved, 1 active booking, 0 payments, 0 ledger posts |

Each run checked the Booking, Vehicle, Invoice, Payment and ledger state from a control connection and removed its fixture afterward. The benchmark evidence is [concurrency_output.txt](concurrency_output.txt). The lock evidence comes from T5's controlled wait. Across the two benchmark runs, client attempts took 62 to 86 ms. We observed no timeouts, deadlocks or login errors.

## 9. Scope, regression and Phase 7

Tests accepted a matching SQL principal and application role. They rejected a missing grant, a SQL role mismatch and cross-branch inquiry creation and transfer dispatch with **50012**. A second account for the requester's employee returned **50019**. Unapproved or already executed requests returned **50018**. The suite also observed **50013** for an invalid expense category, **50020** for insufficient stock and **50021** for a budget overrun. An issue retry left one movement, a full workshop queued the next job and repeated escalation left one open critical alert. See [05_procedures_output.txt](../db/tests/05_procedures_output.txt).

We compared counts for all 50 tables before and after testing. The 49 tables outside TransactionLog matched. The final schema retained 472 columns, 117 trusted foreign keys and 202 trusted CHECK constraints. We ran all 29 Phase 4 integrity checks with zero violations. All 35 Phase 5 query batches ran successfully, and both Phase 5 SQL copies retained the same hash. See [phase4_regression_output.txt](phase4_regression_output.txt) and [regression_output.txt](regression_output.txt).

Phase 7 owns the future AuditLog and EventOutbox triggers, status and approval history triggers, stock automation and the payment ledger trigger. When a trigger takes over, its matching procedure write must be removed in the same migration. The [integration contract](Phase7_Integration_Contract.md) assigns each write and lists the handoffs. The Phase 6 policy clarification for BR12 prohibits both account and employee self-decisions.

## 10. Limits and SSMS evidence

We used a trusted backend identity boundary. SQL role credentials belong to the backend or scheduler, which sets the authenticated actor for each connection. Same-role direct SQL clients can set their own context. Read projections and field masking remain Phase 8 work. Agent scheduling remains off, and our test called the scheduled routines explicitly.

The approved schema has no separate expense table and no general expense-approval type. Expense records are ledger rows using the budget controls. Parts transfers use the model's separate stock-transfer workflow. Repeatable payment requests use the receipt number. Inquiry creation has no stable request key in the schema. Part issue uses the existing job and part pair, so another issue for the same pair with different quantities needs a separate approved workflow. Vehicle invoice sequence numbers may have gaps when transactions roll back. Fixture TransactionLog rows remain, with actor references detached for temporary accounts before deletion.

We captured the T1 to T3 results and the 50-client summary in SSMS 22. The T4 isolation and controlled T5 blocking and final state screenshots remain manual. Their live independent-session output and replay instructions are available. [SSMS evidence](SSMS_Evidence/README.md)
