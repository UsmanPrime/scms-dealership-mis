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
SET NOCOUNT ON;
SELECT CONVERT(varchar(128),@@SERVERNAME) server_name, CONVERT(varchar(80),SERVERPROPERTY('Edition')) edition, CONVERT(varchar(30),SERVERPROPERTY('ProductVersion')) version, ORIGINAL_LOGIN() original_login, DB_NAME() database_name;
SELECT COUNT(*) tables FROM sys.tables WHERE is_ms_shipped=0;
SELECT COUNT(*) columns FROM sys.columns WHERE object_id IN (SELECT object_id FROM sys.tables WHERE is_ms_shipped=0);
SELECT COUNT(*) primary_keys FROM sys.key_constraints WHERE type='PK';
SELECT COUNT(*) foreign_keys FROM sys.foreign_keys;
SELECT COUNT(*) checks FROM sys.check_constraints;
SELECT COUNT(*) defaults FROM sys.default_constraints;
SELECT name,filter_definition FROM sys.indexes WHERE is_unique=1 AND has_filter=1 ORDER BY name;
SELECT COUNT(*) permissions FROM dbo.Permission;
SELECT r.role_name,COUNT(*) grants FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id GROUP BY r.role_name;
SELECT name,algorithm_desc,key_length FROM sys.symmetric_keys;
SELECT name,subject FROM sys.certificates WHERE name='CertScms';
SELECT name,type_desc FROM sys.database_principals WHERE name LIKE 'db_role_%' OR name LIKE 'test_%';
DECLARE @expected TABLE(role_name varchar(30), code varchar(100));
INSERT @expected VALUES
(N'Administrator',N'alert.acknowledge'),
(N'Administrator',N'alert.read'),
(N'Administrator',N'approval.cancel'),
(N'Administrator',N'approval.decide.discount'),
(N'Administrator',N'approval.decide.procurement'),
(N'Administrator',N'approval.decide.refund'),
(N'Administrator',N'approval.decide.transfer'),
(N'Administrator',N'approval.read'),
(N'Administrator',N'approval.request.discount'),
(N'Administrator',N'approval.request.procurement'),
(N'Administrator',N'approval.request.refund'),
(N'Administrator',N'approval.request.transfer'),
(N'Administrator',N'audit.read'),
(N'Administrator',N'booking.cancel'),
(N'Administrator',N'booking.create'),
(N'Administrator',N'booking.read'),
(N'Administrator',N'booking.update'),
(N'Administrator',N'branch.create'),
(N'Administrator',N'branch.delete'),
(N'Administrator',N'branch.read'),
(N'Administrator',N'branch.update'),
(N'Administrator',N'budget.create'),
(N'Administrator',N'budget.read'),
(N'Administrator',N'budget.update'),
(N'Administrator',N'catalogue.create'),
(N'Administrator',N'catalogue.delete'),
(N'Administrator',N'catalogue.read'),
(N'Administrator',N'catalogue.update'),
(N'Administrator',N'consultant.limits.update'),
(N'Administrator',N'customer.create'),
(N'Administrator',N'customer.pii.read'),
(N'Administrator',N'customer.read'),
(N'Administrator',N'customer.update'),
(N'Administrator',N'delivery.create'),
(N'Administrator',N'employee.create'),
(N'Administrator',N'employee.delete'),
(N'Administrator',N'employee.read'),
(N'Administrator',N'employee.salary.read'),
(N'Administrator',N'employee.update'),
(N'Administrator',N'expense.create'),
(N'Administrator',N'inquiry.assign'),
(N'Administrator',N'inquiry.create'),
(N'Administrator',N'inquiry.delete'),
(N'Administrator',N'inquiry.read'),
(N'Administrator',N'inquiry.update'),
(N'Administrator',N'invoice.create'),
(N'Administrator',N'invoice.read'),
(N'Administrator',N'invoice.void'),
(N'Administrator',N'item.cost.read'),
(N'Administrator',N'item.create'),
(N'Administrator',N'item.delete'),
(N'Administrator',N'item.read'),
(N'Administrator',N'item.update'),
(N'Administrator',N'ledger.read'),
(N'Administrator',N'ledger.reverse'),
(N'Administrator',N'payment.create'),
(N'Administrator',N'payment.lease_ref.read'),
(N'Administrator',N'payment.read'),
(N'Administrator',N'procurement.create'),
(N'Administrator',N'procurement.read'),
(N'Administrator',N'procurement.receive'),
(N'Administrator',N'report.approvals'),
(N'Administrator',N'report.finance'),
(N'Administrator',N'report.inventory'),
(N'Administrator',N'report.sales'),
(N'Administrator',N'report.workshop'),
(N'Administrator',N'role.create'),
(N'Administrator',N'role.delete'),
(N'Administrator',N'role.read'),
(N'Administrator',N'role.update'),
(N'Administrator',N'servicejob.create'),
(N'Administrator',N'servicejob.escalate'),
(N'Administrator',N'servicejob.issue_part'),
(N'Administrator',N'servicejob.read'),
(N'Administrator',N'servicejob.update'),
(N'Administrator',N'stock.adjust'),
(N'Administrator',N'stock.read'),
(N'Administrator',N'stock.transfer'),
(N'Administrator',N'supplier.create'),
(N'Administrator',N'supplier.delete'),
(N'Administrator',N'supplier.read'),
(N'Administrator',N'supplier.update'),
(N'Administrator',N'testdrive.create'),
(N'Administrator',N'testdrive.read'),
(N'Administrator',N'testdrive.update'),
(N'Administrator',N'tradein.create'),
(N'Administrator',N'tradein.internal_value.read'),
(N'Administrator',N'tradein.read'),
(N'Administrator',N'translog.read'),
(N'Administrator',N'user.create'),
(N'Administrator',N'user.delete'),
(N'Administrator',N'user.read'),
(N'Administrator',N'user.update'),
(N'Administrator',N'vehicle.cost.read'),
(N'Administrator',N'vehicle.create'),
(N'Administrator',N'vehicle.read'),
(N'Administrator',N'vehicle.transfer.dispatch'),
(N'Administrator',N'vehicle.transfer.receive'),
(N'Administrator',N'vehicle.transfer.request'),
(N'Administrator',N'vehicle.update'),
(N'Administrator',N'workshop.bay.update'),
(N'Administrator',N'workshop.read'),
(N'FinanceOfficer',N'alert.acknowledge'),
(N'FinanceOfficer',N'alert.read'),
(N'FinanceOfficer',N'approval.cancel'),
(N'FinanceOfficer',N'approval.decide.procurement'),
(N'FinanceOfficer',N'approval.decide.refund'),
(N'FinanceOfficer',N'approval.read'),
(N'FinanceOfficer',N'approval.request.refund'),
(N'FinanceOfficer',N'audit.read'),
(N'FinanceOfficer',N'booking.cancel'),
(N'FinanceOfficer',N'booking.read'),
(N'FinanceOfficer',N'budget.read'),
(N'FinanceOfficer',N'catalogue.read'),
(N'FinanceOfficer',N'customer.pii.read'),
(N'FinanceOfficer',N'customer.read'),
(N'FinanceOfficer',N'employee.salary.read'),
(N'FinanceOfficer',N'expense.create'),
(N'FinanceOfficer',N'invoice.create'),
(N'FinanceOfficer',N'invoice.read'),
(N'FinanceOfficer',N'invoice.void'),
(N'FinanceOfficer',N'item.cost.read'),
(N'FinanceOfficer',N'item.read'),
(N'FinanceOfficer',N'ledger.read'),
(N'FinanceOfficer',N'ledger.reverse'),
(N'FinanceOfficer',N'payment.create'),
(N'FinanceOfficer',N'payment.lease_ref.read'),
(N'FinanceOfficer',N'payment.read'),
(N'FinanceOfficer',N'procurement.read'),
(N'FinanceOfficer',N'report.approvals'),
(N'FinanceOfficer',N'report.finance'),
(N'FinanceOfficer',N'report.inventory'),
(N'FinanceOfficer',N'report.sales'),
(N'FinanceOfficer',N'servicejob.read'),
(N'FinanceOfficer',N'stock.read'),
(N'FinanceOfficer',N'supplier.read'),
(N'FinanceOfficer',N'tradein.internal_value.read'),
(N'FinanceOfficer',N'tradein.read'),
(N'FinanceOfficer',N'vehicle.cost.read'),
(N'FinanceOfficer',N'vehicle.read'),
(N'InventoryManager',N'alert.acknowledge'),
(N'InventoryManager',N'alert.read'),
(N'InventoryManager',N'approval.cancel'),
(N'InventoryManager',N'approval.decide.transfer'),
(N'InventoryManager',N'approval.read'),
(N'InventoryManager',N'approval.request.procurement'),
(N'InventoryManager',N'approval.request.transfer'),
(N'InventoryManager',N'booking.read'),
(N'InventoryManager',N'budget.read'),
(N'InventoryManager',N'catalogue.create'),
(N'InventoryManager',N'catalogue.read'),
(N'InventoryManager',N'catalogue.update'),
(N'InventoryManager',N'item.cost.read'),
(N'InventoryManager',N'item.create'),
(N'InventoryManager',N'item.read'),
(N'InventoryManager',N'item.update'),
(N'InventoryManager',N'procurement.create'),
(N'InventoryManager',N'procurement.read'),
(N'InventoryManager',N'procurement.receive'),
(N'InventoryManager',N'report.approvals'),
(N'InventoryManager',N'report.inventory'),
(N'InventoryManager',N'stock.adjust'),
(N'InventoryManager',N'stock.read'),
(N'InventoryManager',N'stock.transfer'),
(N'InventoryManager',N'supplier.create'),
(N'InventoryManager',N'supplier.read'),
(N'InventoryManager',N'supplier.update'),
(N'InventoryManager',N'tradein.internal_value.read'),
(N'InventoryManager',N'tradein.read'),
(N'InventoryManager',N'vehicle.cost.read'),
(N'InventoryManager',N'vehicle.create'),
(N'InventoryManager',N'vehicle.read'),
(N'InventoryManager',N'vehicle.transfer.dispatch'),
(N'InventoryManager',N'vehicle.transfer.receive'),
(N'InventoryManager',N'vehicle.transfer.request'),
(N'InventoryManager',N'vehicle.update'),
(N'InventoryManager',N'workshop.read'),
(N'SalesConsultant',N'alert.acknowledge'),
(N'SalesConsultant',N'alert.read'),
(N'SalesConsultant',N'approval.cancel'),
(N'SalesConsultant',N'approval.read'),
(N'SalesConsultant',N'approval.request.discount'),
(N'SalesConsultant',N'approval.request.refund'),
(N'SalesConsultant',N'approval.request.transfer'),
(N'SalesConsultant',N'booking.cancel'),
(N'SalesConsultant',N'booking.create'),
(N'SalesConsultant',N'booking.read'),
(N'SalesConsultant',N'booking.update'),
(N'SalesConsultant',N'catalogue.read'),
(N'SalesConsultant',N'customer.create'),
(N'SalesConsultant',N'customer.pii.read'),
(N'SalesConsultant',N'customer.read'),
(N'SalesConsultant',N'customer.update'),
(N'SalesConsultant',N'delivery.create'),
(N'SalesConsultant',N'inquiry.create'),
(N'SalesConsultant',N'inquiry.read'),
(N'SalesConsultant',N'inquiry.update'),
(N'SalesConsultant',N'invoice.read'),
(N'SalesConsultant',N'item.read'),
(N'SalesConsultant',N'payment.read'),
(N'SalesConsultant',N'report.sales'),
(N'SalesConsultant',N'stock.read'),
(N'SalesConsultant',N'testdrive.create'),
(N'SalesConsultant',N'testdrive.read'),
(N'SalesConsultant',N'testdrive.update'),
(N'SalesConsultant',N'tradein.create'),
(N'SalesConsultant',N'tradein.read'),
(N'SalesConsultant',N'vehicle.read'),
(N'SalesConsultant',N'vehicle.transfer.request'),
(N'WorkshopManager',N'alert.acknowledge'),
(N'WorkshopManager',N'alert.read'),
(N'WorkshopManager',N'approval.cancel'),
(N'WorkshopManager',N'approval.read'),
(N'WorkshopManager',N'budget.read'),
(N'WorkshopManager',N'catalogue.read'),
(N'WorkshopManager',N'customer.create'),
(N'WorkshopManager',N'customer.pii.read'),
(N'WorkshopManager',N'customer.read'),
(N'WorkshopManager',N'customer.update'),
(N'WorkshopManager',N'inquiry.create'),
(N'WorkshopManager',N'inquiry.read'),
(N'WorkshopManager',N'inquiry.update'),
(N'WorkshopManager',N'invoice.read'),
(N'WorkshopManager',N'item.read'),
(N'WorkshopManager',N'report.workshop'),
(N'WorkshopManager',N'servicejob.create'),
(N'WorkshopManager',N'servicejob.escalate'),
(N'WorkshopManager',N'servicejob.issue_part'),
(N'WorkshopManager',N'servicejob.read'),
(N'WorkshopManager',N'servicejob.update'),
(N'WorkshopManager',N'stock.read'),
(N'WorkshopManager',N'vehicle.read'),
(N'WorkshopManager',N'workshop.bay.update'),
(N'WorkshopManager',N'workshop.read');
SELECT 'missing' difference,* FROM (SELECT * FROM @expected EXCEPT SELECT r.role_name,p.code FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id JOIN dbo.Permission p ON p.permission_id=rp.permission_id) d;
SELECT 'extra' difference,* FROM (SELECT r.role_name,p.code FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id JOIN dbo.Permission p ON p.permission_id=rp.permission_id EXCEPT SELECT * FROM @expected) d;
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
DECLARE @plain nvarchar(100)=N'12345-1234567-1', @enc varbinary(256);
SET @enc=EncryptByKey(Key_GUID('SymKeyScms'),@plain);
SELECT CASE WHEN @enc IS NOT NULL AND CONVERT(nvarchar(100),DecryptByKey(@enc))=@plain THEN 'PASS' ELSE 'FAIL' END encryption_roundtrip,
CASE WHEN dbo.fn_HashText(@plain)=dbo.fn_HashText(N'12345-1234567-1') AND dbo.fn_HashText(@plain)<>dbo.fn_HashText(N'other') THEN 'PASS' ELSE 'FAIL' END hash_equality,
CASE WHEN @enc<>CONVERT(varbinary(256),@plain) THEN 'PASS' ELSE 'FAIL' END ciphertext_differs;
CLOSE SYMMETRIC KEY SymKeyScms;
GO
EXECUTE AS USER=N'test_admin';
SELECT USER_NAME() test_user, HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT') allowed_catalogue_read, HAS_PERMS_BY_NAME('dbo.Customer','OBJECT','SELECT') forbidden_customer_read, HAS_PERMS_BY_NAME('dbo.Vehicle','OBJECT','SELECT','purchase_cost','COLUMN') forbidden_cost_read;
BEGIN TRY SELECT TOP (1) name FROM dbo.Make; PRINT 'Allowed catalogue SELECT succeeded'; END TRY BEGIN CATCH PRINT ERROR_MESSAGE(); END CATCH;
BEGIN TRY SELECT TOP (1) first_name FROM dbo.Customer; PRINT 'FAIL: customer access allowed'; END TRY BEGIN CATCH SELECT ERROR_NUMBER() denied_error,ERROR_MESSAGE() denied_message; END CATCH;
REVERT;
GO
EXECUTE AS USER=N'test_consultant';
SELECT USER_NAME() test_user, HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT') allowed_catalogue_read, HAS_PERMS_BY_NAME('dbo.Customer','OBJECT','SELECT') forbidden_customer_read, HAS_PERMS_BY_NAME('dbo.Vehicle','OBJECT','SELECT','purchase_cost','COLUMN') forbidden_cost_read;
BEGIN TRY SELECT TOP (1) name FROM dbo.Make; PRINT 'Allowed catalogue SELECT succeeded'; END TRY BEGIN CATCH PRINT ERROR_MESSAGE(); END CATCH;
BEGIN TRY SELECT TOP (1) first_name FROM dbo.Customer; PRINT 'FAIL: customer access allowed'; END TRY BEGIN CATCH SELECT ERROR_NUMBER() denied_error,ERROR_MESSAGE() denied_message; END CATCH;
REVERT;
GO
EXECUTE AS USER=N'test_workshop';
SELECT USER_NAME() test_user, HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT') allowed_catalogue_read, HAS_PERMS_BY_NAME('dbo.Customer','OBJECT','SELECT') forbidden_customer_read, HAS_PERMS_BY_NAME('dbo.Vehicle','OBJECT','SELECT','purchase_cost','COLUMN') forbidden_cost_read;
BEGIN TRY SELECT TOP (1) name FROM dbo.Make; PRINT 'Allowed catalogue SELECT succeeded'; END TRY BEGIN CATCH PRINT ERROR_MESSAGE(); END CATCH;
BEGIN TRY SELECT TOP (1) first_name FROM dbo.Customer; PRINT 'FAIL: customer access allowed'; END TRY BEGIN CATCH SELECT ERROR_NUMBER() denied_error,ERROR_MESSAGE() denied_message; END CATCH;
REVERT;
GO
EXECUTE AS USER=N'test_inventory';
SELECT USER_NAME() test_user, HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT') allowed_catalogue_read, HAS_PERMS_BY_NAME('dbo.Customer','OBJECT','SELECT') forbidden_customer_read, HAS_PERMS_BY_NAME('dbo.Vehicle','OBJECT','SELECT','purchase_cost','COLUMN') forbidden_cost_read;
BEGIN TRY SELECT TOP (1) name FROM dbo.Make; PRINT 'Allowed catalogue SELECT succeeded'; END TRY BEGIN CATCH PRINT ERROR_MESSAGE(); END CATCH;
BEGIN TRY SELECT TOP (1) first_name FROM dbo.Customer; PRINT 'FAIL: customer access allowed'; END TRY BEGIN CATCH SELECT ERROR_NUMBER() denied_error,ERROR_MESSAGE() denied_message; END CATCH;
REVERT;
GO
EXECUTE AS USER=N'test_finance';
SELECT USER_NAME() test_user, HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT') allowed_catalogue_read, HAS_PERMS_BY_NAME('dbo.Customer','OBJECT','SELECT') forbidden_customer_read, HAS_PERMS_BY_NAME('dbo.Vehicle','OBJECT','SELECT','purchase_cost','COLUMN') forbidden_cost_read;
BEGIN TRY SELECT TOP (1) name FROM dbo.Make; PRINT 'Allowed catalogue SELECT succeeded'; END TRY BEGIN CATCH PRINT ERROR_MESSAGE(); END CATCH;
BEGIN TRY SELECT TOP (1) first_name FROM dbo.Customer; PRINT 'FAIL: customer access allowed'; END TRY BEGIN CATCH SELECT ERROR_NUMBER() denied_error,ERROR_MESSAGE() denied_message; END CATCH;
REVERT;
GO
