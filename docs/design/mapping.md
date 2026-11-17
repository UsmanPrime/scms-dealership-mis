# ER and EER to relational mapping

We follow the Elmasri and Navathe mapping sequence. The local course chapters 3, 4, 5, 9, normalization slides and Lecture 8 were not present in the repository. We used the project documents and corrected ERD. No new n-ary relationship or surrogate key was invented.

## Step 1. Regular entities

We create 39 regular relations. Composite name and address components become atomic columns. Unstored derived attributes stay outside physical rows. Natural keys remain alternate keys; stable integer identifiers keep references narrow. StatusTransition retains its three-column natural primary key.

- Branch: PK (branch_id); transferred columns: branch_id, branch_code, name, branch_type, street, area, city, phone, opened_on, is_active, manager_employee_id, created_at. Natural key: branch_code (for example ISB-01 for Islamabad Blue Area, KHI-02 for Karachi Shahrah-e-Faisal). Surrogate: branch_id INT IDENTITY, because the code is shown to users and could be renamed.

- Employee: PK (employee_id); transferred columns: employee_id, employee_no, first_name, last_name, cnic_enc, cnic_hash, phone_enc, email, job_title, branch_id, hire_date, monthly_salary, is_active. Natural keys: employee_no, cnic_hash. Surrogate: employee_id INT IDENTITY, because the CNIC is sensitive and must never be used as a foreign key.

- AppUser: PK (app_user_id); transferred columns: app_user_id, username, password_hash, employee_id, role_id, is_active, failed_login_count, locked_until, last_login_at, password_changed_at, created_at. Natural key: username. Surrogate: app_user_id INT IDENTITY, because usernames can be changed and the key is stored in every audit row.

- Role: PK (role_id); transferred columns: role_id, role_name, db_role_name, description. Natural key: role_name. Surrogate: role_id INT IDENTITY, kept small because it is referenced by AppUser and ApprovalPolicy.

- Permission: PK (permission_id); transferred columns: permission_id, code, module, crud_type, description. Natural key: code. Surrogate: permission_id INT IDENTITY, so GRANTS rows stay narrow.

- ConsultantStatusHistory: PK (history_id); transferred columns: history_id, consultant_id, from_status, to_status, reason, changed_at, changed_by_user_id. Surrogate: history_id INT IDENTITY.

- Customer: PK (customer_id); transferred columns: customer_id, first_name, last_name, cnic_enc, cnic_hash, email, street, area, city, date_of_birth, customer_type, created_at. Natural key: cnic_hash (only once the CNIC is known). Surrogate: customer_id INT IDENTITY, because many inquiries arrive before the CNIC is given, and the CNIC is sensitive.

- Inquiry: PK (inquiry_id); transferred columns: inquiry_id, customer_id, preferred_branch_id, variant_id, inquiry_type, channel, payment_preference, lease_preapproved, budget_pkr, preferred_colour, inquiry_at, status, status_changed_at, lead_score, priority, score_updated_at, first_contact_at, closed_at, lost_reason, notes. Natural key: none (a customer can send the same request twice). Surrogate: inquiry_id BIGINT IDENTITY, because we load 300,000 rows for tests and production growth is high.

- InquiryStatusHistory: PK (history_id); transferred columns: history_id, inquiry_id, from_status, to_status, changed_at, changed_by_user_id. Surrogate: history_id BIGINT IDENTITY (about 1,000,000 rows in tests).

- ConsultantAssignment: PK (assignment_id); transferred columns: assignment_id, inquiry_id, consultant_id, assignment_method, assigned_by_user_id, assigned_at, ended_at, outcome. Surrogate: assignment_id INT IDENTITY. The natural key (inquiry_id, consultant_id, assigned_at) is too wide to reference.

- TestDrive: PK (test_drive_id); transferred columns: test_drive_id, inquiry_id, vehicle_id, consultant_id, scheduled_at, started_at, ended_at, status, driving_licence_enc, odometer_start_km, odometer_end_km, rating, feedback. Surrogate: test_drive_id INT IDENTITY. No natural key.

- TradeInValuation: PK (valuation_id); transferred columns: valuation_id, customer_id, inquiry_id, evaluator_employee_id, variant_id, registration_no, chassis_no, model_year, mileage_km, condition_grade, offered_price, internal_market_value, valued_at, valid_until, status, resulting_vehicle_id. Surrogate: valuation_id INT IDENTITY. The car's registration number is not a key, because the same car can be valued twice.

- Booking: PK (booking_id); transferred columns: booking_id, booking_no, inquiry_id, vehicle_id, consultant_id, branch_id, trade_in_valuation_id, list_price_at_booking, agreed_price, discount_amount, trade_in_credit, payment_mode, lease_bank, status, booked_at, confirmed_at, fully_paid_at, cancelled_at, cancel_reason, expected_delivery_date. Natural key: booking_no. Surrogate: booking_id INT IDENTITY, because booking_no is a formatted business string.

- Delivery: PK (delivery_id); transferred columns: delivery_id, booking_id, delivered_by_employee_id, delivered_at, odometer_km, registration_no, documents_handed, remarks. Surrogate: delivery_id INT IDENTITY. Natural key: booking_id (UNIQUE).

- Make: PK (make_id); transferred columns: make_id, name, country_of_origin, local_assembler. Natural key: name. Surrogate: make_id INT IDENTITY.

- VehicleModel: PK (model_id); transferred columns: model_id, make_id, model_name, body_type, segment. Surrogate: model_id INT IDENTITY.

- Variant: PK (variant_id); transferred columns: variant_id, model_id, variant_name, engine_cc, fuel_type, transmission, list_price, is_popular, min_branch_stock, is_active. Natural key: (model_id, variant_name). Surrogate: variant_id INT IDENTITY.

- Vehicle: PK (vehicle_id); transferred columns: vehicle_id, chassis_no, engine_no, variant_id, colour, model_year, condition, current_branch_id, status, status_changed_at, purchase_cost, asking_price, received_at, supplier_id, procurement_order_id, is_demo, row_ver. Natural keys: chassis_no and engine_no. Surrogate: vehicle_id INT IDENTITY, because the chassis number is a 17 character string and would make every foreign key and index wide.

- VehicleStatusHistory: PK (history_id); transferred columns: history_id, vehicle_id, from_status, to_status, branch_id, changed_at, changed_by_user_id. Surrogate: history_id BIGINT IDENTITY.

- VehicleTransfer: PK (transfer_id); transferred columns: transfer_id, vehicle_id, from_branch_id, to_branch_id, booking_id, reason, status, requested_at, dispatched_at, received_at, carrier, transport_cost. Surrogate: transfer_id INT IDENTITY. The requester is reached through the approval request (CONCERNS_TRANSFER), so we do not store it twice.

- InventoryItem: PK (item_id); transferred columns: item_id, sku, name, item_type, unit_of_measure, unit_cost, unit_price, default_reorder_level, is_popular, supplier_id, is_active. Natural key: sku. Surrogate: item_id INT IDENTITY.

- StockMovement: PK (movement_id); transferred columns: movement_id, item_id, branch_id, movement_type, quantity, unit_cost, moved_at, service_job_id, procurement_order_id, invoice_id, counterpart_branch_id, transfer_ref, performed_by_user_id, remarks. Surrogate: movement_id BIGINT IDENTITY.

- SystemAlert: PK (alert_id); transferred columns: alert_id, alert_type, severity, branch_id, item_id, variant_id, service_job_id, inquiry_id, message, raised_at, acknowledged_at, acknowledged_by_user_id. Surrogate: alert_id INT IDENTITY.

- Supplier: PK (supplier_id); transferred columns: supplier_id, name, supplier_type, ntn, city, contact_phone, is_active. Natural keys: name, ntn. Surrogate: supplier_id INT IDENTITY.

- ProcurementOrder: PK (procurement_order_id); transferred columns: procurement_order_id, po_no, supplier_id, branch_id, order_type, status, created_by_user_id, created_at, ordered_at, expected_at, received_at. Natural key: po_no. Surrogate: procurement_order_id INT IDENTITY.

- Workshop: PK (workshop_id); transferred columns: workshop_id, branch_id, name, manager_employee_id, opening_time, closing_time, is_active. Natural key: branch_id (one workshop per branch). Surrogate: workshop_id INT IDENTITY, so the weak ServiceBay key reads naturally as (workshop_id, bay_no).

- CustomerVehicle: PK (customer_vehicle_id); transferred columns: customer_vehicle_id, customer_id, vehicle_id, variant_id, chassis_no, registration_no, model_year, warranty_expires_on. Natural key: registration_no. Surrogate: customer_vehicle_id INT IDENTITY, because a new car may be serviced before it is registered.

- ServiceJob: PK (service_job_id); transferred columns: service_job_id, job_no, customer_vehicle_id, workshop_id, bay_no, inquiry_id, advisor_employee_id, job_type, priority, status, complaint, odometer_km, opened_at, promised_at, started_at, completed_at, closed_at, escalation_level, escalated_at, labour_charge. Natural key: job_no. Surrogate: service_job_id INT IDENTITY (80,000 rows in tests).

- Invoice: PK (invoice_id); transferred columns: invoice_id, invoice_no, booking_id, service_job_id, branch_id, issued_by_user_id, issued_at, tax_amount, total_amount, status. Natural key: invoice_no (for example INV-ISB01-2026-000123, from a SEQUENCE). Surrogate: invoice_id INT IDENTITY.

- Payment: PK (payment_id); transferred columns: payment_id, receipt_no, invoice_id, payment_type, method, amount, paid_at, received_by_user_id, installment_no, lease_bank, lease_reference_enc, lease_reference_hash, instrument_ref, approval_request_id. Natural key: receipt_no. Surrogate: payment_id INT IDENTITY.

- FinancialTransaction: PK (txn_id); transferred columns: txn_id, branch_id, txn_at, category, sub_category, direction, amount, payment_id, procurement_order_id, service_job_id, transfer_id, employee_id, reverses_txn_id, description, posted_by_user_id. Surrogate: txn_id BIGINT IDENTITY (500,000 rows in tests).

- BranchBudget: PK (budget_id); transferred columns: budget_id, branch_id, budget_month, budget_category, amount, set_by_user_id, set_at. Natural key: (branch_id, budget_month, budget_category). Surrogate: budget_id INT IDENTITY, kept short for alerts and reports.

- ApprovalRequest: PK (approval_request_id); transferred columns: approval_request_id, request_type, status, policy_id, requested_by_user_id, branch_id, booking_id, transfer_id, procurement_order_id, requested_amount, requested_discount_pct, reason, requested_at, decided_at, executed_at. Surrogate: approval_request_id INT IDENTITY. No natural key.

- ApprovalAction: PK (action_id); transferred columns: action_id, approval_request_id, action, acted_by_user_id, acted_at, comment. Surrogate: action_id INT IDENTITY.

- ApprovalPolicy: PK (policy_id); transferred columns: policy_id, request_type, threshold_amount, approver_role_id, is_active. Natural key: request_type. Surrogate: policy_id INT IDENTITY.

- AuditLog: PK (audit_id); transferred columns: audit_id, table_name, operation, key_value, old_values, new_values, app_user_id, db_login, host_name, logged_at. Surrogate: audit_id BIGINT IDENTITY.

- TransactionLog: PK (log_id); transferred columns: log_id, procedure_name, outcome, error_number, error_message, parameters, app_user_id, started_at, ended_at. Surrogate: log_id BIGINT IDENTITY.

- EventOutbox: PK (event_id); transferred columns: event_id, event_type, aggregate_type, aggregate_id, branch_id, payload, created_at, published_at. Surrogate: event_id BIGINT IDENTITY, which also gives the publishing order.

- StatusTransition: PK (entity_name, from_status, to_status); transferred columns: entity_name, from_status, to_status, performed_by. Key: (entity_name, from_status, to_status), a natural composite key. No surrogate: nothing references this table by key, and the natural key is short, stable and exactly what the trigger searches by. This is our example of where a natural key is the right choice.

## Step 2. Weak entities

We copy the owner key and combine it with the partial key: HAS_BAY gives ServiceBay(workshop_id,bay_no), ITEMISES gives InvoiceLine(invoice_id,line_no), and CONTAINS gives ProcurementOrderLine(procurement_order_id,line_no). The owner FK is mandatory. No extra identity is needed.

- ProcurementOrderLine: PK (procurement_order_id, line_no); transferred columns: procurement_order_id, line_no, item_id, variant_id, quantity, unit_cost, qty_received. Key: (procurement_order_id, line_no). No surrogate, because nothing else references a line.

- ServiceBay: PK (workshop_id, bay_no); transferred columns: workshop_id, bay_no, bay_type, bay_status. Key: (workshop_id, bay_no). No surrogate, to keep the textbook weak entity visible in the schema.

- InvoiceLine: PK (invoice_id, line_no); transferred columns: invoice_id, line_no, line_type, description, vehicle_id, item_id, quantity, unit_price. Key: (invoice_id, line_no).

## Step 3. Binary 1:1 relationships

The FK is placed in the dependent or many-side row. A NOT NULL FK enforces that row's mandatory parent. It cannot force a parent to have a child; minimum child counts need transaction-level procedures or triggers. Nullable 1:1 FKs require filtered unique indexes WHERE column IS NOT NULL, including R02, R70, R95 and R107.

| Relationship | FK placement | NULL | Enforcement and reason |
|---|---|---|---|
| R02 MANAGES | Branch.manager_employee_id to Employee | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R24 BECOMES | TradeInValuation.resulting_vehicle_id to Vehicle | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R29 TRADES_IN | Booking.trade_in_valuation_id to TradeInValuation | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R30 FULFILLED_BY | Delivery.booking_id to Booking | N | Unique on the non-NULL FK; stores the optional dependent link |
| R69 HOUSES | Workshop.branch_id to Branch | N | Unique on the non-NULL FK; stores the optional dependent link |
| R70 MANAGES_WORKSHOP | Workshop.manager_employee_id to Employee | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R73 IS_RECORD_OF | CustomerVehicle.vehicle_id to Vehicle | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R78 BOOKED_FROM | ServiceJob.inquiry_id to Inquiry | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R81 ISSUED_ON | Invoice.booking_id to Booking | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R82 BILLED_ON | Invoice.service_job_id to ServiceJob | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R90 REFUND_AUTHORISED_BY | Payment.approval_request_id to ApprovalRequest | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R91 POSTS | FinancialTransaction.payment_id to Payment | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R95 FOR_TRANSFER | FinancialTransaction.transfer_id to VehicleTransfer | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R106 CONCERNS_TRANSFER | ApprovalRequest.transfer_id to VehicleTransfer | Y | Unique on the non-NULL FK; stores the optional dependent link |
| R107 CONCERNS_ORDER | ApprovalRequest.procurement_order_id to ProcurementOrder | Y | Unique on the non-NULL FK; stores the optional dependent link |
## Step 4. Binary 1:N relationships

R03 maps AppUser.employee_id NOT NULL to Employee.employee_id without uniqueness: an employee can own many separate accounts.

| Relationship | FK placement | NULL | Enforcement and reason |
|---|---|---|---|
| R01 WORKS_AT | Employee.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R03 HAS_ACCOUNT | AppUser.employee_id to Employee | N | Many-side FK; repeated parent references allowed |
| R04 HAS_ROLE | AppUser.role_id to Role | N | Many-side FK; repeated parent references allowed |
| R07 TRACKS_AVAILABILITY | ConsultantStatusHistory.consultant_id to SalesConsultant | N | Many-side FK; repeated parent references allowed |
| R08 CHANGED_BY | ConsultantStatusHistory.changed_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R09 PLACES | Inquiry.customer_id to Customer | N | Many-side FK; repeated parent references allowed |
| R10 DIRECTED_TO | Inquiry.preferred_branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R11 INTERESTED_IN | Inquiry.variant_id to Variant | Y | Many-side FK; repeated parent references allowed |
| R12 LOGS_STATUS | InquiryStatusHistory.inquiry_id to Inquiry | N | Many-side FK; repeated parent references allowed |
| R13 CHANGED_BY | InquiryStatusHistory.changed_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R14 RECEIVES | ConsultantAssignment.inquiry_id to Inquiry | N | Many-side FK; repeated parent references allowed |
| R15 HANDLES | ConsultantAssignment.consultant_id to SalesConsultant | N | Many-side FK; repeated parent references allowed |
| R16 ASSIGNED_BY | ConsultantAssignment.assigned_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R17 LEADS_TO | TestDrive.inquiry_id to Inquiry | N | Many-side FK; repeated parent references allowed |
| R18 DRIVEN_IN | TestDrive.vehicle_id to Vehicle | N | Many-side FK; repeated parent references allowed |
| R19 CONDUCTS | TestDrive.consultant_id to SalesConsultant | N | Many-side FK; repeated parent references allowed |
| R20 VALUES | TradeInValuation.customer_id to Customer | N | Many-side FK; repeated parent references allowed |
| R21 VALUED_FOR | TradeInValuation.inquiry_id to Inquiry | Y | Many-side FK; repeated parent references allowed |
| R22 EVALUATES | TradeInValuation.evaluator_employee_id to Employee | N | Many-side FK; repeated parent references allowed |
| R23 VALUED_AS | TradeInValuation.variant_id to Variant | Y | Many-side FK; repeated parent references allowed |
| R25 RESULTS_IN | Booking.inquiry_id to Inquiry | N | Many-side FK; repeated parent references allowed |
| R26 RESERVES | Booking.vehicle_id to Vehicle | N | Many-side FK; repeated parent references allowed |
| R27 SELLS | Booking.consultant_id to SalesConsultant | N | Many-side FK; repeated parent references allowed |
| R28 BOOKED_AT | Booking.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R31 HANDS_OVER | Delivery.delivered_by_employee_id to Employee | N | Many-side FK; repeated parent references allowed |
| R32 PRODUCES | VehicleModel.make_id to Make | N | Many-side FK; repeated parent references allowed |
| R33 OFFERED_AS | Variant.model_id to VehicleModel | N | Many-side FK; repeated parent references allowed |
| R34 OF_VARIANT | Vehicle.variant_id to Variant | N | Many-side FK; repeated parent references allowed |
| R35 LOCATED_AT | Vehicle.current_branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R61 SUPPLIED_BY | Vehicle.supplier_id to Supplier | Y | Many-side FK; repeated parent references allowed |
| R68 RECEIVED_AS | Vehicle.procurement_order_id to ProcurementOrder | Y | Many-side FK; repeated parent references allowed |
| R37 INSPECTS | UsedVehicleDetail.inspected_by_employee_id to Employee | N | Many-side FK; repeated parent references allowed |
| R38 STATUS_LOGGED | VehicleStatusHistory.vehicle_id to Vehicle | N | Many-side FK; repeated parent references allowed |
| R39 LOGGED_AT_BRANCH | VehicleStatusHistory.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R40 CHANGED_BY | VehicleStatusHistory.changed_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R41 MOVES | VehicleTransfer.vehicle_id to Vehicle | N | Many-side FK; repeated parent references allowed |
| R42 SENDS | VehicleTransfer.from_branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R43 RECEIVES_TRANSFER | VehicleTransfer.to_branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R44 SERVES_BOOKING | VehicleTransfer.booking_id to Booking | Y | Many-side FK; repeated parent references allowed |
| R60 SUPPLIES | InventoryItem.supplier_id to Supplier | Y | Many-side FK; repeated parent references allowed |
| R47 RECORDS_MOVEMENT | StockMovement.item_id to InventoryItem | N | Many-side FK; repeated parent references allowed |
| R48 MOVEMENT_AT | StockMovement.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R50 CONSUMED_BY | StockMovement.service_job_id to ServiceJob | Y | Many-side FK; repeated parent references allowed |
| R51 RECEIVED_UNDER | StockMovement.procurement_order_id to ProcurementOrder | Y | Many-side FK; repeated parent references allowed |
| R52 SOLD_ON | StockMovement.invoice_id to Invoice | Y | Many-side FK; repeated parent references allowed |
| R49 TRANSFER_PEER | StockMovement.counterpart_branch_id to Branch | Y | Many-side FK; repeated parent references allowed |
| R53 PERFORMED_BY | StockMovement.performed_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R54 RAISED_FOR | SystemAlert.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R55 ABOUT_ITEM | SystemAlert.item_id to InventoryItem | Y | Many-side FK; repeated parent references allowed |
| R56 ABOUT_VARIANT | SystemAlert.variant_id to Variant | Y | Many-side FK; repeated parent references allowed |
| R57 ABOUT_JOB | SystemAlert.service_job_id to ServiceJob | Y | Many-side FK; repeated parent references allowed |
| R58 ABOUT_INQUIRY | SystemAlert.inquiry_id to Inquiry | Y | Many-side FK; repeated parent references allowed |
| R59 ACKNOWLEDGED_BY | SystemAlert.acknowledged_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R62 PLACED_WITH | ProcurementOrder.supplier_id to Supplier | N | Many-side FK; repeated parent references allowed |
| R63 ORDERED_FOR | ProcurementOrder.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R64 CREATED_BY | ProcurementOrder.created_by_user_id to AppUser | N | Many-side FK; repeated parent references allowed |
| R65 CONTAINS | ProcurementOrderLine.procurement_order_id to ProcurementOrder | N | Many-side FK; repeated parent references allowed |
| R66 ORDERS_ITEM | ProcurementOrderLine.item_id to InventoryItem | Y | Many-side FK; repeated parent references allowed |
| R67 ORDERS_VARIANT | ProcurementOrderLine.variant_id to Variant | Y | Many-side FK; repeated parent references allowed |
| R71 HAS_BAY | ServiceBay.workshop_id to Workshop | N | Many-side FK; repeated parent references allowed |
| R72 OWNS | CustomerVehicle.customer_id to Customer | N | Many-side FK; repeated parent references allowed |
| R74 SERVICED_AS | CustomerVehicle.variant_id to Variant | Y | Many-side FK; repeated parent references allowed |
| R75 SERVICES | ServiceJob.customer_vehicle_id to CustomerVehicle | N | Many-side FK; repeated parent references allowed |
| R76 PERFORMED_AT | ServiceJob.workshop_id to Workshop | N | Many-side FK; repeated parent references allowed |
| R77 OCCUPIES | ServiceJob.bay_no to ServiceBay | Y | Many-side FK; repeated parent references allowed |
| R79 ADVISES | ServiceJob.advisor_employee_id to Employee | Y | Many-side FK; repeated parent references allowed |
| R83 INVOICED_AT | Invoice.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R84 ISSUED_BY | Invoice.issued_by_user_id to AppUser | N | Many-side FK; repeated parent references allowed |
| R85 ITEMISES | InvoiceLine.invoice_id to Invoice | N | Many-side FK; repeated parent references allowed |
| R86 LINE_FOR_VEHICLE | InvoiceLine.vehicle_id to Vehicle | Y | Many-side FK; repeated parent references allowed |
| R87 LINE_FOR_ITEM | InvoiceLine.item_id to InventoryItem | Y | Many-side FK; repeated parent references allowed |
| R88 SETTLES | Payment.invoice_id to Invoice | N | Many-side FK; repeated parent references allowed |
| R89 RECEIVED_BY | Payment.received_by_user_id to AppUser | N | Many-side FK; repeated parent references allowed |
| R92 CHARGED_TO | FinancialTransaction.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R93 FOR_ORDER | FinancialTransaction.procurement_order_id to ProcurementOrder | Y | Many-side FK; repeated parent references allowed |
| R94 FOR_JOB | FinancialTransaction.service_job_id to ServiceJob | Y | Many-side FK; repeated parent references allowed |
| R96 PAYS_COMMISSION | FinancialTransaction.employee_id to Employee | Y | Many-side FK; repeated parent references allowed |
| R98 POSTED_BY | FinancialTransaction.posted_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R99 BUDGETED | BranchBudget.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R100 SET_BY | BranchBudget.set_by_user_id to AppUser | N | Many-side FK; repeated parent references allowed |
| R103 GOVERNED_BY | ApprovalRequest.policy_id to ApprovalPolicy | N | Many-side FK; repeated parent references allowed |
| R101 REQUESTS | ApprovalRequest.requested_by_user_id to AppUser | N | Many-side FK; repeated parent references allowed |
| R102 RAISED_AT | ApprovalRequest.branch_id to Branch | N | Many-side FK; repeated parent references allowed |
| R105 CONCERNS_BOOKING | ApprovalRequest.booking_id to Booking | Y | Many-side FK; repeated parent references allowed |
| R108 HAS_ACTION | ApprovalAction.approval_request_id to ApprovalRequest | N | Many-side FK; repeated parent references allowed |
| R109 DECIDES | ApprovalAction.acted_by_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R104 APPROVER_ROLE | ApprovalPolicy.approver_role_id to Role | N | Many-side FK; repeated parent references allowed |
| R110 PERFORMS | AuditLog.app_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
| R111 RUNS | TransactionLog.app_user_id to AppUser | Y | Many-side FK; repeated parent references allowed |
## Step 5. Binary M:N relationships

GRANTS becomes RolePermission(role_id,permission_id,granted_at). STOCKS becomes BranchStock(branch_id,item_id, quantities and reorder facts). USES becomes ServiceJobPart(service_job_id,item_id, issued/consumed/returned quantities, price, warranty and issue facts). Each pair is the composite PK because its attributes describe that pair.

- RolePermission: PK (role_id, permission_id); transferred columns: role_id, permission_id, granted_at. 

- BranchStock: PK (branch_id, item_id); transferred columns: branch_id, item_id, qty_on_hand, qty_reserved, reorder_level, last_movement_at. 

- ServiceJobPart: PK (service_job_id, item_id); transferred columns: service_job_id, item_id, qty_issued, qty_consumed, qty_returned, unit_price, is_warranty_claim, issued_at, issued_by_user_id. 

## Step 6. Multivalued phone

CustomerPhone uses (customer_id,phone_hash) as PK. The hash identifies a number within one customer without putting random ciphertext in the key. phone_enc, phone_type and is_primary belong to this pair. customer_id references Customer. A filtered unique index on customer_id WHERE is_primary = 1 permits at most one primary phone.

- CustomerPhone: PK (customer_id, phone_hash); transferred columns: customer_id, phone_hash, phone_enc, phone_type, is_primary. 

## Step 7. N-ary relationships

There is no genuine n-ary relationship. ConsultantAssignment has its own identity and history and references Inquiry and SalesConsultant. Branch is reached through the inquiry and employee. Step 7 creates zero relations.

## Step 8. EER specialization

We choose option 8A for all three specializations: retain a relation for the superclass and each subclass. Employee/SalesConsultant is disjoint and partial; Vehicle/UsedVehicleDetail is disjoint and partial; InventoryItem/Part/Accessory is disjoint and total. Subclass PKs are also superclass FKs. PK/FK constraints ensure existence and at most one row in each subclass. They do not enforce discriminator agreement or total/disjoint membership across Part and Accessory. Procedures and set based triggers must enforce those constraints. 8B loses nonmember rows in partial specializations; 8C creates nullable subtype columns; 8D is unnecessary for these disjoint types.

- SalesConsultant: PK (employee_id); transferred columns: employee_id, specialization, availability_status, discount_limit_pct, commission_rate_pct, max_open_leads, last_assigned_at, status_changed_at. Key: employee_id, shared with Employee. No surrogate of its own, because a subclass row is the same real world person as its superclass row.

- UsedVehicleDetail: PK (vehicle_id); transferred columns: vehicle_id, registration_no, registration_city, mileage_km, previous_owner_count, inspection_grade, inspected_on, inspected_by_employee_id, accident_history. Key: vehicle_id, shared with Vehicle.

- Part: PK (item_id); transferred columns: item_id, part_no, category, warranty_months, is_warranty_eligible. 

- Accessory: PK (item_id); transferred columns: item_id, accessory_type, brand, is_genuine, fitting_minutes. 

## Recursive relationship

R97 REVERSES maps FinancialTransaction.reverses_txn_id to FinancialTransaction.txn_id. Its nullable filtered unique index allows at most one reversal per original. A CHECK rejects self-reference; cross-row validation checks opposite direction and valid reversal amounts. This unary relationship adds no table.

## Complete reconciliation

39 regular + 3 weak + 4 subclass + 3 M:N + 1 multivalued = 50 relations. Step 3 and Step 4 add FKs, not relations. The dictionary supplies all CHECK and DEFAULT details.

| Relation | Step and source | PK | Foreign keys | Important uniqueness |
|---|---|---|---|---|
| Branch | 1: Branch | branch_id | manager_employee_id to Employee.employee_id | branch_code: simple, natural key (UNIQUE); manager_employee_id: FK (MANAGES), UNIQUE where not NULL |
| Employee | 1: Employee | employee_id | branch_id to Branch.branch_id | employee_no: simple, natural key (UNIQUE); cnic_hash: simple, natural key (UNIQUE); email: simple (UNIQUE) |
| SalesConsultant | 8: SalesConsultant | employee_id | employee_id to Employee.employee_id | PK only |
| AppUser | 1: AppUser | app_user_id | employee_id to Employee.employee_id; role_id to Role.role_id | username: simple, natural key (UNIQUE) |
| Role | 1: Role | role_id | None | role_name: simple, natural key (UNIQUE); db_role_name: simple (UNIQUE) |
| Permission | 1: Permission | permission_id | None | code: simple, natural key (UNIQUE) |
| ConsultantStatusHistory | 1: ConsultantStatusHistory | history_id | consultant_id to SalesConsultant.employee_id; changed_by_user_id to AppUser.app_user_id | PK only |
| Customer | 1: Customer | customer_id | None | cnic_hash: simple, natural key (UNIQUE where not NULL) |
| Inquiry | 1: Inquiry | inquiry_id | customer_id to Customer.customer_id; preferred_branch_id to Branch.branch_id; variant_id to Variant.variant_id | PK only |
| InquiryStatusHistory | 1: InquiryStatusHistory | history_id | inquiry_id to Inquiry.inquiry_id; changed_by_user_id to AppUser.app_user_id | PK only |
| ConsultantAssignment | 1: ConsultantAssignment | assignment_id | inquiry_id to Inquiry.inquiry_id; consultant_id to SalesConsultant.employee_id; assigned_by_user_id to AppUser.app_user_id | UNIQUE(inquiry_id,consultant_id,assigned_at); one open assignment per inquiry |
| TestDrive | 1: TestDrive | test_drive_id | inquiry_id to Inquiry.inquiry_id; vehicle_id to Vehicle.vehicle_id; consultant_id to SalesConsultant.employee_id | PK only |
| TradeInValuation | 1: TradeInValuation | valuation_id | customer_id to Customer.customer_id; inquiry_id to Inquiry.inquiry_id; evaluator_employee_id to Employee.employee_id; variant_id to Variant.variant_id; resulting_vehicle_id to Vehicle.vehicle_id | resulting_vehicle_id: FK (BECOMES), UNIQUE where not NULL |
| Booking | 1: Booking | booking_id | inquiry_id to Inquiry.inquiry_id; vehicle_id to Vehicle.vehicle_id; consultant_id to SalesConsultant.employee_id; branch_id to Branch.branch_id; trade_in_valuation_id to TradeInValuation.valuation_id | booking_no: simple, natural key (UNIQUE); trade_in_valuation_id: FK (TRADES_IN), UNIQUE where not NULL |
| Delivery | 1: Delivery | delivery_id | booking_id to Booking.booking_id; delivered_by_employee_id to Employee.employee_id | booking_id: FK (FULFILLED_BY), UNIQUE |
| Make | 1: Make | make_id | None | name: simple, natural key (UNIQUE) |
| VehicleModel | 1: VehicleModel | model_id | make_id to Make.make_id | model_name: simple, UNIQUE with make_id |
| Variant | 1: Variant | variant_id | model_id to VehicleModel.model_id | variant_name: simple, UNIQUE with model_id |
| Vehicle | 1: Vehicle | vehicle_id | variant_id to Variant.variant_id; current_branch_id to Branch.branch_id; supplier_id to Supplier.supplier_id; procurement_order_id to ProcurementOrder.procurement_order_id | chassis_no: simple, natural key (UNIQUE); engine_no: simple, natural key (UNIQUE) |
| UsedVehicleDetail | 8: UsedVehicleDetail | vehicle_id | vehicle_id to Vehicle.vehicle_id; inspected_by_employee_id to Employee.employee_id | registration_no: simple (UNIQUE) |
| VehicleStatusHistory | 1: VehicleStatusHistory | history_id | vehicle_id to Vehicle.vehicle_id; branch_id to Branch.branch_id; changed_by_user_id to AppUser.app_user_id | PK only |
| VehicleTransfer | 1: VehicleTransfer | transfer_id | vehicle_id to Vehicle.vehicle_id; from_branch_id to Branch.branch_id; to_branch_id to Branch.branch_id; booking_id to Booking.booking_id | PK only |
| InventoryItem | 1: InventoryItem | item_id | supplier_id to Supplier.supplier_id | sku: simple, natural key (UNIQUE) |
| Part | 8: Part | item_id | item_id to InventoryItem.item_id | part_no: simple (UNIQUE) |
| Accessory | 8: Accessory | item_id | item_id to InventoryItem.item_id | PK only |
| StockMovement | 1: StockMovement | movement_id | item_id to InventoryItem.item_id; branch_id to Branch.branch_id; service_job_id to ServiceJob.service_job_id; procurement_order_id to ProcurementOrder.procurement_order_id; invoice_id to Invoice.invoice_id; counterpart_branch_id to Branch.branch_id; performed_by_user_id to AppUser.app_user_id | PK only |
| SystemAlert | 1: SystemAlert | alert_id | branch_id to Branch.branch_id; item_id to InventoryItem.item_id; variant_id to Variant.variant_id; service_job_id to ServiceJob.service_job_id; inquiry_id to Inquiry.inquiry_id; acknowledged_by_user_id to AppUser.app_user_id | PK only |
| Supplier | 1: Supplier | supplier_id | None | name: simple, natural key (UNIQUE); ntn: simple, natural key (UNIQUE where not NULL) |
| ProcurementOrder | 1: ProcurementOrder | procurement_order_id | supplier_id to Supplier.supplier_id; branch_id to Branch.branch_id; created_by_user_id to AppUser.app_user_id | po_no: simple, natural key (UNIQUE) |
| ProcurementOrderLine | 2: ProcurementOrderLine | procurement_order_id, line_no | procurement_order_id to ProcurementOrder.procurement_order_id; item_id to InventoryItem.item_id; variant_id to Variant.variant_id | PK only |
| Workshop | 1: Workshop | workshop_id | branch_id to Branch.branch_id; manager_employee_id to Employee.employee_id | branch_id: FK (HOUSES), UNIQUE; manager_employee_id: FK (MANAGES_WORKSHOP), UNIQUE where not NULL |
| ServiceBay | 2: ServiceBay | workshop_id, bay_no | workshop_id to Workshop.workshop_id | PK only |
| CustomerVehicle | 1: CustomerVehicle | customer_vehicle_id | customer_id to Customer.customer_id; vehicle_id to Vehicle.vehicle_id; variant_id to Variant.variant_id | vehicle_id: FK (IS_RECORD_OF), UNIQUE where not NULL; registration_no: simple, natural key (UNIQUE where not NULL) |
| ServiceJob | 1: ServiceJob | service_job_id | customer_vehicle_id to CustomerVehicle.customer_vehicle_id; workshop_id to Workshop.workshop_id; (workshop_id,bay_no) to ServiceBay(workshop_id,bay_no); inquiry_id to Inquiry.inquiry_id; advisor_employee_id to Employee.employee_id | job_no: simple, natural key (UNIQUE); inquiry_id: FK (BOOKED_FROM), UNIQUE where not NULL |
| Invoice | 1: Invoice | invoice_id | booking_id to Booking.booking_id; service_job_id to ServiceJob.service_job_id; branch_id to Branch.branch_id; issued_by_user_id to AppUser.app_user_id | invoice_no: simple, natural key (UNIQUE); booking_id: FK (ISSUED_ON), UNIQUE where not NULL; service_job_id: FK (BILLED_ON), UNIQUE where not NULL |
| InvoiceLine | 2: InvoiceLine | invoice_id, line_no | invoice_id to Invoice.invoice_id; vehicle_id to Vehicle.vehicle_id; item_id to InventoryItem.item_id | PK only |
| Payment | 1: Payment | payment_id | invoice_id to Invoice.invoice_id; received_by_user_id to AppUser.app_user_id; approval_request_id to ApprovalRequest.approval_request_id | receipt_no: simple, natural key (UNIQUE); approval_request_id: FK (REFUND_AUTHORISED_BY), UNIQUE where not NULL |
| FinancialTransaction | 1: FinancialTransaction | txn_id | branch_id to Branch.branch_id; payment_id to Payment.payment_id; procurement_order_id to ProcurementOrder.procurement_order_id; service_job_id to ServiceJob.service_job_id; transfer_id to VehicleTransfer.transfer_id; employee_id to Employee.employee_id; reverses_txn_id to FinancialTransaction.txn_id; posted_by_user_id to AppUser.app_user_id | payment_id: FK (POSTS), UNIQUE where not NULL; transfer_id: FK (FOR_TRANSFER), UNIQUE where not NULL; reverses_txn_id: FK (REVERSES, recursive), UNIQUE where not NULL |
| BranchBudget | 1: BranchBudget | budget_id | branch_id to Branch.branch_id; set_by_user_id to AppUser.app_user_id | branch_id: FK (BUDGETED), part of UNIQUE; budget_month: simple, part of UNIQUE; budget_category: simple, part of UNIQUE |
| ApprovalRequest | 1: ApprovalRequest | approval_request_id | policy_id to ApprovalPolicy.policy_id; requested_by_user_id to AppUser.app_user_id; branch_id to Branch.branch_id; booking_id to Booking.booking_id; transfer_id to VehicleTransfer.transfer_id; procurement_order_id to ProcurementOrder.procurement_order_id | transfer_id: FK (CONCERNS_TRANSFER), UNIQUE where not NULL; procurement_order_id: FK (CONCERNS_ORDER), UNIQUE where not NULL |
| ApprovalAction | 1: ApprovalAction | action_id | approval_request_id to ApprovalRequest.approval_request_id; acted_by_user_id to AppUser.app_user_id | PK only |
| ApprovalPolicy | 1: ApprovalPolicy | policy_id | approver_role_id to Role.role_id | request_type: simple, natural key (UNIQUE) |
| AuditLog | 1: AuditLog | audit_id | app_user_id to AppUser.app_user_id | PK only |
| TransactionLog | 1: TransactionLog | log_id | app_user_id to AppUser.app_user_id | PK only |
| EventOutbox | 1: EventOutbox | event_id | None | PK only |
| StatusTransition | 1: StatusTransition | entity_name, from_status, to_status | None | PK only |
| CustomerPhone | 6: Customer.phone | customer_id, phone_hash | customer_id to Customer.customer_id | PK only |
| RolePermission | 5: GRANTS | role_id, permission_id | role_id to Role.role_id; permission_id to Permission.permission_id | PK only |
| BranchStock | 5: STOCKS | branch_id, item_id | branch_id to Branch.branch_id; item_id to InventoryItem.item_id | PK only |
| ServiceJobPart | 5: USES | service_job_id, item_id | service_job_id to ServiceJob.service_job_id; item_id to Part.item_id; issued_by_user_id to AppUser.app_user_id | PK only |
## Atomic permission mapping and constraint layers

Permission remains keyed by permission_id with unique code and one CHAR(1) crud_type. GRANTS still maps to RolePermission(role_id,permission_id,granted_at). Section 7 of the model and permission_seed_manifest.json give the exact atomic catalogue and grants. No new table, column, relationship or scope field was introduced. Runtime resource predicates and column restrictions are enforced by views/procedures using SESSION_CONTEXT; a grant alone is insufficient. See authorization_scopes.md and constraint_audit.md for the completed enforcement and NULL-semantics audit.
