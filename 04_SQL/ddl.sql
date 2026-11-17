USE master;
GO

IF DB_ID(N'ScmsDB') IS NULL
BEGIN
    CREATE DATABASE ScmsDB COLLATE SQL_Latin1_General_CP1_CI_AS;
    PRINT 'ScmsDB created.';
END
ELSE
    PRINT 'ScmsDB already exists. Existing records are preserved.';
GO

-- The isolation choice is discussed and demonstrated in the transactions phase (05_Transactions).
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'ScmsDB' AND snapshot_isolation_state = 0)
    ALTER DATABASE ScmsDB SET ALLOW_SNAPSHOT_ISOLATION ON;

-- Only altered when needed, because this change needs exclusive access to the database.
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'ScmsDB' AND is_read_committed_snapshot_on = 1)
    ALTER DATABASE ScmsDB SET READ_COMMITTED_SNAPSHOT OFF WITH ROLLBACK IMMEDIATE;
GO

SELECT name, snapshot_isolation_state_desc, is_read_committed_snapshot_on
FROM sys.databases
WHERE name = N'ScmsDB';
GO

USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='##MS_DatabaseMasterKey##')
BEGIN
    DECLARE @password nvarchar(128)=CONVERT(nvarchar(128),SESSION_CONTEXT(N'scms_dev_key_password'));
    IF @password IS NULL THROW 50001, 'Initialize the development key password on this connection.', 1;
    DECLARE @sql nvarchar(max)=N'CREATE MASTER KEY ENCRYPTION BY PASSWORD = '+QUOTENAME(@password,CHAR(39))+N';';
    EXEC sys.sp_executesql @sql;
END;
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name='CertScms')
    CREATE CERTIFICATE CertScms WITH SUBJECT='SCMS development data protection';
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='SymKeyScms')
    CREATE SYMMETRIC KEY SymKeyScms WITH ALGORITHM=AES_256 ENCRYPTION BY CERTIFICATE CertScms;
GO

USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF OBJECT_ID(N'dbo.Branch', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Branch] (
    [branch_id] INT IDENTITY(1,1) NOT NULL,
    [branch_code] VARCHAR(6) NOT NULL,
    [name] VARCHAR(100) NOT NULL,
    [branch_type] VARCHAR(10) NOT NULL CONSTRAINT [DF_Branch_branch_type] DEFAULT ('Showroom'),
    [street] VARCHAR(150) NOT NULL,
    [area] VARCHAR(80) NULL,
    [city] VARCHAR(40) NOT NULL,
    [phone] VARCHAR(15) NULL,
    [opened_on] DATE NOT NULL,
    [is_active] BIT NOT NULL CONSTRAINT [DF_Branch_is_active] DEFAULT (1),
    [manager_employee_id] INT NULL,
    [created_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Branch_created_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_Branch] PRIMARY KEY ([branch_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Employee', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Employee] (
    [employee_id] INT IDENTITY(1,1) NOT NULL,
    [employee_no] VARCHAR(10) NOT NULL,
    [first_name] NVARCHAR(50) NOT NULL,
    [last_name] NVARCHAR(50) NOT NULL,
    [cnic_enc] VARBINARY(256) NOT NULL,
    [cnic_hash] CHAR(64) NOT NULL,
    [phone_enc] VARBINARY(256) NULL,
    [email] VARCHAR(120) NOT NULL,
    [job_title] VARCHAR(20) NOT NULL,
    [branch_id] INT NOT NULL,
    [hire_date] DATE NOT NULL,
    [monthly_salary] DECIMAL(14,2) NULL,
    [is_active] BIT NOT NULL CONSTRAINT [DF_Employee_is_active] DEFAULT (1),
    CONSTRAINT [PK_Employee] PRIMARY KEY ([employee_id])
);
END;
GO
IF OBJECT_ID(N'dbo.SalesConsultant', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[SalesConsultant] (
    [employee_id] INT NOT NULL,
    [specialization] VARCHAR(12) NOT NULL,
    [availability_status] VARCHAR(10) NOT NULL CONSTRAINT [DF_SalesConsultant_availability_status] DEFAULT ('Available'),
    [discount_limit_pct] DECIMAL(5,2) NOT NULL CONSTRAINT [DF_SalesConsultant_discount_limit_pct] DEFAULT (2.00),
    [commission_rate_pct] DECIMAL(5,2) NOT NULL CONSTRAINT [DF_SalesConsultant_commission_rate_pct] DEFAULT (0.50),
    [max_open_leads] TINYINT NOT NULL CONSTRAINT [DF_SalesConsultant_max_open_leads] DEFAULT (8),
    [last_assigned_at] DATETIME2(3) NULL,
    [status_changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_SalesConsultant_status_changed_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_SalesConsultant] PRIMARY KEY ([employee_id])
);
END;
GO
IF OBJECT_ID(N'dbo.AppUser', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[AppUser] (
    [app_user_id] INT IDENTITY(1,1) NOT NULL,
    [username] VARCHAR(40) NOT NULL,
    [password_hash] CHAR(60) NOT NULL,
    [employee_id] INT NOT NULL,
    [role_id] INT NOT NULL,
    [is_active] BIT NOT NULL CONSTRAINT [DF_AppUser_is_active] DEFAULT (1),
    [failed_login_count] TINYINT NOT NULL CONSTRAINT [DF_AppUser_failed_login_count] DEFAULT (0),
    [locked_until] DATETIME2(3) NULL,
    [last_login_at] DATETIME2(3) NULL,
    [password_changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_AppUser_password_changed_at] DEFAULT (SYSUTCDATETIME()),
    [created_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_AppUser_created_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_AppUser] PRIMARY KEY ([app_user_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Role', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Role] (
    [role_id] INT IDENTITY(1,1) NOT NULL,
    [role_name] VARCHAR(30) NOT NULL,
    [db_role_name] VARCHAR(40) NOT NULL,
    [description] NVARCHAR(200) NULL,
    CONSTRAINT [PK_Role] PRIMARY KEY ([role_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Permission', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Permission] (
    [permission_id] INT IDENTITY(1,1) NOT NULL,
    [code] VARCHAR(60) NOT NULL,
    [module] VARCHAR(30) NOT NULL,
    [crud_type] CHAR(1) NOT NULL,
    [description] NVARCHAR(200) NULL,
    CONSTRAINT [PK_Permission] PRIMARY KEY ([permission_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ConsultantStatusHistory', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ConsultantStatusHistory] (
    [history_id] INT IDENTITY(1,1) NOT NULL,
    [consultant_id] INT NOT NULL,
    [from_status] VARCHAR(10) NULL,
    [to_status] VARCHAR(10) NOT NULL,
    [reason] VARCHAR(30) NOT NULL,
    [changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ConsultantStatusHistory_changed_at] DEFAULT (SYSUTCDATETIME()),
    [changed_by_user_id] INT NULL,
    CONSTRAINT [PK_ConsultantStatusHistory] PRIMARY KEY ([history_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Customer', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Customer] (
    [customer_id] INT IDENTITY(1,1) NOT NULL,
    [first_name] NVARCHAR(50) NOT NULL,
    [last_name] NVARCHAR(50) NOT NULL,
    [cnic_enc] VARBINARY(256) NULL,
    [cnic_hash] CHAR(64) NULL,
    [email] VARCHAR(120) NULL,
    [street] NVARCHAR(150) NULL,
    [area] NVARCHAR(80) NULL,
    [city] VARCHAR(40) NOT NULL,
    [date_of_birth] DATE NULL,
    [customer_type] VARCHAR(10) NOT NULL CONSTRAINT [DF_Customer_customer_type] DEFAULT ('Individual'),
    [created_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Customer_created_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_Customer] PRIMARY KEY ([customer_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Inquiry', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Inquiry] (
    [inquiry_id] BIGINT IDENTITY(1,1) NOT NULL,
    [customer_id] INT NOT NULL,
    [preferred_branch_id] INT NOT NULL,
    [variant_id] INT NULL,
    [inquiry_type] VARCHAR(10) NOT NULL,
    [channel] VARCHAR(10) NOT NULL,
    [payment_preference] VARCHAR(11) NOT NULL CONSTRAINT [DF_Inquiry_payment_preference] DEFAULT ('Undecided'),
    [lease_preapproved] BIT NOT NULL CONSTRAINT [DF_Inquiry_lease_preapproved] DEFAULT (0),
    [budget_pkr] DECIMAL(14,2) NULL,
    [preferred_colour] VARCHAR(30) NULL,
    [inquiry_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Inquiry_inquiry_at] DEFAULT (SYSUTCDATETIME()),
    [status] VARCHAR(11) NOT NULL CONSTRAINT [DF_Inquiry_status] DEFAULT ('New'),
    [status_changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Inquiry_status_changed_at] DEFAULT (SYSUTCDATETIME()),
    [lead_score] TINYINT NOT NULL CONSTRAINT [DF_Inquiry_lead_score] DEFAULT (0),
    [priority] VARCHAR(4) NOT NULL CONSTRAINT [DF_Inquiry_priority] DEFAULT ('Cold'),
    [score_updated_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Inquiry_score_updated_at] DEFAULT (SYSUTCDATETIME()),
    [first_contact_at] DATETIME2(3) NULL,
    [closed_at] DATETIME2(3) NULL,
    [lost_reason] VARCHAR(20) NULL,
    [notes] NVARCHAR(500) NULL,
    CONSTRAINT [PK_Inquiry] PRIMARY KEY ([inquiry_id])
);
END;
GO
IF OBJECT_ID(N'dbo.InquiryStatusHistory', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[InquiryStatusHistory] (
    [history_id] BIGINT IDENTITY(1,1) NOT NULL,
    [inquiry_id] BIGINT NOT NULL,
    [from_status] VARCHAR(11) NULL,
    [to_status] VARCHAR(11) NOT NULL,
    [changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_InquiryStatusHistory_changed_at] DEFAULT (SYSUTCDATETIME()),
    [changed_by_user_id] INT NULL,
    CONSTRAINT [PK_InquiryStatusHistory] PRIMARY KEY ([history_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ConsultantAssignment', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ConsultantAssignment] (
    [assignment_id] INT IDENTITY(1,1) NOT NULL,
    [inquiry_id] BIGINT NOT NULL,
    [consultant_id] INT NOT NULL,
    [assignment_method] VARCHAR(6) NOT NULL CONSTRAINT [DF_ConsultantAssignment_assignment_method] DEFAULT ('Auto'),
    [assigned_by_user_id] INT NULL,
    [assigned_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ConsultantAssignment_assigned_at] DEFAULT (SYSUTCDATETIME()),
    [ended_at] DATETIME2(3) NULL,
    [outcome] VARCHAR(10) NULL,
    CONSTRAINT [PK_ConsultantAssignment] PRIMARY KEY ([assignment_id])
);
END;
GO
IF OBJECT_ID(N'dbo.TestDrive', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[TestDrive] (
    [test_drive_id] INT IDENTITY(1,1) NOT NULL,
    [inquiry_id] BIGINT NOT NULL,
    [vehicle_id] INT NOT NULL,
    [consultant_id] INT NOT NULL,
    [scheduled_at] DATETIME2(3) NOT NULL,
    [started_at] DATETIME2(3) NULL,
    [ended_at] DATETIME2(3) NULL,
    [status] VARCHAR(10) NOT NULL CONSTRAINT [DF_TestDrive_status] DEFAULT ('Scheduled'),
    [driving_licence_enc] VARBINARY(256) NULL,
    [odometer_start_km] INT NULL,
    [odometer_end_km] INT NULL,
    [rating] TINYINT NULL,
    [feedback] NVARCHAR(500) NULL,
    CONSTRAINT [PK_TestDrive] PRIMARY KEY ([test_drive_id])
);
END;
GO
IF OBJECT_ID(N'dbo.TradeInValuation', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[TradeInValuation] (
    [valuation_id] INT IDENTITY(1,1) NOT NULL,
    [customer_id] INT NOT NULL,
    [inquiry_id] BIGINT NULL,
    [evaluator_employee_id] INT NOT NULL,
    [variant_id] INT NULL,
    [registration_no] VARCHAR(15) NOT NULL,
    [chassis_no] VARCHAR(17) NOT NULL,
    [model_year] SMALLINT NOT NULL,
    [mileage_km] INT NOT NULL,
    [condition_grade] CHAR(1) NOT NULL,
    [offered_price] DECIMAL(14,2) NOT NULL,
    [internal_market_value] DECIMAL(14,2) NOT NULL,
    [valued_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_TradeInValuation_valued_at] DEFAULT (SYSUTCDATETIME()),
    [valid_until] DATE NOT NULL,
    [status] VARCHAR(8) NOT NULL CONSTRAINT [DF_TradeInValuation_status] DEFAULT ('Offered'),
    [resulting_vehicle_id] INT NULL,
    CONSTRAINT [PK_TradeInValuation] PRIMARY KEY ([valuation_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Booking', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Booking] (
    [booking_id] INT IDENTITY(1,1) NOT NULL,
    [booking_no] VARCHAR(20) NOT NULL,
    [inquiry_id] BIGINT NOT NULL,
    [vehicle_id] INT NOT NULL,
    [consultant_id] INT NOT NULL,
    [branch_id] INT NOT NULL,
    [trade_in_valuation_id] INT NULL,
    [list_price_at_booking] DECIMAL(14,2) NOT NULL,
    [agreed_price] DECIMAL(14,2) NOT NULL,
    [discount_amount] DECIMAL(14,2) NOT NULL CONSTRAINT [DF_Booking_discount_amount] DEFAULT (0),
    [trade_in_credit] DECIMAL(14,2) NOT NULL CONSTRAINT [DF_Booking_trade_in_credit] DEFAULT (0),
    [payment_mode] VARCHAR(11) NOT NULL,
    [lease_bank] VARCHAR(12) NULL,
    [status] VARCHAR(10) NOT NULL CONSTRAINT [DF_Booking_status] DEFAULT ('Pending'),
    [booked_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Booking_booked_at] DEFAULT (SYSUTCDATETIME()),
    [confirmed_at] DATETIME2(3) NULL,
    [fully_paid_at] DATETIME2(3) NULL,
    [cancelled_at] DATETIME2(3) NULL,
    [cancel_reason] VARCHAR(18) NULL,
    [expected_delivery_date] DATE NULL,
    CONSTRAINT [PK_Booking] PRIMARY KEY ([booking_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Delivery', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Delivery] (
    [delivery_id] INT IDENTITY(1,1) NOT NULL,
    [booking_id] INT NOT NULL,
    [delivered_by_employee_id] INT NOT NULL,
    [delivered_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Delivery_delivered_at] DEFAULT (SYSUTCDATETIME()),
    [odometer_km] INT NOT NULL CONSTRAINT [DF_Delivery_odometer_km] DEFAULT (0),
    [registration_no] VARCHAR(15) NULL,
    [documents_handed] BIT NOT NULL CONSTRAINT [DF_Delivery_documents_handed] DEFAULT (0),
    [remarks] NVARCHAR(300) NULL,
    CONSTRAINT [PK_Delivery] PRIMARY KEY ([delivery_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Make', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Make] (
    [make_id] INT IDENTITY(1,1) NOT NULL,
    [name] VARCHAR(40) NOT NULL,
    [country_of_origin] VARCHAR(40) NOT NULL,
    [local_assembler] VARCHAR(80) NULL,
    CONSTRAINT [PK_Make] PRIMARY KEY ([make_id])
);
END;
GO
IF OBJECT_ID(N'dbo.VehicleModel', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[VehicleModel] (
    [model_id] INT IDENTITY(1,1) NOT NULL,
    [make_id] INT NOT NULL,
    [model_name] VARCHAR(40) NOT NULL,
    [body_type] VARCHAR(10) NOT NULL,
    [segment] VARCHAR(10) NOT NULL CONSTRAINT [DF_VehicleModel_segment] DEFAULT ('Passenger'),
    CONSTRAINT [PK_VehicleModel] PRIMARY KEY ([model_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Variant', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Variant] (
    [variant_id] INT IDENTITY(1,1) NOT NULL,
    [model_id] INT NOT NULL,
    [variant_name] VARCHAR(60) NOT NULL,
    [engine_cc] SMALLINT NOT NULL,
    [fuel_type] VARCHAR(8) NOT NULL,
    [transmission] VARCHAR(9) NOT NULL,
    [list_price] DECIMAL(14,2) NOT NULL,
    [is_popular] BIT NOT NULL CONSTRAINT [DF_Variant_is_popular] DEFAULT (0),
    [min_branch_stock] TINYINT NOT NULL CONSTRAINT [DF_Variant_min_branch_stock] DEFAULT (2),
    [is_active] BIT NOT NULL CONSTRAINT [DF_Variant_is_active] DEFAULT (1),
    CONSTRAINT [PK_Variant] PRIMARY KEY ([variant_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Vehicle', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Vehicle] (
    [vehicle_id] INT IDENTITY(1,1) NOT NULL,
    [chassis_no] VARCHAR(17) NOT NULL,
    [engine_no] VARCHAR(20) NOT NULL,
    [variant_id] INT NOT NULL,
    [colour] VARCHAR(30) NOT NULL,
    [model_year] SMALLINT NOT NULL,
    [condition] VARCHAR(7) NOT NULL CONSTRAINT [DF_Vehicle_condition] DEFAULT ('New'),
    [current_branch_id] INT NOT NULL,
    [status] VARCHAR(9) NOT NULL CONSTRAINT [DF_Vehicle_status] DEFAULT ('Available'),
    [status_changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Vehicle_status_changed_at] DEFAULT (SYSUTCDATETIME()),
    [purchase_cost] DECIMAL(14,2) NOT NULL,
    [asking_price] DECIMAL(14,2) NULL,
    [received_at] DATE NOT NULL,
    [supplier_id] INT NULL,
    [procurement_order_id] INT NULL,
    [is_demo] BIT NOT NULL CONSTRAINT [DF_Vehicle_is_demo] DEFAULT (0),
    [row_ver] ROWVERSION NOT NULL,
    CONSTRAINT [PK_Vehicle] PRIMARY KEY ([vehicle_id])
);
END;
GO
IF OBJECT_ID(N'dbo.UsedVehicleDetail', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[UsedVehicleDetail] (
    [vehicle_id] INT NOT NULL,
    [registration_no] VARCHAR(15) NOT NULL,
    [registration_city] VARCHAR(40) NOT NULL,
    [mileage_km] INT NOT NULL,
    [previous_owner_count] TINYINT NOT NULL CONSTRAINT [DF_UsedVehicleDetail_previous_owner_count] DEFAULT (1),
    [inspection_grade] CHAR(1) NOT NULL,
    [inspected_on] DATE NOT NULL,
    [inspected_by_employee_id] INT NOT NULL,
    [accident_history] BIT NOT NULL CONSTRAINT [DF_UsedVehicleDetail_accident_history] DEFAULT (0),
    CONSTRAINT [PK_UsedVehicleDetail] PRIMARY KEY ([vehicle_id])
);
END;
GO
IF OBJECT_ID(N'dbo.VehicleStatusHistory', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[VehicleStatusHistory] (
    [history_id] BIGINT IDENTITY(1,1) NOT NULL,
    [vehicle_id] INT NOT NULL,
    [from_status] VARCHAR(9) NULL,
    [to_status] VARCHAR(9) NOT NULL,
    [branch_id] INT NOT NULL,
    [changed_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_VehicleStatusHistory_changed_at] DEFAULT (SYSUTCDATETIME()),
    [changed_by_user_id] INT NULL,
    CONSTRAINT [PK_VehicleStatusHistory] PRIMARY KEY ([history_id])
);
END;
GO
IF OBJECT_ID(N'dbo.VehicleTransfer', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[VehicleTransfer] (
    [transfer_id] INT IDENTITY(1,1) NOT NULL,
    [vehicle_id] INT NOT NULL,
    [from_branch_id] INT NOT NULL,
    [to_branch_id] INT NOT NULL,
    [booking_id] INT NULL,
    [reason] NVARCHAR(200) NOT NULL,
    [status] VARCHAR(10) NOT NULL CONSTRAINT [DF_VehicleTransfer_status] DEFAULT ('Requested'),
    [requested_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_VehicleTransfer_requested_at] DEFAULT (SYSUTCDATETIME()),
    [dispatched_at] DATETIME2(3) NULL,
    [received_at] DATETIME2(3) NULL,
    [carrier] VARCHAR(60) NULL,
    [transport_cost] DECIMAL(14,2) NOT NULL CONSTRAINT [DF_VehicleTransfer_transport_cost] DEFAULT (0),
    CONSTRAINT [PK_VehicleTransfer] PRIMARY KEY ([transfer_id])
);
END;
GO
IF OBJECT_ID(N'dbo.InventoryItem', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[InventoryItem] (
    [item_id] INT IDENTITY(1,1) NOT NULL,
    [sku] VARCHAR(20) NOT NULL,
    [name] NVARCHAR(100) NOT NULL,
    [item_type] VARCHAR(9) NOT NULL,
    [unit_of_measure] VARCHAR(6) NOT NULL CONSTRAINT [DF_InventoryItem_unit_of_measure] DEFAULT ('Piece'),
    [unit_cost] DECIMAL(14,2) NOT NULL,
    [unit_price] DECIMAL(14,2) NOT NULL,
    [default_reorder_level] INT NOT NULL CONSTRAINT [DF_InventoryItem_default_reorder_level] DEFAULT (5),
    [is_popular] BIT NOT NULL CONSTRAINT [DF_InventoryItem_is_popular] DEFAULT (0),
    [supplier_id] INT NULL,
    [is_active] BIT NOT NULL CONSTRAINT [DF_InventoryItem_is_active] DEFAULT (1),
    CONSTRAINT [PK_InventoryItem] PRIMARY KEY ([item_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Part', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Part] (
    [item_id] INT NOT NULL,
    [part_no] VARCHAR(30) NOT NULL,
    [category] VARCHAR(12) NOT NULL,
    [warranty_months] TINYINT NOT NULL CONSTRAINT [DF_Part_warranty_months] DEFAULT (0),
    [is_warranty_eligible] BIT NOT NULL CONSTRAINT [DF_Part_is_warranty_eligible] DEFAULT (0),
    CONSTRAINT [PK_Part] PRIMARY KEY ([item_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Accessory', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Accessory] (
    [item_id] INT NOT NULL,
    [accessory_type] VARCHAR(14) NOT NULL,
    [brand] VARCHAR(40) NULL,
    [is_genuine] BIT NOT NULL CONSTRAINT [DF_Accessory_is_genuine] DEFAULT (1),
    [fitting_minutes] SMALLINT NOT NULL CONSTRAINT [DF_Accessory_fitting_minutes] DEFAULT (0),
    CONSTRAINT [PK_Accessory] PRIMARY KEY ([item_id])
);
END;
GO
IF OBJECT_ID(N'dbo.StockMovement', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[StockMovement] (
    [movement_id] BIGINT IDENTITY(1,1) NOT NULL,
    [item_id] INT NOT NULL,
    [branch_id] INT NOT NULL,
    [movement_type] VARCHAR(11) NOT NULL,
    [quantity] INT NOT NULL,
    [unit_cost] DECIMAL(14,2) NULL,
    [moved_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_StockMovement_moved_at] DEFAULT (SYSUTCDATETIME()),
    [service_job_id] INT NULL,
    [procurement_order_id] INT NULL,
    [invoice_id] INT NULL,
    [counterpart_branch_id] INT NULL,
    [transfer_ref] UNIQUEIDENTIFIER NULL,
    [performed_by_user_id] INT NULL,
    [remarks] NVARCHAR(200) NULL,
    CONSTRAINT [PK_StockMovement] PRIMARY KEY ([movement_id])
);
END;
GO
IF OBJECT_ID(N'dbo.SystemAlert', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[SystemAlert] (
    [alert_id] INT IDENTITY(1,1) NOT NULL,
    [alert_type] VARCHAR(15) NOT NULL,
    [severity] VARCHAR(8) NOT NULL CONSTRAINT [DF_SystemAlert_severity] DEFAULT ('Warning'),
    [branch_id] INT NOT NULL,
    [item_id] INT NULL,
    [variant_id] INT NULL,
    [service_job_id] INT NULL,
    [inquiry_id] BIGINT NULL,
    [message] NVARCHAR(300) NOT NULL,
    [raised_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_SystemAlert_raised_at] DEFAULT (SYSUTCDATETIME()),
    [acknowledged_at] DATETIME2(3) NULL,
    [acknowledged_by_user_id] INT NULL,
    CONSTRAINT [PK_SystemAlert] PRIMARY KEY ([alert_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Supplier', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Supplier] (
    [supplier_id] INT IDENTITY(1,1) NOT NULL,
    [name] VARCHAR(100) NOT NULL,
    [supplier_type] VARCHAR(16) NOT NULL,
    [ntn] VARCHAR(15) NULL,
    [city] VARCHAR(40) NOT NULL,
    [contact_phone] VARCHAR(15) NULL,
    [is_active] BIT NOT NULL CONSTRAINT [DF_Supplier_is_active] DEFAULT (1),
    CONSTRAINT [PK_Supplier] PRIMARY KEY ([supplier_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ProcurementOrder', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ProcurementOrder] (
    [procurement_order_id] INT IDENTITY(1,1) NOT NULL,
    [po_no] VARCHAR(20) NOT NULL,
    [supplier_id] INT NOT NULL,
    [branch_id] INT NOT NULL,
    [order_type] VARCHAR(7) NOT NULL,
    [status] VARCHAR(15) NOT NULL CONSTRAINT [DF_ProcurementOrder_status] DEFAULT ('Draft'),
    [created_by_user_id] INT NOT NULL,
    [created_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ProcurementOrder_created_at] DEFAULT (SYSUTCDATETIME()),
    [ordered_at] DATETIME2(3) NULL,
    [expected_at] DATE NULL,
    [received_at] DATETIME2(3) NULL,
    CONSTRAINT [PK_ProcurementOrder] PRIMARY KEY ([procurement_order_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ProcurementOrderLine', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ProcurementOrderLine] (
    [procurement_order_id] INT NOT NULL,
    [line_no] SMALLINT NOT NULL,
    [item_id] INT NULL,
    [variant_id] INT NULL,
    [quantity] INT NOT NULL,
    [unit_cost] DECIMAL(14,2) NOT NULL,
    [qty_received] INT NOT NULL CONSTRAINT [DF_ProcurementOrderLine_qty_received] DEFAULT (0),
    CONSTRAINT [PK_ProcurementOrderLine] PRIMARY KEY ([procurement_order_id], [line_no])
);
END;
GO
IF OBJECT_ID(N'dbo.Workshop', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Workshop] (
    [workshop_id] INT IDENTITY(1,1) NOT NULL,
    [branch_id] INT NOT NULL,
    [name] VARCHAR(100) NOT NULL,
    [manager_employee_id] INT NULL,
    [opening_time] TIME(0) NOT NULL CONSTRAINT [DF_Workshop_opening_time] DEFAULT ('09:00'),
    [closing_time] TIME(0) NOT NULL CONSTRAINT [DF_Workshop_closing_time] DEFAULT ('19:00'),
    [is_active] BIT NOT NULL CONSTRAINT [DF_Workshop_is_active] DEFAULT (1),
    CONSTRAINT [PK_Workshop] PRIMARY KEY ([workshop_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ServiceBay', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ServiceBay] (
    [workshop_id] INT NOT NULL,
    [bay_no] TINYINT NOT NULL,
    [bay_type] VARCHAR(11) NOT NULL CONSTRAINT [DF_ServiceBay_bay_type] DEFAULT ('General'),
    [bay_status] VARCHAR(12) NOT NULL CONSTRAINT [DF_ServiceBay_bay_status] DEFAULT ('Free'),
    CONSTRAINT [PK_ServiceBay] PRIMARY KEY ([workshop_id], [bay_no])
);
END;
GO
IF OBJECT_ID(N'dbo.CustomerVehicle', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[CustomerVehicle] (
    [customer_vehicle_id] INT IDENTITY(1,1) NOT NULL,
    [customer_id] INT NOT NULL,
    [vehicle_id] INT NULL,
    [variant_id] INT NULL,
    [chassis_no] VARCHAR(17) NULL,
    [registration_no] VARCHAR(15) NULL,
    [model_year] SMALLINT NULL,
    [warranty_expires_on] DATE NULL,
    CONSTRAINT [PK_CustomerVehicle] PRIMARY KEY ([customer_vehicle_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ServiceJob', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ServiceJob] (
    [service_job_id] INT IDENTITY(1,1) NOT NULL,
    [job_no] VARCHAR(20) NOT NULL,
    [customer_vehicle_id] INT NOT NULL,
    [workshop_id] INT NOT NULL,
    [bay_no] TINYINT NULL,
    [inquiry_id] BIGINT NULL,
    [advisor_employee_id] INT NULL,
    [job_type] VARCHAR(8) NOT NULL,
    [priority] VARCHAR(6) NOT NULL CONSTRAINT [DF_ServiceJob_priority] DEFAULT ('Normal'),
    [status] VARCHAR(12) NOT NULL CONSTRAINT [DF_ServiceJob_status] DEFAULT ('Queued'),
    [complaint] NVARCHAR(500) NOT NULL,
    [odometer_km] INT NOT NULL,
    [opened_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ServiceJob_opened_at] DEFAULT (SYSUTCDATETIME()),
    [promised_at] DATETIME2(3) NOT NULL,
    [started_at] DATETIME2(3) NULL,
    [completed_at] DATETIME2(3) NULL,
    [closed_at] DATETIME2(3) NULL,
    [escalation_level] TINYINT NOT NULL CONSTRAINT [DF_ServiceJob_escalation_level] DEFAULT (0),
    [escalated_at] DATETIME2(3) NULL,
    [labour_charge] DECIMAL(14,2) NOT NULL CONSTRAINT [DF_ServiceJob_labour_charge] DEFAULT (0),
    CONSTRAINT [PK_ServiceJob] PRIMARY KEY ([service_job_id])
);
END;
GO
IF OBJECT_ID(N'dbo.Invoice', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Invoice] (
    [invoice_id] INT IDENTITY(1,1) NOT NULL,
    [invoice_no] VARCHAR(25) NOT NULL,
    [booking_id] INT NULL,
    [service_job_id] INT NULL,
    [branch_id] INT NOT NULL,
    [issued_by_user_id] INT NOT NULL,
    [issued_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Invoice_issued_at] DEFAULT (SYSUTCDATETIME()),
    [tax_amount] DECIMAL(14,2) NOT NULL CONSTRAINT [DF_Invoice_tax_amount] DEFAULT (0),
    [total_amount] DECIMAL(14,2) NOT NULL CONSTRAINT [DF_Invoice_total_amount] DEFAULT (0),
    [status] VARCHAR(8) NOT NULL CONSTRAINT [DF_Invoice_status] DEFAULT ('Unpaid'),
    CONSTRAINT [PK_Invoice] PRIMARY KEY ([invoice_id])
);
END;
GO
IF OBJECT_ID(N'dbo.InvoiceLine', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[InvoiceLine] (
    [invoice_id] INT NOT NULL,
    [line_no] SMALLINT NOT NULL,
    [line_type] VARCHAR(13) NOT NULL,
    [description] NVARCHAR(200) NOT NULL,
    [vehicle_id] INT NULL,
    [item_id] INT NULL,
    [quantity] DECIMAL(8,2) NOT NULL CONSTRAINT [DF_InvoiceLine_quantity] DEFAULT (1),
    [unit_price] DECIMAL(14,2) NOT NULL,
    CONSTRAINT [PK_InvoiceLine] PRIMARY KEY ([invoice_id], [line_no])
);
END;
GO
IF OBJECT_ID(N'dbo.Payment', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[Payment] (
    [payment_id] INT IDENTITY(1,1) NOT NULL,
    [receipt_no] VARCHAR(25) NOT NULL,
    [invoice_id] INT NOT NULL,
    [payment_type] VARCHAR(17) NOT NULL,
    [method] VARCHAR(12) NOT NULL,
    [amount] DECIMAL(14,2) NOT NULL,
    [paid_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_Payment_paid_at] DEFAULT (SYSUTCDATETIME()),
    [received_by_user_id] INT NOT NULL,
    [installment_no] TINYINT NULL,
    [lease_bank] VARCHAR(12) NULL,
    [lease_reference_enc] VARBINARY(256) NULL,
    [lease_reference_hash] CHAR(64) NULL,
    [instrument_ref] VARCHAR(30) NULL,
    [approval_request_id] INT NULL,
    CONSTRAINT [PK_Payment] PRIMARY KEY ([payment_id])
);
END;
GO
IF OBJECT_ID(N'dbo.FinancialTransaction', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[FinancialTransaction] (
    [txn_id] BIGINT IDENTITY(1,1) NOT NULL,
    [branch_id] INT NOT NULL,
    [txn_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_FinancialTransaction_txn_at] DEFAULT (SYSUTCDATETIME()),
    [category] VARCHAR(11) NOT NULL,
    [sub_category] VARCHAR(23) NOT NULL,
    [direction] CHAR(3) NOT NULL,
    [amount] DECIMAL(14,2) NOT NULL,
    [payment_id] INT NULL,
    [procurement_order_id] INT NULL,
    [service_job_id] INT NULL,
    [transfer_id] INT NULL,
    [employee_id] INT NULL,
    [reverses_txn_id] BIGINT NULL,
    [description] NVARCHAR(200) NOT NULL,
    [posted_by_user_id] INT NULL,
    CONSTRAINT [PK_FinancialTransaction] PRIMARY KEY ([txn_id])
);
END;
GO
IF OBJECT_ID(N'dbo.BranchBudget', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[BranchBudget] (
    [budget_id] INT IDENTITY(1,1) NOT NULL,
    [branch_id] INT NOT NULL,
    [budget_month] DATE NOT NULL,
    [budget_category] VARCHAR(15) NOT NULL,
    [amount] DECIMAL(14,2) NOT NULL,
    [set_by_user_id] INT NOT NULL,
    [set_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_BranchBudget_set_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_BranchBudget] PRIMARY KEY ([budget_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ApprovalRequest', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ApprovalRequest] (
    [approval_request_id] INT IDENTITY(1,1) NOT NULL,
    [request_type] VARCHAR(11) NOT NULL,
    [status] VARCHAR(9) NOT NULL CONSTRAINT [DF_ApprovalRequest_status] DEFAULT ('Pending'),
    [policy_id] INT NOT NULL,
    [requested_by_user_id] INT NOT NULL,
    [branch_id] INT NOT NULL,
    [booking_id] INT NULL,
    [transfer_id] INT NULL,
    [procurement_order_id] INT NULL,
    [requested_amount] DECIMAL(14,2) NULL,
    [requested_discount_pct] DECIMAL(5,2) NULL,
    [reason] NVARCHAR(500) NOT NULL,
    [requested_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ApprovalRequest_requested_at] DEFAULT (SYSUTCDATETIME()),
    [decided_at] DATETIME2(3) NULL,
    [executed_at] DATETIME2(3) NULL,
    CONSTRAINT [PK_ApprovalRequest] PRIMARY KEY ([approval_request_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ApprovalAction', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ApprovalAction] (
    [action_id] INT IDENTITY(1,1) NOT NULL,
    [approval_request_id] INT NOT NULL,
    [action] VARCHAR(9) NOT NULL,
    [acted_by_user_id] INT NULL,
    [acted_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ApprovalAction_acted_at] DEFAULT (SYSUTCDATETIME()),
    [comment] NVARCHAR(500) NULL,
    CONSTRAINT [PK_ApprovalAction] PRIMARY KEY ([action_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ApprovalPolicy', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ApprovalPolicy] (
    [policy_id] INT IDENTITY(1,1) NOT NULL,
    [request_type] VARCHAR(11) NOT NULL,
    [threshold_amount] DECIMAL(14,2) NULL,
    [approver_role_id] INT NOT NULL,
    [is_active] BIT NOT NULL CONSTRAINT [DF_ApprovalPolicy_is_active] DEFAULT (1),
    CONSTRAINT [PK_ApprovalPolicy] PRIMARY KEY ([policy_id])
);
END;
GO
IF OBJECT_ID(N'dbo.AuditLog', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[AuditLog] (
    [audit_id] BIGINT IDENTITY(1,1) NOT NULL,
    [table_name] VARCHAR(60) NOT NULL,
    [operation] VARCHAR(12) NOT NULL,
    [key_value] VARCHAR(100) NULL,
    [old_values] NVARCHAR(MAX) NULL,
    [new_values] NVARCHAR(MAX) NULL,
    [app_user_id] INT NULL,
    [db_login] NVARCHAR(128) NOT NULL CONSTRAINT [DF_AuditLog_db_login] DEFAULT (SUSER_SNAME()),
    [host_name] NVARCHAR(128) NULL CONSTRAINT [DF_AuditLog_host_name] DEFAULT (HOST_NAME()),
    [logged_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_AuditLog_logged_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_AuditLog] PRIMARY KEY ([audit_id])
);
END;
GO
IF OBJECT_ID(N'dbo.TransactionLog', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[TransactionLog] (
    [log_id] BIGINT IDENTITY(1,1) NOT NULL,
    [procedure_name] NVARCHAR(128) NOT NULL,
    [outcome] VARCHAR(10) NOT NULL,
    [error_number] INT NULL,
    [error_message] NVARCHAR(2048) NULL,
    [parameters] NVARCHAR(1000) NULL,
    [app_user_id] INT NULL,
    [started_at] DATETIME2(3) NOT NULL,
    [ended_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_TransactionLog_ended_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_TransactionLog] PRIMARY KEY ([log_id])
);
END;
GO
IF OBJECT_ID(N'dbo.EventOutbox', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[EventOutbox] (
    [event_id] BIGINT IDENTITY(1,1) NOT NULL,
    [event_type] VARCHAR(40) NOT NULL,
    [aggregate_type] VARCHAR(30) NOT NULL,
    [aggregate_id] BIGINT NOT NULL,
    [branch_id] INT NULL,
    [payload] NVARCHAR(2000) NOT NULL,
    [created_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_EventOutbox_created_at] DEFAULT (SYSUTCDATETIME()),
    [published_at] DATETIME2(3) NULL,
    CONSTRAINT [PK_EventOutbox] PRIMARY KEY ([event_id])
);
END;
GO
IF OBJECT_ID(N'dbo.StatusTransition', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[StatusTransition] (
    [entity_name] VARCHAR(20) NOT NULL,
    [from_status] VARCHAR(15) NOT NULL,
    [to_status] VARCHAR(15) NOT NULL,
    [performed_by] VARCHAR(80) NOT NULL,
    CONSTRAINT [PK_StatusTransition] PRIMARY KEY ([entity_name], [from_status], [to_status])
);
END;
GO
IF OBJECT_ID(N'dbo.CustomerPhone', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[CustomerPhone] (
    [customer_id] INT NOT NULL,
    [phone_hash] CHAR(64) NOT NULL,
    [phone_enc] VARBINARY(256) NOT NULL,
    [phone_type] VARCHAR(6) NOT NULL,
    [is_primary] BIT NOT NULL CONSTRAINT [DF_CustomerPhone_is_primary] DEFAULT (0),
    CONSTRAINT [PK_CustomerPhone] PRIMARY KEY ([customer_id], [phone_hash])
);
END;
GO
IF OBJECT_ID(N'dbo.RolePermission', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[RolePermission] (
    [role_id] INT NOT NULL,
    [permission_id] INT NOT NULL,
    [granted_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_RolePermission_granted_at] DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT [PK_RolePermission] PRIMARY KEY ([role_id], [permission_id])
);
END;
GO
IF OBJECT_ID(N'dbo.BranchStock', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[BranchStock] (
    [branch_id] INT NOT NULL,
    [item_id] INT NOT NULL,
    [qty_on_hand] INT NOT NULL CONSTRAINT [DF_BranchStock_qty_on_hand] DEFAULT (0),
    [qty_reserved] INT NOT NULL CONSTRAINT [DF_BranchStock_qty_reserved] DEFAULT (0),
    [reorder_level] INT NOT NULL,
    [last_movement_at] DATETIME2(3) NULL,
    CONSTRAINT [PK_BranchStock] PRIMARY KEY ([branch_id], [item_id])
);
END;
GO
IF OBJECT_ID(N'dbo.ServiceJobPart', N'U') IS NULL
BEGIN
CREATE TABLE dbo.[ServiceJobPart] (
    [service_job_id] INT NOT NULL,
    [item_id] INT NOT NULL,
    [qty_issued] INT NOT NULL,
    [qty_consumed] INT NOT NULL CONSTRAINT [DF_ServiceJobPart_qty_consumed] DEFAULT (0),
    [qty_returned] INT NOT NULL CONSTRAINT [DF_ServiceJobPart_qty_returned] DEFAULT (0),
    [unit_price] DECIMAL(14,2) NOT NULL,
    [is_warranty_claim] BIT NOT NULL CONSTRAINT [DF_ServiceJobPart_is_warranty_claim] DEFAULT (0),
    [issued_at] DATETIME2(3) NOT NULL CONSTRAINT [DF_ServiceJobPart_issued_at] DEFAULT (SYSUTCDATETIME()),
    [issued_by_user_id] INT NULL,
    CONSTRAINT [PK_ServiceJobPart] PRIMARY KEY ([service_job_id], [item_id])
);
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Branch_Employee')
ALTER TABLE dbo.[Branch] WITH CHECK ADD CONSTRAINT [FK_Branch_Employee] FOREIGN KEY ([manager_employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Employee_Branch')
ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [FK_Employee_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SalesConsultant_Employee')
ALTER TABLE dbo.[SalesConsultant] WITH CHECK ADD CONSTRAINT [FK_SalesConsultant_Employee] FOREIGN KEY ([employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_AppUser_Employee')
ALTER TABLE dbo.[AppUser] WITH CHECK ADD CONSTRAINT [FK_AppUser_Employee] FOREIGN KEY ([employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_AppUser_Role')
ALTER TABLE dbo.[AppUser] WITH CHECK ADD CONSTRAINT [FK_AppUser_Role] FOREIGN KEY ([role_id]) REFERENCES dbo.[Role] ([role_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ConsultantStatusHistory_SalesConsultant')
ALTER TABLE dbo.[ConsultantStatusHistory] WITH CHECK ADD CONSTRAINT [FK_ConsultantStatusHistory_SalesConsultant] FOREIGN KEY ([consultant_id]) REFERENCES dbo.[SalesConsultant] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ConsultantStatusHistory_AppUser')
ALTER TABLE dbo.[ConsultantStatusHistory] WITH CHECK ADD CONSTRAINT [FK_ConsultantStatusHistory_AppUser] FOREIGN KEY ([changed_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Inquiry_Customer')
ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [FK_Inquiry_Customer] FOREIGN KEY ([customer_id]) REFERENCES dbo.[Customer] ([customer_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Inquiry_Branch')
ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [FK_Inquiry_Branch] FOREIGN KEY ([preferred_branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Inquiry_Variant')
ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [FK_Inquiry_Variant] FOREIGN KEY ([variant_id]) REFERENCES dbo.[Variant] ([variant_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_InquiryStatusHistory_Inquiry')
ALTER TABLE dbo.[InquiryStatusHistory] WITH CHECK ADD CONSTRAINT [FK_InquiryStatusHistory_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_InquiryStatusHistory_AppUser')
ALTER TABLE dbo.[InquiryStatusHistory] WITH CHECK ADD CONSTRAINT [FK_InquiryStatusHistory_AppUser] FOREIGN KEY ([changed_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ConsultantAssignment_Inquiry')
ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [FK_ConsultantAssignment_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ConsultantAssignment_SalesConsultant')
ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [FK_ConsultantAssignment_SalesConsultant] FOREIGN KEY ([consultant_id]) REFERENCES dbo.[SalesConsultant] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ConsultantAssignment_AppUser')
ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [FK_ConsultantAssignment_AppUser] FOREIGN KEY ([assigned_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TestDrive_Inquiry')
ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [FK_TestDrive_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TestDrive_Vehicle')
ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [FK_TestDrive_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TestDrive_SalesConsultant')
ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [FK_TestDrive_SalesConsultant] FOREIGN KEY ([consultant_id]) REFERENCES dbo.[SalesConsultant] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TradeInValuation_Customer')
ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [FK_TradeInValuation_Customer] FOREIGN KEY ([customer_id]) REFERENCES dbo.[Customer] ([customer_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TradeInValuation_Inquiry')
ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [FK_TradeInValuation_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TradeInValuation_Employee')
ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [FK_TradeInValuation_Employee] FOREIGN KEY ([evaluator_employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TradeInValuation_Variant')
ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [FK_TradeInValuation_Variant] FOREIGN KEY ([variant_id]) REFERENCES dbo.[Variant] ([variant_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TradeInValuation_Vehicle')
ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [FK_TradeInValuation_Vehicle] FOREIGN KEY ([resulting_vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Booking_Inquiry')
ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [FK_Booking_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Booking_Vehicle')
ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [FK_Booking_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Booking_SalesConsultant')
ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [FK_Booking_SalesConsultant] FOREIGN KEY ([consultant_id]) REFERENCES dbo.[SalesConsultant] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Booking_Branch')
ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [FK_Booking_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Booking_TradeInValuation')
ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [FK_Booking_TradeInValuation] FOREIGN KEY ([trade_in_valuation_id]) REFERENCES dbo.[TradeInValuation] ([valuation_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Delivery_Booking')
ALTER TABLE dbo.[Delivery] WITH CHECK ADD CONSTRAINT [FK_Delivery_Booking] FOREIGN KEY ([booking_id]) REFERENCES dbo.[Booking] ([booking_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Delivery_Employee')
ALTER TABLE dbo.[Delivery] WITH CHECK ADD CONSTRAINT [FK_Delivery_Employee] FOREIGN KEY ([delivered_by_employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleModel_Make')
ALTER TABLE dbo.[VehicleModel] WITH CHECK ADD CONSTRAINT [FK_VehicleModel_Make] FOREIGN KEY ([make_id]) REFERENCES dbo.[Make] ([make_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Variant_VehicleModel')
ALTER TABLE dbo.[Variant] WITH CHECK ADD CONSTRAINT [FK_Variant_VehicleModel] FOREIGN KEY ([model_id]) REFERENCES dbo.[VehicleModel] ([model_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Vehicle_Variant')
ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [FK_Vehicle_Variant] FOREIGN KEY ([variant_id]) REFERENCES dbo.[Variant] ([variant_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Vehicle_Branch')
ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [FK_Vehicle_Branch] FOREIGN KEY ([current_branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Vehicle_Supplier')
ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [FK_Vehicle_Supplier] FOREIGN KEY ([supplier_id]) REFERENCES dbo.[Supplier] ([supplier_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Vehicle_ProcurementOrder')
ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [FK_Vehicle_ProcurementOrder] FOREIGN KEY ([procurement_order_id]) REFERENCES dbo.[ProcurementOrder] ([procurement_order_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_UsedVehicleDetail_Vehicle')
ALTER TABLE dbo.[UsedVehicleDetail] WITH CHECK ADD CONSTRAINT [FK_UsedVehicleDetail_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_UsedVehicleDetail_Employee')
ALTER TABLE dbo.[UsedVehicleDetail] WITH CHECK ADD CONSTRAINT [FK_UsedVehicleDetail_Employee] FOREIGN KEY ([inspected_by_employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleStatusHistory_Vehicle')
ALTER TABLE dbo.[VehicleStatusHistory] WITH CHECK ADD CONSTRAINT [FK_VehicleStatusHistory_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleStatusHistory_Branch')
ALTER TABLE dbo.[VehicleStatusHistory] WITH CHECK ADD CONSTRAINT [FK_VehicleStatusHistory_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleStatusHistory_AppUser')
ALTER TABLE dbo.[VehicleStatusHistory] WITH CHECK ADD CONSTRAINT [FK_VehicleStatusHistory_AppUser] FOREIGN KEY ([changed_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleTransfer_Vehicle')
ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [FK_VehicleTransfer_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleTransfer_Branch_from_branch_id')
ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [FK_VehicleTransfer_Branch_from_branch_id] FOREIGN KEY ([from_branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleTransfer_Branch_to_branch_id')
ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [FK_VehicleTransfer_Branch_to_branch_id] FOREIGN KEY ([to_branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_VehicleTransfer_Booking')
ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [FK_VehicleTransfer_Booking] FOREIGN KEY ([booking_id]) REFERENCES dbo.[Booking] ([booking_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_InventoryItem_Supplier')
ALTER TABLE dbo.[InventoryItem] WITH CHECK ADD CONSTRAINT [FK_InventoryItem_Supplier] FOREIGN KEY ([supplier_id]) REFERENCES dbo.[Supplier] ([supplier_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Part_InventoryItem')
ALTER TABLE dbo.[Part] WITH CHECK ADD CONSTRAINT [FK_Part_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Accessory_InventoryItem')
ALTER TABLE dbo.[Accessory] WITH CHECK ADD CONSTRAINT [FK_Accessory_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_InventoryItem')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_Branch_branch_id')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_Branch_branch_id] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_ServiceJob')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_ServiceJob] FOREIGN KEY ([service_job_id]) REFERENCES dbo.[ServiceJob] ([service_job_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_ProcurementOrder')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_ProcurementOrder] FOREIGN KEY ([procurement_order_id]) REFERENCES dbo.[ProcurementOrder] ([procurement_order_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_Invoice')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_Invoice] FOREIGN KEY ([invoice_id]) REFERENCES dbo.[Invoice] ([invoice_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_Branch_counterpart_branch_id')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_Branch_counterpart_branch_id] FOREIGN KEY ([counterpart_branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_StockMovement_AppUser')
ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [FK_StockMovement_AppUser] FOREIGN KEY ([performed_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SystemAlert_Branch')
ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [FK_SystemAlert_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SystemAlert_InventoryItem')
ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [FK_SystemAlert_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SystemAlert_Variant')
ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [FK_SystemAlert_Variant] FOREIGN KEY ([variant_id]) REFERENCES dbo.[Variant] ([variant_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SystemAlert_ServiceJob')
ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [FK_SystemAlert_ServiceJob] FOREIGN KEY ([service_job_id]) REFERENCES dbo.[ServiceJob] ([service_job_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SystemAlert_Inquiry')
ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [FK_SystemAlert_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_SystemAlert_AppUser')
ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [FK_SystemAlert_AppUser] FOREIGN KEY ([acknowledged_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ProcurementOrder_Supplier')
ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [FK_ProcurementOrder_Supplier] FOREIGN KEY ([supplier_id]) REFERENCES dbo.[Supplier] ([supplier_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ProcurementOrder_Branch')
ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [FK_ProcurementOrder_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ProcurementOrder_AppUser')
ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [FK_ProcurementOrder_AppUser] FOREIGN KEY ([created_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ProcurementOrderLine_ProcurementOrder')
ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [FK_ProcurementOrderLine_ProcurementOrder] FOREIGN KEY ([procurement_order_id]) REFERENCES dbo.[ProcurementOrder] ([procurement_order_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ProcurementOrderLine_InventoryItem')
ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [FK_ProcurementOrderLine_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ProcurementOrderLine_Variant')
ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [FK_ProcurementOrderLine_Variant] FOREIGN KEY ([variant_id]) REFERENCES dbo.[Variant] ([variant_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Workshop_Branch')
ALTER TABLE dbo.[Workshop] WITH CHECK ADD CONSTRAINT [FK_Workshop_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Workshop_Employee')
ALTER TABLE dbo.[Workshop] WITH CHECK ADD CONSTRAINT [FK_Workshop_Employee] FOREIGN KEY ([manager_employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceBay_Workshop')
ALTER TABLE dbo.[ServiceBay] WITH CHECK ADD CONSTRAINT [FK_ServiceBay_Workshop] FOREIGN KEY ([workshop_id]) REFERENCES dbo.[Workshop] ([workshop_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_CustomerVehicle_Customer')
ALTER TABLE dbo.[CustomerVehicle] WITH CHECK ADD CONSTRAINT [FK_CustomerVehicle_Customer] FOREIGN KEY ([customer_id]) REFERENCES dbo.[Customer] ([customer_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_CustomerVehicle_Vehicle')
ALTER TABLE dbo.[CustomerVehicle] WITH CHECK ADD CONSTRAINT [FK_CustomerVehicle_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_CustomerVehicle_Variant')
ALTER TABLE dbo.[CustomerVehicle] WITH CHECK ADD CONSTRAINT [FK_CustomerVehicle_Variant] FOREIGN KEY ([variant_id]) REFERENCES dbo.[Variant] ([variant_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJob_CustomerVehicle')
ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [FK_ServiceJob_CustomerVehicle] FOREIGN KEY ([customer_vehicle_id]) REFERENCES dbo.[CustomerVehicle] ([customer_vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJob_Workshop')
ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [FK_ServiceJob_Workshop] FOREIGN KEY ([workshop_id]) REFERENCES dbo.[Workshop] ([workshop_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJob_ServiceBay')
ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [FK_ServiceJob_ServiceBay] FOREIGN KEY ([workshop_id], [bay_no]) REFERENCES dbo.[ServiceBay] ([workshop_id], [bay_no]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJob_Inquiry')
ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [FK_ServiceJob_Inquiry] FOREIGN KEY ([inquiry_id]) REFERENCES dbo.[Inquiry] ([inquiry_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJob_Employee')
ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [FK_ServiceJob_Employee] FOREIGN KEY ([advisor_employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Invoice_Booking')
ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [FK_Invoice_Booking] FOREIGN KEY ([booking_id]) REFERENCES dbo.[Booking] ([booking_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Invoice_ServiceJob')
ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [FK_Invoice_ServiceJob] FOREIGN KEY ([service_job_id]) REFERENCES dbo.[ServiceJob] ([service_job_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Invoice_Branch')
ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [FK_Invoice_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Invoice_AppUser')
ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [FK_Invoice_AppUser] FOREIGN KEY ([issued_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_InvoiceLine_Invoice')
ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [FK_InvoiceLine_Invoice] FOREIGN KEY ([invoice_id]) REFERENCES dbo.[Invoice] ([invoice_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_InvoiceLine_Vehicle')
ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [FK_InvoiceLine_Vehicle] FOREIGN KEY ([vehicle_id]) REFERENCES dbo.[Vehicle] ([vehicle_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_InvoiceLine_InventoryItem')
ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [FK_InvoiceLine_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Payment_Invoice')
ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [FK_Payment_Invoice] FOREIGN KEY ([invoice_id]) REFERENCES dbo.[Invoice] ([invoice_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Payment_AppUser')
ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [FK_Payment_AppUser] FOREIGN KEY ([received_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_Payment_ApprovalRequest')
ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [FK_Payment_ApprovalRequest] FOREIGN KEY ([approval_request_id]) REFERENCES dbo.[ApprovalRequest] ([approval_request_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_Branch')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_Payment')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_Payment] FOREIGN KEY ([payment_id]) REFERENCES dbo.[Payment] ([payment_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_ProcurementOrder')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_ProcurementOrder] FOREIGN KEY ([procurement_order_id]) REFERENCES dbo.[ProcurementOrder] ([procurement_order_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_ServiceJob')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_ServiceJob] FOREIGN KEY ([service_job_id]) REFERENCES dbo.[ServiceJob] ([service_job_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_VehicleTransfer')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_VehicleTransfer] FOREIGN KEY ([transfer_id]) REFERENCES dbo.[VehicleTransfer] ([transfer_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_Employee')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_Employee] FOREIGN KEY ([employee_id]) REFERENCES dbo.[Employee] ([employee_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_FinancialTransaction')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_FinancialTransaction] FOREIGN KEY ([reverses_txn_id]) REFERENCES dbo.[FinancialTransaction] ([txn_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_FinancialTransaction_AppUser')
ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [FK_FinancialTransaction_AppUser] FOREIGN KEY ([posted_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_BranchBudget_Branch')
ALTER TABLE dbo.[BranchBudget] WITH CHECK ADD CONSTRAINT [FK_BranchBudget_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_BranchBudget_AppUser')
ALTER TABLE dbo.[BranchBudget] WITH CHECK ADD CONSTRAINT [FK_BranchBudget_AppUser] FOREIGN KEY ([set_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalRequest_ApprovalPolicy')
ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [FK_ApprovalRequest_ApprovalPolicy] FOREIGN KEY ([policy_id]) REFERENCES dbo.[ApprovalPolicy] ([policy_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalRequest_AppUser')
ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [FK_ApprovalRequest_AppUser] FOREIGN KEY ([requested_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalRequest_Branch')
ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [FK_ApprovalRequest_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalRequest_Booking')
ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [FK_ApprovalRequest_Booking] FOREIGN KEY ([booking_id]) REFERENCES dbo.[Booking] ([booking_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalRequest_VehicleTransfer')
ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [FK_ApprovalRequest_VehicleTransfer] FOREIGN KEY ([transfer_id]) REFERENCES dbo.[VehicleTransfer] ([transfer_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalRequest_ProcurementOrder')
ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [FK_ApprovalRequest_ProcurementOrder] FOREIGN KEY ([procurement_order_id]) REFERENCES dbo.[ProcurementOrder] ([procurement_order_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalAction_ApprovalRequest')
ALTER TABLE dbo.[ApprovalAction] WITH CHECK ADD CONSTRAINT [FK_ApprovalAction_ApprovalRequest] FOREIGN KEY ([approval_request_id]) REFERENCES dbo.[ApprovalRequest] ([approval_request_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalAction_AppUser')
ALTER TABLE dbo.[ApprovalAction] WITH CHECK ADD CONSTRAINT [FK_ApprovalAction_AppUser] FOREIGN KEY ([acted_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ApprovalPolicy_Role')
ALTER TABLE dbo.[ApprovalPolicy] WITH CHECK ADD CONSTRAINT [FK_ApprovalPolicy_Role] FOREIGN KEY ([approver_role_id]) REFERENCES dbo.[Role] ([role_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_AuditLog_AppUser')
ALTER TABLE dbo.[AuditLog] WITH CHECK ADD CONSTRAINT [FK_AuditLog_AppUser] FOREIGN KEY ([app_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_TransactionLog_AppUser')
ALTER TABLE dbo.[TransactionLog] WITH CHECK ADD CONSTRAINT [FK_TransactionLog_AppUser] FOREIGN KEY ([app_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_CustomerPhone_Customer')
ALTER TABLE dbo.[CustomerPhone] WITH CHECK ADD CONSTRAINT [FK_CustomerPhone_Customer] FOREIGN KEY ([customer_id]) REFERENCES dbo.[Customer] ([customer_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_RolePermission_Role')
ALTER TABLE dbo.[RolePermission] WITH CHECK ADD CONSTRAINT [FK_RolePermission_Role] FOREIGN KEY ([role_id]) REFERENCES dbo.[Role] ([role_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_RolePermission_Permission')
ALTER TABLE dbo.[RolePermission] WITH CHECK ADD CONSTRAINT [FK_RolePermission_Permission] FOREIGN KEY ([permission_id]) REFERENCES dbo.[Permission] ([permission_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_BranchStock_Branch')
ALTER TABLE dbo.[BranchStock] WITH CHECK ADD CONSTRAINT [FK_BranchStock_Branch] FOREIGN KEY ([branch_id]) REFERENCES dbo.[Branch] ([branch_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_BranchStock_InventoryItem')
ALTER TABLE dbo.[BranchStock] WITH CHECK ADD CONSTRAINT [FK_BranchStock_InventoryItem] FOREIGN KEY ([item_id]) REFERENCES dbo.[InventoryItem] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJobPart_ServiceJob')
ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [FK_ServiceJobPart_ServiceJob] FOREIGN KEY ([service_job_id]) REFERENCES dbo.[ServiceJob] ([service_job_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJobPart_Part')
ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [FK_ServiceJobPart_Part] FOREIGN KEY ([item_id]) REFERENCES dbo.[Part] ([item_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'FK_ServiceJobPart_AppUser')
ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [FK_ServiceJobPart_AppUser] FOREIGN KEY ([issued_by_user_id]) REFERENCES dbo.[AppUser] ([app_user_id]) ON DELETE NO ACTION ON UPDATE NO ACTION;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Branch_branch_code') ALTER TABLE dbo.[Branch] ADD CONSTRAINT [UQ_Branch_branch_code] UNIQUE ([branch_code]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Branch') AND name=N'UX_Branch_manager_employee_id') CREATE UNIQUE INDEX [UX_Branch_manager_employee_id] ON dbo.[Branch] ([manager_employee_id]) WHERE [manager_employee_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Employee_employee_no') ALTER TABLE dbo.[Employee] ADD CONSTRAINT [UQ_Employee_employee_no] UNIQUE ([employee_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Employee_cnic_hash') ALTER TABLE dbo.[Employee] ADD CONSTRAINT [UQ_Employee_cnic_hash] UNIQUE ([cnic_hash]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Employee_email') ALTER TABLE dbo.[Employee] ADD CONSTRAINT [UQ_Employee_email] UNIQUE ([email]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_AppUser_username') ALTER TABLE dbo.[AppUser] ADD CONSTRAINT [UQ_AppUser_username] UNIQUE ([username]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Role_role_name') ALTER TABLE dbo.[Role] ADD CONSTRAINT [UQ_Role_role_name] UNIQUE ([role_name]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Role_db_role_name') ALTER TABLE dbo.[Role] ADD CONSTRAINT [UQ_Role_db_role_name] UNIQUE ([db_role_name]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Permission_code') ALTER TABLE dbo.[Permission] ADD CONSTRAINT [UQ_Permission_code] UNIQUE ([code]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Customer') AND name=N'UX_Customer_cnic_hash') CREATE UNIQUE INDEX [UX_Customer_cnic_hash] ON dbo.[Customer] ([cnic_hash]) WHERE [cnic_hash] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.TradeInValuation') AND name=N'UX_TradeInValuation_resulting_vehicle_id') CREATE UNIQUE INDEX [UX_TradeInValuation_resulting_vehicle_id] ON dbo.[TradeInValuation] ([resulting_vehicle_id]) WHERE [resulting_vehicle_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Booking_booking_no') ALTER TABLE dbo.[Booking] ADD CONSTRAINT [UQ_Booking_booking_no] UNIQUE ([booking_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Booking') AND name=N'UX_Booking_trade_in_valuation_id') CREATE UNIQUE INDEX [UX_Booking_trade_in_valuation_id] ON dbo.[Booking] ([trade_in_valuation_id]) WHERE [trade_in_valuation_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Delivery_booking_id') ALTER TABLE dbo.[Delivery] ADD CONSTRAINT [UQ_Delivery_booking_id] UNIQUE ([booking_id]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Make_name') ALTER TABLE dbo.[Make] ADD CONSTRAINT [UQ_Make_name] UNIQUE ([name]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Vehicle_chassis_no') ALTER TABLE dbo.[Vehicle] ADD CONSTRAINT [UQ_Vehicle_chassis_no] UNIQUE ([chassis_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Vehicle_engine_no') ALTER TABLE dbo.[Vehicle] ADD CONSTRAINT [UQ_Vehicle_engine_no] UNIQUE ([engine_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_UsedVehicleDetail_registration_no') ALTER TABLE dbo.[UsedVehicleDetail] ADD CONSTRAINT [UQ_UsedVehicleDetail_registration_no] UNIQUE ([registration_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_InventoryItem_sku') ALTER TABLE dbo.[InventoryItem] ADD CONSTRAINT [UQ_InventoryItem_sku] UNIQUE ([sku]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Part_part_no') ALTER TABLE dbo.[Part] ADD CONSTRAINT [UQ_Part_part_no] UNIQUE ([part_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Supplier_name') ALTER TABLE dbo.[Supplier] ADD CONSTRAINT [UQ_Supplier_name] UNIQUE ([name]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Supplier') AND name=N'UX_Supplier_ntn') CREATE UNIQUE INDEX [UX_Supplier_ntn] ON dbo.[Supplier] ([ntn]) WHERE [ntn] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_ProcurementOrder_po_no') ALTER TABLE dbo.[ProcurementOrder] ADD CONSTRAINT [UQ_ProcurementOrder_po_no] UNIQUE ([po_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Workshop_branch_id') ALTER TABLE dbo.[Workshop] ADD CONSTRAINT [UQ_Workshop_branch_id] UNIQUE ([branch_id]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Workshop') AND name=N'UX_Workshop_manager_employee_id') CREATE UNIQUE INDEX [UX_Workshop_manager_employee_id] ON dbo.[Workshop] ([manager_employee_id]) WHERE [manager_employee_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.CustomerVehicle') AND name=N'UX_CustomerVehicle_vehicle_id') CREATE UNIQUE INDEX [UX_CustomerVehicle_vehicle_id] ON dbo.[CustomerVehicle] ([vehicle_id]) WHERE [vehicle_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.CustomerVehicle') AND name=N'UX_CustomerVehicle_registration_no') CREATE UNIQUE INDEX [UX_CustomerVehicle_registration_no] ON dbo.[CustomerVehicle] ([registration_no]) WHERE [registration_no] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_ServiceJob_job_no') ALTER TABLE dbo.[ServiceJob] ADD CONSTRAINT [UQ_ServiceJob_job_no] UNIQUE ([job_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ServiceJob') AND name=N'UX_ServiceJob_inquiry_id') CREATE UNIQUE INDEX [UX_ServiceJob_inquiry_id] ON dbo.[ServiceJob] ([inquiry_id]) WHERE [inquiry_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Invoice_invoice_no') ALTER TABLE dbo.[Invoice] ADD CONSTRAINT [UQ_Invoice_invoice_no] UNIQUE ([invoice_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Invoice') AND name=N'UX_Invoice_booking_id') CREATE UNIQUE INDEX [UX_Invoice_booking_id] ON dbo.[Invoice] ([booking_id]) WHERE [booking_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Invoice') AND name=N'UX_Invoice_service_job_id') CREATE UNIQUE INDEX [UX_Invoice_service_job_id] ON dbo.[Invoice] ([service_job_id]) WHERE [service_job_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Payment_receipt_no') ALTER TABLE dbo.[Payment] ADD CONSTRAINT [UQ_Payment_receipt_no] UNIQUE ([receipt_no]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Payment') AND name=N'UX_Payment_approval_request_id') CREATE UNIQUE INDEX [UX_Payment_approval_request_id] ON dbo.[Payment] ([approval_request_id]) WHERE [approval_request_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FinancialTransaction') AND name=N'UX_FinancialTransaction_payment_id') CREATE UNIQUE INDEX [UX_FinancialTransaction_payment_id] ON dbo.[FinancialTransaction] ([payment_id]) WHERE [payment_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FinancialTransaction') AND name=N'UX_FinancialTransaction_transfer_id') CREATE UNIQUE INDEX [UX_FinancialTransaction_transfer_id] ON dbo.[FinancialTransaction] ([transfer_id]) WHERE [transfer_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FinancialTransaction') AND name=N'UX_FinancialTransaction_reverses_txn_id') CREATE UNIQUE INDEX [UX_FinancialTransaction_reverses_txn_id] ON dbo.[FinancialTransaction] ([reverses_txn_id]) WHERE [reverses_txn_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ApprovalRequest') AND name=N'UX_ApprovalRequest_transfer_id') CREATE UNIQUE INDEX [UX_ApprovalRequest_transfer_id] ON dbo.[ApprovalRequest] ([transfer_id]) WHERE [transfer_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ApprovalRequest') AND name=N'UX_ApprovalRequest_procurement_order_id') CREATE UNIQUE INDEX [UX_ApprovalRequest_procurement_order_id] ON dbo.[ApprovalRequest] ([procurement_order_id]) WHERE [procurement_order_id] IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_ApprovalPolicy_request_type') ALTER TABLE dbo.[ApprovalPolicy] ADD CONSTRAINT [UQ_ApprovalPolicy_request_type] UNIQUE ([request_type]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_VehicleModel_make_id_model_name') ALTER TABLE dbo.[VehicleModel] ADD CONSTRAINT [UQ_VehicleModel_make_id_model_name] UNIQUE ([make_id], [model_name]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_Variant_model_id_variant_name') ALTER TABLE dbo.[Variant] ADD CONSTRAINT [UQ_Variant_model_id_variant_name] UNIQUE ([model_id], [variant_name]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_BranchBudget_branch_id_budget_month_budget_category') ALTER TABLE dbo.[BranchBudget] ADD CONSTRAINT [UQ_BranchBudget_branch_id_budget_month_budget_category] UNIQUE ([branch_id], [budget_month], [budget_category]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'UQ_ConsultantAssignment_inquiry_id_consultant_id_assigned_at') ALTER TABLE dbo.[ConsultantAssignment] ADD CONSTRAINT [UQ_ConsultantAssignment_inquiry_id_consultant_id_assigned_at] UNIQUE ([inquiry_id], [consultant_id], [assigned_at]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Booking') AND name=N'UX_Booking_ActiveVehicle') CREATE UNIQUE INDEX [UX_Booking_ActiveVehicle] ON dbo.[Booking] ([vehicle_id]) WHERE status IN ('Pending','Confirmed');
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.CustomerPhone') AND name=N'UX_CustomerPhone_Primary') CREATE UNIQUE INDEX [UX_CustomerPhone_Primary] ON dbo.[CustomerPhone] ([customer_id]) WHERE is_primary = 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ConsultantAssignment') AND name=N'UX_ConsultantAssignment_OpenInquiry') CREATE UNIQUE INDEX [UX_ConsultantAssignment_OpenInquiry] ON dbo.[ConsultantAssignment] ([inquiry_id]) WHERE ended_at IS NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ServiceJob') AND name=N'UX_ServiceJob_ActiveBay') CREATE UNIQUE INDEX [UX_ServiceJob_ActiveBay] ON dbo.[ServiceJob] ([workshop_id], [bay_no]) WHERE bay_no IS NOT NULL AND status IN ('InProgress','WaitingParts');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Branch_branch_code') ALTER TABLE dbo.[Branch] WITH CHECK ADD CONSTRAINT [CK_Branch_branch_code] CHECK ([branch_code] LIKE '[A-Z][A-Z][A-Z]-[0-9][0-9]');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Branch_name') ALTER TABLE dbo.[Branch] WITH CHECK ADD CONSTRAINT [CK_Branch_name] CHECK (LEN(name) >= 3);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Branch_branch_type') ALTER TABLE dbo.[Branch] WITH CHECK ADD CONSTRAINT [CK_Branch_branch_type] CHECK ([branch_type] IN ('Showroom','Warehouse'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Employee_employee_no') ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_employee_no] CHECK ([employee_no] LIKE 'EMP-[0-9][0-9][0-9][0-9][0-9]');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Employee_cnic_hash') ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_cnic_hash] CHECK (LEN([cnic_hash]) = 64);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Employee_email') ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_email] CHECK ([email] LIKE '%_@_%._%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Employee_job_title') ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_job_title] CHECK ([job_title] IN ('SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer','BranchManager','Administrator','Technician','ServiceAdvisor'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Employee_monthly_salary') ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_monthly_salary] CHECK ([monthly_salary] IS NULL OR ([monthly_salary] >= 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SalesConsultant_specialization') ALTER TABLE dbo.[SalesConsultant] WITH CHECK ADD CONSTRAINT [CK_SalesConsultant_specialization] CHECK ([specialization] IN ('NewCars','UsedCars','Commercial','Financing'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SalesConsultant_availability_status') ALTER TABLE dbo.[SalesConsultant] WITH CHECK ADD CONSTRAINT [CK_SalesConsultant_availability_status] CHECK ([availability_status] IN ('Available','Assigned','Busy','Completed'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SalesConsultant_discount_limit_pct') ALTER TABLE dbo.[SalesConsultant] WITH CHECK ADD CONSTRAINT [CK_SalesConsultant_discount_limit_pct] CHECK ([discount_limit_pct] BETWEEN 0 AND 15);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SalesConsultant_commission_rate_pct') ALTER TABLE dbo.[SalesConsultant] WITH CHECK ADD CONSTRAINT [CK_SalesConsultant_commission_rate_pct] CHECK ([commission_rate_pct] BETWEEN 0 AND 5);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SalesConsultant_max_open_leads') ALTER TABLE dbo.[SalesConsultant] WITH CHECK ADD CONSTRAINT [CK_SalesConsultant_max_open_leads] CHECK ([max_open_leads] BETWEEN 1 AND 50);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_AppUser_username') ALTER TABLE dbo.[AppUser] WITH CHECK ADD CONSTRAINT [CK_AppUser_username] CHECK (LEN([username]) >= 4 AND username NOT LIKE '%[^a-z0-9._]%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_AppUser_password_hash') ALTER TABLE dbo.[AppUser] WITH CHECK ADD CONSTRAINT [CK_AppUser_password_hash] CHECK ([password_hash] LIKE '$2[aby]$%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_AppUser_failed_login_count') ALTER TABLE dbo.[AppUser] WITH CHECK ADD CONSTRAINT [CK_AppUser_failed_login_count] CHECK ([failed_login_count] BETWEEN 0 AND 20);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Role_role_name') ALTER TABLE dbo.[Role] WITH CHECK ADD CONSTRAINT [CK_Role_role_name] CHECK ([role_name] IN ('Administrator','SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Role_db_role_name') ALTER TABLE dbo.[Role] WITH CHECK ADD CONSTRAINT [CK_Role_db_role_name] CHECK ([db_role_name] LIKE 'db_role_%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Permission_code') ALTER TABLE dbo.[Permission] WITH CHECK ADD CONSTRAINT [CK_Permission_code] CHECK ([code] LIKE '%_._%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Permission_crud_type') ALTER TABLE dbo.[Permission] WITH CHECK ADD CONSTRAINT [CK_Permission_crud_type] CHECK ([crud_type] IN ('C','R','U','D'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantStatusHistory_from_status') ALTER TABLE dbo.[ConsultantStatusHistory] WITH CHECK ADD CONSTRAINT [CK_ConsultantStatusHistory_from_status] CHECK ([from_status] IS NULL OR ([from_status] IN ('Available','Assigned','Busy','Completed')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantStatusHistory_to_status') ALTER TABLE dbo.[ConsultantStatusHistory] WITH CHECK ADD CONSTRAINT [CK_ConsultantStatusHistory_to_status] CHECK ([to_status] IN ('Available','Assigned','Busy','Completed'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantStatusHistory_reason') ALTER TABLE dbo.[ConsultantStatusHistory] WITH CHECK ADD CONSTRAINT [CK_ConsultantStatusHistory_reason] CHECK ([reason] IN ('LeadAssigned','CapacityReached','TestDriveStarted','TestDriveEnded','LeadClosed','ManualReset'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Customer_cnic_hash') ALTER TABLE dbo.[Customer] WITH CHECK ADD CONSTRAINT [CK_Customer_cnic_hash] CHECK ([cnic_hash] IS NULL OR (LEN([cnic_hash]) = 64));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Customer_email') ALTER TABLE dbo.[Customer] WITH CHECK ADD CONSTRAINT [CK_Customer_email] CHECK ([email] IS NULL OR ([email] LIKE '%_@_%._%'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Customer_date_of_birth') ALTER TABLE dbo.[Customer] WITH CHECK ADD CONSTRAINT [CK_Customer_date_of_birth] CHECK ([date_of_birth] IS NULL OR ([date_of_birth] >= '1920-01-01'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Customer_customer_type') ALTER TABLE dbo.[Customer] WITH CHECK ADD CONSTRAINT [CK_Customer_customer_type] CHECK ([customer_type] IN ('Individual','Corporate'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_inquiry_type') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_inquiry_type] CHECK ([inquiry_type] IN ('TestDrive','Purchase','TradeIn','Service'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_channel') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_channel] CHECK ([channel] IN ('Website','MobileApp','CallCentre','WalkIn'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_payment_preference') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_payment_preference] CHECK ([payment_preference] IN ('Cash','BankLease','Installment','Undecided'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_budget_pkr') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_budget_pkr] CHECK ([budget_pkr] IS NULL OR ([budget_pkr] > 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_status') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_status] CHECK ([status] IN ('New','Contacted','TestDrive','Negotiation','Booked','Delivered','Lost'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_lead_score') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_lead_score] CHECK ([lead_score] BETWEEN 0 AND 100);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_priority') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_priority] CHECK ([priority] IN ('Hot','Warm','Cold'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_first_contact_at') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_first_contact_at] CHECK ([first_contact_at] IS NULL OR ([first_contact_at] >= inquiry_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_closed_at') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_closed_at] CHECK ([closed_at] IS NULL OR ([closed_at] >= inquiry_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_lost_reason') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_lost_reason] CHECK ([lost_reason] IS NULL OR ([lost_reason] IN ('PriceTooHigh','BoughtElsewhere','FinancingRejected','NoResponse','ChangedMind','StockUnavailable','BookingCancelled','Other')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InquiryStatusHistory_from_status') ALTER TABLE dbo.[InquiryStatusHistory] WITH CHECK ADD CONSTRAINT [CK_InquiryStatusHistory_from_status] CHECK ([from_status] IS NULL OR ([from_status] IN ('New','Contacted','TestDrive','Negotiation','Booked','Delivered','Lost')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InquiryStatusHistory_to_status') ALTER TABLE dbo.[InquiryStatusHistory] WITH CHECK ADD CONSTRAINT [CK_InquiryStatusHistory_to_status] CHECK ([to_status] IN ('New','Contacted','TestDrive','Negotiation','Booked','Delivered','Lost'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantAssignment_assignment_method') ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [CK_ConsultantAssignment_assignment_method] CHECK ([assignment_method] IN ('Auto','Manual'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantAssignment_ended_at') ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [CK_ConsultantAssignment_ended_at] CHECK ([ended_at] IS NULL OR ([ended_at] >= assigned_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantAssignment_outcome') ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [CK_ConsultantAssignment_outcome] CHECK ([outcome] IS NULL OR ([outcome] IN ('Delivered','Lost','Reassigned','Service')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TestDrive_ended_at') ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [CK_TestDrive_ended_at] CHECK ([ended_at] IS NULL OR ([started_at] IS NOT NULL AND ([ended_at] >= started_at)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TestDrive_status') ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [CK_TestDrive_status] CHECK ([status] IN ('Scheduled','InProgress','Completed','NoShow','Cancelled'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TestDrive_odometer_start_km') ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [CK_TestDrive_odometer_start_km] CHECK ([odometer_start_km] IS NULL OR ([odometer_start_km] >= 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TestDrive_odometer_end_km') ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [CK_TestDrive_odometer_end_km] CHECK ([odometer_end_km] IS NULL OR ([odometer_start_km] IS NOT NULL AND ([odometer_end_km] >= odometer_start_km)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TestDrive_rating') ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [CK_TestDrive_rating] CHECK ([rating] IS NULL OR ([rating] BETWEEN 1 AND 5));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_registration_no') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_registration_no] CHECK ([registration_no] LIKE '[A-Z]%-[0-9]%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_chassis_no') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_chassis_no] CHECK (LEN([chassis_no]) BETWEEN 11 AND 17);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_model_year') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_model_year] CHECK ([model_year] BETWEEN 1990 AND 2027);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_mileage_km') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_mileage_km] CHECK ([mileage_km] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_condition_grade') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_condition_grade] CHECK ([condition_grade] IN ('A','B','C','D'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_offered_price') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_offered_price] CHECK ([offered_price] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_internal_market_value') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_internal_market_value] CHECK ([internal_market_value] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_status') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_status] CHECK ([status] IN ('Offered','Accepted','Rejected','Expired'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_booking_no') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_booking_no] CHECK ([booking_no] LIKE 'BK-[0-9][0-9][0-9][0-9]-%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_list_price_at_booking') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_list_price_at_booking] CHECK ([list_price_at_booking] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_agreed_price') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_agreed_price] CHECK ([agreed_price] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_trade_in_credit') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_trade_in_credit] CHECK ([trade_in_credit] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_payment_mode') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_payment_mode] CHECK ([payment_mode] IN ('Cash','BankLease','Installment'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_lease_bank') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_lease_bank] CHECK ([lease_bank] IS NULL OR ([lease_bank] IN ('Meezan','HBL','MCB','BankAlfalah','UBL')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_status') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_status] CHECK ([status] IN ('Pending','Confirmed','Delivered','Cancelled'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_confirmed_at') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_confirmed_at] CHECK ([confirmed_at] IS NULL OR ([confirmed_at] >= booked_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_cancel_reason') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_cancel_reason] CHECK ([cancel_reason] IS NULL OR ([cancel_reason] IN ('CustomerRequest','Expired','FinancingRejected','DiscountRejected','Other')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Delivery_odometer_km') ALTER TABLE dbo.[Delivery] WITH CHECK ADD CONSTRAINT [CK_Delivery_odometer_km] CHECK ([odometer_km] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleModel_body_type') ALTER TABLE dbo.[VehicleModel] WITH CHECK ADD CONSTRAINT [CK_VehicleModel_body_type] CHECK ([body_type] IN ('Hatchback','Sedan','SUV','Crossover','Pickup','Van','MPV'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleModel_segment') ALTER TABLE dbo.[VehicleModel] WITH CHECK ADD CONSTRAINT [CK_VehicleModel_segment] CHECK ([segment] IN ('Passenger','Commercial'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Variant_engine_cc') ALTER TABLE dbo.[Variant] WITH CHECK ADD CONSTRAINT [CK_Variant_engine_cc] CHECK ([engine_cc] BETWEEN 600 AND 5000);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Variant_fuel_type') ALTER TABLE dbo.[Variant] WITH CHECK ADD CONSTRAINT [CK_Variant_fuel_type] CHECK ([fuel_type] IN ('Petrol','Diesel','Hybrid','PHEV','Electric'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Variant_transmission') ALTER TABLE dbo.[Variant] WITH CHECK ADD CONSTRAINT [CK_Variant_transmission] CHECK ([transmission] IN ('Manual','Automatic','CVT','DCT'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Variant_list_price') ALTER TABLE dbo.[Variant] WITH CHECK ADD CONSTRAINT [CK_Variant_list_price] CHECK ([list_price] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Variant_min_branch_stock') ALTER TABLE dbo.[Variant] WITH CHECK ADD CONSTRAINT [CK_Variant_min_branch_stock] CHECK ([min_branch_stock] BETWEEN 0 AND 50);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_chassis_no') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_chassis_no] CHECK (LEN([chassis_no]) BETWEEN 11 AND 17 AND chassis_no NOT LIKE '%[^A-Z0-9]%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_model_year') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_model_year] CHECK ([model_year] BETWEEN 1990 AND 2027);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_condition') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_condition] CHECK ([condition] IN ('New','Used','TradeIn'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_status') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_status] CHECK ([status] IN ('Available','Reserved','InTransit','Sold','Delivered'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_purchase_cost') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_purchase_cost] CHECK ([purchase_cost] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_asking_price') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_asking_price] CHECK ([asking_price] IS NULL OR ([asking_price] > 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_UsedVehicleDetail_registration_no') ALTER TABLE dbo.[UsedVehicleDetail] WITH CHECK ADD CONSTRAINT [CK_UsedVehicleDetail_registration_no] CHECK ([registration_no] LIKE '[A-Z]%-[0-9]%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_UsedVehicleDetail_mileage_km') ALTER TABLE dbo.[UsedVehicleDetail] WITH CHECK ADD CONSTRAINT [CK_UsedVehicleDetail_mileage_km] CHECK ([mileage_km] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_UsedVehicleDetail_previous_owner_count') ALTER TABLE dbo.[UsedVehicleDetail] WITH CHECK ADD CONSTRAINT [CK_UsedVehicleDetail_previous_owner_count] CHECK ([previous_owner_count] BETWEEN 1 AND 20);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_UsedVehicleDetail_inspection_grade') ALTER TABLE dbo.[UsedVehicleDetail] WITH CHECK ADD CONSTRAINT [CK_UsedVehicleDetail_inspection_grade] CHECK ([inspection_grade] IN ('A','B','C','D'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleStatusHistory_from_status') ALTER TABLE dbo.[VehicleStatusHistory] WITH CHECK ADD CONSTRAINT [CK_VehicleStatusHistory_from_status] CHECK ([from_status] IS NULL OR ([from_status] IN ('Available','Reserved','InTransit','Sold','Delivered')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleStatusHistory_to_status') ALTER TABLE dbo.[VehicleStatusHistory] WITH CHECK ADD CONSTRAINT [CK_VehicleStatusHistory_to_status] CHECK ([to_status] IN ('Available','Reserved','InTransit','Sold','Delivered'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleTransfer_to_branch_id') ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [CK_VehicleTransfer_to_branch_id] CHECK ([to_branch_id] <> from_branch_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleTransfer_status') ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [CK_VehicleTransfer_status] CHECK ([status] IN ('Requested','Approved','Rejected','Dispatched','Received','Cancelled'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleTransfer_dispatched_at') ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [CK_VehicleTransfer_dispatched_at] CHECK ([dispatched_at] IS NULL OR ([dispatched_at] >= requested_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleTransfer_received_at') ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [CK_VehicleTransfer_received_at] CHECK ([received_at] IS NULL OR ([dispatched_at] IS NOT NULL AND ([received_at] >= dispatched_at)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_VehicleTransfer_transport_cost') ALTER TABLE dbo.[VehicleTransfer] WITH CHECK ADD CONSTRAINT [CK_VehicleTransfer_transport_cost] CHECK ([transport_cost] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InventoryItem_item_type') ALTER TABLE dbo.[InventoryItem] WITH CHECK ADD CONSTRAINT [CK_InventoryItem_item_type] CHECK ([item_type] IN ('Part','Accessory'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InventoryItem_unit_of_measure') ALTER TABLE dbo.[InventoryItem] WITH CHECK ADD CONSTRAINT [CK_InventoryItem_unit_of_measure] CHECK ([unit_of_measure] IN ('Piece','Set','Pair','Litre'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InventoryItem_unit_cost') ALTER TABLE dbo.[InventoryItem] WITH CHECK ADD CONSTRAINT [CK_InventoryItem_unit_cost] CHECK ([unit_cost] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InventoryItem_unit_price') ALTER TABLE dbo.[InventoryItem] WITH CHECK ADD CONSTRAINT [CK_InventoryItem_unit_price] CHECK ([unit_price] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InventoryItem_default_reorder_level') ALTER TABLE dbo.[InventoryItem] WITH CHECK ADD CONSTRAINT [CK_InventoryItem_default_reorder_level] CHECK ([default_reorder_level] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Part_category') ALTER TABLE dbo.[Part] WITH CHECK ADD CONSTRAINT [CK_Part_category] CHECK ([category] IN ('Engine','Brakes','Suspension','Electrical','Filters','Body','Lubricants','Tyres'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Part_warranty_months') ALTER TABLE dbo.[Part] WITH CHECK ADD CONSTRAINT [CK_Part_warranty_months] CHECK ([warranty_months] BETWEEN 0 AND 60);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Accessory_accessory_type') ALTER TABLE dbo.[Accessory] WITH CHECK ADD CONSTRAINT [CK_Accessory_accessory_type] CHECK ([accessory_type] IN ('FloorMats','AlloyRims','DashCam','SeatCovers','ParkingSensors','Infotainment','BodyKit','Other'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Accessory_fitting_minutes') ALTER TABLE dbo.[Accessory] WITH CHECK ADD CONSTRAINT [CK_Accessory_fitting_minutes] CHECK ([fitting_minutes] BETWEEN 0 AND 600);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_StockMovement_movement_type') ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [CK_StockMovement_movement_type] CHECK ([movement_type] IN ('Purchase','Issue','Return','Sale','TransferOut','TransferIn','Adjustment','Reserve','Release'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_StockMovement_quantity') ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [CK_StockMovement_quantity] CHECK (quantity <> 0 AND (quantity > 0 OR movement_type = 'Adjustment'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_StockMovement_unit_cost') ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [CK_StockMovement_unit_cost] CHECK ([unit_cost] IS NULL OR ([unit_cost] >= 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SystemAlert_alert_type') ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [CK_SystemAlert_alert_type] CHECK ([alert_type] IN ('LowStock','LowVehicleStock','BudgetWarning','BudgetExceeded','JobOverdue','JobEscalated','LeadUnassigned'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SystemAlert_severity') ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [CK_SystemAlert_severity] CHECK ([severity] IN ('Info','Warning','Critical'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SystemAlert_acknowledged_at') ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [CK_SystemAlert_acknowledged_at] CHECK ([acknowledged_at] IS NULL OR ([acknowledged_at] >= raised_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Supplier_supplier_type') ALTER TABLE dbo.[Supplier] WITH CHECK ADD CONSTRAINT [CK_Supplier_supplier_type] CHECK ([supplier_type] IN ('Manufacturer','PartsDistributor','AccessoryVendor','Transporter'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrder_po_no') ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrder_po_no] CHECK ([po_no] LIKE 'PO-%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrder_order_type') ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrder_order_type] CHECK ([order_type] IN ('Vehicle','Parts'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrder_status') ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrder_status] CHECK ([status] IN ('Draft','PendingApproval','Approved','Rejected','Ordered','Received','Cancelled'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrder_ordered_at') ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrder_ordered_at] CHECK ([ordered_at] IS NULL OR ([ordered_at] >= created_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrder_received_at') ALTER TABLE dbo.[ProcurementOrder] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrder_received_at] CHECK ([received_at] IS NULL OR ([ordered_at] IS NOT NULL AND ([received_at] >= ordered_at)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrderLine_line_no') ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrderLine_line_no] CHECK ([line_no] >= 1);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrderLine_quantity') ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrderLine_quantity] CHECK ([quantity] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrderLine_unit_cost') ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrderLine_unit_cost] CHECK ([unit_cost] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrderLine_qty_received') ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrderLine_qty_received] CHECK ([qty_received] BETWEEN 0 AND quantity);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Workshop_closing_time') ALTER TABLE dbo.[Workshop] WITH CHECK ADD CONSTRAINT [CK_Workshop_closing_time] CHECK ([closing_time] > opening_time);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceBay_bay_no') ALTER TABLE dbo.[ServiceBay] WITH CHECK ADD CONSTRAINT [CK_ServiceBay_bay_no] CHECK ([bay_no] BETWEEN 1 AND 50);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceBay_bay_type') ALTER TABLE dbo.[ServiceBay] WITH CHECK ADD CONSTRAINT [CK_ServiceBay_bay_type] CHECK ([bay_type] IN ('General','Lift','Paint','Diagnostics','Wash'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceBay_bay_status') ALTER TABLE dbo.[ServiceBay] WITH CHECK ADD CONSTRAINT [CK_ServiceBay_bay_status] CHECK ([bay_status] IN ('Free','Occupied','OutOfService'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_CustomerVehicle_model_year') ALTER TABLE dbo.[CustomerVehicle] WITH CHECK ADD CONSTRAINT [CK_CustomerVehicle_model_year] CHECK ([model_year] IS NULL OR ([model_year] BETWEEN 1990 AND 2027));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_job_no') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_job_no] CHECK ([job_no] LIKE 'JC-%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_job_type') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_job_type] CHECK ([job_type] IN ('Periodic','Repair','Warranty','Accident'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_priority') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_priority] CHECK ([priority] IN ('Normal','Urgent'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_status') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_status] CHECK ([status] IN ('Queued','InProgress','WaitingParts','Completed','Closed','Cancelled'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_odometer_km') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_odometer_km] CHECK ([odometer_km] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_promised_at') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_promised_at] CHECK ([promised_at] > opened_at);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_started_at') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_started_at] CHECK ([started_at] IS NULL OR ([started_at] >= opened_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_completed_at') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_completed_at] CHECK ([completed_at] IS NULL OR ([started_at] IS NOT NULL AND ([completed_at] >= started_at)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_closed_at') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_closed_at] CHECK ([closed_at] IS NULL OR ([completed_at] IS NOT NULL AND ([closed_at] >= completed_at)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_escalation_level') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_escalation_level] CHECK ([escalation_level] BETWEEN 0 AND 3);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_labour_charge') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_labour_charge] CHECK ([labour_charge] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Invoice_invoice_no') ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [CK_Invoice_invoice_no] CHECK ([invoice_no] LIKE 'INV-%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Invoice_tax_amount') ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [CK_Invoice_tax_amount] CHECK ([tax_amount] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Invoice_total_amount') ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [CK_Invoice_total_amount] CHECK ([total_amount] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Invoice_status') ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [CK_Invoice_status] CHECK ([status] IN ('Unpaid','PartPaid','Paid','Void'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InvoiceLine_line_no') ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [CK_InvoiceLine_line_no] CHECK ([line_no] >= 1);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InvoiceLine_line_type') ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [CK_InvoiceLine_line_type] CHECK ([line_type] IN ('Vehicle','Accessory','Part','Labour','Discount','TradeInCredit'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InvoiceLine_quantity') ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [CK_InvoiceLine_quantity] CHECK ([quantity] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Payment_receipt_no') ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_receipt_no] CHECK ([receipt_no] LIKE 'RCP-%');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Payment_payment_type') ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_payment_type] CHECK ([payment_type] IN ('Advance','Full','Installment','LeaseDisbursement','ServiceBill','Refund'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Payment_method') ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_method] CHECK ([method] IN ('Cash','BankTransfer','Card','Cheque','PayOrder','BankLease'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Payment_installment_no') ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_installment_no] CHECK ([installment_no] IS NULL OR ([installment_no] >= 1));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Payment_lease_bank') ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_lease_bank] CHECK ([lease_bank] IS NULL OR ([lease_bank] IN ('Meezan','HBL','MCB','BankAlfalah','UBL')));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_FinancialTransaction_category') ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [CK_FinancialTransaction_category] CHECK ([category] IN ('Sale','Expense','Procurement','Refund'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_FinancialTransaction_direction') ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [CK_FinancialTransaction_direction] CHECK ([direction] IN ('In','Out'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_FinancialTransaction_amount') ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [CK_FinancialTransaction_amount] CHECK ([amount] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_FinancialTransaction_reverses_txn_id') ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [CK_FinancialTransaction_reverses_txn_id] CHECK ([reverses_txn_id] IS NULL OR ([reverses_txn_id] <> txn_id));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_BranchBudget_budget_month') ALTER TABLE dbo.[BranchBudget] WITH CHECK ADD CONSTRAINT [CK_BranchBudget_budget_month] CHECK (DAY(budget_month) = 1);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_BranchBudget_budget_category') ALTER TABLE dbo.[BranchBudget] WITH CHECK ADD CONSTRAINT [CK_BranchBudget_budget_category] CHECK ([budget_category] IN ('Procurement','Transport','Commission','WorkshopCost','Other'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_BranchBudget_amount') ALTER TABLE dbo.[BranchBudget] WITH CHECK ADD CONSTRAINT [CK_BranchBudget_amount] CHECK ([amount] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_request_type') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_request_type] CHECK ([request_type] IN ('Discount','Transfer','Refund','Procurement'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_status') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_status] CHECK ([status] IN ('Pending','Approved','Rejected','Executed','Cancelled'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_requested_amount') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_requested_amount] CHECK ([requested_amount] IS NULL OR ([requested_amount] > 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_requested_discount_pct') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_requested_discount_pct] CHECK ([requested_discount_pct] IS NULL OR ([requested_discount_pct] BETWEEN 0 AND 100));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_reason') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_reason] CHECK (LEN(reason) >= 10);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_decided_at') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_decided_at] CHECK ([decided_at] IS NULL OR ([decided_at] >= requested_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_executed_at') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_executed_at] CHECK ([executed_at] IS NULL OR ([decided_at] IS NOT NULL AND ([executed_at] >= decided_at)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalAction_action') ALTER TABLE dbo.[ApprovalAction] WITH CHECK ADD CONSTRAINT [CK_ApprovalAction_action] CHECK ([action] IN ('Submitted','Approved','Rejected','Executed','Cancelled','Commented'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalPolicy_request_type') ALTER TABLE dbo.[ApprovalPolicy] WITH CHECK ADD CONSTRAINT [CK_ApprovalPolicy_request_type] CHECK ([request_type] IN ('Discount','Transfer','Refund','Procurement'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalPolicy_threshold_amount') ALTER TABLE dbo.[ApprovalPolicy] WITH CHECK ADD CONSTRAINT [CK_ApprovalPolicy_threshold_amount] CHECK ([threshold_amount] IS NULL OR ([threshold_amount] >= 0));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_AuditLog_operation') ALTER TABLE dbo.[AuditLog] WITH CHECK ADD CONSTRAINT [CK_AuditLog_operation] CHECK ([operation] IN ('INSERT','UPDATE','DELETE','LOGIN','LOGOUT','LOGIN_FAILED','DECISION'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_AuditLog_old_values') ALTER TABLE dbo.[AuditLog] WITH CHECK ADD CONSTRAINT [CK_AuditLog_old_values] CHECK ([old_values] IS NULL OR (ISJSON(old_values) = 1));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_AuditLog_new_values') ALTER TABLE dbo.[AuditLog] WITH CHECK ADD CONSTRAINT [CK_AuditLog_new_values] CHECK ([new_values] IS NULL OR (ISJSON(new_values) = 1));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TransactionLog_outcome') ALTER TABLE dbo.[TransactionLog] WITH CHECK ADD CONSTRAINT [CK_TransactionLog_outcome] CHECK ([outcome] IN ('Committed','RolledBack'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TransactionLog_parameters') ALTER TABLE dbo.[TransactionLog] WITH CHECK ADD CONSTRAINT [CK_TransactionLog_parameters] CHECK ([parameters] IS NULL OR (ISJSON(parameters) = 1));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TransactionLog_ended_at') ALTER TABLE dbo.[TransactionLog] WITH CHECK ADD CONSTRAINT [CK_TransactionLog_ended_at] CHECK ([ended_at] >= started_at);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_EventOutbox_event_type') ALTER TABLE dbo.[EventOutbox] WITH CHECK ADD CONSTRAINT [CK_EventOutbox_event_type] CHECK ([event_type] IN ('StockChanged','VehicleStatusChanged','BayStatusChanged','InquiryCreated','InquiryStatusChanged','AlertRaised','ApprovalChanged'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_EventOutbox_payload') ALTER TABLE dbo.[EventOutbox] WITH CHECK ADD CONSTRAINT [CK_EventOutbox_payload] CHECK (ISJSON(payload) = 1);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_EventOutbox_published_at') ALTER TABLE dbo.[EventOutbox] WITH CHECK ADD CONSTRAINT [CK_EventOutbox_published_at] CHECK ([published_at] IS NULL OR ([published_at] >= created_at));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_StatusTransition_entity_name') ALTER TABLE dbo.[StatusTransition] WITH CHECK ADD CONSTRAINT [CK_StatusTransition_entity_name] CHECK ([entity_name] IN ('Inquiry','SalesConsultant','Vehicle','Booking','ServiceJob','ApprovalRequest','VehicleTransfer','ProcurementOrder','TestDrive'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_StatusTransition_to_status') ALTER TABLE dbo.[StatusTransition] WITH CHECK ADD CONSTRAINT [CK_StatusTransition_to_status] CHECK ([to_status] <> from_status);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_CustomerPhone_phone_type') ALTER TABLE dbo.[CustomerPhone] WITH CHECK ADD CONSTRAINT [CK_CustomerPhone_phone_type] CHECK ([phone_type] IN ('Mobile','Home','Office'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_BranchStock_qty_on_hand') ALTER TABLE dbo.[BranchStock] WITH CHECK ADD CONSTRAINT [CK_BranchStock_qty_on_hand] CHECK (qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_BranchStock_qty_reserved') ALTER TABLE dbo.[BranchStock] WITH CHECK ADD CONSTRAINT [CK_BranchStock_qty_reserved] CHECK (qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_BranchStock_reorder_level') ALTER TABLE dbo.[BranchStock] WITH CHECK ADD CONSTRAINT [CK_BranchStock_reorder_level] CHECK ([reorder_level] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJobPart_qty_issued') ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [CK_ServiceJobPart_qty_issued] CHECK ([qty_issued] > 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJobPart_qty_consumed') ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [CK_ServiceJobPart_qty_consumed] CHECK (qty_consumed >= 0 AND qty_consumed + qty_returned <= qty_issued);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJobPart_qty_returned') ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [CK_ServiceJobPart_qty_returned] CHECK ([qty_returned] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJobPart_unit_price') ALTER TABLE dbo.[ServiceJobPart] WITH CHECK ADD CONSTRAINT [CK_ServiceJobPart_unit_price] CHECK ([unit_price] >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Employee_conditional') ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_conditional] CHECK (hire_date >= '20000101');
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Inquiry_conditional') ALTER TABLE dbo.[Inquiry] WITH CHECK ADD CONSTRAINT [CK_Inquiry_conditional] CHECK (((variant_id IS NOT NULL OR inquiry_type = 'Service') AND (lease_preapproved = 0 OR payment_preference = 'BankLease')) AND (((status = 'Lost') AND [lost_reason] IS NOT NULL) OR (NOT (status = 'Lost') AND [lost_reason] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Booking_conditional') ALTER TABLE dbo.[Booking] WITH CHECK ADD CONSTRAINT [CK_Booking_conditional] CHECK (((((discount_amount >= 0 AND discount_amount < agreed_price AND trade_in_credit >= 0 AND (trade_in_valuation_id IS NOT NULL OR trade_in_credit = 0)) AND (NOT (payment_mode = 'BankLease') OR [lease_bank] IS NOT NULL)) AND ([fully_paid_at] IS NULL OR (status IN ('Confirmed','Delivered')))) AND (((status = 'Cancelled') AND [cancelled_at] IS NOT NULL) OR (NOT (status = 'Cancelled') AND [cancelled_at] IS NULL))) AND (((status = 'Cancelled') AND [cancel_reason] IS NOT NULL) OR (NOT (status = 'Cancelled') AND [cancel_reason] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Vehicle_conditional') ALTER TABLE dbo.[Vehicle] WITH CHECK ADD CONSTRAINT [CK_Vehicle_conditional] CHECK ((condition = 'New' OR asking_price IS NOT NULL) AND (NOT (condition <> 'New') OR [asking_price] IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ProcurementOrderLine_conditional') ALTER TABLE dbo.[ProcurementOrderLine] WITH CHECK ADD CONSTRAINT [CK_ProcurementOrderLine_conditional] CHECK ((item_id IS NOT NULL AND variant_id IS NULL) OR (item_id IS NULL AND variant_id IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_CustomerVehicle_conditional') ALTER TABLE dbo.[CustomerVehicle] WITH CHECK ADD CONSTRAINT [CK_CustomerVehicle_conditional] CHECK (((vehicle_id IS NOT NULL AND variant_id IS NULL) OR (vehicle_id IS NULL AND variant_id IS NOT NULL)) AND (vehicle_id IS NULL OR chassis_no IS NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Invoice_conditional') ALTER TABLE dbo.[Invoice] WITH CHECK ADD CONSTRAINT [CK_Invoice_conditional] CHECK ((booking_id IS NOT NULL AND service_job_id IS NULL) OR (booking_id IS NULL AND service_job_id IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_InvoiceLine_conditional') ALTER TABLE dbo.[InvoiceLine] WITH CHECK ADD CONSTRAINT [CK_InvoiceLine_conditional] CHECK ((((line_type IN ('Discount','TradeInCredit') AND unit_price < 0) OR (line_type NOT IN ('Discount','TradeInCredit') AND unit_price >= 0)) AND (((line_type = 'Vehicle') AND [vehicle_id] IS NOT NULL) OR (NOT (line_type = 'Vehicle') AND [vehicle_id] IS NULL))) AND (((line_type IN ('Accessory','Part')) AND [item_id] IS NOT NULL) OR (NOT (line_type IN ('Accessory','Part')) AND [item_id] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Payment_conditional') ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_conditional] CHECK ((((((amount > 0 AND ((method = 'BankLease' AND payment_type = 'LeaseDisbursement') OR (method <> 'BankLease' AND payment_type <> 'LeaseDisbursement')) AND ((lease_reference_enc IS NULL AND lease_reference_hash IS NULL) OR (lease_reference_enc IS NOT NULL AND lease_reference_hash IS NOT NULL))) AND (((payment_type = 'Installment') AND [installment_no] IS NOT NULL) OR (NOT (payment_type = 'Installment') AND [installment_no] IS NULL))) AND (NOT (payment_type = 'LeaseDisbursement') OR [lease_bank] IS NOT NULL)) AND (NOT (payment_type = 'LeaseDisbursement') OR [lease_reference_enc] IS NOT NULL)) AND (((lease_reference_enc is NOT NULL) AND [lease_reference_hash] IS NOT NULL) OR (NOT (lease_reference_enc is NOT NULL) AND [lease_reference_hash] IS NULL))) AND (((payment_type = 'Refund') AND [approval_request_id] IS NOT NULL) OR (NOT (payment_type = 'Refund') AND [approval_request_id] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_Customer_conditional') ALTER TABLE dbo.[Customer] WITH CHECK ADD CONSTRAINT [CK_Customer_conditional] CHECK ((cnic_enc IS NULL AND cnic_hash IS NULL) OR (cnic_enc IS NOT NULL AND cnic_hash IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_FinancialTransaction_conditional') ALTER TABLE dbo.[FinancialTransaction] WITH CHECK ADD CONSTRAINT [CK_FinancialTransaction_conditional] CHECK (((reverses_txn_id IS NOT NULL OR (category = 'Sale' AND direction = 'In') OR (category <> 'Sale' AND direction = 'Out')) AND ((category='Sale' AND sub_category IN ('VehicleSale','BookingAdvance','ServiceBilling','AccessorySale','PartsSale')) OR (category='Expense' AND sub_category IN ('Transport','Commission','WorkshopCost','Other')) OR (category='Procurement' AND sub_category IN ('ManufacturerProcurement','PartsProcurement','TradeInPurchase')) OR (category='Refund' AND sub_category='BookingRefund'))) AND (NOT (sub_category = 'Commission') OR [employee_id] IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalAction_conditional') ALTER TABLE dbo.[ApprovalAction] WITH CHECK ADD CONSTRAINT [CK_ApprovalAction_conditional] CHECK ((action NOT IN ('Rejected','Commented') OR (comment IS NOT NULL AND LEN(LTRIM(RTRIM(comment))) > 0)) AND (NOT (action IN ('Rejected','Commented')) OR [comment] IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ConsultantAssignment_conditional') ALTER TABLE dbo.[ConsultantAssignment] WITH CHECK ADD CONSTRAINT [CK_ConsultantAssignment_conditional] CHECK ((NOT (assignment_method = 'Manual') OR [assigned_by_user_id] IS NOT NULL) AND (((ended_at IS NOT NULL) AND [outcome] IS NOT NULL) OR (NOT (ended_at IS NOT NULL) AND [outcome] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TestDrive_conditional') ALTER TABLE dbo.[TestDrive] WITH CHECK ADD CONSTRAINT [CK_TestDrive_conditional] CHECK (status NOT IN ('InProgress','Completed') OR [driving_licence_enc] IS NOT NULL);
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TradeInValuation_conditional') ALTER TABLE dbo.[TradeInValuation] WITH CHECK ADD CONSTRAINT [CK_TradeInValuation_conditional] CHECK ([resulting_vehicle_id] IS NULL OR (status = 'Accepted'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_StockMovement_conditional') ALTER TABLE dbo.[StockMovement] WITH CHECK ADD CONSTRAINT [CK_StockMovement_conditional] CHECK ((((((NOT (movement_type IN ('Issue','Return')) OR [service_job_id] IS NOT NULL) AND (NOT (movement_type = 'Purchase') OR [procurement_order_id] IS NOT NULL)) AND (NOT (movement_type = 'Sale') OR [invoice_id] IS NOT NULL)) AND (NOT (movement_type IN ('TransferOut','TransferIn')) OR [counterpart_branch_id] IS NOT NULL)) AND (NOT (movement_type IN ('TransferOut','TransferIn')) OR [transfer_ref] IS NOT NULL)) AND (NOT (movement_type = 'Adjustment') OR [remarks] IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_SystemAlert_conditional') ALTER TABLE dbo.[SystemAlert] WITH CHECK ADD CONSTRAINT [CK_SystemAlert_conditional] CHECK (((((NOT (alert_type = 'LowStock') OR [item_id] IS NOT NULL) AND (NOT (alert_type = 'LowVehicleStock') OR [variant_id] IS NOT NULL)) AND (NOT (alert_type IN ('JobOverdue','JobEscalated')) OR [service_job_id] IS NOT NULL)) AND (NOT (alert_type = 'LeadUnassigned') OR [inquiry_id] IS NOT NULL)) AND (((acknowledged_at is NOT NULL) AND [acknowledged_by_user_id] IS NOT NULL) OR (NOT (acknowledged_at is NOT NULL) AND [acknowledged_by_user_id] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ServiceJob_conditional') ALTER TABLE dbo.[ServiceJob] WITH CHECK ADD CONSTRAINT [CK_ServiceJob_conditional] CHECK ((NOT (status IN ('InProgress','WaitingParts')) OR [bay_no] IS NOT NULL) AND (NOT (escalation_level > 0) OR [escalated_at] IS NOT NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_ApprovalRequest_conditional') ALTER TABLE dbo.[ApprovalRequest] WITH CHECK ADD CONSTRAINT [CK_ApprovalRequest_conditional] CHECK ((((((((request_type IN ('Discount','Refund')) AND [booking_id] IS NOT NULL) OR (NOT (request_type IN ('Discount','Refund')) AND [booking_id] IS NULL)) AND (((request_type = 'Transfer') AND [transfer_id] IS NOT NULL) OR (NOT (request_type = 'Transfer') AND [transfer_id] IS NULL))) AND (((request_type = 'Procurement') AND [procurement_order_id] IS NOT NULL) OR (NOT (request_type = 'Procurement') AND [procurement_order_id] IS NULL))) AND (NOT (request_type IN ('Discount','Refund','Procurement')) OR [requested_amount] IS NOT NULL)) AND (((request_type = 'Discount') AND [requested_discount_pct] IS NOT NULL) OR (NOT (request_type = 'Discount') AND [requested_discount_pct] IS NULL))) AND (((status = 'Executed') AND [executed_at] IS NOT NULL) OR (NOT (status = 'Executed') AND [executed_at] IS NULL)));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'CK_TransactionLog_conditional') ALTER TABLE dbo.[TransactionLog] WITH CHECK ADD CONSTRAINT [CK_TransactionLog_conditional] CHECK (((outcome = 'RolledBack') AND [error_number] IS NOT NULL) OR (NOT (outcome = 'RolledBack') AND [error_number] IS NULL));
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ApprovalRequest') AND name=N'UX_ApprovalRequest_ActiveBooking') CREATE UNIQUE INDEX [UX_ApprovalRequest_ActiveBooking] ON dbo.[ApprovalRequest] (request_type, booking_id) WHERE booking_id IS NOT NULL AND status IN ('Pending','Approved');
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.SystemAlert') AND name=N'UX_SystemAlert_LowStock') CREATE UNIQUE INDEX [UX_SystemAlert_LowStock] ON dbo.[SystemAlert] (branch_id, item_id) WHERE alert_type = 'LowStock' AND acknowledged_at IS NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.SystemAlert') AND name=N'UX_SystemAlert_LowVehicleStock') CREATE UNIQUE INDEX [UX_SystemAlert_LowVehicleStock] ON dbo.[SystemAlert] (branch_id, variant_id) WHERE alert_type = 'LowVehicleStock' AND acknowledged_at IS NULL;
GO
IF OBJECT_ID(N'dbo.CK_Employee_cnic_hash_hex',N'C') IS NULL ALTER TABLE dbo.[Employee] WITH CHECK ADD CONSTRAINT [CK_Employee_cnic_hash_hex] CHECK ([cnic_hash] IS NULL OR (LEN([cnic_hash])=64 AND [cnic_hash] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9A-Fa-f]%'));
GO
IF OBJECT_ID(N'dbo.CK_Customer_cnic_hash_hex',N'C') IS NULL ALTER TABLE dbo.[Customer] WITH CHECK ADD CONSTRAINT [CK_Customer_cnic_hash_hex] CHECK ([cnic_hash] IS NULL OR (LEN([cnic_hash])=64 AND [cnic_hash] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9A-Fa-f]%'));
GO
IF OBJECT_ID(N'dbo.CK_Payment_lease_reference_hash_hex',N'C') IS NULL ALTER TABLE dbo.[Payment] WITH CHECK ADD CONSTRAINT [CK_Payment_lease_reference_hash_hex] CHECK ([lease_reference_hash] IS NULL OR (LEN([lease_reference_hash])=64 AND [lease_reference_hash] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9A-Fa-f]%'));
GO
IF OBJECT_ID(N'dbo.CK_CustomerPhone_phone_hash_hex',N'C') IS NULL ALTER TABLE dbo.[CustomerPhone] WITH CHECK ADD CONSTRAINT [CK_CustomerPhone_phone_hash_hex] CHECK ([phone_hash] IS NULL OR (LEN([phone_hash])=64 AND [phone_hash] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9A-Fa-f]%'));
GO

USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
SET XACT_ABORT ON;
BEGIN TRAN;
IF NOT EXISTS (SELECT 1 FROM dbo.[Role] WHERE role_name=N'Administrator') INSERT dbo.[Role] ([role_name], [db_role_name], [description]) VALUES (N'Administrator', N'db_role_admin', N'Administrator');
IF NOT EXISTS (SELECT 1 FROM dbo.[Role] WHERE role_name=N'SalesConsultant') INSERT dbo.[Role] ([role_name], [db_role_name], [description]) VALUES (N'SalesConsultant', N'db_role_consultant', N'SalesConsultant');
IF NOT EXISTS (SELECT 1 FROM dbo.[Role] WHERE role_name=N'WorkshopManager') INSERT dbo.[Role] ([role_name], [db_role_name], [description]) VALUES (N'WorkshopManager', N'db_role_workshop', N'WorkshopManager');
IF NOT EXISTS (SELECT 1 FROM dbo.[Role] WHERE role_name=N'InventoryManager') INSERT dbo.[Role] ([role_name], [db_role_name], [description]) VALUES (N'InventoryManager', N'db_role_inventory', N'InventoryManager');
IF NOT EXISTS (SELECT 1 FROM dbo.[Role] WHERE role_name=N'FinanceOfficer') INSERT dbo.[Role] ([role_name], [db_role_name], [description]) VALUES (N'FinanceOfficer', N'db_role_finance', N'FinanceOfficer');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'alert.acknowledge') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'alert.acknowledge', N'alert', N'U', N'Allows alert.acknowledge');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'alert.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'alert.read', N'alert', N'R', N'Allows alert.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.cancel') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.cancel', N'approval', N'U', N'Allows approval.cancel');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.decide.discount') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.decide.discount', N'approval', N'U', N'Allows approval.decide.discount');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.decide.procurement') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.decide.procurement', N'approval', N'U', N'Allows approval.decide.procurement');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.decide.refund') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.decide.refund', N'approval', N'U', N'Allows approval.decide.refund');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.decide.transfer') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.decide.transfer', N'approval', N'U', N'Allows approval.decide.transfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.read', N'approval', N'R', N'Allows approval.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.request.discount') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.request.discount', N'approval', N'C', N'Allows approval.request.discount');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.request.procurement') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.request.procurement', N'approval', N'C', N'Allows approval.request.procurement');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.request.refund') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.request.refund', N'approval', N'C', N'Allows approval.request.refund');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'approval.request.transfer') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'approval.request.transfer', N'approval', N'C', N'Allows approval.request.transfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'audit.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'audit.read', N'audit', N'R', N'Allows audit.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'booking.cancel') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'booking.cancel', N'booking', N'U', N'Allows booking.cancel');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'booking.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'booking.create', N'booking', N'C', N'Allows booking.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'booking.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'booking.read', N'booking', N'R', N'Allows booking.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'booking.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'booking.update', N'booking', N'U', N'Allows booking.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'branch.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'branch.create', N'branch', N'C', N'Allows branch.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'branch.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'branch.delete', N'branch', N'D', N'Allows branch.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'branch.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'branch.read', N'branch', N'R', N'Allows branch.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'branch.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'branch.update', N'branch', N'U', N'Allows branch.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'budget.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'budget.create', N'budget', N'C', N'Allows budget.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'budget.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'budget.read', N'budget', N'R', N'Allows budget.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'budget.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'budget.update', N'budget', N'U', N'Allows budget.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'catalogue.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'catalogue.create', N'catalogue', N'C', N'Allows catalogue.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'catalogue.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'catalogue.delete', N'catalogue', N'D', N'Allows catalogue.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'catalogue.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'catalogue.read', N'catalogue', N'R', N'Allows catalogue.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'catalogue.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'catalogue.update', N'catalogue', N'U', N'Allows catalogue.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'consultant.limits.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'consultant.limits.update', N'consultant', N'U', N'Allows consultant.limits.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'customer.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'customer.create', N'customer', N'C', N'Allows customer.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'customer.pii.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'customer.pii.read', N'customer', N'R', N'Allows customer.pii.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'customer.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'customer.read', N'customer', N'R', N'Allows customer.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'customer.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'customer.update', N'customer', N'U', N'Allows customer.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'delivery.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'delivery.create', N'delivery', N'C', N'Allows delivery.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'employee.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'employee.create', N'employee', N'C', N'Allows employee.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'employee.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'employee.delete', N'employee', N'D', N'Allows employee.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'employee.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'employee.read', N'employee', N'R', N'Allows employee.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'employee.salary.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'employee.salary.read', N'employee', N'R', N'Allows employee.salary.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'employee.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'employee.update', N'employee', N'U', N'Allows employee.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'expense.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'expense.create', N'expense', N'C', N'Allows expense.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'inquiry.assign') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'inquiry.assign', N'inquiry', N'U', N'Allows inquiry.assign');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'inquiry.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'inquiry.create', N'inquiry', N'C', N'Allows inquiry.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'inquiry.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'inquiry.delete', N'inquiry', N'D', N'Allows inquiry.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'inquiry.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'inquiry.read', N'inquiry', N'R', N'Allows inquiry.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'inquiry.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'inquiry.update', N'inquiry', N'U', N'Allows inquiry.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'invoice.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'invoice.create', N'invoice', N'C', N'Allows invoice.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'invoice.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'invoice.read', N'invoice', N'R', N'Allows invoice.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'invoice.void') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'invoice.void', N'invoice', N'U', N'Allows invoice.void');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'item.cost.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'item.cost.read', N'item', N'R', N'Allows item.cost.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'item.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'item.create', N'item', N'C', N'Allows item.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'item.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'item.delete', N'item', N'D', N'Allows item.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'item.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'item.read', N'item', N'R', N'Allows item.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'item.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'item.update', N'item', N'U', N'Allows item.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'ledger.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'ledger.read', N'ledger', N'R', N'Allows ledger.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'ledger.reverse') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'ledger.reverse', N'ledger', N'C', N'Allows ledger.reverse');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'payment.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'payment.create', N'payment', N'C', N'Allows payment.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'payment.lease_ref.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'payment.lease_ref.read', N'payment', N'R', N'Allows payment.lease_ref.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'payment.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'payment.read', N'payment', N'R', N'Allows payment.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'procurement.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'procurement.create', N'procurement', N'C', N'Allows procurement.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'procurement.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'procurement.read', N'procurement', N'R', N'Allows procurement.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'procurement.receive') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'procurement.receive', N'procurement', N'U', N'Allows procurement.receive');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'report.approvals') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'report.approvals', N'report', N'R', N'Allows report.approvals');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'report.finance') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'report.finance', N'report', N'R', N'Allows report.finance');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'report.inventory') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'report.inventory', N'report', N'R', N'Allows report.inventory');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'report.sales') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'report.sales', N'report', N'R', N'Allows report.sales');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'report.workshop') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'report.workshop', N'report', N'R', N'Allows report.workshop');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'role.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'role.create', N'role', N'C', N'Allows role.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'role.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'role.delete', N'role', N'D', N'Allows role.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'role.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'role.read', N'role', N'R', N'Allows role.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'role.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'role.update', N'role', N'U', N'Allows role.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'servicejob.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'servicejob.create', N'servicejob', N'C', N'Allows servicejob.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'servicejob.escalate') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'servicejob.escalate', N'servicejob', N'U', N'Allows servicejob.escalate');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'servicejob.issue_part') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'servicejob.issue_part', N'servicejob', N'C', N'Allows servicejob.issue_part');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'servicejob.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'servicejob.read', N'servicejob', N'R', N'Allows servicejob.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'servicejob.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'servicejob.update', N'servicejob', N'U', N'Allows servicejob.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'stock.adjust') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'stock.adjust', N'stock', N'C', N'Allows stock.adjust');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'stock.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'stock.read', N'stock', N'R', N'Allows stock.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'stock.transfer') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'stock.transfer', N'stock', N'C', N'Allows stock.transfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'supplier.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'supplier.create', N'supplier', N'C', N'Allows supplier.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'supplier.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'supplier.delete', N'supplier', N'D', N'Allows supplier.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'supplier.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'supplier.read', N'supplier', N'R', N'Allows supplier.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'supplier.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'supplier.update', N'supplier', N'U', N'Allows supplier.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'testdrive.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'testdrive.create', N'testdrive', N'C', N'Allows testdrive.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'testdrive.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'testdrive.read', N'testdrive', N'R', N'Allows testdrive.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'testdrive.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'testdrive.update', N'testdrive', N'U', N'Allows testdrive.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'tradein.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'tradein.create', N'tradein', N'C', N'Allows tradein.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'tradein.internal_value.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'tradein.internal_value.read', N'tradein', N'R', N'Allows tradein.internal_value.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'tradein.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'tradein.read', N'tradein', N'R', N'Allows tradein.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'translog.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'translog.read', N'translog', N'R', N'Allows translog.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'user.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'user.create', N'user', N'C', N'Allows user.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'user.delete') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'user.delete', N'user', N'D', N'Allows user.delete');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'user.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'user.read', N'user', N'R', N'Allows user.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'user.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'user.update', N'user', N'U', N'Allows user.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.cost.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.cost.read', N'vehicle', N'R', N'Allows vehicle.cost.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.create') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.create', N'vehicle', N'C', N'Allows vehicle.create');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.read', N'vehicle', N'R', N'Allows vehicle.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.transfer.dispatch') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.transfer.dispatch', N'vehicle', N'U', N'Allows vehicle.transfer.dispatch');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.transfer.receive') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.transfer.receive', N'vehicle', N'U', N'Allows vehicle.transfer.receive');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.transfer.request') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.transfer.request', N'vehicle', N'C', N'Allows vehicle.transfer.request');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'vehicle.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'vehicle.update', N'vehicle', N'U', N'Allows vehicle.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'workshop.bay.update') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'workshop.bay.update', N'workshop', N'U', N'Allows workshop.bay.update');
IF NOT EXISTS (SELECT 1 FROM dbo.[Permission] WHERE code=N'workshop.read') INSERT dbo.[Permission] ([code], [module], [crud_type], [description]) VALUES (N'workshop.read', N'workshop', N'R', N'Allows workshop.read');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.discount')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.discount'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.procurement')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.procurement'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.refund')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.refund'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.discount')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.discount'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.procurement')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.procurement'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.refund')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.refund'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'audit.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'audit.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'branch.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'branch.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'branch.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'branch.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'branch.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'branch.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'branch.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'branch.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'budget.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'budget.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'budget.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'budget.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'consultant.limits.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'consultant.limits.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'delivery.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'delivery.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'employee.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'employee.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'employee.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'employee.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'employee.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'employee.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'employee.salary.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'employee.salary.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'employee.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'employee.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'expense.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'expense.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.assign')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.assign'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.void')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.void'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.cost.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.cost.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.reverse')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.reverse'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.lease_ref.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.lease_ref.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.receive')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.receive'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.approvals')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.approvals'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.finance')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.finance'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.inventory')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.inventory'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.sales')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.sales'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.workshop')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.workshop'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'role.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'role.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'role.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'role.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'role.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'role.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'role.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'role.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.escalate')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.escalate'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.issue_part')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.issue_part'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.adjust')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.adjust'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.internal_value.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.internal_value.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'translog.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'translog.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'user.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'user.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'user.delete')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'user.delete'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'user.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'user.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'user.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'user.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.cost.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.cost.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.dispatch')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.dispatch'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.receive')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.receive'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.request')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.request'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.bay.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.bay.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'), (SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.procurement')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.procurement'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.refund')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.refund'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.refund')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.refund'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'audit.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'audit.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'employee.salary.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'employee.salary.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'expense.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'expense.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.void')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.void'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.cost.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.cost.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.reverse')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'ledger.reverse'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.lease_ref.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.lease_ref.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.approvals')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.approvals'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.finance')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.finance'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.inventory')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.inventory'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.sales')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.sales'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.internal_value.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.internal_value.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.cost.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.cost.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.decide.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.procurement')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.procurement'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.cost.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.cost.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.receive')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'procurement.receive'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.approvals')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.approvals'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.inventory')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.inventory'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.adjust')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.adjust'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'supplier.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.internal_value.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.internal_value.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.cost.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.cost.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.dispatch')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.dispatch'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.receive')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.receive'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.request')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.request'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.discount')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.discount'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.refund')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.refund'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.transfer')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.request.transfer'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'booking.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'booking.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'delivery.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'delivery.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'payment.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'payment.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.sales')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.sales'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'testdrive.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'tradein.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.request')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'SalesConsultant'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.transfer.request'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.acknowledge'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'alert.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.cancel'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'approval.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'budget.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'catalogue.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.pii.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'customer.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'customer.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'inquiry.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'invoice.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'item.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'item.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'report.workshop')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'report.workshop'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.create')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.create'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.escalate')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.escalate'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.issue_part')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.issue_part'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'servicejob.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'stock.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'vehicle.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.bay.update')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.bay.update'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[RolePermission] WHERE role_id=(SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager') AND permission_id=(SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.read')) INSERT dbo.[RolePermission] ([role_id], [permission_id], [granted_at]) VALUES ((SELECT role_id FROM dbo.Role WHERE role_name=N'WorkshopManager'), (SELECT permission_id FROM dbo.Permission WHERE code=N'workshop.read'), '20261117');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'(start)' AND to_status=N'New') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'(start)', N'New', N'usp_CreateInquiry');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'New' AND to_status=N'Contacted') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'New', N'Contacted', N'usp_UpdateInquiryStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Contacted' AND to_status=N'TestDrive') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Contacted', N'TestDrive', N'usp_ScheduleTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Contacted' AND to_status=N'Negotiation') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Contacted', N'Negotiation', N'usp_UpdateInquiryStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'TestDrive' AND to_status=N'Negotiation') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'TestDrive', N'Negotiation', N'usp_CompleteTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Contacted' AND to_status=N'Booked') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Contacted', N'Booked', N'usp_BookVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'TestDrive' AND to_status=N'Booked') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'TestDrive', N'Booked', N'usp_BookVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Negotiation' AND to_status=N'Booked') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Negotiation', N'Booked', N'usp_BookVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Booked' AND to_status=N'Negotiation') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Booked', N'Negotiation', N'trg_Booking_ReleaseVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Booked' AND to_status=N'Delivered') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Booked', N'Delivered', N'trg_Delivery_Propagate');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'New' AND to_status=N'Lost') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'New', N'Lost', N'usp_UpdateInquiryStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Contacted' AND to_status=N'Lost') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Contacted', N'Lost', N'usp_UpdateInquiryStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'TestDrive' AND to_status=N'Lost') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'TestDrive', N'Lost', N'usp_UpdateInquiryStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Inquiry' AND from_status=N'Negotiation' AND to_status=N'Lost') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Inquiry', N'Negotiation', N'Lost', N'usp_UpdateInquiryStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'(start)' AND to_status=N'Available') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'(start)', N'Available', N'Administrator');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Available' AND to_status=N'Assigned') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Available', N'Assigned', N'trg_Assignment_ConsultantStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Completed' AND to_status=N'Assigned') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Completed', N'Assigned', N'trg_Assignment_ConsultantStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Assigned' AND to_status=N'Busy') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Assigned', N'Busy', N'trg_Assignment_ConsultantStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Busy' AND to_status=N'Assigned') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Busy', N'Assigned', N'usp_CompleteTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Assigned' AND to_status=N'Completed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Assigned', N'Completed', N'trg_Assignment_ConsultantStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Busy' AND to_status=N'Completed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Busy', N'Completed', N'trg_Assignment_ConsultantStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'SalesConsultant' AND from_status=N'Completed' AND to_status=N'Available') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'SalesConsultant', N'Completed', N'Available', N'usp_SetConsultantAvailable');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'(start)' AND to_status=N'Available') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'(start)', N'Available', N'usp_ReceiveProcurement');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Available' AND to_status=N'Reserved') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Available', N'Reserved', N'trg_Booking_ReserveVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Reserved' AND to_status=N'Available') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Reserved', N'Available', N'trg_Booking_ReleaseVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Available' AND to_status=N'InTransit') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Available', N'InTransit', N'usp_DispatchTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'InTransit' AND to_status=N'Available') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'InTransit', N'Available', N'usp_ReceiveTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Reserved' AND to_status=N'InTransit') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Reserved', N'InTransit', N'usp_DispatchTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'InTransit' AND to_status=N'Reserved') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'InTransit', N'Reserved', N'usp_ReceiveTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Reserved' AND to_status=N'Sold') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Reserved', N'Sold', N'usp_RecordPayment');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Sold' AND to_status=N'Delivered') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Sold', N'Delivered', N'trg_Delivery_Propagate');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Vehicle' AND from_status=N'Sold' AND to_status=N'Available') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Vehicle', N'Sold', N'Available', N'trg_Booking_ReleaseVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Booking' AND from_status=N'(start)' AND to_status=N'Pending') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Booking', N'(start)', N'Pending', N'usp_BookVehicle');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Booking' AND from_status=N'Pending' AND to_status=N'Confirmed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Booking', N'Pending', N'Confirmed', N'usp_RecordPayment');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Booking' AND from_status=N'Confirmed' AND to_status=N'Delivered') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Booking', N'Confirmed', N'Delivered', N'trg_Delivery_Propagate');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Booking' AND from_status=N'Pending' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Booking', N'Pending', N'Cancelled', N'usp_CancelBooking');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Booking' AND from_status=N'Pending' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Booking', N'Pending', N'Cancelled', N'usp_ExecuteApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'Booking' AND from_status=N'Confirmed' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'Booking', N'Confirmed', N'Cancelled', N'usp_ExecuteApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'(start)' AND to_status=N'Queued') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'(start)', N'Queued', N'usp_OpenServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'(start)' AND to_status=N'InProgress') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'(start)', N'InProgress', N'usp_OpenServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'Queued' AND to_status=N'InProgress') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'Queued', N'InProgress', N'usp_CompleteServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'InProgress' AND to_status=N'WaitingParts') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'InProgress', N'WaitingParts', N'usp_UpdateServiceJobStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'WaitingParts' AND to_status=N'InProgress') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'WaitingParts', N'InProgress', N'usp_UpdateServiceJobStatus');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'InProgress' AND to_status=N'Completed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'InProgress', N'Completed', N'usp_CompleteServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'Completed' AND to_status=N'Closed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'Completed', N'Closed', N'usp_RecordPayment');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'Queued' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'Queued', N'Cancelled', N'usp_CancelServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'InProgress' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'InProgress', N'Cancelled', N'usp_CancelServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ServiceJob' AND from_status=N'WaitingParts' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ServiceJob', N'WaitingParts', N'Cancelled', N'usp_CancelServiceJob');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ApprovalRequest' AND from_status=N'(start)' AND to_status=N'Pending') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ApprovalRequest', N'(start)', N'Pending', N'usp_RequestDiscount');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ApprovalRequest' AND from_status=N'Pending' AND to_status=N'Approved') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ApprovalRequest', N'Pending', N'Approved', N'usp_DecideApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ApprovalRequest' AND from_status=N'Pending' AND to_status=N'Rejected') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ApprovalRequest', N'Pending', N'Rejected', N'usp_DecideApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ApprovalRequest' AND from_status=N'Pending' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ApprovalRequest', N'Pending', N'Cancelled', N'usp_CancelApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ApprovalRequest' AND from_status=N'Approved' AND to_status=N'Executed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ApprovalRequest', N'Approved', N'Executed', N'usp_ExecuteApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ApprovalRequest' AND from_status=N'Approved' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ApprovalRequest', N'Approved', N'Cancelled', N'usp_CancelTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'(start)' AND to_status=N'Requested') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'(start)', N'Requested', N'usp_RequestTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'Requested' AND to_status=N'Approved') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'Requested', N'Approved', N'usp_DecideApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'Requested' AND to_status=N'Rejected') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'Requested', N'Rejected', N'usp_DecideApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'Requested' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'Requested', N'Cancelled', N'usp_CancelTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'Approved' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'Approved', N'Cancelled', N'usp_CancelTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'Approved' AND to_status=N'Dispatched') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'Approved', N'Dispatched', N'usp_DispatchTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'VehicleTransfer' AND from_status=N'Dispatched' AND to_status=N'Received') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'VehicleTransfer', N'Dispatched', N'Received', N'usp_ReceiveTransfer');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'(start)' AND to_status=N'Draft') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'(start)', N'Draft', N'usp_CreateProcurementOrder');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'Draft' AND to_status=N'Ordered') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'Draft', N'Ordered', N'usp_PlaceProcurementOrder');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'Draft' AND to_status=N'PendingApproval') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'Draft', N'PendingApproval', N'usp_RequestProcurement');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'PendingApproval' AND to_status=N'Approved') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'PendingApproval', N'Approved', N'usp_DecideApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'PendingApproval' AND to_status=N'Rejected') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'PendingApproval', N'Rejected', N'usp_DecideApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'Approved' AND to_status=N'Ordered') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'Approved', N'Ordered', N'usp_ExecuteApproval');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'Ordered' AND to_status=N'Received') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'Ordered', N'Received', N'usp_ReceiveProcurement');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'Draft' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'Draft', N'Cancelled', N'usp_CancelProcurementOrder');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'PendingApproval' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'PendingApproval', N'Cancelled', N'usp_CancelProcurementOrder');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'ProcurementOrder' AND from_status=N'Approved' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'ProcurementOrder', N'Approved', N'Cancelled', N'usp_CancelProcurementOrder');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'TestDrive' AND from_status=N'(start)' AND to_status=N'Scheduled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'TestDrive', N'(start)', N'Scheduled', N'usp_ScheduleTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'TestDrive' AND from_status=N'Scheduled' AND to_status=N'InProgress') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'TestDrive', N'Scheduled', N'InProgress', N'usp_StartTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'TestDrive' AND from_status=N'InProgress' AND to_status=N'Completed') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'TestDrive', N'InProgress', N'Completed', N'usp_CompleteTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'TestDrive' AND from_status=N'Scheduled' AND to_status=N'NoShow') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'TestDrive', N'Scheduled', N'NoShow', N'usp_UpdateTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[StatusTransition] WHERE entity_name=N'TestDrive' AND from_status=N'Scheduled' AND to_status=N'Cancelled') INSERT dbo.[StatusTransition] ([entity_name], [from_status], [to_status], [performed_by]) VALUES (N'TestDrive', N'Scheduled', N'Cancelled', N'usp_UpdateTestDrive');
IF NOT EXISTS (SELECT 1 FROM dbo.[ApprovalPolicy] WHERE request_type=N'Discount') INSERT dbo.[ApprovalPolicy] ([request_type], [threshold_amount], [approver_role_id]) VALUES (N'Discount', NULL, (SELECT role_id FROM dbo.Role WHERE role_name=N'Administrator'));
IF NOT EXISTS (SELECT 1 FROM dbo.[ApprovalPolicy] WHERE request_type=N'Transfer') INSERT dbo.[ApprovalPolicy] ([request_type], [threshold_amount], [approver_role_id]) VALUES (N'Transfer', NULL, (SELECT role_id FROM dbo.Role WHERE role_name=N'InventoryManager'));
IF NOT EXISTS (SELECT 1 FROM dbo.[ApprovalPolicy] WHERE request_type=N'Refund') INSERT dbo.[ApprovalPolicy] ([request_type], [threshold_amount], [approver_role_id]) VALUES (N'Refund', NULL, (SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'));
IF NOT EXISTS (SELECT 1 FROM dbo.[ApprovalPolicy] WHERE request_type=N'Procurement') INSERT dbo.[ApprovalPolicy] ([request_type], [threshold_amount], [approver_role_id]) VALUES (N'Procurement', 2000000, (SELECT role_id FROM dbo.Role WHERE role_name=N'FinanceOfficer'));
IF NOT EXISTS (SELECT 1 FROM dbo.[Make] WHERE name=N'Toyota') INSERT dbo.[Make] ([name], [country_of_origin], [local_assembler]) VALUES (N'Toyota', N'Japan', N'Indus Motor');
IF NOT EXISTS (SELECT 1 FROM dbo.[VehicleModel] WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Toyota') AND model_name=N'Corolla') INSERT dbo.[VehicleModel] ([make_id], [model_name], [body_type], [segment]) VALUES ((SELECT make_id FROM dbo.Make WHERE name=N'Toyota'), N'Corolla', N'Sedan', N'Passenger');
IF NOT EXISTS (SELECT 1 FROM dbo.[Variant] WHERE model_id=(SELECT model_id FROM dbo.VehicleModel WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Toyota') AND model_name=N'Corolla') AND variant_name=N'Altis X') INSERT dbo.[Variant] ([model_id], [variant_name], [engine_cc], [fuel_type], [transmission], [list_price]) VALUES ((SELECT model_id FROM dbo.VehicleModel WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Toyota') AND model_name=N'Corolla'), N'Altis X', 1598, N'Petrol', N'CVT', 6000000);
IF NOT EXISTS (SELECT 1 FROM dbo.[Make] WHERE name=N'Honda') INSERT dbo.[Make] ([name], [country_of_origin], [local_assembler]) VALUES (N'Honda', N'Japan', N'Honda Atlas');
IF NOT EXISTS (SELECT 1 FROM dbo.[VehicleModel] WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Honda') AND model_name=N'City') INSERT dbo.[VehicleModel] ([make_id], [model_name], [body_type], [segment]) VALUES ((SELECT make_id FROM dbo.Make WHERE name=N'Honda'), N'City', N'Sedan', N'Passenger');
IF NOT EXISTS (SELECT 1 FROM dbo.[Variant] WHERE model_id=(SELECT model_id FROM dbo.VehicleModel WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Honda') AND model_name=N'City') AND variant_name=N'Aspire') INSERT dbo.[Variant] ([model_id], [variant_name], [engine_cc], [fuel_type], [transmission], [list_price]) VALUES ((SELECT model_id FROM dbo.VehicleModel WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Honda') AND model_name=N'City'), N'Aspire', 1497, N'Petrol', N'CVT', 5800000);
IF NOT EXISTS (SELECT 1 FROM dbo.[Make] WHERE name=N'Suzuki') INSERT dbo.[Make] ([name], [country_of_origin], [local_assembler]) VALUES (N'Suzuki', N'Japan', N'Pak Suzuki');
IF NOT EXISTS (SELECT 1 FROM dbo.[VehicleModel] WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Suzuki') AND model_name=N'Swift') INSERT dbo.[VehicleModel] ([make_id], [model_name], [body_type], [segment]) VALUES ((SELECT make_id FROM dbo.Make WHERE name=N'Suzuki'), N'Swift', N'Hatchback', N'Passenger');
IF NOT EXISTS (SELECT 1 FROM dbo.[Variant] WHERE model_id=(SELECT model_id FROM dbo.VehicleModel WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Suzuki') AND model_name=N'Swift') AND variant_name=N'GLX CVT') INSERT dbo.[Variant] ([model_id], [variant_name], [engine_cc], [fuel_type], [transmission], [list_price]) VALUES ((SELECT model_id FROM dbo.VehicleModel WHERE make_id=(SELECT make_id FROM dbo.Make WHERE name=N'Suzuki') AND model_name=N'Swift'), N'GLX CVT', 1197, N'Petrol', N'CVT', 4700000);
IF NOT EXISTS (SELECT 1 FROM dbo.[Branch] WHERE branch_code=N'ISB-01') INSERT dbo.[Branch] ([branch_code], [name], [street], [city], [opened_on]) VALUES (N'ISB-01', N'SCMS Islamabad', N'Blue Area', N'Islamabad', '20200101');
IF NOT EXISTS (SELECT 1 FROM dbo.[Workshop] WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')) INSERT dbo.[Workshop] ([branch_id], [name]) VALUES ((SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01'), N'Islamabad Workshop');
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')) AND bay_no=1) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')), 1);
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')) AND bay_no=2) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')), 2);
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')) AND bay_no=3) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'ISB-01')), 3);
IF NOT EXISTS (SELECT 1 FROM dbo.[Branch] WHERE branch_code=N'RWP-01') INSERT dbo.[Branch] ([branch_code], [name], [street], [city], [opened_on]) VALUES (N'RWP-01', N'SCMS Rawalpindi', N'Murree Road', N'Rawalpindi', '20200101');
IF NOT EXISTS (SELECT 1 FROM dbo.[Workshop] WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')) INSERT dbo.[Workshop] ([branch_id], [name]) VALUES ((SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01'), N'Rawalpindi Workshop');
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')) AND bay_no=1) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')), 1);
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')) AND bay_no=2) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')), 2);
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')) AND bay_no=3) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'RWP-01')), 3);
IF NOT EXISTS (SELECT 1 FROM dbo.[Branch] WHERE branch_code=N'LHR-01') INSERT dbo.[Branch] ([branch_code], [name], [street], [city], [opened_on]) VALUES (N'LHR-01', N'SCMS Lahore', N'Jail Road', N'Lahore', '20200101');
IF NOT EXISTS (SELECT 1 FROM dbo.[Workshop] WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')) INSERT dbo.[Workshop] ([branch_id], [name]) VALUES ((SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01'), N'Lahore Workshop');
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')) AND bay_no=1) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')), 1);
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')) AND bay_no=2) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')), 2);
IF NOT EXISTS (SELECT 1 FROM dbo.[ServiceBay] WHERE workshop_id=(SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')) AND bay_no=3) INSERT dbo.[ServiceBay] ([workshop_id], [bay_no]) VALUES ((SELECT workshop_id FROM dbo.Workshop WHERE branch_id=(SELECT branch_id FROM dbo.Branch WHERE branch_code=N'LHR-01')), 3);
COMMIT;
GO

USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
-- Callers validate the identifier domain before hashing. We remove common separators.
CREATE OR ALTER FUNCTION dbo.fn_HashText(@text nvarchar(100)) RETURNS char(64)
AS BEGIN RETURN CONVERT(char(64),HASHBYTES('SHA2_256',UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@text)),N'-',N''),N' ',N''))),2); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskCnic(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN RETURN CASE WHEN @text IS NULL THEN NULL WHEN LEN(@text)=15 AND @text LIKE N'[0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9]' THEN N'*****-*******-'+RIGHT(@text,1) ELSE N'[masked]' END; END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskPhone(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN
    DECLARE @digits nvarchar(100)=REPLACE(REPLACE(LTRIM(RTRIM(@text)),N'-',N''),N' ',N'');
    RETURN CASE WHEN @text IS NULL THEN NULL WHEN LEN(@digits)=11 AND @digits LIKE N'03%' AND @digits NOT LIKE N'%[^0-9]%' THEN N'*******'+RIGHT(@digits,4) ELSE N'[masked]' END;
END;
GO
-- The caller opens SymKeyScms on this connection. UDFs cannot open or close keys.
CREATE OR ALTER FUNCTION dbo.fn_EncryptText(@text nvarchar(100)) RETURNS varbinary(256)
AS BEGIN RETURN EncryptByKey(Key_GUID('SymKeyScms'),@text); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_DecryptText(@cipher varbinary(256)) RETURNS nvarchar(100)
AS BEGIN RETURN CONVERT(nvarchar(100),DecryptByKey(@cipher)); END;
GO
-- Invalid inputs return NULL. Explicit UTC evaluation time makes boundary tests repeatable.
CREATE OR ALTER FUNCTION dbo.fn_LeadScore(
 @inquiry_type varchar(10), @channel varchar(10), @payment_preference varchar(11),
 @lease_preapproved bit, @budget_pkr decimal(14,2), @list_price decimal(14,2),
 @inquiry_at datetime2(3), @as_of datetime2(3)) RETURNS tinyint
AS BEGIN
 IF @inquiry_type IS NULL OR @inquiry_type NOT IN ('Purchase','TestDrive','TradeIn','Service')
 OR @channel IS NULL OR @channel NOT IN ('WalkIn','CallCentre','Website','MobileApp')
 OR @payment_preference IS NULL OR @payment_preference NOT IN ('Cash','BankLease','Installment','Undecided')
 OR @lease_preapproved IS NULL OR (@lease_preapproved=1 AND @payment_preference<>'BankLease')
 OR @budget_pkr<0 OR @list_price<=0 OR @inquiry_at IS NULL OR @as_of IS NULL OR @inquiry_at>@as_of RETURN NULL;
 RETURN CASE @inquiry_type WHEN 'Purchase' THEN 30 WHEN 'TestDrive' THEN 25 WHEN 'TradeIn' THEN 20 ELSE 5 END
 + CASE @channel WHEN 'WalkIn' THEN 20 WHEN 'CallCentre' THEN 15 ELSE 10 END
 + CASE WHEN @payment_preference='Cash' OR (@payment_preference='BankLease' AND @lease_preapproved=1) THEN 15 WHEN @payment_preference IN ('BankLease','Installment') THEN 10 ELSE 0 END
 + CASE WHEN @budget_pkr>=@list_price THEN 20 WHEN @budget_pkr>=@list_price*0.9 THEN 10 ELSE 0 END
 + CASE WHEN @inquiry_at>DATEADD(hour,-24,@as_of) THEN 15 WHEN @inquiry_at>DATEADD(hour,-72,@as_of) THEN 8 WHEN @inquiry_at>DATEADD(day,-7,@as_of) THEN 3 ELSE 0 END;
END;
GO

USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF DATABASE_PRINCIPAL_ID(N'db_role_admin') IS NULL CREATE ROLE [db_role_admin] AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'test_admin') IS NULL CREATE USER [test_admin] WITHOUT LOGIN;
ALTER ROLE [db_role_admin] ADD MEMBER [test_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Branch] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Employee] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SalesConsultant] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AppUser] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Role] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Permission] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantStatusHistory] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Customer] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Inquiry] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InquiryStatusHistory] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantAssignment] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TestDrive] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TradeInValuation] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Booking] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Delivery] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Make] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleModel] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Variant] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Vehicle] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[UsedVehicleDetail] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleStatusHistory] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleTransfer] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InventoryItem] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Part] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Accessory] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StockMovement] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SystemAlert] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Supplier] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrder] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrderLine] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Workshop] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceBay] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerVehicle] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJob] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Invoice] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InvoiceLine] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Payment] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[FinancialTransaction] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchBudget] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalRequest] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalAction] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalPolicy] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AuditLog] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TransactionLog] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[EventOutbox] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StatusTransition] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerPhone] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[RolePermission] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchStock] TO [db_role_admin];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJobPart] TO [db_role_admin];
REVOKE SELECT ON OBJECT::dbo.[Make] FROM [db_role_admin];
GRANT SELECT ON OBJECT::dbo.[Make] TO [db_role_admin];
REVOKE SELECT ON OBJECT::dbo.[VehicleModel] FROM [db_role_admin];
GRANT SELECT ON OBJECT::dbo.[VehicleModel] TO [db_role_admin];
REVOKE SELECT ON OBJECT::dbo.[Variant] FROM [db_role_admin];
GRANT SELECT ON OBJECT::dbo.[Variant] TO [db_role_admin];
REVOKE SELECT ON OBJECT::dbo.[Role] FROM [db_role_admin];
GRANT SELECT ON OBJECT::dbo.[Role] TO [db_role_admin];
REVOKE SELECT ON OBJECT::dbo.[Permission] FROM [db_role_admin];
GRANT SELECT ON OBJECT::dbo.[Permission] TO [db_role_admin];
REVOKE SELECT ON OBJECT::dbo.[StatusTransition] FROM [db_role_admin];
GRANT SELECT ON OBJECT::dbo.[StatusTransition] TO [db_role_admin];
DENY VIEW DEFINITION ON SYMMETRIC KEY::SymKeyScms TO [db_role_admin];
IF DATABASE_PRINCIPAL_ID(N'db_role_consultant') IS NULL CREATE ROLE [db_role_consultant] AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'test_consultant') IS NULL CREATE USER [test_consultant] WITHOUT LOGIN;
ALTER ROLE [db_role_consultant] ADD MEMBER [test_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Branch] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Employee] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SalesConsultant] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AppUser] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Role] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Permission] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantStatusHistory] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Customer] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Inquiry] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InquiryStatusHistory] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantAssignment] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TestDrive] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TradeInValuation] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Booking] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Delivery] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Make] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleModel] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Variant] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Vehicle] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[UsedVehicleDetail] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleStatusHistory] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleTransfer] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InventoryItem] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Part] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Accessory] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StockMovement] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SystemAlert] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Supplier] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrder] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrderLine] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Workshop] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceBay] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerVehicle] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJob] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Invoice] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InvoiceLine] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Payment] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[FinancialTransaction] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchBudget] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalRequest] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalAction] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalPolicy] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AuditLog] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TransactionLog] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[EventOutbox] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StatusTransition] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerPhone] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[RolePermission] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchStock] TO [db_role_consultant];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJobPart] TO [db_role_consultant];
REVOKE SELECT ON OBJECT::dbo.[Make] FROM [db_role_consultant];
GRANT SELECT ON OBJECT::dbo.[Make] TO [db_role_consultant];
REVOKE SELECT ON OBJECT::dbo.[VehicleModel] FROM [db_role_consultant];
GRANT SELECT ON OBJECT::dbo.[VehicleModel] TO [db_role_consultant];
REVOKE SELECT ON OBJECT::dbo.[Variant] FROM [db_role_consultant];
GRANT SELECT ON OBJECT::dbo.[Variant] TO [db_role_consultant];
REVOKE SELECT ON OBJECT::dbo.[Role] FROM [db_role_consultant];
GRANT SELECT ON OBJECT::dbo.[Role] TO [db_role_consultant];
REVOKE SELECT ON OBJECT::dbo.[Permission] FROM [db_role_consultant];
GRANT SELECT ON OBJECT::dbo.[Permission] TO [db_role_consultant];
REVOKE SELECT ON OBJECT::dbo.[StatusTransition] FROM [db_role_consultant];
GRANT SELECT ON OBJECT::dbo.[StatusTransition] TO [db_role_consultant];
DENY VIEW DEFINITION ON SYMMETRIC KEY::SymKeyScms TO [db_role_consultant];
IF DATABASE_PRINCIPAL_ID(N'db_role_workshop') IS NULL CREATE ROLE [db_role_workshop] AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'test_workshop') IS NULL CREATE USER [test_workshop] WITHOUT LOGIN;
ALTER ROLE [db_role_workshop] ADD MEMBER [test_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Branch] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Employee] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SalesConsultant] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AppUser] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Role] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Permission] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantStatusHistory] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Customer] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Inquiry] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InquiryStatusHistory] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantAssignment] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TestDrive] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TradeInValuation] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Booking] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Delivery] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Make] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleModel] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Variant] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Vehicle] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[UsedVehicleDetail] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleStatusHistory] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleTransfer] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InventoryItem] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Part] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Accessory] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StockMovement] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SystemAlert] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Supplier] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrder] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrderLine] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Workshop] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceBay] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerVehicle] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJob] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Invoice] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InvoiceLine] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Payment] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[FinancialTransaction] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchBudget] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalRequest] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalAction] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalPolicy] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AuditLog] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TransactionLog] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[EventOutbox] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StatusTransition] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerPhone] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[RolePermission] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchStock] TO [db_role_workshop];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJobPart] TO [db_role_workshop];
REVOKE SELECT ON OBJECT::dbo.[Make] FROM [db_role_workshop];
GRANT SELECT ON OBJECT::dbo.[Make] TO [db_role_workshop];
REVOKE SELECT ON OBJECT::dbo.[VehicleModel] FROM [db_role_workshop];
GRANT SELECT ON OBJECT::dbo.[VehicleModel] TO [db_role_workshop];
REVOKE SELECT ON OBJECT::dbo.[Variant] FROM [db_role_workshop];
GRANT SELECT ON OBJECT::dbo.[Variant] TO [db_role_workshop];
REVOKE SELECT ON OBJECT::dbo.[Role] FROM [db_role_workshop];
GRANT SELECT ON OBJECT::dbo.[Role] TO [db_role_workshop];
REVOKE SELECT ON OBJECT::dbo.[Permission] FROM [db_role_workshop];
GRANT SELECT ON OBJECT::dbo.[Permission] TO [db_role_workshop];
REVOKE SELECT ON OBJECT::dbo.[StatusTransition] FROM [db_role_workshop];
GRANT SELECT ON OBJECT::dbo.[StatusTransition] TO [db_role_workshop];
DENY VIEW DEFINITION ON SYMMETRIC KEY::SymKeyScms TO [db_role_workshop];
IF DATABASE_PRINCIPAL_ID(N'db_role_inventory') IS NULL CREATE ROLE [db_role_inventory] AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'test_inventory') IS NULL CREATE USER [test_inventory] WITHOUT LOGIN;
ALTER ROLE [db_role_inventory] ADD MEMBER [test_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Branch] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Employee] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SalesConsultant] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AppUser] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Role] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Permission] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantStatusHistory] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Customer] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Inquiry] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InquiryStatusHistory] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantAssignment] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TestDrive] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TradeInValuation] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Booking] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Delivery] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Make] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleModel] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Variant] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Vehicle] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[UsedVehicleDetail] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleStatusHistory] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleTransfer] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InventoryItem] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Part] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Accessory] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StockMovement] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SystemAlert] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Supplier] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrder] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrderLine] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Workshop] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceBay] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerVehicle] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJob] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Invoice] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InvoiceLine] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Payment] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[FinancialTransaction] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchBudget] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalRequest] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalAction] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalPolicy] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AuditLog] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TransactionLog] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[EventOutbox] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StatusTransition] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerPhone] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[RolePermission] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchStock] TO [db_role_inventory];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJobPart] TO [db_role_inventory];
REVOKE SELECT ON OBJECT::dbo.[Make] FROM [db_role_inventory];
GRANT SELECT ON OBJECT::dbo.[Make] TO [db_role_inventory];
REVOKE SELECT ON OBJECT::dbo.[VehicleModel] FROM [db_role_inventory];
GRANT SELECT ON OBJECT::dbo.[VehicleModel] TO [db_role_inventory];
REVOKE SELECT ON OBJECT::dbo.[Variant] FROM [db_role_inventory];
GRANT SELECT ON OBJECT::dbo.[Variant] TO [db_role_inventory];
REVOKE SELECT ON OBJECT::dbo.[Role] FROM [db_role_inventory];
GRANT SELECT ON OBJECT::dbo.[Role] TO [db_role_inventory];
REVOKE SELECT ON OBJECT::dbo.[Permission] FROM [db_role_inventory];
GRANT SELECT ON OBJECT::dbo.[Permission] TO [db_role_inventory];
REVOKE SELECT ON OBJECT::dbo.[StatusTransition] FROM [db_role_inventory];
GRANT SELECT ON OBJECT::dbo.[StatusTransition] TO [db_role_inventory];
DENY VIEW DEFINITION ON SYMMETRIC KEY::SymKeyScms TO [db_role_inventory];
IF DATABASE_PRINCIPAL_ID(N'db_role_finance') IS NULL CREATE ROLE [db_role_finance] AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'test_finance') IS NULL CREATE USER [test_finance] WITHOUT LOGIN;
ALTER ROLE [db_role_finance] ADD MEMBER [test_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Branch] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Employee] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SalesConsultant] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AppUser] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Role] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Permission] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantStatusHistory] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Customer] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Inquiry] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InquiryStatusHistory] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ConsultantAssignment] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TestDrive] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TradeInValuation] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Booking] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Delivery] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Make] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleModel] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Variant] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Vehicle] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[UsedVehicleDetail] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleStatusHistory] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[VehicleTransfer] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InventoryItem] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Part] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Accessory] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StockMovement] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[SystemAlert] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Supplier] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrder] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ProcurementOrderLine] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Workshop] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceBay] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerVehicle] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJob] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Invoice] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[InvoiceLine] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[Payment] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[FinancialTransaction] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchBudget] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalRequest] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalAction] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ApprovalPolicy] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[AuditLog] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[TransactionLog] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[EventOutbox] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[StatusTransition] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[CustomerPhone] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[RolePermission] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[BranchStock] TO [db_role_finance];
DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[ServiceJobPart] TO [db_role_finance];
REVOKE SELECT ON OBJECT::dbo.[Make] FROM [db_role_finance];
GRANT SELECT ON OBJECT::dbo.[Make] TO [db_role_finance];
REVOKE SELECT ON OBJECT::dbo.[VehicleModel] FROM [db_role_finance];
GRANT SELECT ON OBJECT::dbo.[VehicleModel] TO [db_role_finance];
REVOKE SELECT ON OBJECT::dbo.[Variant] FROM [db_role_finance];
GRANT SELECT ON OBJECT::dbo.[Variant] TO [db_role_finance];
REVOKE SELECT ON OBJECT::dbo.[Role] FROM [db_role_finance];
GRANT SELECT ON OBJECT::dbo.[Role] TO [db_role_finance];
REVOKE SELECT ON OBJECT::dbo.[Permission] FROM [db_role_finance];
GRANT SELECT ON OBJECT::dbo.[Permission] TO [db_role_finance];
REVOKE SELECT ON OBJECT::dbo.[StatusTransition] FROM [db_role_finance];
GRANT SELECT ON OBJECT::dbo.[StatusTransition] TO [db_role_finance];
DENY VIEW DEFINITION ON SYMMETRIC KEY::SymKeyScms TO [db_role_finance];
DENY SELECT ON OBJECT::dbo.Vehicle (purchase_cost) TO db_role_consultant;
GO
GRANT EXECUTE ON OBJECT::dbo.fn_HashText TO db_role_admin;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskCnic TO db_role_admin;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskPhone TO db_role_admin;
GRANT EXECUTE ON OBJECT::dbo.fn_LeadScore TO db_role_admin;
DENY EXECUTE ON OBJECT::dbo.fn_DecryptText TO db_role_admin;
DENY EXECUTE ON OBJECT::dbo.fn_EncryptText TO db_role_admin;
GRANT EXECUTE ON OBJECT::dbo.fn_HashText TO db_role_consultant;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskCnic TO db_role_consultant;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskPhone TO db_role_consultant;
GRANT EXECUTE ON OBJECT::dbo.fn_LeadScore TO db_role_consultant;
DENY EXECUTE ON OBJECT::dbo.fn_DecryptText TO db_role_consultant;
DENY EXECUTE ON OBJECT::dbo.fn_EncryptText TO db_role_consultant;
GRANT EXECUTE ON OBJECT::dbo.fn_HashText TO db_role_workshop;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskCnic TO db_role_workshop;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskPhone TO db_role_workshop;
GRANT EXECUTE ON OBJECT::dbo.fn_LeadScore TO db_role_workshop;
DENY EXECUTE ON OBJECT::dbo.fn_DecryptText TO db_role_workshop;
DENY EXECUTE ON OBJECT::dbo.fn_EncryptText TO db_role_workshop;
GRANT EXECUTE ON OBJECT::dbo.fn_HashText TO db_role_inventory;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskCnic TO db_role_inventory;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskPhone TO db_role_inventory;
GRANT EXECUTE ON OBJECT::dbo.fn_LeadScore TO db_role_inventory;
DENY EXECUTE ON OBJECT::dbo.fn_DecryptText TO db_role_inventory;
DENY EXECUTE ON OBJECT::dbo.fn_EncryptText TO db_role_inventory;
GRANT EXECUTE ON OBJECT::dbo.fn_HashText TO db_role_finance;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskCnic TO db_role_finance;
GRANT EXECUTE ON OBJECT::dbo.fn_MaskPhone TO db_role_finance;
GRANT EXECUTE ON OBJECT::dbo.fn_LeadScore TO db_role_finance;
DENY EXECUTE ON OBJECT::dbo.fn_DecryptText TO db_role_finance;
DENY EXECUTE ON OBJECT::dbo.fn_EncryptText TO db_role_finance;
GO
