# BR43 and attribute constraint audit

We reviewed every nonempty physical-column condition in the dictionary. This inventory is implementation guidance, not executed DDL. Bare descriptions such as as above, same status list, name of a procedure, and copied from another row must never be emitted as SQL expressions without expansion. We retain the same tables, columns, types, keys and FK structure.

## SQL Server NULL semantics

A CHECK rejects FALSE; TRUE and UNKNOWN pass. Therefore CHECK(end >= start) alone allows end to be present while a nullable start is NULL. A required-when condition must use IS NOT NULL explicitly. Enum and positivity checks on optional values permit NULL deliberately unless a separate presence rule requires a value. Foreign keys also permit NULL deliberately; a nullable compound FK is not proof that every component is present.

The following are predicate specifications for future DDL, not statements executed in this phase:

| Rule family | Explicit same-row predicate or required expansion |
|---|---|
| Optional numeric or enum | x IS NULL OR x > 0, x >= 0, or x IN (literal domain), as the field requires. Do not replace each field's actual threshold with a generic positive rule. |
| Required when condition P | NOT P OR x IS NOT NULL. Use a non-NULL discriminator or explicitly define its NULL case. |
| Present only when P | x IS NULL OR P. This alone does not require x when P is true. |
| Present exactly when P | (P AND x IS NOT NULL) OR (NOT P AND x IS NULL). Add the literal value-domain check separately. |
| Optional end after nullable start | end IS NULL OR (start IS NOT NULL AND end >= start). Keep > instead of >= where specified. |
| Exactly one source | (a IS NOT NULL AND b IS NULL) OR (a IS NULL AND b IS NOT NULL). Reject both NULL and both non-NULL. Applies to Invoice booking/job and procurement line item/variant. |
| CustomerVehicle source | Exactly one of vehicle_id and variant_id is present; chassis_no is NULL when vehicle_id is present. It is not an independent FK. |
| Inquiry | variant_id IS NOT NULL OR inquiry_type = 'Service'; lease_preapproved = 0 OR payment_preference = 'BankLease'. lost_reason is present exactly when Lost and belongs to the allowed list. |
| Assignment | Manual requires assigned_by_user_id. outcome is present exactly when ended_at is present and belongs to its allowed list. ended_at cannot precede assigned_at. |
| Booking | cancelled_at and cancel_reason are present exactly when Cancelled. fully_paid_at is allowed only when Confirmed/Delivered; Confirmed need not already be fully paid. Payment sums and delivery readiness are cross-row rules. (trade_in_credit >= 0) AND (trade_in_valuation_id IS NOT NULL OR trade_in_credit = 0). BankLease requires a non-NULL lease_bank in the bank domain. |
| Vehicle and valuation | A non-New vehicle requires asking_price > 0. resulting_vehicle_id is permitted only when valuation status is Accepted; the transaction enforces completion of accepted trade-in intake. |
| TestDrive and job dates | ended_at requires started_at when present; odometer_end_km requires odometer_start_km and cannot be lower. ServiceJob completed_at requires started_at; closed_at requires completed_at. InProgress/WaitingParts require bay_no. Escalation > 0 requires escalated_at. |
| Transfer and procurement chronology | received_at requires dispatched_at or ordered_at respectively, and cannot precede it. Both branch IDs on a transfer differ. |
| StockMovement | Nonzero quantity; negative allowed only for Adjustment. Issue/Return require service_job_id; Purchase requires procurement_order_id; Sale requires invoice_id; transfer movements require counterpart_branch_id and transfer_ref; Adjustment requires remarks. Meaning of those references needs a trigger/procedure. |
| Alerts | Each applicable type requires its corresponding item/variant/job/inquiry reference. acknowledged_by_user_id is present exactly when acknowledged_at is present. Acknowledge time cannot precede raised_at. System actions must use a valid documented actor path too. |
| InvoiceLine | Vehicle iff vehicle_id present, Part/Accessory iff item_id present. unit_price < 0 for Discount/TradeInCredit, otherwise >= 0. quantity > 0. Never use an unconditional nonnegative-money CHECK here. |
| Payment | installment_no >= 1 when present and present exactly for Installment; approval_request_id present exactly for Refund. BankLease method iff LeaseDisbursement. LeaseDisbursement requires bank and encrypted reference; encrypted reference/hash are both present or both absent. Refund amount stays positive. |
| ApprovalRequest | Each type requires exactly its target FK. Discount requires requested_discount_pct in range and non-NULL; non-Discount requires NULL. Discount/Refund/Procurement require requested_amount > 0. Executed requires executed_at and decided_at; executed_at is absent otherwise. Cross-row policy, matching target and history are separate. |
| ApprovalAction | Rejected/Commented require comment IS NOT NULL AND LEN(LTRIM(RTRIM(comment))) > 0. The actor FK alone cannot prove an authenticated decision or block self approval. |
| Logs and JSON | RolledBack iff error_number present. ISJSON validates JSON syntax only. Old/new values and parameters may be NULL where declared; payload is NOT NULL. Trusted writers exclude secret fields. |
| Stock quantities | BranchStock quantities >= 0 and reserved <= on_hand. ServiceJobPart issued > 0, consumed >= 0, returned >= 0, consumed + returned <= issued. The nonnegative consumed guard prevents negative consumption from defeating the sum bound. |
| Customer sensitive pair | cnic_enc and cnic_hash are both NULL or both non-NULL. Validate the plaintext before producing either. Required Employee CNIC columns are both NOT NULL. |
| Reversal | reverses_txn_id IS NULL OR reverses_txn_id <> txn_id. FK checks existence, filtered unique index limits one reversal; reading original amounts/direction is cross-row enforcement. |

Do not infer new iff conditions from a one-way when or only when statement. The explicit stronger conditions above come from existing discriminator/exclusive-source rules. Workflow minimum child participation is not a CHECK, and SQL Server does not provide deferred general assertions at commit. Procedures must insert related rows in a safe order; set based triggers enforce feasible statement-level cross-row guards. Avoid requiring a parent's child to exist in an AFTER INSERT guard before its later insert in the same procedure.

## Keys, references and conditional uniqueness

All 50 primary keys and 117 FK constraints remain as reconciled in mapping.md. UNIQUE belongs in a key constraint or unique index, not a CHECK. All UNIQUE where not NULL declarations use filtered unique indexes, including the four corrected nullable 1:1 FKs. Compound natural keys remain unique as documented. AppUser.employee_id is deliberately not unique. The ServiceJob bay FK is (workshop_id,bay_no); bay_no may be NULL only outside the required active states.

Filtered unique indexes enforce one active booking per vehicle, one open assignment per inquiry, one active job per bay, one primary phone per customer, one open alert per applicable target, and pending/approved approval limits. Transfer/order approval lifetime uniqueness remains stricter than a pending-only rule. These need concurrent write tests during the transaction/trigger phases, not a cross-table CHECK.

## Deferred enforcement and encrypted input

Phase 3 implements types, NOT NULL, valid same-row CHECKs, keys, FKs and business unique indexes. Phases 6 and 7 implement and test status transitions, cross-row payment/refund totals, budget totals, stock movements and paired transfers, approval role/target matching, self approval, discriminator membership, total specialization, invoice aggregation, delivery readiness, mandatory child counts and audit/outbox propagation. Triggers must be set based and concurrency safe. Code must not claim those deferred rules are enforced merely because DDL exists.

CNIC format, mobile format, supported sensitive input shape and canonicalization are validated by trusted procedures before encryption/hash generation. A ciphertext CHECK cannot validate a plaintext CNIC or phone. Hash width/hex shape and ciphertext/hash co-presence can be checked on the stored row; matching hash to actual plaintext needs the encrypting path. Grant access to decrypting views/procedures only under the scoped PII action. Password bcrypt calculation stays in the backend with stored format checks only. No decrypting UDF or table-reading UDF is used to disguise a cross-table CHECK.

## Complete dictionary condition inventory

Each row below is one nonempty dictionary condition. FK existence and uniqueness are in the separate key inventory and are additional to a row's condition, not replaced by it.

| Table.column | Original condition | Layer | Implementation detail |
|---|---|---|---|
| Branch.branch_code | LIKE '[A-Z][A-Z][A-Z]-[0-9][0-9]' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Branch.name | LEN(name) >= 3 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Branch.branch_type | IN ('Showroom','Warehouse') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Employee.employee_no | LIKE 'EMP-[0-9][0-9][0-9][0-9][0-9]' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Employee.cnic_hash | LEN = 64 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Length/hex formatting is a row check; ciphertext/hash agreement and plaintext format require the encrypting procedure. |
| Employee.email | LIKE '%_@_%._%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Employee.job_title | IN ('SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer','BranchManager','Administrator','Technician','ServiceAdvisor') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Employee.hire_date | hire_date >= '2000-01-01' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Employee.monthly_salary | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SalesConsultant.specialization | IN ('NewCars','UsedCars','Commercial','Financing') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| SalesConsultant.availability_status | IN ('Available','Assigned','Busy','Completed') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| SalesConsultant.discount_limit_pct | BETWEEN 0 AND 15 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| SalesConsultant.commission_rate_pct | BETWEEN 0 AND 5 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| SalesConsultant.max_open_leads | BETWEEN 1 AND 50 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| AppUser.username | LEN >= 4 AND username NOT LIKE '%[^a-z0-9._]%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| AppUser.password_hash | LIKE '$2[aby]$%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| AppUser.failed_login_count | BETWEEN 0 AND 20 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Role.role_name | IN ('Administrator','SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Role.db_role_name | LIKE 'db_role_%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Permission.code | LIKE '%_._%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Permission.crud_type | IN ('C','R','U','D') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ConsultantStatusHistory.from_status | same list as availability_status | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. |
| ConsultantStatusHistory.to_status | same list as availability_status | Same-row CHECK | Use literal domains/ranges or same-row expressions. Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. |
| ConsultantStatusHistory.reason | IN ('LeadAssigned','CapacityReached','TestDriveStarted','TestDriveEnded','LeadClosed','ManualReset') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Customer.cnic_hash | LEN = 64 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Length/hex formatting is a row check; ciphertext/hash agreement and plaintext format require the encrypting procedure. |
| Customer.email | LIKE '%_@_%._%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Customer.date_of_birth | >= '1920-01-01' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Customer.customer_type | IN ('Individual','Corporate') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.variant_id | NOT NULL unless inquiry_type = 'Service' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Inquiry.inquiry_type | IN ('TestDrive','Purchase','TradeIn','Service') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.channel | IN ('Website','MobileApp','CallCentre','WalkIn') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.payment_preference | IN ('Cash','BankLease','Installment','Undecided') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.lease_preapproved | 1 only when payment_preference = 'BankLease' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.budget_pkr | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Inquiry.status | IN ('New','Contacted','TestDrive','Negotiation','Booked','Delivered','Lost') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.lead_score | BETWEEN 0 AND 100 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.priority | IN ('Hot','Warm','Cold') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Inquiry.first_contact_at | >= inquiry_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Inquiry.closed_at | >= inquiry_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| Inquiry.lost_reason | IN ('PriceTooHigh','BoughtElsewhere','FinancingRejected','NoResponse','ChangedMind','StockUnavailable','BookingCancelled','Other'); NOT NULL exactly when status = 'Lost' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| InquiryStatusHistory.from_status | Inquiry status list | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. |
| InquiryStatusHistory.to_status | Inquiry status list | Same-row CHECK | Use literal domains/ranges or same-row expressions. Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. |
| ConsultantAssignment.assignment_method | IN ('Auto','Manual') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ConsultantAssignment.assigned_by_user_id | NOT NULL when assignment_method = 'Manual' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ConsultantAssignment.ended_at | >= assigned_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| ConsultantAssignment.outcome | IN ('Delivered','Lost','Reassigned','Service'); NOT NULL exactly when ended_at is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| TestDrive.ended_at | >= started_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| TestDrive.status | IN ('Scheduled','InProgress','Completed','NoShow','Cancelled') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TestDrive.driving_licence_enc | NOT NULL once status is InProgress | CHECK plus workflow procedure | Row CHECK requires the value in InProgress. The once-started retention rule needs the workflow guard to compare old/new state. Validate the licence input before encryption. |
| TestDrive.odometer_start_km | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| TestDrive.odometer_end_km | >= odometer_start_km | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| TestDrive.rating | BETWEEN 1 AND 5 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| TradeInValuation.registration_no | LIKE '[A-Z]%-[0-9]%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.chassis_no | LEN BETWEEN 11 AND 17 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.model_year | BETWEEN 1990 AND 2027 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.mileage_km | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.condition_grade | IN ('A','B','C','D') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.offered_price | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.internal_market_value | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.status | IN ('Offered','Accepted','Rejected','Expired') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TradeInValuation.resulting_vehicle_id | NOT NULL only when status = 'Accepted' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Booking.booking_no | LIKE 'BK-[0-9][0-9][0-9][0-9]-%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.list_price_at_booking | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.agreed_price | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.discount_amount | >= 0 AND < agreed_price | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.trade_in_credit | >= 0; 0 when trade_in_valuation_id is NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.payment_mode | IN ('Cash','BankLease','Installment') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.lease_bank | IN ('Meezan','HBL','MCB','BankAlfalah','UBL'); NOT NULL when payment_mode = 'BankLease' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Booking.status | IN ('Pending','Confirmed','Delivered','Cancelled') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Booking.confirmed_at | >= booked_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Booking.fully_paid_at | NOT NULL only when status IN ('Confirmed','Delivered') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Booking.cancelled_at | NOT NULL exactly when status = 'Cancelled' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Booking.cancel_reason | IN ('CustomerRequest','Expired','FinancingRejected','DiscountRejected','Other'); NOT NULL exactly when status = 'Cancelled' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Delivery.odometer_km | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| VehicleModel.body_type | IN ('Hatchback','Sedan','SUV','Crossover','Pickup','Van','MPV') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| VehicleModel.segment | IN ('Passenger','Commercial') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Variant.engine_cc | BETWEEN 600 AND 5000 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Variant.fuel_type | IN ('Petrol','Diesel','Hybrid','PHEV','Electric') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Variant.transmission | IN ('Manual','Automatic','CVT','DCT') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Variant.list_price | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Variant.min_branch_stock | BETWEEN 0 AND 50 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Vehicle.chassis_no | LEN BETWEEN 11 AND 17 AND chassis_no NOT LIKE '%[^A-Z0-9]%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Vehicle.model_year | BETWEEN 1990 AND 2027 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Vehicle.condition | IN ('New','Used','TradeIn') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Vehicle.status | IN ('Available','Reserved','InTransit','Sold','Delivered') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Vehicle.purchase_cost | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Vehicle.asking_price | > 0; NOT NULL when condition <> 'New' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| UsedVehicleDetail.registration_no | LIKE '[A-Z]%-[0-9]%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| UsedVehicleDetail.mileage_km | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| UsedVehicleDetail.previous_owner_count | BETWEEN 1 AND 20 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| UsedVehicleDetail.inspection_grade | IN ('A','B','C','D') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| VehicleStatusHistory.from_status | Vehicle status list | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. |
| VehicleStatusHistory.to_status | Vehicle status list | Same-row CHECK | Use literal domains/ranges or same-row expressions. Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. |
| VehicleTransfer.to_branch_id | <> from_branch_id | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| VehicleTransfer.status | IN ('Requested','Approved','Rejected','Dispatched','Received','Cancelled') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| VehicleTransfer.dispatched_at | >= requested_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| VehicleTransfer.received_at | >= dispatched_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| VehicleTransfer.transport_cost | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InventoryItem.item_type | IN ('Part','Accessory') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InventoryItem.unit_of_measure | IN ('Piece','Set','Pair','Litre') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InventoryItem.unit_cost | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InventoryItem.unit_price | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InventoryItem.default_reorder_level | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Part.category | IN ('Engine','Brakes','Suspension','Electrical','Filters','Body','Lubricants','Tyres') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Part.warranty_months | BETWEEN 0 AND 60 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Accessory.accessory_type | IN ('FloorMats','AlloyRims','DashCam','SeatCovers','ParkingSensors','Infotainment','BodyKit','Other') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Accessory.fitting_minutes | BETWEEN 0 AND 600 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| StockMovement.movement_type | IN ('Purchase','Issue','Return','Sale','TransferOut','TransferIn','Adjustment','Reserve','Release') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| StockMovement.quantity | quantity <> 0 AND (quantity > 0 OR movement_type = 'Adjustment') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| StockMovement.unit_cost | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StockMovement.service_job_id | NOT NULL when movement_type IN ('Issue','Return') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StockMovement.procurement_order_id | NOT NULL when movement_type = 'Purchase' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StockMovement.invoice_id | NOT NULL when movement_type = 'Sale' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StockMovement.counterpart_branch_id | NOT NULL when movement_type IN ('TransferOut','TransferIn') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StockMovement.transfer_ref | NOT NULL when movement_type IN ('TransferOut','TransferIn') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StockMovement.remarks | NOT NULL when movement_type = 'Adjustment' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SystemAlert.alert_type | IN ('LowStock','LowVehicleStock','BudgetWarning','BudgetExceeded','JobOverdue','JobEscalated','LeadUnassigned') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| SystemAlert.severity | IN ('Info','Warning','Critical') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| SystemAlert.item_id | NOT NULL when alert_type = 'LowStock' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SystemAlert.variant_id | NOT NULL when alert_type = 'LowVehicleStock' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SystemAlert.service_job_id | NOT NULL when alert_type IN ('JobOverdue','JobEscalated') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SystemAlert.inquiry_id | NOT NULL when alert_type = 'LeadUnassigned' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SystemAlert.acknowledged_at | >= raised_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| SystemAlert.acknowledged_by_user_id | NOT NULL exactly when acknowledged_at is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Supplier.supplier_type | IN ('Manufacturer','PartsDistributor','AccessoryVendor','Transporter') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrder.po_no | LIKE 'PO-%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrder.order_type | IN ('Vehicle','Parts') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrder.status | IN ('Draft','PendingApproval','Approved','Rejected','Ordered','Received','Cancelled') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrder.ordered_at | >= created_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ProcurementOrder.received_at | >= ordered_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| ProcurementOrderLine.line_no | >= 1 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrderLine.item_id | exactly one of item_id and variant_id is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ProcurementOrderLine.variant_id | as above | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Expand the paired rule, never seed this phrase as SQL. |
| ProcurementOrderLine.quantity | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrderLine.unit_cost | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ProcurementOrderLine.qty_received | BETWEEN 0 AND quantity | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Workshop.closing_time | > opening_time | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceBay.bay_no | BETWEEN 1 AND 50 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceBay.bay_type | IN ('General','Lift','Paint','Diagnostics','Wash') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceBay.bay_status | IN ('Free','Occupied','OutOfService') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| CustomerVehicle.vehicle_id | vehicle_id NOT NULL OR variant_id NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| CustomerVehicle.variant_id | NULL when vehicle_id is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| CustomerVehicle.chassis_no | NULL when vehicle_id is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| CustomerVehicle.model_year | BETWEEN 1990 AND 2027 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ServiceJob.job_no | LIKE 'JC-%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.bay_no | NOT NULL when status IN ('InProgress','WaitingParts') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ServiceJob.job_type | IN ('Periodic','Repair','Warranty','Accident') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.priority | IN ('Normal','Urgent') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.status | IN ('Queued','InProgress','WaitingParts','Completed','Closed','Cancelled') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.odometer_km | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.promised_at | > opened_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.started_at | >= opened_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ServiceJob.completed_at | >= started_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| ServiceJob.closed_at | >= completed_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| ServiceJob.escalation_level | BETWEEN 0 AND 3 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJob.escalated_at | NOT NULL when escalation_level > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ServiceJob.labour_charge | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Invoice.invoice_no | LIKE 'INV-%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Invoice.booking_id | exactly one of booking_id and service_job_id is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Invoice.service_job_id | as above | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Expand the paired rule, never seed this phrase as SQL. |
| Invoice.tax_amount | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Invoice.total_amount | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Invoice.status | IN ('Unpaid','PartPaid','Paid','Void') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InvoiceLine.line_no | >= 1 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InvoiceLine.line_type | IN ('Vehicle','Accessory','Part','Labour','Discount','TradeInCredit') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InvoiceLine.vehicle_id | NOT NULL exactly when line_type = 'Vehicle' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| InvoiceLine.item_id | NOT NULL exactly when line_type IN ('Accessory','Part') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| InvoiceLine.quantity | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| InvoiceLine.unit_price | < 0 when line_type IN ('Discount','TradeInCredit'), otherwise >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Payment.receipt_no | LIKE 'RCP-%' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Payment.payment_type | IN ('Advance','Full','Installment','LeaseDisbursement','ServiceBill','Refund') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Payment.method | IN ('Cash','BankTransfer','Card','Cheque','PayOrder','BankLease'); 'BankLease' exactly when payment_type = 'LeaseDisbursement' | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Payment.amount | > 0 (a refund is a positive amount of type Refund) | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| Payment.installment_no | >= 1; NOT NULL exactly when payment_type = 'Installment' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Payment.lease_bank | IN ('Meezan','HBL','MCB','BankAlfalah','UBL'); NOT NULL when payment_type = 'LeaseDisbursement' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Payment.lease_reference_enc | NOT NULL when payment_type = 'LeaseDisbursement' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| Payment.lease_reference_hash | NOT NULL exactly when lease_reference_enc is NOT NULL | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. Length/hex formatting is a row check; ciphertext/hash agreement and plaintext format require the encrypting procedure. |
| Payment.instrument_ref | cheque, card or transfer reference | Descriptive/procedure input | This describes content, not an enforceable CHECK expression. Validate against the trusted operation and do not build dynamic SQL from it. |
| Payment.approval_request_id | NOT NULL exactly when payment_type = 'Refund' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| FinancialTransaction.category | IN ('Sale','Expense','Procurement','Refund') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| FinancialTransaction.sub_category | Sale: VehicleSale, BookingAdvance, ServiceBilling, AccessorySale, PartsSale. Expense: Transport, Commission, WorkshopCost, Other. Procurement: ManufacturerProcurement, PartsProcurement, TradeInPurchase. Refund: BookingRefund | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| FinancialTransaction.direction | IN ('In','Out'); 'In' exactly when category = 'Sale' (a reversal row flips it) | CHECK plus reversal trigger | CHECK allowed directions and base category/direction when reverses_txn_id IS NULL. Reversal direction and amount require reading the original row in a trigger/procedure. |
| FinancialTransaction.amount | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| FinancialTransaction.employee_id | NOT NULL when sub_category = 'Commission' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| FinancialTransaction.reverses_txn_id | <> txn_id | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| BranchBudget.budget_month | DAY(budget_month) = 1 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| BranchBudget.budget_category | IN ('Procurement','Transport','Commission','WorkshopCost','Other') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| BranchBudget.amount | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ApprovalRequest.request_type | IN ('Discount','Transfer','Refund','Procurement') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ApprovalRequest.status | IN ('Pending','Approved','Rejected','Executed','Cancelled') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ApprovalRequest.booking_id | NOT NULL exactly when request_type IN ('Discount','Refund') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalRequest.transfer_id | NOT NULL exactly when request_type = 'Transfer' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalRequest.procurement_order_id | NOT NULL exactly when request_type = 'Procurement' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalRequest.requested_amount | > 0; NOT NULL when request_type IN ('Discount','Refund','Procurement') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalRequest.requested_discount_pct | BETWEEN 0 AND 100; NOT NULL exactly when request_type = 'Discount' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalRequest.reason | LEN(reason) >= 10 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ApprovalRequest.decided_at | >= requested_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalRequest.executed_at | >= decided_at; NOT NULL exactly when status = 'Executed' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| ApprovalAction.action | IN ('Submitted','Approved','Rejected','Executed','Cancelled','Commented') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ApprovalAction.acted_by_user_id | NULL only for system actions such as an expired request | FK plus trusted procedure | Validate referenced AppUser and authenticated/system provenance. NULL is not proof of a system action. |
| ApprovalAction.comment | NOT NULL when action IN ('Rejected','Commented') | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| ApprovalPolicy.request_type | IN ('Discount','Transfer','Refund','Procurement') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ApprovalPolicy.threshold_amount | >= 0; NULL means always required (Transfer, Refund) or per consultant limit (Discount) | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| AuditLog.operation | IN ('INSERT','UPDATE','DELETE','LOGIN','LOGOUT','LOGIN_FAILED','DECISION') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| AuditLog.old_values | ISJSON(old_values) = 1 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| AuditLog.new_values | ISJSON(new_values) = 1 | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| TransactionLog.outcome | IN ('Committed','RolledBack') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| TransactionLog.error_number | NOT NULL exactly when outcome = 'RolledBack' | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| TransactionLog.parameters | ISJSON(parameters) = 1; no sensitive values | CHECK plus procedure/trigger | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. ISJSON validates syntax only; the trusted writer must whitelist fields and remove sensitive values. |
| TransactionLog.ended_at | >= started_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards. |
| EventOutbox.event_type | IN ('StockChanged','VehicleStatusChanged','BayStatusChanged','InquiryCreated','InquiryStatusChanged','AlertRaised','ApprovalChanged') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| EventOutbox.payload | ISJSON(payload) = 1; no sensitive values | CHECK plus procedure/trigger | Use literal domains/ranges or same-row expressions. ISJSON validates syntax only; the trusted writer must whitelist fields and remove sensitive values. |
| EventOutbox.published_at | >= created_at | Same-row CHECK | Use literal domains/ranges or same-row expressions. Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. |
| StatusTransition.entity_name | IN ('Inquiry','SalesConsultant','Vehicle','Booking','ServiceJob','ApprovalRequest','VehicleTransfer','ProcurementOrder','TestDrive') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| StatusTransition.to_status | <> from_status | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| StatusTransition.performed_by | name of the procedure or trigger | Descriptive/procedure input | This describes content, not an enforceable CHECK expression. Validate against the trusted operation and do not build dynamic SQL from it. |
| CustomerPhone.phone_type | IN ('Mobile','Home','Office') | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| BranchStock.qty_on_hand | qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand (safety net, see BR05) | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| BranchStock.qty_reserved | as above | Same-row CHECK | Use literal domains/ranges or same-row expressions. Expand the paired rule, never seed this phrase as SQL. |
| BranchStock.reorder_level | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJobPart.qty_issued | > 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJobPart.qty_consumed | qty_consumed >= 0 AND qty_consumed + qty_returned <= qty_issued | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJobPart.qty_returned | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |
| ServiceJobPart.unit_price | >= 0 | Same-row CHECK | Use literal domains/ranges or same-row expressions. |

## Derived conceptual attributes

These are formulas, not physical CHECK constraints. The dictionary identifies which derived values are stored and therefore need refresh logic. Unstored formulas are evaluated in reads.

- Branch: employee_count.
- Employee: years_of_service.
- SalesConsultant: open_lead_count, units_sold.
- AppUser: is_locked.
- Customer: age.
- Inquiry: response_minutes.
- ConsultantAssignment: is_open.
- TradeInValuation: expected_margin.
- Booking: discount_pct, net_payable, amount_paid, balance_due.
- Delivery: delivery_days.
- Vehicle: selling_price, stock_age_days, margin.
- VehicleTransfer: transit_hours.
- InventoryItem: margin_pct.
- SystemAlert: is_open.
- ProcurementOrder: total_amount, needs_approval.
- ProcurementOrderLine: line_total.
- Workshop: bay_count, free_bay_count, load_ratio.
- CustomerVehicle: under_warranty.
- ServiceJob: is_warranty, is_overdue, turnaround_hours.
- Invoice: amount_paid.
- InvoiceLine: line_total.
- FinancialTransaction: signed_amount.
- BranchBudget: spent, remaining, utilisation_pct.
- ApprovalRequest: hours_to_decision.
- TransactionLog: duration_ms.

## Every declared unique attribute

- Branch.branch_code: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Branch.manager_employee_id: FK (MANAGES), UNIQUE where not NULL. Filtered unique index WHERE manager_employee_id IS NOT NULL.
- Employee.employee_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Employee.cnic_hash: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Employee.email: simple (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- AppUser.username: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Role.role_name: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Role.db_role_name: simple (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Permission.code: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Customer.cnic_hash: simple, natural key (UNIQUE where not NULL). Filtered unique index WHERE cnic_hash IS NOT NULL.
- TradeInValuation.resulting_vehicle_id: FK (BECOMES), UNIQUE where not NULL. Filtered unique index WHERE resulting_vehicle_id IS NOT NULL.
- Booking.booking_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Booking.trade_in_valuation_id: FK (TRADES_IN), UNIQUE where not NULL. Filtered unique index WHERE trade_in_valuation_id IS NOT NULL.
- Delivery.booking_id: FK (FULFILLED_BY), UNIQUE. UNIQUE or compound UNIQUE as indicated.
- Make.name: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- VehicleModel.model_name: simple, UNIQUE with make_id. UNIQUE or compound UNIQUE as indicated.
- Variant.variant_name: simple, UNIQUE with model_id. UNIQUE or compound UNIQUE as indicated.
- Vehicle.chassis_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Vehicle.engine_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- UsedVehicleDetail.registration_no: simple (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- InventoryItem.sku: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Part.part_no: simple (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Supplier.name: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Supplier.ntn: simple, natural key (UNIQUE where not NULL). Filtered unique index WHERE ntn IS NOT NULL.
- ProcurementOrder.po_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Workshop.branch_id: FK (HOUSES), UNIQUE. UNIQUE or compound UNIQUE as indicated.
- Workshop.manager_employee_id: FK (MANAGES_WORKSHOP), UNIQUE where not NULL. Filtered unique index WHERE manager_employee_id IS NOT NULL.
- CustomerVehicle.vehicle_id: FK (IS_RECORD_OF), UNIQUE where not NULL. Filtered unique index WHERE vehicle_id IS NOT NULL.
- CustomerVehicle.registration_no: simple, natural key (UNIQUE where not NULL). Filtered unique index WHERE registration_no IS NOT NULL.
- ServiceJob.job_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- ServiceJob.inquiry_id: FK (BOOKED_FROM), UNIQUE where not NULL. Filtered unique index WHERE inquiry_id IS NOT NULL.
- Invoice.invoice_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Invoice.booking_id: FK (ISSUED_ON), UNIQUE where not NULL. Filtered unique index WHERE booking_id IS NOT NULL.
- Invoice.service_job_id: FK (BILLED_ON), UNIQUE where not NULL. Filtered unique index WHERE service_job_id IS NOT NULL.
- Payment.receipt_no: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
- Payment.approval_request_id: FK (REFUND_AUTHORISED_BY), UNIQUE where not NULL. Filtered unique index WHERE approval_request_id IS NOT NULL.
- FinancialTransaction.payment_id: FK (POSTS), UNIQUE where not NULL. Filtered unique index WHERE payment_id IS NOT NULL.
- FinancialTransaction.transfer_id: FK (FOR_TRANSFER), UNIQUE where not NULL. Filtered unique index WHERE transfer_id IS NOT NULL.
- FinancialTransaction.reverses_txn_id: FK (REVERSES, recursive), UNIQUE where not NULL. Filtered unique index WHERE reverses_txn_id IS NOT NULL.
- BranchBudget.branch_id: FK (BUDGETED), part of UNIQUE. UNIQUE or compound UNIQUE as indicated.
- BranchBudget.budget_month: simple, part of UNIQUE. UNIQUE or compound UNIQUE as indicated.
- BranchBudget.budget_category: simple, part of UNIQUE. UNIQUE or compound UNIQUE as indicated.
- ApprovalRequest.transfer_id: FK (CONCERNS_TRANSFER), UNIQUE where not NULL. Filtered unique index WHERE transfer_id IS NOT NULL.
- ApprovalRequest.procurement_order_id: FK (CONCERNS_ORDER), UNIQUE where not NULL. Filtered unique index WHERE procurement_order_id IS NOT NULL.
- ApprovalPolicy.request_type: simple, natural key (UNIQUE). UNIQUE or compound UNIQUE as indicated.
