USE ScmsDB;
GO
-- Built by tools/database/build_trigger_bundle.py. Edit the numbered sources.
IF DB_NAME() <> N'ScmsDB' THROW 50025,'The trigger and procedure bundle must deploy in ScmsDB.',1;
IF @@TRANCOUNT <> 0 THROW 50025,'Use a clean connection to deploy the trigger and procedure bundle.',1;
SET IMPLICIT_TRANSACTIONS OFF;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
BEGIN TRY
    BEGIN TRAN;
    EXEC sys.sp_executesql N'SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;';
    EXEC sys.sp_executesql N'IF (SELECT value_in_use FROM sys.configurations WHERE name=''nested triggers'') <> 1
    THROW 50025,''Trigger deployment requires nested AFTER triggers.'',1;';
    EXEC sys.sp_executesql N'-- Automatic stock recovery can occur in a maintenance session with no application user.
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N''dbo.SystemAlert'')
      AND name=N''CK_SystemAlert_conditional'' AND definition LIKE ''%acknowledged_by_user_id%LowStock%LowVehicleStock%''
)
BEGIN
    ALTER TABLE dbo.SystemAlert DROP CONSTRAINT CK_SystemAlert_conditional;
    ALTER TABLE dbo.SystemAlert WITH CHECK ADD CONSTRAINT CK_SystemAlert_conditional CHECK (
        (alert_type <> ''LowStock'' OR item_id IS NOT NULL)
        AND (alert_type <> ''LowVehicleStock'' OR variant_id IS NOT NULL)
        AND (alert_type NOT IN (''JobOverdue'',''JobEscalated'') OR service_job_id IS NOT NULL)
        AND (alert_type <> ''LeadUnassigned'' OR inquiry_id IS NOT NULL)
        AND ((acknowledged_at IS NULL AND acknowledged_by_user_id IS NULL)
             OR (acknowledged_at IS NOT NULL AND
                 (acknowledged_by_user_id IS NOT NULL OR alert_type IN (''LowStock'',''LowVehicleStock''))))
    );
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Vehicle_StatusGuard ON dbo.Vehicle
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.vehicle_id=i.vehicle_id
        WHERE (d.vehicle_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''Vehicle'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid Vehicle status transition.'',1;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.vehicle_id=i.vehicle_id
        WHERE i.status=''Sold'' AND d.status=''Reserved''
          AND NOT EXISTS (SELECT 1 FROM dbo.Booking b WHERE b.vehicle_id=i.vehicle_id
                          AND b.status=''Confirmed'' AND b.fully_paid_at IS NOT NULL)
    )
        THROW 50026,''Selling a reserved vehicle requires a fully paid booking.'',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));
    DECLARE @now datetime2(3)=SYSUTCDATETIME();
    INSERT dbo.VehicleStatusHistory(vehicle_id,from_status,to_status,changed_at,changed_by_user_id, branch_id)
    SELECT i.vehicle_id,d.status,i.status,
           CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END,
           @actor,i.current_branch_id
    FROM inserted i LEFT JOIN deleted d ON d.vehicle_id=i.vehicle_id
    WHERE d.vehicle_id IS NULL OR i.status<>d.status;

    UPDATE v SET status_changed_at=@now
    FROM dbo.Vehicle v JOIN inserted i ON i.vehicle_id=v.vehicle_id
    JOIN deleted d ON d.vehicle_id=i.vehicle_id
    WHERE i.status<>d.status AND i.status_changed_at=d.status_changed_at;

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT ''VehicleStatusChanged'',''Vehicle'',i.vehicle_id,i.current_branch_id,
           (SELECT i.vehicle_id,i.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i LEFT JOIN deleted d ON d.vehicle_id=i.vehicle_id
    WHERE d.vehicle_id IS NULL OR i.status<>d.status;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Inquiry_StatusHistory ON dbo.Inquiry
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.inquiry_id=i.inquiry_id
        WHERE (d.inquiry_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''Inquiry'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid Inquiry status transition.'',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));
    DECLARE @now datetime2(3)=SYSUTCDATETIME();
    INSERT dbo.InquiryStatusHistory(inquiry_id,from_status,to_status,changed_at,changed_by_user_id)
    SELECT i.inquiry_id,d.status,i.status,
           CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END,@actor
    FROM inserted i LEFT JOIN deleted d ON d.inquiry_id=i.inquiry_id
    WHERE d.inquiry_id IS NULL OR i.status<>d.status;

    -- A newly contacted lead keeps its original contact time on later transitions.
    UPDATE q SET status_changed_at=CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END,
                 first_contact_at=CASE WHEN d.status=''New'' AND i.first_contact_at IS NULL
                                       THEN CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END
                                       ELSE i.first_contact_at END
    FROM dbo.Inquiry q JOIN inserted i ON i.inquiry_id=q.inquiry_id
    JOIN deleted d ON d.inquiry_id=i.inquiry_id
    WHERE i.status<>d.status AND (i.status_changed_at=d.status_changed_at OR (d.status=''New'' AND i.first_contact_at IS NULL));

    UPDATE s SET availability_status=''Busy'',status_changed_at=SYSUTCDATETIME()
    FROM dbo.SalesConsultant s
    JOIN dbo.ConsultantAssignment a ON a.consultant_id=s.employee_id AND a.ended_at IS NULL
    JOIN inserted i ON i.inquiry_id=a.inquiry_id
    JOIN deleted d ON d.inquiry_id=i.inquiry_id
    WHERE i.status<>d.status AND i.status IN (''TestDrive'',''Negotiation'')
      AND s.availability_status=''Assigned'';
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Vehicle_LowStockAlert ON dbo.Vehicle
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @levels TABLE(branch_id int,variant_id int,is_low bit,PRIMARY KEY(branch_id,variant_id));
    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));

    -- A branch change can affect both the old and new stock counts.
    ;WITH Changes AS (
        SELECT i.current_branch_id AS new_branch,i.variant_id AS new_variant,i.status AS new_status,
               d.current_branch_id AS old_branch,d.variant_id AS old_variant,d.status AS old_status
        FROM inserted i FULL JOIN deleted d ON d.vehicle_id=i.vehicle_id
        WHERE i.vehicle_id IS NULL OR d.vehicle_id IS NULL OR i.status<>d.status
           OR i.current_branch_id<>d.current_branch_id OR i.variant_id<>d.variant_id
    ),
    Affected AS (
        SELECT new_branch AS branch_id,new_variant AS variant_id FROM Changes WHERE new_status=''Available''
        UNION
        SELECT old_branch,old_variant FROM Changes WHERE old_status=''Available''
    )
    INSERT @levels
    SELECT x.branch_id,x.variant_id,CASE WHEN stock.available_count<m.min_branch_stock THEN 1 ELSE 0 END
    FROM Affected x
    JOIN dbo.Variant m ON m.variant_id=x.variant_id AND m.is_popular=1 AND m.min_branch_stock>0
    JOIN dbo.Branch b ON b.branch_id=x.branch_id AND b.branch_type=''Showroom''
    CROSS APPLY (
        SELECT COUNT(*) AS available_count FROM dbo.Vehicle v
        WHERE v.current_branch_id=x.branch_id AND v.variant_id=x.variant_id AND v.status=''Available''
    ) stock;

    UPDATE a SET acknowledged_at=SYSUTCDATETIME(),acknowledged_by_user_id=@actor
    FROM dbo.SystemAlert a JOIN @levels l ON l.branch_id=a.branch_id AND l.variant_id=a.variant_id
    WHERE l.is_low=0 AND a.alert_type=''LowVehicleStock'' AND a.acknowledged_at IS NULL;

    INSERT dbo.SystemAlert(alert_type,branch_id,variant_id,message)
    SELECT ''LowVehicleStock'',l.branch_id,l.variant_id,N''Available vehicles are below the branch threshold.''
    FROM @levels l WHERE l.is_low=1 AND NOT EXISTS (
        SELECT 1 FROM dbo.SystemAlert a WITH (UPDLOCK,HOLDLOCK)
        WHERE a.branch_id=l.branch_id AND a.variant_id=l.variant_id
          AND a.alert_type=''LowVehicleStock'' AND a.acknowledged_at IS NULL
    );
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_SalesConsultant_StatusHistory ON dbo.SalesConsultant
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.employee_id=i.employee_id
        WHERE (d.employee_id IS NULL OR i.availability_status<>d.availability_status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''SalesConsultant'' AND t.from_status=COALESCE(d.availability_status,''(start)'')
                AND t.to_status=i.availability_status
          )
    )
        THROW 50026,''Invalid SalesConsultant status transition.'',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));
    INSERT dbo.ConsultantStatusHistory(consultant_id,from_status,to_status,changed_at,changed_by_user_id, reason)
    SELECT i.employee_id,d.availability_status,i.availability_status,i.status_changed_at,@actor, CASE WHEN i.availability_status=''Busy'' THEN
                CASE WHEN EXISTS (SELECT 1 FROM dbo.ConsultantAssignment a
                                  WHERE a.consultant_id=i.employee_id AND a.ended_at IS NULL
                                  GROUP BY a.consultant_id HAVING COUNT(*)>=i.max_open_leads)
                     THEN ''CapacityReached'' ELSE ''TestDriveStarted'' END
                WHEN i.availability_status=''Completed'' THEN ''LeadClosed''
                WHEN i.availability_status=''Assigned'' THEN
                     CASE WHEN d.availability_status=''Busy'' THEN ''LeadClosed'' ELSE ''LeadAssigned'' END
                ELSE ''ManualReset'' END
    FROM inserted i LEFT JOIN deleted d ON d.employee_id=i.employee_id
    WHERE d.employee_id IS NULL OR i.availability_status<>d.availability_status;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_ConsultantAssignment_ConsultantStatus ON dbo.ConsultantAssignment
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @affected TABLE(consultant_id int PRIMARY KEY);
    DECLARE @now datetime2(3)=SYSUTCDATETIME();

    INSERT @affected
    SELECT i.consultant_id FROM inserted i
    LEFT JOIN deleted d ON d.assignment_id=i.assignment_id AND d.consultant_id=i.consultant_id AND d.ended_at IS NULL
    WHERE i.ended_at IS NULL AND d.assignment_id IS NULL
    UNION
    SELECT d.consultant_id FROM deleted d
    LEFT JOIN inserted i ON i.assignment_id=d.assignment_id AND i.consultant_id=d.consultant_id AND i.ended_at IS NULL
    WHERE d.ended_at IS NULL AND i.assignment_id IS NULL;
    IF NOT EXISTS (SELECT 1 FROM @affected) RETURN;

    -- Record Assigned before Busy even when a consultant reaches capacity on the first lead.
    UPDATE s SET availability_status=''Assigned'',status_changed_at=@now
    FROM dbo.SalesConsultant s JOIN @affected x ON x.consultant_id=s.employee_id
    WHERE s.availability_status IN (''Available'',''Completed'')
      AND EXISTS (SELECT 1 FROM dbo.ConsultantAssignment a WHERE a.consultant_id=s.employee_id AND a.ended_at IS NULL);

    ;WITH Workload AS (
        SELECT x.consultant_id,COUNT(*) AS open_leads,MAX(a.assigned_at) AS latest,
               MAX(CASE WHEN q.status IN (''TestDrive'',''Negotiation'') THEN 1 ELSE 0 END) AS has_busy_lead
        FROM @affected x
        JOIN dbo.ConsultantAssignment a ON a.consultant_id=x.consultant_id AND a.ended_at IS NULL
        JOIN dbo.Inquiry q ON q.inquiry_id=a.inquiry_id
        GROUP BY x.consultant_id
    )
    UPDATE s SET availability_status=target.status,
                 status_changed_at=CASE WHEN s.availability_status<>target.status THEN @now ELSE s.status_changed_at END,
                 last_assigned_at=CASE WHEN s.last_assigned_at IS NULL OR w.latest>s.last_assigned_at
                                       THEN w.latest ELSE s.last_assigned_at END
    FROM dbo.SalesConsultant s JOIN @affected x ON x.consultant_id=s.employee_id
    LEFT JOIN Workload w ON w.consultant_id=s.employee_id
    CROSS APPLY (VALUES (CASE WHEN w.open_leads IS NULL THEN ''Completed''
                              WHEN w.open_leads>=s.max_open_leads OR w.has_busy_lead=1 THEN ''Busy''
                              ELSE ''Assigned'' END)) target(status)
    WHERE s.availability_status IN (''Assigned'',''Busy'');
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Booking_ReserveVehicle ON dbo.Booking
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.booking_id=i.booking_id
        WHERE (d.booking_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''Booking'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid Booking status transition.'',1;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.booking_id=i.booking_id
        WHERE i.vehicle_id<>d.vehicle_id OR i.inquiry_id<>d.inquiry_id
    )
        THROW 50026,''A booking cannot change its vehicle or inquiry.'',1;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN dbo.SalesConsultant s ON s.employee_id=i.consultant_id
        LEFT JOIN deleted d ON d.booking_id=i.booking_id
        WHERE i.status=''Confirmed'' AND i.discount_amount*100>i.agreed_price*s.discount_limit_pct
          AND (d.booking_id IS NULL OR d.status<>i.status OR d.discount_amount<>i.discount_amount
               OR d.agreed_price<>i.agreed_price OR d.consultant_id<>i.consultant_id)
          AND NOT EXISTS (SELECT 1 FROM dbo.ApprovalRequest a WHERE a.booking_id=i.booking_id
                          AND a.request_type=''Discount'' AND a.status=''Executed'' AND a.requested_amount=i.discount_amount)
    )
        THROW 50027,''Confirming this discount requires a matching executed approval.'',1;

    DECLARE @now datetime2(3)=SYSUTCDATETIME();
    -- The unique active-vehicle index handles two active bookings in the same statement.
    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.booking_id=i.booking_id
        JOIN dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) ON v.vehicle_id=i.vehicle_id
        WHERE d.booking_id IS NULL AND v.status<>''Available''
    )
        THROW 50010,''Vehicle is already booked or unavailable.'',1;

    UPDATE v SET status=''Reserved'',status_changed_at=@now
    FROM dbo.Vehicle v JOIN inserted i ON i.vehicle_id=v.vehicle_id
    LEFT JOIN deleted d ON d.booking_id=i.booking_id
    WHERE d.booking_id IS NULL;

    UPDATE q SET status=''Negotiation'',status_changed_at=@now
    FROM dbo.Inquiry q JOIN inserted i ON i.inquiry_id=q.inquiry_id
    JOIN deleted d ON d.booking_id=i.booking_id
    WHERE i.status=''Cancelled'' AND d.status<>''Cancelled'' AND q.status=''Booked'';

    UPDATE v SET status=''Available'',status_changed_at=@now
    FROM dbo.Vehicle v JOIN inserted i ON i.vehicle_id=v.vehicle_id
    JOIN deleted d ON d.booking_id=i.booking_id
    WHERE i.status=''Cancelled'' AND d.status<>''Cancelled'' AND v.status IN (''Reserved'',''Sold'')
      AND NOT EXISTS (SELECT 1 FROM dbo.Booking b WHERE b.vehicle_id=v.vehicle_id AND b.status IN (''Pending'',''Confirmed''))
      AND NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer t WHERE t.vehicle_id=v.vehicle_id
                      AND t.status IN (''Requested'',''Approved'',''Dispatched''));
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Delivery_Propagate ON dbo.Delivery
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN dbo.Booking b ON b.booking_id=i.booking_id
        JOIN dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) ON v.vehicle_id=b.vehicle_id
        JOIN dbo.Inquiry q ON q.inquiry_id=b.inquiry_id
        WHERE b.status<>''Confirmed'' OR b.fully_paid_at IS NULL OR v.status<>''Sold''
           OR v.current_branch_id<>b.branch_id OR q.status<>''Booked'' OR i.documents_handed<>1
           OR EXISTS (SELECT 1 FROM dbo.ApprovalRequest a WHERE a.booking_id=b.booking_id
                      AND a.request_type=''Refund'' AND a.status IN (''Pending'',''Approved''))
           OR NOT EXISTS (
               SELECT 1 FROM dbo.Invoice f JOIN dbo.Payment p ON p.invoice_id=f.invoice_id
               WHERE f.booking_id=b.booking_id AND f.status=''Paid''
               GROUP BY f.invoice_id
               HAVING SUM(CASE WHEN p.payment_type=''Refund'' THEN -p.amount ELSE p.amount END)
                      =b.agreed_price-b.discount_amount-b.trade_in_credit
           )
    )
        THROW 50028,''Delivery requires a booked inquiry and a settled booking at the selling branch.'',1;

    UPDATE b SET status=''Delivered''
    FROM dbo.Booking b JOIN inserted i ON i.booking_id=b.booking_id;

    UPDATE v SET status=''Delivered'',status_changed_at=i.delivered_at
    FROM dbo.Vehicle v JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id
    JOIN inserted i ON i.booking_id=b.booking_id;

    UPDATE q SET status=''Delivered'',status_changed_at=i.delivered_at,closed_at=i.delivered_at
    FROM dbo.Inquiry q JOIN dbo.Booking b ON b.inquiry_id=q.inquiry_id
    JOIN inserted i ON i.booking_id=b.booking_id;

    UPDATE a SET ended_at=i.delivered_at,outcome=''Delivered''
    FROM dbo.ConsultantAssignment a
    JOIN dbo.Booking b ON b.inquiry_id=a.inquiry_id AND b.consultant_id=a.consultant_id
    JOIN inserted i ON i.booking_id=b.booking_id
    WHERE a.ended_at IS NULL;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_VehicleTransfer_StatusGuard ON dbo.VehicleTransfer
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.transfer_id=i.transfer_id
        WHERE (d.transfer_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''VehicleTransfer'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid VehicleTransfer status transition.'',1;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_ProcurementOrder_StatusGuard ON dbo.ProcurementOrder
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.procurement_order_id=i.procurement_order_id
        WHERE (d.procurement_order_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''ProcurementOrder'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid ProcurementOrder status transition.'',1;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_TestDrive_StatusGuard ON dbo.TestDrive
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.test_drive_id=i.test_drive_id
        WHERE (d.test_drive_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''TestDrive'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid TestDrive status transition.'',1;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_ServiceJob_BayStatus ON dbo.ServiceJob
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.service_job_id=i.service_job_id
        WHERE (d.service_job_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''ServiceJob'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid ServiceJob status transition.'',1;

    DECLARE @entered TABLE(workshop_id int,bay_no tinyint,PRIMARY KEY(workshop_id,bay_no));
    INSERT @entered
    SELECT i.workshop_id,i.bay_no FROM inserted i
    WHERE i.status IN (''InProgress'',''WaitingParts'')
    EXCEPT
    SELECT d.workshop_id,d.bay_no FROM deleted d
    WHERE d.status IN (''InProgress'',''WaitingParts'');

    IF EXISTS (
        SELECT 1 FROM @entered e JOIN dbo.ServiceBay b WITH (UPDLOCK,HOLDLOCK)
          ON b.workshop_id=e.workshop_id AND b.bay_no=e.bay_no
        WHERE b.bay_status<>''Free''
    )
        THROW 50029,''The service bay is not free.'',1;

    UPDATE b SET bay_status=''Occupied''
    FROM dbo.ServiceBay b JOIN @entered e ON b.workshop_id=e.workshop_id AND b.bay_no=e.bay_no;

    UPDATE b SET bay_status=''Free''
    FROM dbo.ServiceBay b
    JOIN (SELECT DISTINCT workshop_id,bay_no FROM deleted WHERE status IN (''InProgress'',''WaitingParts'')) d
      ON b.workshop_id=d.workshop_id AND b.bay_no=d.bay_no
    WHERE b.bay_status=''Occupied''
      AND NOT EXISTS (SELECT 1 FROM dbo.ServiceJob j WHERE j.workshop_id=b.workshop_id AND j.bay_no=b.bay_no
                      AND j.status IN (''InProgress'',''WaitingParts''));
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_ServiceBay_Outbox ON dbo.ServiceBay
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT ''BayStatusChanged'',''ServiceBay'',CONVERT(bigint,w.workshop_id)*100+COALESCE(i.bay_no,d.bay_no),w.branch_id,
           (SELECT w.workshop_id,COALESCE(i.bay_no,d.bay_no) AS bay_no,i.bay_status,CASE WHEN i.bay_no IS NULL THEN ''DELETE'' ELSE ''UPSERT'' END AS operation FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i FULL JOIN deleted d ON d.workshop_id=i.workshop_id AND d.bay_no=i.bay_no
    JOIN dbo.Workshop w ON w.workshop_id=COALESCE(i.workshop_id,d.workshop_id)
    WHERE i.bay_no IS NULL OR d.bay_no IS NULL OR i.bay_status<>d.bay_status;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_ApprovalRequest_History ON dbo.ApprovalRequest
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.approval_request_id=i.approval_request_id
        WHERE (d.approval_request_id IS NULL OR i.status<>d.status)
          AND NOT EXISTS (
              SELECT 1 FROM dbo.StatusTransition t
              WHERE t.entity_name=''ApprovalRequest'' AND t.from_status=COALESCE(d.status,''(start)'')
                AND t.to_status=i.status
          )
    )
        THROW 50026,''Invalid ApprovalRequest status transition.'',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));
    DECLARE @comment nvarchar(500)=TRY_CONVERT(nvarchar(500),SESSION_CONTEXT(N''scms_approval_comment''));
    IF EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.approval_request_id=i.approval_request_id
        JOIN dbo.AppUser requester ON requester.app_user_id=i.requested_by_user_id
        LEFT JOIN dbo.AppUser decider ON decider.app_user_id=@actor AND decider.is_active=1
        WHERE i.status<>d.status AND i.status IN (''Approved'',''Rejected'')
          AND (decider.app_user_id IS NULL OR decider.employee_id=requester.employee_id OR @actor=i.requested_by_user_id)
    )
        THROW 50019,''The requester and decision maker must be different employees.'',1;

    IF NULLIF(TRIM(@comment),N'''') IS NULL AND EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.approval_request_id=i.approval_request_id
        WHERE i.status=''Rejected'' AND d.status<>i.status
    )
        THROW 50013,''A reason for rejection is required.'',1;

    INSERT dbo.ApprovalAction(approval_request_id,action,acted_by_user_id,acted_at,comment)
    SELECT i.approval_request_id,CASE WHEN d.approval_request_id IS NULL THEN ''Submitted'' ELSE i.status END,
           @actor,COALESCE(CASE i.status WHEN ''Pending'' THEN i.requested_at WHEN ''Executed'' THEN i.executed_at
                        WHEN ''Approved'' THEN i.decided_at WHEN ''Rejected'' THEN i.decided_at END,SYSUTCDATETIME()),
           CASE WHEN i.status IN (''Approved'',''Rejected'') THEN @comment END
    FROM inserted i LEFT JOIN deleted d ON d.approval_request_id=i.approval_request_id
    WHERE d.approval_request_id IS NULL OR i.status<>d.status;

    INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
    SELECT ''ApprovalRequest'',''DECISION'',CONVERT(varchar(100),i.approval_request_id),
           (SELECT d.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
           (SELECT i.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),@actor
    FROM inserted i JOIN deleted d ON d.approval_request_id=i.approval_request_id
    WHERE i.status<>d.status AND i.status IN (''Approved'',''Rejected'');

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT ''ApprovalChanged'',''ApprovalRequest'',i.approval_request_id,i.branch_id,
           (SELECT i.approval_request_id,i.request_type,i.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i LEFT JOIN deleted d ON d.approval_request_id=i.approval_request_id
    WHERE d.approval_request_id IS NULL OR i.status<>d.status;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_StockMovement_Apply ON dbo.StockMovement
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50035,''Stock movements are append only. Enter an adjustment.'',1;

    DECLARE @movement TABLE(branch_id int,item_id int,delta bigint,moved_at datetime2(3),
                            reserved_delta bigint,
                            PRIMARY KEY(branch_id,item_id));

    INSERT @movement
    SELECT branch_id,item_id,SUM(CASE WHEN movement_type IN (''Sale'',''Issue'',''TransferOut'')
                                      THEN -CONVERT(bigint,quantity)
                                      WHEN movement_type IN (''Reserve'',''Release'') THEN 0
                                      ELSE CONVERT(bigint,quantity) END),MAX(moved_at),
           SUM(CASE movement_type WHEN ''Reserve'' THEN CONVERT(bigint,quantity)
                                  WHEN ''Release'' THEN -CONVERT(bigint,quantity) ELSE 0 END)
    FROM inserted
    GROUP BY branch_id,item_id;

    -- Hold each balance through the check and write, including a missing balance for new receipts.
    IF EXISTS (
        SELECT 1 FROM @movement m LEFT JOIN dbo.BranchStock s WITH (UPDLOCK,HOLDLOCK)
          ON s.branch_id=m.branch_id AND s.item_id=m.item_id
        WHERE m.delta+COALESCE(s.qty_on_hand,0)<m.reserved_delta+COALESCE(s.qty_reserved,0)
           OR m.delta+COALESCE(s.qty_on_hand,0)>2147483647
           OR m.reserved_delta+COALESCE(s.qty_reserved,0)<0
    )
        THROW 50030,''Movement would make available stock negative or exceed the stock limit.'',1;

    UPDATE s SET qty_on_hand=s.qty_on_hand+m.delta,qty_reserved=s.qty_reserved+m.reserved_delta,
                 last_movement_at=GREATEST(s.last_movement_at,m.moved_at)
    FROM dbo.BranchStock s JOIN @movement m ON m.branch_id=s.branch_id AND m.item_id=s.item_id
    WHERE m.delta<>0 OR m.reserved_delta<>0 OR s.last_movement_at IS NULL OR m.moved_at>s.last_movement_at;

    INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,qty_reserved,reorder_level,last_movement_at)
    SELECT m.branch_id,m.item_id,m.delta,m.reserved_delta,i.default_reorder_level,m.moved_at
    FROM @movement m JOIN dbo.InventoryItem i ON i.item_id=m.item_id
    WHERE NOT EXISTS (SELECT 1 FROM dbo.BranchStock s WHERE s.branch_id=m.branch_id AND s.item_id=m.item_id);
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_BranchStock_AlertAndOutbox ON dbo.BranchStock
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));

    -- The balance CHECK constraints run before this AFTER trigger.
    UPDATE a SET acknowledged_at=SYSUTCDATETIME(),acknowledged_by_user_id=@actor
    FROM dbo.SystemAlert a
    LEFT JOIN inserted i ON i.branch_id=a.branch_id AND i.item_id=a.item_id
    JOIN deleted d ON d.branch_id=a.branch_id AND d.item_id=a.item_id
    WHERE a.alert_type=''LowStock'' AND a.acknowledged_at IS NULL
      AND (i.item_id IS NULL OR (
          i.qty_on_hand-i.qty_reserved>i.reorder_level
          AND (i.qty_on_hand<>d.qty_on_hand OR i.qty_reserved<>d.qty_reserved OR i.reorder_level<>d.reorder_level)
      ));

    UPDATE a SET severity=CASE WHEN i.qty_on_hand=i.qty_reserved OR p.is_popular=1 THEN ''Critical'' ELSE ''Warning'' END
    FROM dbo.SystemAlert a JOIN inserted i ON i.branch_id=a.branch_id AND i.item_id=a.item_id
    JOIN dbo.InventoryItem p ON p.item_id=i.item_id
    LEFT JOIN deleted d ON d.branch_id=i.branch_id AND d.item_id=i.item_id
    WHERE a.alert_type=''LowStock'' AND a.acknowledged_at IS NULL
      AND i.qty_on_hand-i.qty_reserved<=i.reorder_level
      AND (d.item_id IS NULL OR i.qty_on_hand<>d.qty_on_hand OR i.qty_reserved<>d.qty_reserved
           OR i.reorder_level<>d.reorder_level)
      AND a.severity<>CASE WHEN i.qty_on_hand=i.qty_reserved OR p.is_popular=1 THEN ''Critical'' ELSE ''Warning'' END;

    INSERT dbo.SystemAlert(alert_type,severity,branch_id,item_id,message)
    SELECT ''LowStock'',CASE WHEN i.qty_on_hand=i.qty_reserved OR p.is_popular=1 THEN ''Critical'' ELSE ''Warning'' END,
           i.branch_id,i.item_id,N''Available stock is at or below the reorder level.''
    FROM inserted i JOIN dbo.InventoryItem p ON p.item_id=i.item_id
    LEFT JOIN deleted d ON d.branch_id=i.branch_id AND d.item_id=i.item_id
    WHERE i.qty_on_hand-i.qty_reserved<=i.reorder_level
      AND (d.item_id IS NULL OR i.qty_on_hand<>d.qty_on_hand OR i.qty_reserved<>d.qty_reserved
           OR i.reorder_level<>d.reorder_level)
      AND NOT EXISTS (SELECT 1 FROM dbo.SystemAlert a WHERE a.branch_id=i.branch_id AND a.item_id=i.item_id
                      AND a.alert_type=''LowStock'' AND a.acknowledged_at IS NULL);

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT ''StockChanged'',''BranchStock'',COALESCE(i.item_id,d.item_id),COALESCE(i.branch_id,d.branch_id),
           (SELECT COALESCE(i.item_id,d.item_id) AS item_id,i.qty_on_hand,i.qty_reserved,i.reorder_level,
                   CASE WHEN i.item_id IS NULL THEN ''DELETE'' ELSE ''UPSERT'' END AS operation FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i FULL JOIN deleted d ON d.branch_id=i.branch_id AND d.item_id=i.item_id
    WHERE i.item_id IS NULL OR d.item_id IS NULL OR i.qty_on_hand<>d.qty_on_hand
       OR i.qty_reserved<>d.qty_reserved OR i.reorder_level<>d.reorder_level;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Payment_PostLedger ON dbo.Payment
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));

    -- A posted payment and its ledger amount must agree. Metadata edits remain auditable.
    IF EXISTS (
        SELECT 1 FROM deleted d JOIN dbo.FinancialTransaction f ON f.payment_id=d.payment_id
        LEFT JOIN inserted i ON i.payment_id=d.payment_id
        WHERE i.payment_id IS NULL OR i.amount<>d.amount OR i.invoice_id<>d.invoice_id
           OR i.payment_type<>d.payment_type OR i.paid_at<>d.paid_at
           OR ISNULL(i.approval_request_id,0)<>ISNULL(d.approval_request_id,0)
    )
        THROW 50031,''Posted payment values are fixed. Use a refund or a reversing entry.'',1;

    IF EXISTS (
        SELECT 1 FROM (SELECT invoice_id FROM inserted UNION SELECT invoice_id FROM deleted) touched
        JOIN dbo.Invoice f WITH (UPDLOCK,HOLDLOCK) ON f.invoice_id=touched.invoice_id
        JOIN dbo.Payment p ON p.invoice_id=f.invoice_id
        GROUP BY f.invoice_id
        HAVING SUM(CASE WHEN p.payment_type=''Refund'' THEN -p.amount ELSE p.amount END)<0
    )
        THROW 50032,''Refunds cannot exceed the amount paid on the invoice.'',1;

    INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,payment_id,
                                    service_job_id,description,posted_by_user_id,txn_at)
    SELECT f.branch_id,CASE WHEN i.payment_type=''Refund'' THEN ''Refund'' ELSE ''Sale'' END,
           CASE i.payment_type WHEN ''Refund'' THEN ''BookingRefund'' WHEN ''Advance'' THEN ''BookingAdvance''
                WHEN ''ServiceBill'' THEN ''ServiceBilling'' ELSE ''VehicleSale'' END,
           CASE WHEN i.payment_type=''Refund'' THEN ''Out'' ELSE ''In'' END,i.amount,i.payment_id,
           f.service_job_id,CASE WHEN i.payment_type=''Refund'' THEN N''Approved booking refund.'' ELSE N''Payment received.'' END,
           @actor,i.paid_at
    FROM inserted i JOIN dbo.Invoice f ON f.invoice_id=i.invoice_id
    LEFT JOIN deleted d ON d.payment_id=i.payment_id
    WHERE d.payment_id IS NULL;

    -- Lease ciphertext, hashes and instrument references are deliberately excluded.
    INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
    SELECT ''Payment'',CASE WHEN d.payment_id IS NULL THEN ''INSERT'' WHEN i.payment_id IS NULL THEN ''DELETE'' ELSE ''UPDATE'' END,
           CONVERT(varchar(100),COALESCE(i.payment_id,d.payment_id)),
           CASE WHEN d.payment_id IS NOT NULL THEN
                (SELECT d.receipt_no,d.invoice_id,d.payment_type,d.method,d.amount,d.paid_at,d.received_by_user_id,d.installment_no,d.lease_bank,d.approval_request_id FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER) END,
           CASE WHEN i.payment_id IS NOT NULL THEN
                (SELECT i.receipt_no,i.invoice_id,i.payment_type,i.method,i.amount,i.paid_at,i.received_by_user_id,i.installment_no,i.lease_bank,i.approval_request_id FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER) END,@actor
    FROM inserted i FULL JOIN deleted d ON d.payment_id=i.payment_id
    WHERE i.payment_id IS NULL OR d.payment_id IS NULL
       OR EXISTS (SELECT 1 FROM deleted old WHERE old.payment_id=i.payment_id
                     AND EXISTS (SELECT i.lease_reference_enc,i.lease_reference_hash,i.instrument_ref
                                 EXCEPT SELECT old.lease_reference_enc,old.lease_reference_hash,old.instrument_ref))
       OR EXISTS (SELECT i.receipt_no,i.invoice_id,i.payment_type,i.method,i.amount,i.paid_at,i.received_by_user_id,i.installment_no,i.lease_bank,i.approval_request_id
                  EXCEPT SELECT d.receipt_no,d.invoice_id,d.payment_type,d.method,d.amount,d.paid_at,d.received_by_user_id,d.installment_no,d.lease_bank,d.approval_request_id);
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_Invoice_Audit ON dbo.Invoice
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));
    INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
    SELECT ''Invoice'',CASE WHEN d.invoice_id IS NULL THEN ''INSERT'' WHEN i.invoice_id IS NULL THEN ''DELETE'' ELSE ''UPDATE'' END,
           CONVERT(varchar(100),COALESCE(i.invoice_id,d.invoice_id)),
           CASE WHEN d.invoice_id IS NOT NULL THEN
                (SELECT d.invoice_no,d.booking_id,d.service_job_id,d.branch_id,d.issued_by_user_id,d.issued_at,d.tax_amount,d.total_amount,d.status FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER) END,
           CASE WHEN i.invoice_id IS NOT NULL THEN
                (SELECT i.invoice_no,i.booking_id,i.service_job_id,i.branch_id,i.issued_by_user_id,i.issued_at,i.tax_amount,i.total_amount,i.status FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER) END,@actor
    FROM inserted i FULL JOIN deleted d ON d.invoice_id=i.invoice_id
    WHERE i.invoice_id IS NULL OR d.invoice_id IS NULL
       OR EXISTS (SELECT i.invoice_no,i.booking_id,i.service_job_id,i.branch_id,i.issued_by_user_id,i.issued_at,i.tax_amount,i.total_amount,i.status
                  EXCEPT SELECT d.invoice_no,d.booking_id,d.service_job_id,d.branch_id,d.issued_by_user_id,d.issued_at,d.tax_amount,d.total_amount,d.status);
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_FinancialTransaction_Audit ON dbo.FinancialTransaction
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50033,''The financial ledger is append only.'',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''));
    INSERT dbo.AuditLog(table_name,operation,key_value,new_values,app_user_id)
    SELECT ''FinancialTransaction'',''INSERT'',CONVERT(varchar(100),i.txn_id),
           (SELECT i.branch_id,i.txn_at,i.category,i.sub_category,i.direction,i.amount,i.payment_id,
                   i.procurement_order_id,i.service_job_id,i.transfer_id,i.employee_id,i.reverses_txn_id,
                   i.posted_by_user_id FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER),@actor
    FROM inserted i;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER TRIGGER dbo.trg_FinancialTransaction_BudgetGuard ON dbo.FinancialTransaction
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    DECLARE @affected TABLE(branch_id int,budget_month date,budget_category varchar(15),
                            PRIMARY KEY(branch_id,budget_month,budget_category));
    DECLARE @totals TABLE(branch_id int,budget_month date,budget_category varchar(15),
                          budget decimal(14,2),spent decimal(38,2),unapproved_spend decimal(38,2),
                          approved_spend decimal(38,2),
                          PRIMARY KEY(branch_id,budget_month,budget_category));

    INSERT @affected
    SELECT DISTINCT i.branch_id,CONVERT(date,DATETRUNC(month,DATEADD(hour,5,i.txn_at))),
           CASE WHEN i.category=''Procurement'' THEN ''Procurement'' ELSE i.sub_category END
    FROM inserted i WHERE i.category IN (''Expense'',''Procurement'');
    IF NOT EXISTS (SELECT 1 FROM @affected) RETURN;

    -- Serialize on the same monthly budget rows used by the expense procedures.
    IF EXISTS (
        SELECT 1 FROM @affected x LEFT JOIN dbo.BranchBudget b WITH (UPDLOCK,HOLDLOCK)
          ON b.branch_id=x.branch_id AND b.budget_month=x.budget_month AND b.budget_category=x.budget_category
        WHERE b.budget_id IS NULL
    )
        THROW 50021,''The monthly budget is missing or insufficient.'',1;

    INSERT @totals
    SELECT x.branch_id,x.budget_month,x.budget_category,b.amount,
           SUM(CASE f.direction WHEN ''Out'' THEN f.amount ELSE -f.amount END),
           SUM(CASE WHEN i.txn_id IS NOT NULL AND f.direction=''Out'' AND a.approval_request_id IS NULL
                    THEN f.amount ELSE 0 END),
           SUM(CASE WHEN i.txn_id IS NOT NULL AND f.direction=''Out'' AND a.approval_request_id IS NOT NULL
                    THEN f.amount ELSE 0 END)
    FROM @affected x
    JOIN dbo.BranchBudget b ON b.branch_id=x.branch_id AND b.budget_month=x.budget_month AND b.budget_category=x.budget_category
    JOIN dbo.FinancialTransaction f ON f.branch_id=x.branch_id
         AND ((x.budget_category=''Procurement'' AND f.category=''Procurement'')
              OR (f.category=''Expense'' AND f.sub_category=x.budget_category))
         AND f.txn_at>=DATEADD(hour,-5,CONVERT(datetime2(3),x.budget_month))
         AND f.txn_at<DATEADD(hour,-5,CONVERT(datetime2(3),DATEADD(month,1,x.budget_month)))
    LEFT JOIN inserted i ON i.txn_id=f.txn_id
    LEFT JOIN dbo.ApprovalRequest a ON a.procurement_order_id=f.procurement_order_id
         AND a.branch_id=f.branch_id AND f.category=''Procurement''
         AND a.request_type=''Procurement'' AND a.status=''Executed''
    GROUP BY x.branch_id,x.budget_month,x.budget_category,b.amount;

    IF EXISTS (
        SELECT 1 FROM @totals t
        WHERE t.unapproved_spend>0 AND t.spent-t.approved_spend>t.budget
    )
        THROW 50021,''The monthly budget is missing or insufficient.'',1;

    INSERT dbo.SystemAlert(alert_type,severity,branch_id,message)
    SELECT CASE WHEN t.spent>t.budget THEN ''BudgetExceeded'' ELSE ''BudgetWarning'' END,
           CASE WHEN t.spent>t.budget THEN ''Critical'' ELSE ''Warning'' END,t.branch_id,
           CONCAT(N''Monthly budget '',t.budget_category,N'' '',CONVERT(char(7),t.budget_month,120))
    FROM @totals t
    WHERE t.spent>=t.budget*0.9
      AND NOT EXISTS (
          SELECT 1 FROM dbo.SystemAlert a
          WHERE a.branch_id=t.branch_id AND a.acknowledged_at IS NULL
            AND a.alert_type=CASE WHEN t.spent>t.budget THEN ''BudgetExceeded'' ELSE ''BudgetWarning'' END
            AND a.message=CONCAT(N''Monthly budget '',t.budget_category,N'' '',CONVERT(char(7),t.budget_month,120))
      );
END;';
    EXEC sys.sp_executesql N'SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;';
    EXEC sys.sp_executesql N'IF OBJECT_ID(N''dbo.Seq_Phase6Invoice'',N''SO'') IS NULL
    CREATE SEQUENCE dbo.Seq_Phase6Invoice AS bigint START WITH 1 INCREMENT BY 1 NO CYCLE;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_AuthorizeOrThrow
    @permission_code varchar(100), @actor int = NULL OUTPUT, @employee int = NULL OUTPUT,
    @actor_branch int = NULL OUTPUT, @role varchar(30) = NULL OUTPUT,
    @branch_id int = NULL, @owner_employee_id int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @context_user int=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id'')),
            @claimed_actor int=@actor, @role_id int, @db_role varchar(40);
    SELECT @actor=NULL,@employee=NULL,@actor_branch=NULL,@role=NULL;
    SELECT @actor=u.app_user_id,@employee=e.employee_id,@actor_branch=e.branch_id,
           @role=r.role_name,@role_id=r.role_id,@db_role=r.db_role_name
    FROM dbo.AppUser u
    JOIN dbo.Employee e ON e.employee_id=u.employee_id
    JOIN dbo.Role r ON r.role_id=u.role_id
    WHERE u.app_user_id=@context_user AND u.is_active=1 AND e.is_active=1
      AND (u.locked_until IS NULL OR u.locked_until<=SYSUTCDATETIME());
    IF @actor IS NULL OR (@claimed_actor IS NOT NULL AND @claimed_actor<>@actor)
        THROW 50011,''An active authenticated application user is required.'',1;
    IF (USER_NAME()<>N''dbo'' AND ISNULL(IS_ROLEMEMBER(@db_role),0)<>1)
       OR NOT EXISTS (SELECT 1 FROM dbo.RolePermission rp JOIN dbo.Permission p ON p.permission_id=rp.permission_id
                      WHERE rp.role_id=@role_id AND p.code=@permission_code)
       OR (@branch_id IS NOT NULL AND @branch_id<>@actor_branch AND @role<>''Administrator'')
       OR (@owner_employee_id IS NOT NULL AND @owner_employee_id<>@employee AND @role=''SalesConsultant'')
        THROW 50012,''Action is outside the granted permission or resource scope.'',1;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_WriteTransactionOutcome
    @procedure_id int, @started datetime2(3), @actor int, @details nvarchar(1000), @error int
AS
BEGIN
    SET NOCOUNT ON;
    IF @error IS NULL
        INSERT dbo.TransactionLog(procedure_name,outcome,app_user_id,parameters,started_at)
        VALUES (OBJECT_NAME(@procedure_id),''Committed'',@actor,@details,@started);
    ELSE
    BEGIN TRY
        IF @actor IS NULL
            SELECT @actor=u.app_user_id
            FROM dbo.AppUser u JOIN dbo.Employee e ON e.employee_id=u.employee_id
            JOIN dbo.Role r ON r.role_id=u.role_id
            WHERE u.app_user_id=TRY_CONVERT(int,SESSION_CONTEXT(N''app_user_id''))
              AND u.is_active=1 AND e.is_active=1 AND (u.locked_until IS NULL OR u.locked_until<=SYSUTCDATETIME())
              AND (USER_NAME()=N''dbo'' OR IS_ROLEMEMBER(r.db_role_name)=1);
        INSERT dbo.TransactionLog(procedure_name,outcome,error_number,error_message,parameters,app_user_id,started_at)
        SELECT OBJECT_NAME(@procedure_id),''RolledBack'',@error,N''The operation was rolled back.'',@details,
            (SELECT app_user_id FROM dbo.AppUser WHERE app_user_id=@actor),@started;
    END TRY
    BEGIN CATCH
        RETURN;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_CheckExpenseBudget
    @branch int, @category varchar(15), @amount decimal(14,2), @now datetime2(3)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @local datetime2(3)=DATEADD(hour,5,@now), @month date, @start datetime2(3),
            @finish datetime2(3), @budget decimal(14,2), @spent decimal(38,2);
    SET @month=DATEFROMPARTS(YEAR(@local),MONTH(@local),1);
    SET @start=DATEADD(hour,-5,CONVERT(datetime2(3),@month));
    SET @finish=DATEADD(hour,-5,CONVERT(datetime2(3),DATEADD(month,1,@month)));
    SELECT @budget=amount FROM dbo.BranchBudget WITH (UPDLOCK,HOLDLOCK)
    WHERE branch_id=@branch AND budget_month=@month AND budget_category=@category;
    SELECT @spent=COALESCE(SUM(CASE direction WHEN ''Out'' THEN amount ELSE -amount END),0)
    FROM dbo.FinancialTransaction
    WHERE branch_id=@branch AND category IN (''Expense'',''Procurement'')
      AND (@category=''Procurement'' AND category=''Procurement'' OR sub_category=@category)
      AND txn_at>=@start AND txn_at<@finish;
    IF @budget IS NULL OR @spent+@amount>@budget
        THROW 50021,''The monthly budget is missing or insufficient.'',1;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_CreateApprovalRequest
    @type varchar(11), @actor int, @branch int, @booking int, @transfer int,
    @amount decimal(14,2), @pct decimal(5,2), @reason nvarchar(500), @request int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @policy int=(SELECT policy_id FROM dbo.ApprovalPolicy WHERE request_type=@type AND is_active=1);
    IF @policy IS NULL THROW 50018,''An active approval policy is required.'',1;
    INSERT dbo.ApprovalRequest(request_type,policy_id,requested_by_user_id,branch_id,booking_id,transfer_id,
                               requested_amount,requested_discount_pct,reason)
    VALUES (@type,@policy,@actor,@branch,@booking,@transfer,@amount,@pct,@reason);
    SET @request=SCOPE_IDENTITY();
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_CreateInquiry
    @customer_id int, @branch_id int, @variant_id int, @inquiry_type varchar(10),
    @channel varchar(10), @payment_preference varchar(11)=''Undecided'',
    @lease_preapproved bit=0, @budget_pkr decimal(14,2)=NULL,
    @inquiry_id bigint=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''inquiry.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF @role=''WorkshopManager'' AND (@inquiry_type<>''Service'' OR @branch_id<>@actor_branch)
            THROW 50012,''Action is outside the granted permission or resource scope.'',1;
        DECLARE @price decimal(14,2), @score tinyint;
        IF NOT EXISTS (SELECT 1 FROM dbo.Customer WHERE customer_id=@customer_id)
           OR NOT EXISTS (SELECT 1 FROM dbo.Branch WHERE branch_id=@branch_id AND is_active=1)
            THROW 50014,''Customer or branch is unavailable.'',1;
        SELECT @price=list_price FROM dbo.Variant WHERE variant_id=@variant_id;
        SET @score=dbo.fn_LeadScore(@inquiry_type,@channel,@payment_preference,
                        @lease_preapproved,@budget_pkr,@price,@started,@started);
        IF @score IS NULL OR (@price IS NULL AND (@variant_id IS NOT NULL OR @inquiry_type<>''Service''))
           OR @budget_pkr=0
            THROW 50013,''The supplied inquiry values are invalid.'',1;
        INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel,payment_preference,
                           lease_preapproved,budget_pkr,inquiry_at,status_changed_at,lead_score,priority,score_updated_at)
        VALUES (@customer_id,@branch_id,@variant_id,@inquiry_type,@channel,@payment_preference,
                @lease_preapproved,@budget_pkr,@started,@started,@score,
                CASE WHEN @score>=70 THEN ''Hot'' WHEN @score>=40 THEN ''Warm'' ELSE ''Cold'' END,@started);
        SET @inquiry_id=SCOPE_IDENTITY();
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_AssignConsultant
    @branch_id int, @inquiry_id bigint=NULL, @assignment_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''inquiry.assign'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @selected bigint, @specialization varchar(12), @consultant int;
        SET @assignment_id=NULL;
        SELECT TOP(1) @selected=i.inquiry_id,
               @specialization=CASE WHEN i.payment_preference IN (''BankLease'',''Installment'') THEN ''Financing''
                                    WHEN m.segment=''Commercial'' THEN ''Commercial''
                                    WHEN i.inquiry_type=''TradeIn'' THEN ''UsedCars'' ELSE ''NewCars'' END
        FROM dbo.Inquiry i WITH (UPDLOCK,READPAST,ROWLOCK)
        JOIN dbo.Variant v ON v.variant_id=i.variant_id
        JOIN dbo.VehicleModel m ON m.model_id=v.model_id
        WHERE i.preferred_branch_id=@branch_id AND (@inquiry_id IS NULL OR i.inquiry_id=@inquiry_id)
          AND i.inquiry_type<>''Service'' AND i.status IN (''New'',''Contacted'',''TestDrive'',''Negotiation'')
          AND NOT EXISTS(SELECT 1 FROM dbo.ConsultantAssignment ca WHERE ca.inquiry_id=i.inquiry_id AND ca.ended_at IS NULL)
        ORDER BY CASE i.priority WHEN ''Hot'' THEN 1 WHEN ''Warm'' THEN 2 ELSE 3 END,i.inquiry_at,i.inquiry_id;
        IF @selected IS NULL THROW 50015,''No eligible unassigned sales inquiry was found.'',1;
        SELECT TOP(1) @consultant=s.employee_id
        FROM dbo.SalesConsultant s WITH (UPDLOCK,READPAST,ROWLOCK)
        JOIN dbo.Employee e ON e.employee_id=s.employee_id
        CROSS APPLY (SELECT COUNT(*) open_leads FROM dbo.ConsultantAssignment a
                     WHERE a.consultant_id=s.employee_id AND a.ended_at IS NULL) workload
        WHERE e.branch_id=@branch_id AND e.is_active=1 AND workload.open_leads<s.max_open_leads
          AND s.availability_status IN (''Available'',''Completed'',''Assigned'')
        ORDER BY CASE WHEN s.specialization=@specialization THEN 0 ELSE 1 END,
                 workload.open_leads,s.last_assigned_at,s.employee_id;
        IF @consultant IS NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.SystemAlert
                           WHERE inquiry_id=@selected AND alert_type=''LeadUnassigned'' AND acknowledged_at IS NULL)
                INSERT dbo.SystemAlert(alert_type,branch_id,inquiry_id,message)
                VALUES (''LeadUnassigned'',@branch_id,@selected,N''No eligible consultant is available.'');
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
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_BookVehicle
    @inquiry_id bigint, @vehicle_id int, @branch_id int, @booking_no varchar(20),
    @agreed_price decimal(14,2), @discount_amount decimal(14,2)=0,
    @payment_mode varchar(11)=''Cash'', @lease_bank varchar(12)=NULL,
    @booking_id int=NULL OUTPUT, @trade_in_valuation_id int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=''{"vehicle_id":''+COALESCE(CONVERT(varchar(12),@vehicle_id),''null'')+''}'';
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''booking.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle_status varchar(9), @variant int, @requested_variant int,
                @list decimal(14,2), @inquiry_status varchar(11), @consultant int,
                @limit decimal(5,2), @pct decimal(5,2), @approval int, @credit decimal(14,2)=0;
        SELECT @vehicle_status=v.status,@variant=v.variant_id,
               @list=COALESCE(v.asking_price,m.list_price)
        FROM dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) JOIN dbo.Variant m ON m.variant_id=v.variant_id
        WHERE v.vehicle_id=@vehicle_id;
        IF @vehicle_status IS NULL THROW 50014,''Vehicle is unavailable or does not exist.'',1;
        SELECT @inquiry_status=i.status,@requested_variant=i.variant_id,@consultant=a.consultant_id,
               @limit=s.discount_limit_pct
        FROM dbo.Inquiry i WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.Customer c ON c.customer_id=i.customer_id AND c.cnic_hash IS NOT NULL
        JOIN dbo.ConsultantAssignment a ON a.inquiry_id=i.inquiry_id AND a.ended_at IS NULL
        JOIN dbo.SalesConsultant s ON s.employee_id=a.consultant_id
        JOIN dbo.Employee e ON e.employee_id=s.employee_id AND e.is_active=1 AND e.branch_id=i.preferred_branch_id
        WHERE i.inquiry_id=@inquiry_id AND i.preferred_branch_id=@branch_id AND i.inquiry_type<>''Service'';
        IF @inquiry_status IS NULL THROW 50014,''An assigned sales inquiry and identified customer are required.'',1;
        IF @vehicle_status<>''Available''
           OR EXISTS (SELECT 1 FROM dbo.Booking WHERE vehicle_id=@vehicle_id AND status IN (''Pending'',''Confirmed''))
            THROW 50010,''Vehicle is already booked or unavailable.'',1;
        IF @inquiry_status NOT IN (''Contacted'',''Negotiation'',''TestDrive'')
           OR @requested_variant<>@variant
           OR NOT EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_id=@branch_id AND is_active=1 AND branch_type=''Showroom'')
           OR EXISTS(SELECT 1 FROM dbo.VehicleTransfer WHERE vehicle_id=@vehicle_id AND status IN (''Requested'',''Approved'',''Dispatched''))
            THROW 50015,''Current state does not allow vehicle booking.'',1;
        IF @booking_no IS NULL OR @booking_no NOT LIKE ''BK-[0-9][0-9][0-9][0-9]-_%''
           OR @agreed_price IS NULL OR @agreed_price<=0 OR @agreed_price<>@list
           OR @discount_amount IS NULL OR @discount_amount<0 OR @discount_amount>=@agreed_price
           OR @payment_mode IS NULL OR @payment_mode NOT IN (''Cash'',''BankLease'',''Installment'')
           OR (@payment_mode=''BankLease'' AND (@lease_bank IS NULL OR @lease_bank NOT IN (''Meezan'',''HBL'',''MCB'',''BankAlfalah'',''UBL'')))
           OR (@payment_mode<>''BankLease'' AND @lease_bank IS NOT NULL)
            THROW 50013,''The supplied booking values are invalid.'',1;
        IF @trade_in_valuation_id IS NOT NULL
        BEGIN
            SET @credit=NULL;
            SELECT @credit=offered_price FROM dbo.TradeInValuation WITH (UPDLOCK,HOLDLOCK)
            WHERE valuation_id=@trade_in_valuation_id AND inquiry_id=@inquiry_id AND status=''Accepted'';
            IF @credit IS NULL OR @credit+@discount_amount>=@agreed_price
                THROW 50013,''An eligible trade in valuation is required.'',1;
        END;
        IF EXISTS(SELECT 1 FROM dbo.Booking WHERE booking_no=@booking_no)
            THROW 50022,''The booking number has already been used.'',1;
        INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,
                           agreed_price,discount_amount,payment_mode,lease_bank,trade_in_valuation_id,trade_in_credit)
        VALUES (@booking_no,@inquiry_id,@vehicle_id,@consultant,@branch_id,@list,
                @agreed_price,@discount_amount,@payment_mode,@lease_bank,@trade_in_valuation_id,@credit);
        SET @booking_id=SCOPE_IDENTITY();
        UPDATE dbo.Inquiry SET status=''Booked'',status_changed_at=@started WHERE inquiry_id=@inquiry_id;
        IF @discount_amount*100>@agreed_price*@limit
        BEGIN
            EXEC dbo.usp_AuthorizeOrThrow ''approval.request.discount'',@actor OUTPUT,@employee OUTPUT,
                 @actor_branch OUTPUT,@role OUTPUT,@branch_id,@consultant;
            SET @pct=100*@discount_amount/@agreed_price;
            EXEC dbo.usp_CreateApprovalRequest ''Discount'',@actor,@branch_id,@booking_id,NULL,
                 @discount_amount,@pct,N''Booking discount exceeds consultant authority.'',@approval OUTPUT;
        END;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF @error IN (2601,2627) AND ERROR_MESSAGE() LIKE ''%UX_Booking_ActiveVehicle%''
            SET @error=50010;
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        IF @error=50010 THROW 50010,''Vehicle is already booked or unavailable.'',1;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_EncryptLeaseReference
    @reference nvarchar(100), @cipher varbinary(256) OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @was_open bit=CASE WHEN EXISTS(SELECT 1 FROM sys.openkeys WHERE key_name=''SymKeyScms'') THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @was_open=0 OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
        SET @cipher=dbo.fn_EncryptText(@reference);
        IF @was_open=0 CLOSE SYMMETRIC KEY SymKeyScms;
    END TRY
    BEGIN CATCH
        IF @was_open=0 AND EXISTS(SELECT 1 FROM sys.openkeys WHERE key_name=''SymKeyScms'')
            CLOSE SYMMETRIC KEY SymKeyScms;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_SettleBooking
    @booking int, @paid decimal(19,2), @now datetime2(3)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @vehicle int,@vehicle_status varchar(9),@booking_status varchar(10),
            @agreed decimal(14,2),@discount decimal(14,2),@net decimal(14,2),@limit decimal(5,2);
    SELECT @vehicle=b.vehicle_id,@vehicle_status=v.status,
           @booking_status=b.status,@agreed=b.agreed_price,@discount=b.discount_amount,
           @net=b.agreed_price-b.discount_amount-b.trade_in_credit,@limit=s.discount_limit_pct
    FROM dbo.Booking b JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id
    JOIN dbo.SalesConsultant s ON s.employee_id=b.consultant_id WHERE b.booking_id=@booking;
    IF @discount*100>@agreed*@limit AND NOT EXISTS
       (SELECT 1 FROM dbo.ApprovalRequest WHERE booking_id=@booking AND request_type=''Discount''
        AND status=''Executed'' AND requested_amount=@discount)
        RETURN;
    IF @paid=@net
    BEGIN
        IF @vehicle_status<>''Reserved'' THROW 50015,''Vehicle must be reserved before full settlement.'',1;
        UPDATE dbo.Booking SET status=''Confirmed'',confirmed_at=COALESCE(confirmed_at,@now),fully_paid_at=@now
        WHERE booking_id=@booking;
        UPDATE dbo.Vehicle SET status=''Sold'',status_changed_at=@now WHERE vehicle_id=@vehicle;
    END
    ELSE IF @booking_status=''Pending'' AND @paid>=100000 AND @paid>=@net*0.05
        UPDATE dbo.Booking SET status=''Confirmed'',confirmed_at=@now WHERE booking_id=@booking;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_RecordPayment
    @receipt_no varchar(25), @payment_type varchar(17), @method varchar(12), @amount decimal(14,2),
    @booking_id int=NULL, @service_job_id int=NULL, @instrument_ref varchar(30)=NULL,
    @installment_no tinyint=NULL, @lease_reference nvarchar(100)=NULL, @payment_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=''{"booking_id":''+COALESCE(CONVERT(varchar(12),@booking_id),''null'')+''}'';
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''payment.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF (@booking_id IS NULL AND @service_job_id IS NULL) OR (@booking_id IS NOT NULL AND @service_job_id IS NOT NULL)
           OR @receipt_no IS NULL OR @receipt_no NOT LIKE ''RCP-_%'' OR @amount IS NULL OR @amount<=0
           OR @payment_type IS NULL OR @payment_type NOT IN (''Advance'',''Full'',''Installment'',''LeaseDisbursement'',''ServiceBill'')
           OR @method IS NULL OR @method NOT IN (''Cash'',''BankTransfer'',''Card'',''Cheque'',''PayOrder'',''BankLease'')
           OR (@method=''BankLease'' AND @payment_type<>''LeaseDisbursement'')
           OR (@payment_type=''LeaseDisbursement'' AND (@method<>''BankLease'' OR NULLIF(TRIM(@lease_reference),N'''') IS NULL))
           OR (@payment_type<>''LeaseDisbursement'' AND @lease_reference IS NOT NULL)
           OR (@payment_type=''Installment'' AND ISNULL(@installment_no,0)=0)
           OR (@payment_type<>''Installment'' AND @installment_no IS NOT NULL)
            THROW 50013,''The supplied payment values are invalid.'',1;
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
            IF @payment_type=''ServiceBill'' OR (@payment_type=''LeaseDisbursement'' AND @mode<>''BankLease'')
               OR (@payment_type=''Installment'' AND @mode<>''Installment'')
                THROW 50013,''Payment type does not match the booking.'',1;
        END
        ELSE
        BEGIN
            SELECT @branch=w.branch_id,@status=j.status,@inquiry=j.inquiry_id
            FROM dbo.ServiceJob j WITH (UPDLOCK,HOLDLOCK) JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
            WHERE j.service_job_id=@service_job_id;
            SELECT @invoice=invoice_id,@net=total_amount,@invoice_status=status
            FROM dbo.Invoice WITH (UPDLOCK,HOLDLOCK) WHERE service_job_id=@service_job_id;
            IF @payment_type<>''ServiceBill'' OR @invoice IS NULL
                THROW 50015,''A completed service job requires an existing service invoice.'',1;
        END;
        IF @branch IS NULL THROW 50014,''Payment target is unavailable.'',1;
        SELECT @payment_id=payment_id FROM dbo.Payment WITH (UPDLOCK,HOLDLOCK) WHERE receipt_no=@receipt_no;
        IF @payment_id IS NOT NULL AND NOT EXISTS
        (
            SELECT 1 FROM dbo.Payment WHERE payment_id=@payment_id AND invoice_id=@invoice AND amount=@amount
              AND payment_type=@payment_type AND method=@method
              AND ISNULL(installment_no,0)=ISNULL(@installment_no,0)
              AND ISNULL(instrument_ref,'''')=ISNULL(@instrument_ref,'''')
              AND ISNULL(lease_reference_hash,'''')=ISNULL(@lease_hash,'''')
        )
            THROW 50022,''The receipt number has already been used for a different payment.'',1;
        IF @payment_id IS NULL
        BEGIN
            IF (@booking_id IS NOT NULL AND @status NOT IN (''Pending'',''Confirmed''))
               OR (@service_job_id IS NOT NULL AND @status<>''Completed'') OR @invoice_status=''Void''
                THROW 50015,''Current state does not allow payment.'',1;
            IF EXISTS(SELECT 1 FROM dbo.ApprovalRequest WHERE booking_id=@booking_id AND request_type=''Refund''
                      AND status IN (''Pending'',''Approved''))
                THROW 50018,''Resolve the pending refund before recording another payment.'',1;
            SELECT @paid=COALESCE(SUM(CASE WHEN payment_type=''Refund'' THEN -amount ELSE amount END),0)
            FROM dbo.Payment WHERE invoice_id=@invoice;
            IF @paid+@amount>@net OR (@payment_type IN (''Full'',''LeaseDisbursement'') AND @paid+@amount<>@net)
               OR (@payment_type=''LeaseDisbursement'' AND (@paid<100000 OR @paid<@net*0.05))
                THROW 50017,''Amount is inconsistent with the outstanding balance.'',1;
            IF @installment_no IS NOT NULL AND EXISTS(SELECT 1 FROM dbo.Payment
                         WHERE invoice_id=@invoice AND installment_no=@installment_no)
                THROW 50022,''This installment has already been recorded.'',1;
            IF @payment_type=''LeaseDisbursement''
            BEGIN
                SET @key_resource=CONCAT(N''SCMS.Lease.'',@lease_hash);
                EXEC @key_lock=sys.sp_getapplock @Resource=@key_resource,@LockMode=''Exclusive'',@LockOwner=''Transaction'',@LockTimeout=10000;
                IF @key_lock<0 THROW 50023,''Could not obtain the lease reference lock.'',1;
                IF EXISTS(SELECT 1 FROM dbo.Payment WHERE lease_reference_hash=@lease_hash)
                    THROW 50022,''The lease reference has already been used.'',1;
                EXEC dbo.usp_EncryptLeaseReference @lease_reference,@cipher OUTPUT;
            END;
            IF @invoice IS NULL
            BEGIN
                SET @sequence=NEXT VALUE FOR dbo.Seq_Phase6Invoice;
                SELECT @invoice_no=CONCAT(''INV-'',branch_code,''-'',YEAR(DATEADD(hour,5,@started)),''-'',
                    CASE WHEN @sequence<100000 THEN RIGHT(CONCAT(''00000'',@sequence),6)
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
                    CASE WHEN @payment_type=''LeaseDisbursement'' THEN @lease_bank END,@cipher,@lease_hash,@instrument_ref);
            SET @payment_id=SCOPE_IDENTITY();
            IF @new=1
            BEGIN
                INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,vehicle_id,unit_price)
                VALUES (@invoice,1,''Vehicle'',N''Vehicle'',@vehicle,@agreed);
                IF @discount>0 INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
                               VALUES (@invoice,2,''Discount'',N''Booking discount'',-@discount);
                IF @credit>0 INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
                             VALUES (@invoice,3,''TradeInCredit'',N''Trade in credit'',-@credit);
            END;
            SET @paid+=@amount;
            UPDATE dbo.Invoice SET status=CASE WHEN @paid=@net THEN ''Paid'' ELSE ''PartPaid'' END,total_amount=@net
            WHERE invoice_id=@invoice;
            IF @booking_id IS NOT NULL EXEC dbo.usp_SettleBooking @booking_id,@paid,@started;
            IF @service_job_id IS NOT NULL AND @paid=@net
            BEGIN
                UPDATE dbo.ServiceJob SET status=''Closed'',closed_at=@started WHERE service_job_id=@service_job_id;
                UPDATE dbo.Inquiry SET status=''Delivered'',status_changed_at=@started,closed_at=@started
                WHERE inquiry_id=@inquiry AND status=''Booked'';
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
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_DeliverVehicle
    @booking_id int, @documents_handed bit, @odometer_km int=0, @registration_no varchar(15)=NULL,
    @delivery_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''delivery.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle int,@vehicle_status varchar(9),@stock_branch int,@branch int,@consultant int,
                @status varchar(10),@fully_paid datetime2(3),@net decimal(14,2);
        SELECT @vehicle=vehicle_id FROM dbo.Booking WHERE booking_id=@booking_id;
        SELECT @vehicle_status=status,@stock_branch=current_branch_id FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
        SELECT @branch=branch_id,@consultant=consultant_id,@status=status,@fully_paid=fully_paid_at,
               @net=agreed_price-discount_amount-trade_in_credit
        FROM dbo.Booking WITH (UPDLOCK,HOLDLOCK) WHERE booking_id=@booking_id;
        IF @branch IS NULL THROW 50014,''Booking is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''delivery.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT,
             NULL,@consultant;
        IF ISNULL(@documents_handed,0)<>1 OR @odometer_km IS NULL OR @odometer_km<0
            THROW 50013,''Handover documents and valid mileage are required.'',1;
        IF @status<>''Confirmed'' OR @fully_paid IS NULL OR @vehicle_status<>''Sold'' OR @stock_branch<>@branch
           OR NOT EXISTS(SELECT 1 FROM dbo.Invoice i JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
                         WHERE i.booking_id=@booking_id AND i.status=''Paid''
                         GROUP BY i.invoice_id HAVING SUM(CASE WHEN p.payment_type=''Refund'' THEN -p.amount ELSE p.amount END)=@net)
           OR EXISTS(SELECT 1 FROM dbo.ApprovalRequest WHERE booking_id=@booking_id AND request_type=''Refund''
                     AND status IN (''Pending'',''Approved''))
           OR EXISTS(SELECT 1 FROM dbo.Delivery WHERE booking_id=@booking_id)
            THROW 50015,''Delivery requires one settled booking at the selling branch.'',1;
        INSERT dbo.Delivery(booking_id,delivered_by_employee_id,delivered_at,odometer_km,registration_no,documents_handed)
        VALUES (@booking_id,@employee,@started,@odometer_km,@registration_no,@documents_handed);
        SET @delivery_id=SCOPE_IDENTITY();
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_ReleaseCancelledBooking
    @booking int, @reason varchar(18), @now datetime2(3)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE a SET status=''Cancelled''
    FROM dbo.ApprovalRequest a LEFT JOIN dbo.VehicleTransfer t ON t.transfer_id=a.transfer_id
    WHERE ((a.booking_id=@booking AND a.request_type=''Discount'') OR
           (t.booking_id=@booking AND t.status IN (''Requested'',''Approved'')))
      AND a.status IN (''Pending'',''Approved'');

    -- Cancel pending transfers first so the booking trigger can release local stock.
    UPDATE dbo.VehicleTransfer SET status=''Cancelled''
    WHERE booking_id=@booking AND status IN (''Requested'',''Approved'');
    UPDATE dbo.Booking SET status=''Cancelled'',cancelled_at=@now,cancel_reason=@reason,fully_paid_at=NULL
    WHERE booking_id=@booking;
    UPDATE dbo.Invoice SET status=''Void'' WHERE booking_id=@booking;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_CancelBooking
    @booking_id int, @reason varchar(18), @approval_request_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''booking.cancel'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle int,@branch int,@consultant int,@status varchar(10),@paid decimal(19,2),@lock int;
        SET @approval_request_id=NULL;
        SELECT @vehicle=vehicle_id FROM dbo.Booking WHERE booking_id=@booking_id;
        SELECT @lock=vehicle_id FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
        SELECT @branch=branch_id,@consultant=consultant_id,@status=status
        FROM dbo.Booking WITH (UPDLOCK,HOLDLOCK) WHERE booking_id=@booking_id;
        IF @branch IS NULL THROW 50014,''Booking is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''booking.cancel'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT,
             NULL,@consultant;
        IF @reason IS NULL OR @reason NOT IN (''CustomerRequest'',''FinancingRejected'',''DiscountRejected'',''Other'')
            THROW 50013,''A valid cancellation reason is required.'',1;
        IF @status NOT IN (''Pending'',''Confirmed'') THROW 50015,''Only an active booking can be cancelled.'',1;
        SELECT @paid=COALESCE(SUM(CASE WHEN p.payment_type=''Refund'' THEN -p.amount ELSE p.amount END),0)
        FROM dbo.Invoice i JOIN dbo.Payment p ON p.invoice_id=i.invoice_id WHERE i.booking_id=@booking_id;
        IF @paid=0 AND @status=''Pending''
            EXEC dbo.usp_ReleaseCancelledBooking @booking_id,@reason,@started;
        ELSE IF @paid>0
        BEGIN
            EXEC dbo.usp_AuthorizeOrThrow ''approval.request.refund'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,
                 @role OUTPUT,NULL,@consultant;
            SELECT @approval_request_id=approval_request_id FROM dbo.ApprovalRequest
            WHERE booking_id=@booking_id AND request_type=''Refund'' AND status IN (''Pending'',''Approved'');
            IF @approval_request_id IS NULL
            BEGIN
                DECLARE @request_reason nvarchar(500)=CONCAT(N''Booking cancellation refund: '',@reason);
                EXEC dbo.usp_CreateApprovalRequest ''Refund'',@actor,@branch,@booking_id,NULL,@paid,NULL,
                     @request_reason,@approval_request_id OUTPUT;
            END;
        END
        ELSE THROW 50015,''Current state does not allow cancellation.'',1;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_RequestDiscount
    @booking_id int, @discount_amount decimal(14,2), @reason nvarchar(500),
    @approval_request_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''approval.request.discount'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle int,@branch int,@consultant int,@status varchar(10),@price decimal(14,2),
                @credit decimal(14,2),@limit decimal(5,2),@pct decimal(5,2),@lock int;
        SELECT @vehicle=vehicle_id FROM dbo.Booking WHERE booking_id=@booking_id;
        SELECT @lock=vehicle_id FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
        SELECT @branch=b.branch_id,@consultant=b.consultant_id,@status=b.status,@price=b.agreed_price,
               @credit=b.trade_in_credit,@limit=s.discount_limit_pct
        FROM dbo.Booking b WITH (UPDLOCK,HOLDLOCK) JOIN dbo.SalesConsultant s ON s.employee_id=b.consultant_id
        WHERE b.booking_id=@booking_id;
        IF @branch IS NULL THROW 50014,''Booking is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''approval.request.discount'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,
             @role OUTPUT,NULL,@consultant;
        IF @status<>''Pending'' THROW 50015,''Only Pending bookings can request a discount.'',1;
        IF @discount_amount IS NULL OR @discount_amount*100<=@limit*@price
           OR @discount_amount>=@price-@credit OR ISNULL(LEN(TRIM(@reason)),0)<10
            THROW 50013,''A justifiable discount above the authority limit is required.'',1;
        SET @pct=100*@discount_amount/@price;
        SET @approval_request_id=NULL;
        SELECT @approval_request_id=approval_request_id
        FROM dbo.ApprovalRequest WHERE booking_id=@booking_id AND request_type=''Discount''
          AND status IN (''Pending'',''Approved'',''Executed'') AND requested_amount=@discount_amount;
        IF @approval_request_id IS NULL
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.ApprovalRequest WHERE booking_id=@booking_id
                       AND request_type=''Discount'' AND status IN (''Pending'',''Approved''))
                THROW 50022,''A different active discount request already exists.'',1;
            EXEC dbo.usp_CreateApprovalRequest ''Discount'',@actor,@branch,@booking_id,NULL,
                 @discount_amount,@pct,@reason,@approval_request_id OUTPUT;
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
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_ApplyApproval
    @request int, @actor int, @now datetime2(3)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @type varchar(11),@state varchar(9),@booking int,@transfer int,@order int,@branch int,
            @amount decimal(14,2),@invoice int,@net decimal(14,2),@paid decimal(19,2),@request_reason nvarchar(500),@cancel_reason varchar(18);
    SELECT @type=request_type,@state=status,@booking=booking_id,@transfer=transfer_id,
           @order=procurement_order_id,@branch=branch_id,@amount=requested_amount,@request_reason=reason
    FROM dbo.ApprovalRequest WITH (UPDLOCK,HOLDLOCK) WHERE approval_request_id=@request;
    IF ISNULL(@state,'''')<>''Approved'' THROW 50018,''Only an approved request can be executed.'',1;
    IF @type=''Transfer''
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer WHERE transfer_id=@transfer AND status=''Dispatched'')
            THROW 50018,''Transfer approval executes through dispatch.'',1;
    END
    ELSE IF @type=''Procurement''
    BEGIN
        UPDATE dbo.ProcurementOrder SET status=''Ordered'',ordered_at=@now
        WHERE procurement_order_id=@order AND status=''Approved'' AND branch_id=@branch AND @amount=(SELECT SUM(quantity*unit_cost) FROM dbo.ProcurementOrderLine WHERE procurement_order_id=@order);
        IF @@ROWCOUNT<>1 THROW 50015,''Procurement order does not match the approved request.'',1;
    END
    ELSE
    BEGIN
        SELECT @invoice=invoice_id FROM dbo.Invoice WHERE booking_id=@booking AND status<>''Void'';
        SELECT @paid=COALESCE(SUM(CASE WHEN payment_type=''Refund'' THEN -amount ELSE amount END),0)
        FROM dbo.Payment WHERE invoice_id=@invoice;
        IF @type=''Discount''
        BEGIN
            SELECT @net=agreed_price-trade_in_credit-@amount FROM dbo.Booking
            WHERE booking_id=@booking AND branch_id=@branch AND status=''Pending'';
            IF @net IS NULL OR @net<=0 OR @paid>@net
                THROW 50017,''Approved discount conflicts with the balance or booking state.'',1;
            UPDATE dbo.Booking SET discount_amount=@amount WHERE booking_id=@booking;
            IF @invoice IS NOT NULL
            BEGIN
                IF EXISTS(SELECT 1 FROM dbo.InvoiceLine WHERE invoice_id=@invoice AND line_type=''Discount'')
                    UPDATE dbo.InvoiceLine SET unit_price=-@amount WHERE invoice_id=@invoice AND line_type=''Discount'';
                ELSE
                    INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
                    SELECT @invoice,COALESCE(MAX(line_no),0)+1,''Discount'',N''Approved discount'',-@amount
                    FROM dbo.InvoiceLine WHERE invoice_id=@invoice;
                UPDATE dbo.Invoice SET total_amount=@net,
                    status=CASE WHEN @paid=@net THEN ''Paid'' WHEN @paid=0 THEN ''Unpaid'' ELSE ''PartPaid'' END
                WHERE invoice_id=@invoice;
            END;
        END
        ELSE IF @type=''Refund''
        BEGIN
            IF @invoice IS NULL OR @amount<>@paid OR @paid<=0 OR
               NOT EXISTS(SELECT 1 FROM dbo.Booking WHERE booking_id=@booking AND branch_id=@branch
                          AND status IN (''Pending'',''Confirmed''))
                THROW 50017,''Approved refund must match the remaining payment balance.'',1;
            INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,received_by_user_id,
                               approval_request_id,paid_at)
            VALUES (CONCAT(''RCP-REF-'',@request),@invoice,''Refund'',''BankTransfer'',@amount,@actor,@request,@now);
            SET @cancel_reason=CASE @request_reason
                WHEN N''Booking cancellation refund: FinancingRejected'' THEN ''FinancingRejected''
                WHEN N''Booking cancellation refund: DiscountRejected'' THEN ''DiscountRejected''
                WHEN N''Booking cancellation refund: Other'' THEN ''Other'' ELSE ''CustomerRequest'' END;
            EXEC dbo.usp_ReleaseCancelledBooking @booking,@cancel_reason,@now;
        END;
    END;
    UPDATE dbo.ApprovalRequest SET status=''Executed'',executed_at=@now WHERE approval_request_id=@request;
    IF @type=''Discount'' EXEC dbo.usp_SettleBooking @booking,@paid,@now;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_LockApprovalTarget
    @request int, @vehicle int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @booking int,@transfer int,@order int,@locked int;
    SELECT @booking=booking_id,@transfer=transfer_id,@order=procurement_order_id
    FROM dbo.ApprovalRequest WHERE approval_request_id=@request;
    IF @booking IS NOT NULL SELECT @vehicle=vehicle_id FROM dbo.Booking WHERE booking_id=@booking;
    IF @transfer IS NOT NULL SELECT @vehicle=vehicle_id FROM dbo.VehicleTransfer WHERE transfer_id=@transfer;
    SELECT @locked=vehicle_id FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
    IF @booking IS NOT NULL SELECT @locked=booking_id FROM dbo.Booking WITH (UPDLOCK,HOLDLOCK) WHERE booking_id=@booking;
    IF @transfer IS NOT NULL SELECT @locked=transfer_id FROM dbo.VehicleTransfer WITH (UPDLOCK,HOLDLOCK) WHERE transfer_id=@transfer;
    IF @order IS NOT NULL SELECT @locked=procurement_order_id FROM dbo.ProcurementOrder WITH (UPDLOCK,HOLDLOCK)
                          WHERE procurement_order_id=@order;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_DecideApproval
    @approval_request_id int, @approve bit, @comment nvarchar(500)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL,@comment_set bit=0;
    BEGIN TRY
        BEGIN TRAN;

        DECLARE @type varchar(11),@state varchar(9),@requested_by int,@requester_employee int,
                @decider varchar(30),@permission varchar(100),@transfer int,@order int,@decision varchar(9);
        EXEC dbo.usp_LockApprovalTarget @approval_request_id;
        SELECT @type=a.request_type,@state=a.status,@requested_by=a.requested_by_user_id,@requester_employee=u.employee_id,
               @decider=r.role_name,@transfer=a.transfer_id,@order=a.procurement_order_id
        FROM dbo.ApprovalRequest a WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.ApprovalPolicy p ON p.policy_id=a.policy_id AND p.request_type=a.request_type AND p.is_active=1
        JOIN dbo.Role r ON r.role_id=p.approver_role_id JOIN dbo.AppUser u ON u.app_user_id=a.requested_by_user_id
        WHERE a.approval_request_id=@approval_request_id;
        SET @permission=CONCAT(''approval.decide.'',LOWER(@type));
        EXEC dbo.usp_AuthorizeOrThrow @permission,@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF @role NOT IN (''Administrator'',@decider) THROW 50012,''The approval policy requires a different role.'',1;
        IF @actor=@requested_by OR @employee=@requester_employee
            THROW 50019,''The requester and decision maker must be different employees.'',1;
        IF @state<>''Pending'' THROW 50015,''Only a Pending request can be decided.'',1;
        IF @approve IS NULL OR (@approve=0 AND ISNULL(LEN(TRIM(@comment)),0)=0)
            THROW 50013,''A decision and a reason for rejection are required.'',1;
        SET @decision=CASE WHEN @approve=1 THEN ''Approved'' ELSE ''Rejected'' END;
        -- The action CHECK requires the rejection reason when the trigger inserts the action.
        EXEC sys.sp_set_session_context N''scms_approval_comment'',@comment;
        SET @comment_set=1;
        UPDATE dbo.ApprovalRequest SET status=@decision,decided_at=@started WHERE approval_request_id=@approval_request_id;
        EXEC sys.sp_set_session_context N''scms_approval_comment'',NULL;
        SET @comment_set=0;
        IF @type=''Transfer''
        BEGIN
            UPDATE dbo.VehicleTransfer SET status=@decision WHERE transfer_id=@transfer AND status=''Requested'';
            IF @@ROWCOUNT<>1 THROW 50015,''Transfer is no longer awaiting a decision.'',1;
        END;
        IF @type=''Procurement''
        BEGIN
            UPDATE dbo.ProcurementOrder SET status=@decision WHERE procurement_order_id=@order AND status=''PendingApproval'';
            IF @@ROWCOUNT<>1 THROW 50015,''Procurement order is no longer awaiting a decision.'',1;
        END;
        IF @approve=1 AND @type<>''Transfer'' EXEC dbo.usp_ApplyApproval @approval_request_id,@actor,@started;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        IF @comment_set=1 EXEC sys.sp_set_session_context N''scms_approval_comment'',NULL;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_ExecuteApproval
    @approval_request_id int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;

        DECLARE @type varchar(11),@decider varchar(30),@permission varchar(100),@requester_employee int;
        EXEC dbo.usp_LockApprovalTarget @approval_request_id;
        SELECT @type=a.request_type,@decider=r.role_name,@requester_employee=u.employee_id
        FROM dbo.ApprovalRequest a WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.ApprovalPolicy p ON p.policy_id=a.policy_id AND p.request_type=a.request_type AND p.is_active=1
        JOIN dbo.Role r ON r.role_id=p.approver_role_id JOIN dbo.AppUser u ON u.app_user_id=a.requested_by_user_id
        WHERE a.approval_request_id=@approval_request_id;
        SET @permission=CONCAT(''approval.decide.'',LOWER(@type));
        EXEC dbo.usp_AuthorizeOrThrow @permission,@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF @role NOT IN (''Administrator'',@decider) THROW 50012,''The approval policy requires a different role.'',1;
        IF @employee=@requester_employee THROW 50019,''The requester and decision maker must be different employees.'',1;
        IF @type=''Transfer'' THROW 50018,''Transfer approval executes through dispatch.'',1;
        EXEC dbo.usp_ApplyApproval @approval_request_id,@actor,@started;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_RequestTransfer
    @vehicle_id int, @from_branch_id int, @to_branch_id int, @reason nvarchar(200),
    @booking_id int=NULL, @transport_cost decimal(14,2)=0, @transfer_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''vehicle.transfer.request'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @status varchar(9),@branch int,@owner int,@request int,@active_booking int;
        SELECT @status=status,@branch=current_branch_id FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle_id;
        IF @branch IS NULL THROW 50014,''Vehicle is unavailable.'',1;
        SELECT @active_booking=booking_id FROM dbo.Booking WHERE vehicle_id=@vehicle_id AND status IN (''Pending'',''Confirmed'');
        IF @booking_id IS NOT NULL
        BEGIN
            SELECT @owner=consultant_id FROM dbo.Booking
            WHERE booking_id=@booking_id AND booking_id=@active_booking AND branch_id=@to_branch_id;
            IF @owner IS NULL THROW 50015,''Transfer must match the active booking and selling branch.'',1;
        END;
        IF @role=''SalesConsultant'' AND @owner IS NULL THROW 50012,''Transfer requires an owned booking.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''approval.request.transfer'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,
             @role OUTPUT,NULL,@owner;
        IF @from_branch_id IS NULL OR @from_branch_id<>@branch OR @to_branch_id IS NULL OR @to_branch_id=@branch
           OR ISNULL(LEN(TRIM(@reason)),0)<10 OR @transport_cost IS NULL OR @transport_cost<0
           OR NOT EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_id=@to_branch_id AND is_active=1)
            THROW 50013,''The supplied transfer values are invalid.'',1;
        IF (@booking_id IS NULL AND (@status<>''Available'' OR @active_booking IS NOT NULL))
           OR (@booking_id IS NOT NULL AND @status<>''Reserved'')
            THROW 50015,''Current vehicle state does not allow the transfer.'',1;
        SET @transfer_id=NULL;
        SELECT @transfer_id=transfer_id FROM dbo.VehicleTransfer WHERE vehicle_id=@vehicle_id
          AND from_branch_id=@branch AND to_branch_id=@to_branch_id AND status IN (''Requested'',''Approved'')
          AND ISNULL(booking_id,0)=ISNULL(@booking_id,0) AND transport_cost=@transport_cost;
        IF @transfer_id IS NULL
        BEGIN
            IF EXISTS(SELECT 1 FROM dbo.VehicleTransfer WHERE vehicle_id=@vehicle_id AND status IN (''Requested'',''Approved'',''Dispatched''))
                THROW 50015,''The vehicle already has an open transfer.'',1;
            INSERT dbo.VehicleTransfer(vehicle_id,from_branch_id,to_branch_id,booking_id,reason,transport_cost,requested_at)
            VALUES (@vehicle_id,@branch,@to_branch_id,@booking_id,@reason,@transport_cost,@started);
            SET @transfer_id=SCOPE_IDENTITY();
            DECLARE @approval_cost decimal(14,2)=NULLIF(@transport_cost,0);
            EXEC dbo.usp_CreateApprovalRequest ''Transfer'',@actor,@branch,NULL,@transfer_id,
                 @approval_cost,NULL,@reason,@request OUTPUT;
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
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_DispatchTransfer
    @transfer_id int, @carrier varchar(60)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''vehicle.transfer.dispatch'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle int,@from int,@to int,@stock_branch int,@vehicle_status varchar(9),@transfer_status varchar(10),
                @booking int,@cost decimal(14,2),@request int,@destination int;
        SELECT @vehicle=vehicle_id FROM dbo.VehicleTransfer WHERE transfer_id=@transfer_id;
        SELECT @stock_branch=current_branch_id,@vehicle_status=status FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
        SELECT @from=from_branch_id,@to=to_branch_id,@transfer_status=status,@booking=booking_id,@cost=transport_cost
        FROM dbo.VehicleTransfer WITH (UPDLOCK,HOLDLOCK) WHERE transfer_id=@transfer_id;
        IF @from IS NULL THROW 50014,''Transfer is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''vehicle.transfer.dispatch'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,
             @role OUTPUT,@from;
        IF @transfer_status<>''Approved'' OR @stock_branch<>@from
           OR (@booking IS NULL AND @vehicle_status<>''Available'')
           OR (@booking IS NOT NULL AND (@vehicle_status<>''Reserved'' OR NOT EXISTS
              (SELECT 1 FROM dbo.Booking WHERE booking_id=@booking AND vehicle_id=@vehicle AND branch_id=@to
               AND status IN (''Pending'',''Confirmed'') AND fully_paid_at IS NULL)))
            THROW 50015,''Only an approved transfer of eligible stock can be dispatched.'',1;
        IF NULLIF(TRIM(@carrier),'''') IS NULL THROW 50013,''A carrier is required.'',1;
        SELECT @request=a.approval_request_id FROM dbo.ApprovalRequest a WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.ApprovalPolicy p ON p.policy_id=a.policy_id AND p.is_active=1 AND p.request_type=''Transfer''
        WHERE a.transfer_id=@transfer_id AND a.request_type=''Transfer'' AND a.status=''Approved'' AND a.branch_id=@from;
        IF @request IS NULL THROW 50018,''Transfer approval is required.'',1;
        IF @cost>0 EXEC dbo.usp_CheckExpenseBudget @from,''Transport'',@cost,@started;
        UPDATE dbo.VehicleTransfer SET status=''Dispatched'',carrier=@carrier,dispatched_at=@started WHERE transfer_id=@transfer_id;
        UPDATE dbo.Vehicle SET status=''InTransit'',status_changed_at=@started WHERE vehicle_id=@vehicle;
        IF @cost>0
            INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,transfer_id,description,posted_by_user_id,txn_at)
            VALUES (@from,''Expense'',''Transport'',''Out'',@cost,@transfer_id,N''Vehicle transfer transport.'',@actor,@started);
        EXEC dbo.usp_ApplyApproval @request,@actor,@started;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_ReceiveTransfer
    @transfer_id int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''vehicle.transfer.receive'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @vehicle int,@from int,@to int,@stock_branch int,@vehicle_status varchar(9),
                @transfer_status varchar(10),@next varchar(9);
        SELECT @vehicle=vehicle_id FROM dbo.VehicleTransfer WHERE transfer_id=@transfer_id;
        SELECT @stock_branch=current_branch_id,@vehicle_status=status FROM dbo.Vehicle WITH (UPDLOCK,HOLDLOCK) WHERE vehicle_id=@vehicle;
        SELECT @from=from_branch_id,@to=to_branch_id,@transfer_status=status
        FROM dbo.VehicleTransfer WITH (UPDLOCK,HOLDLOCK) WHERE transfer_id=@transfer_id;
        IF @to IS NULL THROW 50014,''Transfer is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''vehicle.transfer.receive'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,
             @role OUTPUT,@to;
        IF @transfer_status<>''Dispatched'' OR @vehicle_status<>''InTransit'' OR @stock_branch<>@from
           OR NOT EXISTS (SELECT 1 FROM dbo.ApprovalRequest WHERE transfer_id=@transfer_id AND request_type=''Transfer''
                          AND status=''Executed'')
            THROW 50015,''Only a dispatched transfer can be received.'',1;
        SET @next=CASE WHEN EXISTS(SELECT 1 FROM dbo.Booking WHERE vehicle_id=@vehicle AND status IN (''Pending'',''Confirmed''))
                       THEN ''Reserved'' ELSE ''Available'' END;
        UPDATE dbo.VehicleTransfer SET status=''Received'',received_at=@started WHERE transfer_id=@transfer_id;
        UPDATE dbo.Vehicle SET current_branch_id=@to,status=@next,status_changed_at=@started WHERE vehicle_id=@vehicle;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_OpenServiceJob
    @job_no varchar(20), @customer_vehicle_id int, @branch_id int, @job_type varchar(8),
    @complaint nvarchar(500), @odometer_km int, @promised_at datetime2(3), @priority varchar(6)=''Normal'',
    @inquiry_id bigint=NULL, @bay_type varchar(11)=NULL, @service_job_id int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF @job_no IS NULL OR @job_no NOT LIKE ''JC-_%'' OR @job_type IS NULL OR @job_type NOT IN (''Periodic'',''Repair'',''Warranty'',''Accident'')
           OR @priority IS NULL OR @priority NOT IN (''Normal'',''Urgent'') OR NULLIF(TRIM(@complaint),N'''') IS NULL
           OR @odometer_km IS NULL OR @odometer_km<0 OR @promised_at IS NULL OR @promised_at<=@started
           OR @bay_type NOT IN (''General'',''Lift'',''Paint'',''Diagnostics'',''Wash'')
            THROW 50013,''The supplied service job values are invalid.'',1;
        DECLARE @customer int,@warranty date,@city varchar(40),@workshop int,@bay tinyint,@advisor int,@lock_result int;
        SELECT @customer=customer_id,@warranty=warranty_expires_on FROM dbo.CustomerVehicle WITH (UPDLOCK,HOLDLOCK)
        WHERE customer_vehicle_id=@customer_vehicle_id;
        SELECT @city=city FROM dbo.Branch WHERE branch_id=@branch_id AND is_active=1;
        IF @customer IS NULL OR @city IS NULL THROW 50014,''Customer vehicle or branch is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.create'',@actor OUTPUT,@branch_id=@branch_id;
        IF @job_type=''Warranty'' AND (@warranty IS NULL OR @warranty<CONVERT(date,DATEADD(hour,5,@started)))
            THROW 50015,''The customer vehicle is outside warranty.'',1;
        IF @inquiry_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.Inquiry WITH (UPDLOCK,HOLDLOCK)
           WHERE inquiry_id=@inquiry_id AND customer_id=@customer AND preferred_branch_id=@branch_id
             AND inquiry_type=''Service'' AND status=''Contacted'')
            THROW 50015,''A contacted service inquiry for the same customer and branch is required.'',1;
        IF EXISTS(SELECT 1 FROM dbo.ServiceJob WHERE job_no=@job_no)
            THROW 50022,''The job number has already been used.'',1;
        EXEC @lock_result=sys.sp_getapplock @Resource=''SCMS.ServiceBayAllocation'',@LockMode=''Exclusive'',
             @LockOwner=''Transaction'',@LockTimeout=10000;
        IF @lock_result<0 THROW 50023,''Could not obtain the bay allocation lock.'',1;
        SELECT TOP(1) @workshop=w.workshop_id,@bay=free_bay.bay_no,@advisor=w.manager_employee_id
        FROM dbo.Workshop w JOIN dbo.Branch b ON b.branch_id=w.branch_id
        CROSS APPLY(SELECT COUNT(*) usable FROM dbo.ServiceBay s WHERE s.workshop_id=w.workshop_id
                    AND s.bay_status<>''OutOfService'') capacity
        CROSS APPLY(SELECT COALESCE(SUM(CASE WHEN status IN (''InProgress'',''WaitingParts'') THEN 1 ELSE 0 END),0) active_jobs,
                           COALESCE(SUM(CASE WHEN status=''Queued'' THEN 1 ELSE 0 END),0) queued
                    FROM dbo.ServiceJob j WHERE j.workshop_id=w.workshop_id AND j.status IN (''InProgress'',''WaitingParts'',''Queued'')) load
        OUTER APPLY(SELECT TOP(1) s.bay_no FROM dbo.ServiceBay s WITH (UPDLOCK,READPAST,ROWLOCK)
                    WHERE s.workshop_id=w.workshop_id AND s.bay_status=''Free'' AND (@bay_type IS NULL OR s.bay_type=@bay_type)
                      AND NOT EXISTS(SELECT 1 FROM dbo.ServiceJob j WHERE j.workshop_id=s.workshop_id
                                     AND j.bay_no=s.bay_no AND j.status IN (''InProgress'',''WaitingParts''))
                    ORDER BY s.bay_no) free_bay
        WHERE b.city=@city AND b.is_active=1 AND w.is_active=1
        ORDER BY CASE WHEN free_bay.bay_no IS NULL THEN 1 ELSE 0 END,
                 CASE WHEN free_bay.bay_no IS NULL THEN load.queued ELSE 1.0*load.active_jobs/NULLIF(capacity.usable,0) END,
                 CASE WHEN b.branch_id=@branch_id THEN 0 ELSE 1 END,w.workshop_id;
        IF @workshop IS NULL THROW 50014,''No active workshop in the preferred city.'',1;
        INSERT dbo.ServiceJob(job_no,customer_vehicle_id,workshop_id,bay_no,inquiry_id,advisor_employee_id,
                              job_type,priority,status,complaint,odometer_km,opened_at,promised_at,started_at)
        VALUES (@job_no,@customer_vehicle_id,@workshop,@bay,@inquiry_id,@advisor,@job_type,@priority,
                CASE WHEN @bay IS NULL THEN ''Queued'' ELSE ''InProgress'' END,@complaint,@odometer_km,@started,
                @promised_at,CASE WHEN @bay IS NOT NULL THEN @started END);
        SET @service_job_id=SCOPE_IDENTITY();
        IF @inquiry_id IS NOT NULL
        BEGIN
            UPDATE dbo.Inquiry SET status=''Booked'',status_changed_at=@started WHERE inquiry_id=@inquiry_id;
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
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_IssuePart
    @service_job_id int, @item_id int, @quantity int, @unit_price decimal(14,2)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.issue_part'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @branch int,@workshop int,@status varchar(12),@type varchar(8),@available int,
                @cost decimal(14,2),@warranty bit,@expense decimal(14,2);
        SELECT @branch=w.branch_id,@workshop=w.workshop_id,@status=j.status,@type=j.job_type
        FROM dbo.ServiceJob j WITH (UPDLOCK,HOLDLOCK) JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        WHERE j.service_job_id=@service_job_id AND w.is_active=1;
        IF @branch IS NULL THROW 50014,''Active workshop job is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.issue_part'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,
             @role OUTPUT,@branch;
        IF @status NOT IN (''InProgress'',''WaitingParts'') THROW 50015,''Part issue requires an active job in a bay.'',1;
        SELECT @cost=i.unit_cost FROM dbo.Part p JOIN dbo.InventoryItem i ON i.item_id=p.item_id
        WHERE p.item_id=@item_id AND i.is_active=1;
        IF @cost IS NULL OR @quantity IS NULL OR @quantity<=0 OR @unit_price IS NULL OR @unit_price<0
            THROW 50013,''An active part, positive quantity and valid price are required.'',1;
        SET @warranty=CASE WHEN @type=''Warranty'' THEN 1 ELSE 0 END;
        IF @warranty=1 SET @unit_price=0;
        IF EXISTS(SELECT 1 FROM dbo.ServiceJobPart WHERE service_job_id=@service_job_id AND item_id=@item_id)
        BEGIN
            IF NOT EXISTS(SELECT 1 FROM dbo.ServiceJobPart WHERE service_job_id=@service_job_id AND item_id=@item_id
                          AND qty_issued=@quantity AND unit_price=@unit_price)
                THROW 50022,''This job already has a different issue for the part.'',1;
        END
        ELSE
        BEGIN
            SELECT @available=qty_on_hand-qty_reserved FROM dbo.BranchStock WITH (UPDLOCK,HOLDLOCK)
            WHERE branch_id=@branch AND item_id=@item_id;
            IF ISNULL(@available,0)<@quantity THROW 50020,''Available stock is insufficient.'',1;
            INSERT dbo.ServiceJobPart(service_job_id,item_id,qty_issued,unit_price,is_warranty_claim,issued_at,issued_by_user_id)
            VALUES (@service_job_id,@item_id,@quantity,@unit_price,@warranty,@started,@actor);
            INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,service_job_id,performed_by_user_id,moved_at)
            VALUES (@item_id,@branch,''Issue'',@quantity,@cost,@service_job_id,@actor,@started);
            SET @expense=@quantity*@cost;
            IF @warranty=1 AND @expense>0
            BEGIN
                EXEC dbo.usp_CheckExpenseBudget @branch,''WorkshopCost'',@expense,@started;
                INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,service_job_id,
                                               description,posted_by_user_id,txn_at)
                VALUES (@branch,''Expense'',''WorkshopCost'',''Out'',@expense,@service_job_id,N''Warranty parts issued.'',@actor,@started);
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
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_EscalateOverdueJobs
    @service_job_id int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.escalate'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        DECLARE @changes TABLE(job int PRIMARY KEY,branch int,level tinyint,status varchar(12),workshop int);
        DECLARE @lock_result int,@job int,@city varchar(40),@old_workshop int,@candidate int,@bay tinyint;
        EXEC @lock_result=sys.sp_getapplock @Resource=''SCMS.ServiceBayAllocation'',@LockMode=''Exclusive'',
             @LockOwner=''Transaction'',@LockTimeout=10000;
        IF @lock_result<0 THROW 50023,''Could not obtain the bay allocation lock.'',1;
        IF @service_job_id IS NOT NULL AND @role=''WorkshopManager'' AND NOT EXISTS
             (SELECT 1 FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
              WHERE j.service_job_id=@service_job_id AND w.branch_id=@actor_branch)
            THROW 50012,''Action is outside the granted permission or resource scope.'',1;
        UPDATE j SET escalation_level=target.level,escalated_at=@started
          OUTPUT inserted.service_job_id,w.branch_id,inserted.escalation_level,inserted.status,w.workshop_id INTO @changes
        FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        CROSS APPLY(VALUES(CASE WHEN j.promised_at<=DATEADD(hour,-24,@started) THEN 3
                                WHEN j.promised_at<=DATEADD(hour,-4,@started) OR
                                     (j.priority=''Urgent'' AND j.status=''Queued'' AND j.opened_at<=DATEADD(hour,-1,@started)) THEN 2
                                WHEN j.promised_at<@started THEN 1 ELSE 0 END)) target(level)
        WHERE j.status IN (''Queued'',''InProgress'',''WaitingParts'') AND j.escalation_level<target.level
          AND (@role=''Administrator'' OR w.branch_id=@actor_branch)
          AND (@service_job_id IS NULL OR j.service_job_id=@service_job_id);
        DECLARE queued CURSOR LOCAL FAST_FORWARD FOR
            SELECT j.service_job_id,b.city,w.workshop_id
            FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
            JOIN dbo.Branch b ON b.branch_id=w.branch_id
            WHERE j.escalation_level>=2 AND j.status=''Queued''
              AND (@role=''Administrator'' OR w.branch_id=@actor_branch)
              AND (@service_job_id IS NULL OR j.service_job_id=@service_job_id)
            ORDER BY j.escalation_level DESC,j.promised_at,j.service_job_id;
        OPEN queued;
        FETCH NEXT FROM queued INTO @job,@city,@old_workshop;
        WHILE @@FETCH_STATUS=0
        BEGIN
            SELECT @candidate=NULL,@bay=NULL;
            SELECT TOP(1) @candidate=w.workshop_id,@bay=s.bay_no
            FROM dbo.ServiceBay s WITH (UPDLOCK,READPAST,ROWLOCK)
            JOIN dbo.Workshop w ON w.workshop_id=s.workshop_id JOIN dbo.Branch b ON b.branch_id=w.branch_id
            CROSS APPLY(SELECT COUNT(*) usable FROM dbo.ServiceBay bs
                        WHERE bs.workshop_id=w.workshop_id AND bs.bay_status<>''OutOfService'') capacity
            CROSS APPLY(SELECT COUNT(*) active_jobs FROM dbo.ServiceJob j
                        WHERE j.workshop_id=w.workshop_id AND j.status IN (''InProgress'',''WaitingParts'')) workload
            WHERE b.city=@city AND b.is_active=1 AND w.is_active=1 AND s.bay_status=''Free''
              AND NOT EXISTS(SELECT 1 FROM dbo.ServiceJob j WHERE j.workshop_id=s.workshop_id AND j.bay_no=s.bay_no
                             AND j.status IN (''InProgress'',''WaitingParts''))
            ORDER BY 1.0*workload.active_jobs/NULLIF(capacity.usable,0),w.workshop_id,s.bay_no;
            IF @candidate IS NOT NULL
            BEGIN
                UPDATE dbo.ServiceJob SET workshop_id=@candidate,bay_no=@bay,status=''InProgress'',started_at=@started,
                    advisor_employee_id=(SELECT manager_employee_id FROM dbo.Workshop WHERE workshop_id=@candidate)
                WHERE service_job_id=@job;
            END;
            FETCH NEXT FROM queued INTO @job,@city,@old_workshop;
        END;
        CLOSE queued;
        DEALLOCATE queued;
        UPDATE a SET severity=''Critical'',message=N''Service job is at escalation level 3.''
        FROM dbo.SystemAlert a JOIN @changes c ON c.job=a.service_job_id
        WHERE c.level=3 AND a.alert_type=''JobEscalated'' AND a.acknowledged_at IS NULL;
        INSERT dbo.SystemAlert(alert_type,severity,branch_id,service_job_id,message)
        SELECT family.kind,CASE WHEN c.level=3 THEN ''Critical'' ELSE ''Warning'' END,c.branch,c.job,
               CONCAT(N''Service job is at escalation level '',c.level,N''.'')
        FROM @changes c CROSS APPLY(VALUES(CASE WHEN c.level=1 THEN ''JobOverdue'' ELSE ''JobEscalated'' END)) family(kind)
        WHERE NOT EXISTS(SELECT 1 FROM dbo.SystemAlert a WHERE a.service_job_id=c.job
                         AND a.alert_type=family.kind AND a.acknowledged_at IS NULL);
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_RefreshLeadPriority
    @inquiry_id bigint=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''inquiry.assign'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        UPDATE i SET lead_score=score.value,priority=CASE WHEN score.value>=70 THEN ''Hot''
                        WHEN score.value>=40 THEN ''Warm'' ELSE ''Cold'' END,score_updated_at=@started
        FROM dbo.Inquiry i LEFT JOIN dbo.Variant v ON v.variant_id=i.variant_id
        CROSS APPLY(VALUES(dbo.fn_LeadScore(i.inquiry_type,i.channel,i.payment_preference,i.lease_preapproved,
                       i.budget_pkr,v.list_price,i.inquiry_at,@started))) score(value)
        WHERE i.status NOT IN (''Delivered'',''Lost'',''Booked'') AND i.inquiry_at>DATEADD(day,-8,@started)
          AND i.inquiry_at<=@started AND (@inquiry_id IS NULL OR i.inquiry_id=@inquiry_id)
          AND score.value IS NOT NULL AND i.lead_score<>score.value;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_RecordExpense
    @branch_id int, @category varchar(15), @amount decimal(14,2),
    @description nvarchar(200), @employee_id int=NULL, @txn_id bigint=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @employee int, @role varchar(30),
            @actor_branch int, @error int, @details nvarchar(1000)=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''expense.create'',@actor OUTPUT,@employee OUTPUT,@actor_branch OUTPUT,@role OUTPUT;
        IF @category IS NULL OR @category NOT IN (''Transport'',''Commission'',''WorkshopCost'',''Other'')
           OR @amount IS NULL OR @amount<=0 OR NULLIF(TRIM(@description),N'''') IS NULL
           OR (@category=''Commission'' AND @employee_id IS NULL)
            THROW 50013,''The supplied expense values are invalid.'',1;
        IF NOT EXISTS(SELECT 1 FROM dbo.Branch WHERE branch_id=@branch_id AND is_active=1)
           OR (@employee_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.Employee WHERE employee_id=@employee_id
                                                       AND branch_id=@branch_id AND is_active=1))
            THROW 50014,''The expense branch or employee is unavailable.'',1;
        EXEC dbo.usp_CheckExpenseBudget @branch_id,@category,@amount,@started;
        INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,employee_id,
                                       description,posted_by_user_id,txn_at)
        VALUES (@branch_id,''Expense'',@category,''Out'',@amount,@employee_id,@description,@actor,@started);
        SET @txn_id=SCOPE_IDENTITY();
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_ReceiveProcurement
    @procurement_order_id int,
    @line_no int,
    @quantity int,
    @expected_received int,
    @chassis_no nvarchar(4000) = NULL,
    @engine_no nvarchar(4000) = NULL,
    @colour nvarchar(4000) = NULL,
    @model_year int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @started datetime2(3)=SYSUTCDATETIME(), @actor int, @branch int,
            @supplier int, @order_type varchar(7), @status varchar(15), @ordered_at datetime2(3),
            @ordered int, @received int, @item int, @variant int, @cost decimal(14,2),
            @total decimal(14,2), @threshold decimal(14,2),
            @receipt_at datetime2(3), @movement_id bigint, @vehicle_id int, @error int,
            @ledger_category varchar(23), @postings int, @matching_postings int,
            @details nvarchar(1000)=(
                SELECT @procurement_order_id AS procurement_order_id,@line_no AS line_no,
                       @quantity AS quantity,@expected_received AS expected_received
                FOR JSON PATH,WITHOUT_ARRAY_WRAPPER,INCLUDE_NULL_VALUES
            );

    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''procurement.receive'',@actor OUTPUT;
        IF @procurement_order_id IS NULL OR @procurement_order_id<=0
           OR @line_no IS NULL OR @line_no NOT BETWEEN 1 AND 32767
           OR @quantity IS NULL OR @quantity<=0 OR @expected_received IS NULL OR @expected_received<0
            THROW 50013,''Enter an order, a line and a positive receipt quantity.'',1;

        -- Every receipt and approval for this order serializes on the order header.
        SELECT @branch=o.branch_id,@supplier=o.supplier_id,@order_type=o.order_type,
               @status=o.status,@ordered_at=o.ordered_at
        FROM dbo.ProcurementOrder o WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.Branch b ON b.branch_id=o.branch_id
        WHERE o.procurement_order_id=@procurement_order_id AND b.is_active=1;
        IF @branch IS NULL THROW 50014,''The order or its active branch is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''procurement.receive'',@actor OUTPUT,@branch_id=@branch;
        SET @receipt_at=SYSUTCDATETIME();
        IF @status<>''Ordered'' OR @ordered_at IS NULL OR @ordered_at>@receipt_at
            THROW 50015,''Only an executed, ordered procurement can be received.'',1;

        SELECT @ordered=quantity,@received=qty_received,@item=item_id,@variant=variant_id,@cost=unit_cost
        FROM dbo.ProcurementOrderLine WITH (UPDLOCK,HOLDLOCK)
        WHERE procurement_order_id=@procurement_order_id AND line_no=@line_no;
        IF @ordered IS NULL THROW 50014,''The order line is unavailable.'',1;
        IF @received<>@expected_received THROW 50037,''The received quantity changed. Refresh the order before receiving.'',1;
        IF @quantity>@ordered-@received THROW 50038,''The receipt is larger than the outstanding quantity.'',1;

        SELECT @total=TRY_CONVERT(decimal(14,2),SUM(quantity*unit_cost))
        FROM dbo.ProcurementOrderLine WITH (UPDLOCK,HOLDLOCK)
        WHERE procurement_order_id=@procurement_order_id;
        IF @total IS NULL OR @total<=0 THROW 50013,''The order total is invalid.'',1;

        IF EXISTS (SELECT 1 FROM dbo.ApprovalRequest WHERE procurement_order_id=@procurement_order_id)
        BEGIN
            IF NOT EXISTS (
                SELECT 1 FROM dbo.ApprovalRequest
                WHERE procurement_order_id=@procurement_order_id AND request_type=''Procurement''
                  AND branch_id=@branch AND requested_amount=@total AND status=''Executed''
                  AND executed_at BETWEEN @ordered_at AND @receipt_at
            )
                THROW 50018,''Receive only against the matching executed procurement approval.'',1;
        END
        ELSE
        BEGIN
            SELECT @threshold=threshold_amount FROM dbo.ApprovalPolicy
            WHERE request_type=''Procurement'' AND is_active=1;
            IF @threshold IS NULL OR @total>@threshold
                THROW 50018,''A matching executed procurement approval is required.'',1;
        END;

        SET @ledger_category=CASE @order_type WHEN ''Parts'' THEN ''PartsProcurement'' ELSE ''ManufacturerProcurement'' END;

        IF @order_type=''Parts''
        BEGIN
            IF @chassis_no IS NOT NULL OR @engine_no IS NOT NULL OR @colour IS NOT NULL OR @model_year IS NOT NULL
               OR @item IS NULL OR NOT EXISTS (
                   SELECT 1 FROM dbo.InventoryItem i
                   WHERE i.item_id=@item AND i.is_active=1
                     AND (EXISTS (SELECT 1 FROM dbo.Part p WHERE p.item_id=i.item_id)
                          OR EXISTS (SELECT 1 FROM dbo.Accessory a WHERE a.item_id=i.item_id))
               )
                THROW 50013,''Choose an active part or accessory on this order.'',1;

            -- The existing movement trigger applies this increment to BranchStock.
            INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,
                                      procurement_order_id,performed_by_user_id,remarks)
            VALUES (@item,@branch,''Purchase'',@quantity,@cost,@receipt_at,@procurement_order_id,
                    @actor,CONCAT(N''Procurement receipt, order line '',@line_no));
            SET @movement_id=SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF @order_type<>''Vehicle'' OR @quantity<>1
               OR NOT EXISTS (SELECT 1 FROM dbo.Variant WHERE variant_id=@variant AND is_active=1)
               OR @chassis_no IS NULL OR LEN(@chassis_no) NOT BETWEEN 11 AND 17
               OR @chassis_no COLLATE Latin1_General_100_BIN2 LIKE N''%[^A-Z0-9]%''
               OR NULLIF(TRIM(@engine_no),N'''') IS NULL OR DATALENGTH(@engine_no)>40
               OR NULLIF(TRIM(@colour),N'''') IS NULL OR DATALENGTH(@colour)>60
               OR @model_year IS NULL OR @model_year NOT BETWEEN 1990 AND 2027
                THROW 50013,''Enter one vehicle with a valid chassis, engine, colour and model year.'',1;

            INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,
                               purchase_cost,received_at,supplier_id,procurement_order_id,status_changed_at)
            VALUES (@chassis_no,@engine_no,@variant,@colour,@model_year,@branch,@cost,
                    CONVERT(date,@receipt_at),@supplier,@procurement_order_id,@receipt_at);
            SET @vehicle_id=SCOPE_IDENTITY();
        END;

        UPDATE dbo.ProcurementOrderLine SET qty_received=@received+@quantity
        WHERE procurement_order_id=@procurement_order_id AND line_no=@line_no;

        INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
        VALUES (''ProcurementOrderLine'',''UPDATE'',CONCAT(@procurement_order_id,'':'',@line_no),
                (SELECT @received AS qty_received FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
                (SELECT @received+@quantity AS qty_received,@movement_id AS movement_id,@vehicle_id AS vehicle_id
                 FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),@actor);

        IF NOT EXISTS (
            SELECT 1 FROM dbo.ProcurementOrderLine
            WHERE procurement_order_id=@procurement_order_id AND qty_received<quantity
        )
        BEGIN
            -- A complete order carries one procurement posting. Preserve a matching prior posting.
            SELECT @postings=COUNT(*),
                   @matching_postings=COUNT(CASE WHEN branch_id=@branch AND category=''Procurement''
                     AND sub_category=@ledger_category AND direction=''Out'' AND amount=@total
                     AND reverses_txn_id IS NULL THEN 1 END)
            FROM dbo.FinancialTransaction
            WHERE procurement_order_id=@procurement_order_id;
            IF @postings<>0 AND (@postings<>1 OR @matching_postings<>1)
                THROW 50039,''The order ledger does not reconcile. Ask Finance to review it.'',1;

            IF @postings=0
                INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,
                       procurement_order_id,description,posted_by_user_id)
                VALUES (@branch,@receipt_at,''Procurement'',@ledger_category,''Out'',@total,
                        @procurement_order_id,N''Completed procurement receipt'',@actor);

            UPDATE dbo.ProcurementOrder SET status=''Received'',received_at=@receipt_at
            WHERE procurement_order_id=@procurement_order_id;
            SET @status=''Received'';
            INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
            VALUES (''ProcurementOrder'',''UPDATE'',CONVERT(varchar(100),@procurement_order_id),N''{"status":"Ordered"}'',
                    (SELECT @status AS status,@receipt_at AS received_at FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),@actor);
        END;

        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,NULL;
        COMMIT;
        SELECT @procurement_order_id AS procurement_order_id,@line_no AS line_no,
               @received+@quantity AS received_quantity,@ordered-@received-@quantity AS outstanding_quantity,
               @status AS status,@movement_id AS movement_id,@vehicle_id AS vehicle_id;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,@details,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_ReconcileJobPart
    @service_job_id int, @item_id int, @consumed int, @returned int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(),@actor int,@branch int,@state varchar(12),
            @issued int,@used_before int,@returned_before int,@issued_at datetime2(3),
            @warranty bit,@cost decimal(14,2),@posting bigint,@posting_count int,@error int;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.update'',@actor OUTPUT;
        SELECT @branch=w.branch_id,@state=j.status
        FROM dbo.ServiceJob j WITH (UPDLOCK,HOLDLOCK) JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
        WHERE j.service_job_id=@service_job_id;
        IF @branch IS NULL THROW 50014,''Service job is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''servicejob.update'',@actor OUTPUT,@branch_id=@branch;
        IF @state NOT IN (''InProgress'',''WaitingParts'') THROW 50015,''Reconcile parts on an active job.'',1;

        SELECT @issued=qty_issued,@used_before=qty_consumed,@returned_before=qty_returned,
               @issued_at=issued_at,@warranty=is_warranty_claim
        FROM dbo.ServiceJobPart WITH (UPDLOCK,HOLDLOCK)
        WHERE service_job_id=@service_job_id AND item_id=@item_id;
        IF @issued IS NULL THROW 50014,''This part was not issued to the job.'',1;
        IF @consumed IS NULL OR @returned IS NULL OR @consumed<@used_before OR @returned<@returned_before
           OR CONVERT(bigint,@consumed)+@returned<>@issued
            THROW 50013,''Final consumed and returned quantities must account for every issued unit.'',1;

        IF @consumed<>@used_before OR @returned<>@returned_before
        BEGIN
            IF @returned>@returned_before
            BEGIN
                SELECT @cost=MAX(unit_cost)
                FROM dbo.StockMovement
                WHERE service_job_id=@service_job_id AND item_id=@item_id AND branch_id=@branch
                  AND movement_type=''Issue'' AND moved_at=@issued_at;
                IF @warranty=1 AND @cost IS NULL
                    THROW 50015,''The warranty issue does not have a traceable cost.'',1;
                IF @warranty=1 AND @cost>0
                BEGIN
                    SELECT @posting=MAX(txn_id),@posting_count=COUNT(*)
                    FROM dbo.FinancialTransaction
                    WHERE service_job_id=@service_job_id AND branch_id=@branch AND category=''Expense''
                      AND sub_category=''WorkshopCost'' AND direction=''Out'' AND txn_at=@issued_at AND amount=@issued*@cost;
                    IF @posting_count<>1 THROW 50015,''The warranty issue needs an identifiable ledger posting.'',1;
                    INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,service_job_id,
                           reverses_txn_id,description,posted_by_user_id,txn_at)
                    VALUES(@branch,''Expense'',''WorkshopCost'',''In'',(@returned-@returned_before)*@cost,@service_job_id,
                           @posting,N''Unused warranty parts returned.'',@actor,@started);
                END;
                INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,service_job_id,
                                          performed_by_user_id,moved_at)
                VALUES (@item_id,@branch,''Return'',@returned-@returned_before,@cost,@service_job_id,@actor,@started);
            END;
            UPDATE dbo.ServiceJobPart SET qty_consumed=@consumed,qty_returned=@returned
            WHERE service_job_id=@service_job_id AND item_id=@item_id;
            INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
            VALUES (''ServiceJobPart'',''UPDATE'',CONCAT(@service_job_id,'':'',@item_id),
                    (SELECT @used_before AS qty_consumed,@returned_before AS qty_returned FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
                    (SELECT @consumed AS qty_consumed,@returned AS qty_returned FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),@actor);
        END;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,NULL,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,NULL,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_RecordTradeInValuation
    @inquiry_id bigint, @registration_no varchar(15), @chassis_no varchar(17),
    @model_year smallint, @mileage_km int, @condition_grade char(1),
    @offered_price decimal(14,2), @internal_market_value decimal(14,2), @valid_until date,
    @valuation_id int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3)=SYSUTCDATETIME(),@actor int,@employee int,@role varchar(30),
            @customer int,@branch int,@variant int,@error int;
    SET @valuation_id=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''tradein.create'',@actor OUTPUT,@employee OUTPUT,@role=@role OUTPUT;
        SELECT @customer=customer_id,@branch=preferred_branch_id,@variant=variant_id
        FROM dbo.Inquiry WITH (UPDLOCK,HOLDLOCK)
        WHERE inquiry_id=@inquiry_id AND inquiry_type=''TradeIn'' AND status IN (''Contacted'',''Negotiation'');
        IF @branch IS NULL THROW 50014,''A contacted trade-in inquiry is required.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''tradein.create'',@actor OUTPUT,@branch_id=@branch;
        IF @role=''SalesConsultant'' AND NOT EXISTS (
            SELECT 1 FROM dbo.ConsultantAssignment
            WHERE inquiry_id=@inquiry_id AND consultant_id=@employee AND ended_at IS NULL
        )
            THROW 50012,''Only the assigned consultant can record this valuation.'',1;
        IF @valid_until IS NULL OR @valid_until<CONVERT(date,DATEADD(hour,5,@started))
            THROW 50013,''The valuation must be valid through today or later.'',1;

        INSERT dbo.TradeInValuation(customer_id,inquiry_id,evaluator_employee_id,variant_id,
               registration_no,chassis_no,model_year,mileage_km,condition_grade,
               offered_price,internal_market_value,valued_at,valid_until)
        VALUES(@customer,@inquiry_id,@employee,@variant,@registration_no,@chassis_no,
               @model_year,@mileage_km,@condition_grade,@offered_price,@internal_market_value,@started,@valid_until);
        SET @valuation_id=SCOPE_IDENTITY();
        INSERT dbo.AuditLog(table_name,operation,key_value,app_user_id)
        VALUES(''TradeInValuation'',''INSERT'',CONVERT(varchar(100),@valuation_id),@actor);
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,NULL,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@started,@actor,NULL,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_AcceptTradeIn
    @valuation_id int, @engine_no varchar(20), @colour varchar(30),
    @registration_city varchar(40), @asking_price decimal(14,2), @vehicle_id int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @now datetime2(3)=SYSUTCDATETIME(),@actor int,@employee int,@branch int,@variant int,
            @chassis varchar(17),@registration varchar(15),@mileage int,@year smallint,
            @grade char(1),@state varchar(8),@until date,@offer decimal(14,2),@error int;
    SET @vehicle_id=NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''procurement.create'',@actor OUTPUT,@employee OUTPUT;
        SELECT @branch=i.preferred_branch_id,@variant=v.variant_id,@chassis=v.chassis_no,
               @registration=v.registration_no,@mileage=v.mileage_km,@year=v.model_year,
               @grade=v.condition_grade,@state=v.status,@until=v.valid_until,@offer=v.offered_price
        FROM dbo.TradeInValuation v WITH (UPDLOCK,HOLDLOCK)
        JOIN dbo.Inquiry i ON i.inquiry_id=v.inquiry_id
        JOIN dbo.Branch b ON b.branch_id=i.preferred_branch_id AND b.is_active=1
        WHERE v.valuation_id=@valuation_id AND i.inquiry_type=''TradeIn'' AND i.status<>''Lost'';
        IF @branch IS NULL THROW 50014,''An eligible trade-in valuation is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''procurement.create'',@actor OUTPUT,@branch_id=@branch;
        IF @state<>''Offered'' OR @until<CONVERT(date,DATEADD(hour,5,@now))
            THROW 50015,''Only an unexpired offer can be accepted.'',1;
        IF @asking_price IS NULL OR @asking_price<=0 OR NULLIF(TRIM(@engine_no),'''') IS NULL
           OR NULLIF(TRIM(@colour),'''') IS NULL OR NULLIF(TRIM(@registration_city),'''') IS NULL
           OR NOT EXISTS (SELECT 1 FROM dbo.Variant WHERE variant_id=@variant AND is_active=1)
            THROW 50013,''Vehicle details and a positive asking price are required.'',1;

        EXEC dbo.usp_CheckExpenseBudget @branch,''Procurement'',@offer,@now;
        INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,condition,
               current_branch_id,purchase_cost,asking_price,received_at,status_changed_at)
        VALUES(@chassis,@engine_no,@variant,@colour,@year,''TradeIn'',@branch,@offer,@asking_price,
               CONVERT(date,DATEADD(hour,5,@now)),@now);
        SET @vehicle_id=SCOPE_IDENTITY();
        INSERT dbo.UsedVehicleDetail(vehicle_id,registration_no,registration_city,mileage_km,
               inspection_grade,inspected_on,inspected_by_employee_id)
        VALUES(@vehicle_id,@registration,@registration_city,@mileage,@grade,
               CONVERT(date,DATEADD(hour,5,@now)),@employee);
        UPDATE dbo.TradeInValuation SET status=''Accepted'',resulting_vehicle_id=@vehicle_id
        WHERE valuation_id=@valuation_id;
        INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,description,posted_by_user_id)
        VALUES(@branch,@now,''Procurement'',''TradeInPurchase'',''Out'',@offer,CONCAT(N''Trade-in valuation '',@valuation_id),@actor);
        INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
        VALUES(''TradeInValuation'',''UPDATE'',CONVERT(varchar(100),@valuation_id),N''{"status":"Offered"}'',
               (SELECT ''Accepted'' AS status,@vehicle_id AS vehicle_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),@actor);
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@now,@actor,NULL,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@now,@actor,NULL,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.usp_UpdateInquiryStatus
    @inquiry_id bigint, @status varchar(14), @lost_reason varchar(20)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @now datetime2(3)=SYSUTCDATETIME(),@actor int,@employee int,@role varchar(30),
            @branch int,@before varchar(14),@error int;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.usp_AuthorizeOrThrow ''inquiry.update'',@actor OUTPUT,@employee OUTPUT,@role=@role OUTPUT;
        SELECT @branch=preferred_branch_id,@before=status FROM dbo.Inquiry WITH (UPDLOCK,HOLDLOCK)
        WHERE inquiry_id=@inquiry_id AND inquiry_type<>''Service'';
        IF @branch IS NULL THROW 50014,''Sales inquiry is unavailable.'',1;
        EXEC dbo.usp_AuthorizeOrThrow ''inquiry.update'',@actor OUTPUT,@branch_id=@branch;
        IF @role=''SalesConsultant'' AND NOT EXISTS (
            SELECT 1 FROM dbo.ConsultantAssignment WITH (UPDLOCK,HOLDLOCK)
            WHERE inquiry_id=@inquiry_id AND consultant_id=@employee AND ended_at IS NULL
        ) THROW 50012,''The inquiry is outside your work queue.'',1;
        IF @status IS NULL OR @status NOT IN (''Negotiation'',''Lost'')
           OR (@status=''Lost'' AND @lost_reason IS NULL) OR (@status=''Negotiation'' AND @lost_reason IS NOT NULL)
             THROW 50013,''Supply a lost reason only when closing a lead as lost.'',1;
        IF NOT EXISTS (SELECT 1 FROM dbo.StatusTransition WHERE entity_name=''Inquiry'' AND from_status=@before AND to_status=@status)
             THROW 50026,''Invalid Inquiry status transition.'',1;
        IF EXISTS (SELECT 1 FROM dbo.TestDrive WITH (UPDLOCK,HOLDLOCK)
                   WHERE inquiry_id=@inquiry_id AND status=''InProgress'')
             THROW 50015,''Complete the active test drive before changing the inquiry status.'',1;
        IF @status=''Lost''
        BEGIN
            UPDATE dbo.TestDrive SET status=''Cancelled'' WHERE inquiry_id=@inquiry_id AND status=''Scheduled'';
        END;
        UPDATE dbo.Inquiry SET status=@status,lost_reason=@lost_reason,status_changed_at=@now WHERE inquiry_id=@inquiry_id;
        IF @status=''Lost''
            UPDATE dbo.ConsultantAssignment SET ended_at=@now,outcome=''Lost'' WHERE inquiry_id=@inquiry_id AND ended_at IS NULL;
        INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
        VALUES(''Inquiry'',''UPDATE'',CONVERT(varchar(100),@inquiry_id),
               (SELECT @before AS status FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
               (SELECT @status AS status,@lost_reason AS lost_reason FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),@actor);
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@now,@actor,NULL,NULL;
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @error=ERROR_NUMBER();
        IF XACT_STATE()<>0 ROLLBACK;
        EXEC dbo.usp_WriteTransactionOutcome @@PROCID,@now,@actor,NULL,@error;
        THROW;
    END CATCH;
END;';
    EXEC sys.sp_executesql N'GRANT EXECUTE ON dbo.usp_AcceptTradeIn TO db_role_admin,db_role_inventory;
GRANT EXECUTE ON dbo.usp_UpdateInquiryStatus TO db_role_admin,db_role_consultant;
GRANT EXECUTE ON dbo.usp_ReconcileJobPart TO db_role_admin,db_role_workshop;
GRANT EXECUTE ON dbo.usp_RecordTradeInValuation TO db_role_admin,db_role_consultant;
GRANT EXECUTE ON dbo.usp_ReceiveProcurement TO db_role_admin,db_role_inventory;
GRANT EXECUTE ON dbo.usp_AuthorizeOrThrow TO db_role_admin,db_role_consultant,db_role_workshop,db_role_inventory,db_role_finance;
GRANT EXECUTE ON dbo.usp_CreateInquiry TO db_role_admin,db_role_consultant,db_role_workshop;
GRANT EXECUTE ON dbo.usp_AssignConsultant TO db_role_admin;
GRANT EXECUTE ON dbo.usp_BookVehicle TO db_role_admin,db_role_consultant;
GRANT EXECUTE ON dbo.usp_RecordPayment TO db_role_admin,db_role_finance;
GRANT EXECUTE ON dbo.usp_DeliverVehicle TO db_role_admin,db_role_consultant;
GRANT EXECUTE ON dbo.usp_CancelBooking TO db_role_admin,db_role_consultant,db_role_finance;
GRANT EXECUTE ON dbo.usp_RequestDiscount TO db_role_admin,db_role_consultant;
GRANT EXECUTE ON dbo.usp_DecideApproval TO db_role_admin,db_role_finance,db_role_inventory;
GRANT EXECUTE ON dbo.usp_ExecuteApproval TO db_role_admin,db_role_finance,db_role_inventory;
GRANT EXECUTE ON dbo.usp_RequestTransfer TO db_role_admin,db_role_consultant,db_role_inventory;
GRANT EXECUTE ON dbo.usp_DispatchTransfer TO db_role_admin,db_role_inventory;
GRANT EXECUTE ON dbo.usp_ReceiveTransfer TO db_role_admin,db_role_inventory;
GRANT EXECUTE ON dbo.usp_OpenServiceJob TO db_role_admin,db_role_workshop;
GRANT EXECUTE ON dbo.usp_IssuePart TO db_role_admin,db_role_workshop;
GRANT EXECUTE ON dbo.usp_EscalateOverdueJobs TO db_role_admin,db_role_workshop;
GRANT EXECUTE ON dbo.usp_RefreshLeadPriority TO db_role_admin;
GRANT EXECUTE ON dbo.usp_RecordExpense TO db_role_admin,db_role_finance;';
    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    THROW;
END CATCH;
GO
