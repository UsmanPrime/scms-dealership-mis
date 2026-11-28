-- Keep deployment in one batch so a failed guard stops clients that continue after errors.
IF DB_NAME() NOT IN (N'ScmsDB_Classroom',N'ScmsDB_WebVerify')
    THROW 50012,'Select the classroom database or approved verification clone before deploying the web bridge.',1;
IF @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) <> 0
    THROW 50012,'Deploy the web bridge in autocommit mode.',1;
IF DATABASE_PRINCIPAL_ID(N'scms_web_runner_test') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'scms_web_issuer_test') IS NULL
    THROW 50012,'Both separately mapped web principals are required.',1;

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;

SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRAN;
    IF DATABASE_PRINCIPAL_ID(N'scms_web') IS NOT NULL
        THROW 50012,'The earlier web bridge is installed. Review its removal first.',1;
    IF DATABASE_PRINCIPAL_ID(N'scms_web_admin') IS NULL CREATE USER scms_web_admin WITHOUT LOGIN;
    IF DATABASE_PRINCIPAL_ID(N'scms_web_sales') IS NULL CREATE USER scms_web_sales WITHOUT LOGIN;
    IF DATABASE_PRINCIPAL_ID(N'scms_web_inventory') IS NULL CREATE USER scms_web_inventory WITHOUT LOGIN;
    IF DATABASE_PRINCIPAL_ID(N'scms_web_workshop') IS NULL CREATE USER scms_web_workshop WITHOUT LOGIN;
    IF DATABASE_PRINCIPAL_ID(N'scms_web_finance') IS NULL CREATE USER scms_web_finance WITHOUT LOGIN;
    IF NOT EXISTS (SELECT 1 FROM sys.database_role_members WHERE role_principal_id=DATABASE_PRINCIPAL_ID(N'db_role_admin')
                   AND member_principal_id=DATABASE_PRINCIPAL_ID(N'scms_web_admin'))
        ALTER ROLE db_role_admin ADD MEMBER scms_web_admin;
    IF NOT EXISTS (SELECT 1 FROM sys.database_role_members WHERE role_principal_id=DATABASE_PRINCIPAL_ID(N'db_role_consultant')
                   AND member_principal_id=DATABASE_PRINCIPAL_ID(N'scms_web_sales'))
        ALTER ROLE db_role_consultant ADD MEMBER scms_web_sales;
    IF NOT EXISTS (SELECT 1 FROM sys.database_role_members WHERE role_principal_id=DATABASE_PRINCIPAL_ID(N'db_role_inventory')
                   AND member_principal_id=DATABASE_PRINCIPAL_ID(N'scms_web_inventory'))
        ALTER ROLE db_role_inventory ADD MEMBER scms_web_inventory;
    IF NOT EXISTS (SELECT 1 FROM sys.database_role_members WHERE role_principal_id=DATABASE_PRINCIPAL_ID(N'db_role_workshop')
                   AND member_principal_id=DATABASE_PRINCIPAL_ID(N'scms_web_workshop'))
        ALTER ROLE db_role_workshop ADD MEMBER scms_web_workshop;
    IF NOT EXISTS (SELECT 1 FROM sys.database_role_members WHERE role_principal_id=DATABASE_PRINCIPAL_ID(N'db_role_finance')
                   AND member_principal_id=DATABASE_PRINCIPAL_ID(N'scms_web_finance'))
        ALTER ROLE db_role_finance ADD MEMBER scms_web_finance;

    IF OBJECT_ID(N'dbo.WebCapability',N'U') IS NULL
    BEGIN
        CREATE TABLE dbo.WebCapability (
            token_hash binary(32) NOT NULL CONSTRAINT PK_WebCapability PRIMARY KEY,
            payload_hash binary(32) NOT NULL,
            app_user_id int NOT NULL,
            role_name varchar(30) NOT NULL,
            credential_version datetime2(3) NOT NULL,
            expires_at datetime2(3) NOT NULL
        );
    END;

    -- Procedure definitions need their own batches within the guarded transaction.

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebIdentity
    @username varchar(40) = NULL, @user_id int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.app_user_id, u.username, r.role_name, e.branch_id, b.branch_code,
           CONVERT(varchar(23),u.password_changed_at,121) AS credential_version,
           CASE WHEN @username IS NOT NULL THEN u.password_hash END AS password_hash
    FROM dbo.AppUser u JOIN dbo.Employee e ON e.employee_id=u.employee_id
    JOIN dbo.Role r ON r.role_id=u.role_id JOIN dbo.Branch b ON b.branch_id=e.branch_id
    WHERE u.is_active=1 AND e.is_active=1 AND b.is_active=1
      AND (u.locked_until IS NULL OR u.locked_until<=SYSUTCDATETIME())
      AND ((@username IS NOT NULL AND @user_id IS NULL AND u.username=@username)
        OR (@username IS NULL AND u.app_user_id=@user_id));
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_DssReplenishment
    @branch int=NULL,@offset int=0,@filters nvarchar(60)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @home int,@role varchar(30),
        @detail int=COALESCE(TRY_CONVERT(int,JSON_VALUE(@filters,''$[5]'')),0);
    EXEC dbo.usp_AuthorizeOrThrow ''stock.read'',@actor_branch=@home OUTPUT,@role=@role OUTPUT;
    IF @role NOT IN (''Administrator'',''InventoryManager'') OR
       (@role<>''Administrator'' AND @branch IS NOT NULL AND @branch<>@home)
        THROW 50012,''This inventory branch is outside your scope.'',1;
    IF @detail NOT IN (0,1,2) OR @offset<0 THROW 50013,''Invalid replenishment filter.'',1;
    IF @role<>''Administrator'' SET @branch=@home;

    ;WITH incoming AS (
        SELECT o.branch_id,l.item_id,SUM(CONVERT(bigint,l.quantity)-l.qty_received) AS pending
        FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=o.procurement_order_id
        WHERE o.status=''Ordered'' AND o.order_type=''Parts'' AND l.qty_received<l.quantity
        GROUP BY o.branch_id,l.item_id
    ), shortages AS (
        SELECT s.branch_id,s.branch_code,s.item_id,s.sku,s.qty_on_hand,s.qty_reserved,s.available_qty,
            s.reorder_level,CONVERT(bigint,s.reorder_level)-s.available_qty AS shortage,
            COALESCE(i.pending,0) AS pending
        FROM dbo.vw_Inventory_BranchStock s JOIN dbo.Branch b ON b.branch_id=s.branch_id AND b.is_active=1
        LEFT JOIN incoming i ON i.branch_id=s.branch_id AND i.item_id=s.item_id
        WHERE (@branch IS NULL OR s.branch_id=@branch) AND s.available_qty<s.reorder_level
    )
    SELECT *,CASE WHEN shortage>pending THEN shortage-pending ELSE 0 END AS shortage_after_incoming
    INTO #shortages FROM shortages;

    ;WITH donors AS (
        SELECT s.branch_id,s.item_id,d.branch_code AS source_branch,
            CONVERT(bigint,d.available_qty)-d.reorder_level AS surplus,
            s.shortage_after_incoming
        FROM #shortages s JOIN dbo.vw_Inventory_BranchStock d ON d.item_id=s.item_id AND d.branch_id<>s.branch_id
        JOIN dbo.Branch b ON b.branch_id=d.branch_id AND b.is_active=1
        WHERE d.available_qty>d.reorder_level AND s.shortage_after_incoming>0
    ), ranked AS (
        SELECT *,COALESCE(SUM(surplus) OVER (
            PARTITION BY branch_id,item_id ORDER BY surplus DESC,source_branch ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        ),0) AS earlier_surplus FROM donors
    )
    SELECT branch_id,item_id,source_branch,
        CASE WHEN surplus<shortage_after_incoming-earlier_surplus THEN surplus
             ELSE shortage_after_incoming-earlier_surplus END AS transfer_qty
    INTO #suggested FROM ranked WHERE earlier_surplus<shortage_after_incoming;

    SELECT s.*,COALESCE(x.transfer_qty,0) AS transfer_qty,
        s.shortage_after_incoming-COALESCE(x.transfer_qty,0) AS procure_qty
    INTO #recommendations
    FROM #shortages s LEFT JOIN (
        SELECT branch_id,item_id,SUM(transfer_qty) AS transfer_qty FROM #suggested GROUP BY branch_id,item_id
    ) x ON x.branch_id=s.branch_id AND x.item_id=s.item_id;

    IF @detail=0
        SELECT ''Total'' AS section,COUNT(*) AS shortage_lines,
            COUNT(CASE WHEN shortage_after_incoming=0 THEN 1 END) AS covered_by_incoming,
            COUNT(CASE WHEN transfer_qty>0 THEN 1 END) AS transfer_lines,
            COUNT(CASE WHEN procure_qty>0 THEN 1 END) AS procurement_lines
        FROM #recommendations;
    ELSE IF @detail=1
        SELECT branch_code,sku,shortage,transfer_qty,procure_qty,
            CASE WHEN shortage_after_incoming=0 THEN ''Wait for ordered stock''
                 WHEN procure_qty=0 THEN ''Transfer stock''
                 WHEN transfer_qty>0 THEN ''Transfer and procure''
                 ELSE ''Procure stock'' END AS recommendation,
            qty_on_hand,qty_reserved,available_qty,reorder_level,pending AS incoming_ordered,shortage_after_incoming,item_id,
            CASE WHEN shortage_after_incoming=0 THEN ''Outstanding ordered units cover the current shortage.''
                 WHEN procure_qty=0 THEN ''Other branches have enough stock above their own thresholds.''
                 WHEN transfer_qty>0 THEN ''Surplus covers part of the shortage after incoming orders.''
                 ELSE ''No active branch has transferable surplus after the threshold check.'' END AS explanation
        FROM #recommendations ORDER BY branch_code,sku
        OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE
        SELECT s.branch_code AS receiving_branch,s.sku,p.source_branch,p.transfer_qty,
            ''Independent proposal; confirm the source balance before requesting.'' AS explanation
        FROM #suggested p JOIN #shortages s ON s.branch_id=p.branch_id AND s.item_id=p.item_id
        ORDER BY receiving_branch,s.sku,p.source_branch OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_DssReconciliation
    @branch int=NULL,@offset int=0,@filters nvarchar(60)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @home int,@role varchar(30),
        @detail int=COALESCE(TRY_CONVERT(int,JSON_VALUE(@filters,''$[5]'')),0),
        @category int=TRY_CONVERT(int,JSON_VALUE(@filters,''$[6]'')),
        @from_date date=TRY_CONVERT(date,JSON_VALUE(@filters,''$[0]''),112),
        @to_date date=TRY_CONVERT(date,JSON_VALUE(@filters,''$[1]''),112);
    EXEC dbo.usp_AuthorizeOrThrow ''ledger.read'',@actor_branch=@home OUTPUT,@role=@role OUTPUT;
    IF @role NOT IN (''Administrator'',''FinanceOfficer'') OR
       (@role<>''Administrator'' AND @branch IS NOT NULL AND @branch<>@home)
        THROW 50012,''This financial branch is outside your scope.'',1;
    IF @detail NOT IN (0,1,2) OR @offset<0 OR @category NOT BETWEEN 1 AND 8 OR @from_date>@to_date
        THROW 50013,''Invalid reconciliation filter.'',1;
    IF @role<>''Administrator'' SET @branch=@home;

    DECLARE @start datetime2=DATEADD(hour,-5,CONVERT(datetime2,COALESCE(@from_date,CONVERT(date,''19000101'')))),
        @finish datetime2=DATEADD(hour,19,CONVERT(datetime2,COALESCE(@to_date,CONVERT(date,''99991230''))));
    CREATE TABLE #checks (
        category_id int, branch_id int, event_at datetime2(3), reference nvarchar(80), related nvarchar(100),
        expected_count int, actual_count int, matching_count int, expected decimal(19,2), actual decimal(19,2), unit varchar(8)
    );

    -- Refund ledger postings are checked here as payments. The approval check below verifies the separate approval-to-receipt link.
    INSERT #checks
    SELECT 1,i.branch_id,p.paid_at,p.receipt_no,CONCAT(''Invoice '',i.invoice_no),1,x.n,x.matches,p.amount,x.amount,''PKR''
    FROM dbo.Payment p JOIN dbo.Invoice i ON i.invoice_id=p.invoice_id
    CROSS APPLY (SELECT COUNT(*) AS n,SUM(f.amount) AS amount,COALESCE(SUM(flags.is_match),0) AS matches
        FROM dbo.FinancialTransaction f
        CROSS APPLY (VALUES (CASE WHEN f.branch_id=i.branch_id
        AND f.amount=p.amount AND f.category=CASE WHEN p.payment_type=''Refund'' THEN ''Refund'' ELSE ''Sale'' END
        AND f.direction=CASE WHEN p.payment_type=''Refund'' THEN ''Out'' ELSE ''In'' END
        AND f.sub_category=CASE p.payment_type WHEN ''Refund'' THEN ''BookingRefund'' WHEN ''Advance'' THEN ''BookingAdvance''
            WHEN ''ServiceBill'' THEN ''ServiceBilling'' ELSE ''VehicleSale'' END THEN 1 ELSE 0 END)) flags(is_match)
        WHERE f.payment_id=p.payment_id AND f.reverses_txn_id IS NULL) x
    WHERE p.paid_at>=@start AND p.paid_at<@finish AND (@branch IS NULL OR i.branch_id=@branch)
      AND (@category IS NULL OR @category=1);

    INSERT #checks
    SELECT 2,o.branch_id,COALESCE(o.received_at,o.ordered_at,o.created_at),o.po_no,
        CONCAT(''Procurement order '',o.procurement_order_id),1,x.n,x.matches,l.cost,x.amount,''PKR''
    FROM dbo.ProcurementOrder o
    CROSS APPLY (SELECT SUM(quantity*unit_cost) AS cost FROM dbo.ProcurementOrderLine
                 WHERE procurement_order_id=o.procurement_order_id) l
    CROSS APPLY (SELECT COUNT(*) AS n,SUM(f.amount) AS amount,COALESCE(SUM(flags.is_match),0) AS matches
        FROM dbo.FinancialTransaction f
        CROSS APPLY (VALUES (CASE WHEN f.branch_id=o.branch_id
        AND f.amount=l.cost AND f.category=''Procurement'' AND f.direction=''Out''
        AND f.sub_category=CASE o.order_type WHEN ''Parts'' THEN ''PartsProcurement'' ELSE ''ManufacturerProcurement'' END
        THEN 1 ELSE 0 END)) flags(is_match)
        WHERE f.procurement_order_id=o.procurement_order_id AND f.reverses_txn_id IS NULL) x
    WHERE o.status=''Received'' AND COALESCE(o.received_at,o.ordered_at,o.created_at)>=@start
      AND COALESCE(o.received_at,o.ordered_at,o.created_at)<@finish AND (@branch IS NULL OR o.branch_id=@branch)
      AND (@category IS NULL OR @category=2);

    INSERT #checks
    SELECT 3,a.branch_id,a.executed_at,CONCAT(''Approval '',a.approval_request_id),CONCAT(''Booking '',a.booking_id),
        1,x.n,x.matches,a.requested_amount,x.amount,''PKR''
    FROM dbo.ApprovalRequest a
    CROSS APPLY (SELECT COUNT(*) AS n,SUM(p.amount) AS amount,COALESCE(SUM(flags.is_match),0) AS matches
        FROM dbo.Payment p JOIN dbo.Invoice i ON i.invoice_id=p.invoice_id
        CROSS APPLY (VALUES (CASE WHEN p.payment_type=''Refund''
        AND p.amount=a.requested_amount AND i.booking_id=a.booking_id AND i.branch_id=a.branch_id THEN 1 ELSE 0 END)) flags(is_match)
        WHERE p.approval_request_id=a.approval_request_id) x
    WHERE a.request_type=''Refund'' AND a.status=''Executed'' AND a.executed_at>=@start AND a.executed_at<@finish
      AND (@branch IS NULL OR a.branch_id=@branch) AND (@category IS NULL OR @category=3);

    -- Trade-in ledger entries use the stable reference written by usp_AcceptTradeIn.
    INSERT #checks
    SELECT 4,i.preferred_branch_id,v.received_at,CONCAT(''Trade-in valuation '',t.valuation_id),
        CONCAT(''Vehicle '',t.resulting_vehicle_id),1,x.n,x.matches,t.offered_price,x.amount,''PKR''
    FROM dbo.TradeInValuation t JOIN dbo.Inquiry i ON i.inquiry_id=t.inquiry_id
    JOIN dbo.Vehicle v ON v.vehicle_id=t.resulting_vehicle_id
    CROSS APPLY (SELECT COUNT(*) AS n,SUM(f.amount) AS amount,COALESCE(SUM(flags.is_match),0) AS matches
        FROM dbo.FinancialTransaction f
        CROSS APPLY (VALUES (CASE WHEN f.branch_id=i.preferred_branch_id
        AND f.amount=t.offered_price AND f.category=''Procurement'' AND f.direction=''Out'' THEN 1 ELSE 0 END)) flags(is_match)
        WHERE f.sub_category=''TradeInPurchase'' AND f.reverses_txn_id IS NULL
        AND f.description=CONCAT(N''Trade-in valuation '',t.valuation_id)) x
    WHERE t.status=''Accepted'' AND v.received_at>=@start AND v.received_at<@finish
      AND (@branch IS NULL OR i.preferred_branch_id=@branch) AND (@category IS NULL OR @category=4);

    -- Warranty postings match the issue or return timestamp and the original outflow.
    INSERT #checks
    SELECT 5,m.branch_id,m.moved_at,CONCAT(m.movement_type,'' '',m.movement_id),j.job_no,
        1,x.n,x.matches,m.quantity*m.unit_cost,x.amount,''PKR''
    FROM dbo.StockMovement m JOIN dbo.ServiceJob j ON j.service_job_id=m.service_job_id
    JOIN dbo.ServiceJobPart p ON p.service_job_id=m.service_job_id AND p.item_id=m.item_id AND p.is_warranty_claim=1
    CROSS APPLY (SELECT COUNT(*) AS n,SUM(f.amount) AS amount,COALESCE(SUM(flags.is_match),0) AS matches
        FROM dbo.FinancialTransaction f LEFT JOIN dbo.FinancialTransaction original ON original.txn_id=f.reverses_txn_id
        CROSS APPLY (VALUES (CASE WHEN f.branch_id=m.branch_id
        AND f.amount=m.quantity*m.unit_cost AND f.category=''Expense'' AND
        ((m.movement_type=''Issue'' AND f.direction=''Out'' AND f.reverses_txn_id IS NULL) OR
         (m.movement_type=''Return'' AND f.direction=''In'' AND original.direction=''Out'' AND original.txn_at=p.issued_at
          AND original.service_job_id=m.service_job_id AND original.sub_category=''WorkshopCost'')) THEN 1 ELSE 0 END)) flags(is_match)
        WHERE f.service_job_id=m.service_job_id AND f.txn_at=m.moved_at AND f.sub_category=''WorkshopCost'') x
    WHERE m.movement_type IN (''Issue'',''Return'') AND m.unit_cost>0 AND m.moved_at>=@start AND m.moved_at<@finish
      AND (@branch IS NULL OR m.branch_id=@branch) AND (@category IS NULL OR @category=5);

    -- Partial receipts are checked against quantity received to date, irrespective of ledger timing.
    INSERT #checks
    SELECT 6,o.branch_id,COALESCE(x.last_receipt,o.received_at,o.ordered_at),o.po_no,CONCAT(''Item '',l.item_id),
        1,1,CASE WHEN l.qty_received=COALESCE(x.quantity,0) THEN 1 ELSE 0 END,
        l.qty_received,COALESCE(x.quantity,0),''units''
    FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=o.procurement_order_id
    CROSS APPLY (SELECT SUM(CONVERT(bigint,m.quantity)) AS quantity,MAX(m.moved_at) AS last_receipt FROM dbo.StockMovement m
        WHERE m.procurement_order_id=o.procurement_order_id AND m.item_id=l.item_id AND m.branch_id=o.branch_id AND m.movement_type=''Purchase'') x
    WHERE o.status IN (''Ordered'',''Received'') AND o.order_type=''Parts''
      AND (l.qty_received>0 OR x.quantity>0)
      AND (SELECT COUNT(*) FROM dbo.ProcurementOrderLine WHERE procurement_order_id=o.procurement_order_id AND item_id=l.item_id)=1
      AND COALESCE(x.last_receipt,o.received_at,o.ordered_at)>=@start AND COALESCE(x.last_receipt,o.received_at,o.ordered_at)<@finish
      AND (@branch IS NULL OR o.branch_id=@branch) AND (@category IS NULL OR @category=6);

    INSERT #checks
    SELECT 7,b.branch_id,COALESCE(d.delivered_at,v.status_changed_at,b.booked_at),b.booking_no,
        CONCAT(''Vehicle '',b.vehicle_id,'' / Delivery '',COALESCE(CONVERT(varchar(12),d.delivery_id),''missing'')),
        1,CASE WHEN d.delivery_id IS NOT NULL THEN 1 ELSE 0 END,
        CASE WHEN d.delivery_id IS NOT NULL AND b.status=''Delivered'' AND v.status=''Delivered''
            AND b.fully_paid_at IS NOT NULL AND d.documents_handed=1 THEN 1 ELSE 0 END,NULL,NULL,''records''
    FROM dbo.Booking b JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id
    LEFT JOIN dbo.Delivery d ON d.booking_id=b.booking_id
    WHERE (b.status=''Delivered'' OR d.delivery_id IS NOT NULL)
      AND COALESCE(d.delivered_at,v.status_changed_at,b.booked_at)>=@start
      AND COALESCE(d.delivered_at,v.status_changed_at,b.booked_at)<@finish
      AND (@branch IS NULL OR b.branch_id=@branch) AND (@category IS NULL OR @category=7);

    INSERT #checks
    SELECT 7,v.current_branch_id,v.status_changed_at,CONCAT(''Vehicle '',v.vehicle_id),
        ''No delivered booking or delivery'',1,0,0,NULL,NULL,''records''
    FROM dbo.Vehicle v
    WHERE v.status=''Delivered'' AND v.status_changed_at>=@start AND v.status_changed_at<@finish
      AND (@branch IS NULL OR v.current_branch_id=@branch) AND (@category IS NULL OR @category=7)
      AND NOT EXISTS (SELECT 1 FROM dbo.Booking b LEFT JOIN dbo.Delivery d ON d.booking_id=b.booking_id
          WHERE b.vehicle_id=v.vehicle_id AND (b.status=''Delivered'' OR d.delivery_id IS NOT NULL));

    INSERT #checks
    SELECT 8,m.branch_id,m.moved_at,CONCAT(''Transfer movement '',m.movement_id),CONVERT(varchar(36),m.transfer_ref),
        1,x.n,x.matches,m.quantity,x.quantity,''units''
    FROM dbo.StockMovement m
    CROSS APPLY (SELECT COUNT(*) AS n,SUM(CONVERT(bigint,z.quantity)) AS quantity,
        COALESCE(SUM(flags.is_match),0) AS matches
        FROM dbo.StockMovement z
        CROSS APPLY (VALUES (CASE WHEN z.quantity=m.quantity AND z.item_id=m.item_id THEN 1 ELSE 0 END)) flags(is_match)
        WHERE z.transfer_ref=m.transfer_ref AND z.branch_id=m.counterpart_branch_id
          AND z.counterpart_branch_id=m.branch_id
          AND z.movement_type=CASE WHEN m.movement_type=''TransferOut'' THEN ''TransferIn'' ELSE ''TransferOut'' END) x
    WHERE m.movement_type IN (''TransferOut'',''TransferIn'') AND m.moved_at>=@start AND m.moved_at<@finish
      AND (@branch IS NULL OR m.branch_id=@branch) AND (@category IS NULL OR @category=8);

    IF @detail=0
        SELECT ''Total'' AS section, COUNT(*) AS eligible_checks,
            COUNT(CASE WHEN actual_count=expected_count AND matching_count=expected_count THEN 1 END) AS reconciled,
            COUNT(CASE WHEN actual_count<>expected_count OR matching_count<>expected_count THEN 1 END) AS exceptions
        FROM #checks;
    ELSE
        SELECT CASE c.category_id WHEN 1 THEN ''Payment ledger'' WHEN 2 THEN ''Procurement expense''
            WHEN 3 THEN ''Executed refund'' WHEN 4 THEN ''Trade-in expense'' WHEN 5 THEN ''Warranty postings''
            WHEN 6 THEN ''Procurement stock'' WHEN 7 THEN ''Vehicle delivery'' ELSE ''Paired stock transfer'' END AS category,
            c.reference,
            CASE WHEN c.actual_count=0 THEN ''Missing''
                 WHEN c.actual_count>c.expected_count THEN ''Duplicate''
                 WHEN c.matching_count<>c.expected_count THEN ''Mismatch'' ELSE ''Reconciled'' END AS status,
            b.branch_code,CONVERT(date,DATEADD(hour,5,c.event_at)) AS transaction_date,
            c.expected,c.actual,c.unit,c.expected_count,c.actual_count,c.related,
            CASE WHEN c.actual_count=0 THEN ''Expected linked record was not found.''
                 WHEN c.actual_count>c.expected_count THEN ''More linked records were found than the posting rule allows.''
                 WHEN c.matching_count<>c.expected_count THEN ''Linked records differ in amount, quantity, branch or required business state.''
                 ELSE ''Linked records agree with the posting rule.'' END AS explanation
        FROM #checks c JOIN dbo.Branch b ON b.branch_id=c.branch_id
        WHERE @detail=2 OR c.actual_count<>c.expected_count OR c.matching_count<>c.expected_count
        ORDER BY c.event_at DESC,c.category_id,b.branch_code,c.reference,c.related
        OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRead
    @area varchar(20), @branch int=NULL, @offset int=0, @search nvarchar(60)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @actor int, @employee int, @home int, @role varchar(30),
        @permission varchar(100)=CASE @area
            WHEN ''leads'' THEN ''inquiry.read'' WHEN ''bookings'' THEN ''booking.read''
            WHEN ''drives'' THEN ''testdrive.read'' WHEN ''approvals'' THEN ''approval.read''
            WHEN ''approval-history'' THEN ''approval.read'' WHEN ''invoices'' THEN ''invoice.read''
            WHEN ''vehicles'' THEN ''vehicle.read'' WHEN ''transfers'' THEN ''vehicle.transfer.request''
            WHEN ''branches'' THEN ''catalogue.read'' WHEN ''variants'' THEN ''catalogue.read''
            WHEN ''jobs'' THEN ''servicejob.read'' WHEN ''stock'' THEN ''stock.read'' WHEN ''ledger'' THEN ''ledger.read''
            WHEN ''sales-report'' THEN ''report.sales''
            WHEN ''my-sales'' THEN ''report.sales'' WHEN ''bays'' THEN ''workshop.read''
            WHEN ''stock-movements'' THEN ''stock.read'' WHEN ''stock-alerts'' THEN ''alert.read''
            WHEN ''staff'' THEN ''user.read'' WHEN ''branch-register'' THEN ''branch.read''
            WHEN ''employees'' THEN ''employee.read''
            WHEN ''audit'' THEN ''audit.read'' WHEN ''invoice-lines'' THEN ''invoice.read''
            WHEN ''tradeins'' THEN ''tradein.read'' WHEN ''job-parts'' THEN ''servicejob.read''
            WHEN ''procurement'' THEN ''procurement.read'' WHEN ''suppliers'' THEN ''supplier.read''
        END;
    IF @area=''mis-replenish''
    BEGIN
        EXEC dbo.usp_DssReplenishment @branch,@offset,@search;
        RETURN;
    END;
    IF @area=''mis-reconcile''
    BEGIN
        EXEC dbo.usp_DssReconciliation @branch,@offset,@search;
        RETURN;
    END;
    IF @area IN (''mis-sales'',''mis-inventory'',''mis-leads'',''mis-finance'',''mis-approvals'')
    BEGIN
        EXEC dbo.usp_MisReport @area,@branch,@offset,@search;
        RETURN;
    END;
    IF @permission IS NULL OR @offset<0 THROW 50013,''Invalid dashboard request.'',1;
    EXEC dbo.usp_AuthorizeOrThrow @permission,@actor OUTPUT,@employee OUTPUT,@home OUTPUT,@role OUTPUT;
    IF @area=''leads''
        SELECT i.inquiry_id,i.customer_id,i.variant_id,b.branch_code,i.preferred_branch_id AS branch_id,
               i.inquiry_type,i.status,i.priority,i.lead_score,i.inquiry_at
        FROM dbo.Inquiry i JOIN dbo.Branch b ON b.branch_id=i.preferred_branch_id
        LEFT JOIN dbo.ConsultantAssignment a ON a.inquiry_id=i.inquiry_id AND a.ended_at IS NULL
        WHERE (@branch IS NULL OR i.preferred_branch_id=@branch)
          AND i.status NOT IN (''Delivered'',''Lost'')
          AND (@role=''Administrator'' OR (@role=''WorkshopManager'' AND i.inquiry_type=''Service'' AND i.preferred_branch_id=@home)
            OR (@role=''SalesConsultant'' AND (a.consultant_id=@employee OR (a.consultant_id IS NULL AND i.preferred_branch_id=@home))))
          AND (@search IS NULL OR CONVERT(varchar(20),i.inquiry_id)=@search OR i.status=@search OR i.priority=@search)
        ORDER BY i.inquiry_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''bookings''
        SELECT k.booking_id,k.booking_no,k.inquiry_id,k.vehicle_id,b.branch_code,k.status,k.payment_mode,k.booked_at,
               CASE WHEN @role<>''InventoryManager'' THEN k.agreed_price-k.discount_amount-k.trade_in_credit END AS payable_pkr
        FROM dbo.Booking k JOIN dbo.Branch b ON b.branch_id=k.branch_id
        WHERE (@branch IS NULL OR k.branch_id=@branch)
          AND (@role IN (''Administrator'',''FinanceOfficer'') OR (@role=''SalesConsultant'' AND k.consultant_id=@employee)
            OR (@role=''InventoryManager'' AND k.branch_id=@home))
          AND (@search IS NULL OR k.booking_no LIKE @search+''%'' OR CONVERT(varchar(20),k.booking_id)=@search OR k.status=@search)
        ORDER BY k.booking_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''drives''
        SELECT d.test_drive_id,d.inquiry_id,d.vehicle_id,b.branch_code,d.status,d.scheduled_at
        FROM dbo.TestDrive d JOIN dbo.Inquiry i ON i.inquiry_id=d.inquiry_id
        JOIN dbo.Branch b ON b.branch_id=i.preferred_branch_id
        WHERE (@role=''Administrator'' OR d.consultant_id=@employee)
          AND (@branch IS NULL OR b.branch_id=@branch)
          AND (@search IS NULL OR CONVERT(varchar(20),d.inquiry_id)=@search OR d.status=@search)
        ORDER BY d.test_drive_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''approvals''
        SELECT a.approval_request_id,a.request_type,b.branch_code,a.booking_id,a.transfer_id,a.procurement_order_id,a.status,a.requested_at,
               CASE WHEN @role<>''InventoryManager'' OR a.request_type IN (''Transfer'',''Procurement'') THEN a.requested_amount END AS requested_pkr
        FROM dbo.ApprovalRequest a JOIN dbo.Branch b ON b.branch_id=a.branch_id
        WHERE (@role IN (''Administrator'',''FinanceOfficer'') OR a.requested_by_user_id=@actor
            OR (@role=''InventoryManager'' AND a.request_type IN (''Transfer'',''Procurement'')))
          AND (@branch IS NULL OR a.branch_id=@branch)
          AND (@search IS NULL OR a.status=@search OR a.request_type=@search OR CONVERT(varchar(20),a.approval_request_id)=@search)
        ORDER BY CASE WHEN a.status IN (''Pending'',''Approved'') THEN 0 ELSE 1 END,a.approval_request_id DESC
        OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''approval-history''
        SELECT a.approval_request_id,h.action,h.acted_at
        FROM dbo.ApprovalRequest a JOIN dbo.ApprovalAction h ON h.approval_request_id=a.approval_request_id
        WHERE a.approval_request_id=TRY_CONVERT(int,@search)
          AND (@role IN (''Administrator'',''FinanceOfficer'') OR a.requested_by_user_id=@actor
            OR (@role=''InventoryManager'' AND a.request_type IN (''Transfer'',''Procurement'')))
        ORDER BY h.action_id;
    ELSE IF @area=''invoices''
        SELECT i.invoice_id,i.invoice_no,i.booking_id,i.service_job_id,b.branch_code,i.total_amount,i.status,i.issued_at
        FROM dbo.Invoice i JOIN dbo.Branch b ON b.branch_id=i.branch_id
        LEFT JOIN dbo.Booking k ON k.booking_id=i.booking_id
        LEFT JOIN dbo.ServiceJob j ON j.service_job_id=i.service_job_id
        LEFT JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        WHERE (@role IN (''Administrator'',''FinanceOfficer'') OR (@role=''SalesConsultant'' AND k.consultant_id=@employee)
            OR (@role=''WorkshopManager'' AND w.branch_id=@home))
          AND (@branch IS NULL OR i.branch_id=@branch)
          AND (@search IS NULL OR i.invoice_no LIKE @search+''%'' OR CONVERT(varchar(20),i.booking_id)=@search OR i.status=@search)
        ORDER BY i.invoice_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''invoice-lines''
        SELECT i.invoice_no,b.branch_code,l.line_no,l.line_type,l.quantity,l.unit_price AS unit_price_pkr,
               CONVERT(decimal(19,2),l.quantity*l.unit_price) AS line_total_pkr,
               i.tax_amount AS tax_pkr,i.total_amount AS invoice_total_pkr,i.status
        FROM dbo.Invoice i JOIN dbo.InvoiceLine l ON l.invoice_id=i.invoice_id
        JOIN dbo.Branch b ON b.branch_id=i.branch_id
        LEFT JOIN dbo.Booking k ON k.booking_id=i.booking_id
        LEFT JOIN dbo.ServiceJob j ON j.service_job_id=i.service_job_id
        LEFT JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        WHERE i.invoice_id=TRY_CONVERT(int,@search)
          AND (@role IN (''Administrator'',''FinanceOfficer'') OR (@role=''SalesConsultant'' AND k.consultant_id=@employee)
            OR (@role=''WorkshopManager'' AND w.branch_id=@home))
        ORDER BY l.line_no OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''vehicles''
        SELECT s.vehicle_id,v.variant_id,s.branch_id,s.branch_code,s.make_name,s.model_name,s.variant_name,s.colour,
               s.model_year,s.condition,s.offer_price_pkr
        FROM dbo.vw_Consultant_VehicleStock s JOIN dbo.Vehicle v ON v.vehicle_id=s.vehicle_id
        WHERE (@branch IS NULL OR s.branch_id=@branch)
          AND (@search IS NULL OR s.model_name LIKE @search+''%'' OR s.make_name LIKE @search+''%''
            OR CONVERT(varchar(20),s.vehicle_id)=@search OR CONVERT(varchar(20),v.variant_id)=@search)
        ORDER BY s.branch_code,s.vehicle_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''transfers''
        SELECT t.transfer_id,t.vehicle_id,t.booking_id,f.branch_code AS origin,b.branch_code AS destination,t.status,t.requested_at
        FROM dbo.VehicleTransfer t JOIN dbo.Branch f ON f.branch_id=t.from_branch_id
        JOIN dbo.Branch b ON b.branch_id=t.to_branch_id LEFT JOIN dbo.Booking k ON k.booking_id=t.booking_id
        WHERE (@role IN (''Administrator'',''InventoryManager'') OR k.consultant_id=@employee)
          AND (@branch IS NULL OR @branch IN (t.from_branch_id,t.to_branch_id))
          AND (@search IS NULL OR t.status=@search OR CONVERT(varchar(20),t.transfer_id)=@search)
        ORDER BY t.transfer_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''branches''
        SELECT branch_id,branch_code,city FROM dbo.Branch WHERE is_active=1 ORDER BY branch_code;
    ELSE IF @area=''variants''
        SELECT v.variant_id,k.name AS make_name,m.model_name,v.variant_name,v.list_price,k.make_id,m.model_id
        FROM dbo.Variant v JOIN dbo.VehicleModel m ON m.model_id=v.model_id JOIN dbo.Make k ON k.make_id=m.make_id
        ORDER BY k.name,m.model_name,v.variant_name;
    ELSE IF @area=''jobs'' AND @role=''WorkshopManager''
        SELECT q.branch_id,q.workshop_id,q.service_job_id,q.job_no,q.bay_no,q.job_type,q.priority,q.status,q.opened_at,q.promised_at,
               cv.warranty_expires_on
        FROM dbo.vw_Workshop_JobBoard q JOIN dbo.ServiceJob j ON j.service_job_id=q.service_job_id
        JOIN dbo.CustomerVehicle cv ON cv.customer_vehicle_id=j.customer_vehicle_id
        WHERE (@branch IS NULL OR q.branch_id=@branch)
          AND (@search IS NULL OR q.status=@search OR q.priority=@search OR q.job_type=@search OR q.job_no LIKE @search+''%'')
        ORDER BY q.opened_at DESC,q.service_job_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''jobs''
    BEGIN
        IF @role<>''Administrator'' THROW 50012,''Use the branch-scoped workshop board.'',1;
        SELECT w.branch_id,w.workshop_id,j.service_job_id,j.job_no,j.bay_no,j.job_type,j.priority,j.status,j.opened_at,j.promised_at
        FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        WHERE j.status IN (''Queued'',''InProgress'',''WaitingParts'') AND (@branch IS NULL OR w.branch_id=@branch)
          AND (@search IS NULL OR j.status=@search OR j.priority=@search OR j.job_type=@search OR j.job_no LIKE @search+''%'')
        ORDER BY j.opened_at DESC,j.service_job_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    END
    ELSE IF @area=''bays''
        SELECT b.branch_id,b.branch_code,w.workshop_id,w.name AS workshop_name,s.bay_no,s.bay_type,s.bay_status AS status
        FROM dbo.ServiceBay s JOIN dbo.Workshop w ON w.workshop_id=s.workshop_id
        JOIN dbo.Branch b ON b.branch_id=w.branch_id
        WHERE w.is_active=1 AND (@role=''Administrator'' OR (@role=''WorkshopManager'' AND w.branch_id=@home))
          AND (@branch IS NULL OR w.branch_id=@branch)
          AND (@search IS NULL OR s.bay_status=@search OR s.bay_type=@search OR w.name LIKE @search+''%'')
        ORDER BY b.branch_code,w.workshop_id,s.bay_no OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''sales-report''
    BEGIN
        IF @role NOT IN (''Administrator'',''FinanceOfficer'') THROW 50012,''The company sales report is restricted.'',1;
        SELECT branch_id,branch_code,model_id,make_name,model_name,delivered_sales,invoiced_sales_pkr
        FROM dbo.vw_Report_SalesByBranchModel
        WHERE (@branch IS NULL OR branch_id=@branch)
          AND (@search IS NULL OR make_name LIKE @search+''%'' OR model_name LIKE @search+''%'')
        ORDER BY delivered_sales DESC,branch_code,model_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    END
    ELSE IF @area=''my-sales''
        SELECT b.branch_id,b.branch_code,CONVERT(date,DATEFROMPARTS(YEAR(k.booked_at),MONTH(k.booked_at),1)) AS month_start,
               COUNT(*) AS bookings,SUM(CASE WHEN k.status=''Delivered'' THEN 1 ELSE 0 END) AS delivered_sales
        FROM dbo.Booking k JOIN dbo.Branch b ON b.branch_id=k.branch_id
        WHERE @role=''SalesConsultant'' AND k.consultant_id=@employee AND (@branch IS NULL OR k.branch_id=@branch)
          AND (@search IS NULL OR CONVERT(char(7),k.booked_at,120)=@search)
        GROUP BY b.branch_id,b.branch_code,DATEFROMPARTS(YEAR(k.booked_at),MONTH(k.booked_at),1)
        ORDER BY month_start DESC,b.branch_code OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''stock''
        SELECT branch_id,branch_code,item_id,sku,item_name,item_type,qty_on_hand,qty_reserved,available_qty,reorder_level
        FROM dbo.vw_Inventory_BranchStock
        WHERE (@branch IS NULL OR branch_id=@branch)
          AND (@search IS NULL OR sku LIKE @search+''%'' OR item_name LIKE @search+''%'' OR item_type=@search OR CONVERT(varchar(20),item_id)=@search)
        ORDER BY branch_code,item_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''stock-movements''
        SELECT m.movement_id,b.branch_id,b.branch_code,m.item_id,i.sku,m.movement_type,m.quantity,
               m.procurement_order_id,m.moved_at
        FROM dbo.StockMovement m JOIN dbo.Branch b ON b.branch_id=m.branch_id
        JOIN dbo.InventoryItem i ON i.item_id=m.item_id
        WHERE @role IN (''Administrator'',''InventoryManager'') AND (@branch IS NULL OR m.branch_id=@branch)
          AND (@search IS NULL OR m.item_id=TRY_CONVERT(int,@search) OR m.movement_type=@search OR i.sku=@search)
        ORDER BY m.movement_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''stock-alerts''
        SELECT a.alert_id,b.branch_id,b.branch_code,a.alert_type,a.severity,a.item_id,a.variant_id,a.raised_at
        FROM dbo.SystemAlert a JOIN dbo.Branch b ON b.branch_id=a.branch_id
        WHERE @role IN (''Administrator'',''InventoryManager'') AND a.alert_type IN (''LowStock'',''LowVehicleStock'')
          AND a.acknowledged_at IS NULL AND (@branch IS NULL OR a.branch_id=@branch)
          AND (@search IS NULL OR a.alert_type=@search OR a.item_id=TRY_CONVERT(int,@search))
        ORDER BY a.alert_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''staff''
        SELECT u.app_user_id,u.username,r.role_name,b.branch_id,b.branch_code,
               CASE WHEN u.is_active=0 THEN ''Inactive'' WHEN u.locked_until>SYSUTCDATETIME() THEN ''Locked'' ELSE ''Active'' END AS status
        FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id JOIN dbo.Employee e ON e.employee_id=u.employee_id
        JOIN dbo.Branch b ON b.branch_id=e.branch_id
        WHERE @role=''Administrator'' AND (@branch IS NULL OR b.branch_id=@branch)
          AND (@search IS NULL OR u.username LIKE @search+''%'' OR r.role_name=@search OR u.app_user_id=TRY_CONVERT(int,@search))
        ORDER BY u.username,u.app_user_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''branch-register''
        SELECT b.branch_id,b.branch_code,b.name,b.branch_type,b.city,CASE WHEN b.is_active=1 THEN ''Active'' ELSE ''Inactive'' END AS status
        FROM dbo.Branch b
        WHERE @role=''Administrator'' AND (@branch IS NULL OR b.branch_id=@branch)
          AND (@search IS NULL OR b.branch_code=@search OR b.name LIKE @search+''%'' OR b.city LIKE @search+''%'')
        ORDER BY b.branch_code,b.branch_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''employees''
        SELECT e.employee_id,e.employee_no,e.first_name,e.last_name,e.job_title,b.branch_id,b.branch_code,
               CASE WHEN e.is_active=1 THEN ''Active'' ELSE ''Inactive'' END AS status
        FROM dbo.Employee e JOIN dbo.Branch b ON b.branch_id=e.branch_id
        WHERE @role=''Administrator'' AND (@branch IS NULL OR e.branch_id=@branch)
          AND (@search IS NULL OR e.employee_id=TRY_CONVERT(int,@search) OR e.employee_no=@search
            OR e.first_name LIKE @search+''%'' OR e.last_name LIKE @search+''%'')
        ORDER BY e.employee_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''audit''
        SELECT a.audit_id,a.table_name,a.operation,a.key_value,a.app_user_id,a.logged_at
        FROM dbo.AuditLog a
        WHERE @role=''Administrator''
          AND (@search IS NULL OR a.table_name=@search OR a.operation=@search OR a.audit_id=TRY_CONVERT(bigint,@search))
        ORDER BY a.audit_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''ledger''
        SELECT branch_id,branch_code,month_start,category,ledger_postings,inflow_pkr,outflow_pkr,net_cash_pkr
        FROM dbo.vw_Finance_LedgerSummary
        WHERE (@branch IS NULL OR branch_id=@branch)
          AND (@search IS NULL OR category=@search OR CONVERT(varchar(10),month_start,23) LIKE @search+''%'')
        ORDER BY month_start DESC,branch_code,category OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''tradeins''
        SELECT v.valuation_id,v.inquiry_id,b.branch_code,v.registration_no,v.model_year,v.status,
               v.offered_price AS offered_pkr,v.valid_until,v.resulting_vehicle_id
        FROM dbo.TradeInValuation v JOIN dbo.Inquiry i ON i.inquiry_id=v.inquiry_id
        JOIN dbo.Branch b ON b.branch_id=i.preferred_branch_id
        WHERE (@role=''Administrator'' OR @role=''InventoryManager'' AND i.preferred_branch_id=@home
               OR @role=''SalesConsultant'' AND v.evaluator_employee_id=@employee)
          AND (@branch IS NULL OR @branch=i.preferred_branch_id)
          AND (@search IS NULL OR @search=v.status OR v.valuation_id=TRY_CONVERT(int,@search))
        ORDER BY v.valuation_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''job-parts''
        SELECT p.service_job_id,p.item_id,i.sku,b.branch_code,p.qty_issued,p.qty_consumed,p.qty_returned,
               p.qty_issued-p.qty_consumed-p.qty_returned AS outstanding_quantity
        FROM dbo.ServiceJobPart p JOIN dbo.InventoryItem i ON i.item_id=p.item_id
        JOIN dbo.ServiceJob j ON j.service_job_id=p.service_job_id JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        JOIN dbo.Branch b ON b.branch_id=w.branch_id
        WHERE (@role=''Administrator'' OR @role=''WorkshopManager'' AND w.branch_id=@home)
          AND (@branch IS NULL OR @branch=w.branch_id)
          AND (@search IS NULL OR p.service_job_id=TRY_CONVERT(int,@search) OR i.sku=@search)
        ORDER BY p.service_job_id DESC,p.item_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''procurement''
        SELECT o.procurement_order_id,o.po_no,o.order_type,b.branch_code,o.supplier_id,o.status,
               l.line_no,l.item_id,i.sku,l.variant_id,l.quantity AS ordered_quantity,
               l.qty_received AS received_quantity,l.quantity-l.qty_received AS outstanding_quantity,
               o.ordered_at,o.received_at,
               CONVERT(bit,CASE WHEN @role IN (''Administrator'',''InventoryManager'') AND b.is_active=1
                 AND o.status=''Ordered'' AND o.ordered_at IS NOT NULL AND l.qty_received<l.quantity
                 AND (@role=''Administrator'' OR o.branch_id=@home) THEN 1 ELSE 0 END) AS can_receive
        FROM dbo.ProcurementOrder o JOIN dbo.Branch b ON b.branch_id=o.branch_id
        JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=o.procurement_order_id
        LEFT JOIN dbo.InventoryItem i ON i.item_id=l.item_id
        WHERE (@branch IS NULL OR o.branch_id=@branch)
          AND (@search IS NULL OR o.status=@search OR o.po_no LIKE @search+''%''
            OR CONVERT(varchar(20),o.procurement_order_id)=@search)
        ORDER BY o.procurement_order_id DESC,l.line_no OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE IF @area=''suppliers''
        SELECT supplier_id,name,supplier_type,city FROM dbo.Supplier
        WHERE is_active=1 AND supplier_type IN (''PartsDistributor'',''AccessoryVendor'',''Manufacturer'')
          AND (@search IS NULL OR name LIKE @search+''%'' OR CONVERT(varchar(20),supplier_id)=@search)
        ORDER BY name,supplier_id OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebWriteOutcome
    @procedure_name sysname, @started datetime2(3), @actor int, @error int
AS
BEGIN
    SET NOCOUNT ON;
    IF @error IS NULL
        INSERT dbo.TransactionLog(procedure_name,outcome,app_user_id,started_at)
        VALUES (@procedure_name,''Committed'',@actor,@started);
    ELSE
    BEGIN TRY
        INSERT dbo.TransactionLog(procedure_name,outcome,error_number,error_message,app_user_id,started_at)
        VALUES (@procedure_name,''RolledBack'',@error,N''The operation was rolled back.'',@actor,@started);
    END TRY
    BEGIN CATCH
        RETURN;
    END CATCH;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebScheduleTestDrive
    @inquiry_id bigint, @vehicle_id int, @scheduled_at datetime2(3), @test_drive_id int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@employee int,@home int,@role varchar(30),@error int,
            @started datetime2(3)=SYSUTCDATETIME(),@owner int,@branch int;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''testdrive.create'',@actor OUTPUT,@employee OUTPUT,@home OUTPUT,@role OUTPUT;
        SELECT @owner=a.consultant_id,@branch=i.preferred_branch_id
        FROM dbo.Inquiry i WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.ConsultantAssignment a WITH (UPDLOCK,HOLDLOCK) ON a.inquiry_id=i.inquiry_id AND a.ended_at IS NULL
        JOIN dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) ON v.vehicle_id=@vehicle_id
          AND v.current_branch_id=i.preferred_branch_id AND v.variant_id=i.variant_id AND v.status=''Available''
        WHERE i.inquiry_id=@inquiry_id AND i.inquiry_type<>''Service'' AND i.status IN (''Contacted'',''TestDrive'',''Negotiation'');
        IF @owner IS NULL THROW 50015,''An assigned sales lead and a matching available vehicle at its branch are required.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''testdrive.create'',@branch_id=@branch,@owner_employee_id=@owner;
        IF @scheduled_at IS NULL OR @scheduled_at<=@started THROW 50013,''Schedule the test drive for a future time.'',1;
        SET @test_drive_id=NULL;
        SELECT @test_drive_id=test_drive_id FROM dbo.TestDrive
        WHERE inquiry_id=@inquiry_id AND vehicle_id=@vehicle_id AND scheduled_at=@scheduled_at AND status=''Scheduled'';
        IF @test_drive_id IS NULL
        BEGIN
            INSERT dbo.TestDrive(inquiry_id,vehicle_id,consultant_id,scheduled_at)
            VALUES (@inquiry_id,@vehicle_id,@owner,@scheduled_at);
            SET @test_drive_id=SCOPE_IDENTITY();
            UPDATE dbo.Inquiry SET status=''TestDrive'',status_changed_at=@started
            WHERE inquiry_id=@inquiry_id AND status=''Contacted'';
        END;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebScheduleTestDrive'',@started,@actor,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebScheduleTestDrive'',@started,@actor,@error;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebContactInquiry @inquiry_id bigint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@employee int,@home int,@role varchar(30),@error int,@started datetime2(3)=SYSUTCDATETIME();
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''inquiry.update'',@actor OUTPUT,@employee OUTPUT,@home OUTPUT,@role OUTPUT;
        UPDATE i SET status=''Contacted'',status_changed_at=@started
        FROM dbo.Inquiry i
        WHERE i.inquiry_id=@inquiry_id
          AND (@role=''Administrator'' OR (@role=''WorkshopManager'' AND i.inquiry_type=''Service'' AND i.preferred_branch_id=@home)
            OR (@role=''SalesConsultant'' AND EXISTS (SELECT 1 FROM dbo.ConsultantAssignment a WITH (UPDLOCK,HOLDLOCK)
                WHERE a.inquiry_id=i.inquiry_id AND a.consultant_id=@employee AND a.ended_at IS NULL)));
        IF @@ROWCOUNT=0 THROW 50012,''This lead is outside your work queue.'',1;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebContactInquiry'',@started,@actor,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebContactInquiry'',@started,@actor,@error;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebUpdateTestDrive
    @test_drive_id int,@start bit,@odometer_km int,@licence nvarchar(40)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@employee int,@role varchar(30),@error int,@started datetime2(3)=SYSUTCDATETIME(),
            @owner int,@inquiry bigint,@status varchar(10),@old_odometer int,@cipher varbinary(256);
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''testdrive.update'',@actor OUTPUT,@employee OUTPUT,@role=@role OUTPUT;
        SELECT @owner=consultant_id,@inquiry=inquiry_id,@status=status,@old_odometer=odometer_start_km
        FROM dbo.TestDrive WITH (UPDLOCK,HOLDLOCK) WHERE test_drive_id=@test_drive_id;
        IF @owner IS NULL OR (@role=''SalesConsultant'' AND @owner<>@employee)
            THROW 50012,''This test drive is outside your work queue.'',1;
        IF @start IS NULL OR @odometer_km IS NULL OR @odometer_km<0 OR (@start=1 AND NULLIF(TRIM(@licence),N'''') IS NULL)
            THROW 50013,''Enter valid mileage and a licence for the driver when starting.'',1;
        IF @start=1
        BEGIN
            IF @status<>''Scheduled'' THROW 50026,''Only a scheduled test drive can start.'',1;
            EXEC dbo.usp_EncryptLeaseReference @licence,@cipher OUTPUT;
            UPDATE dbo.TestDrive SET status=''InProgress'',started_at=@started,driving_licence_enc=@cipher,odometer_start_km=@odometer_km
            WHERE test_drive_id=@test_drive_id;
        END
        ELSE
        BEGIN
            IF @status<>''InProgress'' THROW 50026,''Only a test drive in progress can be completed.'',1;
            IF @odometer_km<@old_odometer THROW 50013,''Return mileage must be at least the starting mileage.'',1;
            UPDATE dbo.TestDrive SET status=''Completed'',ended_at=@started,odometer_end_km=@odometer_km
            WHERE test_drive_id=@test_drive_id;
            UPDATE dbo.Inquiry SET status=''Negotiation'',status_changed_at=@started WHERE inquiry_id=@inquiry AND status=''TestDrive'';
        END;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebUpdateTestDrive'',@started,@actor,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebUpdateTestDrive'',@started,@actor,@error;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebDeliverBooking
    @booking_id int,@documents_handed bit,@odometer_km int,@registration_no varchar(15)=NULL,
    @delivery_id int OUTPUT,@customer_vehicle_id int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_DeliverVehicle @booking_id,@documents_handed,@odometer_km,@registration_no,@delivery_id OUTPUT;
        DECLARE @vehicle int,@customer int,@model_year smallint;
        SELECT @vehicle=k.vehicle_id,@customer=i.customer_id,@model_year=v.model_year
        FROM dbo.Booking k JOIN dbo.Inquiry i ON i.inquiry_id=k.inquiry_id JOIN dbo.Vehicle v ON v.vehicle_id=k.vehicle_id
        WHERE k.booking_id=@booking_id;
        SET @customer_vehicle_id=NULL;
        SELECT @customer_vehicle_id=customer_vehicle_id FROM dbo.CustomerVehicle WITH (UPDLOCK,HOLDLOCK)
        WHERE vehicle_id=@vehicle AND customer_id=@customer;
        IF @customer_vehicle_id IS NULL
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.CustomerVehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle)
                THROW 50022,''The vehicle is already registered to another customer.'',1;
            INSERT dbo.CustomerVehicle(customer_id,vehicle_id,registration_no,model_year)
            VALUES (@customer,@vehicle,@registration_no,@model_year);
            SET @customer_vehicle_id=SCOPE_IDENTITY();
        END;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebTransferParts
    @item_id int, @from_branch_id int, @to_branch_id int, @quantity int, @transfer_ref uniqueidentifier
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@error int,@lock int,@started datetime2(3)=SYSUTCDATETIME(),
            @resource nvarchar(255)=CONCAT(N''SCMS.StockTransfer.'',@transfer_ref);
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''stock.transfer'',@actor OUTPUT;
        IF @transfer_ref IS NULL OR @quantity IS NULL OR @quantity<=0 OR @from_branch_id=@to_branch_id
           OR NOT EXISTS(SELECT 1 FROM dbo.InventoryItem WHERE item_id=@item_id AND is_active=1)
           OR (SELECT COUNT(*) FROM dbo.Branch WHERE branch_id IN (@from_branch_id,@to_branch_id) AND is_active=1)<>2
            THROW 50013,''Choose an active item, two different active branches and a positive quantity.'',1;
        EXEC @lock=sys.sp_getapplock @Resource=@resource,@LockMode=''Exclusive'',@LockOwner=''Transaction'',@LockTimeout=10000;
        IF @lock<0 THROW 50023,''Could not obtain the stock transfer lock.'',1;
        IF EXISTS(SELECT 1 FROM dbo.StockMovement WHERE transfer_ref=@transfer_ref)
        BEGIN
            IF (SELECT COUNT(*) FROM dbo.StockMovement WHERE transfer_ref=@transfer_ref AND item_id=@item_id
                  AND quantity=@quantity AND performed_by_user_id=@actor
                  AND ((movement_type=''TransferOut'' AND branch_id=@from_branch_id AND counterpart_branch_id=@to_branch_id)
                    OR (movement_type=''TransferIn'' AND branch_id=@to_branch_id AND counterpart_branch_id=@from_branch_id)))<>2
                THROW 50022,''The transfer reference already identifies another operation.'',1;
        END
        ELSE
            INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,counterpart_branch_id,transfer_ref,performed_by_user_id)
            VALUES(@item_id,@from_branch_id,''TransferOut'',@quantity,@to_branch_id,@transfer_ref,@actor),
                  (@item_id,@to_branch_id,''TransferIn'',@quantity,@from_branch_id,@transfer_ref,@actor);
        EXEC dbo.usp_WebWriteOutcome ''usp_WebTransferParts'',@started,@actor,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebTransferParts'',@started,@actor,@error;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebCreatePartsOrder
    @po_no varchar(20),@supplier_id int,@branch_id int,@item_id int,@quantity int,@unit_cost decimal(14,2),
    @procurement_order_id int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@error int,@started datetime2(3)=SYSUTCDATETIME();
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''procurement.create'',@actor OUTPUT;
        IF ISNULL(@po_no,'''') NOT LIKE ''PO-_%'' OR ISNULL(@quantity,0)<=0 OR ISNULL(@unit_cost,0)<=0
           OR @quantity*@unit_cost>999999999999.99
            THROW 50013,''Enter a reference, positive quantity and valid unit cost.'',1;
        IF NOT EXISTS(SELECT 1 FROM dbo.Supplier WHERE supplier_id=@supplier_id AND is_active=1
                         AND supplier_type IN (''PartsDistributor'',''AccessoryVendor'',''Manufacturer''))
           OR NOT EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_id=@branch_id AND is_active=1)
           OR NOT EXISTS(SELECT 1 FROM dbo.InventoryItem WHERE item_id=@item_id AND is_active=1)
            THROW 50014,''The supplier, branch or item is unavailable.'',1;
        SET @procurement_order_id=NULL;
        SELECT @procurement_order_id=procurement_order_id FROM dbo.ProcurementOrder WITH (UPDLOCK,HOLDLOCK) WHERE po_no=@po_no;
        IF @procurement_order_id IS NULL
        BEGIN
            INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,created_by_user_id,created_at)
            VALUES (@po_no,@supplier_id,@branch_id,''Parts'',@actor,@started);
            SET @procurement_order_id=SCOPE_IDENTITY();
            INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
            VALUES (@procurement_order_id,1,@item_id,@quantity,@unit_cost);
        END
        ELSE IF NOT EXISTS (
            SELECT 1 FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=o.procurement_order_id
            WHERE o.procurement_order_id=@procurement_order_id AND o.order_type=''Parts'' AND o.created_by_user_id=@actor
              AND o.supplier_id=@supplier_id AND o.branch_id=@branch_id
              AND l.line_no=1 AND l.item_id=@item_id AND l.quantity=@quantity AND l.unit_cost=@unit_cost
              AND NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrderLine x WHERE x.procurement_order_id=o.procurement_order_id AND x.line_no<>1))
            THROW 50022,''The order reference already identifies another operation.'',1;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebCreatePartsOrder'',@started,@actor,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebCreatePartsOrder'',@started,@actor,@error;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRequestPartsOrder
    @procurement_order_id int,@reason nvarchar(500),@approval_request_id int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@error int,@branch int,@policy int,@status varchar(15),@amount decimal(38,2),
            @started datetime2(3)=SYSUTCDATETIME();
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''approval.request.procurement'',@actor OUTPUT;
        SELECT @branch=branch_id,@status=status FROM dbo.ProcurementOrder WITH (UPDLOCK,HOLDLOCK)
        WHERE procurement_order_id=@procurement_order_id AND order_type=''Parts'';
        IF @branch IS NULL THROW 50014,''Parts order was not found.'',1;
        IF NULLIF(TRIM(@reason),N'''') IS NULL THROW 50013,''Enter a reason for the parts request.'',1;
        SET @approval_request_id=NULL;
        IF @status=''PendingApproval''
            SELECT @approval_request_id=approval_request_id FROM dbo.ApprovalRequest
            WHERE procurement_order_id=@procurement_order_id AND status=''Pending'' AND requested_by_user_id=@actor AND reason=@reason;
        IF @approval_request_id IS NULL
        BEGIN
            IF @status<>''Draft'' THROW 50015,''Only a draft parts order can enter approval.'',1;
            SELECT @amount=SUM(quantity*unit_cost) FROM dbo.ProcurementOrderLine WITH (UPDLOCK,HOLDLOCK)
            WHERE procurement_order_id=@procurement_order_id;
            IF ISNULL(@amount,0)<=0 OR @amount>999999999999.99 THROW 50013,''The parts order total is invalid.'',1;
            SELECT @policy=policy_id FROM dbo.ApprovalPolicy WHERE request_type=''Procurement'' AND is_active=1;
            IF @policy IS NULL THROW 50018,''An active procurement approval policy is required.'',1;
            UPDATE dbo.ProcurementOrder SET status=''PendingApproval'' WHERE procurement_order_id=@procurement_order_id;
            INSERT dbo.ApprovalRequest(request_type,policy_id,requested_by_user_id,branch_id,procurement_order_id,requested_amount,reason)
            VALUES (''Procurement'',@policy,@actor,@branch,@procurement_order_id,@amount,@reason);
            SET @approval_request_id=SCOPE_IDENTITY();
        END;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebRequestPartsOrder'',@started,@actor,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebRequestPartsOrder'',@started,@actor,@error;
        THROW;
    END CATCH
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebIssueCapability
    @user_id int, @credential_version varchar(23), @role varchar(30), @payload nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ROWCOUNT 0;
    IF @@TRANCOUNT<>0 OR (@@OPTIONS & 2)<>0
        THROW 50012,''Capability issuance requires autocommit.'',1;
    IF @payload IS NULL OR DATALENGTH(@payload)>16384 OR ISJSON(@payload)<>1
        THROW 50013,''Invalid operation payload.'',1;

    DECLARE @token varbinary(32)=CRYPT_GEN_RANDOM(32);
    DECLARE @now datetime2(3)=SYSUTCDATETIME();
    IF @token IS NULL THROW 50013,''Could not issue an operation credential.'',1;
    DELETE dbo.WebCapability WHERE expires_at<=@now;
    INSERT dbo.WebCapability(token_hash,payload_hash,app_user_id,role_name,credential_version,expires_at)
    SELECT HASHBYTES(''SHA2_256'',@token),HASHBYTES(''SHA2_256'',@payload),u.app_user_id,r.role_name,
           u.password_changed_at,DATEADD(second,30,@now)
    FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
    JOIN dbo.Employee e ON e.employee_id=u.employee_id JOIN dbo.Branch b ON b.branch_id=e.branch_id
    WHERE u.app_user_id=@user_id AND u.password_changed_at=TRY_CONVERT(datetime2(3),@credential_version,121)
      AND r.role_name=@role AND u.is_active=1 AND e.is_active=1 AND b.is_active=1
      AND (u.locked_until IS NULL OR u.locked_until<=@now);
    IF @@ROWCOUNT<>1 THROW 50011,''An active authenticated user is required.'',1;
    SELECT CONVERT(varchar(64),@token,2) AS token;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebEditProfile
    @profile varchar(8), @id int, @name nvarchar(max), @last_name nvarchar(max)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @actor int,@role varchar(30),@error int,@started datetime2(3)=SYSUTCDATETIME(),
            @permission varchar(100)=CASE @profile WHEN ''Branch'' THEN ''branch.update'' WHEN ''Employee'' THEN ''employee.update'' END;
    DECLARE @changed table (id int);
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow @permission,@actor OUTPUT,@role=@role OUTPUT;
        IF @role<>''Administrator'' THROW 50012,''Only Administrator can edit profiles.'',1;
        SET @name=TRIM(@name);
        SET @last_name=TRIM(@last_name);
        IF @profile IS NULL OR @id IS NULL OR @id<1 OR @name IS NULL OR LEN(@name)=0
           OR (@profile=''Branch'' AND (LEN(@name)<3 OR DATALENGTH(@name)>200 OR @last_name IS NOT NULL
               OR CONVERT(varbinary(max),CONVERT(nvarchar(max),CONVERT(varchar(max),@name)))<>CONVERT(varbinary(max),@name)))
           OR (@profile=''Employee'' AND (DATALENGTH(@name)>100 OR @last_name IS NULL OR LEN(@last_name)=0 OR DATALENGTH(@last_name)>100))
            THROW 50013,''Enter a valid profile name.'',1;
        IF @profile=''Branch''
        BEGIN
            UPDATE dbo.Branch SET name=CONVERT(varchar(100),@name)
            OUTPUT inserted.branch_id INTO @changed
            WHERE branch_id=@id AND CONVERT(varbinary(100),name)<>CONVERT(varbinary(100),CONVERT(varchar(100),@name));
            IF @@ROWCOUNT=0 AND NOT EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_id=@id)
                THROW 50014,''Branch is unavailable.'',1;
        END
        ELSE
        BEGIN
            UPDATE dbo.Employee SET first_name=@name,last_name=@last_name
            OUTPUT inserted.employee_id INTO @changed
            WHERE employee_id=@id AND (CONVERT(varbinary(100),first_name)<>CONVERT(varbinary(100),@name)
              OR CONVERT(varbinary(100),last_name)<>CONVERT(varbinary(100),@last_name));
            IF @@ROWCOUNT=0 AND NOT EXISTS(SELECT 1 FROM dbo.Employee WHERE employee_id=@id)
                THROW 50014,''Employee is unavailable.'',1;
        END;
        INSERT dbo.AuditLog(table_name,operation,key_value,app_user_id)
        SELECT @profile,''UPDATE'',CONVERT(varchar(100),id),@actor FROM @changed;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebEditProfile'',@started,@actor,NULL;
        COMMIT;
        SELECT @id AS saved_id;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WebWriteOutcome ''usp_WebEditProfile'',@started,@actor,@error;
        THROW;
    END CATCH;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebDispatch
    @role varchar(30), @operation varchar(24), @arguments nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    IF @operation=''read''
    BEGIN
        DECLARE @area varchar(20),@branch int,@offset int,@search nvarchar(60);
        SELECT @area=j.area,@branch=j.branch,@offset=j.[offset],@search=j.search
        FROM OPENJSON(@arguments) WITH (area varchar(20),branch int,[offset] int,search nvarchar(60)) j;
        EXEC dbo.usp_WebRead @area,@branch,@offset,@search;
    END
    ELSE IF @operation IN (''edit-branch'',''edit-employee'') AND @role=''Administrator''
    BEGIN
        DECLARE @profile varchar(8)=CASE @operation WHEN ''edit-branch'' THEN ''Branch'' ELSE ''Employee'' END,
                @profile_id int,@profile_name nvarchar(max),@profile_last_name nvarchar(max);
        SELECT @profile_id=j.profile_id,@profile_name=j.name,@profile_last_name=j.last_name
        FROM OPENJSON(@arguments) WITH (profile_id int,name nvarchar(max),last_name nvarchar(max)) j;
        EXEC dbo.usp_WebEditProfile @profile,@profile_id,@profile_name,@profile_last_name;
    END
    ELSE IF @operation=''inquiry'' AND @role IN (''Administrator'',''SalesConsultant'',''WorkshopManager'')
    BEGIN
        DECLARE @customer_id_inquiry int,
                @branch_id_inquiry int,
                @variant_id_inquiry int,
                @inquiry_type_inquiry varchar(30),
                @channel_inquiry varchar(30),
                @payment_preference_inquiry varchar(30),
                @budget_pkr_inquiry decimal(14,2),
                @out_inquiry_id_inquiry bigint;
        SELECT @customer_id_inquiry=j.customer_id,
               @branch_id_inquiry=j.branch_id,
               @variant_id_inquiry=j.variant_id,
               @inquiry_type_inquiry=j.inquiry_type,
               @channel_inquiry=j.channel,
               @payment_preference_inquiry=j.payment_preference,
               @budget_pkr_inquiry=j.budget_pkr
        FROM OPENJSON(@arguments) WITH (customer_id int,branch_id int,variant_id int,inquiry_type varchar(30),channel varchar(30),payment_preference varchar(30),budget_pkr decimal(14,2)) j;
        EXEC dbo.usp_CreateInquiry
             @customer_id=@customer_id_inquiry,
             @branch_id=@branch_id_inquiry,
             @variant_id=@variant_id_inquiry,
             @inquiry_type=@inquiry_type_inquiry,
             @channel=@channel_inquiry,
             @payment_preference=@payment_preference_inquiry,
             @budget_pkr=@budget_pkr_inquiry,
             @inquiry_id=@out_inquiry_id_inquiry OUTPUT;
        SELECT @out_inquiry_id_inquiry AS inquiry_id;
    END
    ELSE IF @operation=''assign'' AND @role IN (''Administrator'')
    BEGIN
        DECLARE @inquiry_id_assign bigint,
                @branch_id_assign int,
                @out_assignment_id_assign int;
        SELECT @inquiry_id_assign=j.inquiry_id,
               @branch_id_assign=j.branch_id
        FROM OPENJSON(@arguments) WITH (inquiry_id bigint,branch_id int) j;
        EXEC dbo.usp_AssignConsultant
             @inquiry_id=@inquiry_id_assign,
             @branch_id=@branch_id_assign,
             @assignment_id=@out_assignment_id_assign OUTPUT;
        SELECT @out_assignment_id_assign AS assignment_id;
    END
    ELSE IF @operation=''contact'' AND @role IN (''Administrator'',''SalesConsultant'',''WorkshopManager'')
    BEGIN
        DECLARE @inquiry_id_contact bigint;
        SELECT @inquiry_id_contact=j.inquiry_id
        FROM OPENJSON(@arguments) WITH (inquiry_id bigint) j;
        EXEC dbo.usp_WebContactInquiry
             @inquiry_id=@inquiry_id_contact;
    END
    ELSE IF @operation=''schedule'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @inquiry_id_schedule bigint,
                @vehicle_id_schedule int,
                @scheduled_at_schedule datetime2(3),
                @out_test_drive_id_schedule int;
        SELECT @inquiry_id_schedule=j.inquiry_id,
               @vehicle_id_schedule=j.vehicle_id,
               @scheduled_at_schedule=j.scheduled_at
        FROM OPENJSON(@arguments) WITH (inquiry_id bigint,vehicle_id int,scheduled_at datetime2(3)) j;
        EXEC dbo.usp_WebScheduleTestDrive
             @inquiry_id=@inquiry_id_schedule,
             @vehicle_id=@vehicle_id_schedule,
             @scheduled_at=@scheduled_at_schedule,
             @test_drive_id=@out_test_drive_id_schedule OUTPUT;
        SELECT @out_test_drive_id_schedule AS test_drive_id;
    END
    ELSE IF @operation=''start'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @test_drive_id_start int,
                @odometer_km_start int,
                @licence_start nvarchar(100);
        SELECT @test_drive_id_start=j.test_drive_id,
               @odometer_km_start=j.odometer_km,
               @licence_start=j.licence
        FROM OPENJSON(@arguments) WITH (test_drive_id int,odometer_km int,licence nvarchar(100)) j;
        EXEC dbo.usp_WebUpdateTestDrive
             @test_drive_id=@test_drive_id_start,
             @odometer_km=@odometer_km_start,
             @licence=@licence_start,
             @start=1;
    END
    ELSE IF @operation=''complete'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @test_drive_id_complete int,
                @odometer_km_complete int;
        SELECT @test_drive_id_complete=j.test_drive_id,
               @odometer_km_complete=j.odometer_km
        FROM OPENJSON(@arguments) WITH (test_drive_id int,odometer_km int) j;
        EXEC dbo.usp_WebUpdateTestDrive
             @test_drive_id=@test_drive_id_complete,
             @odometer_km=@odometer_km_complete,
             @start=0;
    END
    ELSE IF @operation=''booking'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @inquiry_id_booking bigint,
                @vehicle_id_booking int,
                @branch_id_booking int,
                @booking_no_booking nvarchar(500),
                @agreed_price_booking decimal(14,2),
                @discount_amount_booking decimal(14,2),
                @payment_mode_booking varchar(30),
                @lease_bank_booking varchar(30),
                @out_booking_id_booking int;
        SELECT @inquiry_id_booking=j.inquiry_id,
               @vehicle_id_booking=j.vehicle_id,
               @branch_id_booking=j.branch_id,
               @booking_no_booking=j.booking_no,
               @agreed_price_booking=j.agreed_price,
               @discount_amount_booking=j.discount_amount,
               @payment_mode_booking=j.payment_mode,
               @lease_bank_booking=j.lease_bank
        FROM OPENJSON(@arguments) WITH (inquiry_id bigint,vehicle_id int,branch_id int,booking_no nvarchar(500),agreed_price decimal(14,2),discount_amount decimal(14,2),payment_mode varchar(30),lease_bank varchar(30)) j;
        EXEC dbo.usp_BookVehicle
             @inquiry_id=@inquiry_id_booking,
             @vehicle_id=@vehicle_id_booking,
             @branch_id=@branch_id_booking,
             @booking_no=@booking_no_booking,
             @agreed_price=@agreed_price_booking,
             @discount_amount=@discount_amount_booking,
             @payment_mode=@payment_mode_booking,
             @lease_bank=@lease_bank_booking,
             @booking_id=@out_booking_id_booking OUTPUT;
        SELECT @out_booking_id_booking AS booking_id;
    END
    ELSE IF @operation=''delivery'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @booking_id_delivery int,
                @documents_handed_delivery bit,
                @odometer_km_delivery int,
                @registration_no_delivery nvarchar(500),
                @out_delivery_id_delivery int,
                @out_customer_vehicle_id_delivery int;
        SELECT @booking_id_delivery=j.booking_id,
               @documents_handed_delivery=j.documents_handed,
               @odometer_km_delivery=j.odometer_km,
               @registration_no_delivery=j.registration_no
        FROM OPENJSON(@arguments) WITH (booking_id int,documents_handed bit,odometer_km int,registration_no nvarchar(500)) j;
        EXEC dbo.usp_WebDeliverBooking
             @booking_id=@booking_id_delivery,
             @documents_handed=@documents_handed_delivery,
             @odometer_km=@odometer_km_delivery,
             @registration_no=@registration_no_delivery,
             @delivery_id=@out_delivery_id_delivery OUTPUT,
             @customer_vehicle_id=@out_customer_vehicle_id_delivery OUTPUT;
        SELECT @out_delivery_id_delivery AS delivery_id,@out_customer_vehicle_id_delivery AS customer_vehicle_id;
    END
    ELSE IF @operation=''discount'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @booking_id_discount int,
                @discount_amount_discount decimal(14,2),
                @reason_discount nvarchar(500),
                @out_approval_request_id_discount int;
        SELECT @booking_id_discount=j.booking_id,
               @discount_amount_discount=j.discount_amount,
               @reason_discount=j.reason
        FROM OPENJSON(@arguments) WITH (booking_id int,discount_amount decimal(14,2),reason nvarchar(500)) j;
        EXEC dbo.usp_RequestDiscount
             @booking_id=@booking_id_discount,
             @discount_amount=@discount_amount_discount,
             @reason=@reason_discount,
             @approval_request_id=@out_approval_request_id_discount OUTPUT;
        SELECT @out_approval_request_id_discount AS approval_request_id;
    END
    ELSE IF @operation=''refund'' AND @role IN (''Administrator'',''SalesConsultant'',''FinanceOfficer'')
    BEGIN
        DECLARE @booking_id_refund int,
                @reason_refund varchar(30),
                @out_approval_request_id_refund int;
        SELECT @booking_id_refund=j.booking_id,
               @reason_refund=j.reason
        FROM OPENJSON(@arguments) WITH (booking_id int,reason varchar(30)) j;
        EXEC dbo.usp_CancelBooking
             @booking_id=@booking_id_refund,
             @reason=@reason_refund,
             @approval_request_id=@out_approval_request_id_refund OUTPUT;
        SELECT @out_approval_request_id_refund AS approval_request_id;
    END
    ELSE IF @operation=''vehicle-transfer'' AND @role IN (''Administrator'',''SalesConsultant'',''InventoryManager'')
    BEGIN
        DECLARE @vehicle_id_vehicle_transfer int,
                @from_branch_id_vehicle_transfer int,
                @to_branch_id_vehicle_transfer int,
                @booking_id_vehicle_transfer int,
                @transport_cost_vehicle_transfer decimal(14,2),
                @reason_vehicle_transfer nvarchar(500),
                @out_transfer_id_vehicle_transfer int;
        SELECT @vehicle_id_vehicle_transfer=j.vehicle_id,
               @from_branch_id_vehicle_transfer=j.from_branch_id,
               @to_branch_id_vehicle_transfer=j.to_branch_id,
               @booking_id_vehicle_transfer=j.booking_id,
               @transport_cost_vehicle_transfer=j.transport_cost,
               @reason_vehicle_transfer=j.reason
        FROM OPENJSON(@arguments) WITH (vehicle_id int,from_branch_id int,to_branch_id int,booking_id int,transport_cost decimal(14,2),reason nvarchar(500)) j;
        EXEC dbo.usp_RequestTransfer
             @vehicle_id=@vehicle_id_vehicle_transfer,
             @from_branch_id=@from_branch_id_vehicle_transfer,
             @to_branch_id=@to_branch_id_vehicle_transfer,
             @booking_id=@booking_id_vehicle_transfer,
             @transport_cost=@transport_cost_vehicle_transfer,
             @reason=@reason_vehicle_transfer,
             @transfer_id=@out_transfer_id_vehicle_transfer OUTPUT;
        SELECT @out_transfer_id_vehicle_transfer AS transfer_id;
    END
    ELSE IF @operation=''dispatch'' AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @transfer_id_dispatch int,
                @carrier_dispatch nvarchar(500);
        SELECT @transfer_id_dispatch=j.transfer_id,
               @carrier_dispatch=j.carrier
        FROM OPENJSON(@arguments) WITH (transfer_id int,carrier nvarchar(500)) j;
        EXEC dbo.usp_DispatchTransfer
             @transfer_id=@transfer_id_dispatch,
             @carrier=@carrier_dispatch;
    END
    ELSE IF @operation=''receive'' AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @transfer_id_receive int;
        SELECT @transfer_id_receive=j.transfer_id
        FROM OPENJSON(@arguments) WITH (transfer_id int) j;
        EXEC dbo.usp_ReceiveTransfer
             @transfer_id=@transfer_id_receive;
    END
    ELSE IF @operation=''parts-transfer'' AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @item_id_parts_transfer int,
                @from_branch_id_parts_transfer int,
                @to_branch_id_parts_transfer int,
                @quantity_parts_transfer int,
                @transfer_ref_parts_transfer uniqueidentifier;
        SELECT @item_id_parts_transfer=j.item_id,
               @from_branch_id_parts_transfer=j.from_branch_id,
               @to_branch_id_parts_transfer=j.to_branch_id,
               @quantity_parts_transfer=j.quantity,
               @transfer_ref_parts_transfer=j.transfer_ref
        FROM OPENJSON(@arguments) WITH (item_id int,from_branch_id int,to_branch_id int,quantity int,transfer_ref uniqueidentifier) j;
        EXEC dbo.usp_WebTransferParts
             @item_id=@item_id_parts_transfer,
             @from_branch_id=@from_branch_id_parts_transfer,
             @to_branch_id=@to_branch_id_parts_transfer,
             @quantity=@quantity_parts_transfer,
             @transfer_ref=@transfer_ref_parts_transfer;
    END
    ELSE IF @operation=''parts-draft'' AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @po_no_parts_draft nvarchar(500),
                @supplier_id_parts_draft int,
                @branch_id_parts_draft int,
                @item_id_parts_draft int,
                @quantity_parts_draft int,
                @unit_cost_parts_draft decimal(14,2),
                @out_procurement_order_id_parts_draft int;
        SELECT @po_no_parts_draft=j.po_no,
               @supplier_id_parts_draft=j.supplier_id,
               @branch_id_parts_draft=j.branch_id,
               @item_id_parts_draft=j.item_id,
               @quantity_parts_draft=j.quantity,
               @unit_cost_parts_draft=j.unit_cost
        FROM OPENJSON(@arguments) WITH (po_no nvarchar(500),supplier_id int,branch_id int,item_id int,quantity int,unit_cost decimal(14,2)) j;
        EXEC dbo.usp_WebCreatePartsOrder
             @po_no=@po_no_parts_draft,
             @supplier_id=@supplier_id_parts_draft,
             @branch_id=@branch_id_parts_draft,
             @item_id=@item_id_parts_draft,
             @quantity=@quantity_parts_draft,
             @unit_cost=@unit_cost_parts_draft,
             @procurement_order_id=@out_procurement_order_id_parts_draft OUTPUT;
        SELECT @out_procurement_order_id_parts_draft AS procurement_order_id;
    END
    ELSE IF @operation=''parts-request'' AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @procurement_order_id_parts_request int,
                @reason_parts_request nvarchar(500),
                @out_approval_request_id_parts_request int;
        SELECT @procurement_order_id_parts_request=j.procurement_order_id,
               @reason_parts_request=j.reason
        FROM OPENJSON(@arguments) WITH (procurement_order_id int,reason nvarchar(500)) j;
        EXEC dbo.usp_WebRequestPartsOrder
             @procurement_order_id=@procurement_order_id_parts_request,
             @reason=@reason_parts_request,
             @approval_request_id=@out_approval_request_id_parts_request OUTPUT;
        SELECT @out_approval_request_id_parts_request AS approval_request_id;
    END
    ELSE IF @operation IN (''parts-receive'',''vehicle-receive'') AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @receive_order int,@receive_line int,@receive_quantity int,@expected_received int,
                @chassis nvarchar(4000),@engine nvarchar(4000),@colour nvarchar(4000),@model_year int;
        SELECT @receive_order=j.procurement_order_id,@receive_line=j.line_no,
               @receive_quantity=j.quantity,@expected_received=j.expected_received,
               @chassis=j.chassis_no,@engine=j.engine_no,@colour=j.colour,@model_year=j.model_year
        FROM OPENJSON(@arguments) WITH (procurement_order_id int,line_no int,quantity int,expected_received int,
             chassis_no nvarchar(4000),engine_no nvarchar(4000),colour nvarchar(4000),model_year int) j;
        IF @operation=''parts-receive''
        BEGIN
            IF @chassis IS NOT NULL OR @engine IS NOT NULL OR @colour IS NOT NULL OR @model_year IS NOT NULL
                THROW 50013,''Vehicle details belong to the vehicle receipt operation.'',1;
            EXEC dbo.usp_ReceiveProcurement @receive_order,@receive_line,@receive_quantity,@expected_received;
        END
        ELSE
            EXEC dbo.usp_ReceiveProcurement @receive_order,@receive_line,1,@expected_received,
                 @chassis,@engine,@colour,@model_year;
    END
    ELSE IF @operation=''service-job'' AND @role IN (''Administrator'',''WorkshopManager'')
    BEGIN
        DECLARE @customer_vehicle_id_service_job int,
                @branch_id_service_job int,
                @job_no_service_job nvarchar(500),
                @job_type_service_job varchar(30),
                @priority_service_job varchar(30),
                @odometer_km_service_job int,
                @promised_at_service_job datetime2(3),
                @complaint_service_job nvarchar(500),
                @inquiry_id_service_job bigint,
                @out_service_job_id_service_job int;
        SELECT @customer_vehicle_id_service_job=j.customer_vehicle_id,
               @branch_id_service_job=j.branch_id,
               @job_no_service_job=j.job_no,
               @job_type_service_job=j.job_type,
               @priority_service_job=j.priority,
               @odometer_km_service_job=j.odometer_km,
               @promised_at_service_job=j.promised_at,
               @complaint_service_job=j.complaint,
               @inquiry_id_service_job=j.inquiry_id
        FROM OPENJSON(@arguments) WITH (customer_vehicle_id int,branch_id int,job_no nvarchar(500),job_type varchar(30),priority varchar(30),odometer_km int,promised_at datetime2(3),complaint nvarchar(500),inquiry_id bigint) j;
        EXEC dbo.usp_OpenServiceJob
             @customer_vehicle_id=@customer_vehicle_id_service_job,
             @branch_id=@branch_id_service_job,
             @job_no=@job_no_service_job,
             @job_type=@job_type_service_job,
             @priority=@priority_service_job,
             @odometer_km=@odometer_km_service_job,
             @promised_at=@promised_at_service_job,
             @complaint=@complaint_service_job,
             @inquiry_id=@inquiry_id_service_job,
             @service_job_id=@out_service_job_id_service_job OUTPUT;
        SELECT @out_service_job_id_service_job AS service_job_id;
    END
    ELSE IF @operation=''issue-part'' AND @role IN (''Administrator'',''WorkshopManager'')
    BEGIN
        DECLARE @service_job_id_issue_part int,
                @item_id_issue_part int,
                @quantity_issue_part int,
                @unit_price_issue_part decimal(14,2);
        SELECT @service_job_id_issue_part=j.service_job_id,
               @item_id_issue_part=j.item_id,
               @quantity_issue_part=j.quantity,
               @unit_price_issue_part=j.unit_price
        FROM OPENJSON(@arguments) WITH (service_job_id int,item_id int,quantity int,unit_price decimal(14,2)) j;
        EXEC dbo.usp_IssuePart
             @service_job_id=@service_job_id_issue_part,
             @item_id=@item_id_issue_part,
             @quantity=@quantity_issue_part,
             @unit_price=@unit_price_issue_part;
    END
    ELSE IF @operation=''escalate'' AND @role IN (''Administrator'',''WorkshopManager'')
    BEGIN
        DECLARE @service_job_id_escalate int;
        SELECT @service_job_id_escalate=j.service_job_id
        FROM OPENJSON(@arguments) WITH (service_job_id int) j;
        EXEC dbo.usp_EscalateOverdueJobs
             @service_job_id=@service_job_id_escalate;
    END
    ELSE IF @operation=''payment'' AND @role IN (''Administrator'',''FinanceOfficer'')
    BEGIN
        DECLARE @receipt_no_payment nvarchar(500),
                @booking_id_payment int,
                @service_job_id_payment int,
                @payment_type_payment varchar(30),
                @method_payment varchar(30),
                @amount_payment decimal(14,2),
                @instrument_ref_payment nvarchar(500),
                @installment_no_payment int,
                @lease_reference_payment nvarchar(100),
                @out_payment_id_payment int;
        SELECT @receipt_no_payment=j.receipt_no,
               @booking_id_payment=j.booking_id,
               @service_job_id_payment=j.service_job_id,
               @payment_type_payment=j.payment_type,
               @method_payment=j.method,
               @amount_payment=j.amount,
               @instrument_ref_payment=j.instrument_ref,
               @installment_no_payment=j.installment_no,
               @lease_reference_payment=j.lease_reference
        FROM OPENJSON(@arguments) WITH (receipt_no nvarchar(500),booking_id int,service_job_id int,payment_type varchar(30),method varchar(30),amount decimal(14,2),instrument_ref nvarchar(500),installment_no int,lease_reference nvarchar(100)) j;
        EXEC dbo.usp_RecordPayment
             @receipt_no=@receipt_no_payment,
             @booking_id=@booking_id_payment,
             @service_job_id=@service_job_id_payment,
             @payment_type=@payment_type_payment,
             @method=@method_payment,
             @amount=@amount_payment,
             @instrument_ref=@instrument_ref_payment,
             @installment_no=@installment_no_payment,
             @lease_reference=@lease_reference_payment,
             @payment_id=@out_payment_id_payment OUTPUT;
        SELECT @out_payment_id_payment AS payment_id;
    END
    ELSE IF @operation=''expense'' AND @role IN (''Administrator'',''FinanceOfficer'')
    BEGIN
        DECLARE @branch_id_expense int,
                @category_expense varchar(30),
                @amount_expense decimal(14,2),
                @description_expense nvarchar(500),
                @employee_id_expense int,
                @out_txn_id_expense bigint;
        SELECT @branch_id_expense=j.branch_id,
               @category_expense=j.category,
               @amount_expense=j.amount,
               @description_expense=j.description,
               @employee_id_expense=j.employee_id
        FROM OPENJSON(@arguments) WITH (branch_id int,category varchar(30),amount decimal(14,2),description nvarchar(500),employee_id int) j;
        EXEC dbo.usp_RecordExpense
             @branch_id=@branch_id_expense,
             @category=@category_expense,
             @amount=@amount_expense,
             @description=@description_expense,
             @employee_id=@employee_id_expense,
             @txn_id=@out_txn_id_expense OUTPUT;
        SELECT @out_txn_id_expense AS txn_id;
    END
    ELSE IF @operation=''approve'' AND @role IN (''Administrator'',''FinanceOfficer'',''InventoryManager'')
    BEGIN
        DECLARE @approval_request_id_approve int,
                @comment_approve nvarchar(500);
        SELECT @approval_request_id_approve=j.approval_request_id,
               @comment_approve=j.comment
        FROM OPENJSON(@arguments) WITH (approval_request_id int,comment nvarchar(500)) j;
        EXEC dbo.usp_DecideApproval
             @approval_request_id=@approval_request_id_approve,
             @comment=@comment_approve,
             @approve=1;
    END
    ELSE IF @operation=''reject'' AND @role IN (''Administrator'',''FinanceOfficer'',''InventoryManager'')
    BEGIN
        DECLARE @approval_request_id_reject int,
                @comment_reject nvarchar(500);
        SELECT @approval_request_id_reject=j.approval_request_id,
               @comment_reject=j.comment
        FROM OPENJSON(@arguments) WITH (approval_request_id int,comment nvarchar(500)) j;
        EXEC dbo.usp_DecideApproval
             @approval_request_id=@approval_request_id_reject,
             @comment=@comment_reject,
             @approve=0;
    END
    ELSE IF @operation=''execute'' AND @role IN (''Administrator'',''FinanceOfficer'',''InventoryManager'')
    BEGIN
        DECLARE @approval_request_id_execute int;
        SELECT @approval_request_id_execute=j.approval_request_id
        FROM OPENJSON(@arguments) WITH (approval_request_id int) j;
        EXEC dbo.usp_ExecuteApproval
             @approval_request_id=@approval_request_id_execute;
    END
    ELSE IF @operation=''tradein-valuation'' AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @vi bigint,@reg varchar(15),@vin varchar(17),@gap_model_year smallint,@km int,@gap_grade char(1),
                @gap_offer decimal(14,2),@gap_market decimal(14,2),@gap_expiry date,@gap_valuation int;
        SELECT @vi=j.inquiry_id,@reg=j.registration_no,@vin=j.chassis_no,@gap_model_year=j.model_year,
               @km=j.odometer_km,@gap_grade=j.condition_grade,@gap_offer=j.offered_price,@gap_market=j.internal_market_value,
               @gap_expiry=CONVERT(date,j.valid_until)
        FROM OPENJSON(@arguments) WITH (inquiry_id bigint,registration_no varchar(15),chassis_no varchar(17),
             model_year smallint,odometer_km int,condition_grade char(1),offered_price decimal(14,2),
             internal_market_value decimal(14,2),valid_until datetime2(3)) j;
        EXEC dbo.usp_RecordTradeInValuation @vi,@reg,@vin,@gap_model_year,@km,@gap_grade,@gap_offer,@gap_market,@gap_expiry,@gap_valuation OUTPUT;
        SELECT @gap_valuation AS valuation_id;
    END
    ELSE IF @operation=''tradein-accept'' AND @role IN (''Administrator'',''InventoryManager'')
    BEGIN
        DECLARE @va int,@gap_engine varchar(20),@gap_colour varchar(30),@gap_city varchar(40),@gap_price decimal(14,2),@car int;
        SELECT @va=j.valuation_id,@gap_engine=j.engine_no,@gap_colour=j.colour,@gap_city=j.registration_city,@gap_price=j.asking_price
        FROM OPENJSON(@arguments) WITH (valuation_id int,engine_no varchar(20),colour varchar(30),
             registration_city varchar(40),asking_price decimal(14,2)) j;
        EXEC dbo.usp_AcceptTradeIn @va,@gap_engine,@gap_colour,@gap_city,@gap_price,@car OUTPUT;
        SELECT @car AS vehicle_id;
    END
    ELSE IF @operation IN (''negotiate'',''lose-lead'') AND @role IN (''Administrator'',''SalesConsultant'')
    BEGIN
        DECLARE @gap_lead bigint,@gap_reason varchar(20),@gap_next varchar(14)=CASE @operation WHEN ''negotiate'' THEN ''Negotiation'' ELSE ''Lost'' END;
        SELECT @gap_lead=j.inquiry_id,@gap_reason=j.lost_reason
        FROM OPENJSON(@arguments) WITH(inquiry_id bigint,lost_reason varchar(20)) j;
        EXEC dbo.usp_UpdateInquiryStatus @gap_lead,@gap_next,@gap_reason;
    END
    ELSE IF @operation=''reconcile-part'' AND @role IN (''Administrator'',''WorkshopManager'')
    BEGIN
        DECLARE @rjob int,@ritem int,@gap_used int,@gap_returned int;
        SELECT @rjob=j.service_job_id,@ritem=j.item_id,@gap_used=j.consumed,@gap_returned=j.returned
        FROM OPENJSON(@arguments) WITH(service_job_id int,item_id int,consumed int,returned int) j;
        EXEC dbo.usp_ReconcileJobPart @rjob,@ritem,@gap_used,@gap_returned;
    END
    ELSE THROW 50012,''The role cannot execute this operation.'',1;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebUseCapability
    @role varchar(30), @token varchar(64), @payload nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET ROWCOUNT 0;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    IF @@TRANCOUNT<>0 OR (@@OPTIONS & 2)<>0
        THROW 50012,''Capability redemption requires autocommit.'',1;

    DECLARE @raw varbinary(32)=TRY_CONVERT(varbinary(32),@token,2);
    IF @token IS NULL OR DATALENGTH(@token)<>64 OR @raw IS NULL
       OR @payload IS NULL OR DATALENGTH(@payload)>16384 OR ISJSON(@payload)<>1
        THROW 50012,''The operation credential is invalid.'',1;
    DECLARE @authenticated TABLE (app_user_id int);
    DELETE c OUTPUT deleted.app_user_id INTO @authenticated
    FROM dbo.WebCapability c JOIN dbo.AppUser u ON u.app_user_id=c.app_user_id
    JOIN dbo.Role r ON r.role_id=u.role_id JOIN dbo.Employee e ON e.employee_id=u.employee_id
    JOIN dbo.Branch b ON b.branch_id=e.branch_id
    WHERE c.token_hash=HASHBYTES(''SHA2_256'',@raw) AND c.payload_hash=HASHBYTES(''SHA2_256'',@payload)
      AND c.role_name=@role AND r.role_name=@role AND IS_ROLEMEMBER(r.db_role_name)=1
      AND c.expires_at>SYSUTCDATETIME() AND c.credential_version=u.password_changed_at
      AND u.is_active=1 AND e.is_active=1 AND b.is_active=1
      AND (u.locked_until IS NULL OR u.locked_until<=SYSUTCDATETIME());
    DECLARE @actor int=(SELECT app_user_id FROM @authenticated);
    IF @actor IS NULL THROW 50012,''The operation credential is invalid or expired.'',1;

    -- The preceding DELETE commits in autocommit before the business procedure starts.
    DECLARE @operation varchar(24)=JSON_VALUE(@payload,''$.operation''),
            @arguments nvarchar(max)=JSON_QUERY(@payload,''$.args'');
    BEGIN TRY
        EXEC sys.sp_set_session_context N''scms_approval_comment'',NULL;
        EXEC sys.sp_set_session_context N''app_user_id'',@actor;
        IF @operation<>''read''
            INSERT dbo.AuditLog(table_name,operation,key_value,app_user_id)
            VALUES (''WebAction'',''UPDATE'',@operation,@actor);
        EXEC dbo.usp_WebDispatch @role,@operation,@arguments;
        EXEC sys.sp_set_session_context N''app_user_id'',NULL;
        EXEC sys.sp_set_session_context N''scms_approval_comment'',NULL;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC sys.sp_set_session_context N''app_user_id'',NULL;
        EXEC sys.sp_set_session_context N''scms_approval_comment'',NULL;
        THROW;
    END CATCH;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRunAdmin
    @token varchar(64), @payload nvarchar(max)
WITH EXECUTE AS ''scms_web_admin''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET NUMERIC_ROUNDABORT OFF;
    EXEC dbo.usp_WebUseCapability ''Administrator'',@token,@payload;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRunSales
    @token varchar(64), @payload nvarchar(max)
WITH EXECUTE AS ''scms_web_sales''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET NUMERIC_ROUNDABORT OFF;
    EXEC dbo.usp_WebUseCapability ''SalesConsultant'',@token,@payload;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRunWorkshop
    @token varchar(64), @payload nvarchar(max)
WITH EXECUTE AS ''scms_web_workshop''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET NUMERIC_ROUNDABORT OFF;
    EXEC dbo.usp_WebUseCapability ''WorkshopManager'',@token,@payload;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRunInventory
    @token varchar(64), @payload nvarchar(max)
WITH EXECUTE AS ''scms_web_inventory''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET NUMERIC_ROUNDABORT OFF;
    EXEC dbo.usp_WebUseCapability ''InventoryManager'',@token,@payload;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebRunFinance
    @token varchar(64), @payload nvarchar(max)
WITH EXECUTE AS ''scms_web_finance''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET NUMERIC_ROUNDABORT OFF;
    EXEC dbo.usp_WebUseCapability ''FinanceOfficer'',@token,@payload;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WebAuditAuth
    @event varchar(12), @user_id int=NULL, @version varchar(23)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @event=''LOGIN_FAILED'' AND @user_id IS NULL AND @version IS NULL
        INSERT dbo.AuditLog(table_name,operation) VALUES (''WebSession'',''LOGIN_FAILED'');
    ELSE IF @event IN (''LOGIN'',''LOGOUT'') AND EXISTS (
        SELECT 1 FROM dbo.AppUser WHERE app_user_id=@user_id AND is_active=1
          AND password_changed_at=TRY_CONVERT(datetime2(3),@version,121)
    )
        INSERT dbo.AuditLog(table_name,operation,app_user_id) VALUES (''WebSession'',@event,@user_id);
    ELSE
        THROW 50012,''This authentication event is outside the issuer scope.'',1;
END;';
    GRANT EXECUTE ON dbo.usp_WebAuditAuth TO scms_web_issuer_test;
    GRANT EXECUTE ON dbo.usp_WebIdentity TO scms_web_issuer_test;
    GRANT EXECUTE ON dbo.usp_WebIssueCapability TO scms_web_issuer_test;
    GRANT EXECUTE ON dbo.usp_WebRunAdmin TO scms_web_runner_test;
    GRANT EXECUTE ON dbo.usp_WebRunSales TO scms_web_runner_test;
    GRANT EXECUTE ON dbo.usp_WebRunWorkshop TO scms_web_runner_test;
    GRANT EXECUTE ON dbo.usp_WebRunInventory TO scms_web_runner_test;
    GRANT EXECUTE ON dbo.usp_WebRunFinance TO scms_web_runner_test;

    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    THROW;
END CATCH;
