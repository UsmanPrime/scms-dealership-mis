# Modelling review notes

We reviewed the account and nullable uniqueness rules before drawing the final ERD.

## Decisions

- An Employee may hold separate AppUser accounts for different roles (OQ2). AppUser.employee_id is NOT NULL and is not UNIQUE. R03 HAS_ACCOUNT is AppUser (1,1) to Employee (0,N), N:1. Each account still has exactly one Role.
- Branch.manager_employee_id (R02), Workshop.manager_employee_id (R70), FinancialTransaction.transfer_id (R95) and ApprovalRequest.procurement_order_id (R107) are UNIQUE where not NULL.
- Each nullable unique attribute uses a filtered unique index with WHERE column IS NOT NULL. An ordinary nullable UNIQUE constraint would limit NULL to one row.
- R02, R70, R95 and R107 remain 1:1. R107 permits at most one request per procurement order across all statuses. BR14's Pending or Approved uniqueness does not weaken that lifetime limit.

## Audit of the other 1:1 relationships

We checked all 19 remaining declared 1:1 relationships, including three specializations. The four listed above were the only missing declarations. Required unique FKs keep ordinary UNIQUE constraints; nullable unique FKs require filtered unique indexes; subclass references use their primary keys. No other cardinality changed.

| Relationship | Column or specialization | SQL enforcement |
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
