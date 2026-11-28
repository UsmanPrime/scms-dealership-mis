SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LOCK_TIMEOUT 5000;
IF DB_NAME()<>N'ScmsDB_ReceiptTest' OR CONVERT(sysname,SERVERPROPERTY('InstanceName'))<>N'SCMS2022'
    THROW 50012,'Wrong test database.',1;
DECLARE @admin int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.admin');
DECLARE @inventory int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.inventory');
DECLARE @finance int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.finance');
DECLARE @sales int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.sales');
DECLARE @item int=(SELECT item_id FROM dbo.InventoryItem WHERE sku='DEMO-MATS');
IF @admin IS NULL OR @inventory IS NULL OR @finance IS NULL OR @sales IS NULL OR @item IS NULL
    THROW 50024,'Missing disposable classroom fixture.',1;

DECLARE @stock TABLE(branch_code varchar(12),sku varchar(25),shortage bigint,transfer_qty bigint,procure_qty bigint,
    recommendation varchar(30),on_hand int,reserved int,available int,threshold int,incoming bigint,remaining bigint,item_id int,explanation varchar(120));
DECLARE @checks TABLE(category varchar(30),reference nvarchar(80),status varchar(12),branch_code varchar(12),
    event_date date,expected decimal(19,2),actual decimal(19,2),unit varchar(8),expected_count int,actual_count int,
    related nvarchar(100),explanation varchar(120));
DECLARE @summary TABLE(section varchar(8),eligible int,reconciled int,exceptions int);
DECLARE @order int,@duplicate int,@wrong int,@pending int,@supplier int,@ledger_time datetime2(3),
    @order_time datetime2(3),@tag varchar(8)=LEFT(CONVERT(varchar(36),NEWID()),8);
BEGIN TRY
    BEGIN TRAN;
    EXEC sys.sp_set_session_context N'app_user_id',@admin;
    IF (SELECT COUNT(*) FROM dbo.BranchStock WHERE item_id=@item AND branch_id IN (1,10,14))<>3
        THROW 50024,'Stock fixture needs three existing branches.',1;
    UPDATE dbo.BranchStock SET qty_reserved=0,qty_on_hand=reorder_level WHERE item_id=@item;
    INSERT @stock EXEC dbo.usp_DssReplenishment 10,0,N'[null,null,null,null,null,1]';
    IF EXISTS(SELECT 1 FROM @stock WHERE item_id=@item) THROW 50024,'Threshold stock should not be flagged.',1;

    UPDATE dbo.BranchStock SET reorder_level=10,qty_on_hand=4 WHERE branch_id=10 AND item_id=@item;
    UPDATE dbo.BranchStock SET reorder_level=10,qty_on_hand=22,qty_reserved=2 WHERE branch_id=1 AND item_id=@item;
    INSERT @stock EXEC dbo.usp_DssReplenishment 10,0,N'[null,null,null,null,null,1]';
    IF NOT EXISTS(SELECT 1 FROM @stock WHERE item_id=@item AND shortage=6 AND transfer_qty=6 AND procure_qty=0)
        THROW 50024,'Sufficient source surplus was not recommended.',1;

    DELETE FROM @stock;
    UPDATE dbo.BranchStock SET qty_reserved=10 WHERE branch_id=1 AND item_id=@item;
    UPDATE dbo.BranchStock SET qty_on_hand=reorder_level+1 WHERE branch_id=14 AND item_id=@item;
    INSERT @stock EXEC dbo.usp_DssReplenishment 10,0,N'[null,null,null,null,null,1]';
    IF NOT EXISTS(SELECT 1 FROM @stock WHERE item_id=@item AND transfer_qty=3 AND procure_qty=3)
        THROW 50024,'Reservations, source minimum or combined sources were mishandled.',1;

    DELETE FROM @stock;
    UPDATE dbo.BranchStock SET qty_reserved=12 WHERE branch_id=1 AND item_id=@item;
    UPDATE dbo.BranchStock SET qty_on_hand=reorder_level WHERE branch_id=14 AND item_id=@item;
    INSERT @stock EXEC dbo.usp_DssReplenishment 10,0,N'[null,null,null,null,null,1]';
    IF NOT EXISTS(SELECT 1 FROM @stock WHERE item_id=@item AND transfer_qty=0 AND procure_qty=6)
        THROW 50024,'No surplus should recommend procurement.',1;

    DELETE FROM @stock;
    UPDATE dbo.BranchStock SET reorder_level=20 WHERE branch_id=1 AND item_id=@item;
    INSERT @stock EXEC dbo.usp_DssReplenishment 1,0,N'[null,null,null,null,null,1]';
    IF NOT EXISTS(SELECT 1 FROM @stock WHERE item_id=@item AND incoming=11 AND remaining=0 AND procure_qty=0)
        THROW 50024,'Ordered outstanding stock was not applied.',1;

    INSERT @summary EXEC dbo.usp_DssReconciliation;
    IF NOT EXISTS(SELECT 1 FROM @summary WHERE eligible>0 AND reconciled>0 AND eligible=reconciled+exceptions)
        THROW 50024,'Expected at least one correctly matched transaction.',1;
    SELECT TOP(1) @supplier=o.supplier_id,@ledger_time=f.txn_at,@order_time=o.ordered_at
    FROM dbo.ProcurementOrder o JOIN dbo.FinancialTransaction f ON f.procurement_order_id=o.procurement_order_id
    WHERE o.status='Received' AND o.order_type='Parts' AND o.branch_id=1 ORDER BY o.procurement_order_id DESC;
    IF @supplier IS NULL THROW 50024,'Missing receipt fixture.',1;
    INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at)
    VALUES (CONCAT('PO-DM-',@tag),@supplier,1,'Parts','Draft',@admin,@order_time);
    SET @order=SCOPE_IDENTITY();
    INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at)
    VALUES (CONCAT('PO-DD-',@tag),@supplier,1,'Parts','Draft',@admin,@order_time);
    SET @duplicate=SCOPE_IDENTITY();
    INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at)
    VALUES (CONCAT('PO-DW-',@tag),@supplier,1,'Parts','Draft',@admin,@order_time);
    SET @wrong=SCOPE_IDENTITY();
    INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at)
    VALUES (CONCAT('PO-DP-',@tag),@supplier,1,'Parts','Draft',@admin,@order_time);
    SET @pending=SCOPE_IDENTITY();
    INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at)
    VALUES (CONCAT('PO-DC-',@tag),@supplier,1,'Parts','Draft',@admin,@order_time);
    UPDATE dbo.ProcurementOrder SET status='Cancelled' WHERE po_no=CONCAT('PO-DC-',@tag);
    INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost,qty_received)
    VALUES (@order,1,@item,1,1,1),(@duplicate,1,@item,1,1,1),(@wrong,1,@item,1,1,1),(@pending,1,@item,1,1,0);
    UPDATE dbo.ProcurementOrder SET status='Ordered',ordered_at=@order_time
    WHERE procurement_order_id IN (@order,@duplicate,@wrong);
    UPDATE dbo.ProcurementOrder SET status='Received',received_at=@ledger_time
    WHERE procurement_order_id IN (@order,@duplicate,@wrong);
    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,procurement_order_id,description,posted_by_user_id)
    VALUES(1,@ledger_time,'Procurement','PartsProcurement','Out',1,@duplicate,N'DSS rollback fixture',@admin),
          (1,@ledger_time,'Procurement','PartsProcurement','Out',1,@duplicate,N'DSS rollback fixture',@admin),
          (1,@ledger_time,'Procurement','PartsProcurement','Out',2,@wrong,N'DSS rollback fixture',@admin);
    INSERT @checks EXEC dbo.usp_DssReconciliation 1,0,N'[null,null,null,null,null,1,2]';
    IF NOT EXISTS(SELECT 1 FROM @checks WHERE reference=CONCAT('PO-DM-',@tag) AND status='Missing' AND actual_count=0)
        OR NOT EXISTS(SELECT 1 FROM @checks WHERE reference=CONCAT('PO-DD-',@tag) AND status='Duplicate' AND actual_count=2)
        OR NOT EXISTS(SELECT 1 FROM @checks WHERE reference=CONCAT('PO-DW-',@tag) AND status='Mismatch' AND expected=1 AND actual=2)
        THROW 50024,'A synthetic ledger exception was not identified.',1;
    DELETE FROM @checks;
    INSERT @checks EXEC dbo.usp_DssReconciliation 1,0,N'[null,null,null,null,null,2,2]';
    IF EXISTS(SELECT 1 FROM @checks WHERE reference IN (CONCAT('PO-DP-',@tag),CONCAT('PO-DC-',@tag)))
        THROW 50024,'Pending order should not require a posting.',1;
    DELETE FROM @checks;
    INSERT @checks EXEC dbo.usp_DssReconciliation 1,0,N'[null,null,null,null,null,2,6]';
    IF NOT EXISTS(SELECT 1 FROM @checks WHERE reference='PO-WEB-6d85c65b' AND status='Reconciled')
        OR NOT EXISTS(SELECT 1 FROM @checks WHERE reference=(SELECT po_no FROM dbo.ProcurementOrder WHERE procurement_order_id=19)
           AND expected=2 AND actual=2 AND status='Reconciled')
        THROW 50024,'Completed or partial receipt movements did not reconcile.',1;
    ROLLBACK;
    IF EXISTS(SELECT 1 FROM dbo.ProcurementOrder WHERE po_no IN(CONCAT('PO-DM-',@tag),CONCAT('PO-DD-',@tag),CONCAT('PO-DW-',@tag),CONCAT('PO-DP-',@tag),CONCAT('PO-DC-',@tag)))
        THROW 50024,'Synthetic records persisted outside the fixture.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
END CATCH;

EXEC sys.sp_set_session_context N'app_user_id',@inventory;
BEGIN TRY
    EXEC dbo.usp_DssReplenishment 10;
    THROW 50024,'Cross-branch stock was allowed.',1;
END TRY BEGIN CATCH IF ERROR_NUMBER()<>50012 THROW; END CATCH;
EXEC sys.sp_set_session_context N'app_user_id',@finance;
BEGIN TRY
    EXEC dbo.usp_DssReconciliation 10;
    THROW 50024,'Cross-branch finance was allowed.',1;
END TRY BEGIN CATCH IF ERROR_NUMBER()<>50012 THROW; END CATCH;
EXEC sys.sp_set_session_context N'app_user_id',@sales;
BEGIN TRY
    EXEC dbo.usp_DssReplenishment;
    THROW 50024,'Sales was authorized for DSS.',1;
END TRY BEGIN CATCH IF ERROR_NUMBER()<>50012 THROW; END CATCH;
BEGIN TRY
    EXEC dbo.usp_DssReconciliation;
    THROW 50024,'Sales was authorized for finance.',1;
END TRY BEGIN CATCH IF ERROR_NUMBER()<>50012 THROW; END CATCH;
EXEC sys.sp_set_session_context N'app_user_id',NULL;
SELECT 'PASS' AS shortages_and_donor_minimum, 'PASS' AS reserved_and_incoming,
       'PASS' AS missing_duplicate_wrong_amount_and_matched, 'PASS' AS pending_and_partial,
       'PASS' AS role_and_branch, 'PASS' AS isolated_fixture_rolled_back;
