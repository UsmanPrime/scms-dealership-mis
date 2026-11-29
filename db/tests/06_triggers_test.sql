USE ScmsDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ARITHABORT ON;

DECLARE @tag varchar(8)=LEFT(REPLACE(CONVERT(varchar(36),NEWID()),'-',''),8),
        @actor int,@customer int,@variant int,@branch int,@workshop int,@customer_vehicle int,
        @now datetime2(3)=SYSUTCDATETIME(),@audit_key bigint,@event_key bigint;
DECLARE @items TABLE(item_id int PRIMARY KEY);
DECLARE @vehicles TABLE(vehicle_id int PRIMARY KEY);
DECLARE @leads TABLE(inquiry_id bigint PRIMARY KEY);
DECLARE @jobs TABLE(service_job_id int PRIMARY KEY);
DECLARE @invoices TABLE(invoice_id int PRIMARY KEY);
DECLARE @payments TABLE(payment_id int PRIMARY KEY);

SELECT TOP (1) @actor=u.app_user_id
FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
WHERE r.role_name='Administrator' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT TOP (1) @customer=customer_id FROM dbo.Customer ORDER BY customer_id;
SELECT TOP (1) @variant=variant_id FROM dbo.Variant WHERE is_popular=1 AND min_branch_stock=2 ORDER BY variant_id;
INSERT @items SELECT TOP (2) item_id FROM dbo.InventoryItem ORDER BY item_id;
IF @actor IS NULL OR @customer IS NULL OR @variant IS NULL OR (SELECT COUNT(*) FROM @items)<>2
    THROW 50034,'Load the sample-data prerequisites before running the trigger tests.',1;
IF EXISTS (SELECT 1 FROM dbo.Branch WHERE branch_code='PFT-97')
    THROW 50034,'The trigger test branch code is already in use.',1;

EXEC sys.sp_set_session_context N'app_user_id',@actor;
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Branch(branch_code,name,street,city,opened_on)
    VALUES ('PFT-97','Phase 7 fixture','Test Street','Phase 7 Test City',CONVERT(date,@now));
    SET @branch=SCOPE_IDENTITY();
    INSERT dbo.Workshop(branch_id,name) VALUES (@branch,'Phase 7 fixture workshop');
    SET @workshop=SCOPE_IDENTITY();
    INSERT dbo.ServiceBay(workshop_id,bay_no) VALUES (@workshop,1),(@workshop,2),(@workshop,3),(@workshop,4);
    DELETE dbo.ServiceBay WHERE workshop_id=@workshop AND bay_no IN (3,4);
    IF (SELECT COUNT(*) FROM dbo.EventOutbox WHERE branch_id=@branch AND event_type='BayStatusChanged'
        AND JSON_VALUE(payload,'$.operation')='DELETE')<>2
        THROW 50034,'Expected two bay delete events.',1;

    INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
    OUTPUT inserted.vehicle_id INTO @vehicles
    SELECT CONCAT('P7V',@tag,n),CONCAT('P7E',@tag,n),@variant,'White',2026,@branch,100000,CONVERT(date,@now)
    FROM (VALUES (1),(2)) x(n);
    UPDATE v SET status='Reserved' FROM dbo.Vehicle v JOIN @vehicles x ON x.vehicle_id=v.vehicle_id;
    IF (SELECT COUNT(*) FROM dbo.SystemAlert WHERE branch_id=@branch AND variant_id=@variant
        AND alert_type='LowVehicleStock' AND acknowledged_at IS NULL)<>1
        THROW 50034,'Two reservations should raise one vehicle stock alert.',1;
    UPDATE v SET status='Available' FROM dbo.Vehicle v JOIN @vehicles x ON x.vehicle_id=v.vehicle_id;
    IF NOT EXISTS (SELECT 1 FROM dbo.SystemAlert WHERE branch_id=@branch AND variant_id=@variant
                   AND alert_type='LowVehicleStock' AND acknowledged_at IS NOT NULL)
        THROW 50034,'Vehicle restock should acknowledge the alert.',1;

    INSERT dbo.Inquiry(customer_id,preferred_branch_id,inquiry_type,channel)
    OUTPUT inserted.inquiry_id INTO @leads
    SELECT @customer,@branch,'Service','WalkIn' FROM (VALUES (1),(2)) x(n);
    UPDATE q SET status='Contacted' FROM dbo.Inquiry q JOIN @leads x ON x.inquiry_id=q.inquiry_id;

    SELECT @event_key=MAX(event_id) FROM dbo.EventOutbox WHERE branch_id=@branch;
    UPDATE v SET status=status FROM dbo.Vehicle v JOIN @vehicles x ON x.vehicle_id=v.vehicle_id;
    UPDATE dbo.Vehicle SET status='Delivered' WHERE vehicle_id=-1;
    UPDATE q SET status=status FROM dbo.Inquiry q JOIN @leads x ON x.inquiry_id=q.inquiry_id;
    IF (SELECT COUNT(*) FROM dbo.VehicleStatusHistory h JOIN @vehicles x ON x.vehicle_id=h.vehicle_id
        WHERE h.changed_by_user_id=@actor)<>6
       OR (SELECT COUNT(*) FROM dbo.InquiryStatusHistory h JOIN @leads x ON x.inquiry_id=h.inquiry_id
           WHERE h.changed_by_user_id=@actor)<>4
       OR EXISTS (SELECT 1 FROM dbo.Inquiry q JOIN @leads x ON x.inquiry_id=q.inquiry_id WHERE first_contact_at IS NULL)
       OR EXISTS (SELECT 1 FROM dbo.EventOutbox WHERE branch_id=@branch AND event_id>@event_key)
        THROW 50034,'Status history, actor, first contact or no-op behavior is incorrect.',1;

    INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,reorder_level)
    SELECT @branch,item_id,10,3 FROM @items;
    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity)
    SELECT item_id,@branch,'Reserve',3 FROM @items;
    IF (SELECT COUNT(*) FROM dbo.BranchStock WHERE branch_id=@branch AND qty_on_hand=10 AND qty_reserved=3)<>2
        THROW 50034,'Reserving parts should only change the reserved quantity.',1;
    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity)
    SELECT item_id,@branch,'Release',3 FROM @items;
    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,remarks)
    SELECT i.item_id,@branch,'Adjustment',v.quantity,N'Phase 7 fixture'
    FROM @items i CROSS JOIN (VALUES (-4),(-4)) v(quantity);
    IF (SELECT COUNT(*) FROM dbo.BranchStock WHERE branch_id=@branch AND qty_on_hand=2)<>2
       OR (SELECT COUNT(*) FROM dbo.SystemAlert WHERE branch_id=@branch AND alert_type='LowStock' AND acknowledged_at IS NULL)<>2
        THROW 50034,'Multi-row movements or low-stock alerts are incorrect.',1;

    EXEC sys.sp_set_session_context N'app_user_id',NULL;
    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,remarks)
    SELECT item_id,@branch,'Adjustment',8,N'Phase 7 test restock' FROM @items;
    IF (SELECT COUNT(*) FROM dbo.SystemAlert WHERE branch_id=@branch AND alert_type='LowStock'
        AND acknowledged_at IS NOT NULL AND acknowledged_by_user_id IS NULL)<>2
        THROW 50034,'Automatic restock did not acknowledge both alerts.',1;

    -- Model an open alert carried over from older data.
    INSERT dbo.SystemAlert(alert_type,branch_id,item_id,message)
    SELECT 'LowStock',@branch,item_id,N'Fixture alert' FROM @items;
    SELECT @event_key=MAX(event_id) FROM dbo.EventOutbox WHERE branch_id=@branch;
    UPDATE dbo.BranchStock SET qty_on_hand=qty_on_hand WHERE branch_id=@branch;
    IF (SELECT COUNT(*) FROM dbo.SystemAlert WHERE branch_id=@branch AND alert_type='LowStock'
        AND acknowledged_at IS NULL)<>2
       OR EXISTS (SELECT 1 FROM dbo.EventOutbox WHERE branch_id=@branch AND event_id>@event_key)
        THROW 50034,'An unchanged stock update must preserve alerts and outbox.',1;

    DELETE dbo.BranchStock WHERE branch_id=@branch;
    IF (SELECT COUNT(*) FROM dbo.EventOutbox WHERE branch_id=@branch AND event_type='StockChanged'
        AND JSON_VALUE(payload,'$.operation')='DELETE')<>2
        THROW 50034,'Expected two stock delete events.',1;

    EXEC sys.sp_set_session_context N'app_user_id',@actor;
    INSERT dbo.CustomerVehicle(customer_id,variant_id,registration_no)
    VALUES (@customer,@variant,CONCAT('P7-',@tag));
    SET @customer_vehicle=SCOPE_IDENTITY();
    INSERT dbo.ServiceJob(job_no,customer_vehicle_id,workshop_id,bay_no,job_type,status,complaint,odometer_km,
                          opened_at,promised_at,started_at)
    OUTPUT inserted.service_job_id INTO @jobs
    SELECT CONCAT('JC-P7-',@tag,bay_no),@customer_vehicle,@workshop,bay_no,'Repair','InProgress',N'Fixture',1,
           @now,DATEADD(day,1,@now),@now
    FROM dbo.ServiceBay WHERE workshop_id=@workshop;
    IF (SELECT COUNT(*) FROM dbo.ServiceBay WHERE workshop_id=@workshop AND bay_status='Occupied')<>2
        THROW 50034,'Both job inserts should occupy a bay.',1;
    UPDATE dbo.ServiceJob SET status='Completed',completed_at=SYSUTCDATETIME() WHERE workshop_id=@workshop;
    IF (SELECT COUNT(*) FROM dbo.ServiceBay WHERE workshop_id=@workshop AND bay_status='Free')<>2
        THROW 50034,'Both completed jobs should release their bays.',1;

    INSERT dbo.Invoice(invoice_no,service_job_id,branch_id,issued_by_user_id,total_amount)
    OUTPUT inserted.invoice_id INTO @invoices
    SELECT CONCAT('INV-P7-',@tag,ROW_NUMBER() OVER (ORDER BY j.service_job_id)),j.service_job_id,@branch,@actor,100 FROM @jobs j;
    DELETE f FROM dbo.Invoice f JOIN @invoices x ON x.invoice_id=f.invoice_id;
    IF (SELECT COUNT(*) FROM dbo.AuditLog a JOIN @invoices x ON a.key_value=CONVERT(varchar(100),x.invoice_id)
        WHERE a.table_name='Invoice' AND a.operation='DELETE' AND a.new_values IS NULL
          AND ISJSON(a.old_values)=1 AND a.app_user_id=@actor)<>2
        THROW 50034,'Multi-row invoice deletes should retain their before values.',1;
    DELETE @invoices;
    INSERT dbo.Invoice(invoice_no,service_job_id,branch_id,issued_by_user_id,total_amount)
    OUTPUT inserted.invoice_id INTO @invoices
    SELECT CONCAT('INV-P7B-',@tag,ROW_NUMBER() OVER (ORDER BY j.service_job_id)),j.service_job_id,@branch,@actor,100 FROM @jobs j;

    INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,received_by_user_id,instrument_ref)
    OUTPUT inserted.payment_id INTO @payments
    SELECT CONCAT('RCP-P7-',@tag,ROW_NUMBER() OVER (ORDER BY x.invoice_id)),x.invoice_id,'ServiceBill','Card',100,@actor,'MASK-ME'
    FROM @invoices x;
    UPDATE p SET method='BankTransfer' FROM dbo.Payment p JOIN @payments x ON x.payment_id=p.payment_id;
    UPDATE p SET method=method FROM dbo.Payment p JOIN @payments x ON x.payment_id=p.payment_id;
    IF (SELECT COUNT(*) FROM dbo.FinancialTransaction f JOIN @payments x ON x.payment_id=f.payment_id
        WHERE f.branch_id=@branch AND f.category='Sale' AND f.sub_category='ServiceBilling' AND f.amount=100)<>2
       OR (SELECT COUNT(*) FROM dbo.AuditLog a JOIN @payments x ON a.key_value=CONVERT(varchar(100),x.payment_id)
           WHERE a.table_name='Payment' AND a.operation='UPDATE' AND a.app_user_id=@actor
             AND JSON_VALUE(a.old_values,'$.method')='Card' AND JSON_VALUE(a.new_values,'$.method')='BankTransfer')<>2
       OR EXISTS (SELECT 1 FROM dbo.AuditLog a JOIN @payments x ON a.key_value=CONVERT(varchar(100),x.payment_id)
                  WHERE a.table_name='Payment' AND (a.new_values LIKE '%MASK-ME%' OR a.old_values LIKE '%MASK-ME%'))
        THROW 50034,'Payment ledger count, before and after values or redaction is incorrect.',1;

    SELECT @event_key=MAX(event_id) FROM dbo.EventOutbox WHERE branch_id=@branch;
    SELECT @audit_key=MAX(a.audit_id)
    FROM dbo.AuditLog a JOIN @payments x ON a.key_value=CONVERT(varchar(100),x.payment_id)
    WHERE a.table_name='Payment';
    PRINT 'PASS multi-row insert, update and delete, no-ops, histories, stock, bays, ledger and audit.';
    UPDATE v SET status='Delivered' FROM dbo.Vehicle v JOIN @vehicles x ON x.vehicle_id=v.vehicle_id;
    THROW 50034,'Expected the invalid status transition to fail.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF ERROR_NUMBER()<>50026 THROW;
    IF EXISTS (SELECT 1 FROM dbo.Branch WHERE branch_id=@branch)
       OR EXISTS (SELECT 1 FROM dbo.EventOutbox WHERE event_id=@event_key)
       OR EXISTS (SELECT 1 FROM dbo.AuditLog WHERE audit_id=@audit_key)
       OR EXISTS (SELECT 1 FROM dbo.FinancialTransaction WHERE branch_id=@branch)
        THROW 50034,'Rollback left fixture, audit, outbox or ledger rows.',1;
    PRINT 'PASS invalid status transition and rollback of base and trigger rows.';
END CATCH;

BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Branch(branch_code,name,street,city,opened_on)
    VALUES ('PFT-97','Phase 7 fixture','Test Street','Phase 7 Test City',CONVERT(date,@now));
    SET @branch=SCOPE_IDENTITY();
    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,remarks)
    SELECT item_id,@branch,'Adjustment',-1,N'Phase 7 expected rejection' FROM @items;
    THROW 50034,'Expected combined shortage rejection.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF ERROR_NUMBER()<>50030 THROW;
    PRINT 'PASS multi-row negative stock is rejected.';
END CATCH;

BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Branch(branch_code,name,street,city,opened_on)
    VALUES ('PFT-97','Phase 7 fixture','Test Street','Phase 7 Test City',CONVERT(date,@now));
    SET @branch=SCOPE_IDENTITY();
    INSERT dbo.BranchBudget(branch_id,budget_month,budget_category,amount,set_by_user_id)
    VALUES (@branch,CONVERT(date,DATETRUNC(month,DATEADD(hour,5,@now))),'Other',100,@actor);
    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,description)
    VALUES (@branch,@now,'Expense','Other','Out',40,N'Fixture'),(@branch,@now,'Expense','Other','Out',50,N'Fixture');
    IF (SELECT COUNT(*) FROM dbo.SystemAlert WHERE branch_id=@branch AND alert_type='BudgetWarning')<>1
        THROW 50034,'Crossing 90 percent should create one budget warning.',1;
    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,description)
    VALUES (@branch,@now,'Expense','Other','Out',6,N'Fixture'),(@branch,@now,'Expense','Other','Out',5,N'Fixture');
    THROW 50034,'Expected the batch to exceed the budget.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF ERROR_NUMBER()<>50021 THROW;
    PRINT 'PASS combined expenses cannot exceed the monthly budget.';
END CATCH;

BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Branch(branch_code,name,street,city,opened_on)
    VALUES ('PFT-97','Phase 7 fixture','Test Street','Phase 7 Test City',CONVERT(date,@now));
    SET @branch=SCOPE_IDENTITY();
    INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,description)
    VALUES (@branch,'Sale','PartsSale','In',1,N'Fixture'),(@branch,'Sale','PartsSale','In',2,N'Fixture');
    DELETE dbo.FinancialTransaction WHERE branch_id=@branch;
    THROW 50034,'Expected append-only ledger rejection.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF ERROR_NUMBER()<>50033 THROW;
    PRINT 'PASS ledger rejects multi-row deletes.';
END CATCH;

EXECUTE AS USER='test_finance';
BEGIN TRY
    UPDATE dbo.Payment SET amount=0 WHERE payment_id=-1;
    REVERT;
    THROW 50034,'The finance role unexpectedly has direct payment writes.',1;
END TRY
BEGIN CATCH
    IF USER_NAME()='test_finance' REVERT;
    IF ERROR_NUMBER()<>229 THROW;
    PRINT 'PASS direct payment writes are denied.';
END CATCH;
EXEC sys.sp_set_session_context N'app_user_id',NULL;
GO
