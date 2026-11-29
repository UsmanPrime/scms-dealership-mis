/*
Core transaction procedures | inspection reference

Definitions below are copied verbatim from db/20_procedures.sql.
The enclosing comment makes this file inspection-only. Use the classroom
installer or db/deploy_procedures.cmd for deployment. The complete bundle
supplies schema and seeds, authorization, logging, settlement and encryption
helpers, Seq_Phase6Invoice, role grants, integrity indexes, and the booking,
assignment and payment triggers.

CREATE OR ALTER PROCEDURE dbo.usp_BookVehicle
    @inquiry_id bigint, @vehicle_id int, @branch_id int, @booking_no varchar(20),
    @agreed_price decimal(14,2), @discount_amount decimal(14,2)=0,
    @payment_mode varchar(11)='Cash', @lease_bank varchar(12)=NULL,
    @booking_id int=NULL OUTPUT, @trade_in_valuation_id int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)='{"vehicle_id":'+COALESCE(CONVERT(varchar(12),@vehicle_id),'null')+'}';
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow 'booking.create',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle_status varchar(9), @variant int, @requested_variant int,
                @list decimal(14,2), @inquiry_status varchar(11), @consultant int,
                @limit decimal(5,2), @pct decimal(5,2), @approval int, @credit decimal(14,2)=0;
        SELECT @vehicle_status=v.status,@variant=v.variant_id,
               @list=COALESCE(v.asking_price,m.list_price)
        FROM dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) JOIN dbo.Variant m ON m.variant_id=v.variant_id
        WHERE v.vehicle_id=@vehicle_id;
        IF @vehicle_status IS NULL THROW 50014,'Vehicle is unavailable or does not exist.',1;
        SELECT @inquiry_status=i.status,@requested_variant=i.variant_id,@consultant=a.consultant_id,
               @limit=s.discount_limit_pct
        FROM dbo.Inquiry i WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.Customer c ON c.customer_id=i.customer_id AND c.cnic_hash IS NOT NULL
        JOIN dbo.ConsultantAssignment a ON a.inquiry_id=i.inquiry_id AND a.ended_at IS NULL
        JOIN dbo.SalesConsultant s ON s.employee_id=a.consultant_id
        JOIN dbo.Employee e ON e.employee_id=s.employee_id AND e.is_active=1 AND e.branch_id=i.preferred_branch_id
        WHERE i.inquiry_id=@inquiry_id AND i.preferred_branch_id=@branch_id AND i.inquiry_type<>'Service';
        IF @inquiry_status IS NULL THROW 50014,'An assigned sales inquiry and identified customer are required.',1;
        IF @vehicle_status<>'Available'
           OR EXISTS (SELECT 1 FROM dbo.Booking WHERE vehicle_id=@vehicle_id AND status IN ('Pending','Confirmed'))
            THROW 50010,'Vehicle is already booked or unavailable.',1;
        IF @inquiry_status NOT IN ('Contacted','Negotiation','TestDrive')
           OR @requested_variant<>@variant
           OR NOT EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_id=@branch_id AND is_active=1 AND branch_type='Showroom')
           OR EXISTS(SELECT 1 FROM dbo.VehicleTransfer WHERE vehicle_id=@vehicle_id AND status IN ('Requested','Approved','Dispatched'))
            THROW 50015,'Current state does not allow vehicle booking.',1;
        IF @booking_no IS NULL OR @booking_no NOT LIKE 'BK-[0-9][0-9][0-9][0-9]-_%'
           OR @agreed_price IS NULL OR @agreed_price<=0 OR @agreed_price<>@list
           OR @discount_amount IS NULL OR @discount_amount<0 OR @discount_amount>=@agreed_price
           OR @payment_mode IS NULL OR @payment_mode NOT IN ('Cash','BankLease','Installment')
           OR (@payment_mode='BankLease' AND (@lease_bank IS NULL OR @lease_bank NOT IN ('Meezan','HBL','MCB','BankAlfalah','UBL')))
           OR (@payment_mode<>'BankLease' AND @lease_bank IS NOT NULL)
            THROW 50013,'The supplied booking values are invalid.',1;
        IF @trade_in_valuation_id IS NOT NULL
        BEGIN
            SET @credit=NULL;
            SELECT @credit=offered_price FROM dbo.TradeInValuation WITH (UPDLOCK,HOLDLOCK)
            WHERE valuation_id=@trade_in_valuation_id AND inquiry_id=@inquiry_id AND status='Accepted';
            IF @credit IS NULL OR @credit+@discount_amount>=@agreed_price
                THROW 50013,'An eligible trade in valuation is required.',1;
        END;
        IF EXISTS(SELECT 1 FROM dbo.Booking WHERE booking_no=@booking_no)
            THROW 50022,'The booking number has already been used.',1;
        INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,
                           agreed_price,discount_amount,payment_mode,lease_bank,trade_in_valuation_id,trade_in_credit)
        VALUES (@booking_no,@inquiry_id,@vehicle_id,@consultant,@branch_id,@list,
                @agreed_price,@discount_amount,@payment_mode,@lease_bank,@trade_in_valuation_id,@credit);
        SET @booking_id=SCOPE_IDENTITY();
        UPDATE dbo.Inquiry SET status='Booked',status_changed_at=@started WHERE inquiry_id=@inquiry_id;
        IF @discount_amount*100>@agreed_price*@limit
        BEGIN
            EXEC dbo.usp_AuthorizeOrThrow 'approval.request.discount',@actor OUTPUT,@employee OUTPUT,
                 @actor_branch OUTPUT,@role OUTPUT,@branch_id,@consultant;
            SET @pct=100*@discount_amount/@agreed_price;
            EXEC dbo.usp_CreateApprovalRequest 'Discount',@actor,@branch_id,@booking_id,NULL,
                 @discount_amount,@pct,N'Booking discount exceeds consultant authority.',@approval OUTPUT;
        END;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF @error IN (2601,2627) AND ERROR_MESSAGE() LIKE '%UX_Booking_ActiveVehicle%'
            SET @error=50010;
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        IF @error=50010 THROW 50010,'Vehicle is already booked or unavailable.',1;
        THROW;
    END CATCH;
END;

CREATE OR ALTER PROCEDURE dbo.usp_AssignConsultant
    @branch_id int, @inquiry_id bigint=NULL, @assignment_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow 'inquiry.assign',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @selected bigint, @specialization varchar(12), @consultant int;
        SET @assignment_id=NULL;
        SELECT TOP(1) @selected=i.inquiry_id,
               @specialization=CASE WHEN i.payment_preference IN ('BankLease','Installment') THEN 'Financing'
                                    WHEN m.segment='Commercial' THEN 'Commercial'
                                    WHEN i.inquiry_type='TradeIn' THEN 'UsedCars' ELSE 'NewCars' END
        FROM dbo.Inquiry i WITH (UPDLOCK,READPAST,ROWLOCK)
        JOIN dbo.Variant v ON v.variant_id=i.variant_id
        JOIN dbo.VehicleModel m ON m.model_id=v.model_id
        WHERE i.preferred_branch_id=@branch_id AND (@inquiry_id IS NULL OR i.inquiry_id=@inquiry_id)
          AND i.inquiry_type<>'Service' AND i.status IN ('New','Contacted','TestDrive','Negotiation')
          AND NOT EXISTS(SELECT 1 FROM dbo.ConsultantAssignment ca WHERE ca.inquiry_id=i.inquiry_id AND ca.ended_at IS NULL)
        ORDER BY CASE i.priority WHEN 'Hot' THEN 1 WHEN 'Warm' THEN 2 ELSE 3 END,i.inquiry_at,i.inquiry_id;
        IF @selected IS NULL THROW 50015,'No eligible unassigned sales inquiry was found.',1;
        SELECT TOP(1) @consultant=s.employee_id
        FROM dbo.SalesConsultant s WITH (UPDLOCK,READPAST,ROWLOCK)
        JOIN dbo.Employee e ON e.employee_id=s.employee_id
        CROSS APPLY (SELECT COUNT(*) open_leads FROM dbo.ConsultantAssignment a
                     WHERE a.consultant_id=s.employee_id AND a.ended_at IS NULL) workload
        WHERE e.branch_id=@branch_id AND e.is_active=1 AND workload.open_leads<s.max_open_leads
          AND s.availability_status IN ('Available','Completed','Assigned')
        ORDER BY CASE WHEN s.specialization=@specialization THEN 0 ELSE 1 END,
                 workload.open_leads,s.last_assigned_at,s.employee_id;
        IF @consultant IS NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.SystemAlert
                           WHERE inquiry_id=@selected AND alert_type='LeadUnassigned' AND acknowledged_at IS NULL)
                INSERT dbo.SystemAlert(alert_type,branch_id,inquiry_id,message)
                VALUES ('LeadUnassigned',@branch_id,@selected,N'No eligible consultant is available.');
        END
        ELSE
        BEGIN
            INSERT dbo.ConsultantAssignment(inquiry_id,consultant_id,assigned_by_user_id)
            VALUES (@selected,@consultant,@actor);
            SET @assignment_id=SCOPE_IDENTITY();
        END;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;

CREATE OR ALTER PROCEDURE dbo.usp_RecordPayment
    @receipt_no varchar(25), @payment_type varchar(17), @method varchar(12), @amount decimal(14,2),
    @booking_id int=NULL, @service_job_id int=NULL, @instrument_ref varchar(30)=NULL,
    @installment_no tinyint=NULL, @lease_reference nvarchar(100)=NULL, @payment_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)='{"booking_id":'+COALESCE(CONVERT(varchar(12),@booking_id),'null')+'}';
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow 'payment.create',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF (@booking_id IS NULL AND @service_job_id IS NULL) OR (@booking_id IS NOT NULL AND @service_job_id IS NOT NULL)
           OR @receipt_no IS NULL OR @receipt_no NOT LIKE 'RCP-_%' OR @amount IS NULL OR @amount<=0
           OR @payment_type IS NULL OR @payment_type NOT IN ('Advance','Full','Installment','LeaseDisbursement','ServiceBill')
           OR @method IS NULL OR @method NOT IN ('Cash','BankTransfer','Card','Cheque','PayOrder','BankLease')
           OR (@method='BankLease' AND @payment_type<>'LeaseDisbursement')
           OR (@payment_type='LeaseDisbursement' AND (@method<>'BankLease' OR NULLIF(TRIM(@lease_reference),N'') IS NULL))
           OR (@payment_type<>'LeaseDisbursement' AND @lease_reference IS NOT NULL)
           OR (@payment_type='Installment' AND ISNULL(@installment_no,0)=0)
           OR (@payment_type<>'Installment' AND @installment_no IS NOT NULL)
            THROW 50013,'The supplied payment values are invalid.',1;
        DECLARE @branch int,@vehicle int,@inquiry bigint,@lease_bank varchar(12),@mode varchar(11),@status varchar(12),
                @invoice int,@invoice_status varchar(8),@net decimal(14,2),@agreed decimal(14,2),
                @discount decimal(14,2),@credit decimal(14,2),@paid decimal(19,2),@new bit=0,
                @sequence bigint,@invoice_no varchar(25),@cipher varbinary(256),
                @lease_hash char(64)=dbo.fn_HashText(@lease_reference),@stock_status varchar(9),@key_lock int,@key_resource nvarchar(120);
        SET @payment_id=NULL;
        IF @booking_id IS NOT NULL
        BEGIN
            SELECT @vehicle=vehicle_id FROM dbo.Booking WHERE booking_id=@booking_id;
            SELECT @stock_status=status FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
            SELECT @branch=branch_id,@status=status,@lease_bank=lease_bank,@mode=payment_mode,
                   @agreed=agreed_price,@discount=discount_amount,@credit=trade_in_credit,
                   @net=agreed_price-discount_amount-trade_in_credit
            FROM dbo.Booking WITH (UPDLOCK,HOLDLOCK) WHERE booking_id=@booking_id;
            SELECT @invoice=invoice_id,@invoice_status=status FROM dbo.Invoice WITH (UPDLOCK,HOLDLOCK) WHERE booking_id=@booking_id;
            IF @payment_type='ServiceBill' OR (@payment_type='LeaseDisbursement' AND @mode<>'BankLease')
               OR (@payment_type='Installment' AND @mode<>'Installment')
                THROW 50013,'Payment type does not match the booking.',1;
        END
        ELSE
        BEGIN
            SELECT @branch=w.branch_id,@status=j.status,@inquiry=j.inquiry_id
            FROM dbo.ServiceJob j WITH (UPDLOCK,HOLDLOCK) JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
            WHERE j.service_job_id=@service_job_id;
            SELECT @invoice=invoice_id,@net=total_amount,@invoice_status=status
            FROM dbo.Invoice WITH (UPDLOCK,HOLDLOCK) WHERE service_job_id=@service_job_id;
            IF @payment_type<>'ServiceBill' OR @invoice IS NULL
                THROW 50015,'A completed service job requires an existing service invoice.',1;
        END;
        IF @branch IS NULL THROW 50014,'Payment target is unavailable.',1;
        SELECT @payment_id=payment_id FROM dbo.Payment WITH (UPDLOCK,HOLDLOCK) WHERE receipt_no=@receipt_no;
        IF @payment_id IS NOT NULL AND NOT EXISTS
        (
            SELECT 1 FROM dbo.Payment WHERE payment_id=@payment_id AND invoice_id=@invoice AND amount=@amount
              AND payment_type=@payment_type AND method=@method
              AND ISNULL(installment_no,0)=ISNULL(@installment_no,0)
              AND ISNULL(instrument_ref,'')=ISNULL(@instrument_ref,'')
              AND ISNULL(lease_reference_hash,'')=ISNULL(@lease_hash,'')
        )
            THROW 50022,'The receipt number has already been used for a different payment.',1;
        IF @payment_id IS NULL
        BEGIN
            IF (@booking_id IS NOT NULL AND @status NOT IN ('Pending','Confirmed'))
               OR (@service_job_id IS NOT NULL AND @status<>'Completed') OR @invoice_status='Void'
                THROW 50015,'Current state does not allow payment.',1;
            IF EXISTS(SELECT 1 FROM dbo.ApprovalRequest WHERE booking_id=@booking_id AND request_type='Refund'
                      AND status IN ('Pending','Approved'))
                THROW 50018,'Resolve the pending refund before recording another payment.',1;
            SELECT @paid=COALESCE(SUM(CASE WHEN payment_type='Refund' THEN -amount ELSE amount END),0)
            FROM dbo.Payment WHERE invoice_id=@invoice;
            IF @paid+@amount>@net OR (@payment_type IN ('Full','LeaseDisbursement') AND @paid+@amount<>@net)
               OR (@payment_type='LeaseDisbursement' AND (@paid<100000 OR @paid<@net*0.05))
                THROW 50017,'Amount is inconsistent with the outstanding balance.',1;
            IF @installment_no IS NOT NULL AND EXISTS(SELECT 1 FROM dbo.Payment
                         WHERE invoice_id=@invoice AND installment_no=@installment_no)
                THROW 50022,'This installment has already been recorded.',1;
            IF @payment_type='LeaseDisbursement'
            BEGIN
                SET @key_resource=CONCAT(N'SCMS.Lease.',@lease_hash);
                EXEC @key_lock=sys.sp_getapplock @Resource=@key_resource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
                IF @key_lock<0 THROW 50023,'Could not obtain the lease reference lock.',1;
                IF EXISTS(SELECT 1 FROM dbo.Payment WHERE lease_reference_hash=@lease_hash)
                    THROW 50022,'The lease reference has already been used.',1;
                EXEC dbo.usp_EncryptLeaseReference @lease_reference,@cipher OUTPUT;
            END;
            IF @invoice IS NULL
            BEGIN
                SET @sequence=NEXT VALUE FOR dbo.Seq_Phase6Invoice;
                SELECT @invoice_no=CONCAT('INV-',branch_code,'-',YEAR(DATEADD(hour,5,@started)),'-',
                    CASE WHEN @sequence<100000 THEN RIGHT(CONCAT('00000',@sequence),6)
                         ELSE CONVERT(varchar(10),@sequence) END)
                FROM dbo.Branch WHERE branch_id=@branch;
                INSERT dbo.Invoice(invoice_no,booking_id,branch_id,issued_by_user_id,total_amount,issued_at)
                VALUES (@invoice_no,@booking_id,@branch,@actor,@net,@started);
                SET @invoice=SCOPE_IDENTITY();
                SET @new=1;
            END;
            INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,paid_at,received_by_user_id,
                               installment_no,lease_bank,lease_reference_enc,lease_reference_hash,instrument_ref)
            VALUES (@receipt_no,@invoice,@payment_type,@method,@amount,@started,@actor,@installment_no,
                    CASE WHEN @payment_type='LeaseDisbursement' THEN @lease_bank END,@cipher,@lease_hash,@instrument_ref);
            SET @payment_id=SCOPE_IDENTITY();
            IF @new=1
            BEGIN
                INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,vehicle_id,unit_price)
                VALUES (@invoice,1,'Vehicle',N'Vehicle',@vehicle,@agreed);
                IF @discount>0 INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
                               VALUES (@invoice,2,'Discount',N'Booking discount',-@discount);
                IF @credit>0 INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
                             VALUES (@invoice,3,'TradeInCredit',N'Trade in credit',-@credit);
            END;
            SET @paid+=@amount;
            UPDATE dbo.Invoice SET status=CASE WHEN @paid=@net THEN 'Paid' ELSE 'PartPaid' END,total_amount=@net
            WHERE invoice_id=@invoice;
            IF @booking_id IS NOT NULL EXEC dbo.usp_SettleBooking @booking_id,@paid,@started;
            IF @service_job_id IS NOT NULL AND @paid=@net
            BEGIN
                UPDATE dbo.ServiceJob SET status='Closed',closed_at=@started WHERE service_job_id=@service_job_id;
                UPDATE dbo.Inquiry SET status='Delivered',status_changed_at=@started,closed_at=@started
                WHERE inquiry_id=@inquiry AND status='Booked';
            END;
        END;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;
*/
