# SCMS relational schema data dictionary

We mapped the corrected conceptual model into 50 relations. The companion Relational_Schema.pdf contains five actual schema diagram pages. Relational_Schema_Tables.pdf contains this full dictionary.

Money is DECIMAL(14,2), timestamps are UTC DATETIME2(3), ciphertext is VARBINARY(256), hashes are CHAR(64), and Vehicle.row_ver is ROWVERSION. IDENTITY is a key generation property, not a separate column. SQL DDL is deferred to Phase 3.

## Branch

PK: (branch_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| branch_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| branch_code | VARCHAR(6) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE '[A-Z][A-Z][A-Z]-[0-9][0-9]' | None | Branch code. Visibility: none |
| name | VARCHAR(100) | NOT NULL | None | LEN(name) >= 3 | None | Name. Visibility: none |
| branch_type | VARCHAR(10) | NOT NULL | None | IN ('Showroom','Warehouse') | 'Showroom' | Branch type. Visibility: none |
| street | VARCHAR(150) | NOT NULL | None | None | None | Street. Visibility: none |
| area | VARCHAR(80) | NULL | None | None | None | Area. Visibility: none |
| city | VARCHAR(40) | NOT NULL | None | None | None | City. Visibility: none |
| phone | VARCHAR(15) | NULL | None | None | None | Phone. Visibility: none |
| opened_on | DATE | NOT NULL | None | None | None | Opened on. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |
| manager_employee_id | INT | NULL | FK to Employee.employee_id; FK (MANAGES), UNIQUE where not NULL | None | None | References Employee.employee_id. Visibility: none |
| created_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Created at. Visibility: none |

Key and purpose notes: Purpose: a physical site of the dealership chain, either a showroom or a warehouse, in a Pakistani city. Natural key: branch_code (for example ISB-01 for Islamabad Blue Area, KHI-02 for Karachi Shahrah-e-Faisal). Surrogate: branch_id INT IDENTITY, because the code is shown to users and could be renamed.

Conceptual derived values not stored: employee_count.

## Employee

PK: (employee_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| employee_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| employee_no | VARCHAR(10) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE 'EMP-[0-9][0-9][0-9][0-9][0-9]' | None | Employee no. Visibility: none |
| first_name | NVARCHAR(50) | NOT NULL | None | None | None | First name. Visibility: none |
| last_name | NVARCHAR(50) | NOT NULL | None | None | None | Last name. Visibility: none |
| cnic_enc | VARBINARY(256) | NOT NULL | None | None | None | Cnic enc. Visibility: encrypted |
| cnic_hash | CHAR(64) | NOT NULL | ; simple, natural key (UNIQUE) | LEN = 64 | None | Cnic hash. Visibility: hashed |
| phone_enc | VARBINARY(256) | NULL | None | None | None | Phone enc. Visibility: encrypted |
| email | VARCHAR(120) | NOT NULL | ; simple (UNIQUE) | LIKE '%_@_%._%' | None | Email. Visibility: masked |
| job_title | VARCHAR(20) | NOT NULL | None | IN ('SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer','BranchManager','Administrator','Technician','ServiceAdvisor') | None | Job title. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| hire_date | DATE | NOT NULL | None | hire_date >= '2000-01-01' | None | Hire date. Visibility: none |
| monthly_salary | DECIMAL(14,2) | NULL | None | >= 0 | None | Monthly salary in PKR. Visibility: masked (Admin and Finance only) |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |

Key and purpose notes: Purpose: every staff member of the chain, whether or not they log in. Natural keys: employee_no, cnic_hash. Surrogate: employee_id INT IDENTITY, because the CNIC is sensitive and must never be used as a foreign key.

Conceptual derived values not stored: years_of_service.

## SalesConsultant

PK: (employee_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| employee_id | INT | NOT NULL | PK; FK to Employee.employee_id | None | None | References Employee.employee_id. Visibility: none |
| specialization | VARCHAR(12) | NOT NULL | None | IN ('NewCars','UsedCars','Commercial','Financing') | None | Specialization. Visibility: none |
| availability_status | VARCHAR(10) | NOT NULL | None | IN ('Available','Assigned','Busy','Completed') | 'Available' | Availability status. Visibility: none |
| discount_limit_pct | DECIMAL(5,2) | NOT NULL | None | BETWEEN 0 AND 15 | 2.00 | Discount limit pct. Visibility: none |
| commission_rate_pct | DECIMAL(5,2) | NOT NULL | None | BETWEEN 0 AND 5 | 0.50 | Commission rate pct. Visibility: masked (hidden from other consultants) |
| max_open_leads | TINYINT | NOT NULL | None | BETWEEN 1 AND 50 | 8 | Max open leads. Visibility: none |
| last_assigned_at | DATETIME2(3) | NULL | None | None | None | Last assigned at. Visibility: none |
| status_changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Status changed at. Visibility: none |

Key and purpose notes: Purpose: the extra facts we keep only for employees who sell cars. Key: employee_id, shared with Employee. No surrogate of its own, because a subclass row is the same real world person as its superclass row.

Conceptual derived values not stored: open_lead_count, units_sold.

## AppUser

PK: (app_user_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| app_user_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| username | VARCHAR(40) | NOT NULL | ; simple, natural key (UNIQUE) | LEN >= 4 AND username NOT LIKE '%[^a-z0-9._]%' | None | Username. Visibility: none |
| password_hash | CHAR(60) | NOT NULL | None | LIKE '$2[aby]$%' | None | Password hash. Visibility: hashed (bcrypt cost 12) |
| employee_id | INT | NOT NULL | FK to Employee.employee_id | None | None | References Employee.employee_id. Visibility: none |
| role_id | INT | NOT NULL | FK to Role.role_id | None | None | References Role.role_id. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |
| failed_login_count | TINYINT | NOT NULL | None | BETWEEN 0 AND 20 | 0 | Failed login count. Visibility: none |
| locked_until | DATETIME2(3) | NULL | None | None | None | Locked until. Visibility: none |
| last_login_at | DATETIME2(3) | NULL | None | None | None | Last login at. Visibility: none |
| password_changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Password changed at. Visibility: none |
| created_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Created at. Visibility: none |

Key and purpose notes: Purpose: one login account of an employee. This is the "User" of the rubric. An employee may have several accounts for different roles (OQ2). Every account belongs to exactly one employee and holds exactly one role; employee_id is not UNIQUE. Natural key: username. Surrogate: app_user_id INT IDENTITY, because usernames can be changed and the key is stored in every audit row.

Conceptual derived values not stored: is_locked.

## Role

PK: (role_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| role_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| role_name | VARCHAR(30) | NOT NULL | ; simple, natural key (UNIQUE) | IN ('Administrator','SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer') | None | Role name. Visibility: none |
| db_role_name | VARCHAR(40) | NOT NULL | ; simple (UNIQUE) | LIKE 'db_role_%' | None | Db role name. Visibility: none |
| description | NVARCHAR(200) | NULL | None | None | None | Description. Visibility: none |

Key and purpose notes: Purpose: one of the five job roles that group permissions. Natural key: role_name. Surrogate: role_id INT IDENTITY, kept small because it is referenced by AppUser and ApprovalPolicy.

Conceptual derived values not stored: None.

## Permission

PK: (permission_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| permission_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| code | VARCHAR(60) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE '%_._%' | None | Code. Visibility: none |
| module | VARCHAR(30) | NOT NULL | None | None | None | Module. Visibility: none |
| crud_type | CHAR(1) | NOT NULL | None | IN ('C','R','U','D') | None | Crud type. Visibility: none |
| description | NVARCHAR(200) | NULL | None | None | None | Description. Visibility: none |

Key and purpose notes: Purpose: one fine grained action written as module.action, such as booking.create or vehicle.cost.read. Natural key: code. Surrogate: permission_id INT IDENTITY, so GRANTS rows stay narrow.

Conceptual derived values not stored: None.

## ConsultantStatusHistory

PK: (history_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| history_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| consultant_id | INT | NOT NULL | FK to SalesConsultant.employee_id | None | None | References SalesConsultant.employee_id. Visibility: none |
| from_status | VARCHAR(10) | NULL | None | same list as availability_status | None | From status. Visibility: none |
| to_status | VARCHAR(10) | NOT NULL | None | same list as availability_status | None | To status. Visibility: none |
| reason | VARCHAR(30) | NOT NULL | None | IN ('LeadAssigned','CapacityReached','TestDriveStarted','TestDriveEnded','LeadClosed','ManualReset') | None | Reason. Visibility: none |
| changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Changed at. Visibility: none |
| changed_by_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |

Key and purpose notes: Purpose: every change of a consultant's availability status, so we can see time spent Available, Assigned, Busy and Completed. Surrogate: history_id INT IDENTITY.

Conceptual derived values not stored: None.

## Customer

PK: (customer_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| customer_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| first_name | NVARCHAR(50) | NOT NULL | None | None | None | First name. Visibility: none |
| last_name | NVARCHAR(50) | NOT NULL | None | None | None | Last name. Visibility: none |
| cnic_enc | VARBINARY(256) | NULL | None | None | None | Cnic enc. Visibility: encrypted |
| cnic_hash | CHAR(64) | NULL | ; simple, natural key (UNIQUE where not NULL) | LEN = 64 | None | Cnic hash. Visibility: hashed |
| email | VARCHAR(120) | NULL | None | LIKE '%_@_%._%' | None | Email. Visibility: masked |
| street | NVARCHAR(150) | NULL | None | None | None | Street. Visibility: masked |
| area | NVARCHAR(80) | NULL | None | None | None | Area. Visibility: none |
| city | VARCHAR(40) | NOT NULL | None | None | None | City. Visibility: none |
| date_of_birth | DATE | NULL | None | >= '1920-01-01' | None | Date of birth. Visibility: none |
| customer_type | VARCHAR(10) | NOT NULL | None | IN ('Individual','Corporate') | 'Individual' | Customer type. Visibility: none |
| created_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Created at. Visibility: none |

Key and purpose notes: Purpose: a person or company that inquires, buys or brings a car for service. Natural key: cnic_hash (only once the CNIC is known). Surrogate: customer_id INT IDENTITY, because many inquiries arrive before the CNIC is given, and the CNIC is sensitive.

Conceptual derived values not stored: age.

## Inquiry

PK: (inquiry_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| inquiry_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| customer_id | INT | NOT NULL | FK to Customer.customer_id | None | None | References Customer.customer_id. Visibility: none |
| preferred_branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| variant_id | INT | NULL | FK to Variant.variant_id | NOT NULL unless inquiry_type = 'Service' | None | References Variant.variant_id. Visibility: none |
| inquiry_type | VARCHAR(10) | NOT NULL | None | IN ('TestDrive','Purchase','TradeIn','Service') | None | Inquiry type. Visibility: none |
| channel | VARCHAR(10) | NOT NULL | None | IN ('Website','MobileApp','CallCentre','WalkIn') | None | Channel. Visibility: none |
| payment_preference | VARCHAR(11) | NOT NULL | None | IN ('Cash','BankLease','Installment','Undecided') | 'Undecided' | Payment preference. Visibility: none |
| lease_preapproved | BIT | NOT NULL | None | 1 only when payment_preference = 'BankLease' | 0 | Lease preapproved. Visibility: none |
| budget_pkr | DECIMAL(14,2) | NULL | None | > 0 | None | Budget pkr in PKR. Visibility: none |
| preferred_colour | VARCHAR(30) | NULL | None | None | None | Preferred colour. Visibility: none |
| inquiry_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Inquiry at. Visibility: none |
| status | VARCHAR(11) | NOT NULL | None | IN ('New','Contacted','TestDrive','Negotiation','Booked','Delivered','Lost') | 'New' | Status. Visibility: none |
| status_changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Status changed at. Visibility: none |
| lead_score | TINYINT | NOT NULL | None | BETWEEN 0 AND 100 | 0 | Lead score. Visibility: none |
| priority | VARCHAR(4) | NOT NULL | None | IN ('Hot','Warm','Cold') | 'Cold' | Priority. Visibility: none |
| score_updated_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Score updated at. Visibility: none |
| first_contact_at | DATETIME2(3) | NULL | None | >= inquiry_at | None | First contact at. Visibility: none |
| closed_at | DATETIME2(3) | NULL | None | >= inquiry_at | None | Closed at. Visibility: none |
| lost_reason | VARCHAR(20) | NULL | None | IN ('PriceTooHigh','BoughtElsewhere','FinancingRejected','NoResponse','ChangedMind','StockUnavailable','BookingCancelled','Other'); NOT NULL exactly when status = 'Lost' | None | Lost reason. Visibility: none |
| notes | NVARCHAR(500) | NULL | None | None | None | Notes. Visibility: none |

Key and purpose notes: Purpose: one lead or request from a customer through any channel. This is the hot insert table. Natural key: none (a customer can send the same request twice). Surrogate: inquiry_id BIGINT IDENTITY, because we load 300,000 rows for tests and production growth is high.

Conceptual derived values not stored: response_minutes.

## InquiryStatusHistory

PK: (history_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| history_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| inquiry_id | BIGINT | NOT NULL | FK to Inquiry.inquiry_id | None | None | References Inquiry.inquiry_id. Visibility: none |
| from_status | VARCHAR(11) | NULL | None | Inquiry status list | None | From status. Visibility: none |
| to_status | VARCHAR(11) | NOT NULL | None | Inquiry status list | None | To status. Visibility: none |
| changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Changed at. Visibility: none |
| changed_by_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |

Key and purpose notes: Purpose: one row per status change of an inquiry. It drives lead response time and funnel analytics. Surrogate: history_id BIGINT IDENTITY (about 1,000,000 rows in tests).

Conceptual derived values not stored: None.

## ConsultantAssignment

PK: (assignment_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| assignment_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| inquiry_id | BIGINT | NOT NULL | FK to Inquiry.inquiry_id | None | None | References Inquiry.inquiry_id. Visibility: none |
| consultant_id | INT | NOT NULL | FK to SalesConsultant.employee_id | None | None | References SalesConsultant.employee_id. Visibility: none |
| assignment_method | VARCHAR(6) | NOT NULL | None | IN ('Auto','Manual') | 'Auto' | Assignment method. Visibility: none |
| assigned_by_user_id | INT | NULL | FK to AppUser.app_user_id | NOT NULL when assignment_method = 'Manual' | None | References AppUser.app_user_id. Visibility: none |
| assigned_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Assigned at. Visibility: none |
| ended_at | DATETIME2(3) | NULL | None | >= assigned_at | None | Ended at. Visibility: none |
| outcome | VARCHAR(10) | NULL | None | IN ('Delivered','Lost','Reassigned','Service'); NOT NULL exactly when ended_at is NOT NULL | None | Outcome. Visibility: none |

Key and purpose notes: Purpose: records that one consultant handled one inquiry for a period, and how it ended. It gives the historical tracking of who worked which lead. Surrogate: assignment_id INT IDENTITY. The natural key (inquiry_id, consultant_id, assigned_at) is too wide to reference.

Conceptual derived values not stored: is_open.

## TestDrive

PK: (test_drive_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| test_drive_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| inquiry_id | BIGINT | NOT NULL | FK to Inquiry.inquiry_id | None | None | References Inquiry.inquiry_id. Visibility: none |
| vehicle_id | INT | NOT NULL | FK to Vehicle.vehicle_id | None | None | References Vehicle.vehicle_id. Visibility: none |
| consultant_id | INT | NOT NULL | FK to SalesConsultant.employee_id | None | None | References SalesConsultant.employee_id. Visibility: none |
| scheduled_at | DATETIME2(3) | NOT NULL | None | None | None | Scheduled at. Visibility: none |
| started_at | DATETIME2(3) | NULL | None | None | None | Started at. Visibility: none |
| ended_at | DATETIME2(3) | NULL | None | >= started_at | None | Ended at. Visibility: none |
| status | VARCHAR(10) | NOT NULL | None | IN ('Scheduled','InProgress','Completed','NoShow','Cancelled') | 'Scheduled' | Status. Visibility: none |
| driving_licence_enc | VARBINARY(256) | NULL | None | NOT NULL once status is InProgress | None | Driving licence enc. Visibility: encrypted |
| odometer_start_km | INT | NULL | None | >= 0 | None | Odometer start km. Visibility: none |
| odometer_end_km | INT | NULL | None | >= odometer_start_km | None | Odometer end km. Visibility: none |
| rating | TINYINT | NULL | None | BETWEEN 1 AND 5 | None | Rating. Visibility: none |
| feedback | NVARCHAR(500) | NULL | None | None | None | Feedback. Visibility: none |

Key and purpose notes: Purpose: a scheduled or completed test drive of a demo or stock car for an inquiry. Surrogate: test_drive_id INT IDENTITY. No natural key.

Conceptual derived values not stored: None.

## TradeInValuation

PK: (valuation_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| valuation_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| customer_id | INT | NOT NULL | FK to Customer.customer_id | None | None | References Customer.customer_id. Visibility: none |
| inquiry_id | BIGINT | NULL | FK to Inquiry.inquiry_id | None | None | References Inquiry.inquiry_id. Visibility: none |
| evaluator_employee_id | INT | NOT NULL | FK to Employee.employee_id | None | None | References Employee.employee_id. Visibility: none |
| variant_id | INT | NULL | FK to Variant.variant_id | None | None | References Variant.variant_id. Visibility: none |
| registration_no | VARCHAR(15) | NOT NULL | None | LIKE '[A-Z]%-[0-9]%' | None | Registration no. Visibility: none |
| chassis_no | VARCHAR(17) | NOT NULL | None | LEN BETWEEN 11 AND 17 | None | Chassis no. Visibility: none |
| model_year | SMALLINT | NOT NULL | None | BETWEEN 1990 AND 2027 | None | Model year. Visibility: none |
| mileage_km | INT | NOT NULL | None | >= 0 | None | Mileage km. Visibility: none |
| condition_grade | CHAR(1) | NOT NULL | None | IN ('A','B','C','D') | None | Condition grade. Visibility: none |
| offered_price | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Offered price in PKR. Visibility: none |
| internal_market_value | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Internal market value in PKR. Visibility: masked (hidden from consultants) |
| valued_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Valued at. Visibility: none |
| valid_until | DATE | NOT NULL | None | None | None | Valid until. Visibility: none |
| status | VARCHAR(8) | NOT NULL | None | IN ('Offered','Accepted','Rejected','Expired') | 'Offered' | Status. Visibility: none |
| resulting_vehicle_id | INT | NULL | FK to Vehicle.vehicle_id; FK (BECOMES), UNIQUE where not NULL | NOT NULL only when status = 'Accepted' | None | References Vehicle.vehicle_id. Visibility: none |

Key and purpose notes: Purpose: our valuation of a customer's old car offered in part exchange. Surrogate: valuation_id INT IDENTITY. The car's registration number is not a key, because the same car can be valued twice.

Conceptual derived values not stored: expected_margin.

## Booking

PK: (booking_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| booking_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| booking_no | VARCHAR(20) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE 'BK-[0-9][0-9][0-9][0-9]-%' | None | Booking no. Visibility: none |
| inquiry_id | BIGINT | NOT NULL | FK to Inquiry.inquiry_id | None | None | References Inquiry.inquiry_id. Visibility: none |
| vehicle_id | INT | NOT NULL | FK to Vehicle.vehicle_id | None | None | References Vehicle.vehicle_id. Visibility: none |
| consultant_id | INT | NOT NULL | FK to SalesConsultant.employee_id | None | None | References SalesConsultant.employee_id. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| trade_in_valuation_id | INT | NULL | FK to TradeInValuation.valuation_id; FK (TRADES_IN), UNIQUE where not NULL | None | None | References TradeInValuation.valuation_id. Visibility: none |
| list_price_at_booking | DECIMAL(14,2) | NOT NULL | None | > 0 | None | List price at booking in PKR. Visibility: none |
| agreed_price | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Agreed price in PKR. Visibility: none |
| discount_amount | DECIMAL(14,2) | NOT NULL | None | >= 0 AND < agreed_price | 0 | Discount amount in PKR. Visibility: none |
| trade_in_credit | DECIMAL(14,2) | NOT NULL | None | >= 0; 0 when trade_in_valuation_id is NULL | 0 | Trade in credit in PKR. Visibility: none |
| payment_mode | VARCHAR(11) | NOT NULL | None | IN ('Cash','BankLease','Installment') | None | Payment mode. Visibility: none |
| lease_bank | VARCHAR(12) | NULL | None | IN ('Meezan','HBL','MCB','BankAlfalah','UBL'); NOT NULL when payment_mode = 'BankLease' | None | Lease bank. Visibility: none |
| status | VARCHAR(10) | NOT NULL | None | IN ('Pending','Confirmed','Delivered','Cancelled') | 'Pending' | Status. Visibility: none |
| booked_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Booked at. Visibility: none |
| confirmed_at | DATETIME2(3) | NULL | None | >= booked_at | None | Confirmed at. Visibility: none |
| fully_paid_at | DATETIME2(3) | NULL | None | NOT NULL only when status IN ('Confirmed','Delivered') | None | Fully paid at. Visibility: none |
| cancelled_at | DATETIME2(3) | NULL | None | NOT NULL exactly when status = 'Cancelled' | None | Cancelled at. Visibility: none |
| cancel_reason | VARCHAR(18) | NULL | None | IN ('CustomerRequest','Expired','FinancingRejected','DiscountRejected','Other'); NOT NULL exactly when status = 'Cancelled' | None | Cancel reason. Visibility: none |
| expected_delivery_date | DATE | NULL | None | None | None | Expected delivery date. Visibility: none |

Key and purpose notes: Purpose: a customer's commitment to buy one specific vehicle at an agreed price. Natural key: booking_no. Surrogate: booking_id INT IDENTITY, because booking_no is a formatted business string.

Conceptual derived values not stored: discount_pct, net_payable, amount_paid, balance_due.

## Delivery

PK: (delivery_id). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| delivery_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| booking_id | INT | NOT NULL | FK to Booking.booking_id; FK (FULFILLED_BY), UNIQUE | None | None | References Booking.booking_id. Visibility: none |
| delivered_by_employee_id | INT | NOT NULL | FK to Employee.employee_id | None | None | References Employee.employee_id. Visibility: none |
| delivered_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Delivered at. Visibility: none |
| odometer_km | INT | NOT NULL | None | >= 0 | 0 | Odometer km. Visibility: none |
| registration_no | VARCHAR(15) | NULL | None | None | None | Registration no. Visibility: none |
| documents_handed | BIT | NOT NULL | None | None | 0 | Documents handed. Visibility: none |
| remarks | NVARCHAR(300) | NULL | None | None | None | Remarks. Visibility: none |

Key and purpose notes: Purpose: the handover of a sold vehicle to the customer. Surrogate: delivery_id INT IDENTITY. Natural key: booking_id (UNIQUE).

Conceptual derived values not stored: delivery_days.

## Make

PK: (make_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| make_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| name | VARCHAR(40) | NOT NULL | ; simple, natural key (UNIQUE) | None | None | Name. Visibility: none |
| country_of_origin | VARCHAR(40) | NOT NULL | None | None | None | Country of origin. Visibility: none |
| local_assembler | VARCHAR(80) | NULL | None | None | None | Local assembler. Visibility: none |

Key and purpose notes: Purpose: a car brand sold in Pakistan, such as Toyota, Honda, Suzuki, Hyundai, KIA, Changan, MG or Haval. Natural key: name. Surrogate: make_id INT IDENTITY.

Conceptual derived values not stored: None.

## VehicleModel

PK: (model_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| model_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| make_id | INT | NOT NULL | FK to Make.make_id | None | None | References Make.make_id. Visibility: none |
| model_name | VARCHAR(40) | NOT NULL | ; simple, UNIQUE with make_id | None | None | Model name. Visibility: none |
| body_type | VARCHAR(10) | NOT NULL | None | IN ('Hatchback','Sedan','SUV','Crossover','Pickup','Van','MPV') | None | Body type. Visibility: none |
| segment | VARCHAR(10) | NOT NULL | None | IN ('Passenger','Commercial') | 'Passenger' | Segment. Visibility: none |

Key and purpose notes: Purpose: a model line of a make, such as Toyota Corolla or Suzuki Alto. Surrogate: model_id INT IDENTITY.

Conceptual derived values not stored: None.

## Variant

PK: (variant_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| variant_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| model_id | INT | NOT NULL | FK to VehicleModel.model_id | None | None | References VehicleModel.model_id. Visibility: none |
| variant_name | VARCHAR(60) | NOT NULL | ; simple, UNIQUE with model_id | None | None | Variant name. Visibility: none |
| engine_cc | SMALLINT | NOT NULL | None | BETWEEN 600 AND 5000 | None | Engine cc. Visibility: none |
| fuel_type | VARCHAR(8) | NOT NULL | None | IN ('Petrol','Diesel','Hybrid','PHEV','Electric') | None | Fuel type. Visibility: none |
| transmission | VARCHAR(9) | NOT NULL | None | IN ('Manual','Automatic','CVT','DCT') | None | Transmission. Visibility: none |
| list_price | DECIMAL(14,2) | NOT NULL | None | > 0 | None | List price in PKR. Visibility: none |
| is_popular | BIT | NOT NULL | None | None | 0 | Is popular. Visibility: none |
| min_branch_stock | TINYINT | NOT NULL | None | BETWEEN 0 AND 50 | 2 | Min branch stock. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |

Key and purpose notes: Purpose: a sellable version of a model, such as Corolla Altis Grande 1.8 CVT or Civic Oriel 1.5 Turbo, with its list price. Natural key: (model_id, variant_name). Surrogate: variant_id INT IDENTITY.

Conceptual derived values not stored: None.

## Vehicle

PK: (vehicle_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| vehicle_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| chassis_no | VARCHAR(17) | NOT NULL | ; simple, natural key (UNIQUE) | LEN BETWEEN 11 AND 17 AND chassis_no NOT LIKE '%[^A-Z0-9]%' | None | Chassis no. Visibility: none |
| engine_no | VARCHAR(20) | NOT NULL | ; simple, natural key (UNIQUE) | None | None | Engine no. Visibility: none |
| variant_id | INT | NOT NULL | FK to Variant.variant_id | None | None | References Variant.variant_id. Visibility: none |
| colour | VARCHAR(30) | NOT NULL | None | None | None | Colour. Visibility: none |
| model_year | SMALLINT | NOT NULL | None | BETWEEN 1990 AND 2027 | None | Model year. Visibility: none |
| condition | VARCHAR(7) | NOT NULL | None | IN ('New','Used','TradeIn') | 'New' | Condition. Visibility: none |
| current_branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| status | VARCHAR(9) | NOT NULL | None | IN ('Available','Reserved','InTransit','Sold','Delivered') | 'Available' | Status. Visibility: none |
| status_changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Status changed at. Visibility: none |
| purchase_cost | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Purchase cost in PKR. Visibility: masked (column DENY for consultants) |
| asking_price | DECIMAL(14,2) | NULL | None | > 0; NOT NULL when condition <> 'New' | None | Asking price in PKR. Visibility: none |
| received_at | DATE | NOT NULL | None | None | None | Received at. Visibility: none |
| supplier_id | INT | NULL | FK to Supplier.supplier_id | None | None | References Supplier.supplier_id. Visibility: none |
| procurement_order_id | INT | NULL | FK to ProcurementOrder.procurement_order_id | None | None | References ProcurementOrder.procurement_order_id. Visibility: none |
| is_demo | BIT | NOT NULL | None | None | 0 | Is demo. Visibility: none |
| row_ver | ROWVERSION | NOT NULL | None | None | automatic | Row ver. Visibility: none |

Key and purpose notes: Purpose: one physical car identified by its chassis number, new, used or trade in. Natural keys: chassis_no and engine_no. Surrogate: vehicle_id INT IDENTITY, because the chassis number is a 17 character string and would make every foreign key and index wide.

Conceptual derived values not stored: selling_price, stock_age_days, margin.

## UsedVehicleDetail

PK: (vehicle_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| vehicle_id | INT | NOT NULL | PK; FK to Vehicle.vehicle_id | None | None | References Vehicle.vehicle_id. Visibility: none |
| registration_no | VARCHAR(15) | NOT NULL | ; simple (UNIQUE) | LIKE '[A-Z]%-[0-9]%' | None | Registration no. Visibility: none |
| registration_city | VARCHAR(40) | NOT NULL | None | None | None | Registration city. Visibility: none |
| mileage_km | INT | NOT NULL | None | >= 0 | None | Mileage km. Visibility: none |
| previous_owner_count | TINYINT | NOT NULL | None | BETWEEN 1 AND 20 | 1 | Previous owner count. Visibility: none |
| inspection_grade | CHAR(1) | NOT NULL | None | IN ('A','B','C','D') | None | Inspection grade. Visibility: none |
| inspected_on | DATE | NOT NULL | None | None | None | Inspected on. Visibility: none |
| inspected_by_employee_id | INT | NOT NULL | FK to Employee.employee_id | None | None | References Employee.employee_id. Visibility: none |
| accident_history | BIT | NOT NULL | None | None | 0 | Accident history. Visibility: none |

Key and purpose notes: Purpose: facts that only a used or trade in car has. Key: vehicle_id, shared with Vehicle.

Conceptual derived values not stored: None.

## VehicleStatusHistory

PK: (history_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| history_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| vehicle_id | INT | NOT NULL | FK to Vehicle.vehicle_id | None | None | References Vehicle.vehicle_id. Visibility: none |
| from_status | VARCHAR(9) | NULL | None | Vehicle status list | None | From status. Visibility: none |
| to_status | VARCHAR(9) | NOT NULL | None | Vehicle status list | None | To status. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| changed_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Changed at. Visibility: none |
| changed_by_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |

Key and purpose notes: Purpose: every status change of a vehicle with the branch at that moment. It feeds allocation and stock ageing reports. Surrogate: history_id BIGINT IDENTITY.

Conceptual derived values not stored: None.

## VehicleTransfer

PK: (transfer_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| transfer_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| vehicle_id | INT | NOT NULL | FK to Vehicle.vehicle_id | None | None | References Vehicle.vehicle_id. Visibility: none |
| from_branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| to_branch_id | INT | NOT NULL | FK to Branch.branch_id | <> from_branch_id | None | References Branch.branch_id. Visibility: none |
| booking_id | INT | NULL | FK to Booking.booking_id | None | None | References Booking.booking_id. Visibility: none |
| reason | NVARCHAR(200) | NOT NULL | None | None | None | Reason. Visibility: none |
| status | VARCHAR(10) | NOT NULL | None | IN ('Requested','Approved','Rejected','Dispatched','Received','Cancelled') | 'Requested' | Status. Visibility: none |
| requested_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Requested at. Visibility: none |
| dispatched_at | DATETIME2(3) | NULL | None | >= requested_at | None | Dispatched at. Visibility: none |
| received_at | DATETIME2(3) | NULL | None | >= dispatched_at | None | Received at. Visibility: none |
| carrier | VARCHAR(60) | NULL | None | None | None | Carrier. Visibility: none |
| transport_cost | DECIMAL(14,2) | NOT NULL | None | >= 0 | 0 | Transport cost in PKR. Visibility: none |

Key and purpose notes: Purpose: moving one vehicle from one branch to another, either to restock or to meet a booking. Surrogate: transfer_id INT IDENTITY. The requester is reached through the approval request (CONCERNS_TRANSFER), so we do not store it twice.

Conceptual derived values not stored: transit_hours.

## InventoryItem

PK: (item_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| item_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| sku | VARCHAR(20) | NOT NULL | ; simple, natural key (UNIQUE) | None | None | Sku. Visibility: none |
| name | NVARCHAR(100) | NOT NULL | None | None | None | Name. Visibility: none |
| item_type | VARCHAR(9) | NOT NULL | None | IN ('Part','Accessory') | None | Item type. Visibility: none |
| unit_of_measure | VARCHAR(6) | NOT NULL | None | IN ('Piece','Set','Pair','Litre') | 'Piece' | Unit of measure. Visibility: none |
| unit_cost | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Unit cost in PKR. Visibility: masked (column DENY for consultants) |
| unit_price | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Unit price in PKR. Visibility: none |
| default_reorder_level | INT | NOT NULL | None | >= 0 | 5 | Default reorder level. Visibility: none |
| is_popular | BIT | NOT NULL | None | None | 0 | Is popular. Visibility: none |
| supplier_id | INT | NULL | FK to Supplier.supplier_id | None | None | References Supplier.supplier_id. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |

Key and purpose notes: Purpose: any stocked item that is counted by quantity, not by serial number: spare parts and accessories. Natural key: sku. Surrogate: item_id INT IDENTITY.

Conceptual derived values not stored: margin_pct.

## Part

PK: (item_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| item_id | INT | NOT NULL | PK; FK to InventoryItem.item_id | None | None | References InventoryItem.item_id. Visibility: none |
| part_no | VARCHAR(30) | NOT NULL | ; simple (UNIQUE) | None | None | Part no. Visibility: none |
| category | VARCHAR(12) | NOT NULL | None | IN ('Engine','Brakes','Suspension','Electrical','Filters','Body','Lubricants','Tyres') | None | Category. Visibility: none |
| warranty_months | TINYINT | NOT NULL | None | BETWEEN 0 AND 60 | 0 | Warranty months. Visibility: none |
| is_warranty_eligible | BIT | NOT NULL | None | None | 0 | Is warranty eligible. Visibility: none |

Key and purpose notes: Purpose: a spare part used in the workshop or sold over the counter.

Conceptual derived values not stored: None.

## Accessory

PK: (item_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| item_id | INT | NOT NULL | PK; FK to InventoryItem.item_id | None | None | References InventoryItem.item_id. Visibility: none |
| accessory_type | VARCHAR(14) | NOT NULL | None | IN ('FloorMats','AlloyRims','DashCam','SeatCovers','ParkingSensors','Infotainment','BodyKit','Other') | None | Accessory type. Visibility: none |
| brand | VARCHAR(40) | NULL | None | None | None | Brand. Visibility: none |
| is_genuine | BIT | NOT NULL | None | None | 1 | Is genuine. Visibility: none |
| fitting_minutes | SMALLINT | NOT NULL | None | BETWEEN 0 AND 600 | 0 | Fitting minutes. Visibility: none |

Key and purpose notes: Purpose: an add on sold with a car or fitted later, such as floor mats, alloy rims or a dash cam.

Conceptual derived values not stored: None.

## StockMovement

PK: (movement_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| movement_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| item_id | INT | NOT NULL | FK to InventoryItem.item_id | None | None | References InventoryItem.item_id. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| movement_type | VARCHAR(11) | NOT NULL | None | IN ('Purchase','Issue','Return','Sale','TransferOut','TransferIn','Adjustment','Reserve','Release') | None | Movement type. Visibility: none |
| quantity | INT | NOT NULL | None | quantity <> 0 AND (quantity > 0 OR movement_type = 'Adjustment') | None | Quantity. Visibility: none |
| unit_cost | DECIMAL(14,2) | NULL | None | >= 0 | None | Unit cost in PKR. Visibility: masked |
| moved_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Moved at. Visibility: none |
| service_job_id | INT | NULL | FK to ServiceJob.service_job_id | NOT NULL when movement_type IN ('Issue','Return') | None | References ServiceJob.service_job_id. Visibility: none |
| procurement_order_id | INT | NULL | FK to ProcurementOrder.procurement_order_id | NOT NULL when movement_type = 'Purchase' | None | References ProcurementOrder.procurement_order_id. Visibility: none |
| invoice_id | INT | NULL | FK to Invoice.invoice_id | NOT NULL when movement_type = 'Sale' | None | References Invoice.invoice_id. Visibility: none |
| counterpart_branch_id | INT | NULL | FK to Branch.branch_id | NOT NULL when movement_type IN ('TransferOut','TransferIn') | None | References Branch.branch_id. Visibility: none |
| transfer_ref | UNIQUEIDENTIFIER | NULL | None | NOT NULL when movement_type IN ('TransferOut','TransferIn') | None | Transfer ref. Visibility: none |
| performed_by_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| remarks | NVARCHAR(200) | NULL | None | NOT NULL when movement_type = 'Adjustment' | None | Remarks. Visibility: none |

Key and purpose notes: Purpose: the append only record of every quantity change of an item at a branch. BranchStock is the running total; this is the evidence. Surrogate: movement_id BIGINT IDENTITY.

Conceptual derived values not stored: None.

## SystemAlert

PK: (alert_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| alert_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| alert_type | VARCHAR(15) | NOT NULL | None | IN ('LowStock','LowVehicleStock','BudgetWarning','BudgetExceeded','JobOverdue','JobEscalated','LeadUnassigned') | None | Alert type. Visibility: none |
| severity | VARCHAR(8) | NOT NULL | None | IN ('Info','Warning','Critical') | 'Warning' | Severity. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| item_id | INT | NULL | FK to InventoryItem.item_id | NOT NULL when alert_type = 'LowStock' | None | References InventoryItem.item_id. Visibility: none |
| variant_id | INT | NULL | FK to Variant.variant_id | NOT NULL when alert_type = 'LowVehicleStock' | None | References Variant.variant_id. Visibility: none |
| service_job_id | INT | NULL | FK to ServiceJob.service_job_id | NOT NULL when alert_type IN ('JobOverdue','JobEscalated') | None | References ServiceJob.service_job_id. Visibility: none |
| inquiry_id | BIGINT | NULL | FK to Inquiry.inquiry_id | NOT NULL when alert_type = 'LeadUnassigned' | None | References Inquiry.inquiry_id. Visibility: none |
| message | NVARCHAR(300) | NOT NULL | None | None | None | Message. Visibility: none |
| raised_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Raised at. Visibility: none |
| acknowledged_at | DATETIME2(3) | NULL | None | >= raised_at | None | Acknowledged at. Visibility: none |
| acknowledged_by_user_id | INT | NULL | FK to AppUser.app_user_id | NOT NULL exactly when acknowledged_at is NOT NULL | None | References AppUser.app_user_id. Visibility: none |

Key and purpose notes: Purpose: one alert raised by the database for people to act on: low stock, low vehicle stock, budget, overdue job, escalation, unassigned lead. Surrogate: alert_id INT IDENTITY.

Conceptual derived values not stored: is_open.

## Supplier

PK: (supplier_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| supplier_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| name | VARCHAR(100) | NOT NULL | ; simple, natural key (UNIQUE) | None | None | Name. Visibility: none |
| supplier_type | VARCHAR(16) | NOT NULL | None | IN ('Manufacturer','PartsDistributor','AccessoryVendor','Transporter') | None | Supplier type. Visibility: none |
| ntn | VARCHAR(15) | NULL | ; simple, natural key (UNIQUE where not NULL) | None | None | Ntn. Visibility: none |
| city | VARCHAR(40) | NOT NULL | None | None | None | City. Visibility: none |
| contact_phone | VARCHAR(15) | NULL | None | None | None | Contact phone. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |

Key and purpose notes: Purpose: a manufacturer, parts distributor, accessory vendor or transporter we buy from, such as Indus Motor Company or Pak Suzuki Motor Company. Natural keys: name, ntn. Surrogate: supplier_id INT IDENTITY.

Conceptual derived values not stored: None.

## ProcurementOrder

PK: (procurement_order_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| procurement_order_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| po_no | VARCHAR(20) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE 'PO-%' | None | Po no. Visibility: none |
| supplier_id | INT | NOT NULL | FK to Supplier.supplier_id | None | None | References Supplier.supplier_id. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| order_type | VARCHAR(7) | NOT NULL | None | IN ('Vehicle','Parts') | None | Order type. Visibility: none |
| status | VARCHAR(15) | NOT NULL | None | IN ('Draft','PendingApproval','Approved','Rejected','Ordered','Received','Cancelled') | 'Draft' | Status. Visibility: none |
| created_by_user_id | INT | NOT NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| created_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Created at. Visibility: none |
| ordered_at | DATETIME2(3) | NULL | None | >= created_at | None | Ordered at. Visibility: none |
| expected_at | DATE | NULL | None | None | None | Expected at. Visibility: none |
| received_at | DATETIME2(3) | NULL | None | >= ordered_at | None | Received at. Visibility: none |

Key and purpose notes: Purpose: an order to a supplier for new vehicles or for parts and accessories. Natural key: po_no. Surrogate: procurement_order_id INT IDENTITY.

Conceptual derived values not stored: total_amount, needs_approval.

## ProcurementOrderLine

PK: (procurement_order_id, line_no). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| procurement_order_id | INT | NOT NULL | PK; FK to ProcurementOrder.procurement_order_id | None | None | References ProcurementOrder.procurement_order_id. Visibility: none |
| line_no | SMALLINT | NOT NULL | PK;  | >= 1 | None | Line no. Visibility: none |
| item_id | INT | NULL | FK to InventoryItem.item_id | exactly one of item_id and variant_id is NOT NULL | None | References InventoryItem.item_id. Visibility: none |
| variant_id | INT | NULL | FK to Variant.variant_id | as above | None | References Variant.variant_id. Visibility: none |
| quantity | INT | NOT NULL | None | > 0 | None | Quantity. Visibility: none |
| unit_cost | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Unit cost in PKR. Visibility: masked |
| qty_received | INT | NOT NULL | None | BETWEEN 0 AND quantity | 0 | Qty received. Visibility: none |

Key and purpose notes: Purpose: one line of a procurement order. Key: (procurement_order_id, line_no). No surrogate, because nothing else references a line.

Conceptual derived values not stored: line_total.

## Workshop

PK: (workshop_id). Subject: Workshop.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| workshop_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id; FK (HOUSES), UNIQUE | None | None | References Branch.branch_id. Visibility: none |
| name | VARCHAR(100) | NOT NULL | None | None | None | Name. Visibility: none |
| manager_employee_id | INT | NULL | FK to Employee.employee_id; FK (MANAGES_WORKSHOP), UNIQUE where not NULL | None | None | References Employee.employee_id. Visibility: none |
| opening_time | TIME(0) | NOT NULL | None | None | '09:00' | Opening time. Visibility: none |
| closing_time | TIME(0) | NOT NULL | None | > opening_time | '19:00' | Closing time. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |

Key and purpose notes: Purpose: the service workshop attached to a branch. Natural key: branch_id (one workshop per branch). Surrogate: workshop_id INT IDENTITY, so the weak ServiceBay key reads naturally as (workshop_id, bay_no).

Conceptual derived values not stored: bay_count, free_bay_count, load_ratio.

## ServiceBay

PK: (workshop_id, bay_no). Subject: Workshop.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| workshop_id | INT | NOT NULL | PK; FK to Workshop.workshop_id | None | None | References Workshop.workshop_id. Visibility: none |
| bay_no | TINYINT | NOT NULL | PK;  | BETWEEN 1 AND 50 | None | Bay no. Visibility: none |
| bay_type | VARCHAR(11) | NOT NULL | None | IN ('General','Lift','Paint','Diagnostics','Wash') | 'General' | Bay type. Visibility: none |
| bay_status | VARCHAR(12) | NOT NULL | None | IN ('Free','Occupied','OutOfService') | 'Free' | Bay status. Visibility: none |

Key and purpose notes: Purpose: one numbered bay inside a workshop where a car is worked on. Key: (workshop_id, bay_no). No surrogate, to keep the textbook weak entity visible in the schema.

Conceptual derived values not stored: None.

## CustomerVehicle

PK: (customer_vehicle_id). Subject: Workshop.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| customer_vehicle_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| customer_id | INT | NOT NULL | FK to Customer.customer_id | None | None | References Customer.customer_id. Visibility: none |
| vehicle_id | INT | NULL | FK to Vehicle.vehicle_id; FK (IS_RECORD_OF), UNIQUE where not NULL | vehicle_id NOT NULL OR variant_id NOT NULL | None | References Vehicle.vehicle_id. Visibility: none |
| variant_id | INT | NULL | FK to Variant.variant_id | NULL when vehicle_id is NOT NULL | None | References Variant.variant_id. Visibility: none |
| chassis_no | VARCHAR(17) | NULL | None | NULL when vehicle_id is NOT NULL | None | Chassis no. Visibility: none |
| registration_no | VARCHAR(15) | NULL | ; simple, natural key (UNIQUE where not NULL) | None | None | Registration no. Visibility: none |
| model_year | SMALLINT | NULL | None | BETWEEN 1990 AND 2027 | None | Model year. Visibility: none |
| warranty_expires_on | DATE | NULL | None | None | None | Warranty expires on. Visibility: none |

Key and purpose notes: Purpose: a car a customer brings for service. It may be one we sold (then it points to Vehicle) or an outside car. Natural key: registration_no. Surrogate: customer_vehicle_id INT IDENTITY, because a new car may be serviced before it is registered.

Conceptual derived values not stored: under_warranty.

## ServiceJob

PK: (service_job_id). Subject: Workshop.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| service_job_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| job_no | VARCHAR(20) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE 'JC-%' | None | Job no. Visibility: none |
| customer_vehicle_id | INT | NOT NULL | FK to CustomerVehicle.customer_vehicle_id | None | None | References CustomerVehicle.customer_vehicle_id. Visibility: none |
| workshop_id | INT | NOT NULL | FK to Workshop.workshop_id; FK to ServiceBay(workshop_id,bay_no) | None | None | References Workshop.workshop_id, ServiceBay(workshop_id,bay_no). Visibility: none |
| bay_no | TINYINT | NULL | FK to ServiceBay(workshop_id,bay_no) | NOT NULL when status IN ('InProgress','WaitingParts') | None | References ServiceBay(workshop_id,bay_no). Visibility: none |
| inquiry_id | BIGINT | NULL | FK to Inquiry.inquiry_id; FK (BOOKED_FROM), UNIQUE where not NULL | None | None | References Inquiry.inquiry_id. Visibility: none |
| advisor_employee_id | INT | NULL | FK to Employee.employee_id | None | None | References Employee.employee_id. Visibility: none |
| job_type | VARCHAR(8) | NOT NULL | None | IN ('Periodic','Repair','Warranty','Accident') | None | Job type. Visibility: none |
| priority | VARCHAR(6) | NOT NULL | None | IN ('Normal','Urgent') | 'Normal' | Priority. Visibility: none |
| status | VARCHAR(12) | NOT NULL | None | IN ('Queued','InProgress','WaitingParts','Completed','Closed','Cancelled') | 'Queued' | Status. Visibility: none |
| complaint | NVARCHAR(500) | NOT NULL | None | None | None | Complaint. Visibility: none |
| odometer_km | INT | NOT NULL | None | >= 0 | None | Odometer km. Visibility: none |
| opened_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Opened at. Visibility: none |
| promised_at | DATETIME2(3) | NOT NULL | None | > opened_at | None | Promised at. Visibility: none |
| started_at | DATETIME2(3) | NULL | None | >= opened_at | None | Started at. Visibility: none |
| completed_at | DATETIME2(3) | NULL | None | >= started_at | None | Completed at. Visibility: none |
| closed_at | DATETIME2(3) | NULL | None | >= completed_at | None | Closed at. Visibility: none |
| escalation_level | TINYINT | NOT NULL | None | BETWEEN 0 AND 3 | 0 | Escalation level. Visibility: none |
| escalated_at | DATETIME2(3) | NULL | None | NOT NULL when escalation_level > 0 | None | Escalated at. Visibility: none |
| labour_charge | DECIMAL(14,2) | NOT NULL | None | >= 0 | 0 | Labour charge in PKR. Visibility: none |

Key and purpose notes: Purpose: one job card in a workshop: periodic service, repair, warranty or accident work. Natural key: job_no. Surrogate: service_job_id INT IDENTITY (80,000 rows in tests).

Conceptual derived values not stored: is_warranty, is_overdue, turnaround_hours.

## Invoice

PK: (invoice_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| invoice_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| invoice_no | VARCHAR(25) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE 'INV-%' | None | Invoice no. Visibility: none |
| booking_id | INT | NULL | FK to Booking.booking_id; FK (ISSUED_ON), UNIQUE where not NULL | exactly one of booking_id and service_job_id is NOT NULL | None | References Booking.booking_id. Visibility: none |
| service_job_id | INT | NULL | FK to ServiceJob.service_job_id; FK (BILLED_ON), UNIQUE where not NULL | as above | None | References ServiceJob.service_job_id. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| issued_by_user_id | INT | NOT NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| issued_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Issued at. Visibility: none |
| tax_amount | DECIMAL(14,2) | NOT NULL | None | >= 0 | 0 | Tax amount in PKR. Visibility: none |
| total_amount | DECIMAL(14,2) | NOT NULL | None | >= 0 | 0 | Total amount in PKR. Visibility: none |
| status | VARCHAR(8) | NOT NULL | None | IN ('Unpaid','PartPaid','Paid','Void') | 'Unpaid' | Status. Visibility: none |

Key and purpose notes: Purpose: the bill for one booking or one service job. Payments settle it. Natural key: invoice_no (for example INV-ISB01-2026-000123, from a SEQUENCE). Surrogate: invoice_id INT IDENTITY.

Conceptual derived values not stored: amount_paid.

## InvoiceLine

PK: (invoice_id, line_no). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| invoice_id | INT | NOT NULL | PK; FK to Invoice.invoice_id | None | None | References Invoice.invoice_id. Visibility: none |
| line_no | SMALLINT | NOT NULL | PK;  | >= 1 | None | Line no. Visibility: none |
| line_type | VARCHAR(13) | NOT NULL | None | IN ('Vehicle','Accessory','Part','Labour','Discount','TradeInCredit') | None | Line type. Visibility: none |
| description | NVARCHAR(200) | NOT NULL | None | None | None | Description. Visibility: none |
| vehicle_id | INT | NULL | FK to Vehicle.vehicle_id | NOT NULL exactly when line_type = 'Vehicle' | None | References Vehicle.vehicle_id. Visibility: none |
| item_id | INT | NULL | FK to InventoryItem.item_id | NOT NULL exactly when line_type IN ('Accessory','Part') | None | References InventoryItem.item_id. Visibility: none |
| quantity | DECIMAL(8,2) | NOT NULL | None | > 0 | 1 | Quantity. Visibility: none |
| unit_price | DECIMAL(14,2) | NOT NULL | None | < 0 when line_type IN ('Discount','TradeInCredit'), otherwise >= 0 | None | Unit price in PKR. Visibility: none |

Key and purpose notes: Purpose: one line of an invoice: the vehicle, an accessory, a part, labour, a discount or a trade in credit. Key: (invoice_id, line_no).

Conceptual derived values not stored: line_total.

## Payment

PK: (payment_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| payment_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| receipt_no | VARCHAR(25) | NOT NULL | ; simple, natural key (UNIQUE) | LIKE 'RCP-%' | None | Receipt no. Visibility: none |
| invoice_id | INT | NOT NULL | FK to Invoice.invoice_id | None | None | References Invoice.invoice_id. Visibility: none |
| payment_type | VARCHAR(17) | NOT NULL | None | IN ('Advance','Full','Installment','LeaseDisbursement','ServiceBill','Refund') | None | Payment type. Visibility: none |
| method | VARCHAR(12) | NOT NULL | None | IN ('Cash','BankTransfer','Card','Cheque','PayOrder','BankLease'); 'BankLease' exactly when payment_type = 'LeaseDisbursement' | None | Method. Visibility: none |
| amount | DECIMAL(14,2) | NOT NULL | None | > 0 (a refund is a positive amount of type Refund) | None | Amount in PKR. Visibility: none |
| paid_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Paid at. Visibility: none |
| received_by_user_id | INT | NOT NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| installment_no | TINYINT | NULL | None | >= 1; NOT NULL exactly when payment_type = 'Installment' | None | Installment no. Visibility: none |
| lease_bank | VARCHAR(12) | NULL | None | IN ('Meezan','HBL','MCB','BankAlfalah','UBL'); NOT NULL when payment_type = 'LeaseDisbursement' | None | Lease bank. Visibility: none |
| lease_reference_enc | VARBINARY(256) | NULL | None | NOT NULL when payment_type = 'LeaseDisbursement' | None | Lease reference enc. Visibility: encrypted |
| lease_reference_hash | CHAR(64) | NULL | None | NOT NULL exactly when lease_reference_enc is NOT NULL | None | Lease reference hash. Visibility: hashed |
| instrument_ref | VARCHAR(30) | NULL | None | cheque, card or transfer reference | None | Instrument ref. Visibility: masked |
| approval_request_id | INT | NULL | FK to ApprovalRequest.approval_request_id; FK (REFUND_AUTHORISED_BY), UNIQUE where not NULL | NOT NULL exactly when payment_type = 'Refund' | None | References ApprovalRequest.approval_request_id. Visibility: none |

Key and purpose notes: Purpose: money received from (or refunded to) a customer against an invoice: advance, full payment, installment, bank lease disbursement, service bill or refund. Natural key: receipt_no. Surrogate: payment_id INT IDENTITY.

Conceptual derived values not stored: None.

## FinancialTransaction

PK: (txn_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| txn_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| txn_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Txn at. Visibility: none |
| category | VARCHAR(11) | NOT NULL | None | IN ('Sale','Expense','Procurement','Refund') | None | Category. Visibility: none |
| sub_category | VARCHAR(23) | NOT NULL | None | Sale: VehicleSale, BookingAdvance, ServiceBilling, AccessorySale, PartsSale. Expense: Transport, Commission, WorkshopCost, Other. Procurement: ManufacturerProcurement, PartsProcurement, TradeInPurchase. Refund: BookingRefund | None | Sub category. Visibility: none |
| direction | CHAR(3) | NOT NULL | None | IN ('In','Out'); 'In' exactly when category = 'Sale' (a reversal row flips it) | None | Direction. Visibility: none |
| amount | DECIMAL(14,2) | NOT NULL | None | > 0 | None | Amount in PKR. Visibility: none |
| payment_id | INT | NULL | FK to Payment.payment_id; FK (POSTS), UNIQUE where not NULL | None | None | References Payment.payment_id. Visibility: none |
| procurement_order_id | INT | NULL | FK to ProcurementOrder.procurement_order_id | None | None | References ProcurementOrder.procurement_order_id. Visibility: none |
| service_job_id | INT | NULL | FK to ServiceJob.service_job_id | None | None | References ServiceJob.service_job_id. Visibility: none |
| transfer_id | INT | NULL | FK to VehicleTransfer.transfer_id; FK (FOR_TRANSFER), UNIQUE where not NULL | None | None | References VehicleTransfer.transfer_id. Visibility: none |
| employee_id | INT | NULL | FK to Employee.employee_id | NOT NULL when sub_category = 'Commission' | None | References Employee.employee_id. Visibility: masked |
| reverses_txn_id | BIGINT | NULL | FK to FinancialTransaction.txn_id; FK (REVERSES, recursive), UNIQUE where not NULL | <> txn_id | None | References FinancialTransaction.txn_id. Visibility: none |
| description | NVARCHAR(200) | NOT NULL | None | None | None | Description. Visibility: none |
| posted_by_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |

Key and purpose notes: Purpose: the general ledger of the chain. One append only row per money event, categorised as Sale, Expense, Procurement or Refund. Surrogate: txn_id BIGINT IDENTITY (500,000 rows in tests).

Conceptual derived values not stored: signed_amount.

## BranchBudget

PK: (budget_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| budget_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id; FK (BUDGETED), part of UNIQUE | None | None | References Branch.branch_id. Visibility: none |
| budget_month | DATE | NOT NULL | ; simple, part of UNIQUE | DAY(budget_month) = 1 | None | Budget month. Visibility: none |
| budget_category | VARCHAR(15) | NOT NULL | ; simple, part of UNIQUE | IN ('Procurement','Transport','Commission','WorkshopCost','Other') | None | Budget category. Visibility: none |
| amount | DECIMAL(14,2) | NOT NULL | None | >= 0 | None | Amount in PKR. Visibility: none |
| set_by_user_id | INT | NOT NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| set_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Set at. Visibility: none |

Key and purpose notes: Purpose: the money a branch may spend in one month in one spending category. Natural key: (branch_id, budget_month, budget_category). Surrogate: budget_id INT IDENTITY, kept short for alerts and reports.

Conceptual derived values not stored: spent, remaining, utilisation_pct.

## ApprovalRequest

PK: (approval_request_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| approval_request_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| request_type | VARCHAR(11) | NOT NULL | None | IN ('Discount','Transfer','Refund','Procurement') | None | Request type. Visibility: none |
| status | VARCHAR(9) | NOT NULL | None | IN ('Pending','Approved','Rejected','Executed','Cancelled') | 'Pending' | Status. Visibility: none |
| policy_id | INT | NOT NULL | FK to ApprovalPolicy.policy_id | None | None | References ApprovalPolicy.policy_id. Visibility: none |
| requested_by_user_id | INT | NOT NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| branch_id | INT | NOT NULL | FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| booking_id | INT | NULL | FK to Booking.booking_id | NOT NULL exactly when request_type IN ('Discount','Refund') | None | References Booking.booking_id. Visibility: none |
| transfer_id | INT | NULL | FK to VehicleTransfer.transfer_id; FK (CONCERNS_TRANSFER), UNIQUE where not NULL | NOT NULL exactly when request_type = 'Transfer' | None | References VehicleTransfer.transfer_id. Visibility: none |
| procurement_order_id | INT | NULL | FK to ProcurementOrder.procurement_order_id; FK (CONCERNS_ORDER), UNIQUE where not NULL | NOT NULL exactly when request_type = 'Procurement' | None | References ProcurementOrder.procurement_order_id. Visibility: none |
| requested_amount | DECIMAL(14,2) | NULL | None | > 0; NOT NULL when request_type IN ('Discount','Refund','Procurement') | None | Requested amount in PKR. Visibility: none |
| requested_discount_pct | DECIMAL(5,2) | NULL | None | BETWEEN 0 AND 100; NOT NULL exactly when request_type = 'Discount' | None | Requested discount pct. Visibility: none |
| reason | NVARCHAR(500) | NOT NULL | None | LEN(reason) >= 10 | None | Reason. Visibility: none |
| requested_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Requested at. Visibility: none |
| decided_at | DATETIME2(3) | NULL | None | >= requested_at | None | Decided at. Visibility: none |
| executed_at | DATETIME2(3) | NULL | None | >= decided_at; NOT NULL exactly when status = 'Executed' | None | Executed at. Visibility: none |

Key and purpose notes: Purpose: a request for a critical action that must be approved before it runs: discount above limit, inter branch transfer, booking refund, large procurement. Surrogate: approval_request_id INT IDENTITY. No natural key.

Conceptual derived values not stored: hours_to_decision.

## ApprovalAction

PK: (action_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| action_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| approval_request_id | INT | NOT NULL | FK to ApprovalRequest.approval_request_id | None | None | References ApprovalRequest.approval_request_id. Visibility: none |
| action | VARCHAR(9) | NOT NULL | None | IN ('Submitted','Approved','Rejected','Executed','Cancelled','Commented') | None | Action. Visibility: none |
| acted_by_user_id | INT | NULL | FK to AppUser.app_user_id | NULL only for system actions such as an expired request | None | References AppUser.app_user_id. Visibility: none |
| acted_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Acted at. Visibility: none |
| comment | NVARCHAR(500) | NULL | None | NOT NULL when action IN ('Rejected','Commented') | None | Comment. Visibility: none |

Key and purpose notes: Purpose: the approval history. One row per step: Submitted, Approved, Rejected, Executed, Cancelled or a comment. Surrogate: action_id INT IDENTITY.

Conceptual derived values not stored: None.

## ApprovalPolicy

PK: (policy_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| policy_id | INT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| request_type | VARCHAR(11) | NOT NULL | ; simple, natural key (UNIQUE) | IN ('Discount','Transfer','Refund','Procurement') | None | Request type. Visibility: none |
| threshold_amount | DECIMAL(14,2) | NULL | None | >= 0; NULL means always required (Transfer, Refund) or per consultant limit (Discount) | None | Threshold amount in PKR. Visibility: none |
| approver_role_id | INT | NOT NULL | FK to Role.role_id | None | None | References Role.role_id. Visibility: none |
| is_active | BIT | NOT NULL | None | None | 1 | Is active. Visibility: none |

Key and purpose notes: Purpose: the rule for each request type: from what amount approval is needed and which role decides. Natural key: request_type. Surrogate: policy_id INT IDENTITY.

Conceptual derived values not stored: None.

## AuditLog

PK: (audit_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| audit_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| table_name | VARCHAR(60) | NOT NULL | None | None | None | Table name. Visibility: none |
| operation | VARCHAR(12) | NOT NULL | None | IN ('INSERT','UPDATE','DELETE','LOGIN','LOGOUT','LOGIN_FAILED','DECISION') | None | Operation. Visibility: none |
| key_value | VARCHAR(100) | NULL | None | None | None | Key value. Visibility: none |
| old_values | NVARCHAR(MAX) | NULL | None | ISJSON(old_values) = 1 | None | Old values. Visibility: masked (sensitive columns written as masked text, never ciphertext or plaintext) |
| new_values | NVARCHAR(MAX) | NULL | None | ISJSON(new_values) = 1 | None | New values. Visibility: masked |
| app_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| db_login | NVARCHAR(128) | NOT NULL | None | None | SUSER_SNAME() | Db login. Visibility: none |
| host_name | NVARCHAR(128) | NULL | None | None | HOST_NAME() | Host name. Visibility: none |
| logged_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Logged at. Visibility: none |

Key and purpose notes: Purpose: the audit trail of user actions and data changes on business tables. Surrogate: audit_id BIGINT IDENTITY.

Conceptual derived values not stored: None.

## TransactionLog

PK: (log_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| log_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| procedure_name | NVARCHAR(128) | NOT NULL | None | None | None | Procedure name. Visibility: none |
| outcome | VARCHAR(10) | NOT NULL | None | IN ('Committed','RolledBack') | None | Outcome. Visibility: none |
| error_number | INT | NULL | None | NOT NULL exactly when outcome = 'RolledBack' | None | Error number. Visibility: none |
| error_message | NVARCHAR(2048) | NULL | None | None | None | Error message. Visibility: none |
| parameters | NVARCHAR(1000) | NULL | None | ISJSON(parameters) = 1; no sensitive values | None | Parameters. Visibility: none |
| app_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
| started_at | DATETIME2(3) | NOT NULL | None | None | None | Started at. Visibility: none |
| ended_at | DATETIME2(3) | NOT NULL | None | >= started_at | SYSUTCDATETIME() | Ended at. Visibility: none |

Key and purpose notes: Purpose: one row per stored procedure call with its outcome, written after any rollback so it survives. Surrogate: log_id BIGINT IDENTITY.

Conceptual derived values not stored: duration_ms.

## EventOutbox

PK: (event_id). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| event_id | BIGINT IDENTITY | NOT NULL | PK;  | None | None | Stable internal identifier. Visibility: none |
| event_type | VARCHAR(40) | NOT NULL | None | IN ('StockChanged','VehicleStatusChanged','BayStatusChanged','InquiryCreated','InquiryStatusChanged','AlertRaised','ApprovalChanged') | None | Event type. Visibility: none |
| aggregate_type | VARCHAR(30) | NOT NULL | None | None | None | Aggregate type. Visibility: none |
| aggregate_id | BIGINT | NOT NULL | None | None | None | Aggregate id. Visibility: none |
| branch_id | INT | NULL | None | None | None | Branch id. Visibility: none |
| payload | NVARCHAR(2000) | NOT NULL | None | ISJSON(payload) = 1; no sensitive values | None | Payload. Visibility: none |
| created_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Created at. Visibility: none |
| published_at | DATETIME2(3) | NULL | None | >= created_at | None | Published at. Visibility: none |

Key and purpose notes: Purpose: change events written by triggers for the backend to push to browsers (live stock, bay board, alerts). Surrogate: event_id BIGINT IDENTITY, which also gives the publishing order.

Conceptual derived values not stored: None.

## StatusTransition

PK: (entity_name, from_status, to_status). Subject: Finance, Approvals and Audit.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| entity_name | VARCHAR(20) | NOT NULL | PK;  | IN ('Inquiry','SalesConsultant','Vehicle','Booking','ServiceJob','ApprovalRequest','VehicleTransfer','ProcurementOrder','TestDrive') | None | Entity name. Visibility: none |
| from_status | VARCHAR(15) | NOT NULL | PK;  | None | None | From status. Visibility: none |
| to_status | VARCHAR(15) | NOT NULL | PK;  | <> from_status | None | To status. Visibility: none |
| performed_by | VARCHAR(80) | NOT NULL | None | name of the procedure or trigger | None | Performed by. Visibility: none |

Key and purpose notes: Purpose: the list of allowed status moves for every status machine in Section 5. Guard triggers reject any move not in this list. Key: (entity_name, from_status, to_status), a natural composite key. No surrogate: nothing references this table by key, and the natural key is short, stable and exactly what the trigger searches by. This is our example of where a natural key is the right choice.

Conceptual derived values not stored: None.

## CustomerPhone

PK: (customer_id, phone_hash). Subject: Sales and CRM.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| customer_id | INT | NOT NULL | PK; FK to Customer.customer_id | None | None | References Customer.customer_id. Visibility: none |
| phone_hash | CHAR(64) | NOT NULL | PK;  | None | None | Phone hash. Visibility: hashed |
| phone_enc | VARBINARY(256) | NOT NULL | None | None | None | Phone enc. Visibility: encrypted |
| phone_type | VARCHAR(6) | NOT NULL | None | IN ('Mobile','Home','Office') | None | Phone type. Visibility: none |
| is_primary | BIT | NOT NULL | None | None | 0 | Is primary. Visibility: none |
## RolePermission

PK: (role_id, permission_id). Subject: Organisation and Security.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| role_id | INT | NOT NULL | PK; FK to Role.role_id | None | None | References Role.role_id. Visibility: none |
| permission_id | INT | NOT NULL | PK; FK to Permission.permission_id | None | None | References Permission.permission_id. Visibility: none |
| granted_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Granted at. Visibility: none |
## BranchStock

PK: (branch_id, item_id). Subject: Vehicles and Inventory.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| branch_id | INT | NOT NULL | PK; FK to Branch.branch_id | None | None | References Branch.branch_id. Visibility: none |
| item_id | INT | NOT NULL | PK; FK to InventoryItem.item_id | None | None | References InventoryItem.item_id. Visibility: none |
| qty_on_hand | INT | NOT NULL | None | qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand (safety net, see BR05) | 0 | Qty on hand. Visibility: none |
| qty_reserved | INT | NOT NULL | None | as above | 0 | Qty reserved. Visibility: none |
| reorder_level | INT | NOT NULL | None | >= 0 | copied from default_reorder_level | Reorder level. Visibility: none |
| last_movement_at | DATETIME2(3) | NULL | None | None | None | Last movement at. Visibility: none |
## ServiceJobPart

PK: (service_job_id, item_id). Subject: Workshop.

| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |
|---|---|---|---|---|---|---|
| service_job_id | INT | NOT NULL | PK; FK to ServiceJob.service_job_id | None | None | References ServiceJob.service_job_id. Visibility: none |
| item_id | INT | NOT NULL | PK; FK to Part.item_id | None | None | References Part.item_id. Visibility: none |
| qty_issued | INT | NOT NULL | None | > 0 | None | Qty issued. Visibility: none |
| qty_consumed | INT | NOT NULL | None | qty_consumed >= 0 AND qty_consumed + qty_returned <= qty_issued | 0 | Qty consumed. Visibility: none |
| qty_returned | INT | NOT NULL | None | >= 0 | 0 | Qty returned. Visibility: none |
| unit_price | DECIMAL(14,2) | NOT NULL | None | >= 0 | None | Unit price in PKR. Visibility: none |
| is_warranty_claim | BIT | NOT NULL | None | None | 0 | Is warranty claim. Visibility: none |
| issued_at | DATETIME2(3) | NOT NULL | None | None | SYSUTCDATETIME() | Issued at. Visibility: none |
| issued_by_user_id | INT | NULL | FK to AppUser.app_user_id | None | None | References AppUser.app_user_id. Visibility: none |
## Constraints that need more than a CHECK

UX_Booking_ActiveVehicle is a unique filtered index on Booking(vehicle_id) WHERE status IN ('Pending','Confirmed'). Nullable unique attributes use WHERE column IS NOT NULL. Composite natural uniqueness also covers ConsultantAssignment(inquiry_id,consultant_id,assigned_at), VehicleModel(make_id,model_name), Variant(model_id,variant_name), and BranchBudget(branch_id,budget_month,budget_category). CustomerPhone permits one primary number per customer through a filtered unique index. ConsultantAssignment has one open assignment per inquiry; ServiceJob has one active job per bay; SystemAlert has one open alert per target; ApprovalRequest has one pending or approved request per applicable target. The model's stricter lifetime unique transfer/order references also apply.

Dictionary CHECK descriptions containing lookups, copied defaults, time-dependent computations or comparisons to other tables are business conditions, not legal inline SQL CHECK expressions. Phase 3 must distinguish them. Negative-stock prevention needs set based source triggers and the BranchStock CHECK safety net. Approval limits, no self approval, invoice totals, ledger posting, discriminator agreement, mandatory child counts, bay allocation, customer CNIC before booking and terminal status propagation require the procedures/triggers in model sections 5 and 6. SESSION_CONTEXT supplies the authenticated account. No SQL DDL was implemented here.

We widened seven monetary DECIMAL(12,2) declarations to DECIMAL(14,2), matching the model convention and current task. GRANTS.granted_at received its explicit UTC timestamp type and default. Re-upload conceptual_model.md. Permission and BR43 corrections are resolved in conceptual_model.md section 7, authorization_scopes.md and constraint_audit.md. Permission seeds use atomic codes with one CRUD classification; RolePermission grants do not bypass runtime scopes.

## Atomic permissions and enforcement audit

The exact 102-code permission catalogue and 234 role grants are in docs/design/permission_seed_manifest.json and conceptual_model.md section 7. No compound manage wildcard is a valid permission. Scope enforcement is specified in docs/design/authorization_scopes.md. Full CHECK, NULL-semantics, key, cross-row and pre-encryption classifications are in docs/design/constraint_audit.md. These definitions are required input for Phase 3; RolePermission still stores only its original columns.

CHECK rejects FALSE but accepts UNKNOWN. Conditional required values need explicit IS NOT NULL guards. For example an optional end after a nullable start requires end IS NULL OR (start IS NOT NULL AND end >= start). InvoiceLine discount/credit prices are negative; refunds are positive Payment amounts. ServiceJobPart consumed quantity is nonnegative in addition to the sum bound. Plaintext CNIC/phone/licence format is checked before encryption. UNIQUE and FK declarations remain key/index mechanisms; payment sums, stock propagation, approval matching and status transitions need trusted procedures and set based triggers. No table-reading CHECK is proposed.
