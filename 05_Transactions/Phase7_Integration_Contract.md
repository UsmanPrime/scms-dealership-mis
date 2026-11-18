# Phase 7 integration contract

We deploy Phase 6 on the Phase 3 schema with no operational triggers. Each procedure owns its write and any dependent record in the same transaction. When we move a write to a trigger, we deploy the trigger and remove the corresponding procedure write together.

| Effect | Phase 6 writer | Phase 7 handoff |
|---|---|---|
| Vehicle status | Booking, settlement, cancellation, delivery and transfer procedures | Move reservation and cancellation release to Booking triggers and delivery propagation to the Delivery trigger. Keep sale settlement and dispatch/receive in the procedures. |
| Booking status | Booking, payment, cancellation, delivery and approval procedures | Move the Delivered update to Delivery propagation. Keep confirmation and cancellation in the procedures. |
| Vehicle status history | The procedure making the vehicle transition | Move the history write to the Vehicle trigger. |
| Inquiry status and history | Inquiry, booking, cancellation, delivery and workshop procedures | Move history writes to the Inquiry trigger. Move delivery state to Delivery propagation and cancellation state to the Booking release trigger. |
| Consultant status and history | Assignment and delivery procedures | Move workload transitions and history to the assignment and consultant triggers. Keep Completed until release or eligible reassignment. |
| Invoice and Payment | Settlement and approved refund procedures | Keep the business rows in procedures. Add financial auditing in triggers. |
| FinancialTransaction | Payment, refund, expense, approved transfer dispatch and warranty part issue procedures | Move Payment-linked postings to Payment_PostLedger only. Keep explicit nonpayment postings in the procedures. Add ledger audit and defensive budget validation. |
| BranchStock | IssuePart | Move the balance update to StockMovement_Apply. IssuePart still inserts one Issue movement. A ServiceJobPart trigger must not also deduct that movement. |
| StockMovement | IssuePart | Keep one movement per issue in the procedure. |
| ServiceBay | OpenServiceJob and EscalateOverdueJobs | Move occupation and release to the ServiceJob bay trigger. |
| ApprovalAction | Request, decision, execution and cancellation procedures | Move status action history to the approval history trigger only if the rejection comment and actor are preserved. Keep the employee-level self-decision guard. |
| AuditLog and EventOutbox | Reserved for Phase 7 | Use set-based triggers, with session actor and payloads that omit sensitive fields. |

Phase 6 stores a discount request's candidate discount on a new Pending booking. The candidate does not authorize confirmation. Execution checks the amount against the request before applying it. The Phase 7 discount guard must see the executed approval before enforcing the confirmation statement. Approval execution and booking confirmation still commit or roll back together.

BR12 is clarified for this submission by the Phase 6 specification. We reject decisions made by the requester or by another account tied to the same Employee. Transfer authorization and execution are separate events. Dispatch executes a transfer approval after the dispatch and transport posting succeed.

TransactionLog remains procedure-owned. A top-level failure rolls back the transaction before the log insert. The procedure rethrows the original error even if logging fails. AuditLog and EventOutbox automation starts in Phase 7.
