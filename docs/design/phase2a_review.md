# Phase 2a review notes

We corrected the confirmed account and nullable-uniqueness inconsistencies before Push 2. `conceptual_model.md` changed and must be re-uploaded to ChatGPT project sources. These changes affect the ERD, future relational mapping and DDL, account seeding, authentication assumptions and viva notes. We did not start Phase 2b or change any other relationship cardinality.

## Approved consistency corrections

- We preserved OQ2: an Employee may have separate AppUser accounts for different roles. AppUser.employee_id is NOT NULL and is not UNIQUE. R03 HAS_ACCOUNT is AppUser (1,1) to Employee (0,N), N:1. Each account still has exactly one Role.
- We marked Branch.manager_employee_id (R02), Workshop.manager_employee_id (R70), FinancialTransaction.transfer_id (R95) and ApprovalRequest.procurement_order_id (R107) as UNIQUE where not NULL.
- Phase 3 must implement each nullable unique attribute using a filtered unique index with WHERE column IS NOT NULL. An ordinary nullable UNIQUE constraint would incorrectly limit NULL to one row. This instruction applies to the existing nullable unique attributes too.
- R02, R70, R95 and R107 remain 1:1. R107 permits at most one request per procurement order across all statuses. BR14's Pending or Approved uniqueness does not weaken that lifetime limit.
- We corrected the viva summary, regenerated the account cardinalities on the conceptual overview, detailed security page and logical security page, and added a model uniqueness audit to check_coverage.py.

## Audit of the other 1:1 relationships

We checked all 19 remaining declared 1:1 relationships, including three specializations. The four listed above were the only missing declarations. Required unique FKs keep ordinary UNIQUE constraints; nullable unique FKs require filtered unique indexes; subclass references use their primary keys. No other cardinality changed.

| Relationship | Column or specialization | Phase 3 enforcement |
|---|---|---|
| R02 MANAGES | Branch.manager_employee_id | Filtered unique index with `WHERE manager_employee_id IS NOT NULL` |
| R06 IS_A | SalesConsultant to Employee | subclass primary key |
| R24 BECOMES | TradeInValuation.resulting_vehicle_id | Filtered unique index with `WHERE resulting_vehicle_id IS NOT NULL` |
| R29 TRADES_IN | Booking.trade_in_valuation_id | Filtered unique index with `WHERE trade_in_valuation_id IS NOT NULL` |
| R30 FULFILLED_BY | Delivery.booking_id | UNIQUE constraint |
| R36 IS_A | UsedVehicleDetail to Vehicle | subclass primary key |
| R45 IS_A | InventoryItem to Part or Accessory | subclass primary key |
| R69 HOUSES | Workshop.branch_id | UNIQUE constraint |
| R70 MANAGES_WORKSHOP | Workshop.manager_employee_id | Filtered unique index with `WHERE manager_employee_id IS NOT NULL` |
| R73 IS_RECORD_OF | CustomerVehicle.vehicle_id | Filtered unique index with `WHERE vehicle_id IS NOT NULL` |
| R78 BOOKED_FROM | ServiceJob.inquiry_id | Filtered unique index with `WHERE inquiry_id IS NOT NULL` |
| R81 ISSUED_ON | Invoice.booking_id | Filtered unique index with `WHERE booking_id IS NOT NULL` |
| R82 BILLED_ON | Invoice.service_job_id | Filtered unique index with `WHERE service_job_id IS NOT NULL` |
| R90 REFUND_AUTHORISED_BY | Payment.approval_request_id | Filtered unique index with `WHERE approval_request_id IS NOT NULL` |
| R91 POSTS | FinancialTransaction.payment_id | Filtered unique index with `WHERE payment_id IS NOT NULL` |
| R95 FOR_TRANSFER | FinancialTransaction.transfer_id | Filtered unique index with `WHERE transfer_id IS NOT NULL` |
| R97 REVERSES | FinancialTransaction.reverses_txn_id | Filtered unique index with `WHERE reverses_txn_id IS NOT NULL` |
| R106 CONCERNS_TRANSFER | ApprovalRequest.transfer_id | Filtered unique index with `WHERE transfer_id IS NOT NULL` |
| R107 CONCERNS_ORDER | ApprovalRequest.procurement_order_id | Filtered unique index with `WHERE procurement_order_id IS NOT NULL` |

All reviewed declarations pass the automated model audit. R03 is no longer a 1:1 relationship and is checked separately to reject an accidental return to UNIQUE on AppUser.employee_id.

## Earlier review notes resolved in Phase 2b

The final Phase 2b correction resolved the two notes retained by this earlier review. Permission.crud_type still stores one CHAR value, while section 7 now expands compound manage actions into exact atomic permissions. The seed manifest preserves each role's former CRUD subset and scope. BR43 now respects negative discount/credit invoice lines and adjustment movements. The complete constraint audit separates same-row checks, NULL guards, keys, cross-row enforcement and validation before encryption. See phase2b_validation.md, authorization_scopes.md and constraint_audit.md. This section records later resolution without changing the Phase 2a diagrams or its original validation evidence.

## Confirmed later-prompt mismatches

| Superseded name or instruction | Authoritative model or decision |
|---|---|
| StockAlert | SystemAlert, documented change C3 |
| VehicleStatusTransition | StatusTransition, documented change C4 |
| Vehicle.branch_id | Vehicle.current_branch_id |
| Vehicle.list_price | Variant.list_price, Vehicle.asking_price and derived Vehicle.selling_price |
| Inquiry.branch_id | Inquiry.preferred_branch_id |
| Inquiry.created_at | Inquiry.inquiry_at |
| Inquiry.first_contacted_at | Inquiry.first_contact_at |
| FinancialTransaction.txn_time | FinancialTransaction.txn_at |
| EventOutbox.processed_at | EventOutbox.published_at |
| trg_ConsultantAssignment_Status | The model uses trg_Assignment_ConsultantStatus |
| trg_FinancialTransaction_Audit | The model uses trg_FinTxn_Audit for auditing and a separate append-only guard |
| trg_BranchStock_LowStockAlert | BR25 uses trg_BranchStock_LowAlert |
| trg_ApprovalRequest_History creating ApprovalAction rows | C13 says procedures write approval history; no separate history trigger |
| trg_BranchStock_NoNegative | C12 and BR05 put business errors in source movement triggers with a CHECK safety net on BranchStock |
| vw_Report_* and some role view names | The model uses vw_Mis_* and names including vw_Consultant_Inventory and vw_Workshop_BayBoard |
| Immediate Completed to Available after delivery | Section 5.2 and OQ5 keep Completed until release or reassignment |
| Transfer UI step InTransit | VehicleTransfer uses Dispatched; Vehicle uses InTransit |
| Payment method Installment | Payment.payment_type has Installment; Payment.method uses Cash, BankTransfer, Card, Cheque, PayOrder or BankLease |
| Installment schedule preview | OQ13 leaves due-date schedules out of scope |
| Every procedure taking an app user supplied by the client | AGENTS.md and section 4 of the handoff require the app user from SESSION_CONTEXT |

The Phase 6 procedure list and Phase 7 trigger list are shorter than the model's coverage and business-rule lists. Later tasks must account for the complete model rather than assume those prompt lists are exhaustive. Some procedure and trigger responsibilities also overlap in the prompts, especially payment ledger posting. BR29 assigns that posting to the Payment trigger, so later work must avoid duplicate ledger rows.

The older PLAN B2 list of subject areas, seven-page assumption and A3-only instruction are superseded for this task by the requested 11-page sequence and content-sized pages. The original handout's three-slot ZIP template is already resolved by the explicit two-member name `24I-2038_24I-2036.zip`.

## Review and hand work

We visually inspected all 11 actual draw.io PNGs. After the consistency correction, all 11 pages were re-exported and validated, and we visually rechecked R03 on pages 1, 2 and 7. Total participation, weak entities, partial keys, the multivalued phone and specialization circles render correctly. The PDF passes page order, content and clipping checks. Retained Chen crossings and 59 advisory spacing warnings are listed in `erd_layout_plan.md` and `tools/diagrams/check_report.txt`.

Please review the PDF and these modelling notes before Push 2. No mandatory manual repair or screenshot remains for the ERD acceptance checks. Further aesthetic nudges are optional. Edit the generator first if a lasting layout change is wanted; otherwise regeneration replaces manual draw.io edits. Re-export and revalidate after any change.

Push 2 still belongs to Usman. We did not run any Git command, switch an account, commit or push. The ten-push contribution plan is unchanged. Phase 2b has not started.
