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
SET XACT_ABORT OFF;
BEGIN TRAN;
INSERT dbo.InventoryItem(sku,name,item_type,unit_of_measure,unit_cost,unit_price,default_reorder_level) VALUES ('TEST-P3-ROLLBACK','Test part','Part','Piece',100,150,0);
DECLARE @item int=SCOPE_IDENTITY();
INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,qty_reserved,reorder_level) SELECT TOP (1) branch_id,@item,1,0,0 FROM dbo.Branch;

BEGIN TRY
DECLARE @branch int=(SELECT MIN(branch_id) FROM dbo.Branch), @variant int=(SELECT MIN(variant_id) FROM dbo.Variant);
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
INSERT dbo.Employee(employee_no,first_name,last_name,cnic_enc,cnic_hash,email,job_title,branch_id,hire_date)
VALUES ('EMP-99999',N'Test',N'Only',EncryptByKey(Key_GUID('SymKeyScms'),N'99999-9999999-9'),dbo.fn_HashText(N'99999-9999999-9'),'phase3-test@example.invalid','SalesConsultant',@branch,'20200101');
CLOSE SYMMETRIC KEY SymKeyScms;
DECLARE @employee int=SCOPE_IDENTITY();
INSERT dbo.SalesConsultant(employee_id,specialization) VALUES (@employee,'NewCars');
INSERT dbo.AppUser(username,password_hash,employee_id,role_id) SELECT 'phase3_test', '$2b$'+REPLICATE('x',56),@employee,role_id FROM dbo.Role WHERE role_name='Administrator';
DECLARE @user int=SCOPE_IDENTITY();
INSERT dbo.Customer(first_name,last_name,city) VALUES (N'Test',N'Only','Islamabad');
DECLARE @customer int=SCOPE_IDENTITY();
INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
VALUES ('P3TEST12345678901','P3TESTENGINE',@variant,'White',2026,@branch,100,'20260101');
DECLARE @vehicle int=SCOPE_IDENTITY();
INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel) VALUES (@customer,@branch,@variant,'Purchase','WalkIn');
DECLARE @inquiry bigint=SCOPE_IDENTITY();
INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode)
VALUES ('BK-2026-999991',@inquiry,@vehicle,@employee,@branch,100,100,'Cash');
DECLARE @booking int=SCOPE_IDENTITY();
INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel) VALUES (@customer,@branch,@variant,'Purchase','WalkIn');
DECLARE @inquiry2 bigint=SCOPE_IDENTITY();
UPDATE dbo.Branch SET manager_employee_id=@employee WHERE branch_id=@branch;
INSERT dbo.Invoice(invoice_no,booking_id,branch_id,issued_by_user_id) VALUES ('INV-2026-999991',@booking,@branch,@user);
DECLARE @invoice int=SCOPE_IDENTITY();
INSERT dbo.CustomerVehicle(customer_id,vehicle_id) VALUES (@customer,@vehicle);
DECLARE @cv int=SCOPE_IDENTITY(), @workshop int=(SELECT MIN(workshop_id) FROM dbo.Workshop);
INSERT dbo.ServiceJob(job_no,customer_vehicle_id,workshop_id,job_type,complaint,odometer_km,promised_at)
VALUES ('JC-2026-999991',@cv,@workshop,'Repair',N'Test',1,DATEADD(day,1,SYSUTCDATETIME()));
DECLARE @job int=SCOPE_IDENTITY();
INSERT dbo.Part(item_id,part_no,category) VALUES (@item,'P3TESTPART','Engine');
INSERT dbo.ServiceJobPart(service_job_id,item_id,qty_issued,unit_price) VALUES (@job,@item,1,10);
END TRY BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;

DECLARE @passed int=0,@failed int=0;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Role SET role_name='Unknown' WHERE role_name='Administrator';
SET @failed+=1; PRINT N'FAIL Invalid role domain: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Role_role_name%' BEGIN SET @passed+=1; PRINT N'PASS Invalid role domain'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid role domain: wrong error'; END;
SELECT 547 expected_error, N'CK_Role_role_name' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Permission SET crud_type='X' WHERE code='alert.read';
SET @failed+=1; PRINT N'FAIL Invalid CRUD letter: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Permission_crud_type%' BEGIN SET @passed+=1; PRINT N'PASS Invalid CRUD letter'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid CRUD letter: wrong error'; END;
SELECT 547 expected_error, N'CK_Permission_crud_type' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
INSERT dbo.Permission(code,module,crud_type,description) SELECT code,module,crud_type,description FROM dbo.Permission WHERE code='alert.read';
SET @failed+=1; PRINT N'FAIL Duplicate permission code: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=2627 AND ERROR_MESSAGE() LIKE '%UQ_Permission_code%' BEGIN SET @passed+=1; PRINT N'PASS Duplicate permission code'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Duplicate permission code: wrong error'; END;
SELECT 2627 expected_error, N'UQ_Permission_code' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
INSERT dbo.Branch(branch_code,name,street,city,opened_on) SELECT branch_code,name,street,city,opened_on FROM dbo.Branch WHERE branch_code='ISB-01';
SET @failed+=1; PRINT N'FAIL Duplicate branch natural key: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=2627 AND ERROR_MESSAGE() LIKE '%UQ_Branch_branch_code%' BEGIN SET @passed+=1; PRINT N'PASS Duplicate branch natural key'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Duplicate branch natural key: wrong error'; END;
SELECT 2627 expected_error, N'UQ_Branch_branch_code' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Branch SET branch_type='Other' WHERE branch_code='ISB-01';
SET @failed+=1; PRINT N'FAIL Invalid branch type: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Branch_branch_type%' BEGIN SET @passed+=1; PRINT N'PASS Invalid branch type'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid branch type: wrong error'; END;
SELECT 547 expected_error, N'CK_Branch_branch_type' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Variant SET list_price=-1;
SET @failed+=1; PRINT N'FAIL Negative variant price: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Variant_list_price%' BEGIN SET @passed+=1; PRINT N'PASS Negative variant price'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Negative variant price: wrong error'; END;
SELECT 547 expected_error, N'CK_Variant_list_price' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Variant SET fuel_type='Water';
SET @failed+=1; PRINT N'FAIL Invalid variant fuel: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Variant_fuel_type%' BEGIN SET @passed+=1; PRINT N'PASS Invalid variant fuel'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid variant fuel: wrong error'; END;
SELECT 547 expected_error, N'CK_Variant_fuel_type' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Variant SET model_id=-1;
SET @failed+=1; PRINT N'FAIL Invalid model FK: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%FK_Variant_VehicleModel%' BEGIN SET @passed+=1; PRINT N'PASS Invalid model FK'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid model FK: wrong error'; END;
SELECT 547 expected_error, N'FK_Variant_VehicleModel' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Variant SET engine_cc=1;
SET @failed+=1; PRINT N'FAIL Invalid engine capacity: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Variant_engine_cc%' BEGIN SET @passed+=1; PRINT N'PASS Invalid engine capacity'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid engine capacity: wrong error'; END;
SELECT 547 expected_error, N'CK_Variant_engine_cc' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Workshop SET closing_time='08:00';
SET @failed+=1; PRINT N'FAIL Invalid workshop hours: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_Workshop_closing_time%' BEGIN SET @passed+=1; PRINT N'PASS Invalid workshop hours'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid workshop hours: wrong error'; END;
SELECT 547 expected_error, N'CK_Workshop_closing_time' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.ServiceBay SET bay_status='Invalid';
SET @failed+=1; PRINT N'FAIL Invalid bay status: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_ServiceBay_bay_status%' BEGIN SET @passed+=1; PRINT N'PASS Invalid bay status'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Invalid bay status: wrong error'; END;
SELECT 547 expected_error, N'CK_ServiceBay_bay_status' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.ApprovalPolicy SET threshold_amount=-1;
SET @failed+=1; PRINT N'FAIL Negative approval threshold: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_ApprovalPolicy_threshold_amount%' BEGIN SET @passed+=1; PRINT N'PASS Negative approval threshold'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Negative approval threshold: wrong error'; END;
SELECT 547 expected_error, N'CK_ApprovalPolicy_threshold_amount' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.BranchStock SET qty_on_hand=-1;
SET @failed+=1; PRINT N'FAIL Negative on hand stock: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_BranchStock_qty_on_hand%' BEGIN SET @passed+=1; PRINT N'PASS Negative on hand stock'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Negative on hand stock: wrong error'; END;
SELECT 547 expected_error, N'CK_BranchStock_qty_on_hand' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.BranchStock SET qty_reserved=2;
SET @failed+=1; PRINT N'FAIL Reserved exceeds on hand: operation accepted';
END TRY
BEGIN CATCH
IF ERROR_NUMBER()=547 AND ERROR_MESSAGE() LIKE '%CK_BranchStock_qty_on_hand%' BEGIN SET @passed+=1; PRINT N'PASS Reserved exceeds on hand'; END ELSE BEGIN SET @failed+=1; PRINT N'FAIL Reserved exceeds on hand: wrong error'; END;
SELECT 547 expected_error, N'CK_BranchStock_qty_on_hand' expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at) VALUES ('P3TEST12345678901','P3OTHERENGINE',@variant,'White',2026,@branch,100,'20260101');
SET @failed+=1; PRINT 'FAIL Duplicate chassis: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=2627 AND CHARINDEX('UQ_Vehicle_chassis_no',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Duplicate chassis'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Duplicate chassis: wrong constraint'; END;
SELECT 'UQ_Vehicle_chassis_no' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode) VALUES ('BK-2026-999992',@inquiry2,@vehicle,@employee,@branch,100,100,'Cash');
SET @failed+=1; PRINT 'FAIL Second active booking: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=2601 AND CHARINDEX('UX_Booking_ActiveVehicle',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Second active booking'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Second active booking: wrong constraint'; END;
SELECT 'UX_Booking_ActiveVehicle' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Branch SET manager_employee_id=@employee WHERE branch_id=(SELECT MAX(branch_id) FROM dbo.Branch);
SET @failed+=1; PRINT 'FAIL Duplicate nonnull manager: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=2601 AND CHARINDEX('UX_Branch_manager_employee_id',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Duplicate nonnull manager'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Duplicate nonnull manager: wrong constraint'; END;
SELECT 'UX_Branch_manager_employee_id' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.ServiceJobPart SET qty_consumed=-1 WHERE service_job_id=@job;
SET @failed+=1; PRINT 'FAIL Negative consumed quantity: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=547 AND CHARINDEX('CK_ServiceJobPart_qty_consumed',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Negative consumed quantity'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Negative consumed quantity: wrong constraint'; END;
SELECT 'CK_ServiceJobPart_qty_consumed' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.ServiceJobPart SET qty_consumed=2 WHERE service_job_id=@job;
SET @failed+=1; PRINT 'FAIL Consumed exceeds issued: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=547 AND CHARINDEX('CK_ServiceJobPart_qty_consumed',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Consumed exceeds issued'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Consumed exceeds issued: wrong constraint'; END;
SELECT 'CK_ServiceJobPart_qty_consumed' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Invoice SET booking_id=NULL WHERE invoice_id=@invoice;
SET @failed+=1; PRINT 'FAIL Invalid invoice source: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=547 AND CHARINDEX('CK_Invoice_conditional',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Invalid invoice source'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Invalid invoice source: wrong constraint'; END;
SELECT 'CK_Invoice_conditional' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,quantity,unit_price) VALUES (@invoice,1,'Discount',N'Test',1,10);
SET @failed+=1; PRINT 'FAIL Wrong discount sign: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=547 AND CHARINDEX('CK_InvoiceLine_conditional',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Wrong discount sign'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Wrong discount sign: wrong constraint'; END;
SELECT 'CK_InvoiceLine_conditional' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
INSERT dbo.ServiceBay(workshop_id,bay_no) SELECT @workshop,MIN(bay_no) FROM dbo.ServiceBay WHERE workshop_id=@workshop;
SET @failed+=1; PRINT 'FAIL Duplicate composite bay key: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=2627 AND CHARINDEX('PK_ServiceBay',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Duplicate composite bay key'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Duplicate composite bay key: wrong constraint'; END;
SELECT 'PK_ServiceBay' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.ServiceJob SET bay_no=250 WHERE service_job_id=@job;
SET @failed+=1; PRINT 'FAIL Missing composite bay reference: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=547 AND CHARINDEX('FK_ServiceJob_ServiceBay',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Missing composite bay reference'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Missing composite bay reference: wrong constraint'; END;
SELECT 'FK_ServiceJob_ServiceBay' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
SAVE TRAN test_case;
BEGIN TRY
UPDATE dbo.Employee SET cnic_hash=REPLICATE('Z',64) WHERE employee_id=@employee;
SET @failed+=1; PRINT 'FAIL Malformed hash: accepted';
END TRY BEGIN CATCH
IF ERROR_NUMBER()=547 AND CHARINDEX('CK_Employee_cnic_hash_hex',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS Malformed hash'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL Malformed hash: wrong constraint'; END;
SELECT 'CK_Employee_cnic_hash_hex' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;
END CATCH;
ROLLBACK TRAN test_case;
ROLLBACK;
SELECT 24 attempted,@passed passed,@failed failed;
SELECT COUNT(*) remaining_test_rows FROM dbo.InventoryItem WHERE sku='TEST-P3-ROLLBACK';
IF @failed>0 THROW 50002, 'Phase 3 constraint test failure.', 1;
GO
