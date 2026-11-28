# Authorization scope policy

The atomic permission and role seeds are in [db/03_lookup_data.sql](../../db/03_lookup_data.sql). The authenticated actor drives the role and resource predicates in procedures and views.

The catalogue contains 102 atomic permissions. Administrator receives 102; SalesConsultant 32; WorkshopManager 25; InventoryManager 37; FinanceOfficer 38. Blank cells are denied. We take only the exact CRUD letters present for each role, then merge duplicate read definitions without adding rights. Thus InventoryManager receives catalogue.create/read/update, item.create/read/update and supplier.create/read/update, never their delete actions. FinanceOfficer receives supplier.read only. budget.manage becomes budget.create and budget.update for Administrator; it does not imply delete. No .manage wildcard or backward alias remains valid.

## Trusted identity and enforcement

The backend sets SESSION_CONTEXT('app_user_id') on the same connection before procedure calls. Each protected procedure resolves the active AppUser, Role and Employee from this context, rejects missing/inactive identities and validates the requested atomic grant. It derives employee_id and branch_id through joins, never from a claimed actor, branch or owner supplied by the client. User-supplied record identifiers are selectors, not authorization evidence. Scheduled jobs require a trusted execution path with explicit permissions; a missing context is not an Administrator bypass.

RolePermission proves an action grant only. Each procedure must also apply the resource predicate below to the target row before changing it, using transaction locks where the ownership/state could change concurrently. List/detail views and reporting procedures apply the same predicates. A generic procedure with broad EXECUTE permission must never become a way to bypass its checks. Backend role checks and hidden buttons are additional UX checks, not the only authorization layer. Execute through controlled procedures and role views; deny unrestricted base table access. CRUD letters classify actions and do not grant arbitrary SQL INSERT, SELECT, UPDATE or DELETE.

## Resource predicates

| Scope or resource | Exact enforcement policy |
|---|---|
| all | No additional row restriction for that granted action. Still enforce column restrictions, active role, business rules, approval policy and BR12. It is not an unrestricted SQL grant. |
| own inquiry or lead | Join ConsultantAssignment with ended_at IS NULL and consultant_id equal to the context Employee.employee_id. This is the currently assigned consultant, not every consultant who ever handled the inquiry. |
| own and unassigned at branch | Inquiry list permits currently assigned own leads OR inquiries at the context employee's branch with no open assignment. Unassigned visibility does not confer inquiry.assign; that action remains Administrator only. Mutation of unassigned leads needs its own authorized assignment path. |
| service, branch | Inquiry.inquiry_type must equal Service and preferred_branch_id must equal the context branch. Workshop inquiry.create accepts Service only. |
| own booking, test drive, delivery or sales report | Booking.consultant_id or TestDrive.consultant_id must equal the context employee. Delivery is reached through Booking. Sales report queries filter the underlying bookings before aggregation and drill-down. Approval requests for own bookings use the same booking predicate. |
| own Pending booking update | Booking consultant must match the context employee and status must equal Pending. Recheck both inside the write transaction. |
| own unpaid booking cancellation | Same consultant match and no net customer payment needing refund. If money was paid, use the separate refund-approval workflow; booking.cancel cannot bypass it. Finance cancellation still follows refund approval rules. |
| own trade-in | TradeInValuation.evaluator_employee_id must equal the context employee. A linked inquiry alone does not grant access to another evaluator's valuation. Its internal_market_value remains hidden unless separately granted. |
| own customer update | Consultant must have an open assignment for a linked customer inquiry; workshop employee must have an open ServiceJob for a linked CustomerVehicle in their workshop branch. No access merely because a customer_id was supplied. |
| own open leads, phone only | Consultant must have a current open assignment to an inquiry for that customer and the inquiry must not be Delivered or Lost. Decrypt phone values only. Full CNIC stays masked, and street address stays restricted. Closing the lead removes this full-phone exception. |
| own open jobs, phone only | Customer must own a CustomerVehicle with a ServiceJob in Queued, InProgress or WaitingParts at a workshop in the context employee's branch. Only phone decryption is allowed. Full CNIC remains masked. |
| branch | Match the context employee's branch through the target's actual branch FK. For workshop jobs and bays use Workshop.branch_id; budgets use BranchBudget.branch_id; trade-ins use the evaluator Employee.branch_id. Receiving a vehicle transfer checks to_branch_id; dispatch checks from_branch_id. Procurement receive checks ProcurementOrder.branch_id. |
| own approval | ApprovalRequest.requested_by_user_id equals the context AppUser.app_user_id. Accounts belonging to the same employee do not automatically share request ownership. |
| own and transfer, procurement approvals | Inventory approval.read permits own requests OR request_type IN ('Transfer','Procurement'). This is visibility only; approval.decide.* also checks its exact grant, policy approver role, request state and no self approval. |
| alert families | Consultants see/acknowledge LeadUnassigned in their branch; workshop managers see/acknowledge JobOverdue and JobEscalated in their branch; inventory managers see/acknowledge LowStock and LowVehicleStock; finance officers see/acknowledge BudgetWarning and BudgetExceeded. Do not accept an arbitrary family from the client. |
| financial audit only | Finance audit views restrict table_name to Payment, Invoice, InvoiceLine, FinancialTransaction, BranchBudget, ProcurementOrder and ProcurementOrderLine. Mask sensitive JSON before writing AuditLog. Finance has no generic audit access or TransactionLog access. |

For a scope whose matrix cell has no branch qualifier, we do not silently add a branch rule. Conversely, we never remove an explicit branch, own, service, Pending, unpaid, open-lead or open-job qualifier. The exact per-role cells are carried in the seed manifest's scope_policy list.

## Enforcement points in the existing plan

These are requirements for the later views and transaction phases, not implemented SQL objects in Phase 2b. Every read path must apply its predicate, including direct authorized view access. A backend WHERE clause alone is insufficient.

| Planned entry point | Required enforcement |
|---|---|
| vw_Sales_LeadQueue; usp_UpdateInquiryStatus | The view applies inquiry.read and its own-or-unassigned-at-branch predicate. The procedure separately checks inquiry.update and the target's current assignment, or Service and branch for WorkshopManager. Queue visibility cannot authorize mutation of an unassigned inquiry. |
| usp_BookVehicle; usp_CancelBooking; usp_DeliverVehicle | Check the respective booking.create, booking.cancel or delivery.create action. Scope the target booking by consultant for own grants. Cancellation checks unpaid state inside the transaction; delivery also checks payment and approval prerequisites. |
| usp_ScheduleTestDrive; usp_StartTestDrive; usp_CompleteTestDrive | Check testdrive.create or testdrive.update as appropriate and bind or check consultant_id for a consultant acting on their own drive. The read view uses testdrive.read with the same ownership rule. |
| usp_RequestDiscount; usp_RequestTransfer; usp_RequestRefund; usp_RequestProcurement | Check the matching approval.request action, the underlying target action where applicable, and own-booking scope when present. Never take the requester from client input. |
| usp_DecideApproval; usp_CancelApproval; usp_ExecuteApproval | Select the exact approval.decide suffix by request_type. Cancellation checks approval.cancel and own requester. Execution remains an internal authorized workflow step with policy, target and state guards. The generic helper is not a public bypass. |
| usp_DispatchTransfer; usp_ReceiveTransfer; usp_ReceiveProcurement | Check the exact dispatch/receive action and from/to/order branch predicate inside the write transaction. |
| vw_Workshop_BayBoard; usp_IssuePart; usp_ReturnPart; usp_UpdateServiceJobStatus; usp_CompleteServiceJob | The board applies servicejob.read and its branch predicate to job rows. Issue uses servicejob.issue_part. Return, status change and completion use servicejob.update. All four mutations check the job's actual workshop branch when their grant is branch scoped. Stock and job-state guards still apply. |
| vw_Consultant_Inventory and customer/payment role views | Project permitted columns only. Customer PII decryption additionally checks customer.pii.read with open-lead/open-job phone-only predicates. Payment lease decryption checks payment.lease_ref.read. These checks apply to detail, search, export and reports alike. |
| vw_Mis_SalesByBranchModel; vw_Mis_ConsultantPerformance; vw_Finance_BudgetUse; vw_Mis_ApprovalWorkflow | Apply the caller's matching report/read grant and scope before aggregation or drill-down. Sales own reports filter consultant rows; budget readers with branch scope filter the actual budget branch. Do not expose other employees' commission or salary fields through aggregates. |

## Column restrictions and composite operations

Every hidden or masked column in conceptual_model.md section 7 remains restricted, including fields not repeated in the examples below. In particular, stock.read does not expose StockMovement.unit_cost to consultants, procurement projections do not expose ProcurementOrderLine.unit_cost to consultants, and driving-licence ciphertext/plaintext is excluded from Inventory and Finance projections. Reports and JSON payloads must follow those same restrictions.

Masked role views exclude Vehicle.purchase_cost, InventoryItem.unit_cost, margins and TradeInValuation.internal_market_value for consultants. Workshop also lacks vehicle/item costs and margins. Separate vehicle.cost.read, item.cost.read and tradein.internal_value.read grants remain required for full cost fields. Column-level DENY and controlled projections enforce this in SQL Server, with ownership-chained approved views/procedures reviewed in Phase 3. Do not grant blanket base-table SELECT to make a view work.

customer.read shows masked CNIC and phones where the original role matrix says masked. customer.pii.read does not override its role-specific phone-only qualifier. Administrator and Finance may access full customer PII through audited decrypting procedures/views when their exact PII grant is present. Inventory has no customer grant, including no hidden phone exception. Payment lease reference requires payment.lease_ref.read; normal masked payment views do not expose it. No role reads password_hash through the ordinary application views. Only the authentication execution path reads the stored hash for bcrypt comparison.

invoice.read for workshop is limited to service invoices at its branch. Consultant invoice/payment views join to own Booking; Payment remains masked for the consultant. Finance financial/report access does not imply user or employee management. Inventory's column-visibility note about procurement/transport financial information does not itself grant ledger.read: the action matrix has no Inventory ledger grant, so generic ledger endpoints remain denied. Procurement/transfer views may expose only their authorized operational amounts.

A combined form must authorize the distinct actions it invokes. For example booking.create does not authorize payment.create, and opening a job does not authorize unrestricted invoice entry. Trusted internal propagation or triggers perform required dependent work under the documented workflow without giving the caller generic grants on the dependent tables. Direct explicit financial actions remain Finance/Admin operations. Domain actions keep their names and single CRUD classification: cancel/void/dispatch/receive/decide/escalate are U; stock movements, reversals and approval requests are C; reporting is R.

BR12 requires different AppUser and Employee identities for the requester and decision maker. OQ2 still permits multiple accounts for one employee.
