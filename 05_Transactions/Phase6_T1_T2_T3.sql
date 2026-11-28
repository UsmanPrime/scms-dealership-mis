USE ScmsDB;
GO
SET NOCOUNT ON;
DECLARE @evidence TABLE(scenario varchar(2), check_name varchar(35), observed varchar(120));
SET XACT_ABORT ON;
SET ARITHABORT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @tag varchar(8)=UPPER(LEFT(REPLACE(CONVERT(varchar(36),NEWID()),'-',''),8)),
        @admin int,@admin_employee int,@workshop_actor int,@inventory int,@admin_role int,@alternate int,
        @same_employee int,@customer int,@variant int,@price decimal(14,2),@branch int,@branch2 int,
        @consultant int,@shop int,@shop2 int,@vehicle int,@vehicle2 int,@vehicle3 int,@contacted datetime2(3),
        @lead bigint,@other bigint,@unassigned bigint,@service_lead bigint,@assignment int,@booking int,@booking2 int,
        @payment int,@payment2 int,@delivery int,@transfer int,@request int,@request2 int,@refund int,@part int,
        @customer_vehicle int,@job int,@queued int,@txn bigint,@paid decimal(14,2),@advance decimal(14,2),
        @booking_no varchar(20),@receipt varchar(25),@job_no varchar(20),@today date,
        @month date,@next_day datetime2(3),@now datetime2(3)=SYSUTCDATETIME(),@log_begin bigint,
        @employee int,@actor_branch int,@role varchar(30),@verified int,@bad_state smallint,@pre_balance decimal(14,2),
        @other_error int,@first_level tinyint,@pre_alerts int,@consultant_before varchar(10),@discount decimal(14,2),
        @pre_ledger int,@source_branch_code varchar(6),@destination_branch_code varchar(6);
SELECT TOP(1) @admin=u.app_user_id,@admin_employee=u.employee_id,@admin_role=u.role_id
FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id WHERE r.role_name='Administrator' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT TOP(1) @workshop_actor=u.app_user_id FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
WHERE r.role_name='WorkshopManager' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT TOP(1) @inventory=u.app_user_id FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
WHERE r.role_name='InventoryManager' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT TOP(1) @customer=customer_id FROM dbo.Customer WHERE cnic_hash IS NOT NULL ORDER BY customer_id;
SELECT TOP(1) @variant=variant_id,@price=list_price FROM dbo.Variant WHERE list_price>=500000 ORDER BY variant_id;
SELECT TOP(1) @part=p.item_id FROM dbo.Part p JOIN dbo.InventoryItem i ON i.item_id=p.item_id WHERE i.is_active=1 ORDER BY p.item_id;
SET @today=CONVERT(date,DATEADD(hour,5,@now));
SET @month=DATEFROMPARTS(YEAR(@today),MONTH(@today),1);
SET @next_day=DATEADD(day,1,@now);
SET @advance=CASE WHEN @price*0.05>100000 THEN CEILING(@price*0.05) ELSE 100000 END;
SET @discount=ROUND(@price*0.08,2);
SET @log_begin=ISNULL((SELECT MAX(log_id) FROM dbo.TransactionLog),0);
SET @source_branch_code='PFX-96';
SET @destination_branch_code='PFX-97';
IF EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_code IN (@source_branch_code,@destination_branch_code))
    THROW 50024,'Phase 6 test branch codes are already in use.',1;
EXEC sys.sp_set_session_context N'app_user_id',@admin;
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Branch(branch_code,name,street,city,opened_on)
    VALUES (@source_branch_code,'Phase 6 fixture source','Test address','Phase 6 Test City',@today);
    SET @branch=SCOPE_IDENTITY();
    INSERT dbo.Branch(branch_code,name,street,city,opened_on)
    VALUES (@destination_branch_code,'Phase 6 fixture destination','Test address','Phase 6 Test City',@today);
    SET @branch2=SCOPE_IDENTITY();
    INSERT dbo.Employee(employee_no,first_name,last_name,cnic_enc,cnic_hash,email,job_title,branch_id,hire_date)
    SELECT 'EMP-99666',N'Phase Six',N'Fixture',cnic_enc,
           CONVERT(char(64),HASHBYTES('SHA2_256',@tag),2),CONCAT(@tag,'@phase6.invalid'),
           'SalesConsultant',@branch,@today FROM dbo.Employee WHERE employee_id=@admin_employee;
    SET @consultant=SCOPE_IDENTITY();
    INSERT dbo.SalesConsultant(employee_id,specialization,availability_status,discount_limit_pct,max_open_leads)
    VALUES (@consultant,'NewCars','Completed',2,4);
    INSERT dbo.AppUser(username,password_hash,employee_id,role_id)
    SELECT CONCAT('p6_other_',@tag),password_hash,@consultant,@admin_role FROM dbo.AppUser WHERE app_user_id=@admin;
    SET @alternate=SCOPE_IDENTITY();
    INSERT dbo.AppUser(username,password_hash,employee_id,role_id)
    SELECT CONCAT('p6_same_',@tag),password_hash,@admin_employee,@admin_role FROM dbo.AppUser WHERE app_user_id=@admin;
    SET @same_employee=SCOPE_IDENTITY();
    INSERT dbo.Workshop(branch_id,name) VALUES (@branch,'Phase 6 source workshop');
    SET @shop=SCOPE_IDENTITY();
    INSERT dbo.Workshop(branch_id,name) VALUES (@branch2,'Phase 6 destination workshop');
    SET @shop2=SCOPE_IDENTITY();
    INSERT dbo.ServiceBay(workshop_id,bay_no) VALUES (@shop,1);
    INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,reorder_level) VALUES (@branch,@part,10,0);
    INSERT dbo.BranchBudget(branch_id,budget_month,budget_category,amount,set_by_user_id)
    VALUES (@branch,@month,'Other',100000,@admin),(@branch,@month,'Transport',100000,@admin),
           (@branch,@month,'WorkshopCost',100000,@admin);
    INSERT dbo.CustomerVehicle(customer_id,variant_id,registration_no,warranty_expires_on)
    VALUES (@customer,@variant,CONCAT('P6-',@tag),DATEADD(month,1,@today));
    SET @customer_vehicle=SCOPE_IDENTITY();
    INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
    VALUES (CONCAT('P6T1',@tag),CONCAT('P6ET1',@tag),@variant,'White',2026,@branch,@price*0.8,@today);
    SET @vehicle=SCOPE_IDENTITY();
    INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
    VALUES (CONCAT('P6T3',@tag),CONCAT('P6ET3',@tag),@variant,'White',2026,@branch2,@price*0.8,@today);
    SET @vehicle2=SCOPE_IDENTITY();
    INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
    VALUES (CONCAT('P6T5',@tag),CONCAT('P6ET5',@tag),@variant,'White',2026,@branch,@price*0.8,@today);
    SET @vehicle3=SCOPE_IDENTITY();
    COMMIT;

    EXEC dbo.usp_AuthorizeOrThrow 'inquiry.assign',@verified OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
    IF @verified<>@admin OR @role<>'Administrator'
        THROW 50024,'Authorization did not resolve the admin actor.',1;
    EXEC sys.sp_set_session_context N'app_user_id',@workshop_actor;
    BEGIN TRY
        EXEC dbo.usp_AuthorizeOrThrow 'booking.create';
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50012 THROW;
        SELECT 'missing permission' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXECUTE AS USER='test_workshop';
    BEGIN TRY
        EXEC dbo.usp_AuthorizeOrThrow 'servicejob.create';
        SELECT 'matching SQL principal and role' AS test;
        EXEC sys.sp_set_session_context N'app_user_id',@admin;
        EXEC dbo.usp_AuthorizeOrThrow 'booking.create';
        REVERT;
        THROW 50024,'SQL principal accepted a different application role.',1;
    END TRY
    BEGIN CATCH
        IF USER_NAME()='test_workshop' REVERT;
        IF ERROR_NUMBER()<>50012 THROW;
        SELECT 'SQL principal and app role mismatch' AS test,ERROR_NUMBER() AS error_number;
    END CATCH;
    EXEC sys.sp_set_session_context N'app_user_id',@workshop_actor;
    BEGIN TRY
        EXEC dbo.usp_CreateInquiry @customer,@branch,NULL,'Service','WalkIn';
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50012 THROW;
        SELECT 'cross-branch inquiry' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC sys.sp_set_session_context N'app_user_id',@admin;
    EXEC dbo.usp_CreateInquiry @customer,@branch,@variant,'Purchase','WalkIn','Cash',0,@price,@lead OUTPUT;
    EXEC dbo.usp_CreateInquiry @customer,@branch,@variant,'Purchase','Website','BankLease',0,NULL,@other OUTPUT;
    EXEC dbo.usp_CreateInquiry @customer,@branch2,@variant,'Purchase','WalkIn',@inquiry_id=@unassigned OUTPUT;
    EXEC dbo.usp_CreateInquiry @customer,@branch,NULL,'Service','CallCentre',@inquiry_id=@service_lead OUTPUT;
    SELECT inquiry_id,status,priority,lead_score FROM dbo.Inquiry WHERE inquiry_id IN (@lead,@other,@service_lead) ORDER BY inquiry_id;
    UPDATE dbo.Inquiry SET inquiry_at=DATEADD(day,-2,@now) WHERE inquiry_id=@other;
    EXEC dbo.usp_RefreshLeadPriority @other;
    SELECT 'lead refresh' AS test,inquiry_id,priority,lead_score FROM dbo.Inquiry WHERE inquiry_id=@other;
    EXEC dbo.usp_RefreshLeadPriority @other;
    SET @contacted=SYSUTCDATETIME();
    UPDATE dbo.Inquiry SET status='Contacted',first_contact_at=@contacted,status_changed_at=@contacted
    WHERE inquiry_id IN (@lead,@other,@service_lead);
    INSERT dbo.InquiryStatusHistory(inquiry_id,from_status,to_status,changed_at,changed_by_user_id)
    SELECT inquiry_id,'New','Contacted',@contacted,@admin FROM dbo.Inquiry WHERE inquiry_id IN (@lead,@other,@service_lead);

    INSERT @evidence
    SELECT 'T2','Consultant before assignment',availability_status FROM dbo.SalesConsultant WHERE employee_id=@consultant;
    SELECT availability_status,max_open_leads FROM dbo.SalesConsultant WHERE employee_id=@consultant;
    EXEC dbo.usp_AssignConsultant @branch,@assignment_id=@assignment OUTPUT;
    IF NOT EXISTS(SELECT 1 FROM dbo.ConsultantAssignment WHERE assignment_id=@assignment AND inquiry_id=@lead AND consultant_id=@consultant)
        THROW 50024,'Hot inquiry did not get the eligible consultant.',1;
    SELECT s.availability_status,COUNT(a.assignment_id) AS open_leads,s.last_assigned_at
    FROM dbo.SalesConsultant s LEFT JOIN dbo.ConsultantAssignment a ON a.consultant_id=s.employee_id AND a.ended_at IS NULL
    WHERE s.employee_id=@consultant GROUP BY s.availability_status,s.last_assigned_at;
    INSERT @evidence
    SELECT 'T2','Consultant after assignment',CONCAT(availability_status,', open leads ',
           (SELECT COUNT(*) FROM dbo.ConsultantAssignment WHERE consultant_id=@consultant AND ended_at IS NULL))
    FROM dbo.SalesConsultant WHERE employee_id=@consultant;
    EXEC dbo.usp_AssignConsultant @branch2,@unassigned,@assignment OUTPUT;
    IF @assignment IS NOT NULL OR NOT EXISTS(SELECT 1 FROM dbo.SystemAlert WHERE inquiry_id=@unassigned AND alert_type='LeadUnassigned')
        THROW 50024,'Ineligible branch unexpectedly assigned a consultant.',1;
    SELECT 'No eligible consultant' AS test,alert_type FROM dbo.SystemAlert WHERE inquiry_id=@unassigned;
    SELECT @consultant_before=availability_status FROM dbo.SalesConsultant WHERE employee_id=@consultant;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AssignConsultant @branch,@other,@assignment OUTPUT;
        SELECT 'assignment before downstream error' AS stage,assignment_id FROM dbo.ConsultantAssignment WHERE assignment_id=@assignment;
        INSERT dbo.ConsultantStatusHistory(consultant_id,from_status,to_status,reason)
        VALUES (@consultant,'Assigned','Busy','InvalidReason');
        THROW 50024,'Expected downstream constraint error.',1;
    END TRY
    BEGIN CATCH
        SELECT @bad_state=XACT_STATE(),@other_error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        IF @other_error<>547 OR @bad_state<>-1 THROW;
        SELECT 'full rollback' AS stage,@bad_state AS xact_state_before_rollback,@other_error AS error_number;
    END CATCH;
    IF EXISTS(SELECT 1 FROM dbo.ConsultantAssignment WHERE inquiry_id=@other) OR NOT EXISTS(SELECT 1 FROM dbo.SalesConsultant WHERE employee_id=@consultant AND availability_status=@consultant_before)
        THROW 50024,'Failed assignment changed durable state.',1;
    INSERT @evidence VALUES('T2','Full rollback',CONCAT('Error ',@other_error,', XACT_STATE ',@bad_state));
    SET @other_error=NULL;
    CREATE TABLE #SavepointEvidence(step int PRIMARY KEY);
    BEGIN TRAN;
    INSERT #SavepointEvidence VALUES (1);
    SAVE TRANSACTION KeepFirstStep;
    INSERT #SavepointEvidence VALUES (2);
    SELECT 'before savepoint rollback' AS stage,step FROM #SavepointEvidence ORDER BY step;
    SELECT XACT_STATE() AS committable_state;
    INSERT @evidence
    SELECT 'T2','Savepoint before rollback',CONCAT('Rows ',COUNT(*),', XACT_STATE ',XACT_STATE()) FROM #SavepointEvidence;
    ROLLBACK TRANSACTION KeepFirstStep;
    COMMIT;
    SELECT 'after commit' AS stage,step FROM #SavepointEvidence;
    IF (SELECT COUNT(*) FROM #SavepointEvidence)<>1 OR NOT EXISTS(SELECT 1 FROM #SavepointEvidence WHERE step=1)
        THROW 50024,'Savepoint did not preserve only the first step.',1;
    INSERT @evidence
    SELECT 'T2','Savepoint after commit',CONCAT('Rows ',COUNT(*),', retained step ',MIN(step)) FROM #SavepointEvidence;
    DROP TABLE #SavepointEvidence;
    EXEC dbo.usp_AssignConsultant @branch,@other,@assignment OUTPUT;

    INSERT @evidence
    SELECT 'T1','Before booking',status FROM dbo.Vehicle WHERE vehicle_id=@vehicle;
    SELECT vehicle_id,status FROM dbo.Vehicle WHERE vehicle_id=@vehicle;
    SET @booking_no=CONCAT('BK-2026-T1',@tag);
    EXEC dbo.usp_BookVehicle @lead,@vehicle,@branch,@booking_no,@price,@booking_id=@booking OUTPUT;
    SELECT v.status AS vehicle_status,b.status AS booking_status,i.status AS inquiry_status,b.booking_id
    FROM dbo.Vehicle v JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id JOIN dbo.Inquiry i ON i.inquiry_id=b.inquiry_id
    WHERE v.vehicle_id=@vehicle;
    INSERT @evidence
    SELECT 'T1','After booking',CONCAT(v.status,', ',b.status,', ',i.status)
    FROM dbo.Vehicle v JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id
    JOIN dbo.Inquiry i ON i.inquiry_id=b.inquiry_id WHERE v.vehicle_id=@vehicle;
    BEGIN TRY
        EXEC dbo.usp_BookVehicle @lead,@vehicle,@branch,'BK-2026-DUPLICATE',@price;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50010 THROW;
        INSERT @evidence
        SELECT 'T1','Rejected second booking',CONCAT('Error ',ERROR_NUMBER(),', active bookings ',COUNT(*))
        FROM dbo.Booking WHERE vehicle_id=@vehicle AND status IN ('Pending','Confirmed');
        SELECT 'second active booking' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    IF (SELECT COUNT(*) FROM dbo.Booking WHERE vehicle_id=@vehicle AND status IN ('Pending','Confirmed'))<>1
        THROW 50024,'T1 expected one active booking.',1;
    SELECT procedure_name,outcome,error_number,app_user_id FROM dbo.TransactionLog
    WHERE log_id>@log_begin AND procedure_name='usp_BookVehicle' AND parameters=CONCAT('{"vehicle_id":',@vehicle,'}') ORDER BY log_id;

    INSERT @evidence
    SELECT 'T3','Before advance',CONCAT('Invoices ',COUNT(*)) FROM dbo.Invoice WHERE booking_id=@booking;
    SELECT COUNT(*) AS invoice_count_before FROM dbo.Invoice WHERE booking_id=@booking;
    SET @receipt=CONCAT('RCP-P6A-',@tag);
    EXEC dbo.usp_RecordPayment @receipt,'Advance','Cash',@advance,@booking_id=@booking,@payment_id=@payment OUTPUT;
    EXEC dbo.usp_RecordPayment @receipt,'Advance','Cash',@advance,@booking_id=@booking,@payment_id=@payment2 OUTPUT;
    IF @payment2<>@payment OR (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE payment_id=@payment)<>1
        THROW 50024,'Payment retry duplicated the ledger post.',1;
    SELECT i.invoice_no,i.status,i.total_amount,p.amount AS paid,f.category,f.sub_category,f.direction,f.amount AS ledger_amount
    FROM dbo.Invoice i JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
    JOIN dbo.FinancialTransaction f ON f.payment_id=p.payment_id WHERE p.payment_id=@payment;
    BEGIN TRY
        EXEC dbo.usp_RecordPayment 'RCP-P6-OVERRUN','Advance','Cash',@price,@booking_id=@booking;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50017 THROW;
        SELECT 'payment overrun' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    INSERT @evidence
    SELECT 'T3','After advance',CONCAT(i.invoice_no,', ',i.status,', ',f.category,'/',f.sub_category,'/',RTRIM(f.direction),', ',f.amount)
    FROM dbo.Invoice i JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
    JOIN dbo.FinancialTransaction f ON f.payment_id=p.payment_id WHERE p.payment_id=@payment;
    SET @paid=@price-@advance;
    SET @receipt=CONCAT('RCP-P6F-',@tag);
    EXEC dbo.usp_RecordPayment @receipt,'Full','Cash',@paid,@booking_id=@booking;
    EXEC dbo.usp_DeliverVehicle @booking,1,20,@delivery_id=@delivery OUTPUT;
    SELECT 'delivered' AS test,b.status AS booking_status,v.status AS vehicle_status,d.delivery_id
    FROM dbo.Booking b JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id JOIN dbo.Delivery d ON d.booking_id=b.booking_id
    WHERE b.booking_id=@booking;
    BEGIN TRY
        EXEC dbo.usp_DeliverVehicle @booking,1;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50015 THROW;
        SELECT 'duplicate delivery' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;

    SET @booking_no=CONCAT('BK-2026-T3',@tag);
    EXEC dbo.usp_BookVehicle @other,@vehicle2,@branch,@booking_no,@price,@booking_id=@booking2 OUTPUT;
    EXEC dbo.usp_RequestDiscount @booking2,@discount,N'Fixture request is above consultant authority.',@request OUTPUT;
    EXEC sys.sp_set_session_context N'app_user_id',@inventory;
    BEGIN TRY
        EXEC dbo.usp_DecideApproval @request,1;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50012 THROW;
        SELECT 'unauthorized discount decision' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC sys.sp_set_session_context N'app_user_id',@same_employee;
    BEGIN TRY
        EXEC dbo.usp_DecideApproval @request,1;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50019 THROW;
        SELECT 'same employee different account' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC sys.sp_set_session_context N'app_user_id',@alternate;
    BEGIN TRY
        EXEC dbo.usp_ExecuteApproval @request;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50018 THROW;
        SELECT 'unapproved discount execution' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC dbo.usp_DecideApproval @request,1;
    IF NOT EXISTS(SELECT 1 FROM dbo.ApprovalRequest WHERE approval_request_id=@request AND status='Executed')
        THROW 50024,'Authorized decision did not apply the discount.',1;
    EXEC sys.sp_set_session_context N'app_user_id',@admin;
    SET @discount=ROUND(@price*0.09,2);
    EXEC dbo.usp_RequestDiscount @booking2,@discount,N'Second fixture tests a stored approval.',@request2 OUTPUT;
    EXEC sys.sp_set_session_context N'app_user_id',@alternate;
    -- The fixture stages an Approved request to test the separately callable execution entry point.
    UPDATE dbo.ApprovalRequest SET status='Approved',decided_at=SYSUTCDATETIME() WHERE approval_request_id=@request2;
    INSERT dbo.ApprovalAction(approval_request_id,action,acted_by_user_id) VALUES (@request2,'Approved',@alternate);
    EXEC dbo.usp_ExecuteApproval @request2;
    BEGIN TRY
        EXEC dbo.usp_ExecuteApproval @request2;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50018 THROW;
        SELECT 'executed approval cannot run again' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;

    EXEC sys.sp_set_session_context N'app_user_id',@admin;
    EXEC dbo.usp_RequestTransfer @vehicle2,@branch2,@branch,N'Transfer booked fixture to its selling branch.',
         @booking_id=@booking2,@transfer_id=@transfer OUTPUT;
    BEGIN TRY
        INSERT @evidence
    SELECT 'T3','After failed settlement',
        CONCAT('Error ',l.error_number,', ',l.outcome,', owing ',@pre_balance,', invoices ',
        (SELECT COUNT(*) FROM dbo.Invoice WHERE booking_id=@booking2),', failed receipts ',
        (SELECT COUNT(*) FROM dbo.Payment WHERE receipt_no=@receipt),', new ledger rows ',
        (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE branch_id=@branch)-@pre_ledger)
    FROM dbo.TransactionLog l WHERE l.log_id>@log_begin AND l.procedure_name='usp_RecordPayment'
      AND l.error_number=50015 AND l.parameters=CONCAT('{"booking_id":',@booking2,'}');
    EXEC dbo.usp_ReceiveTransfer @transfer;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50015 THROW;
        SELECT 'receive before dispatch' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    SELECT @request=approval_request_id FROM dbo.ApprovalRequest WHERE transfer_id=@transfer;
    EXEC sys.sp_set_session_context N'app_user_id',@alternate;
    EXEC dbo.usp_DecideApproval @request,1;
    EXEC sys.sp_set_session_context N'app_user_id',@inventory;
    BEGIN TRY
        EXEC dbo.usp_DispatchTransfer @transfer,'Fixture Carrier';
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50012 THROW;
        SELECT 'cross-branch dispatch' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC sys.sp_set_session_context N'app_user_id',@admin;
    EXEC dbo.usp_DispatchTransfer @transfer,'Fixture Carrier';
    SELECT t.status,v.status AS vehicle_status,v.current_branch_id,t.from_branch_id,t.to_branch_id
    FROM dbo.VehicleTransfer t JOIN dbo.Vehicle v ON v.vehicle_id=t.vehicle_id WHERE t.transfer_id=@transfer;
    SET @pre_balance=@price-@discount;
    SELECT @pre_ledger=COUNT(*) FROM dbo.FinancialTransaction WHERE branch_id=@branch;
    SELECT 'before failed payment' AS stage,@pre_balance AS balance_due,
           (SELECT COUNT(*) FROM dbo.Invoice WHERE booking_id=@booking2) AS invoice_count;
    SET @receipt=CONCAT('RCP-P6X-',@tag);
    BEGIN TRY
        EXEC dbo.usp_RecordPayment @receipt,'Full','Cash',@pre_balance,@booking_id=@booking2;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50015 THROW;
        SELECT 'payment rolled back after posting' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    SELECT 'after failed payment' AS stage,b.status,b.fully_paid_at,b.agreed_price-b.discount_amount-b.trade_in_credit AS balance_due,
           (SELECT COUNT(*) FROM dbo.Invoice WHERE booking_id=@booking2) AS invoice_count,
           (SELECT COUNT(*) FROM dbo.InvoiceLine l JOIN dbo.Invoice i ON i.invoice_id=l.invoice_id WHERE i.booking_id=@booking2) AS line_count,
           (SELECT COUNT(*) FROM dbo.Payment WHERE receipt_no=@receipt) AS failed_receipts,
           (SELECT COUNT(*) FROM dbo.FinancialTransaction f JOIN dbo.Payment p ON p.payment_id=f.payment_id
            WHERE p.receipt_no=@receipt) AS failed_ledger_posts
    FROM dbo.Booking b WHERE b.booking_id=@booking2;
    IF (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE branch_id=@branch)<>@pre_ledger OR EXISTS(SELECT 1 FROM dbo.Invoice WHERE booking_id=@booking2) OR EXISTS(SELECT 1 FROM dbo.Payment WHERE receipt_no=@receipt) OR EXISTS(SELECT 1 FROM dbo.Booking WHERE booking_id=@booking2 AND (fully_paid_at IS NOT NULL OR agreed_price-discount_amount-trade_in_credit<>@pre_balance))
        THROW 50024,'Failed payment left upstream financial changes.',1;
    SELECT procedure_name,outcome,error_number,app_user_id,parameters FROM dbo.TransactionLog
    WHERE log_id>@log_begin AND procedure_name='usp_RecordPayment' AND error_number=50015
      AND parameters=CONCAT('{"booking_id":',@booking2,'}');
    IF NOT EXISTS(SELECT 1 FROM dbo.TransactionLog WHERE log_id>@log_begin AND procedure_name='usp_RecordPayment' AND error_number=50015 AND parameters=CONCAT('{"booking_id":',@booking2,'}') AND app_user_id=@admin)
        THROW 50024,'Payment failure log did not survive rollback.',1;
    INSERT @evidence
    SELECT 'T3','After failed settlement',
        CONCAT('Error ',l.error_number,', ',l.outcome,', owing ',@pre_balance,', invoices ',
        (SELECT COUNT(*) FROM dbo.Invoice WHERE booking_id=@booking2),', failed receipts ',
        (SELECT COUNT(*) FROM dbo.Payment WHERE receipt_no=@receipt),', new ledger rows ',
        (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE branch_id=@branch)-@pre_ledger)
    FROM dbo.TransactionLog l WHERE l.log_id>@log_begin AND l.procedure_name='usp_RecordPayment'
      AND l.error_number=50015 AND l.parameters=CONCAT('{"booking_id":',@booking2,'}');
    EXEC dbo.usp_ReceiveTransfer @transfer;
    SELECT t.status,v.status AS vehicle_status,v.current_branch_id FROM dbo.VehicleTransfer t
    JOIN dbo.Vehicle v ON v.vehicle_id=t.vehicle_id WHERE t.transfer_id=@transfer;
    SET @receipt=CONCAT('RCP-P6R-',@tag);
    EXEC dbo.usp_RecordPayment @receipt,'Advance','Cash',@advance,@booking_id=@booking2;
    EXEC dbo.usp_CancelBooking @booking2,'Other',@refund OUTPUT;
    IF @refund IS NULL OR EXISTS(SELECT 1 FROM dbo.Payment WHERE approval_request_id=@refund)
        THROW 50024,'Cancellation issued a refund before approval.',1;
    EXEC sys.sp_set_session_context N'app_user_id',@alternate;
    EXEC dbo.usp_DecideApproval @refund,1;
    IF NOT EXISTS(SELECT 1 FROM dbo.Booking WHERE booking_id=@booking2 AND cancel_reason='Other')
        THROW 50024,'Approved cancellation did not retain its reason.',1;
    SELECT b.status AS refunded_booking,v.status AS released_vehicle,p.payment_type,f.direction,p.amount
    FROM dbo.Booking b JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id
    JOIN dbo.Payment p ON p.approval_request_id=@refund JOIN dbo.FinancialTransaction f ON f.payment_id=p.payment_id
    WHERE b.booking_id=@booking2;
    EXEC sys.sp_set_session_context N'app_user_id',@admin;

    SET @booking_no=CONCAT('BK-2026-U',@tag);
    EXEC dbo.usp_BookVehicle @other,@vehicle3,@branch,@booking_no,@price,@booking_id=@booking2 OUTPUT;
    EXEC dbo.usp_CancelBooking @booking2,'CustomerRequest',@refund OUTPUT;
    IF @refund IS NOT NULL OR NOT EXISTS(SELECT 1 FROM dbo.Vehicle WHERE vehicle_id=@vehicle3 AND status='Available')
        THROW 50024,'Unpaid cancellation did not release the vehicle.',1;
    SELECT 'unpaid cancellation' AS test,status FROM dbo.Vehicle WHERE vehicle_id=@vehicle3;

    SET @booking_no=CONCAT('BK-2026-L',@tag);
    EXEC dbo.usp_BookVehicle @other,@vehicle3,@branch,@booking_no,@price,
         @payment_mode='BankLease',@lease_bank='Meezan',@booking_id=@booking2 OUTPUT;
    SET @receipt=CONCAT('RCP-P6LA-',@tag);
    EXEC dbo.usp_RecordPayment @receipt,'Advance','Cash',@advance,@booking_id=@booking2;
    SET @receipt=CONCAT('RCP-P6LD-',@tag);
    INSERT @evidence
    SELECT 'T3','After advance',CONCAT(i.invoice_no,', ',i.status,', ',f.category,'/',f.sub_category,'/',RTRIM(f.direction),', ',f.amount)
    FROM dbo.Invoice i JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
    JOIN dbo.FinancialTransaction f ON f.payment_id=p.payment_id WHERE p.payment_id=@payment;
    SET @paid=@price-@advance;
    DECLARE @test_lease nvarchar(100)=CONCAT(N'Synthetic phase 6 ',@tag);
    EXEC dbo.usp_RecordPayment @receipt,'LeaseDisbursement','BankLease',@paid,@booking_id=@booking2,
         @lease_reference=@test_lease,@payment_id=@payment OUTPUT;
    IF NOT EXISTS(SELECT 1 FROM dbo.Vehicle v JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id
                  WHERE v.vehicle_id=@vehicle3 AND b.booking_id=@booking2 AND v.status='Sold' AND b.fully_paid_at IS NOT NULL)
        THROW 50024,'Valid lease disbursement did not settle the booking.',1;
    SELECT 'lease settled' AS test,payment_type,amount,CASE WHEN lease_reference_enc IS NOT NULL THEN 1 ELSE 0 END AS encrypted_reference
    FROM dbo.Payment WHERE payment_id=@payment;

    PRINT 'Workshop, stock, scheduler and expenses';
    SET @job_no=CONCAT('JC-P6A-',@tag);
    EXEC dbo.usp_OpenServiceJob @job_no,@customer_vehicle,@branch,'Repair',N'Fixture repair',10,@next_day,
         @inquiry_id=@service_lead,@service_job_id=@job OUTPUT;
    SET @job_no=CONCAT('JC-P6B-',@tag);
    EXEC dbo.usp_OpenServiceJob @job_no,@customer_vehicle,@branch,'Warranty',N'Fixture warranty',10,@next_day,
         @priority='Urgent',@service_job_id=@queued OUTPUT;
    SELECT service_job_id,status,bay_no FROM dbo.ServiceJob WHERE service_job_id IN (@job,@queued);
    IF NOT EXISTS(SELECT 1 FROM dbo.ServiceJob WHERE service_job_id=@job AND status='InProgress' AND bay_no=1) OR NOT EXISTS(SELECT 1 FROM dbo.ServiceJob WHERE service_job_id=@queued AND status='Queued' AND bay_no IS NULL)
        THROW 50024,'Bay allocation and full-workshop queuing differ from the model.',1;
    BEGIN TRY
        EXEC dbo.usp_IssuePart @job,@part,11,100;
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50020 THROW;
        SELECT 'insufficient parts' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC dbo.usp_IssuePart @job,@part,2,100;
    EXEC dbo.usp_IssuePart @job,@part,2,100;
    SELECT qty_on_hand,(SELECT COUNT(*) FROM dbo.StockMovement WHERE service_job_id=@job) AS movements
    FROM dbo.BranchStock WHERE branch_id=@branch AND item_id=@part;
    IF NOT EXISTS(SELECT 1 FROM dbo.BranchStock WHERE branch_id=@branch AND item_id=@part AND qty_on_hand=8) OR (SELECT COUNT(*) FROM dbo.StockMovement WHERE service_job_id=@job)<>1
        THROW 50024,'Part retry deducted stock twice.',1;
    UPDATE dbo.ServiceJob SET opened_at=DATEADD(hour,-26,@now),promised_at=DATEADD(hour,-25,@now) WHERE service_job_id=@queued;
    EXEC dbo.usp_EscalateOverdueJobs @queued;
    EXEC dbo.usp_EscalateOverdueJobs @queued;
    SELECT j.escalation_level,a.alert_type,a.severity,COUNT(*) AS open_alerts
    FROM dbo.ServiceJob j JOIN dbo.SystemAlert a ON a.service_job_id=j.service_job_id
    WHERE j.service_job_id=@queued AND a.acknowledged_at IS NULL GROUP BY j.escalation_level,a.alert_type,a.severity;
    IF (SELECT COUNT(*) FROM dbo.SystemAlert WHERE service_job_id=@queued AND alert_type='JobEscalated' AND severity='Critical' AND acknowledged_at IS NULL)<>1
        THROW 50024,'Repeated escalation must produce one open critical alert.',1;
    BEGIN TRY
        EXEC dbo.usp_RecordExpense @branch,'Invalid',100,N'Fixture expense';
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50013 THROW;
        SELECT 'invalid expense category' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    BEGIN TRY
        EXEC dbo.usp_RecordExpense @branch,'Other',100001,N'Fixture expense';
        THROW 50024,'Expected failure was not raised.',1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER()<>50021 THROW;
        SELECT 'expense exceeds budget' AS test,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS observed;
    END CATCH;
    EXEC dbo.usp_RecordExpense @branch,'Other',100,N'Phase 6 fixture expense',@txn_id=@txn OUTPUT;
    SELECT txn_id,category,sub_category,direction,amount FROM dbo.FinancialTransaction WHERE txn_id=@txn;
    SELECT 'All 18 required procedure entry points exercised' AS result;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    SET @other_error=ERROR_NUMBER();
    SELECT ERROR_NUMBER() AS test_error,ERROR_LINE() AS error_line,ERROR_PROCEDURE() AS error_procedure,ERROR_MESSAGE() AS message;
END CATCH;

BEGIN TRAN;
DELETE FROM dbo.FinancialTransaction WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.Payment WHERE invoice_id IN (SELECT invoice_id FROM dbo.Invoice WHERE branch_id IN (@branch,@branch2));
DELETE FROM dbo.InvoiceLine WHERE invoice_id IN (SELECT invoice_id FROM dbo.Invoice WHERE branch_id IN (@branch,@branch2));
DELETE FROM dbo.Invoice WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.ApprovalAction WHERE approval_request_id IN (SELECT approval_request_id FROM dbo.ApprovalRequest WHERE branch_id IN (@branch,@branch2));
DELETE FROM dbo.ApprovalRequest WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.VehicleTransfer WHERE vehicle_id IN (@vehicle,@vehicle2,@vehicle3);
DELETE FROM dbo.Delivery WHERE booking_id IN (SELECT booking_id FROM dbo.Booking WHERE vehicle_id IN (@vehicle,@vehicle2,@vehicle3));
DELETE FROM dbo.Booking WHERE vehicle_id IN (@vehicle,@vehicle2,@vehicle3);
DELETE FROM dbo.SystemAlert WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.StockMovement WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.ServiceJobPart WHERE service_job_id IN (@job,@queued);
DELETE FROM dbo.ServiceJob WHERE customer_vehicle_id=@customer_vehicle;
DELETE FROM dbo.CustomerVehicle WHERE customer_vehicle_id=@customer_vehicle;
DELETE FROM dbo.ServiceBay WHERE workshop_id IN (@shop,@shop2);
DELETE FROM dbo.Workshop WHERE workshop_id IN (@shop,@shop2);
DELETE FROM dbo.BranchStock WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.BranchBudget WHERE branch_id IN (@branch,@branch2);
DELETE FROM dbo.ConsultantAssignment WHERE inquiry_id IN (@lead,@other,@unassigned,@service_lead);
DELETE FROM dbo.ConsultantStatusHistory WHERE consultant_id=@consultant;
DELETE FROM dbo.InquiryStatusHistory WHERE inquiry_id IN (@lead,@other,@unassigned,@service_lead);
DELETE FROM dbo.Inquiry WHERE inquiry_id IN (@lead,@other,@unassigned,@service_lead);
DELETE FROM dbo.VehicleStatusHistory WHERE vehicle_id IN (@vehicle,@vehicle2,@vehicle3);
DELETE FROM dbo.Vehicle WHERE vehicle_id IN (@vehicle,@vehicle2,@vehicle3);
UPDATE dbo.TransactionLog SET app_user_id=NULL WHERE app_user_id IN (@alternate,@same_employee);
DELETE FROM dbo.AppUser WHERE app_user_id IN (@alternate,@same_employee);
DELETE FROM dbo.SalesConsultant WHERE employee_id=@consultant;
DELETE FROM dbo.Employee WHERE employee_id=@consultant;
DELETE FROM dbo.Branch WHERE branch_id IN (@branch,@branch2)
  AND branch_code IN (@source_branch_code,@destination_branch_code);
COMMIT;
EXEC sys.sp_set_session_context N'app_user_id',NULL;
IF @other_error IS NOT NULL THROW 50024,'Procedure suite failed. See its recorded SQL error.',1;
SELECT 'PASS. Fixture removed. TransactionLog outcomes retained.' AS result;

SELECT scenario,check_name,observed FROM @evidence ORDER BY scenario;