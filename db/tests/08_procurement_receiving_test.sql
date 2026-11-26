
IF DB_NAME()<>N'ScmsDB_ReceiptTest'
    THROW 50012,'Use the separately approved disposable test database.',1;
GO
DROP PROCEDURE IF EXISTS #ExpectReceiptError;
GO
CREATE PROCEDURE #ExpectReceiptError
    @order int, @line int, @qty int, @expected int, @number int
AS
BEGIN
    IF DB_NAME()<>N'ScmsDB_ReceiptTest' THROW 50012,'Unexpected database.',1;
    BEGIN TRY
        EXEC dbo.usp_ReceiveProcurement @order,@line,@qty,@expected;
        THROW 50024,'Receipt unexpectedly succeeded.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>@number THROW;
    END CATCH;
END;
GO
IF DB_NAME()<>N'ScmsDB_ReceiptTest'
    THROW 50012,'Use the separately approved disposable test database.',1;
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @tag varchar(8)=LEFT(REPLACE(CONVERT(varchar(36),NEWID()),'-',''),8),
        @admin int,@finance int,@inventory int,@branch int,@no_budget_branch int,@supplier int,@item int,@part int,
        @order int,@rejected int,@unapproved int,@cancelled int,@rollback int,@vehicle_order int,@race int,@invalid_item int,@multi int,
        @approval int,@variant int,@before int,@log_start bigint,@conflict int,
        @po varchar(20),@now datetime2(3)=SYSUTCDATETIME(),@month date,@empty_code varchar(6),
        @vin varchar(17),@engine varchar(20),@threshold decimal(14,2);
SELECT @inventory=u.app_user_id,@branch=e.branch_id FROM dbo.AppUser u
JOIN dbo.Employee e ON e.employee_id=u.employee_id WHERE u.username='demo.inventory' AND u.is_active=1;
SELECT @admin=app_user_id FROM dbo.AppUser WHERE username='demo.admin' AND is_active=1;
SELECT @finance=app_user_id FROM dbo.AppUser WHERE username='demo.finance' AND is_active=1;
SELECT @item=item_id FROM dbo.InventoryItem WHERE sku='DEMO-MATS' AND is_active=1;
SELECT @part=item_id FROM dbo.InventoryItem WHERE sku='DEMO-FILTER' AND is_active=1;
SELECT TOP(1) @supplier=supplier_id FROM dbo.Supplier
WHERE is_active=1 AND supplier_type IN ('PartsDistributor','AccessoryVendor','Manufacturer') ORDER BY supplier_id;
SELECT TOP(1) @variant=variant_id FROM dbo.Variant WHERE is_active=1 ORDER BY variant_id;
SELECT @threshold=threshold_amount FROM dbo.ApprovalPolicy WHERE request_type='Procurement' AND is_active=1;
IF @admin IS NULL OR @finance IS NULL OR @inventory IS NULL OR @item IS NULL OR @part IS NULL OR @supplier IS NULL OR @variant IS NULL
   OR @threshold IS NULL OR @threshold<5000
    THROW 50024,'Expected synthetic sample data and the standard procurement policy.',1;

SET @month=CONVERT(date,DATETRUNC(month,DATEADD(hour,5,@now)));
SET @empty_code=CONCAT('PRX-',FORMAT(ABS(CHECKSUM(NEWID())%100),'00'));
SET @log_start=ISNULL((SELECT MAX(log_id) FROM dbo.TransactionLog),0);

IF NOT EXISTS (SELECT 1 FROM dbo.BranchBudget WHERE branch_id=@branch
               AND budget_month=@month AND budget_category='Procurement')
    INSERT dbo.BranchBudget(branch_id,budget_month,budget_category,amount,set_by_user_id)
    VALUES (@branch,@month,'Procurement',50000,@finance);

EXEC sys.sp_set_session_context N'app_user_id',@inventory;
SET @po='PO-R-'+@tag;
EXEC dbo.usp_WebCreatePartsOrder @po,@supplier,@branch,@item,5,500,@order OUTPUT;
EXEC #ExpectReceiptError @order,1,1,0,50015;
EXEC dbo.usp_WebRequestPartsOrder @order,N'Procurement receipt exercise',@approval OUTPUT;
EXEC #ExpectReceiptError @order,1,1,0,50015;
EXEC sys.sp_set_session_context N'app_user_id',@finance;
EXEC dbo.usp_DecideApproval @approval,1,N'Synthetic fixture';
EXEC #ExpectReceiptError @order,1,1,0,50012;
IF NOT EXISTS (SELECT 1 FROM dbo.ApprovalRequest WHERE approval_request_id=@approval AND status='Executed')
   OR NOT EXISTS (SELECT 1 FROM dbo.ApprovalAction WHERE approval_request_id=@approval AND action='Approved')
   OR NOT EXISTS (SELECT 1 FROM dbo.ApprovalAction WHERE approval_request_id=@approval AND action='Executed')
   OR EXISTS (SELECT 1 FROM dbo.FinancialTransaction WHERE procurement_order_id=@order)
    THROW 50024,'Approval execution must precede receipt and must not post the ledger.',1;

EXEC sys.sp_set_session_context N'app_user_id',@inventory;
EXEC #ExpectReceiptError 2147483647,1,1,0,50014;
EXEC #ExpectReceiptError @order,2,1,0,50014;
EXEC #ExpectReceiptError @order,1,0,0,50013;
EXEC #ExpectReceiptError @order,1,-1,0,50013;
EXEC #ExpectReceiptError @order,1,6,0,50038;
SET @before=COALESCE((SELECT qty_on_hand FROM dbo.BranchStock WHERE branch_id=@branch AND item_id=@item),0);
SELECT 'before receipt' AS test_step,@order AS order_id,@before AS qty_on_hand;
EXEC dbo.usp_ReceiveProcurement @order,1,2,0;
EXEC #ExpectReceiptError @order,1,2,0,50037;
IF NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrderLine WHERE procurement_order_id=@order AND line_no=1 AND qty_received=2)
   OR NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrder WHERE procurement_order_id=@order AND status='Ordered' AND received_at IS NULL)
   OR NOT EXISTS (SELECT 1 FROM dbo.BranchStock WHERE branch_id=@branch AND item_id=@item AND qty_on_hand=@before+2)
   OR (SELECT COUNT(*) FROM dbo.StockMovement WHERE procurement_order_id=@order AND movement_type='Purchase')<>1
   OR EXISTS (SELECT 1 FROM dbo.FinancialTransaction WHERE procurement_order_id=@order)
    THROW 50024,'Partial stock, order state or accounting did not reconcile.',1;
EXEC dbo.usp_ReceiveProcurement @order,1,3,2;
EXEC #ExpectReceiptError @order,1,3,2,50015;
IF NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrder WHERE procurement_order_id=@order AND status='Received' AND received_at>=ordered_at)
   OR NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrderLine WHERE procurement_order_id=@order AND line_no=1 AND qty_received=5)
   OR NOT EXISTS (SELECT 1 FROM dbo.BranchStock WHERE branch_id=@branch AND item_id=@item AND qty_on_hand=@before+5)
   OR (SELECT COUNT(*) FROM dbo.StockMovement WHERE procurement_order_id=@order AND branch_id=@branch
       AND item_id=@item AND movement_type='Purchase' AND performed_by_user_id=@inventory AND unit_cost=500)<>2
   OR COALESCE((SELECT SUM(quantity) FROM dbo.StockMovement WHERE procurement_order_id=@order),0)<>5
   OR (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE procurement_order_id=@order)<>1
   OR NOT EXISTS (SELECT 1 FROM dbo.FinancialTransaction WHERE procurement_order_id=@order
         AND branch_id=@branch AND amount=2500 AND category='Procurement' AND sub_category='PartsProcurement' AND direction='Out')
   OR (SELECT COUNT(*) FROM dbo.AuditLog WHERE table_name='ProcurementOrderLine' AND operation='UPDATE'
         AND key_value=CONCAT(@order,':1') AND app_user_id=@inventory)<>2
   OR NOT EXISTS (SELECT 1 FROM dbo.AuditLog WHERE table_name='ProcurementOrder' AND operation='UPDATE'
         AND key_value=CONVERT(varchar(100),@order) AND app_user_id=@inventory)
   OR (SELECT COUNT(*) FROM dbo.TransactionLog WHERE log_id>@log_start AND procedure_name='usp_ReceiveProcurement'
         AND outcome='Committed' AND TRY_CONVERT(int,JSON_VALUE(parameters,'$.procurement_order_id'))=@order)<>2
    THROW 50024,'Completed receipt, audit, movement, budget posting or stock did not reconcile.',1;
SELECT 'after complete receipt' AS test_step,o.procurement_order_id,o.status,o.received_at,l.qty_received,
       b.qty_on_hand,@before AS before_qty,l.quantity*l.unit_cost AS order_total,
       f.amount AS posted_amount,f.txn_id
FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l ON o.procurement_order_id=l.procurement_order_id
JOIN dbo.BranchStock b ON b.item_id=l.item_id AND b.branch_id=o.branch_id
JOIN dbo.FinancialTransaction f ON f.procurement_order_id=o.procurement_order_id
WHERE o.procurement_order_id=@order;

SET @po='PO-X-'+@tag;
EXEC dbo.usp_WebCreatePartsOrder @po,@supplier,@branch,@item,1,500,@rejected OUTPUT;
EXEC dbo.usp_WebRequestPartsOrder @rejected,N'Test the rejection path',@approval OUTPUT;
EXEC sys.sp_set_session_context N'app_user_id',@finance;
EXEC dbo.usp_DecideApproval @approval,0,N'Rejected synthetic order';
EXEC sys.sp_set_session_context N'app_user_id',@inventory;
EXEC #ExpectReceiptError @rejected,1,1,0,50015;

INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-C-'+@tag,@supplier,@branch,'Parts',@inventory);
SET @cancelled=SCOPE_IDENTITY();
UPDATE dbo.ProcurementOrder SET status='Cancelled' WHERE procurement_order_id=@cancelled;
EXEC #ExpectReceiptError @cancelled,1,1,0,50015;

INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-U-'+@tag,@supplier,@branch,'Parts',@inventory);
SET @unapproved=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
VALUES (@unapproved,1,@item,1,@threshold+1);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@unapproved;
EXEC #ExpectReceiptError @unapproved,1,1,0,50018;

-- No budget exists at this new branch. The ledger trigger fails after the stock, line and audit writes.
EXEC sys.sp_set_session_context N'app_user_id',@admin;
INSERT dbo.Branch(branch_code,name,street,city,opened_on)
VALUES (@empty_code,'Disposable procurement test branch','Test address','Test City',CONVERT(date,@now));
SET @no_budget_branch=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-B-'+@tag,@supplier,@no_budget_branch,'Parts',@admin);
SET @rollback=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
VALUES (@rollback,1,@item,1,500);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@rollback;
EXEC sys.sp_set_session_context N'app_user_id',@inventory;
EXEC #ExpectReceiptError @rollback,1,1,0,50012;
EXEC sys.sp_set_session_context N'app_user_id',@admin;
EXEC #ExpectReceiptError @rollback,1,1,0,50021;
IF NOT EXISTS(SELECT 1 FROM dbo.ProcurementOrder WHERE procurement_order_id=@rollback AND status='Ordered' AND received_at IS NULL)
   OR NOT EXISTS(SELECT 1 FROM dbo.ProcurementOrderLine WHERE procurement_order_id=@rollback AND line_no=1 AND qty_received=0)
   OR EXISTS(SELECT 1 FROM dbo.BranchStock WHERE branch_id=@no_budget_branch AND item_id=@item)
   OR EXISTS(SELECT 1 FROM dbo.StockMovement WHERE procurement_order_id=@rollback)
   OR EXISTS(SELECT 1 FROM dbo.FinancialTransaction WHERE procurement_order_id=@rollback)
   OR EXISTS(SELECT 1 FROM dbo.AuditLog WHERE table_name='ProcurementOrderLine' AND key_value=CONCAT(@rollback,':1'))
   OR NOT EXISTS(SELECT 1 FROM dbo.TransactionLog WHERE log_id>@log_start AND procedure_name='usp_ReceiveProcurement'
       AND outcome='RolledBack' AND error_number=50021 AND TRY_CONVERT(int,JSON_VALUE(parameters,'$.procurement_order_id'))=@rollback)
    THROW 50024,'Budget failure left receipt writes or failed to log the rollback.',1;
SELECT 'budget failure rolled back' AS test_step,@rollback AS order_id;

INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-I-'+@tag,@supplier,@branch,'Parts',@admin);
SET @invalid_item=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,variant_id,quantity,unit_cost)
VALUES (@invalid_item,1,@variant,1,500);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@invalid_item;
EXEC #ExpectReceiptError @invalid_item,1,1,0,50013;

-- Completing the first line does not close a two-line order. A matching pre-existing posting is kept.
INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-M-'+@tag,@supplier,@branch,'Parts',@admin);
SET @multi=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
VALUES (@multi,1,@part,1,500),(@multi,2,@item,2,500);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@multi;
INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,procurement_order_id,description,posted_by_user_id)
VALUES (@branch,'Procurement','PartsProcurement','Out',1500,@multi,N'Synthetic earlier posting',@finance);
EXEC dbo.usp_ReceiveProcurement @multi,1,1,0;
IF NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrder WHERE procurement_order_id=@multi AND status='Ordered' AND received_at IS NULL)
    THROW 50024,'Completing one line closed the order early.',1;
EXEC dbo.usp_ReceiveProcurement @multi,2,2,0;
IF NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrder WHERE procurement_order_id=@multi AND status='Received')
   OR (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE procurement_order_id=@multi)<>1
   OR COALESCE((SELECT SUM(quantity) FROM dbo.StockMovement WHERE procurement_order_id=@multi),0)<>3
    THROW 50024,'Multi-line receipt changed the prior posting or inventory did not reconcile.',1;

INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-L-'+@tag,@supplier,@branch,'Parts',@admin);
SET @conflict=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
VALUES (@conflict,1,@item,1,500);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@conflict;
INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,procurement_order_id,description,posted_by_user_id)
VALUES (@branch,'Procurement','PartsProcurement','Out',499,@conflict,N'Synthetic mismatched posting',@finance);
EXEC #ExpectReceiptError @conflict,1,1,0,50039;
IF EXISTS (SELECT 1 FROM dbo.StockMovement WHERE procurement_order_id=@conflict)
   OR NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrderLine WHERE procurement_order_id=@conflict AND line_no=1 AND qty_received=0)
   OR (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE procurement_order_id=@conflict AND amount=499)<>1
    THROW 50024,'The prior ledger conflict did not roll back the receipt.',1;

-- Test the individually tracked vehicle path on an authorized existing order.
INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-V-'+@tag,@supplier,@branch,'Vehicle',@admin);
SET @vehicle_order=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,variant_id,quantity,unit_cost)
VALUES (@vehicle_order,1,@variant,2,1000);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@vehicle_order;
SET @vin='SCMSV'+UPPER(@tag);
SET @engine='ENG'+UPPER(@tag);
EXEC dbo.usp_ReceiveProcurement @vehicle_order,1,1,0,@vin,@engine,N'White',2026;
BEGIN TRY
    EXEC dbo.usp_ReceiveProcurement @vehicle_order,1,1,1,@vin,@engine,N'White',2026;
    THROW 50024,'Duplicate chassis or engine unexpectedly accepted.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() NOT IN (2601,2627) THROW;
END CATCH;
SET @vin='SCMSW'+UPPER(@tag);
SET @engine='ENH'+UPPER(@tag);
EXEC dbo.usp_ReceiveProcurement @vehicle_order,1,1,1,@vin,@engine,N'Silver',2026;
IF (SELECT COUNT(*) FROM dbo.Vehicle WHERE procurement_order_id=@vehicle_order
       AND current_branch_id=@branch AND variant_id=@variant AND status='Available')<>2
   OR (SELECT COUNT(*) FROM dbo.VehicleStatusHistory h JOIN dbo.Vehicle v ON v.vehicle_id=h.vehicle_id
       WHERE v.procurement_order_id=@vehicle_order AND h.to_status='Available')<>2
   OR EXISTS (SELECT 1 FROM dbo.StockMovement WHERE procurement_order_id=@vehicle_order)
   OR (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE procurement_order_id=@vehicle_order
       AND amount=2000 AND sub_category='ManufacturerProcurement' AND direction='Out')<>1
    THROW 50024,'Vehicle receipt did not reconcile the exact units, history or posting.',1;

-- Prepare an unused order for the independent two-connection test.
INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id)
VALUES ('PO-Q-'+@tag,@supplier,@branch,'Parts',@admin);
SET @race=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
VALUES (@race,1,@item,5,500);
UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=SYSUTCDATETIME() WHERE procurement_order_id=@race;
EXEC sys.sp_set_session_context N'app_user_id',NULL;
SELECT 'SQL assertions complete; use this ID for the race' AS test_step,@race AS race_order_id;
