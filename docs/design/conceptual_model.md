# Conceptual Model and Data Dictionary

Smart Car Showroom MIS. Group: Usman Ibrahim (24i-2038), Alishba Inam (24i-2036).

This file is the single source of truth for the ERD (phase 2a), the mapping and normalization (phase 2b) and the DDL (phase 3). If a later phase changes the schema, we change this file in the same session.

Conventions used in every section:

- Money is PKR in `DECIMAL(14,2)`. Timestamps are `DATETIME2(3)` in UTC with default `SYSUTCDATETIME()`. The frontend shows them in Pakistan time (UTC+5).
- Status columns are `VARCHAR` with a CHECK IN list. The allowed moves between statuses are in Section 5 and in the `StatusTransition` lookup.
- "FK" in the Kind column marks a column that comes from a relationship in Section 4. In the Chen ERD it is drawn as the relationship, not as an attribute. We list it here so the DDL has one place to read from.
- Sensitivity values: none, encrypted (AES_256 ciphertext in `VARBINARY(256)` through symmetric key SymKeyScms), hashed (SHA2_256 as `CHAR(64)` hex, or bcrypt for passwords), masked (stored in clear, shown masked or hidden in views and blocked by column DENY for some roles).
- Error numbers for THROW are assigned in phase 3 and listed in db/errors.md. Here we write 50xxx.
- `UNIQUE where not NULL` means Phase 3 must create a SQL Server filtered unique index with `WHERE column IS NOT NULL`. An ordinary UNIQUE constraint on a nullable column permits only one NULL, so it does not implement our rule. This applies to every nullable unique attribute in this dictionary, including the 1:1 foreign keys.

## Web operation credentials

`WebCapability` is internal SQL state for the web bridge. We store `token_hash` and `payload_hash` as SHA2-256 binary digests, `app_user_id` as the authenticated actor, `role_name` and `credential_version` as the identity at issuance, and `expires_at` in UTC. The token digest is the primary key. SQL validates the actor against AppUser, Employee, Role and Branch when issuing and consuming the credential. SQL removes the capability before the business transaction starts. The issuer and runner receive procedure permissions only. This table does not change the dealership relationships or the definitions of the existing business entities.

## 1. Changes from plan

We started from the original 47 candidate entities and supporting objects. These are the changes, each with its reason.

| # | Change | Reason |
|---|---|---|
| C1 | Added `ApprovalPolicy` | Approval thresholds and approver roles live in data, so we can change them without editing procedures. |
| C2 | Added `ConsultantStatusHistory` | Requirement 2 asks for historical tracking, and the Completed state of a consultant is only visible in history. |
| C3 | Merged `StockAlert` into `SystemAlert` | Low stock, budget, overdue job and unassigned lead alerts share the same shape, so one alert inbox serves every dashboard. |
| C4 | Generalised `VehicleStatusTransition` into `StatusTransition` | One lookup of allowed moves drives the status guard for every status machine, not only Vehicle. |
| C5 | Customer phone is a multivalued attribute | Customers give more than one number. It maps to a `CustomerPhone` table in phase 2b and gives us a textbook multivalued example. |
| C6 | `RolePermission` drawn as the M:N relationship GRANTS | It has no attributes of its own apart from the grant date, so it is a relationship, not an entity. It still becomes a table in mapping. |
| C7 | `BranchStock` drawn as the M:N relationship STOCKS with attributes | Quantity on hand belongs to the pair (branch, item), which is the textbook case of a relationship attribute. |
| C8 | `ServiceJobPart` drawn as the M:N relationship USES with attributes | Quantity issued, consumed and returned belong to the pair (job, part). |
| C9 | Workshop kept as its own entity, linked to Branch by HOUSES (1:1) | The rubric names Workshop. Not every branch has a workshop, and bays belong to the workshop, not the branch. |
| C10 | Branch type is only Showroom or Warehouse | A workshop is modelled by C9, so the type no longer needs a Workshop value. |
| C11 | Removed `customer_id` from Booking | The customer is already determined by `inquiry_id`. Keeping both would be a transitive dependency. |
| C12 | `trg_BranchStock_NoNegative` from PLAN B4 replaced | A CHECK on BranchStock runs before any AFTER trigger on BranchStock, so that trigger could never raise its error. The rule now sits in the triggers where the change starts (BR05). |
| C13 | No separate `ApprovalAction` history trigger | ApprovalAction is itself the history. Procedures write one row per decision. |
| C14 | Added `TradeInValuation.resulting_vehicle_id` | An accepted trade in becomes stock, and we need to trace the car back to its valuation. |

We corrected 7 monetary declarations from DECIMAL(12,2) to DECIMAL(14,2) in Phase 2b to match the money convention and current task. This widens capacity without changing scale or business rules. GRANTS.granted_at maps to DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(), consistent with our UTC timestamp convention. No column or relationship was added.

### Core and supporting entities

Core entities appear on the ERD overview page (page 1). Supporting entities appear only on their subject area page, so the overview stays readable.

| Subject area | Core (overview page) | Supporting (subject area page only) |
|---|---|---|
| Organisation and Security | Branch, Employee, SalesConsultant, AppUser, Role | Permission, ConsultantStatusHistory |
| Sales and CRM | Customer, Inquiry, ConsultantAssignment, TestDrive, Booking, Delivery | InquiryStatusHistory, TradeInValuation |
| Vehicles and Inventory | Variant, Vehicle, VehicleTransfer, InventoryItem, Part, Accessory | Make, VehicleModel, UsedVehicleDetail, VehicleStatusHistory, StockMovement, SystemAlert, Supplier, ProcurementOrder, ProcurementOrderLine |
| Workshop | Workshop, ServiceBay, ServiceJob | CustomerVehicle |
| Finance, Approvals, Audit | Payment, Invoice, ApprovalRequest, AuditLog | InvoiceLine, FinancialTransaction, BranchBudget, ApprovalAction, ApprovalPolicy, TransactionLog, EventOutbox, StatusTransition |

That is 24 core and 22 supporting entity types, 46 in total. After mapping they become 50 tables: the 46, plus `CustomerPhone` (multivalued attribute), `RolePermission` (GRANTS), `BranchStock` (STOCKS) and `ServiceJobPart` (USES).

Every entity the rubric names exists with a recognisable name: Customer, Inquiry, Branch, SalesConsultant (Sales Consultant), Vehicle, Part, Accessory, Workshop, ServiceJob (Service Job), Booking, Payment, ApprovalRequest (Approval Request), AppUser (User), Role, AuditLog (Audit Log).

## 2. Requirement coverage

Each row is one numbered requirement or one sub point in docs/requirements.md. "Phase" points to the deliverable that proves it when the answer is a report rather than a database object. Procedure, trigger and view names follow the CLAUDE.md naming rules and are created in phases 3 to 8.

| Req | Requirement point | Entities | Procedures | Triggers, views, other |
|---|---|---|---|---|
| 1 | Customer inquiry and booking | Customer, Inquiry, Booking | usp_CreateInquiry, usp_BookVehicle | trg_Inquiry_StatusHistory |
| 1.a | Preferred showroom branch | Inquiry (DIRECTED_TO Branch) | usp_CreateInquiry | |
| 1.b | Inquiry type (test drive, purchase, trade in, service) | Inquiry.inquiry_type | usp_CreateInquiry | CHECK on inquiry_type |
| 1.c | Car model and variant of interest | Inquiry (INTERESTED_IN Variant), Variant, VehicleModel, Make | usp_CreateInquiry | |
| 1.d | Time of inquiry | Inquiry.inquiry_at | usp_CreateInquiry | DEFAULT SYSUTCDATETIME() |
| 1.e | Continuous inflow, high frequency inserts | Inquiry (BIGINT identity key, narrow row) | usp_CreateInquiry | Few indexes on the insert path (phase 9), READ COMMITTED |
| 1.f | Real time status tracking New to Delivered or Lost | Inquiry.status, InquiryStatusHistory, StatusTransition | usp_UpdateInquiryStatus | trg_Inquiry_StatusGuard, trg_Inquiry_StatusHistory, EventOutbox |
| 1.g | Filtering and prioritisation of leads | Inquiry.lead_score, Inquiry.priority | usp_CreateInquiry, usp_RefreshLeadPriority, fn_LeadScore | vw_Sales_LeadQueue, BR16, BR17 |
| 2 | Sales team management | Employee, SalesConsultant | usp_AssignConsultant | |
| 2.a | Specialization | SalesConsultant.specialization | | CHECK on specialization |
| 2.b | Current branch | Employee (WORKS_AT Branch) | | |
| 2.c | Availability status | SalesConsultant.availability_status | | trg_Assignment_ConsultantStatus |
| 2.d | Dynamic assignment by branch and lead priority | ConsultantAssignment | usp_AssignConsultant | BR18, BR19 |
| 2.e | Status updates Available, Assigned, Busy, Completed | SalesConsultant, ConsultantStatusHistory, StatusTransition | usp_StartTestDrive, usp_CompleteTestDrive | trg_Assignment_ConsultantStatus, trg_SalesConsultant_StatusHistory, BR20 |
| 2.f | Historical tracking of activities and sales performance | ConsultantAssignment, ConsultantStatusHistory, TestDrive, Booking (SELLS) | | vw_Mis_ConsultantPerformance |
| 3 | Vehicle and inventory management | Vehicle, InventoryItem, STOCKS | | |
| 3.a | New vehicles (make, model, variant, colour, chassis) | Make, VehicleModel, Variant, Vehicle | usp_ReceiveProcurement | UNIQUE chassis_no, engine_no |
| 3.b | Used and trade in vehicles | Vehicle.condition, UsedVehicleDetail, TradeInValuation | usp_ValueTradeIn, usp_AcceptTradeIn | |
| 3.c | Spare parts | InventoryItem, Part | | |
| 3.d | Accessories (floor mats, alloy rims, dash cams) | InventoryItem, Accessory | | CHECK on accessory_type |
| 3.e | Branch and warehouse wise tracking | Branch.branch_type, Vehicle (LOCATED_AT), STOCKS | | vw_Inventory_StockByBranch |
| 3.f | Threshold alerts for popular models and parts | STOCKS.reorder_level, Variant.min_branch_stock, SystemAlert | | trg_BranchStock_LowAlert, trg_Vehicle_LowStockAlert, BR25, BR26 |
| 3.g | Multi step allocation: reserve, transfer, deliver | Booking, VehicleTransfer, Delivery, ApprovalRequest | usp_BookVehicle, usp_RequestTransfer, usp_DispatchTransfer, usp_ReceiveTransfer, usp_DeliverVehicle | trg_Booking_ReserveVehicle, trg_Delivery_Propagate |
| 3.h | Allocated vs sold or delivered vehicles, issued vs consumed parts | Vehicle.status, VehicleStatusHistory, USES (qty_issued, qty_consumed, qty_returned), StockMovement | usp_IssuePart, usp_ReturnPart | vw_Mis_AllocationStatus, BR06 |
| 4 | Service workshop coordination | Workshop, ServiceBay, ServiceJob | | |
| 4.a | Available service bays | ServiceBay.bay_status | | trg_ServiceJob_BayStatus, vw_Workshop_BayBoard |
| 4.b | Vehicles currently in service | ServiceJob, CustomerVehicle | | vw_Workshop_BayBoard |
| 4.c | Urgent and warranty repair jobs | ServiceJob.priority, ServiceJob.job_type, CustomerVehicle.warranty_expires_on | usp_OpenServiceJob | BR24 |
| 4.d | Automated job assignment by bay capacity | ServiceJob (OCCUPIES ServiceBay) | usp_OpenServiceJob, usp_CompleteServiceJob | BR21, BR22 |
| 4.e | Escalation of overdue or urgent jobs | ServiceJob.escalation_level, SystemAlert | usp_EscalateOverdueJobs | BR23 |
| 4.f | Load balancing across branches | Workshop (derived load), ServiceJob | usp_OpenServiceJob, usp_EscalateOverdueJobs | BR21 |
| 5 | Financial management | Payment, Invoice, FinancialTransaction | usp_RecordPayment | |
| 5.a | Sale payments (cash, leasing, installments) and booking advances | Payment.payment_type, Payment.method, Booking.payment_mode | usp_RecordPayment | BR31, BR33 |
| 5.b | Expenses (procurement, transport, commission, workshop) | FinancialTransaction (category Expense, Procurement) | usp_RecordExpense | trg_FinTxn_BudgetCheck |
| 5.c | Trade in valuations, parts procurement, service billing | TradeInValuation, ProcurementOrder, ProcurementOrderLine, Invoice (BILLED_ON ServiceJob) | usp_ValueTradeIn, usp_RequestProcurement, usp_CompleteServiceJob | |
| 5.d | Categorisation (sale, expense, procurement, refund) | FinancialTransaction.category, sub_category | | CHECK on category and sub_category pairs |
| 5.e | Budget tracking per branch | BranchBudget | usp_SetBudget, usp_RecordExpense | trg_FinTxn_BudgetCheck, vw_Finance_BudgetUse, BR27 |
| 5.f | Financial audit trails | FinancialTransaction (append only), AuditLog | | trg_FinTxn_Audit, trg_FinancialTransaction_AppendOnly, BR28 |
| 6 | High volume transaction processing | all transactional entities | all usp_ procedures | |
| 6.a | Concurrent inquiry and booking submissions | Inquiry, Booking | usp_CreateInquiry, usp_BookVehicle | |
| 6.b | Vehicle and parts allocations | Vehicle (row_ver), STOCKS, StockMovement | usp_BookVehicle, usp_IssuePart, usp_TransferStock | UPDLOCK on the stock row |
| 6.c | Consultant assignments | ConsultantAssignment, SalesConsultant | usp_AssignConsultant | UPDLOCK, READPAST queue pattern |
| 6.d | Financial transactions | Payment, Invoice, FinancialTransaction | usp_RecordPayment | SEQUENCE for invoice numbers |
| 6.e | Concurrency control mechanisms | Vehicle.row_ver | all procedures | Isolation level per flow (phase 6), snapshot isolation enabled on the database |
| 6.f | Prevention of data inconsistency | all | | CHECK, UNIQUE, FK and triggers (Section 6) |
| 6.g | Race conditions, double booking of one chassis | Booking, Vehicle | usp_BookVehicle (UPDLOCK, HOLDLOCK) | UX_Booking_ActiveVehicle, trg_Booking_BlockDoubleSale, BR01, BR02 |
| 7 | Secure transaction requirements | TransactionLog | all usp_ procedures | |
| 7.a | Book a vehicle and mark it reserved | Booking, Vehicle | usp_BookVehicle | trg_Booking_ReserveVehicle |
| 7.b | Assign a consultant and update availability | ConsultantAssignment, SalesConsultant | usp_AssignConsultant | trg_Assignment_ConsultantStatus |
| 7.c | Record a payment and generate the invoice | Payment, Invoice, InvoiceLine | usp_RecordPayment | trg_Payment_PostLedger, trg_InvoiceLine_Total |
| 7.d | ACID properties | all | TRY, CATCH and XACT_ABORT in the transaction procedures | Phase 6 report |
| 7.e | Rollback on failure | TransactionLog | every procedure | ROLLBACK when XACT_STATE() <> 0 |
| 7.f | Proper transaction logging | TransactionLog | every procedure writes its outcome after the rollback | BR39 |
| 8 | RBAC | AppUser, Role, Permission | | Section 7 |
| 8.a | Five user roles | Role | | Seed data in phase 3 |
| 8.b | Fine grained access control | Permission (module.action), GRANTS | Procedures check permission codes | SQL Server database role per Role |
| 8.c | Role based CRUD permissions | GRANTS | | Section 7 matrix, GRANT and DENY in db/05_db_roles.sql |
| 8.d | Restricted data visibility per role | | | Role views (vw_Consultant_*, vw_Finance_*), column DENY on cost columns |
| 9 | Approval based workflow | ApprovalRequest, ApprovalAction, ApprovalPolicy | usp_DecideApproval, usp_ExecuteApproval | |
| 9.a | Discount above the consultant limit | ApprovalRequest (type Discount), SalesConsultant.discount_limit_pct | usp_BookVehicle, usp_RequestDiscount | trg_Booking_DiscountGuard, BR07 |
| 9.b | Inter branch vehicle transfer requests | VehicleTransfer, ApprovalRequest (type Transfer) | usp_RequestTransfer, usp_DispatchTransfer | BR08 |
| 9.c | Financial approvals (refunds, large procurement) | ApprovalRequest (Refund, Procurement), ProcurementOrder, Payment | usp_RequestRefund, usp_RequestProcurement | trg_Payment_RefundGuard, BR09, BR10 |
| 9.d | Requests stored as Pending | ApprovalRequest.status | all usp_Request procedures | DEFAULT 'Pending' |
| 9.e | Approval or rejection by authorised roles | ApprovalPolicy (APPROVER_ROLE Role) | usp_DecideApproval | trg_ApprovalAction_NoSelfApproval, BR12, BR13 |
| 9.f | Execution only after approval | ApprovalRequest.status | usp_ExecuteApproval | BR11 |
| 9.g | Approval history | ApprovalAction | usp_DecideApproval, usp_ExecuteApproval, usp_CancelApproval | vw_Mis_ApprovalWorkflow |
| 10 | Data security and privacy | AppUser, Customer, Payment | | |
| 10.a | Secure authentication | AppUser (failed_login_count, locked_until) | usp_RecordLogin | Backend bcrypt and JWT, BR37 |
| 10.b | Encrypted password storage | AppUser.password_hash (bcrypt) | | BR37 |
| 10.c | Protection of CNIC, phone, bank lease details | Customer.cnic_enc, CustomerPhone, Employee.cnic_enc, Payment.lease_reference_enc | fn_EncryptText, fn_DecryptText, fn_MaskCnic | Masked views, BR41, BR42 |
| 10.d | Authorisation before every critical operation | Permission, GRANTS | Each procedure checks the permission of the SESSION_CONTEXT user | EXECUTE grants per database role |
| 11 | MIS reporting and analytics | | | Phase 13 |
| 11.a | Sales by branch and model | Booking, Delivery, Variant, Branch | | vw_Mis_SalesByBranchModel |
| 11.b | Inventory utilisation and stock ageing | Vehicle.received_at, STOCKS, StockMovement | | vw_Mis_StockAgeing, vw_Mis_InventoryUtilisation |
| 11.c | Lead response time and delivery time | Inquiry.first_contact_at, InquiryStatusHistory, Booking.confirmed_at, Delivery.delivered_at | | vw_Mis_LeadResponse, vw_Mis_DeliveryTime |
| 11.d | Financial summaries | FinancialTransaction, BranchBudget | | vw_Mis_FinancialSummary |
| 11.e | Approval workflow reports | ApprovalRequest, ApprovalAction | | vw_Mis_ApprovalWorkflow |
| 11.f | Dashboard based visualisation | | | Phase 13 frontend |
| 11.g | Interactive filtering and drill down | | | Views keep branch, model and date keys for filters (phase 13) |
| 12 | Audit and monitoring | AuditLog, TransactionLog | | |
| 12.a | User actions | AuditLog (operation LOGIN, LOGOUT, LOGIN_FAILED) | usp_RecordLogin | |
| 12.b | Data modifications | AuditLog (old_values, new_values) | | trg_<Table>_Audit on business tables, BR38 |
| 12.c | Approval decisions | ApprovalAction, AuditLog (operation DECISION) | usp_DecideApproval | |
| 12.d | Full traceability | AuditLog.app_user_id from SESSION_CONTEXT, every history table | | BR38 |
| 12.e | Timestamped logs | logged_at, changed_at, acted_at columns | | DEFAULT SYSUTCDATETIME() |
| 12.f | Auditing and compliance checks | AuditLog, TransactionLog, FinancialTransaction | | vw_Admin_AuditTrail |
| 13 | Advanced database behaviour | | | Phases 7 and 8 |
| 13.a | Trigger: stock update after sale, transfer or issue | STOCKS, StockMovement, Vehicle | | trg_StockMovement_Apply, trg_ServiceJobPart_IssueStock, trg_Booking_ReserveVehicle |
| 13.b | Trigger: vehicle and consultant status change | Vehicle, SalesConsultant | | trg_Booking_ReserveVehicle, trg_Booking_ReleaseVehicle, trg_Delivery_Propagate, trg_Assignment_ConsultantStatus |
| 13.c | Trigger: log financial transactions into audit tables | FinancialTransaction, AuditLog | | trg_FinTxn_Audit |
| 13.d | Trigger: business rules (no sale of reserved or sold car, no negative parts) | Booking, STOCKS | | trg_Booking_BlockDoubleSale, trg_Vehicle_StatusGuard, trg_StockMovement_Apply, BR02, BR05 |
| 13.e | Consistency without relying on the application | | | Section 6 enforcement column |
| 13.f | Automatic propagation across tables | | | trg_Delivery_Propagate, trg_Payment_PostLedger |
| 13.g | Less manual intervention | SystemAlert | usp_EscalateOverdueJobs, usp_ExpireBookings | Alert triggers |
| 13.h | Views for role specific visibility | | | vw_Consultant_Inventory, vw_Finance_Ledger, vw_Workshop_BayBoard |
| 13.i | Views that simplify joins | | | vw_Mis_* reporting views |
| 13.j | Views hiding sensitive attributes (cost, margin) | Vehicle.purchase_cost, InventoryItem.unit_cost, TradeInValuation.internal_market_value | | vw_Consultant_Inventory, column DENY, BR42 |
| 13.k | Views vs base tables performance evaluation | | | Phase 8 report |
| 13.l | Latency measurement views vs tables | | | Phase 8 report, tools/bench |
| 14 | Performance optimisation and indexing | | | Phase 9 |
| 14.a | Indexes on branch, make and model, status and item type, timestamps | Inquiry, Vehicle, InventoryItem, FinancialTransaction | | Phase 9 index list |
| 14.b | Single column and composite indexes | | | Phase 9, for example Vehicle(variant_id, current_branch_id, status) |
| 14.c | With vs without indexing | | | Phase 9 report |
| 14.d | Execution time and latency | | | Phase 9 report |
| 14.e | Where indexing helps | | | Phase 9 report |
| 14.f | Index overhead on inserts and updates | Inquiry (hot insert path) | | Phase 9 report |
| 15 | Frontend requirements | | | Phases 11 and 12 |
| 15.a | Role dashboards | Role, Permission | | Phase 12 |
| 15.b | Forms: inquiry and booking | Inquiry, Booking | usp_CreateInquiry, usp_BookVehicle | Phase 12 |
| 15.c | Forms: vehicle and parts requests and transfers | VehicleTransfer, ProcurementOrder, StockMovement | usp_RequestTransfer, usp_TransferStock, usp_RequestProcurement | Phase 12 |
| 15.d | Forms: financial entries | Payment, FinancialTransaction | usp_RecordPayment, usp_RecordExpense | Phase 12 |
| 15.e | Interactive charts and tables | | | Phase 13 |
| 15.f | Real time updates, live stock per branch | EventOutbox | | Outbox triggers, Socket.IO in phase 10 |
| 16 | Database design requirements | all | | |
| 16.a | ERD: all entities | Section 3 | | 01_ERD (phase 2a) |
| 16.b | ERD: relationships | Section 4 | | 01_ERD |
| 16.c | ERD: primary and foreign keys | Section 3 keys, Section 4 | | ERD page 7, crow's foot |
| 16.d | Relational schema with attributes, PK, FK | Sections 3 and 4 | | 02_Schema (phase 2b) |
| 17 | Design rationale | | | Phase 15 |
| 17.a | Database design decisions | this file | | Sections 1, 3, 6 |
| 17.b | Choice of entities and relationships | this file | | Sections 1, 2, 4 |
| 17.c | Transaction handling approach | TransactionLog | Procedure shape | Phase 6 |
| 17.d | RBAC strategy | Role, Permission, AppUser | | Section 7 |
| 17.e | Indexing and performance | | | Phase 9 |
| 18 | Full system expectations | | | Phase 14 |
| 18.a | Frontend, backend and database integration | | | Phases 10 to 14 |
| 18.b | End to end: inquiry, test drive, booking, payment, delivery, service | Inquiry, TestDrive, Booking, Payment, Delivery, ServiceJob, CustomerVehicle | Full chain of procedures | Section 5 status machines |
| 18.c | Concurrent operations | | Locking hints in procedures | Phase 6 double booking test |
| 18.d | Error handling and validation | | THROW 50xxx | CHECK constraints, db/errors.md |
| 18.e | Modular and scalable design | | | Subject areas in Section 1 |
| 19 | Advanced design rationale | | | Phase 15 |
| 19.a | Triggers and their effect on automation | | | Section 6 enforcement reasons, phase 7 report |
| 19.b | Views for abstraction and security | | | Phase 8 |
| 19.c | Views vs tables performance | | | Phase 8 |
| 19.d | Indexing strategy and latency gains | | | Phase 9 |
| 19.e | Read vs write trade offs | Stored derived values (lead_score, total_amount, bay_status) | | Section 3 derived attribute notes, phase 9 |

## 3. Entities

For each entity we give its purpose, the requirements it serves, its type, its keys and an attribute table. Columns of the attribute table: Attribute, Kind, SQL Server type, Null (N = NOT NULL, Y = NULL allowed), Default, CHECK rule, Sensitivity.

Why surrogate keys in general: natural keys in this domain are long strings (chassis numbers, CNIC hashes), some can change (a customer gives a CNIC later, a branch code is renamed), and some are sensitive. A narrow integer key keeps foreign keys and indexes small and stable. We still keep every natural key as a UNIQUE constraint so duplicates are impossible. Tables expected to pass about two billion rows over the life of the system, or that take the high volume load from PLAN B5, use `BIGINT IDENTITY`. The others use `INT IDENTITY`.

### 3.1 Organisation and Security

#### E01 Branch (core)

Purpose: a physical site of the dealership chain, either a showroom or a warehouse, in a Pakistani city.
Requirements: 1.a, 2.b, 3.e, 5.e, 11.a, 14.a.
Type: strong.
Natural key: branch_code (for example ISB-01 for Islamabad Blue Area, KHI-02 for Karachi Shahrah-e-Faisal). Surrogate: branch_id INT IDENTITY, because the code is shown to users and could be renamed.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| branch_id | key | INT IDENTITY | N | | | none |
| branch_code | simple, natural key (UNIQUE) | VARCHAR(6) | N | | LIKE '[A-Z][A-Z][A-Z]-[0-9][0-9]' | none |
| name | simple | VARCHAR(100) | N | | LEN(name) >= 3 | none |
| branch_type | simple | VARCHAR(10) | N | 'Showroom' | IN ('Showroom','Warehouse') | none |
| address.street | composite (address) | VARCHAR(150) | N | | | none |
| address.area | composite (address) | VARCHAR(80) | Y | | | none |
| address.city | composite (address) | VARCHAR(40) | N | | | none |
| phone | simple | VARCHAR(15) | Y | | | none |
| opened_on | simple | DATE | N | | | none |
| is_active | simple | BIT | N | 1 | | none |
| manager_employee_id | FK (MANAGES), UNIQUE where not NULL | INT | Y | | | none |
| created_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| employee_count | derived | | | | count of WORKS_AT | none |

#### E02 Employee (core, superclass)

Purpose: every staff member of the chain, whether or not they log in.
Requirements: 2, 8, 10.c.
Type: strong, superclass of SalesConsultant.
Natural keys: employee_no, cnic_hash. Surrogate: employee_id INT IDENTITY, because the CNIC is sensitive and must never be used as a foreign key.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| employee_id | key | INT IDENTITY | N | | | none |
| employee_no | simple, natural key (UNIQUE) | VARCHAR(10) | N | | LIKE 'EMP-[0-9][0-9][0-9][0-9][0-9]' | none |
| name.first_name | composite (name) | NVARCHAR(50) | N | | | none |
| name.last_name | composite (name) | NVARCHAR(50) | N | | | none |
| cnic_enc | simple | VARBINARY(256) | N | | | encrypted |
| cnic_hash | simple, natural key (UNIQUE) | CHAR(64) | N | | LEN = 64 | hashed |
| phone_enc | simple | VARBINARY(256) | Y | | | encrypted |
| email | simple (UNIQUE) | VARCHAR(120) | N | | LIKE '%_@_%._%' | masked |
| job_title | simple, defining attribute of the specialization | VARCHAR(20) | N | | IN ('SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer','BranchManager','Administrator','Technician','ServiceAdvisor') | none |
| branch_id | FK (WORKS_AT) | INT | N | | | none |
| hire_date | simple | DATE | N | | hire_date >= '2000-01-01' | none |
| monthly_salary | simple | DECIMAL(14,2) | Y | | >= 0 | masked (Admin and Finance only) |
| is_active | simple | BIT | N | 1 | | none |
| years_of_service | derived | | | | from hire_date | none |

#### E03 SalesConsultant (core, subclass of Employee)

Purpose: the extra facts we keep only for employees who sell cars.
Requirements: 2.a, 2.c, 2.d, 2.e, 2.f, 9.a.
Type: subclass of Employee. Attribute defined on job_title = 'SalesConsultant'. Disjoint (only one subclass, so overlap cannot happen) and partial (most employees are not consultants).
Key: employee_id, shared with Employee. No surrogate of its own, because a subclass row is the same real world person as its superclass row.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| employee_id | key, FK (IS_A Employee) | INT | N | | | none |
| specialization | simple | VARCHAR(12) | N | | IN ('NewCars','UsedCars','Commercial','Financing') | none |
| availability_status | simple | VARCHAR(10) | N | 'Available' | IN ('Available','Assigned','Busy','Completed') | none |
| discount_limit_pct | simple | DECIMAL(5,2) | N | 2.00 | BETWEEN 0 AND 15 | none |
| commission_rate_pct | simple | DECIMAL(5,2) | N | 0.50 | BETWEEN 0 AND 5 | masked (hidden from other consultants) |
| max_open_leads | simple | TINYINT | N | 8 | BETWEEN 1 AND 50 | none |
| last_assigned_at | simple | DATETIME2(3) | Y | | | none |
| status_changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| open_lead_count | derived | | | | open ConsultantAssignment rows | none |
| units_sold | derived | | | | Delivered bookings through SELLS | none |

#### E04 AppUser (core)

Purpose: one login account of an employee. This is the "User" of the rubric. An employee may have several accounts for different roles (OQ2). Every account belongs to exactly one employee and holds exactly one role; employee_id is not UNIQUE.
Requirements: 8, 10.a, 10.b, 12.a.
Type: strong.
Natural key: username. Surrogate: app_user_id INT IDENTITY, because usernames can be changed and the key is stored in every audit row.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| app_user_id | key | INT IDENTITY | N | | | none |
| username | simple, natural key (UNIQUE) | VARCHAR(40) | N | | LEN >= 4 AND username NOT LIKE '%[^a-z0-9._]%' | none |
| password_hash | simple | CHAR(60) | N | | LIKE '$2[aby]$%' | hashed (bcrypt cost 12) |
| employee_id | FK (HAS_ACCOUNT) | INT | N | | | none |
| role_id | FK (HAS_ROLE) | INT | N | | | none |
| is_active | simple | BIT | N | 1 | | none |
| failed_login_count | simple | TINYINT | N | 0 | BETWEEN 0 AND 20 | none |
| locked_until | simple | DATETIME2(3) | Y | | | none |
| last_login_at | simple | DATETIME2(3) | Y | | | none |
| password_changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| created_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| is_locked | derived | | | | locked_until > now | none |

#### E05 Role (core)

Purpose: one of the five job roles that group permissions.
Requirements: 8.a, 8.c.
Type: strong.
Natural key: role_name. Surrogate: role_id INT IDENTITY, kept small because it is referenced by AppUser and ApprovalPolicy.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| role_id | key | INT IDENTITY | N | | | none |
| role_name | simple, natural key (UNIQUE) | VARCHAR(30) | N | | IN ('Administrator','SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer') | none |
| db_role_name | simple (UNIQUE) | VARCHAR(40) | N | | LIKE 'db_role_%' | none |
| description | simple | NVARCHAR(200) | Y | | | none |

#### E06 Permission (supporting)

Purpose: one fine grained action written as module.action, such as booking.create or vehicle.cost.read.
Requirements: 8.b, 8.c, 10.d.
Type: strong.
Natural key: code. Surrogate: permission_id INT IDENTITY, so GRANTS rows stay narrow.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| permission_id | key | INT IDENTITY | N | | | none |
| code | simple, natural key (UNIQUE) | VARCHAR(60) | N | | LIKE '%_._%' | none |
| module | simple | VARCHAR(30) | N | | | none |
| crud_type | simple | CHAR(1) | N | | IN ('C','R','U','D') | none |
| description | simple | NVARCHAR(200) | Y | | | none |

#### E07 ConsultantStatusHistory (supporting)

Purpose: every change of a consultant's availability status, so we can see time spent Available, Assigned, Busy and Completed.
Requirements: 2.e, 2.f, 11.
Type: strong. It could be modelled as weak (owner SalesConsultant, partial key changed_at), but two changes in the same millisecond are possible under load, so we use a surrogate.
Surrogate: history_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| history_id | key | INT IDENTITY | N | | | none |
| consultant_id | FK (TRACKS_AVAILABILITY) | INT | N | | | none |
| from_status | simple | VARCHAR(10) | Y | | same list as availability_status | none |
| to_status | simple | VARCHAR(10) | N | | same list as availability_status | none |
| reason | simple | VARCHAR(30) | N | | IN ('LeadAssigned','CapacityReached','TestDriveStarted','TestDriveEnded','LeadClosed','ManualReset') | none |
| changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| changed_by_user_id | FK (CHANGED_BY) | INT | Y | | | none |

### 3.2 Sales and CRM

#### E08 Customer (core)

Purpose: a person or company that inquires, buys or brings a car for service.
Requirements: 1, 10.c, 18.b.
Type: strong.
Natural key: cnic_hash (only once the CNIC is known). Surrogate: customer_id INT IDENTITY, because many inquiries arrive before the CNIC is given, and the CNIC is sensitive.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| customer_id | key | INT IDENTITY | N | | | none |
| name.first_name | composite (name) | NVARCHAR(50) | N | | | none |
| name.last_name | composite (name) | NVARCHAR(50) | N | | | none |
| cnic_enc | simple | VARBINARY(256) | Y | | | encrypted |
| cnic_hash | simple, natural key (UNIQUE where not NULL) | CHAR(64) | Y | | LEN = 64 | hashed |
| {phone} | multivalued: phone_enc VARBINARY(256) N, phone_hash CHAR(64) N, phone_type VARCHAR(6) N, is_primary BIT N default 0 | see left | | | phone_type IN ('Mobile','Home','Office'); one primary phone per customer | encrypted and hashed |
| email | simple | VARCHAR(120) | Y | | LIKE '%_@_%._%' | masked |
| address.street | composite (address) | NVARCHAR(150) | Y | | | masked |
| address.area | composite (address) | NVARCHAR(80) | Y | | | none |
| address.city | composite (address) | VARCHAR(40) | N | | | none |
| date_of_birth | simple | DATE | Y | | >= '1920-01-01' | none |
| customer_type | simple | VARCHAR(10) | N | 'Individual' | IN ('Individual','Corporate') | none |
| created_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| age | derived | | | | from date_of_birth | none |

#### E09 Inquiry (core)

Purpose: one lead or request from a customer through any channel. This is the hot insert table.
Requirements: 1, 2.d, 6.a, 11.c, 14.
Type: strong.
Natural key: none (a customer can send the same request twice). Surrogate: inquiry_id BIGINT IDENTITY, because we load 300,000 rows for tests and production growth is high.
Stored derived values: lead_score and priority are derived from other facts, but we store them so the lead queue can be filtered and indexed without recomputing for every row. usp_RefreshLeadPriority keeps them current (BR17). This is a deliberate read over write trade off.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| inquiry_id | key | BIGINT IDENTITY | N | | | none |
| customer_id | FK (PLACES) | INT | N | | | none |
| preferred_branch_id | FK (DIRECTED_TO) | INT | N | | | none |
| variant_id | FK (INTERESTED_IN) | INT | Y | | NOT NULL unless inquiry_type = 'Service' | none |
| inquiry_type | simple | VARCHAR(10) | N | | IN ('TestDrive','Purchase','TradeIn','Service') | none |
| channel | simple | VARCHAR(10) | N | | IN ('Website','MobileApp','CallCentre','WalkIn') | none |
| payment_preference | simple | VARCHAR(11) | N | 'Undecided' | IN ('Cash','BankLease','Installment','Undecided') | none |
| lease_preapproved | simple | BIT | N | 0 | 1 only when payment_preference = 'BankLease' | none |
| budget_pkr | simple | DECIMAL(14,2) | Y | | > 0 | none |
| preferred_colour | simple | VARCHAR(30) | Y | | | none |
| inquiry_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| status | simple | VARCHAR(11) | N | 'New' | IN ('New','Contacted','TestDrive','Negotiation','Booked','Delivered','Lost') | none |
| status_changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| lead_score | derived, stored | TINYINT | N | 0 | BETWEEN 0 AND 100 | none |
| priority | derived, stored | VARCHAR(4) | N | 'Cold' | IN ('Hot','Warm','Cold') | none |
| score_updated_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| first_contact_at | simple | DATETIME2(3) | Y | | >= inquiry_at | none |
| closed_at | simple | DATETIME2(3) | Y | | >= inquiry_at | none |
| lost_reason | simple | VARCHAR(20) | Y | | IN ('PriceTooHigh','BoughtElsewhere','FinancingRejected','NoResponse','ChangedMind','StockUnavailable','BookingCancelled','Other'); NOT NULL exactly when status = 'Lost' | none |
| notes | simple | NVARCHAR(500) | Y | | | none |
| response_minutes | derived | | | | first_contact_at minus inquiry_at | none |

#### E10 InquiryStatusHistory (supporting)

Purpose: one row per status change of an inquiry. It drives lead response time and funnel analytics.
Requirements: 1.f, 11.c, 12.
Type: strong with a surrogate, for the same reason as E07.
Surrogate: history_id BIGINT IDENTITY (about 1,000,000 rows in tests).

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| history_id | key | BIGINT IDENTITY | N | | | none |
| inquiry_id | FK (LOGS_STATUS) | BIGINT | N | | | none |
| from_status | simple | VARCHAR(11) | Y | | Inquiry status list | none |
| to_status | simple | VARCHAR(11) | N | | Inquiry status list | none |
| changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| changed_by_user_id | FK (CHANGED_BY) | INT | Y | | | none |

#### E11 ConsultantAssignment (core)

Purpose: records that one consultant handled one inquiry for a period, and how it ended. It gives the historical tracking of who worked which lead.
Requirements: 2.d, 2.f, 6.c, 7.b.
Type: strong. It resolves the M:N between SalesConsultant and Inquiry over time (an inquiry can be reassigned).
Surrogate: assignment_id INT IDENTITY. The natural key (inquiry_id, consultant_id, assigned_at) is too wide to reference.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| assignment_id | key | INT IDENTITY | N | | | none |
| inquiry_id | FK (RECEIVES) | BIGINT | N | | | none |
| consultant_id | FK (HANDLES) | INT | N | | | none |
| assignment_method | simple | VARCHAR(6) | N | 'Auto' | IN ('Auto','Manual') | none |
| assigned_by_user_id | FK (ASSIGNED_BY) | INT | Y | | NOT NULL when assignment_method = 'Manual' | none |
| assigned_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| ended_at | simple | DATETIME2(3) | Y | | >= assigned_at | none |
| outcome | simple | VARCHAR(10) | Y | | IN ('Delivered','Lost','Reassigned','Service'); NOT NULL exactly when ended_at is NOT NULL | none |
| is_open | derived | | | | ended_at IS NULL | none |

#### E12 TestDrive (core)

Purpose: a scheduled or completed test drive of a demo or stock car for an inquiry.
Requirements: 1.b, 1.f, 2.e, 18.b.
Type: strong.
Surrogate: test_drive_id INT IDENTITY. No natural key.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| test_drive_id | key | INT IDENTITY | N | | | none |
| inquiry_id | FK (LEADS_TO) | BIGINT | N | | | none |
| vehicle_id | FK (DRIVEN_IN) | INT | N | | | none |
| consultant_id | FK (CONDUCTS) | INT | N | | | none |
| scheduled_at | simple | DATETIME2(3) | N | | | none |
| started_at | simple | DATETIME2(3) | Y | | | none |
| ended_at | simple | DATETIME2(3) | Y | | >= started_at | none |
| status | simple | VARCHAR(10) | N | 'Scheduled' | IN ('Scheduled','InProgress','Completed','NoShow','Cancelled') | none |
| driving_licence_enc | simple | VARBINARY(256) | Y | | NOT NULL once status is InProgress | encrypted |
| odometer_start_km | simple | INT | Y | | >= 0 | none |
| odometer_end_km | simple | INT | Y | | >= odometer_start_km | none |
| rating | simple | TINYINT | Y | | BETWEEN 1 AND 5 | none |
| feedback | simple | NVARCHAR(500) | Y | | | none |

#### E13 TradeInValuation (supporting)

Purpose: our valuation of a customer's old car offered in part exchange.
Requirements: 1.b, 3.b, 5.c.
Type: strong.
Surrogate: valuation_id INT IDENTITY. The car's registration number is not a key, because the same car can be valued twice.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| valuation_id | key | INT IDENTITY | N | | | none |
| customer_id | FK (VALUES) | INT | N | | | none |
| inquiry_id | FK (VALUED_FOR) | BIGINT | Y | | | none |
| evaluator_employee_id | FK (EVALUATES) | INT | N | | | none |
| variant_id | FK (VALUED_AS) | INT | Y | | | none |
| registration_no | simple | VARCHAR(15) | N | | LIKE '[A-Z]%-[0-9]%' | none |
| chassis_no | simple | VARCHAR(17) | N | | LEN BETWEEN 11 AND 17 | none |
| model_year | simple | SMALLINT | N | | BETWEEN 1990 AND 2027 | none |
| mileage_km | simple | INT | N | | >= 0 | none |
| condition_grade | simple | CHAR(1) | N | | IN ('A','B','C','D') | none |
| offered_price | simple | DECIMAL(14,2) | N | | > 0 | none |
| internal_market_value | simple | DECIMAL(14,2) | N | | > 0 | masked (hidden from consultants) |
| valued_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| valid_until | simple | DATE | N | | | none |
| status | simple | VARCHAR(8) | N | 'Offered' | IN ('Offered','Accepted','Rejected','Expired') | none |
| resulting_vehicle_id | FK (BECOMES), UNIQUE where not NULL | INT | Y | | NOT NULL only when status = 'Accepted' | none |
| expected_margin | derived | | | | internal_market_value minus offered_price | masked |

#### E14 Booking (core)

Purpose: a customer's commitment to buy one specific vehicle at an agreed price.
Requirements: 1, 3.g, 6.g, 7.a, 9.a, 11.a.
Type: strong.
Natural key: booking_no. Surrogate: booking_id INT IDENTITY, because booking_no is a formatted business string.
Note: the customer is reached through inquiry_id (change C11). net_payable is what the customer must pay in total; it equals agreed_price minus discount_amount minus trade_in_credit.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| booking_id | key | INT IDENTITY | N | | | none |
| booking_no | simple, natural key (UNIQUE) | VARCHAR(20) | N | | LIKE 'BK-[0-9][0-9][0-9][0-9]-%' | none |
| inquiry_id | FK (RESULTS_IN) | BIGINT | N | | | none |
| vehicle_id | FK (RESERVES) | INT | N | | | none |
| consultant_id | FK (SELLS) | INT | N | | | none |
| branch_id | FK (BOOKED_AT) | INT | N | | | none |
| trade_in_valuation_id | FK (TRADES_IN), UNIQUE where not NULL | INT | Y | | | none |
| list_price_at_booking | simple | DECIMAL(14,2) | N | | > 0 | none |
| agreed_price | simple | DECIMAL(14,2) | N | | > 0 | none |
| discount_amount | simple | DECIMAL(14,2) | N | 0 | >= 0 AND < agreed_price | none |
| trade_in_credit | simple | DECIMAL(14,2) | N | 0 | >= 0; 0 when trade_in_valuation_id is NULL | none |
| payment_mode | simple | VARCHAR(11) | N | | IN ('Cash','BankLease','Installment') | none |
| lease_bank | simple | VARCHAR(12) | Y | | IN ('Meezan','HBL','MCB','BankAlfalah','UBL'); NOT NULL when payment_mode = 'BankLease' | none |
| status | simple | VARCHAR(10) | N | 'Pending' | IN ('Pending','Confirmed','Delivered','Cancelled') | none |
| booked_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| confirmed_at | simple | DATETIME2(3) | Y | | >= booked_at | none |
| fully_paid_at | simple | DATETIME2(3) | Y | | NOT NULL only when status IN ('Confirmed','Delivered') | none |
| cancelled_at | simple | DATETIME2(3) | Y | | NOT NULL exactly when status = 'Cancelled' | none |
| cancel_reason | simple | VARCHAR(18) | Y | | IN ('CustomerRequest','Expired','FinancingRejected','DiscountRejected','Other'); NOT NULL exactly when status = 'Cancelled' | none |
| expected_delivery_date | simple | DATE | Y | | | none |
| discount_pct | derived | | | | discount_amount / agreed_price x 100 | none |
| net_payable | derived | | | | agreed_price minus discount_amount minus trade_in_credit | none |
| amount_paid | derived | | | | payments minus refunds on its invoice | none |
| balance_due | derived | | | | net_payable minus amount_paid | none |

#### E15 Delivery (core)

Purpose: the handover of a sold vehicle to the customer.
Requirements: 3.g, 3.h, 11.c, 18.b.
Type: strong. It could be merged into Booking, but delivery has its own staff, documents and time, and only some bookings reach it.
Surrogate: delivery_id INT IDENTITY. Natural key: booking_id (UNIQUE).

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| delivery_id | key | INT IDENTITY | N | | | none |
| booking_id | FK (FULFILLED_BY), UNIQUE | INT | N | | | none |
| delivered_by_employee_id | FK (HANDS_OVER) | INT | N | | | none |
| delivered_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| odometer_km | simple | INT | N | 0 | >= 0 | none |
| registration_no | simple | VARCHAR(15) | Y | | | none |
| documents_handed | simple | BIT | N | 0 | | none |
| remarks | simple | NVARCHAR(300) | Y | | | none |
| delivery_days | derived | | | | delivered_at minus Booking.confirmed_at | none |

### 3.3 Vehicles and Inventory

#### E16 Make (supporting)

Purpose: a car brand sold in Pakistan, such as Toyota, Honda, Suzuki, Hyundai, KIA, Changan, MG or Haval.
Requirements: 1.c, 3.a, 11.a, 14.a.
Type: strong.
Natural key: name. Surrogate: make_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| make_id | key | INT IDENTITY | N | | | none |
| name | simple, natural key (UNIQUE) | VARCHAR(40) | N | | | none |
| country_of_origin | simple | VARCHAR(40) | N | | | none |
| local_assembler | simple | VARCHAR(80) | Y | | | none |

#### E17 VehicleModel (supporting)

Purpose: a model line of a make, such as Toyota Corolla or Suzuki Alto.
Requirements: 1.c, 3.a, 11.a, 14.a.
Type: strong. It could be weak with owner Make and partial key model_name. We give it a surrogate because Variant and reports reference it heavily, and we keep (make_id, model_name) UNIQUE.
Surrogate: model_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| model_id | key | INT IDENTITY | N | | | none |
| make_id | FK (PRODUCES) | INT | N | | | none |
| model_name | simple, UNIQUE with make_id | VARCHAR(40) | N | | | none |
| body_type | simple | VARCHAR(10) | N | | IN ('Hatchback','Sedan','SUV','Crossover','Pickup','Van','MPV') | none |
| segment | simple | VARCHAR(10) | N | 'Passenger' | IN ('Passenger','Commercial') | none |

#### E18 Variant (core)

Purpose: a sellable version of a model, such as Corolla Altis Grande 1.8 CVT or Civic Oriel 1.5 Turbo, with its list price.
Requirements: 1.c, 3.a, 3.f, 11.a.
Type: strong.
Natural key: (model_id, variant_name). Surrogate: variant_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| variant_id | key | INT IDENTITY | N | | | none |
| model_id | FK (OFFERED_AS) | INT | N | | | none |
| variant_name | simple, UNIQUE with model_id | VARCHAR(60) | N | | | none |
| engine_cc | simple | SMALLINT | N | | BETWEEN 600 AND 5000 | none |
| fuel_type | simple | VARCHAR(8) | N | | IN ('Petrol','Diesel','Hybrid','PHEV','Electric') | none |
| transmission | simple | VARCHAR(9) | N | | IN ('Manual','Automatic','CVT','DCT') | none |
| list_price | simple | DECIMAL(14,2) | N | | > 0 | none |
| is_popular | simple | BIT | N | 0 | | none |
| min_branch_stock | simple | TINYINT | N | 2 | BETWEEN 0 AND 50 | none |
| is_active | simple | BIT | N | 1 | | none |

#### E19 Vehicle (core)

Purpose: one physical car identified by its chassis number, new, used or trade in.
Requirements: 3.a, 3.b, 3.e, 3.g, 3.h, 6.g, 7.a, 11.b, 13.
Type: strong, superclass of UsedVehicleDetail.
Natural keys: chassis_no and engine_no. Surrogate: vehicle_id INT IDENTITY, because the chassis number is a 17 character string and would make every foreign key and index wide.
Concurrency: row_ver ROWVERSION lets a procedure detect that someone else changed the row since it was read.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| vehicle_id | key | INT IDENTITY | N | | | none |
| chassis_no | simple, natural key (UNIQUE) | VARCHAR(17) | N | | LEN BETWEEN 11 AND 17 AND chassis_no NOT LIKE '%[^A-Z0-9]%' | none |
| engine_no | simple, natural key (UNIQUE) | VARCHAR(20) | N | | | none |
| variant_id | FK (OF_VARIANT) | INT | N | | | none |
| colour | simple | VARCHAR(30) | N | | | none |
| model_year | simple | SMALLINT | N | | BETWEEN 1990 AND 2027 | none |
| condition | simple, defining attribute of the specialization | VARCHAR(7) | N | 'New' | IN ('New','Used','TradeIn') | none |
| current_branch_id | FK (LOCATED_AT) | INT | N | | | none |
| status | simple | VARCHAR(9) | N | 'Available' | IN ('Available','Reserved','InTransit','Sold','Delivered') | none |
| status_changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| purchase_cost | simple | DECIMAL(14,2) | N | | > 0 | masked (column DENY for consultants) |
| asking_price | simple | DECIMAL(14,2) | Y | | > 0; NOT NULL when condition <> 'New' | none |
| received_at | simple | DATE | N | | | none |
| supplier_id | FK (SUPPLIED_BY) | INT | Y | | | none |
| procurement_order_id | FK (RECEIVED_AS) | INT | Y | | | none |
| is_demo | simple | BIT | N | 0 | | none |
| row_ver | simple | ROWVERSION | N | automatic | | none |
| selling_price | derived | | | | Variant.list_price for New, asking_price otherwise | none |
| stock_age_days | derived | | | | today minus received_at | none |
| margin | derived | | | | selling_price minus purchase_cost | masked |

#### E20 UsedVehicleDetail (supporting, subclass of Vehicle)

Purpose: facts that only a used or trade in car has.
Requirements: 3.b.
Type: subclass of Vehicle. Attribute defined on condition IN ('Used','TradeIn'). Partial (new cars have no row). Disjoint by definition, since it is the only subclass.
Key: vehicle_id, shared with Vehicle.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| vehicle_id | key, FK (IS_A Vehicle) | INT | N | | | none |
| registration_no | simple (UNIQUE) | VARCHAR(15) | N | | LIKE '[A-Z]%-[0-9]%' | none |
| registration_city | simple | VARCHAR(40) | N | | | none |
| mileage_km | simple | INT | N | | >= 0 | none |
| previous_owner_count | simple | TINYINT | N | 1 | BETWEEN 1 AND 20 | none |
| inspection_grade | simple | CHAR(1) | N | | IN ('A','B','C','D') | none |
| inspected_on | simple | DATE | N | | | none |
| inspected_by_employee_id | FK (INSPECTS) | INT | N | | | none |
| accident_history | simple | BIT | N | 0 | | none |

#### E21 VehicleStatusHistory (supporting)

Purpose: every status change of a vehicle with the branch at that moment. It feeds allocation and stock ageing reports.
Requirements: 3.h, 11.b, 12.
Type: strong with a surrogate (same reason as E07).
Surrogate: history_id BIGINT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| history_id | key | BIGINT IDENTITY | N | | | none |
| vehicle_id | FK (STATUS_LOGGED) | INT | N | | | none |
| from_status | simple | VARCHAR(9) | Y | | Vehicle status list | none |
| to_status | simple | VARCHAR(9) | N | | Vehicle status list | none |
| branch_id | FK (LOGGED_AT_BRANCH) | INT | N | | | none |
| changed_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| changed_by_user_id | FK (CHANGED_BY) | INT | Y | | | none |

#### E22 VehicleTransfer (core)

Purpose: moving one vehicle from one branch to another, either to restock or to meet a booking.
Requirements: 3.g, 9.b, 15.c.
Type: strong.
Surrogate: transfer_id INT IDENTITY. The requester is reached through the approval request (CONCERNS_TRANSFER), so we do not store it twice.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| transfer_id | key | INT IDENTITY | N | | | none |
| vehicle_id | FK (MOVES) | INT | N | | | none |
| from_branch_id | FK (SENDS) | INT | N | | | none |
| to_branch_id | FK (RECEIVES_TRANSFER) | INT | N | | <> from_branch_id | none |
| booking_id | FK (SERVES_BOOKING) | INT | Y | | | none |
| reason | simple | NVARCHAR(200) | N | | | none |
| status | simple | VARCHAR(10) | N | 'Requested' | IN ('Requested','Approved','Rejected','Dispatched','Received','Cancelled') | none |
| requested_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| dispatched_at | simple | DATETIME2(3) | Y | | >= requested_at | none |
| received_at | simple | DATETIME2(3) | Y | | >= dispatched_at | none |
| carrier | simple | VARCHAR(60) | Y | | | none |
| transport_cost | simple | DECIMAL(14,2) | N | 0 | >= 0 | none |
| transit_hours | derived | | | | received_at minus dispatched_at | none |

#### E23 InventoryItem (core, superclass)

Purpose: any stocked item that is counted by quantity, not by serial number: spare parts and accessories.
Requirements: 3.c, 3.d, 3.e, 3.f, 14.a.
Type: strong, superclass of Part and Accessory. Specialization on item_type is disjoint (an item is a part or an accessory, never both) and total (every item is one of the two).
Natural key: sku. Surrogate: item_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| item_id | key | INT IDENTITY | N | | | none |
| sku | simple, natural key (UNIQUE) | VARCHAR(20) | N | | | none |
| name | simple | NVARCHAR(100) | N | | | none |
| item_type | simple, defining attribute | VARCHAR(9) | N | | IN ('Part','Accessory') | none |
| unit_of_measure | simple | VARCHAR(6) | N | 'Piece' | IN ('Piece','Set','Pair','Litre') | none |
| unit_cost | simple | DECIMAL(14,2) | N | | > 0 | masked (column DENY for consultants) |
| unit_price | simple | DECIMAL(14,2) | N | | > 0 | none |
| default_reorder_level | simple | INT | N | 5 | >= 0 | none |
| is_popular | simple | BIT | N | 0 | | none |
| supplier_id | FK (SUPPLIES) | INT | Y | | | none |
| is_active | simple | BIT | N | 1 | | none |
| margin_pct | derived | | | | (unit_price minus unit_cost) / unit_cost x 100 | masked |

#### E24 Part (core, subclass of InventoryItem)

Purpose: a spare part used in the workshop or sold over the counter.
Requirements: 3.c, 3.h, 4, 13.d.
Type: subclass of InventoryItem (item_type = 'Part'). Key: item_id, shared.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| item_id | key, FK (IS_A InventoryItem) | INT | N | | | none |
| part_no | simple (UNIQUE) | VARCHAR(30) | N | | | none |
| category | simple | VARCHAR(12) | N | | IN ('Engine','Brakes','Suspension','Electrical','Filters','Body','Lubricants','Tyres') | none |
| warranty_months | simple | TINYINT | N | 0 | BETWEEN 0 AND 60 | none |
| is_warranty_eligible | simple | BIT | N | 0 | | none |

#### E25 Accessory (core, subclass of InventoryItem)

Purpose: an add on sold with a car or fitted later, such as floor mats, alloy rims or a dash cam.
Requirements: 3.d.
Type: subclass of InventoryItem (item_type = 'Accessory'). Key: item_id, shared.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| item_id | key, FK (IS_A InventoryItem) | INT | N | | | none |
| accessory_type | simple | VARCHAR(14) | N | | IN ('FloorMats','AlloyRims','DashCam','SeatCovers','ParkingSensors','Infotainment','BodyKit','Other') | none |
| brand | simple | VARCHAR(40) | Y | | | none |
| is_genuine | simple | BIT | N | 1 | | none |
| fitting_minutes | simple | SMALLINT | N | 0 | BETWEEN 0 AND 600 | none |

STOCKS (Branch to InventoryItem, M:N) is not an entity, but its attributes belong in this data dictionary because phase 3 builds the BranchStock table from them:

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| branch_id, item_id | key of the relationship | INT, INT | N | | | none |
| qty_on_hand | relationship attribute | INT | N | 0 | qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand (safety net, see BR05) | none |
| qty_reserved | relationship attribute | INT | N | 0 | as above | none |
| reorder_level | relationship attribute | INT | N | copied from default_reorder_level | >= 0 | none |
| last_movement_at | relationship attribute | DATETIME2(3) | Y | | | none |
| qty_available | derived | | | | qty_on_hand minus qty_reserved | none |

#### E26 StockMovement (supporting)

Purpose: the append only record of every quantity change of an item at a branch. BranchStock is the running total; this is the evidence.
Requirements: 3.e, 3.h, 6.b, 13.a.
Type: strong.
Surrogate: movement_id BIGINT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| movement_id | key | BIGINT IDENTITY | N | | | none |
| item_id | FK (RECORDS_MOVEMENT) | INT | N | | | none |
| branch_id | FK (MOVEMENT_AT) | INT | N | | | none |
| movement_type | simple | VARCHAR(11) | N | | IN ('Purchase','Issue','Return','Sale','TransferOut','TransferIn','Adjustment','Reserve','Release') | none |
| quantity | simple | INT | N | | quantity <> 0 AND (quantity > 0 OR movement_type = 'Adjustment') | none |
| unit_cost | simple | DECIMAL(14,2) | Y | | >= 0 | masked |
| moved_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| service_job_id | FK (CONSUMED_BY) | INT | Y | | NOT NULL when movement_type IN ('Issue','Return') | none |
| procurement_order_id | FK (RECEIVED_UNDER) | INT | Y | | NOT NULL when movement_type = 'Purchase' | none |
| invoice_id | FK (SOLD_ON) | INT | Y | | NOT NULL when movement_type = 'Sale' | none |
| counterpart_branch_id | FK (TRANSFER_PEER) | INT | Y | | NOT NULL when movement_type IN ('TransferOut','TransferIn') | none |
| transfer_ref | simple | UNIQUEIDENTIFIER | Y | | NOT NULL when movement_type IN ('TransferOut','TransferIn') | none |
| performed_by_user_id | FK (PERFORMED_BY) | INT | Y | | | none |
| remarks | simple | NVARCHAR(200) | Y | | NOT NULL when movement_type = 'Adjustment' | none |

#### E27 SystemAlert (supporting)

Purpose: one alert raised by the database for people to act on: low stock, low vehicle stock, budget, overdue job, escalation, unassigned lead.
Requirements: 3.f, 4.e, 5.e, 13.g, 15.f.
Type: strong.
Surrogate: alert_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| alert_id | key | INT IDENTITY | N | | | none |
| alert_type | simple | VARCHAR(15) | N | | IN ('LowStock','LowVehicleStock','BudgetWarning','BudgetExceeded','JobOverdue','JobEscalated','LeadUnassigned') | none |
| severity | simple | VARCHAR(8) | N | 'Warning' | IN ('Info','Warning','Critical') | none |
| branch_id | FK (RAISED_FOR) | INT | N | | | none |
| item_id | FK (ABOUT_ITEM) | INT | Y | | NOT NULL when alert_type = 'LowStock' | none |
| variant_id | FK (ABOUT_VARIANT) | INT | Y | | NOT NULL when alert_type = 'LowVehicleStock' | none |
| service_job_id | FK (ABOUT_JOB) | INT | Y | | NOT NULL when alert_type IN ('JobOverdue','JobEscalated') | none |
| inquiry_id | FK (ABOUT_INQUIRY) | BIGINT | Y | | NOT NULL when alert_type = 'LeadUnassigned' | none |
| message | simple | NVARCHAR(300) | N | | | none |
| raised_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| acknowledged_at | simple | DATETIME2(3) | Y | | >= raised_at | none |
| acknowledged_by_user_id | FK (ACKNOWLEDGED_BY) | INT | Y | | NULL while open. An acknowledged stock alert may also have no app user when it closes automatically. Other acknowledgements require an app user. | none |
| is_open | derived | | | | acknowledged_at IS NULL | none |

#### E28 Supplier (supporting)

Purpose: a manufacturer, parts distributor, accessory vendor or transporter we buy from, such as Indus Motor Company or Pak Suzuki Motor Company.
Requirements: 5.b, 5.c.
Type: strong.
Natural keys: name, ntn. Surrogate: supplier_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| supplier_id | key | INT IDENTITY | N | | | none |
| name | simple, natural key (UNIQUE) | VARCHAR(100) | N | | | none |
| supplier_type | simple | VARCHAR(16) | N | | IN ('Manufacturer','PartsDistributor','AccessoryVendor','Transporter') | none |
| ntn | simple, natural key (UNIQUE where not NULL) | VARCHAR(15) | Y | | | none |
| city | simple | VARCHAR(40) | N | | | none |
| contact_phone | simple | VARCHAR(15) | Y | | | none |
| is_active | simple | BIT | N | 1 | | none |

#### E29 ProcurementOrder (supporting)

Purpose: an order to a supplier for new vehicles or for parts and accessories.
Requirements: 5.b, 5.c, 9.c, 15.c.
Type: strong, owner of ProcurementOrderLine.
Natural key: po_no. Surrogate: procurement_order_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| procurement_order_id | key | INT IDENTITY | N | | | none |
| po_no | simple, natural key (UNIQUE) | VARCHAR(20) | N | | LIKE 'PO-%' | none |
| supplier_id | FK (PLACED_WITH) | INT | N | | | none |
| branch_id | FK (ORDERED_FOR) | INT | N | | | none |
| order_type | simple | VARCHAR(7) | N | | IN ('Vehicle','Parts') | none |
| status | simple | VARCHAR(15) | N | 'Draft' | IN ('Draft','PendingApproval','Approved','Rejected','Ordered','Received','Cancelled') | none |
| created_by_user_id | FK (CREATED_BY) | INT | N | | | none |
| created_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| ordered_at | simple | DATETIME2(3) | Y | | >= created_at | none |
| expected_at | simple | DATE | Y | | | none |
| received_at | simple | DATETIME2(3) | Y | | >= ordered_at | none |
| total_amount | derived | | | | sum of line totals | none |
| needs_approval | derived | | | | total_amount above the Procurement threshold in ApprovalPolicy | none |

#### E30 ProcurementOrderLine (supporting, weak)

Purpose: one line of a procurement order.
Requirements: 5.c, 9.c.
Type: weak. Owner: ProcurementOrder through the identifying relationship CONTAINS. Partial key: line_no. A line has no meaning without its order, and line numbers restart at 1 in every order.
Key: (procurement_order_id, line_no). No surrogate, because nothing else references a line.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| procurement_order_id | key part, FK (CONTAINS) | INT | N | | | none |
| line_no | partial key | SMALLINT | N | | >= 1 | none |
| item_id | FK (ORDERS_ITEM) | INT | Y | | exactly one of item_id and variant_id is NOT NULL | none |
| variant_id | FK (ORDERS_VARIANT) | INT | Y | | as above | none |
| quantity | simple | INT | N | | > 0 | none |
| unit_cost | simple | DECIMAL(14,2) | N | | > 0 | masked |
| qty_received | simple | INT | N | 0 | BETWEEN 0 AND quantity | none |
| line_total | derived | | | | quantity x unit_cost | masked |

### 3.4 Workshop

#### E31 Workshop (core)

Purpose: the service workshop attached to a branch.
Requirements: 4, 4.f, 11.
Type: strong, owner of ServiceBay.
Natural key: branch_id (one workshop per branch). Surrogate: workshop_id INT IDENTITY, so the weak ServiceBay key reads naturally as (workshop_id, bay_no).

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| workshop_id | key | INT IDENTITY | N | | | none |
| branch_id | FK (HOUSES), UNIQUE | INT | N | | | none |
| name | simple | VARCHAR(100) | N | | | none |
| manager_employee_id | FK (MANAGES_WORKSHOP), UNIQUE where not NULL | INT | Y | | | none |
| opening_time | simple | TIME(0) | N | '09:00' | | none |
| closing_time | simple | TIME(0) | N | '19:00' | > opening_time | none |
| is_active | simple | BIT | N | 1 | | none |
| bay_count | derived | | | | count of ServiceBay rows not OutOfService | none |
| free_bay_count | derived | | | | bays with bay_status = 'Free' | none |
| load_ratio | derived | | | | active jobs / bay_count | none |

#### E32 ServiceBay (core, weak)

Purpose: one numbered bay inside a workshop where a car is worked on.
Requirements: 4.a, 4.d.
Type: weak. Owner: Workshop through the identifying relationship HAS_BAY. Partial key: bay_no. Bay 3 only means something inside a given workshop.
Key: (workshop_id, bay_no). No surrogate, to keep the textbook weak entity visible in the schema.
Stored derived value: bay_status could be derived from the jobs in the bay, but OutOfService is not derivable and the free bay search runs on every new job, so we store it and keep it current with trg_ServiceJob_BayStatus.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| workshop_id | key part, FK (HAS_BAY) | INT | N | | | none |
| bay_no | partial key | TINYINT | N | | BETWEEN 1 AND 50 | none |
| bay_type | simple | VARCHAR(11) | N | 'General' | IN ('General','Lift','Paint','Diagnostics','Wash') | none |
| bay_status | simple, stored | VARCHAR(12) | N | 'Free' | IN ('Free','Occupied','OutOfService') | none |

#### E33 CustomerVehicle (supporting)

Purpose: a car a customer brings for service. It may be one we sold (then it points to Vehicle) or an outside car.
Requirements: 4.b, 4.c, 18.b.
Type: strong.
Natural key: registration_no. Surrogate: customer_vehicle_id INT IDENTITY, because a new car may be serviced before it is registered.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| customer_vehicle_id | key | INT IDENTITY | N | | | none |
| customer_id | FK (OWNS) | INT | N | | | none |
| vehicle_id | FK (IS_RECORD_OF), UNIQUE where not NULL | INT | Y | | vehicle_id NOT NULL OR variant_id NOT NULL | none |
| variant_id | FK (SERVICED_AS) | INT | Y | | NULL when vehicle_id is NOT NULL | none |
| chassis_no | simple | VARCHAR(17) | Y | | NULL when vehicle_id is NOT NULL | none |
| registration_no | simple, natural key (UNIQUE where not NULL) | VARCHAR(15) | Y | | | none |
| model_year | simple | SMALLINT | Y | | BETWEEN 1990 AND 2027 | none |
| warranty_expires_on | simple | DATE | Y | | | none |
| under_warranty | derived | | | | warranty_expires_on >= today | none |

#### E34 ServiceJob (core)

Purpose: one job card in a workshop: periodic service, repair, warranty or accident work.
Requirements: 4, 5.c, 13, 18.b.
Type: strong.
Natural key: job_no. Surrogate: service_job_id INT IDENTITY (80,000 rows in tests).

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| service_job_id | key | INT IDENTITY | N | | | none |
| job_no | simple, natural key (UNIQUE) | VARCHAR(20) | N | | LIKE 'JC-%' | none |
| customer_vehicle_id | FK (SERVICES) | INT | N | | | none |
| workshop_id | FK (PERFORMED_AT) | INT | N | | | none |
| bay_no | FK part (OCCUPIES, with workshop_id) | TINYINT | Y | | NOT NULL when status IN ('InProgress','WaitingParts') | none |
| inquiry_id | FK (BOOKED_FROM), UNIQUE where not NULL | BIGINT | Y | | | none |
| advisor_employee_id | FK (ADVISES) | INT | Y | | | none |
| job_type | simple | VARCHAR(8) | N | | IN ('Periodic','Repair','Warranty','Accident') | none |
| priority | simple | VARCHAR(6) | N | 'Normal' | IN ('Normal','Urgent') | none |
| status | simple | VARCHAR(12) | N | 'Queued' | IN ('Queued','InProgress','WaitingParts','Completed','Closed','Cancelled') | none |
| complaint | simple | NVARCHAR(500) | N | | | none |
| odometer_km | simple | INT | N | | >= 0 | none |
| opened_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| promised_at | simple | DATETIME2(3) | N | | > opened_at | none |
| started_at | simple | DATETIME2(3) | Y | | >= opened_at | none |
| completed_at | simple | DATETIME2(3) | Y | | >= started_at | none |
| closed_at | simple | DATETIME2(3) | Y | | >= completed_at | none |
| escalation_level | simple | TINYINT | N | 0 | BETWEEN 0 AND 3 | none |
| escalated_at | simple | DATETIME2(3) | Y | | NOT NULL when escalation_level > 0 | none |
| labour_charge | simple | DECIMAL(14,2) | N | 0 | >= 0 | none |
| is_warranty | derived | | | | job_type = 'Warranty' | none |
| is_overdue | derived | | | | now > promised_at AND status IN ('Queued','InProgress','WaitingParts') | none |
| turnaround_hours | derived | | | | completed_at minus opened_at | none |

USES (ServiceJob to Part, M:N) attributes, built as the ServiceJobPart table in phase 3:

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| service_job_id, item_id | key of the relationship | INT, INT | N | | | none |
| qty_issued | relationship attribute | INT | N | | > 0 | none |
| qty_consumed | relationship attribute | INT | N | 0 | qty_consumed >= 0 AND qty_consumed + qty_returned <= qty_issued | none |
| qty_returned | relationship attribute | INT | N | 0 | >= 0 | none |
| unit_price | relationship attribute | DECIMAL(14,2) | N | | >= 0 | none |
| is_warranty_claim | relationship attribute | BIT | N | 0 | | none |
| issued_at | relationship attribute | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| issued_by_user_id | relationship attribute, FK | INT | Y | | | none |
| qty_outstanding | derived | | | | qty_issued minus qty_consumed minus qty_returned | none |

### 3.5 Finance, Approvals and Audit

#### E35 Invoice (core)

Purpose: the bill for one booking or one service job. Payments settle it.
Requirements: 5.a, 5.c, 7.c.
Type: strong, owner of InvoiceLine. Exclusive arc: an invoice is for exactly one booking or exactly one service job.
Natural key: invoice_no (for example INV-ISB01-2026-000123, from a SEQUENCE). Surrogate: invoice_id INT IDENTITY.
Stored derived value: total_amount is the sum of the lines plus tax. We store it because every payment compares against it, and trg_InvoiceLine_Total keeps it correct.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| invoice_id | key | INT IDENTITY | N | | | none |
| invoice_no | simple, natural key (UNIQUE) | VARCHAR(25) | N | | LIKE 'INV-%' | none |
| booking_id | FK (ISSUED_ON), UNIQUE where not NULL | INT | Y | | exactly one of booking_id and service_job_id is NOT NULL | none |
| service_job_id | FK (BILLED_ON), UNIQUE where not NULL | INT | Y | | as above | none |
| branch_id | FK (INVOICED_AT) | INT | N | | | none |
| issued_by_user_id | FK (ISSUED_BY) | INT | N | | | none |
| issued_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| tax_amount | simple | DECIMAL(14,2) | N | 0 | >= 0 | none |
| total_amount | derived, stored | DECIMAL(14,2) | N | 0 | >= 0 | none |
| status | simple | VARCHAR(8) | N | 'Unpaid' | IN ('Unpaid','PartPaid','Paid','Void') | none |
| amount_paid | derived | | | | payments minus refunds | none |

#### E36 InvoiceLine (supporting, weak)

Purpose: one line of an invoice: the vehicle, an accessory, a part, labour, a discount or a trade in credit.
Requirements: 5.c, 7.c.
Type: weak. Owner: Invoice through ITEMISES. Partial key: line_no.
Key: (invoice_id, line_no).

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| invoice_id | key part, FK (ITEMISES) | INT | N | | | none |
| line_no | partial key | SMALLINT | N | | >= 1 | none |
| line_type | simple | VARCHAR(13) | N | | IN ('Vehicle','Accessory','Part','Labour','Discount','TradeInCredit') | none |
| description | simple | NVARCHAR(200) | N | | | none |
| vehicle_id | FK (LINE_FOR_VEHICLE) | INT | Y | | NOT NULL exactly when line_type = 'Vehicle' | none |
| item_id | FK (LINE_FOR_ITEM) | INT | Y | | NOT NULL exactly when line_type IN ('Accessory','Part') | none |
| quantity | simple | DECIMAL(8,2) | N | 1 | > 0 | none |
| unit_price | simple | DECIMAL(14,2) | N | | < 0 when line_type IN ('Discount','TradeInCredit'), otherwise >= 0 | none |
| line_total | derived | | | | quantity x unit_price | none |

#### E37 Payment (core)

Purpose: money received from (or refunded to) a customer against an invoice: advance, full payment, installment, bank lease disbursement, service bill or refund.
Requirements: 5.a, 6.d, 7.c, 9.c, 10.c.
Type: strong.
Natural key: receipt_no. Surrogate: payment_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| payment_id | key | INT IDENTITY | N | | | none |
| receipt_no | simple, natural key (UNIQUE) | VARCHAR(25) | N | | LIKE 'RCP-%' | none |
| invoice_id | FK (SETTLES) | INT | N | | | none |
| payment_type | simple | VARCHAR(17) | N | | IN ('Advance','Full','Installment','LeaseDisbursement','ServiceBill','Refund') | none |
| method | simple | VARCHAR(12) | N | | IN ('Cash','BankTransfer','Card','Cheque','PayOrder','BankLease'); 'BankLease' exactly when payment_type = 'LeaseDisbursement' | none |
| amount | simple | DECIMAL(14,2) | N | | > 0 (a refund is a positive amount of type Refund) | none |
| paid_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| received_by_user_id | FK (RECEIVED_BY) | INT | N | | | none |
| installment_no | simple | TINYINT | Y | | >= 1; NOT NULL exactly when payment_type = 'Installment' | none |
| lease_bank | simple | VARCHAR(12) | Y | | IN ('Meezan','HBL','MCB','BankAlfalah','UBL'); NOT NULL when payment_type = 'LeaseDisbursement' | none |
| lease_reference_enc | simple | VARBINARY(256) | Y | | NOT NULL when payment_type = 'LeaseDisbursement' | encrypted |
| lease_reference_hash | simple | CHAR(64) | Y | | NOT NULL exactly when lease_reference_enc is NOT NULL | hashed |
| instrument_ref | simple | VARCHAR(30) | Y | | cheque, card or transfer reference | masked |
| approval_request_id | FK (REFUND_AUTHORISED_BY), UNIQUE where not NULL | INT | Y | | NOT NULL exactly when payment_type = 'Refund' | none |

#### E38 FinancialTransaction (supporting)

Purpose: the general ledger of the chain. One append only row per money event, categorised as Sale, Expense, Procurement or Refund.
Requirements: 5.b, 5.d, 5.e, 5.f, 11.d, 13.c.
Type: strong.
Surrogate: txn_id BIGINT IDENTITY (500,000 rows in tests).
Why a ledger in addition to Payment: payments only cover money coming from customers. Expenses, procurement, commissions and transport costs have no payment row. One categorised ledger gives budgets, financial summaries and the audit trail a single place to read, and it is never updated, only reversed.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| txn_id | key | BIGINT IDENTITY | N | | | none |
| branch_id | FK (CHARGED_TO) | INT | N | | | none |
| txn_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| category | simple | VARCHAR(11) | N | | IN ('Sale','Expense','Procurement','Refund') | none |
| sub_category | simple | VARCHAR(23) | N | | Sale: VehicleSale, BookingAdvance, ServiceBilling, AccessorySale, PartsSale. Expense: Transport, Commission, WorkshopCost, Other. Procurement: ManufacturerProcurement, PartsProcurement, TradeInPurchase. Refund: BookingRefund | none |
| direction | simple | CHAR(3) | N | | IN ('In','Out'); 'In' exactly when category = 'Sale' (a reversal row flips it) | none |
| amount | simple | DECIMAL(14,2) | N | | > 0 | none |
| payment_id | FK (POSTS), UNIQUE where not NULL | INT | Y | | | none |
| procurement_order_id | FK (FOR_ORDER) | INT | Y | | | none |
| service_job_id | FK (FOR_JOB) | INT | Y | | | none |
| transfer_id | FK (FOR_TRANSFER), UNIQUE where not NULL | INT | Y | | | none |
| employee_id | FK (PAYS_COMMISSION) | INT | Y | | NOT NULL when sub_category = 'Commission' | masked |
| reverses_txn_id | FK (REVERSES, recursive), UNIQUE where not NULL | BIGINT | Y | | <> txn_id | none |
| description | simple | NVARCHAR(200) | N | | | none |
| posted_by_user_id | FK (POSTED_BY) | INT | Y | | | none |
| signed_amount | derived | | | | amount, negative when direction = 'Out' | none |

#### E39 BranchBudget (supporting)

Purpose: the money a branch may spend in one month in one spending category.
Requirements: 5.e, 11.d.
Type: strong.
Natural key: (branch_id, budget_month, budget_category). Surrogate: budget_id INT IDENTITY, kept short for alerts and reports.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| budget_id | key | INT IDENTITY | N | | | none |
| branch_id | FK (BUDGETED), part of UNIQUE | INT | N | | | none |
| budget_month | simple, part of UNIQUE | DATE | N | | DAY(budget_month) = 1 | none |
| budget_category | simple, part of UNIQUE | VARCHAR(15) | N | | IN ('Procurement','Transport','Commission','WorkshopCost','Other') | none |
| amount | simple | DECIMAL(14,2) | N | | >= 0 | none |
| set_by_user_id | FK (SET_BY) | INT | N | | | none |
| set_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| spent | derived | | | | Out ledger rows of that branch, month and category, net of reversals | none |
| remaining | derived | | | | amount minus spent | none |
| utilisation_pct | derived | | | | spent / amount x 100 | none |

#### E40 ApprovalRequest (core)

Purpose: a request for a critical action that must be approved before it runs: discount above limit, inter branch transfer, booking refund, large procurement.
Requirements: 9, 11.e, 12.c.
Type: strong. Exclusive arc on the target: Discount and Refund point to a booking, Transfer to a transfer, Procurement to a procurement order.
Surrogate: approval_request_id INT IDENTITY. No natural key.
The deciding user is not stored here, because ApprovalAction already holds it. Storing it twice would allow the two to disagree.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| approval_request_id | key | INT IDENTITY | N | | | none |
| request_type | simple | VARCHAR(11) | N | | IN ('Discount','Transfer','Refund','Procurement') | none |
| status | simple | VARCHAR(9) | N | 'Pending' | IN ('Pending','Approved','Rejected','Executed','Cancelled') | none |
| policy_id | FK (GOVERNED_BY) | INT | N | | | none |
| requested_by_user_id | FK (REQUESTS) | INT | N | | | none |
| branch_id | FK (RAISED_AT) | INT | N | | | none |
| booking_id | FK (CONCERNS_BOOKING) | INT | Y | | NOT NULL exactly when request_type IN ('Discount','Refund') | none |
| transfer_id | FK (CONCERNS_TRANSFER), UNIQUE where not NULL | INT | Y | | NOT NULL exactly when request_type = 'Transfer' | none |
| procurement_order_id | FK (CONCERNS_ORDER), UNIQUE where not NULL | INT | Y | | NOT NULL exactly when request_type = 'Procurement' | none |
| requested_amount | simple | DECIMAL(14,2) | Y | | > 0; NOT NULL when request_type IN ('Discount','Refund','Procurement') | none |
| requested_discount_pct | simple | DECIMAL(5,2) | Y | | BETWEEN 0 AND 100; NOT NULL exactly when request_type = 'Discount' | none |
| reason | simple | NVARCHAR(500) | N | | LEN(reason) >= 10 | none |
| requested_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| decided_at | simple | DATETIME2(3) | Y | | >= requested_at | none |
| executed_at | simple | DATETIME2(3) | Y | | >= decided_at; NOT NULL exactly when status = 'Executed' | none |
| hours_to_decision | derived | | | | decided_at minus requested_at | none |

#### E41 ApprovalAction (supporting)

Purpose: the approval history. One row per step: Submitted, Approved, Rejected, Executed, Cancelled or a comment.
Requirements: 9.g, 12.c.
Type: strong. It could be weak with owner ApprovalRequest and partial key acted_at, but we use a surrogate for the same reason as E07.
Surrogate: action_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| action_id | key | INT IDENTITY | N | | | none |
| approval_request_id | FK (HAS_ACTION) | INT | N | | | none |
| action | simple | VARCHAR(9) | N | | IN ('Submitted','Approved','Rejected','Executed','Cancelled','Commented') | none |
| acted_by_user_id | FK (DECIDES) | INT | Y | | NULL only for system actions such as an expired request | none |
| acted_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| comment | simple | NVARCHAR(500) | Y | | NOT NULL when action IN ('Rejected','Commented') | none |

#### E42 ApprovalPolicy (supporting)

Purpose: the rule for each request type: from what amount approval is needed and which role decides.
Requirements: 9.a, 9.c, 9.e.
Type: strong.
Natural key: request_type. Surrogate: policy_id INT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| policy_id | key | INT IDENTITY | N | | | none |
| request_type | simple, natural key (UNIQUE) | VARCHAR(11) | N | | IN ('Discount','Transfer','Refund','Procurement') | none |
| threshold_amount | simple | DECIMAL(14,2) | Y | | >= 0; NULL means always required (Transfer, Refund) or per consultant limit (Discount) | none |
| approver_role_id | FK (APPROVER_ROLE) | INT | N | | | none |
| is_active | simple | BIT | N | 1 | | none |

Seed rows: Discount, threshold NULL (use the consultant's discount_limit_pct), approver Administrator. Transfer, NULL, Inventory Manager. Refund, NULL, Finance Officer. Procurement, 2,000,000, Finance Officer. The Administrator may decide any type (BR13).

#### E43 AuditLog (core)

Purpose: the audit trail of user actions and data changes on business tables.
Requirements: 5.f, 12, 13.c.
Type: strong.
Surrogate: audit_id BIGINT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| audit_id | key | BIGINT IDENTITY | N | | | none |
| table_name | simple | VARCHAR(60) | N | | | none |
| operation | simple | VARCHAR(12) | N | | IN ('INSERT','UPDATE','DELETE','LOGIN','LOGOUT','LOGIN_FAILED','DECISION') | none |
| key_value | simple | VARCHAR(100) | Y | | | none |
| old_values | simple | NVARCHAR(MAX) | Y | | ISJSON(old_values) = 1 | masked (sensitive columns written as masked text, never ciphertext or plaintext) |
| new_values | simple | NVARCHAR(MAX) | Y | | ISJSON(new_values) = 1 | masked |
| app_user_id | FK (PERFORMS) | INT | Y | | | none |
| db_login | simple | NVARCHAR(128) | N | SUSER_SNAME() | | none |
| host_name | simple | NVARCHAR(128) | Y | HOST_NAME() | | none |
| logged_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |

#### E44 TransactionLog (supporting)

Purpose: one row per stored procedure call with its outcome, written after any rollback so it survives.
Requirements: 7.e, 7.f, 12.
Type: strong.
Surrogate: log_id BIGINT IDENTITY.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| log_id | key | BIGINT IDENTITY | N | | | none |
| procedure_name | simple | NVARCHAR(128) | N | | | none |
| outcome | simple | VARCHAR(10) | N | | IN ('Committed','RolledBack') | none |
| error_number | simple | INT | Y | | NOT NULL exactly when outcome = 'RolledBack' | none |
| error_message | simple | NVARCHAR(2048) | Y | | | none |
| parameters | simple | NVARCHAR(1000) | Y | | ISJSON(parameters) = 1; no sensitive values | none |
| app_user_id | FK (RUNS) | INT | Y | | | none |
| started_at | simple | DATETIME2(3) | N | | | none |
| ended_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | >= started_at | none |
| duration_ms | derived | | | | ended_at minus started_at | none |

#### E45 EventOutbox (supporting)

Purpose: change events written by triggers for the backend to push to browsers (live stock, bay board, alerts).
Requirements: 15.f, 4.a, 3.f.
Type: strong. It has no foreign keys on purpose: aggregate_id is a soft reference, so an outbox insert can never fail or block because of the row it describes.
Surrogate: event_id BIGINT IDENTITY, which also gives the publishing order.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| event_id | key | BIGINT IDENTITY | N | | | none |
| event_type | simple | VARCHAR(40) | N | | IN ('StockChanged','VehicleStatusChanged','BayStatusChanged','InquiryCreated','InquiryStatusChanged','AlertRaised','ApprovalChanged') | none |
| aggregate_type | simple | VARCHAR(30) | N | | | none |
| aggregate_id | simple | BIGINT | N | | | none |
| branch_id | simple (soft reference) | INT | Y | | | none |
| payload | simple | NVARCHAR(2000) | N | | ISJSON(payload) = 1; no sensitive values | none |
| created_at | simple | DATETIME2(3) | N | SYSUTCDATETIME() | | none |
| published_at | simple | DATETIME2(3) | Y | | >= created_at | none |

#### E46 StatusTransition (supporting)

Purpose: the list of allowed status moves for every status machine in Section 5. Guard triggers reject any move not in this list.
Requirements: 1.f, 2.e, 13.b, 13.d.
Type: strong.
Key: (entity_name, from_status, to_status), a natural composite key. No surrogate: nothing references this table by key, and the natural key is short, stable and exactly what the trigger searches by. This is our example of where a natural key is the right choice.

| Attribute | Kind | Type | Null | Default | CHECK | Sensitivity |
|---|---|---|---|---|---|---|
| entity_name | key part | VARCHAR(20) | N | | IN ('Inquiry','SalesConsultant','Vehicle','Booking','ServiceJob','ApprovalRequest','VehicleTransfer','ProcurementOrder','TestDrive') | none |
| from_status | key part | VARCHAR(15) | N | | | none |
| to_status | key part | VARCHAR(15) | N | | <> from_status | none |
| performed_by | simple | VARCHAR(80) | N | | name of the procedure or trigger | none |

## 4. Relationships

The Main Conceptual ERD shows core relationships, including R110 PERFORMS. Pages 2 to 6 of the ERD give the complete conceptual relationships. Pages 7 to 11 give the corresponding logical model for the 50 core tables. The WebVerify bridge table belongs to a separate deployment.

We use the conceptual minimum to describe the business rule. A foreign key enforces parent existence when the link is present. A nonnullable foreign key makes the link mandatory for the referencing row. Uniqueness limits how many rows can reference the same key. These constraints allow the referenced row to have zero children. For example, R91 requires a ledger posting for each payment in the workflow. The nullable unique payment reference limits it to one, and `trg_Payment_PostLedger` creates the posting. R106 requires an approval for a transfer in the workflow. The nullable unique transfer reference limits it to one, and `usp_RequestTransfer` creates both rows in the same transaction.

The subclass PK/FKs enforce superclass existence and one row per subclass. The job title, vehicle condition and item type checks validate discriminator values on their own rows. The disjoint and total InventoryItem rule remains a conceptual rule across the three tables.

How to read (min,max): the pair written next to an entity says how many relationship instances one instance of that entity takes part in, at least and at most (Elmasri and Navathe). A min of 0 means partial participation, a min of 1 or more means total participation. "Id." marks an identifying relationship (double diamond). All relationships are binary except REVERSES, which is unary (recursive). We found no true ternary relationship: the candidate (consultant, inquiry, branch) is resolved into the entity ConsultantAssignment, because it has its own attributes and history.

| # | Relationship | Entity A (min,max) | Entity B (min,max) | Ratio | Justification | Rel. attributes | Id. |
|---|---|---|---|---|---|---|---|
| R01 | WORKS_AT | Employee (1,1) | Branch (1,N) | N:1 | Every employee works at exactly one branch; every branch has at least one employee. | | no |
| R02 | MANAGES | Employee (0,1) | Branch (0,1) | 1:1 | An employee manages at most one branch; a branch can be without a manager for a while. | | no |
| R03 | HAS_ACCOUNT | AppUser (1,1) | Employee (0,N) | N:1 | Every account belongs to exactly one employee; an employee may have no accounts or separate accounts for different roles (OQ2). | | no |
| R04 | HAS_ROLE | AppUser (1,1) | Role (0,N) | N:1 | Every user has exactly one role; a new role may have no users yet. | | no |
| R05 | GRANTS | Role (1,N) | Permission (1,N) | M:N | Every role holds at least one permission; every permission is given to at least one role (the Administrator holds all). | granted_at | no |
| R06 | IS_A (specialization) | SalesConsultant (1,1) | Employee (0,1) | 1:1 | Every consultant is exactly one employee; most employees are not consultants. Disjoint, partial. | | no |
| R07 | TRACKS_AVAILABILITY | SalesConsultant (0,N) | ConsultantStatusHistory (1,1) | 1:N | A new consultant has no changes yet; every history row is about exactly one consultant. | | no |
| R08 | CHANGED_BY (consultant status) | ConsultantStatusHistory (0,1) | AppUser (0,N) | N:1 | Automatic changes have no user; a user may cause many changes. | | no |
| R09 | PLACES | Customer (1,N) | Inquiry (1,1) | 1:N | We only record a customer when they make at least one inquiry; every inquiry is placed by exactly one customer. | | no |
| R10 | DIRECTED_TO | Inquiry (1,1) | Branch (0,N) | N:1 | Every inquiry names exactly one preferred branch; a warehouse receives none. | | no |
| R11 | INTERESTED_IN | Inquiry (0,1) | Variant (0,N) | N:1 | A service inquiry may name no variant; a new variant may have no inquiries yet. | | no |
| R12 | LOGS_STATUS | Inquiry (1,N) | InquiryStatusHistory (1,1) | 1:N | Every inquiry has at least its New row; every history row belongs to exactly one inquiry. | | no |
| R13 | CHANGED_BY (inquiry status) | InquiryStatusHistory (0,1) | AppUser (0,N) | N:1 | Trigger made changes may have no user; a user changes many statuses. | | no |
| R14 | RECEIVES | Inquiry (0,N) | ConsultantAssignment (1,1) | 1:N | A new or service inquiry has no assignment; a reassigned one has several; every assignment is for exactly one inquiry. | | no |
| R15 | HANDLES | SalesConsultant (0,N) | ConsultantAssignment (1,1) | 1:N | A new consultant has handled nothing; every assignment goes to exactly one consultant. | | no |
| R16 | ASSIGNED_BY | ConsultantAssignment (0,1) | AppUser (0,N) | N:1 | Automatic assignments have no assigning user; a manager may assign many. | | no |
| R17 | LEADS_TO | Inquiry (0,N) | TestDrive (1,1) | 1:N | Many inquiries never test drive, some drive twice; every test drive comes from exactly one inquiry. | | no |
| R18 | DRIVEN_IN | TestDrive (1,1) | Vehicle (0,N) | N:1 | Every test drive uses exactly one car; most cars are never test driven. | | no |
| R19 | CONDUCTS | SalesConsultant (0,N) | TestDrive (1,1) | 1:N | A consultant may conduct none; every test drive has exactly one consultant. | | no |
| R20 | VALUES | Customer (0,N) | TradeInValuation (1,1) | 1:N | Most customers trade in nothing; every valuation is for exactly one customer. | | no |
| R21 | VALUED_FOR | TradeInValuation (0,1) | Inquiry (0,N) | N:1 | A walk in valuation may have no inquiry; an inquiry may get several valuations. | | no |
| R22 | EVALUATES | Employee (0,N) | TradeInValuation (1,1) | 1:N | Most employees value nothing; every valuation is done by exactly one employee. | | no |
| R23 | VALUED_AS | TradeInValuation (0,1) | Variant (0,N) | N:1 | An old or imported car may match no variant in our catalogue. | | no |
| R24 | BECOMES | TradeInValuation (0,1) | Vehicle (0,1) | 1:1 | Only an accepted valuation becomes stock; only a TradeIn vehicle comes from a valuation. | | no |
| R25 | RESULTS_IN | Inquiry (0,N) | Booking (1,1) | 1:N | Most inquiries never book, and after a cancellation an inquiry can book again; every booking comes from exactly one inquiry. | | no |
| R26 | RESERVES | Booking (1,1) | Vehicle (0,N) | N:1 | Every booking reserves exactly one vehicle; over its life a car can be booked, released and booked again, but only one booking is active at a time (BR01). | | no |
| R27 | SELLS | SalesConsultant (0,N) | Booking (1,1) | 1:N | A consultant may have no bookings; every booking is credited to exactly one consultant. | | no |
| R28 | BOOKED_AT | Booking (1,1) | Branch (0,N) | N:1 | Every booking is recorded at exactly one selling branch; a warehouse has none. | | no |
| R29 | TRADES_IN | Booking (0,1) | TradeInValuation (0,1) | 1:1 | Most bookings have no trade in; a valuation is used by at most one booking. | | no |
| R30 | FULFILLED_BY | Booking (0,1) | Delivery (1,1) | 1:1 | A booking is delivered at most once and may be cancelled first; every delivery fulfils exactly one booking. | | no |
| R31 | HANDS_OVER | Employee (0,N) | Delivery (1,1) | 1:N | Every delivery is handed over by exactly one employee. | | no |
| R32 | PRODUCES | Make (1,N) | VehicleModel (1,1) | 1:N | We only list a make that has at least one model; every model belongs to exactly one make. | | no |
| R33 | OFFERED_AS | VehicleModel (1,N) | Variant (1,1) | 1:N | Every model is sold in at least one variant; every variant belongs to exactly one model. | | no |
| R34 | OF_VARIANT | Vehicle (1,1) | Variant (0,N) | N:1 | Every car is exactly one variant; a newly announced variant may have no cars yet. | | no |
| R35 | LOCATED_AT | Vehicle (1,1) | Branch (0,N) | N:1 | Every car is at exactly one branch at a time (the sending branch while in transit); a branch may hold none. | | no |
| R36 | IS_A (specialization) | UsedVehicleDetail (1,1) | Vehicle (0,1) | 1:1 | Every used detail row is exactly one vehicle; new cars have none. Partial. | | no |
| R37 | INSPECTS | Employee (0,N) | UsedVehicleDetail (1,1) | 1:N | Every used car is inspected by exactly one employee. | | no |
| R38 | STATUS_LOGGED | Vehicle (1,N) | VehicleStatusHistory (1,1) | 1:N | Every car has at least its first status row; every row is about exactly one car. | | no |
| R39 | LOGGED_AT_BRANCH | VehicleStatusHistory (1,1) | Branch (0,N) | N:1 | Every status row records exactly one branch. | | no |
| R40 | CHANGED_BY (vehicle status) | VehicleStatusHistory (0,1) | AppUser (0,N) | N:1 | Trigger made changes may have no user. | | no |
| R41 | MOVES | Vehicle (0,N) | VehicleTransfer (1,1) | 1:N | Most cars never move branch; every transfer moves exactly one car. | | no |
| R42 | SENDS | Branch (0,N) | VehicleTransfer (1,1) | 1:N | Every transfer leaves exactly one branch. | | no |
| R43 | RECEIVES_TRANSFER | Branch (0,N) | VehicleTransfer (1,1) | 1:N | Every transfer arrives at exactly one other branch. | | no |
| R44 | SERVES_BOOKING | VehicleTransfer (0,1) | Booking (0,N) | N:1 | A restocking transfer serves no booking; a booking may need a second transfer if the first is cancelled. | | no |
| R45 | IS_A (specialization) | InventoryItem (1,1) | Part or Accessory (1,1) | 1:1 | Every item is exactly one part or exactly one accessory. Disjoint, total. | | no |
| R46 | STOCKS | Branch (0,N) | InventoryItem (0,N) | M:N | A new branch starts empty; a new item may not be stocked anywhere yet. | qty_on_hand, qty_reserved, reorder_level, last_movement_at | no |
| R47 | RECORDS_MOVEMENT | InventoryItem (0,N) | StockMovement (1,1) | 1:N | Every movement is of exactly one item. | | no |
| R48 | MOVEMENT_AT | Branch (0,N) | StockMovement (1,1) | 1:N | Every movement happens at exactly one branch. | | no |
| R49 | TRANSFER_PEER | StockMovement (0,1) | Branch (0,N) | N:1 | Only transfer movements name the other branch. | | no |
| R50 | CONSUMED_BY | StockMovement (0,1) | ServiceJob (0,N) | N:1 | Only issue and return movements belong to a job; a labour only job has none. | | no |
| R51 | RECEIVED_UNDER | StockMovement (0,1) | ProcurementOrder (0,N) | N:1 | Only purchase movements belong to an order. | | no |
| R52 | SOLD_ON | StockMovement (0,1) | Invoice (0,N) | N:1 | Only counter sale movements belong to an invoice. | | no |
| R53 | PERFORMED_BY | StockMovement (0,1) | AppUser (0,N) | N:1 | Trigger made movements may have no user. | | no |
| R54 | RAISED_FOR | SystemAlert (1,1) | Branch (0,N) | N:1 | Every alert is for exactly one branch. | | no |
| R55 | ABOUT_ITEM | SystemAlert (0,1) | InventoryItem (0,N) | N:1 | Only low stock alerts name an item. | | no |
| R56 | ABOUT_VARIANT | SystemAlert (0,1) | Variant (0,N) | N:1 | Only low vehicle stock alerts name a variant. | | no |
| R57 | ABOUT_JOB | SystemAlert (0,1) | ServiceJob (0,N) | N:1 | Only overdue and escalation alerts name a job. | | no |
| R58 | ABOUT_INQUIRY | SystemAlert (0,1) | Inquiry (0,N) | N:1 | Only unassigned lead alerts name an inquiry. | | no |
| R59 | ACKNOWLEDGED_BY | SystemAlert (0,1) | AppUser (0,N) | N:1 | An open alert has no acknowledging user. | | no |
| R60 | SUPPLIES | Supplier (0,N) | InventoryItem (0,1) | 1:N | An item has at most one preferred supplier; a transporter supplies no items. | | no |
| R61 | SUPPLIED_BY | Vehicle (0,1) | Supplier (0,N) | N:1 | Opening stock and trade ins have no supplier. | | no |
| R62 | PLACED_WITH | ProcurementOrder (1,1) | Supplier (0,N) | N:1 | Every order goes to exactly one supplier. | | no |
| R63 | ORDERED_FOR | ProcurementOrder (1,1) | Branch (0,N) | N:1 | Every order is received at exactly one branch. | | no |
| R64 | CREATED_BY (order) | ProcurementOrder (1,1) | AppUser (0,N) | N:1 | Every order is created by exactly one user. | | no |
| R65 | CONTAINS | ProcurementOrder (1,N) | ProcurementOrderLine (1,1) | 1:N | Every order has at least one line; every line belongs to exactly one order. | | yes |
| R66 | ORDERS_ITEM | ProcurementOrderLine (0,1) | InventoryItem (0,N) | N:1 | A vehicle line names no item. | | no |
| R67 | ORDERS_VARIANT | ProcurementOrderLine (0,1) | Variant (0,N) | N:1 | A parts line names no variant. | | no |
| R68 | RECEIVED_AS | Vehicle (0,1) | ProcurementOrder (0,N) | N:1 | Opening stock and trade ins came with no order; a parts order brings no cars. | | no |
| R69 | HOUSES | Branch (0,1) | Workshop (1,1) | 1:1 | A branch has at most one workshop and a warehouse has none; every workshop is inside exactly one branch. | | no |
| R70 | MANAGES_WORKSHOP | Employee (0,1) | Workshop (0,1) | 1:1 | A workshop can be without a manager for a while. | | no |
| R71 | HAS_BAY | Workshop (1,N) | ServiceBay (1,1) | 1:N | Every workshop has at least one bay; every bay belongs to exactly one workshop. | | yes |
| R72 | OWNS | Customer (0,N) | CustomerVehicle (1,1) | 1:N | Most buyers never come back for service; every serviced car has exactly one owner on record. | | no |
| R73 | IS_RECORD_OF | CustomerVehicle (0,1) | Vehicle (0,1) | 1:1 | An outside car is not in our stock; a car we sold is registered for service at most once. | | no |
| R74 | SERVICED_AS | CustomerVehicle (0,1) | Variant (0,N) | N:1 | Only outside cars name a variant directly. | | no |
| R75 | SERVICES | ServiceJob (1,1) | CustomerVehicle (1,N) | N:1 | Every job is on exactly one car; we register a car only when its first job opens. | | no |
| R76 | PERFORMED_AT | ServiceJob (1,1) | Workshop (0,N) | N:1 | Every job is at exactly one workshop at a time (escalation may move it). | | no |
| R77 | OCCUPIES | ServiceJob (0,1) | ServiceBay (0,N) | N:1 | A queued job has no bay; a bay holds many jobs over time but only one active job (BR22). | | no |
| R78 | BOOKED_FROM | ServiceJob (0,1) | Inquiry (0,1) | 1:1 | A walk in job has no inquiry; a service inquiry opens at most one job. | | no |
| R79 | ADVISES | Employee (0,N) | ServiceJob (0,1) | 1:N | A job may not have an advisor yet. | | no |
| R80 | USES | ServiceJob (0,N) | Part (0,N) | M:N | A labour only job uses no parts; a part may never be used. | qty_issued, qty_consumed, qty_returned, unit_price, is_warranty_claim, issued_at, issued_by_user_id | no |
| R81 | ISSUED_ON | Invoice (0,1) | Booking (0,1) | 1:1 | A service invoice is on no booking; a booking gets its invoice at the first payment. | | no |
| R82 | BILLED_ON | Invoice (0,1) | ServiceJob (0,1) | 1:1 | A sale invoice is on no job; a job gets its invoice on completion. Exactly one of R81 and R82 holds for each invoice. | | no |
| R83 | INVOICED_AT | Invoice (1,1) | Branch (0,N) | N:1 | Every invoice is issued at exactly one branch. | | no |
| R84 | ISSUED_BY | Invoice (1,1) | AppUser (0,N) | N:1 | Every invoice is issued by exactly one user. | | no |
| R85 | ITEMISES | Invoice (1,N) | InvoiceLine (1,1) | 1:N | Every invoice has at least one line; every line belongs to exactly one invoice. | | yes |
| R86 | LINE_FOR_VEHICLE | InvoiceLine (0,1) | Vehicle (0,N) | N:1 | Only vehicle lines name a car. | | no |
| R87 | LINE_FOR_ITEM | InvoiceLine (0,1) | InventoryItem (0,N) | N:1 | Only part and accessory lines name an item. | | no |
| R88 | SETTLES | Payment (1,1) | Invoice (0,N) | N:1 | Every payment settles exactly one invoice; an invoice may still be unpaid. | | no |
| R89 | RECEIVED_BY | Payment (1,1) | AppUser (0,N) | N:1 | Every payment is received by exactly one user. | | no |
| R90 | REFUND_AUTHORISED_BY | Payment (0,1) | ApprovalRequest (0,1) | 1:1 | Only a refund payment points to an approval; an approved refund request pays out once. | | no |
| R91 | POSTS | Payment (1,1) | FinancialTransaction (0,1) | 1:1 | Every payment posts exactly one ledger row; most ledger rows (expenses, procurement) come from no payment. | | no |
| R92 | CHARGED_TO | FinancialTransaction (1,1) | Branch (0,N) | N:1 | Every ledger row belongs to exactly one branch. | | no |
| R93 | FOR_ORDER | FinancialTransaction (0,1) | ProcurementOrder (0,N) | N:1 | Only procurement rows name an order. | | no |
| R94 | FOR_JOB | FinancialTransaction (0,1) | ServiceJob (0,N) | N:1 | Only workshop cost rows name a job. | | no |
| R95 | FOR_TRANSFER | FinancialTransaction (0,1) | VehicleTransfer (0,1) | 1:1 | Only transport rows name a transfer; a transfer is costed at most once. | | no |
| R96 | PAYS_COMMISSION | FinancialTransaction (0,1) | Employee (0,N) | N:1 | Only commission rows name an employee. | | no |
| R97 | REVERSES (recursive) | FinancialTransaction as reversal (0,1) | FinancialTransaction as original (0,1) | 1:1 | A reversal cancels exactly one original; an original is reversed at most once. | | no |
| R98 | POSTED_BY | FinancialTransaction (0,1) | AppUser (0,N) | N:1 | Trigger posted rows may have no user. | | no |
| R99 | BUDGETED | Branch (0,N) | BranchBudget (1,1) | 1:N | A new branch may have no budget yet; every budget line is for exactly one branch. | | no |
| R100 | SET_BY | BranchBudget (1,1) | AppUser (0,N) | N:1 | Every budget line is set by exactly one user. | | no |
| R101 | REQUESTS | AppUser (0,N) | ApprovalRequest (1,1) | 1:N | Every request is raised by exactly one user. | | no |
| R102 | RAISED_AT | ApprovalRequest (1,1) | Branch (0,N) | N:1 | Every request belongs to exactly one branch, which decides budget and routing. | | no |
| R103 | GOVERNED_BY | ApprovalRequest (1,1) | ApprovalPolicy (0,N) | N:1 | Every request follows exactly one policy. | | no |
| R104 | APPROVER_ROLE | ApprovalPolicy (1,1) | Role (0,N) | N:1 | Every policy names exactly one deciding role. | | no |
| R105 | CONCERNS_BOOKING | ApprovalRequest (0,1) | Booking (0,N) | N:1 | Discount and refund requests name a booking; a booking may have a discount request and later a refund request. | | no |
| R106 | CONCERNS_TRANSFER | ApprovalRequest (0,1) | VehicleTransfer (1,1) | 1:1 | Every transfer has exactly one approval request (BR08). | | no |
| R107 | CONCERNS_ORDER | ApprovalRequest (0,1) | ProcurementOrder (0,1) | 1:1 | Only orders above the threshold have a request. | | no |
| R108 | HAS_ACTION | ApprovalRequest (1,N) | ApprovalAction (1,1) | 1:N | Every request has at least its Submitted action; every action belongs to exactly one request. | | no |
| R109 | DECIDES | ApprovalAction (0,1) | AppUser (0,N) | N:1 | System actions have no user; a user takes many actions. | | no |
| R110 | PERFORMS | AuditLog (0,1) | AppUser (0,N) | N:1 | Rows written by jobs or direct SSMS work have no app user. | | no |
| R111 | RUNS | TransactionLog (0,1) | AppUser (0,N) | N:1 | Scheduled procedures run without an app user. | | no |

EventOutbox and StatusTransition take part in no relationship, on purpose. EventOutbox holds soft references so that publishing never blocks a business transaction. Status guards match StatusTransition by its composite key values (entity_name, from_status, to_status) without a foreign key.

## 5. Status machines

Every allowed move below is one row in StatusTransition. A guard trigger per table (trg_Inquiry_StatusGuard, trg_SalesConsultant_StatusGuard, trg_Vehicle_StatusGuard, trg_Booking_StatusGuard, trg_ServiceJob_StatusGuard, trg_ApprovalRequest_StatusGuard, trg_VehicleTransfer_StatusGuard, trg_ProcurementOrder_StatusGuard, trg_TestDrive_StatusGuard) joins inserted and deleted to StatusTransition and rolls back the statement with THROW 50xxx if any row makes a move that is not listed. "(start)" means the status a new row is inserted with. A status that has no outgoing row is terminal.

### 5.1 Inquiry

New, Contacted, TestDrive, Negotiation, Booked, Delivered, Lost. Terminal: Delivered, Lost.

| From | To | Performed by |
|---|---|---|
| (start) | New | usp_CreateInquiry |
| New | Contacted | usp_UpdateInquiryStatus, which also sets first_contact_at |
| Contacted | TestDrive | usp_ScheduleTestDrive |
| Contacted | Negotiation | usp_UpdateInquiryStatus |
| TestDrive | Negotiation | usp_CompleteTestDrive |
| Contacted, TestDrive, Negotiation | Booked | usp_BookVehicle (sales), usp_OpenServiceJob (service inquiry, from Contacted) |
| Booked | Negotiation | trg_Booking_ReleaseVehicle, when the booking is cancelled, so the customer can choose another car |
| Booked | Delivered | trg_Delivery_Propagate (sales), usp_CloseServiceJob (service) |
| New, Contacted, TestDrive, Negotiation | Lost | usp_UpdateInquiryStatus with a lost_reason |

Every change writes InquiryStatusHistory through trg_Inquiry_StatusHistory. When an inquiry reaches Delivered or Lost, trg_Inquiry_CloseAssignment closes its open ConsultantAssignment with the matching outcome. A service inquiry never visits TestDrive or Negotiation.

### 5.2 SalesConsultant availability

Available, Assigned, Busy, Completed. No terminal state.

| From | To | Performed by |
|---|---|---|
| (start) | Available | consultant row created by an Administrator |
| Available, Completed | Assigned | trg_Assignment_ConsultantStatus, on a new ConsultantAssignment |
| Assigned | Busy | trg_Assignment_ConsultantStatus when open leads reach max_open_leads; usp_StartTestDrive when a test drive starts |
| Busy | Assigned | usp_CompleteTestDrive, or trg_Assignment_ConsultantStatus when an assignment closes and open leads drop below max_open_leads |
| Assigned, Busy | Completed | trg_Assignment_ConsultantStatus when the last open assignment closes (Delivered or Lost) |
| Completed | Available | usp_SetConsultantAvailable, called by the consultant, or the scheduled usp_ReleaseIdleConsultants after 30 minutes in Completed |

Meaning of each state: Available, no open leads; Assigned, has open leads and room for more; Busy, at capacity or with a customer on a test drive; Completed, just closed their last lead and is wrapping up paperwork. usp_AssignConsultant treats Completed like Available, so Completed never blocks a hot lead. trg_SalesConsultant_StatusHistory writes ConsultantStatusHistory.

### 5.3 Vehicle

Available, Reserved, InTransit, Sold, Delivered. Terminal: Delivered (a delivered car that comes back is a CustomerVehicle, or a new trade in).

| From | To | Performed by |
|---|---|---|
| (start) | Available | usp_ReceiveProcurement (new stock), usp_AcceptTradeIn (trade in), opening stock load |
| Available | Reserved | trg_Booking_ReserveVehicle, on the Booking insert made by usp_BookVehicle |
| Reserved | Available | trg_Booking_ReleaseVehicle, when the booking becomes Cancelled (usp_CancelBooking, usp_ExpireBookings, or usp_ExecuteApproval for a refund) |
| Available | InTransit | usp_DispatchTransfer, restocking transfer |
| InTransit | Available | usp_ReceiveTransfer, when no active booking is waiting; current_branch_id becomes to_branch_id |
| Reserved | InTransit | usp_DispatchTransfer, booked car moving to the selling branch |
| InTransit | Reserved | usp_ReceiveTransfer, when the transfer's booking is still active |
| Reserved | Sold | usp_RecordPayment, in the same transaction that makes the booking fully paid (see 5.4); or usp_ExecuteApproval when a discount approval completes on a booking whose payments already reach net_payable |
| Sold | Delivered | trg_Delivery_Propagate, which fires only on the Delivery insert made by usp_DeliverVehicle |
| Sold | Available | trg_Booking_ReleaseVehicle, after usp_ExecuteApproval executes an approved refund that cancels a fully paid booking |

InTransit never goes straight to Sold: a car must arrive before it is sold. If a booking is cancelled while its car is in transit, the car stays InTransit and becomes Available on receipt. trg_Vehicle_StatusHistory writes VehicleStatusHistory, and trg_Vehicle_LowStockAlert checks BR26 after every move out of Available.

### 5.4 Booking

Pending, Confirmed, Delivered, Cancelled. Active means Pending or Confirmed. Terminal: Delivered, Cancelled.

Exactly when Reserved becomes Sold: usp_RecordPayment inserts the payment, then recomputes amount_paid for the booking. If amount_paid reaches net_payable (agreed_price minus discount_amount minus trade_in_credit), or the payment is a LeaseDisbursement, and the booking is Confirmed or can be confirmed now, the procedure sets Booking.fully_paid_at and moves the Vehicle from Reserved to Sold in the same transaction. A disbursement that would leave a balance is rejected (OQ12), so both cases mean the booking is fully paid.

| From | To | Performed by |
|---|---|---|
| (start) | Pending | usp_BookVehicle |
| Pending | Confirmed | usp_RecordPayment when amount_paid reaches the minimum advance (BR33) and either the discount is within the consultant's limit or its Discount request is Executed; or usp_ExecuteApproval (Discount) when the advance was already paid |
| Confirmed | Confirmed, fully_paid_at set | usp_RecordPayment as described above. If one payment covers everything, Pending goes to Confirmed and fully paid in one call. |
| Confirmed | Delivered | trg_Delivery_Propagate on the Delivery insert made by usp_DeliverVehicle, which first checks fully_paid_at is set |
| Pending | Cancelled | usp_CancelBooking when nothing has been paid (reasons CustomerRequest, DiscountRejected, FinancingRejected, Other); usp_ExpireBookings when no advance arrived within 72 hours (reason Expired) |
| Pending, Confirmed | Cancelled | usp_ExecuteApproval (Refund) when money had been paid |

trg_Booking_DiscountGuard rejects any move to Confirmed when the discount is above the consultant's limit and no Executed Discount request exists for the booking (BR07).

### 5.5 ServiceJob

Queued, InProgress, WaitingParts, Completed, Closed, Cancelled. Terminal: Closed, Cancelled. escalation_level (0 to 3) is separate from status (BR23).

| From | To | Performed by |
|---|---|---|
| (start) | Queued | usp_OpenServiceJob when no bay is free |
| (start) | InProgress | usp_OpenServiceJob when it finds a free bay |
| Queued | InProgress | usp_CompleteServiceJob, which pulls the next queued job into the bay it frees; usp_EscalateOverdueJobs when it moves a job to a workshop with a free bay |
| InProgress | WaitingParts | usp_UpdateServiceJobStatus when a needed part is out of stock |
| WaitingParts | InProgress | usp_UpdateServiceJobStatus when the part arrives |
| InProgress | Completed | usp_CompleteServiceJob, which frees the bay and creates the service invoice |
| Completed | Closed | usp_RecordPayment when the service invoice becomes Paid; usp_CompleteServiceJob directly when the invoice total is zero (pure warranty job) |
| Queued, InProgress, WaitingParts | Cancelled | usp_CancelServiceJob |

trg_ServiceJob_BayStatus sets ServiceBay.bay_status to Occupied when a job enters InProgress and back to Free when it leaves InProgress or WaitingParts. When the job closes, usp_CloseServiceJob moves a linked service inquiry from Booked to Delivered.

### 5.6 ApprovalRequest

Pending, Approved, Rejected, Executed, Cancelled. Terminal: Rejected, Executed, Cancelled.

| From | To | Performed by |
|---|---|---|
| (start) | Pending | usp_RequestDiscount, usp_RequestTransfer, usp_RequestRefund, usp_RequestProcurement, each writing a Submitted ApprovalAction |
| Pending | Approved | usp_DecideApproval |
| Pending | Rejected | usp_DecideApproval, with a comment |
| Pending | Cancelled | usp_CancelApproval, by the requester |
| Approved | Executed | usp_ExecuteApproval. For Discount, Refund and Procurement it runs inside usp_DecideApproval in the same transaction, so a failed execution rolls the decision back and the request stays Pending. For Transfer it runs inside usp_DispatchTransfer, because the physical move happens later. |
| Approved | Cancelled | usp_CancelTransfer or usp_CancelBooking, when the target is cancelled before execution |

Every move writes one ApprovalAction row. trg_ApprovalAction_NoSelfApproval protects BR12.

### 5.7 VehicleTransfer

Requested, Approved, Rejected, Dispatched, Received, Cancelled. Terminal: Rejected, Received, Cancelled.

| From | To | Performed by |
|---|---|---|
| (start) | Requested | usp_RequestTransfer, which creates the Transfer ApprovalRequest in the same transaction |
| Requested | Approved | usp_DecideApproval |
| Requested | Rejected | usp_DecideApproval |
| Requested, Approved | Cancelled | usp_CancelTransfer |
| Approved | Dispatched | usp_DispatchTransfer: vehicle to InTransit, request to Executed, transport cost posted to the ledger |
| Dispatched | Received | usp_ReceiveTransfer: current_branch_id set to to_branch_id, vehicle to Available or Reserved |

### 5.8 ProcurementOrder

Draft, PendingApproval, Approved, Rejected, Ordered, Received, Cancelled. Terminal: Rejected, Received, Cancelled.

| From | To | Performed by |
|---|---|---|
| (start) | Draft | usp_CreateProcurementOrder |
| Draft | Ordered | usp_PlaceProcurementOrder when total_amount is at or below the threshold |
| Draft | PendingApproval | usp_RequestProcurement when total_amount is above the threshold |
| PendingApproval | Approved, Rejected | usp_DecideApproval |
| Approved | Ordered | usp_ExecuteApproval |
| Ordered | Received | usp_ReceiveProcurement, which writes Purchase stock movements or new Vehicle rows |
| Draft, PendingApproval, Approved | Cancelled | usp_CancelProcurementOrder |

### 5.9 TestDrive

| From | To | Performed by |
|---|---|---|
| (start) | Scheduled | usp_ScheduleTestDrive |
| Scheduled | InProgress | usp_StartTestDrive |
| InProgress | Completed | usp_CompleteTestDrive |
| Scheduled | NoShow, Cancelled | usp_UpdateTestDrive |

## 6. Business rules

How we choose the layer. A rule that only looks at one row is a CHECK constraint, because the engine enforces it for every client, including SSMS. A rule about uniqueness is a UNIQUE constraint or a filtered unique index for the same reason. A rule that needs other rows or other tables is a trigger when it must hold no matter who writes the data, and a procedure when it needs inputs that only exist during the business action (the logged in user, a choice, a calculation that chooses between rows). The application only does checks for user experience, never as the only guard.

Rule numbers are stable identifiers that other documents cite, so the rules below are grouped by subject area rather than printed in number order. Index:

| Rule | Short name | Layer |
|---|---|---|
| BR01 | One active booking per vehicle | filtered UNIQUE index, procedure lock |
| BR02 | No booking of a vehicle that is not Available | trigger |
| BR03 | Status moves follow the status machines | trigger and lookup |
| BR04 | Booking needs a customer CNIC | procedure |
| BR05 | No negative parts stock | trigger, CHECK as safety net |
| BR06 | Consumed plus returned within issued | CHECK |
| BR07 | Discount above limit needs approval | procedure and trigger |
| BR08 | Every vehicle transfer needs approval | procedure and lookup |
| BR09 | Every refund needs approval | CHECK and trigger |
| BR10 | Large procurement needs approval | procedure |
| BR11 | Execution only after approval | procedure with lock |
| BR12 | No self approval | trigger and procedure |
| BR13 | Only the right role decides | procedure and grants |
| BR14 | One pending request per target | filtered UNIQUE index |
| BR15 | Rejection needs a reason | CHECK |
| BR16 | Lead priority Hot, Warm, Cold | function and procedure |
| BR17 | Hourly lead priority refresh | scheduled procedure |
| BR18 | Automatic consultant assignment | procedure with READPAST |
| BR19 | One open assignment per inquiry | filtered UNIQUE index |
| BR20 | Consultant status follows assignments | trigger |
| BR21 | Workshop assignment by free bay and load | procedure |
| BR22 | One active job per bay | filtered UNIQUE index |
| BR23 | Escalation levels 1 to 3 | scheduled procedure |
| BR24 | Warranty job eligibility | procedure |
| BR25 | Low stock alert for parts and accessories | trigger |
| BR26 | Low stock alert for popular variants | trigger |
| BR27 | Branch budget limits | trigger and procedure |
| BR28 | Ledger is append only | trigger and DENY |
| BR29 | Every payment posts one ledger row | trigger |
| BR30 | Refunds within amount paid | trigger |
| BR31 | When a booking becomes fully paid and the car Sold | procedure |
| BR32 | Delivery only when fully paid | procedure and trigger |
| BR33 | Minimum advance | procedure |
| BR34 | Pending bookings expire after 72 hours | scheduled procedure |
| BR35 | No overpayment | procedure |
| BR36 | Parts transfers written as a pair | procedure |
| BR37 | Password hashing and lockout | backend and procedure |
| BR38 | Every data change audited | trigger |
| BR39 | Procedure outcome logged after rollback | procedure |
| BR40 | Every ledger row audited | trigger |
| BR41 | Sensitive input validated before encryption | procedure and UNIQUE |
| BR42 | Sensitive columns hidden by role | views and DENY |
| BR43 | Row level sanity checks | CHECK |

### Sales and booking

**BR01 One active booking per vehicle.** A vehicle can have at most one booking with status Pending or Confirmed.
Enforced: filtered unique index UX_Booking_ActiveVehicle on Booking(vehicle_id) where status is Pending or Confirmed; usp_BookVehicle also reads the vehicle row WITH (UPDLOCK, HOLDLOCK) before inserting.
Why: the lock makes a second concurrent booking wait and then fail with a clear business error. The index is the last line of defence that holds even for a direct INSERT in SSMS or a bug in the procedure.

**BR02 No booking or sale of a vehicle that is not Available.** A booking may only be created for a vehicle that is Available (or Reserved by this same booking moving through its own flow). Booking a Reserved, InTransit, Sold or Delivered vehicle is rejected.
Enforced: trg_Booking_BlockDoubleSale, set as the first AFTER INSERT trigger on Booking with sp_settriggerorder; trg_Vehicle_StatusGuard rejects any illegal vehicle move.
Why: it needs the Vehicle table, so a CHECK cannot do it, and it must hold whatever code path inserts the booking. It is also a rubric trigger.

**BR03 Status moves follow the status machines.** Every status column can only move along a row in StatusTransition.
Enforced: one guard trigger per table (Section 5).
Why: the allowed moves are data in one lookup, so the same trigger pattern serves every table and the moves can be shown in the viva as rows.

**BR04 A booking needs a known customer CNIC.** usp_BookVehicle rejects a booking when the inquiry's customer has no cnic_hash.
Enforced: procedure.
Why: an inquiry may legitimately exist without a CNIC, so the column must stay nullable; the rule only applies at the moment of booking.

**BR07 Discount above the consultant's limit needs approval before confirmation.** If discount_amount / agreed_price x 100 is greater than the discount_limit_pct of the booking's consultant, usp_BookVehicle creates the booking as Pending and creates a Discount ApprovalRequest. The booking cannot become Confirmed until that request is Executed. If it is Rejected, the consultant either lowers the discount to the limit (usp_UpdateBookingDiscount) or cancels with reason DiscountRejected.
Enforced: usp_BookVehicle and usp_RecordPayment check it; trg_Booking_DiscountGuard rejects any update to Confirmed that breaks it.
Why: the procedures give a friendly path. The trigger is needed because the rule compares two tables (Booking and SalesConsultant, plus ApprovalRequest), and a manual UPDATE must not be able to skip approval.

**BR31 When a booking becomes fully paid and the vehicle Sold.** See 5.4. usp_RecordPayment sets fully_paid_at and moves the vehicle Reserved to Sold in the same transaction when amount_paid reaches net_payable, or when a LeaseDisbursement is recorded. Delivered is reached only through usp_DeliverVehicle.
Enforced: procedure; trg_Vehicle_StatusGuard rejects Reserved to Sold if the booking is not fully paid.
Why: the decision depends on a sum over payments and must happen atomically with the payment insert, which is the transaction the rubric asks us to demonstrate.

**BR32 Delivery only when fully paid.** A Delivery row can be inserted only for a Confirmed booking with fully_paid_at set, and only through usp_DeliverVehicle.
Enforced: usp_DeliverVehicle checks it; trg_Delivery_Propagate checks it again and then sets Vehicle Delivered, Booking Delivered and Inquiry Delivered; no role has INSERT permission on Delivery.
Why: delivery changes four tables. Doing the propagation in a trigger means it cannot be half done.

**BR33 Minimum advance.** A booking is confirmed only after an advance of at least the greater of PKR 100,000 and 5 percent of net_payable.
Enforced: usp_RecordPayment.
Why: it is a calculation at payment time.

**BR34 Pending bookings expire.** A Pending booking with no payment after 72 hours is cancelled with reason Expired, which releases the vehicle.
Enforced: scheduled usp_ExpireBookings (SQL Agent job, or the backend scheduler when SQL Agent is not available).
Why: time based rules need a scheduler; no trigger fires on the passage of time.

**BR35 No overpayment.** A payment other than a refund cannot make amount_paid exceed net_payable for a booking, or total_amount for a service invoice.
Enforced: usp_RecordPayment.
Why: needs a sum over earlier payments.

### Inventory and stock

**BR05 Parts and accessory stock never goes negative.** No movement may make qty_on_hand negative, or make qty_reserved larger than qty_on_hand.
Enforced: trg_StockMovement_Apply and trg_ServiceJobPart_IssueStock join inserted to BranchStock, compute the resulting available quantity for each (branch, item), and if any result is below zero they THROW 50xxx with a message naming the item, the branch, the available quantity and the requested quantity, before they apply the change. BranchStock also has CHECK (qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand).
Why: the trigger is where the change starts, so it gives the clear business error. The CHECK is the safety net for any write that bypasses the triggers. A trigger on BranchStock itself would never see the bad row, because the CHECK on BranchStock fails first (change C12).

**BR06 Issued vs consumed parts.** For each (job, part), qty_consumed + qty_returned <= qty_issued.
Enforced: CHECK on the USES relationship table (ServiceJobPart).
Why: all three numbers are in one row.

**BR25 Low stock alert for parts and accessories.** When qty_on_hand minus qty_reserved at a branch falls to or below that row's reorder_level, a LowStock SystemAlert is raised for that branch and item. Severity is Critical when the item is_popular or when available quantity is zero, Warning otherwise. Only one open LowStock alert may exist per (branch, item); the alert is acknowledged automatically when stock rises above reorder_level again.
Enforced: trg_BranchStock_LowAlert (AFTER UPDATE on BranchStock); filtered unique index on SystemAlert for open alerts.
Why: it must react to every stock change whatever caused it, which is exactly what an AFTER trigger on the running total does.

**BR26 Low vehicle stock for popular variants.** When the number of Available vehicles of a variant at a showroom branch falls below Variant.min_branch_stock and the variant is_popular, a LowVehicleStock alert is raised. One open alert per (branch, variant). The alert closes automatically when the count returns to the threshold.
Enforced: trg_Vehicle_LowStockAlert.
Why: same reason as BR25.

**BR08 Every vehicle transfer needs approval.** A VehicleTransfer is created as Requested together with a Transfer ApprovalRequest. It can only be dispatched after the request is Approved, and dispatching marks the request Executed.
Enforced: usp_RequestTransfer and usp_DispatchTransfer; StatusTransition has no Requested to Dispatched row.
Why: the requirement names transfers as a critical action, and the status lookup makes skipping approval impossible even by direct UPDATE.

**BR36 Stock transfers of parts.** A parts transfer is one TransferOut movement at the sending branch and one TransferIn at the receiving branch with the same transfer_ref, written in one transaction. Parts transfers do not need approval (OQ11).
Enforced: usp_TransferStock.
Why: two rows must be written together, which is a procedure's job.

### Consultants and leads

**BR16 Lead priority.** Every sales inquiry gets a lead_score from 0 to 100, the sum of five parts:

| Factor | Points |
|---|---|
| Inquiry type | Purchase 30, TestDrive 25, TradeIn 20, Service 5 |
| Channel | WalkIn 20, CallCentre 15, Website 10, MobileApp 10 |
| Financing | Cash 15, BankLease with lease_preapproved 15, BankLease not preapproved 10, Installment 10, Undecided 0 |
| Budget fit | budget_pkr at or above the variant's list_price 20, from 90 percent of list_price 10, lower or not given 0 |
| Recency | under 24 hours since inquiry_at 15, under 72 hours 8, under 7 days 3, older 0 |

Priority: Hot from 70, Warm from 40 to 69, Cold below 40. A walk in cash buyer with budget for the car scores 30 + 20 + 15 + 20 + 15 = 100. A website test drive request with no budget scores 25 + 10 + 0 + 0 + 15 = 50, Warm.
Enforced: fn_LeadScore computes it; usp_CreateInquiry stores it at insert.
Why: it needs the variant's price and the current time, and it must be stored so the lead queue can be indexed (Section 3, E09).

**BR17 Lead priority refresh.** Recency decays, so the stored score goes stale. usp_RefreshLeadPriority recomputes lead_score and priority every hour for open inquiries younger than 8 days, in one set based UPDATE.
Enforced: scheduled procedure.
Why: time based; the alternative of computing on read would remove the index benefit.

**BR18 Automatic consultant assignment.** usp_AssignConsultant takes open sales inquiries without an open assignment in this order: Hot before Warm before Cold, then oldest inquiry_at first. For each, it picks one consultant who:
1. works at the inquiry's preferred branch and is active,
2. has availability_status Available, Completed, or Assigned with open_lead_count below max_open_leads,
3. preferring a matching specialization: Financing when payment_preference is BankLease or Installment; Commercial when the variant's segment is Commercial; UsedCars for used or trade in interest; NewCars otherwise,
4. then the fewest open leads,
5. then the oldest last_assigned_at (round robin).
If no consultant qualifies, the inquiry stays unassigned and a LeadUnassigned alert is raised for the branch. Service inquiries are never assigned to consultants (BR21 handles them).
Enforced: procedure, reading SalesConsultant WITH (UPDLOCK, READPAST, ROWLOCK).
Why: it is a choice between rows. READPAST lets two assigners running at once skip a consultant row the other has locked instead of both choosing the same person.

**BR19 One open assignment per inquiry.** At most one ConsultantAssignment with ended_at NULL per inquiry.
Enforced: filtered unique index on ConsultantAssignment(inquiry_id) where ended_at IS NULL.
Why: a uniqueness rule over a subset of rows.

**BR20 Consultant status follows assignments.** Consultant status changes exactly as in 5.2 when assignments open and close.
Enforced: trg_Assignment_ConsultantStatus.
Why: the rubric asks for consultant status change by trigger, and it must stay correct even when an Administrator reassigns a lead by hand.

### Workshop

**BR21 Workshop assignment by free bay and load.** usp_OpenServiceJob chooses the workshop for a new job:
1. candidates are active workshops in the same city as the customer's preferred branch,
2. a workshop with at least one Free bay of a suitable type comes first,
3. among those, the lowest load_ratio (active jobs divided by usable bays),
4. ties go to the workshop of the preferred branch.
If none has a free bay, the job is Queued at the candidate with the shortest queue. Urgent and Warranty jobs go to the front of the queue (ordered by priority, then opened_at).
Enforced: procedure, locking the chosen bay row WITH (UPDLOCK, READPAST).
Why: it is a choice between rows with a lock, like BR18.

**BR22 One active job per bay.** At most one ServiceJob with status InProgress or WaitingParts per (workshop_id, bay_no).
Enforced: filtered unique index.
Why: a uniqueness rule over a subset of rows; it protects against two procedures filling the same bay.

**BR23 Escalation of overdue and urgent jobs.** usp_EscalateOverdueJobs runs every 15 minutes:
- level 1: an open job is past promised_at. Raise JobOverdue for the workshop manager.
- level 2: overdue by 4 hours or more, or an Urgent job still Queued after 1 hour. Try to move a Queued job to another workshop in the same city with a free bay (load balancing). Raise JobEscalated.
- level 3: overdue by 24 hours or more. Raise a Critical JobEscalated alert for the Administrator.
The level only goes up, and escalated_at records the latest change.
Enforced: scheduled procedure.
Why: time based.

**BR24 Warranty jobs.** A job of type Warranty is only allowed for a CustomerVehicle whose warranty_expires_on is on or after the opening date. Parts on a warranty job are billed to the customer at zero (is_warranty_claim = 1) and posted to the ledger as WorkshopCost.
Enforced: usp_OpenServiceJob and usp_IssuePart.
Why: needs the CustomerVehicle row and the current date.

### Finance

**BR09 Every booking refund needs approval.** A Payment of type Refund must carry an approval_request_id, and that request must be of type Refund, for the same booking as the invoice, and Approved.
Enforced: CHECK on Payment (approval_request_id NOT NULL exactly when payment_type is Refund); trg_Payment_RefundGuard for the cross table part; usp_ExecuteApproval is the only procedure that inserts refunds.
Why: the presence of the link is a single row fact (CHECK). The status and type of the linked request live in another table (trigger).

**BR10 Large procurement needs approval.** A procurement order whose total is above the Procurement threshold in ApprovalPolicy (PKR 2,000,000) must go Draft, PendingApproval, Approved, Ordered. At or below the threshold it may go straight from Draft to Ordered.
Enforced: usp_PlaceProcurementOrder rejects a direct order above the threshold; usp_RequestProcurement creates the request.
Why: it needs the sum of the lines and the current policy row.

For procurement receiving, we record one order line per operation. A partial receipt keeps the order Ordered. The last receipt sets Received and records the receipt time. A Purchase movement increases branch parts stock through the existing stock trigger. An ordered vehicle is entered individually with its own chassis and engine numbers and its ordered variant. The existing vehicle trigger records its opening status. We post one procurement amount for the completed order. We preserve a matching prior posting and require Finance review for a conflicting one. The database budget guard still applies to a new posting. We validated this workflow on the disposable SQL Server and restricted browser build.

**BR27 Branch budget.** For each branch, month (in Pakistan time) and spending category, spent is the sum of Out ledger rows net of reversals. When a new Expense or Procurement ledger row takes spent to 90 percent of the budget or more, a BudgetWarning alert is raised. A row that would take spent above 100 percent is rejected, unless it comes from a procurement order whose Procurement approval was Executed; in that case it is accepted and a BudgetExceeded alert is raised. A branch with no budget row for that month and category cannot post such expenses.
Enforced: trg_FinTxn_BudgetCheck; usp_RecordExpense checks first to give a friendly message.
Why: the ledger can be written by several procedures and triggers (payments, transfers, procurement), so the check must sit on the ledger itself.

**BR28 The ledger is append only.** FinancialTransaction rows are never updated or deleted. A mistake is corrected by a new row with reverses_txn_id pointing to the original and the opposite direction.
Enforced: trg_FinancialTransaction_AppendOnly (INSTEAD OF UPDATE, DELETE that throws); DENY UPDATE, DELETE on the table to every database role.
Why: an audit trail that can be edited is not an audit trail. Permissions alone do not stop a db_owner, the trigger does.

**BR29 Every payment posts one ledger row.** On each Payment insert, trg_Payment_PostLedger writes one FinancialTransaction row: Sale (BookingAdvance, VehicleSale or ServiceBilling) direction In, or Refund (BookingRefund) direction Out.
Enforced: trigger.
Why: the rubric asks for automatic propagation of financial data, and no payment can then be missing from the ledger.

**BR30 Refunds cannot exceed what was paid.** The total of Refund payments on an invoice cannot exceed the total of other payments on it.
Enforced: trg_Payment_RefundGuard.
Why: a sum over other rows of the same table.

**BR40 Every financial row is audited.** Each insert into FinancialTransaction writes an AuditLog row with the app user from SESSION_CONTEXT.
Enforced: trg_FinTxn_Audit.
Why: rubric trigger requirement, and the user cannot be faked from a column the client sends.

### Approvals

**BR11 Execution only after approval.** The action behind a request (apply discount, pay refund, place order, dispatch transfer) runs only inside usp_ExecuteApproval, which first reads the request WITH (UPDLOCK) and requires status Approved, then sets it to Executed in the same transaction.
Enforced: procedure, plus the status machine (only Approved to Executed exists).
Why: the lock and the status move together stop the same approval from executing twice under concurrency.

**BR12 A requester cannot decide their own request.** The user who raised a request cannot approve or reject it. A different account linked to the same Employee also cannot decide it.
Enforced: trg_ApprovalAction_NoSelfApproval joins inserted ApprovalAction rows with action Approved or Rejected to ApprovalRequest and throws 50xxx if the deciding account or its Employee matches the requester; usp_DecideApproval makes the same check first so the user gets a clear message.
Why: a CHECK constraint only sees its own row and cannot read requested_by_user_id from ApprovalRequest. The trigger makes the rule hold even for a direct insert.

**BR13 Only the right role decides.** The deciding user must hold the policy's approver role or be an Administrator, and must hold the matching approval.decide permission (Section 7).
Enforced: usp_DecideApproval; EXECUTE on usp_DecideApproval is granted only to the database roles of approver roles.
Why: the role comes from the logged in user in SESSION_CONTEXT, which only exists at call time.

**BR14 One pending request per target.** At most one Pending or Approved request per (request_type, booking_id), per transfer and per procurement order.
Enforced: filtered unique indexes on ApprovalRequest.
Why: uniqueness over a subset of rows. The 1:1 relationships R106 and R107 additionally allow at most one request per transfer or procurement order across all statuses. Their nullable target FKs have filtered unique indexes with `WHERE transfer_id IS NOT NULL` or `WHERE procurement_order_id IS NOT NULL`, irrespective of request status.

**BR15 A rejection needs a reason.** An ApprovalAction of Rejected or Commented must have a comment.
Enforced: CHECK on ApprovalAction.
Why: single row rule.

### Security and audit

**BR37 Passwords and lockout.** Passwords are stored only as bcrypt hashes (cost 12). After 5 failed logins in a row an account is locked for 15 minutes. Inactive users cannot log in.
Enforced: backend (bcrypt) plus usp_RecordLogin, which updates failed_login_count and locked_until and writes LOGIN or LOGIN_FAILED to AuditLog; CHECK on password_hash format.
Why: bcrypt runs in the backend because the database has no bcrypt function; the counters live in the database so every backend instance sees the same lock.

**BR38 Every change is traceable.** Every INSERT, UPDATE and DELETE on business tables writes AuditLog with old and new values as JSON and the app user from SESSION_CONTEXT 'app_user_id'. Encrypted columns are written as masked text, never as ciphertext or plaintext.
Enforced: one trg_<Table>_Audit per business table.
Why: it must catch changes from any client, including SSMS.

**BR39 Procedure outcomes are logged after rollback.** Every procedure writes a TransactionLog row: Committed at the end of the TRY block, RolledBack in the CATCH block after ROLLBACK.
Enforced by the transaction procedures in db/20_procedures.sql.
Why: a log row written before the rollback would be rolled back with the work.

**BR41 Sensitive input is validated before encryption.** CNIC must match 5 digits, dash, 7 digits, dash, 1 digit (12345-1234567-1) and mobile numbers must match 03xx-xxxxxxx before they are encrypted and hashed. Two customers cannot share a CNIC hash.
Enforced: procedures (usp_CreateInquiry, usp_UpsertCustomer) for the format; UNIQUE on cnic_hash.
Why: a CHECK on a ciphertext column cannot see the plaintext. The hash makes exact lookup and duplicate detection possible without decrypting.

**BR42 Sensitive columns are hidden by role.** Section 7 lists what each role may not see.
Enforced: role views, column level DENY in db/05_db_roles.sql, and fn_DecryptText only callable through views granted to roles that hold customer.pii.read.
Why: views give the abstraction the rubric asks for, and DENY makes sure a role cannot read around the view.

### Simple row rules

**BR43 Row level sanity checks.** Amounts and quantities follow their field-specific signs and bounds. InvoiceLine.unit_price is negative for Discount and TradeInCredit, and StockMovement.quantity may be negative for Adjustment. Refund Payment.amount remains positive. Dates follow their order with explicit NULL guards, transfer branches differ, exclusive invoice/procurement sources are enforced, and conditional values use the stated when, only when or exactly when semantics.
Enforced: NOT NULL and same-row CHECK constraints only for row-local facts. UNIQUE, filtered unique indexes and FKs enforce keys and references separately. Cross-row sums, status transitions, approval authority, source meaning, specialization membership and encrypted-input correctness need the procedures/triggers in BR01 to BR42, not cross-table CHECK expressions.
Why: SQL Server CHECK accepts UNKNOWN as well as TRUE. Conditional presence and chronology therefore need explicit IS NULL/IS NOT NULL arms. Optional values may remain NULL only where intended. The complete inventory, NULL-safe predicate specifications and deferred enforcement stages are in docs/design/constraint_audit.md. Every nonempty physical dictionary condition is classified there. Treat descriptive CHECK-column text as a business specification, not automatically as executable T-SQL.

## 7. Roles and permissions

Each AppUser has exactly one Employee and one Role (OQ2). An Employee may have zero or many AppUser accounts, so the same person can use separate accounts for different roles. Each Role maps to one SQL Server database role (db_role_admin, db_role_consultant, db_role_workshop, db_role_inventory, db_role_finance) with GRANT and DENY, and to a set of Permission rows that the backend and the procedures check. A nonempty role cell grants that atomic action under the written scope. The separate CRUD column classifies C create, R read, U update or D delete. A scope note limits it. The own predicate is defined per resource in authorization_scopes.md; it is never inferred from a client-supplied owner. Branch means the context employee's branch. Masked means the approved view hides the listed sensitive columns.

The following table is the exact atomic seed catalogue. CRUD is one classification per Permission row. Each role cell is its permitted scope; an empty cell means no grant. The word all removes only the row-scope restriction for that action, not column masking, business rules or approval policy. Compound manage codes are retired and must not be checked as aliases or wildcards. Create/read/update/delete actions are distinct. Domain names stay meaningful: booking.cancel, invoice.void, dispatch/receive, approval decisions and escalation classify as U; stock.adjust, stock.transfer, ledger.reverse and approval requests classify as C because they append business records. report actions classify as R. A compound procedure must authorize each protected business action it performs. CRUD classification never grants direct base-table DML.

Machine-readable, code-sorted Permission and RolePermission seed definitions are in docs/design/permission_seed_manifest.json. RolePermission still has only its existing key pair and granted_at. Scopes are runtime policy, not new RolePermission columns. All exact scopes and implementation predicates are described in docs/design/authorization_scopes.md.

| Permission | CRUD | Administrator | Sales Consultant | Workshop Manager | Inventory Manager | Finance Officer |
|---|---|---|---|---|---|---|
| alert.acknowledge | U | all | lead alerts | job alerts | stock alerts | budget alerts |
| alert.read | R | all | lead alerts, branch | job alerts, branch | stock alerts | budget alerts |
| approval.cancel | U | all | own | own | own | own |
| approval.decide.discount | U | all |  |  |  |  |
| approval.decide.procurement | U | all |  |  |  | all |
| approval.decide.refund | U | all |  |  |  | all |
| approval.decide.transfer | U | all |  |  | all |  |
| approval.read | R | all | own | own | own and transfer, procurement | all |
| approval.request.discount | C | all | own bookings |  |  |  |
| approval.request.procurement | C | all |  |  | all |  |
| approval.request.refund | C | all | own bookings |  |  | all |
| approval.request.transfer | C | all | own bookings |  | all |  |
| audit.read | R | all |  |  |  | financial tables only |
| booking.cancel | U | all | own, unpaid only |  |  | all |
| booking.create | C | all | all |  |  |  |
| booking.read | R | all | own |  | branch | all |
| booking.update | U | all | own, Pending only |  |  |  |
| branch.create | C | all |  |  |  |  |
| branch.delete | D | all |  |  |  |  |
| branch.read | R | all |  |  |  |  |
| branch.update | U | all |  |  |  |  |
| budget.create | C | all |  |  |  |  |
| budget.read | R | all |  | branch | branch | all |
| budget.update | U | all |  |  |  |  |
| catalogue.create | C | all |  |  | all |  |
| catalogue.delete | D | all |  |  |  |  |
| catalogue.read | R | all | all | all | all | all |
| catalogue.update | U | all |  |  | all |  |
| consultant.limits.update | U | all |  |  |  |  |
| customer.create | C | all | all | all |  |  |
| customer.pii.read | R | all | own open leads, phone only | own open jobs, phone only |  | all |
| customer.read | R | all | masked | masked |  | masked |
| customer.update | U | all | own | own |  |  |
| delivery.create | C | all | own |  |  |  |
| employee.create | C | all |  |  |  |  |
| employee.delete | D | all |  |  |  |  |
| employee.read | R | all |  |  |  |  |
| employee.salary.read | R | all |  |  |  | all |
| employee.update | U | all |  |  |  |  |
| expense.create | C | all |  |  |  | all |
| inquiry.assign | U | all |  |  |  |  |
| inquiry.create | C | all | all | service |  |  |
| inquiry.delete | D | all |  |  |  |  |
| inquiry.read | R | all | own and unassigned at branch | service, branch |  |  |
| inquiry.update | U | all | own | service, branch |  |  |
| invoice.create | C | all |  |  |  | all |
| invoice.read | R | all | own bookings | service, branch |  | all |
| invoice.void | U | all |  |  |  | all |
| item.cost.read | R | all |  |  | all | all |
| item.create | C | all |  |  | all |  |
| item.delete | D | all |  |  |  |  |
| item.read | R | all | masked | masked | all | all |
| item.update | U | all |  |  | all |  |
| ledger.read | R | all |  |  |  | all |
| ledger.reverse | C | all |  |  |  | all |
| payment.create | C | all |  |  |  | all |
| payment.lease_ref.read | R | all |  |  |  | all |
| payment.read | R | all | own bookings, masked |  |  | all |
| procurement.create | C | all |  |  | all |  |
| procurement.read | R | all |  |  | all | all |
| procurement.receive | U | all |  |  | branch |  |
| report.approvals | R | all |  |  | all | all |
| report.finance | R | all |  |  |  | all |
| report.inventory | R | all |  |  | all | all |
| report.sales | R | all | own |  |  | all |
| report.workshop | R | all |  | all |  |  |
| role.create | C | all |  |  |  |  |
| role.delete | D | all |  |  |  |  |
| role.read | R | all |  |  |  |  |
| role.update | U | all |  |  |  |  |
| servicejob.create | C | all |  | all |  |  |
| servicejob.escalate | U | all |  | branch |  |  |
| servicejob.issue_part | C | all |  | branch |  |  |
| servicejob.read | R | all |  | branch |  | all |
| servicejob.update | U | all |  | branch |  |  |
| stock.adjust | C | all |  |  | branch |  |
| stock.read | R | all | all | all | all | all |
| stock.transfer | C | all |  |  | all |  |
| supplier.create | C | all |  |  | all |  |
| supplier.delete | D | all |  |  |  |  |
| supplier.read | R | all |  |  | all | all |
| supplier.update | U | all |  |  | all |  |
| testdrive.create | C | all | all |  |  |  |
| testdrive.read | R | all | own |  |  |  |
| testdrive.update | U | all | own |  |  |  |
| tradein.create | C | all | all |  |  |  |
| tradein.internal_value.read | R | all |  |  | all | all |
| tradein.read | R | all | own |  | branch | all |
| translog.read | R | all |  |  |  |  |
| user.create | C | all |  |  |  |  |
| user.delete | D | all |  |  |  |  |
| user.read | R | all |  |  |  |  |
| user.update | U | all |  |  |  |  |
| vehicle.cost.read | R | all |  |  | all | all |
| vehicle.create | C | all |  |  | all |  |
| vehicle.read | R | all | masked | all | all | all |
| vehicle.transfer.dispatch | U | all |  |  | branch |  |
| vehicle.transfer.receive | U | all |  |  | branch |  |
| vehicle.transfer.request | C | all | own bookings |  | all |  |
| vehicle.update | U | all |  |  | all |  |
| workshop.bay.update | U | all |  | branch |  |  |
| workshop.read | R | all |  | all | all |  |

Note on approval.decide: holding the permission is necessary but not enough. BR12 still blocks deciding your own request, so an Inventory Manager who requested a transfer needs another Inventory Manager or an Administrator to decide it.

### Sensitive columns each role may not see

| Role | Columns hidden or masked |
|---|---|
| Administrator | AppUser.password_hash (nobody reads it). Encrypted values are visible only through decrypting views, and each read is audited. |
| Sales Consultant | Vehicle.purchase_cost and margin; InventoryItem.unit_cost and margin_pct; StockMovement.unit_cost; ProcurementOrderLine.unit_cost; TradeInValuation.internal_market_value and expected_margin; full Customer CNIC (shown as 12345-*******-1); customer phones except for their own open leads (shown as 0300-*****67); Customer address street; Employee.monthly_salary; other consultants' commission_rate_pct; Payment.lease_reference and instrument_ref; FinancialTransaction; BranchBudget; AuditLog; TransactionLog. |
| Workshop Manager | Vehicle.purchase_cost and margin; InventoryItem.unit_cost and margin_pct; TradeInValuation; full Customer CNIC; customer phones except for customers with an open job at their workshop; Employee.monthly_salary; Payment lease and instrument references; FinancialTransaction; BranchBudget amounts of other branches; AuditLog; TransactionLog. |
| Inventory Manager | Customer CNIC, phones, email and address; TestDrive.driving_licence; Employee.monthly_salary; Payment (all columns); FinancialTransaction outside procurement and transport; AuditLog; TransactionLog. |
| Finance Officer | AppUser.password_hash; TestDrive.driving_licence; AuditLog rows of non financial tables; TransactionLog. |

## 8. Open questions

Points the requirements leave open, with the assumption we chose. If the instructor answers differently, we change the rule and this file together.

| # | Question | Our assumption |
|---|---|---|
| OQ1 | The handout gives no amounts for "large" procurement or for refunds. | Procurement above PKR 2,000,000 needs approval. Every booking refund and every vehicle transfer needs approval, whatever the amount. All three live in ApprovalPolicy and can be changed as data. |
| OQ2 | Can one user hold several roles? | No. One role per user keeps the permission check and the viva explanation simple. A person who needs two roles gets two accounts linked to the same Employee. AppUser.employee_id is not UNIQUE; R03 allows Employee (0,N) and AppUser (1,1). |
| OQ3 | Is a service appointment inquiry a sales lead? | It is an Inquiry (requirement 1 lists it), it gets a lead score, but it is never given to a sales consultant. usp_OpenServiceJob turns it into a ServiceJob. |
| OQ4 | How many leads can a consultant hold? | max_open_leads defaults to 8 and can be changed per consultant by an Administrator. |
| OQ5 | What does the consultant state Completed mean, given the handout shows Available, Assigned, Busy, Completed? | Completed means the consultant has just closed their last open lead. It returns to Available by the consultant's action or after 30 minutes, and it never blocks a new assignment. |
| OQ6 | How long does an unpaid booking hold a car? | 72 hours, then usp_ExpireBookings cancels it and the car becomes Available. |
| OQ7 | What advance confirms a booking? | The greater of PKR 100,000 and 5 percent of net_payable. |
| OQ8 | What period and categories does the branch budget use? | Calendar month in Pakistan time, with categories Procurement, Transport, Commission, WorkshopCost and Other. Sales income is not budgeted. |
| OQ9 | Is City an entity? | No. City is part of the composite address of Branch and Customer. We have no facts about a city itself, so an entity would add a table with only a name. |
| OQ10 | Is a warehouse a branch, and is a workshop a branch? | A warehouse is a Branch with branch_type Warehouse, so stock tracking works the same everywhere. A workshop is a separate entity housed in a branch (C9). A car in a warehouse can be booked, but must be transferred to the selling branch before delivery. |
| OQ11 | Do parts transfers between branches need approval? | No. The handout names only vehicle transfers for approval. Parts transfers are done by the Inventory Manager with usp_TransferStock and are fully traced in StockMovement. |
| OQ12 | Does a bank lease disbursement always clear the booking? | Yes. The customer pays their own share first as the advance, then the bank pays the financed balance. usp_RecordPayment rejects a disbursement that would leave a balance, so "disbursement recorded" and "fully paid" always agree. |
| OQ13 | Do installments need a schedule table? | No. An installment is a Payment with payment_type Installment and an installment_no. A due date schedule is out of scope. |
| OQ14 | Can a customer trade in a car without buying one? | Yes. A TradeIn inquiry can end with an accepted valuation and no booking. The car still enters stock and the purchase is posted as TradeInPurchase. |
| OQ15 | Who approves a discount, given there is no branch manager role among the five roles? | The Administrator. The Employee job title BranchManager exists for records, but approvals follow the five application roles. |
| OQ16 | What does "real time" mean for the frontend? | Near real time: triggers write EventOutbox rows, and the backend polls every 1 to 2 seconds and pushes over Socket.IO. |
| OQ17 | Where are taxes? | Vehicle list prices in Pakistan include sales tax, so vehicle invoices use tax_amount 0. Service invoices carry tax in tax_amount. |
| OQ18 | What runs the scheduled procedures (BR17, BR23, BR34, release of Completed consultants)? | SQL Server Agent in Developer Edition. If Agent is not available on a machine, the backend scheduler calls the same procedures. |
| OQ19 | Which time zone are timestamps in? | All stored in UTC. Pakistan time (UTC+5) is applied only for display and for month boundaries in budgets and reports. |
| OQ20 | Can a customer have several active bookings? | Yes, for different vehicles (a fleet buyer). BR01 only limits bookings per vehicle. |

