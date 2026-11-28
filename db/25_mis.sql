IF DB_NAME() NOT IN (N'ScmsDB_Classroom',N'ScmsDB_WebVerify')
    THROW 50012,'Select the classroom database or approved verification clone before deploying MIS.',1;

EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_MisReport
    @area varchar(20), @branch int, @offset int, @filters nvarchar(60)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @permission varchar(100)=CASE @area
        WHEN ''mis-sales'' THEN ''report.sales'' WHEN ''mis-inventory'' THEN ''report.inventory''
        WHEN ''mis-leads'' THEN ''report.sales'' WHEN ''mis-finance'' THEN ''report.finance''
        WHEN ''mis-approvals'' THEN ''report.approvals'' END;
    DECLARE @actor int,@role varchar(30);
    EXEC dbo.usp_AuthorizeOrThrow @permission,@actor OUTPUT,@role=@role OUTPUT;
    IF @permission IS NULL OR @offset<0 OR @offset>1000000
       OR @role NOT IN (''Administrator'',''FinanceOfficer'',''InventoryManager'')
       OR (@role=''InventoryManager'' AND @area NOT IN (''mis-inventory'',''mis-approvals''))
        THROW 50012,''This company report is restricted.'',1;

    SET @filters=COALESCE(@filters,N''[null,null,null,null,null,0]'');
    IF ISJSON(@filters,ARRAY)<>1 THROW 50013,''Invalid report filters.'',1;
    DECLARE @from date=TRY_CONVERT(date,JSON_VALUE(@filters,''$[0]''),112),
            @to date=TRY_CONVERT(date,JSON_VALUE(@filters,''$[1]''),112),
            @make int=TRY_CONVERT(int,JSON_VALUE(@filters,''$[2]'')),
            @model int=TRY_CONVERT(int,JSON_VALUE(@filters,''$[3]'')),
            @consultant int=TRY_CONVERT(int,JSON_VALUE(@filters,''$[4]'')),
            @detail int=TRY_CONVERT(int,JSON_VALUE(@filters,''$[5]''));
    IF @detail IS NULL OR @detail NOT BETWEEN 0 AND 3
       OR (@from IS NULL AND JSON_VALUE(@filters,''$[0]'') IS NOT NULL)
       OR (@to IS NULL AND JSON_VALUE(@filters,''$[1]'') IS NOT NULL)
       OR @from>@to OR @from<''19000101'' OR @to>''99991230''
       OR (@make IS NULL AND JSON_VALUE(@filters,''$[2]'') IS NOT NULL)
       OR (@model IS NULL AND JSON_VALUE(@filters,''$[3]'') IS NOT NULL)
       OR (@consultant IS NULL AND JSON_VALUE(@filters,''$[4]'') IS NOT NULL)
       OR (@detail>1 AND @area NOT IN (''mis-inventory'',''mis-finance''))
        THROW 50013,''Invalid report filters.'',1;

    DECLARE @start datetime2(3)=DATEADD(hour,-5,CONVERT(datetime2(3),@from)),
            @stop datetime2(3)=DATEADD(hour,19,CONVERT(datetime2(3),@to)),
            @today date=CONVERT(date,DATEADD(hour,5,SYSUTCDATETIME()));

    IF @area IN (''mis-sales'',''mis-leads'')
    BEGIN
        DECLARE @sales TABLE (booking_id int PRIMARY KEY,booking_no varchar(20),branch_code varchar(15),
            make_name nvarchar(100),model_name nvarchar(100),consultant_id int,status varchar(10),
            booked_at datetime2(3),delivered_at datetime2(3),invoiced_sales_pkr decimal(14,2));
        IF @area=''mis-sales''
        BEGIN
            INSERT @sales
            SELECT k.booking_id,k.booking_no,b.branch_code,mk.name AS make_name,m.model_name,k.consultant_id,
                   k.status,k.booked_at,CASE WHEN k.status=''Delivered'' THEN d.delivered_at END,
                   CONVERT(decimal(14,2),CASE WHEN k.status=''Delivered'' AND d.delivery_id IS NOT NULL
                       AND i.status=''Paid'' THEN i.total_amount ELSE 0 END) AS invoiced_sales_pkr
            FROM dbo.Booking k JOIN dbo.Branch b ON b.branch_id=k.branch_id
            JOIN dbo.Vehicle v ON v.vehicle_id=k.vehicle_id JOIN dbo.Variant a ON a.variant_id=v.variant_id
            JOIN dbo.VehicleModel m ON m.model_id=a.model_id JOIN dbo.Make mk ON mk.make_id=m.make_id
            LEFT JOIN dbo.Delivery d ON d.booking_id=k.booking_id
            LEFT JOIN dbo.Invoice i ON i.booking_id=k.booking_id
            WHERE k.status<>''Cancelled'' AND (@branch IS NULL OR k.branch_id=@branch)
              AND (@make IS NULL OR m.make_id=@make) AND (@model IS NULL OR m.model_id=@model)
              AND (@consultant IS NULL OR k.consultant_id=@consultant)
              AND (@start IS NULL OR k.booked_at>=@start) AND (@stop IS NULL OR k.booked_at<@stop)
            OPTION (RECOMPILE);

            IF @detail=1
            BEGIN
                SELECT * FROM @sales ORDER BY booking_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
                RETURN;
            END;
        END;

        WITH assignments AS (
            SELECT inquiry_id,consultant_id,ROW_NUMBER() OVER
                (PARTITION BY inquiry_id ORDER BY assigned_at DESC,assignment_id DESC) AS rn
            FROM dbo.ConsultantAssignment
        ), conversions AS (
            SELECT k.inquiry_id,k.booked_at,d.delivered_at,ROW_NUMBER() OVER
                (PARTITION BY k.inquiry_id ORDER BY CASE WHEN d.delivery_id IS NOT NULL THEN 0 ELSE 1 END,k.booked_at,k.booking_id) AS rn
            FROM dbo.Booking k LEFT JOIN dbo.Delivery d ON d.booking_id=k.booking_id AND k.status=''Delivered''
            WHERE k.status<>''Cancelled''
        )
        SELECT i.inquiry_id,b.branch_code,i.inquiry_type,i.status,i.priority,i.inquiry_at,
               COALESCE(i.first_contact_at,h.contacted_at) AS first_contact_at,
               a.consultant_id,x.booked_at,x.delivered_at
        INTO #leads
        FROM dbo.Inquiry i JOIN dbo.Branch b ON b.branch_id=i.preferred_branch_id
        LEFT JOIN dbo.Variant v ON v.variant_id=i.variant_id
        LEFT JOIN dbo.VehicleModel m ON m.model_id=v.model_id
        LEFT JOIN assignments a ON a.inquiry_id=i.inquiry_id AND a.rn=1
        LEFT JOIN (
            SELECT inquiry_id,MIN(changed_at) AS contacted_at
            FROM dbo.InquiryStatusHistory WHERE to_status=''Contacted'' GROUP BY inquiry_id
        ) h ON i.first_contact_at IS NULL AND h.inquiry_id=i.inquiry_id
        LEFT JOIN conversions x ON x.inquiry_id=i.inquiry_id AND x.rn=1
        WHERE (@branch IS NULL OR i.preferred_branch_id=@branch)
          AND (@make IS NULL OR m.make_id=@make) AND (@model IS NULL OR m.model_id=@model)
          AND (@consultant IS NULL OR a.consultant_id=@consultant)
          AND (@start IS NULL OR i.inquiry_at>=@start) AND (@stop IS NULL OR i.inquiry_at<@stop)
          AND (@area=''mis-leads'' OR i.inquiry_type<>''Service'')
        OPTION (RECOMPILE, HASH JOIN);

        IF @area=''mis-sales''
        BEGIN
            DECLARE @inquiries int,@converted int;
            SELECT @inquiries=COUNT(*),@converted=COUNT(booked_at) FROM #leads;
            SELECT g.section,g.label,COUNT(*) AS bookings,COUNT(delivered_at) AS completed_deliveries,
                   COALESCE(SUM(invoiced_sales_pkr),0) AS invoiced_sales_pkr,
                   CONVERT(decimal(6,2),100.0*COUNT(delivered_at)/NULLIF(COUNT(*),0)) AS delivery_conversion_pct,
                   CASE WHEN g.section=''Total'' THEN @inquiries END AS sales_inquiries,
                   CASE WHEN g.section=''Total'' THEN @converted END AS inquiries_booked,
                   CASE WHEN g.section=''Total'' THEN CONVERT(decimal(6,2),100.0*@converted/NULLIF(@inquiries,0)) END AS booking_conversion_pct
            FROM @sales
            CROSS APPLY (VALUES (''Total'',''All records''),(''Branch'',branch_code),(''Model'',CONCAT(make_name,'' '',model_name)),
                (''Branch and model'',CONCAT(branch_code,'' / '',make_name,'' '',model_name)),
                (''Booking month'',CONVERT(char(7),DATEADD(hour,5,booked_at),120)),
                (''Delivery month'',CONVERT(char(7),DATEADD(hour,5,delivered_at),120))) g(section,label)
            WHERE g.label IS NOT NULL
            GROUP BY g.section,g.label
            ORDER BY CASE WHEN g.section=''Total'' THEN 0 ELSE 1 END,g.section,
                CASE WHEN g.section IN (''Model'',''Branch and model'') THEN COUNT(delivered_at) END DESC,g.label;
            RETURN;
        END;

        IF @detail=1
            SELECT * FROM #leads ORDER BY inquiry_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
        ELSE
            SELECT g.section,g.label,COUNT(*) AS inquiries,COUNT(first_contact_at) AS contacted,
                COALESCE(SUM(CASE WHEN priority=''Hot'' AND first_contact_at IS NULL AND status NOT IN (''Lost'',''Delivered'')
                                  THEN 1 ELSE 0 END),0) AS uncontacted_hot,
                CONVERT(decimal(14,2),AVG(CASE WHEN first_contact_at>=inquiry_at
                    THEN DATEDIFF_BIG(second,inquiry_at,first_contact_at)/60.0 END)) AS average_response_minutes,
                COUNT(booked_at) AS booked_inquiries,COUNT(delivered_at) AS delivered_inquiries,
                CONVERT(decimal(6,2),100.0*COUNT(booked_at)/NULLIF(COUNT(*),0)) AS booking_conversion_pct,
                CONVERT(decimal(6,2),100.0*COUNT(delivered_at)/NULLIF(COUNT(booked_at),0)) AS delivery_conversion_pct,
                CONVERT(decimal(14,2),AVG(CASE WHEN delivered_at>=booked_at
                    THEN DATEDIFF_BIG(second,booked_at,delivered_at)/3600.0 END)) AS average_booking_to_delivery_hours
            FROM #leads
            CROSS APPLY (VALUES (''Total'',''All records''),(''Branch'',branch_code),(''Consultant'',COALESCE(CONVERT(varchar(12),consultant_id),''Unassigned'')),
                (''Inquiry month'',CONVERT(char(7),DATEADD(hour,5,inquiry_at),120))) g(section,label)
            GROUP BY g.section,g.label
            ORDER BY CASE WHEN g.section=''Total'' THEN 0 ELSE 1 END,g.section,g.label;
        RETURN;
    END;

    IF @area=''mis-inventory''
    BEGIN
        SELECT v.vehicle_id,b.branch_code,mk.name AS make_name,m.model_name,v.status,v.received_at,
               CASE WHEN v.status IN (''Available'',''Reserved'',''Sold'') THEN DATEDIFF(day,v.received_at,@today) END AS stock_age_days
        INTO #vehicles
        FROM dbo.Vehicle v JOIN dbo.Branch b ON b.branch_id=v.current_branch_id
        JOIN dbo.Variant a ON a.variant_id=v.variant_id JOIN dbo.VehicleModel m ON m.model_id=a.model_id
        JOIN dbo.Make mk ON mk.make_id=m.make_id
        WHERE (@branch IS NULL OR v.current_branch_id=@branch) AND (@make IS NULL OR m.make_id=@make)
          AND (@model IS NULL OR m.model_id=@model) AND (@from IS NULL OR v.received_at>=@from)
          AND (@to IS NULL OR v.received_at<=@to);
        SELECT branch_code,sku,item_name,available_qty,reorder_level INTO #low_stock
        FROM dbo.vw_Inventory_BranchStock
        WHERE item_type=''Part'' AND available_qty<=reorder_level AND (@branch IS NULL OR branch_id=@branch);
        SELECT b.branch_code,w.name AS workshop_name,s.bay_no,s.bay_status INTO #bays
        FROM dbo.ServiceBay s JOIN dbo.Workshop w ON w.workshop_id=s.workshop_id
        JOIN dbo.Branch b ON b.branch_id=w.branch_id
        WHERE w.is_active=1 AND (@branch IS NULL OR w.branch_id=@branch);

        IF @detail=1
            SELECT * FROM #vehicles ORDER BY stock_age_days DESC,vehicle_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
        ELSE IF @detail=2
            SELECT * FROM #low_stock ORDER BY branch_code,sku OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
        ELSE IF @detail=3
            SELECT * FROM #bays ORDER BY branch_code,workshop_name,bay_no OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
        ELSE
        BEGIN
            WITH vehicles AS (
                SELECT branch_code,COUNT(CASE WHEN status=''Available'' THEN 1 END) AS available,
                    COUNT(CASE WHEN status=''Reserved'' THEN 1 END) AS reserved,
                    COUNT(CASE WHEN status=''Sold'' THEN 1 END) AS sold,
                    COUNT(CASE WHEN status=''Delivered'' THEN 1 END) AS delivered,
                    COUNT(CASE WHEN stock_age_days BETWEEN 0 AND 30 THEN 1 END) AS age_0_to_30,
                    COUNT(CASE WHEN stock_age_days BETWEEN 31 AND 60 THEN 1 END) AS age_31_to_60,
                    COUNT(CASE WHEN stock_age_days BETWEEN 61 AND 90 THEN 1 END) AS age_61_to_90,
                    COUNT(CASE WHEN stock_age_days>90 THEN 1 END) AS age_over_90,
                    COUNT(CASE WHEN status=''Available'' AND stock_age_days>90 THEN 1 END) AS slow_moving
                FROM #vehicles GROUP BY GROUPING SETS ((branch_code),())
            ), parts AS (
                SELECT branch_code,COUNT(*) AS low_stock_parts FROM #low_stock GROUP BY GROUPING SETS ((branch_code),())
            ), bays AS (
                SELECT branch_code,COUNT(CASE WHEN bay_status=''Occupied'' THEN 1 END) AS occupied_bays,
                       COUNT(CASE WHEN bay_status<>''OutOfService'' THEN 1 END) AS usable_bays
                FROM #bays GROUP BY GROUPING SETS ((branch_code),())
            ), branches AS (
                SELECT branch_code FROM dbo.Branch WHERE @branch IS NULL OR branch_id=@branch
                UNION ALL SELECT NULL
            )
            SELECT CASE WHEN b.branch_code IS NULL THEN ''Total'' ELSE ''Branch'' END AS section,b.branch_code AS label,
                ISNULL(v.available,0) AS available,ISNULL(v.reserved,0) AS reserved,ISNULL(v.sold,0) AS sold,
                ISNULL(v.delivered,0) AS delivered,ISNULL(v.age_0_to_30,0) AS age_0_to_30,
                ISNULL(v.age_31_to_60,0) AS age_31_to_60,ISNULL(v.age_61_to_90,0) AS age_61_to_90,
                ISNULL(v.age_over_90,0) AS age_over_90,ISNULL(v.slow_moving,0) AS slow_moving,
                CONVERT(decimal(6,2),100.0*(v.reserved+v.sold)/NULLIF(v.available+v.reserved+v.sold,0)) AS committed_stock_pct,
                ISNULL(p.low_stock_parts,0) AS low_stock_parts,ISNULL(s.occupied_bays,0) AS occupied_bays,
                ISNULL(s.usable_bays,0) AS usable_bays,
                CONVERT(decimal(6,2),100.0*s.occupied_bays/NULLIF(s.usable_bays,0)) AS bay_utilization_pct
            FROM branches b LEFT JOIN vehicles v ON ISNULL(v.branch_code,'''')=ISNULL(b.branch_code,'''')
            LEFT JOIN parts p ON ISNULL(p.branch_code,'''')=ISNULL(b.branch_code,'''')
            LEFT JOIN bays s ON ISNULL(s.branch_code,'''')=ISNULL(b.branch_code,'''')
            ORDER BY b.branch_code;
        END;
        RETURN;
    END;

    IF @area=''mis-finance''
    BEGIN
        SELECT t.txn_id,t.branch_id,b.branch_code,t.txn_at,CONVERT(char(7),DATEADD(hour,5,t.txn_at),120) AS month_key,
               t.category,t.sub_category,t.direction,t.amount,t.payment_id,t.reverses_txn_id
        INTO #ledger
        FROM dbo.FinancialTransaction t JOIN dbo.Branch b ON b.branch_id=t.branch_id
        WHERE (@branch IS NULL OR t.branch_id=@branch)
          AND (@start IS NULL OR t.txn_at>=@start) AND (@stop IS NULL OR t.txn_at<@stop)
        OPTION (RECOMPILE);
        IF @detail=1
        BEGIN
            SELECT * FROM #ledger ORDER BY txn_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
            RETURN;
        END;

        SELECT i.invoice_id,i.invoice_no,b.branch_code,i.issued_at,i.status,i.total_amount,
               CONVERT(decimal(16,2),i.total_amount-COALESCE(p.net_receipts,0)) AS outstanding_pkr
        INTO #outstanding
        FROM dbo.Invoice i JOIN dbo.Branch b ON b.branch_id=i.branch_id
        LEFT HASH JOIN (
            SELECT invoice_id,SUM(CASE WHEN payment_type=''Refund'' THEN -amount ELSE amount END) AS net_receipts
            FROM dbo.Payment GROUP BY invoice_id
        ) p ON p.invoice_id=i.invoice_id
        WHERE i.status<>''Void'' AND i.total_amount>COALESCE(p.net_receipts,0)
          AND (@branch IS NULL OR i.branch_id=@branch)
          AND (@start IS NULL OR i.issued_at>=@start) AND (@stop IS NULL OR i.issued_at<@stop)
        OPTION (RECOMPILE);

        IF @detail=2
            SELECT * FROM #outstanding ORDER BY invoice_id DESC OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
        ELSE IF @detail=3
        BEGIN
            WITH actual AS (
                SELECT branch_id,month_key,
                    CASE WHEN category=''Procurement'' THEN ''Procurement'' ELSE sub_category END AS budget_category,
                    CONVERT(decimal(24,2),SUM(CASE WHEN direction=''Out'' THEN amount ELSE -amount END)) AS actual_pkr
                FROM #ledger WHERE category IN (''Expense'',''Procurement'')
                GROUP BY branch_id,month_key,CASE WHEN category=''Procurement'' THEN ''Procurement'' ELSE sub_category END
            )
            SELECT b.branch_code,bb.budget_month,bb.budget_category,bb.amount AS budget_pkr,
                   ISNULL(a.actual_pkr,0) AS actual_pkr,bb.amount-ISNULL(a.actual_pkr,0) AS remaining_pkr
            FROM dbo.BranchBudget bb JOIN dbo.Branch b ON b.branch_id=bb.branch_id
            LEFT JOIN actual a ON a.branch_id=bb.branch_id AND a.month_key=CONVERT(char(7),bb.budget_month,120)
                              AND a.budget_category=bb.budget_category
            WHERE (@branch IS NULL OR bb.branch_id=@branch)
              AND (@from IS NULL OR bb.budget_month>=@from) AND (@to IS NULL OR EOMONTH(bb.budget_month)<=@to)
            ORDER BY bb.budget_month DESC,b.branch_code,bb.budget_category OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
        END
        ELSE
        BEGIN
            WITH ledger AS (
                SELECT g.section,g.label,COUNT(*) AS ledger_postings,
                    SUM(CASE WHEN direction=''In'' THEN amount ELSE -amount END) AS net_cash_pkr,
                    SUM(CASE WHEN category=''Sale'' THEN CASE WHEN direction=''In'' THEN amount ELSE -amount END ELSE 0 END) AS sales_receipts_pkr,
                    SUM(CASE WHEN category IN (''Expense'',''Procurement'') THEN CASE WHEN direction=''Out'' THEN amount ELSE -amount END ELSE 0 END) AS expenses_pkr,
                    SUM(CASE WHEN category=''Refund'' THEN CASE WHEN direction=''Out'' THEN amount ELSE -amount END ELSE 0 END) AS refunds_pkr,
                    COUNT(CASE WHEN category=''Refund'' AND direction=''Out'' AND reverses_txn_id IS NULL THEN 1 END) AS refund_postings
                FROM #ledger
                CROSS APPLY (VALUES (''Total'',''All records''),(''Branch'',branch_code),(''Ledger month'',month_key),(''Category'',category)) g(section,label)
                GROUP BY g.section,g.label
            ), balance AS (
                SELECT branch_code,COUNT(*) AS outstanding_invoices,SUM(outstanding_pkr) AS outstanding_pkr
                FROM #outstanding GROUP BY GROUPING SETS ((branch_code),())
            )
            SELECT COALESCE(l.section,CASE WHEN o.branch_code IS NULL THEN ''Total'' ELSE ''Branch'' END) AS section,
                COALESCE(l.label,o.branch_code,''All records'') AS label,ISNULL(l.ledger_postings,0) AS ledger_postings,
                ISNULL(l.sales_receipts_pkr,0) AS sales_receipts_pkr,ISNULL(l.expenses_pkr,0) AS expenses_pkr,
                ISNULL(l.refunds_pkr,0) AS refunds_pkr,ISNULL(l.refund_postings,0) AS refund_postings,
                CONVERT(decimal(24,2),ISNULL(l.sales_receipts_pkr,0))-CONVERT(decimal(24,2),ISNULL(l.refunds_pkr,0)) AS net_receipts_pkr,
                ISNULL(l.net_cash_pkr,0) AS net_cash_pkr,
                CASE WHEN l.section IS NULL OR l.section IN (''Branch'',''Total'') THEN ISNULL(o.outstanding_invoices,0) END AS outstanding_invoices,
                CASE WHEN l.section IS NULL OR l.section IN (''Branch'',''Total'') THEN ISNULL(o.outstanding_pkr,0) END AS outstanding_pkr
            FROM ledger l FULL JOIN balance o ON l.label=COALESCE(o.branch_code,''All records'') AND l.section IN (''Branch'',''Total'')
            ORDER BY CASE WHEN l.section=''Total'' OR (l.section IS NULL AND o.branch_code IS NULL) THEN 0 ELSE 1 END,section,label;
        END;
        RETURN;
    END;

    SELECT r.approval_request_id,b.branch_code,r.request_type,r.status,r.requested_at,r.decided_at,
           a.acted_by_user_id AS decision_maker_id,r.requested_amount,p.threshold_amount,
           CASE WHEN r.status=''Pending'' AND r.requested_amount>=p.threshold_amount AND p.threshold_amount>0
                THEN 1 ELSE 0 END AS pending_at_policy_threshold
    INTO #approvals
    FROM dbo.ApprovalRequest r JOIN dbo.Branch b ON b.branch_id=r.branch_id
    JOIN dbo.ApprovalPolicy p ON p.policy_id=r.policy_id
    LEFT JOIN (
        SELECT approval_request_id,acted_by_user_id,ROW_NUMBER() OVER
            (PARTITION BY approval_request_id ORDER BY acted_at DESC,action_id DESC) AS rn
        FROM dbo.ApprovalAction WHERE action IN (''Approved'',''Rejected'')
    ) a ON a.approval_request_id=r.approval_request_id AND a.rn=1
    WHERE (@branch IS NULL OR r.branch_id=@branch)
      AND (@start IS NULL OR r.requested_at>=@start) AND (@stop IS NULL OR r.requested_at<@stop)
    OPTION (RECOMPILE);

    IF @detail=1
        SELECT * FROM #approvals ORDER BY pending_at_policy_threshold DESC,requested_at DESC,approval_request_id DESC
        OFFSET @offset ROWS FETCH NEXT 50 ROWS ONLY;
    ELSE
        SELECT g.section,g.label,COUNT(*) AS requests,COUNT(CASE WHEN status=''Pending'' THEN 1 END) AS pending,
            COUNT(CASE WHEN status IN (''Approved'',''Executed'') THEN 1 END) AS approved,
            COUNT(CASE WHEN status=''Rejected'' THEN 1 END) AS rejected,
            CONVERT(decimal(6,2),100.0*COUNT(CASE WHEN status IN (''Approved'',''Executed'') THEN 1 END)
                /NULLIF(COUNT(CASE WHEN status IN (''Approved'',''Executed'',''Rejected'') THEN 1 END),0)) AS approval_rate_pct,
            CONVERT(decimal(14,2),AVG(CASE WHEN status IN (''Approved'',''Executed'',''Rejected'')
                THEN DATEDIFF_BIG(second,requested_at,decided_at)/3600.0 END)) AS average_decision_hours,
            COALESCE(SUM(pending_at_policy_threshold),0) AS pending_at_policy_threshold
        FROM #approvals
        CROSS APPLY (VALUES (''Total'',''All records''),(''Branch'',branch_code),(''Request type'',request_type),
            (''Decision maker'',COALESCE(CONVERT(varchar(12),decision_maker_id),''No recorded decision maker''))) g(section,label)
        GROUP BY g.section,g.label
        ORDER BY CASE WHEN g.section=''Total'' THEN 0 ELSE 1 END,g.section,g.label;
END;';
GO
