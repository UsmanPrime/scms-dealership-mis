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

IF (SELECT value_in_use FROM sys.configurations WHERE name='nested triggers') <> 1
    THROW 50025,'Trigger deployment requires nested AFTER triggers.',1;
GO

-- Automatic stock recovery can occur in a maintenance session with no application user.
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id=OBJECT_ID(N'dbo.SystemAlert')
      AND name=N'CK_SystemAlert_conditional' AND definition LIKE '%acknowledged_by_user_id%LowStock%LowVehicleStock%'
)
BEGIN
    ALTER TABLE dbo.SystemAlert DROP CONSTRAINT CK_SystemAlert_conditional;
    ALTER TABLE dbo.SystemAlert WITH CHECK ADD CONSTRAINT CK_SystemAlert_conditional CHECK (
        (alert_type <> 'LowStock' OR item_id IS NOT NULL)
        AND (alert_type <> 'LowVehicleStock' OR variant_id IS NOT NULL)
        AND (alert_type NOT IN ('JobOverdue','JobEscalated') OR service_job_id IS NOT NULL)
        AND (alert_type <> 'LeadUnassigned' OR inquiry_id IS NOT NULL)
        AND ((acknowledged_at IS NULL AND acknowledged_by_user_id IS NULL)
             OR (acknowledged_at IS NOT NULL AND
                 (acknowledged_by_user_id IS NOT NULL OR alert_type IN ('LowStock','LowVehicleStock'))))
    );
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Vehicle_StatusGuard ON dbo.Vehicle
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
              WHERE t.entity_name='Vehicle' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid Vehicle status transition.',1;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.vehicle_id=i.vehicle_id
        WHERE i.status='Sold' AND d.status='Reserved'
          AND NOT EXISTS (SELECT 1 FROM dbo.Booking b WHERE b.vehicle_id=i.vehicle_id
                          AND b.status='Confirmed' AND b.fully_paid_at IS NOT NULL)
    )
        THROW 50026,'Selling a reserved vehicle requires a fully paid booking.',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));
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
    SELECT 'VehicleStatusChanged','Vehicle',i.vehicle_id,i.current_branch_id,
           (SELECT i.vehicle_id,i.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i LEFT JOIN deleted d ON d.vehicle_id=i.vehicle_id
    WHERE d.vehicle_id IS NULL OR i.status<>d.status;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Inquiry_StatusHistory ON dbo.Inquiry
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
              WHERE t.entity_name='Inquiry' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid Inquiry status transition.',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));
    DECLARE @now datetime2(3)=SYSUTCDATETIME();
    INSERT dbo.InquiryStatusHistory(inquiry_id,from_status,to_status,changed_at,changed_by_user_id)
    SELECT i.inquiry_id,d.status,i.status,
           CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END,@actor
    FROM inserted i LEFT JOIN deleted d ON d.inquiry_id=i.inquiry_id
    WHERE d.inquiry_id IS NULL OR i.status<>d.status;

    -- A newly contacted lead keeps its original contact time on later transitions.
    UPDATE q SET status_changed_at=CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END,
                 first_contact_at=CASE WHEN d.status='New' AND i.first_contact_at IS NULL
                                       THEN CASE WHEN i.status_changed_at=d.status_changed_at THEN @now ELSE i.status_changed_at END
                                       ELSE i.first_contact_at END
    FROM dbo.Inquiry q JOIN inserted i ON i.inquiry_id=q.inquiry_id
    JOIN deleted d ON d.inquiry_id=i.inquiry_id
    WHERE i.status<>d.status AND (i.status_changed_at=d.status_changed_at OR (d.status='New' AND i.first_contact_at IS NULL));

    UPDATE s SET availability_status='Busy',status_changed_at=SYSUTCDATETIME()
    FROM dbo.SalesConsultant s
    JOIN dbo.ConsultantAssignment a ON a.consultant_id=s.employee_id AND a.ended_at IS NULL
    JOIN inserted i ON i.inquiry_id=a.inquiry_id
    JOIN deleted d ON d.inquiry_id=i.inquiry_id
    WHERE i.status<>d.status AND i.status IN ('TestDrive','Negotiation')
      AND s.availability_status='Assigned';
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Vehicle_LowStockAlert ON dbo.Vehicle
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @levels TABLE(branch_id int,variant_id int,is_low bit,PRIMARY KEY(branch_id,variant_id));
    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));

    -- A branch change can affect both the old and new stock counts.
    ;WITH Changes AS (
        SELECT i.current_branch_id AS new_branch,i.variant_id AS new_variant,i.status AS new_status,
               d.current_branch_id AS old_branch,d.variant_id AS old_variant,d.status AS old_status
        FROM inserted i FULL JOIN deleted d ON d.vehicle_id=i.vehicle_id
        WHERE i.vehicle_id IS NULL OR d.vehicle_id IS NULL OR i.status<>d.status
           OR i.current_branch_id<>d.current_branch_id OR i.variant_id<>d.variant_id
    ),
    Affected AS (
        SELECT new_branch AS branch_id,new_variant AS variant_id FROM Changes WHERE new_status='Available'
        UNION
        SELECT old_branch,old_variant FROM Changes WHERE old_status='Available'
    )
    INSERT @levels
    SELECT x.branch_id,x.variant_id,CASE WHEN stock.available_count<m.min_branch_stock THEN 1 ELSE 0 END
    FROM Affected x
    JOIN dbo.Variant m ON m.variant_id=x.variant_id AND m.is_popular=1 AND m.min_branch_stock>0
    JOIN dbo.Branch b ON b.branch_id=x.branch_id AND b.branch_type='Showroom'
    CROSS APPLY (
        SELECT COUNT(*) AS available_count FROM dbo.Vehicle v
        WHERE v.current_branch_id=x.branch_id AND v.variant_id=x.variant_id AND v.status='Available'
    ) stock;

    UPDATE a SET acknowledged_at=SYSUTCDATETIME(),acknowledged_by_user_id=@actor
    FROM dbo.SystemAlert a JOIN @levels l ON l.branch_id=a.branch_id AND l.variant_id=a.variant_id
    WHERE l.is_low=0 AND a.alert_type='LowVehicleStock' AND a.acknowledged_at IS NULL;

    INSERT dbo.SystemAlert(alert_type,branch_id,variant_id,message)
    SELECT 'LowVehicleStock',l.branch_id,l.variant_id,N'Available vehicles are below the branch threshold.'
    FROM @levels l WHERE l.is_low=1 AND NOT EXISTS (
        SELECT 1 FROM dbo.SystemAlert a WITH (UPDLOCK,HOLDLOCK)
        WHERE a.branch_id=l.branch_id AND a.variant_id=l.variant_id
          AND a.alert_type='LowVehicleStock' AND a.acknowledged_at IS NULL
    );
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_SalesConsultant_StatusHistory ON dbo.SalesConsultant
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
              WHERE t.entity_name='SalesConsultant' AND t.from_status=COALESCE(d.availability_status,'(start)')
                AND t.to_status=i.availability_status
          )
    )
        THROW 50026,'Invalid SalesConsultant status transition.',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));
    INSERT dbo.ConsultantStatusHistory(consultant_id,from_status,to_status,changed_at,changed_by_user_id, reason)
    SELECT i.employee_id,d.availability_status,i.availability_status,i.status_changed_at,@actor, CASE WHEN i.availability_status='Busy' THEN
                CASE WHEN EXISTS (SELECT 1 FROM dbo.ConsultantAssignment a
                                  WHERE a.consultant_id=i.employee_id AND a.ended_at IS NULL
                                  GROUP BY a.consultant_id HAVING COUNT(*)>=i.max_open_leads)
                     THEN 'CapacityReached' ELSE 'TestDriveStarted' END
                WHEN i.availability_status='Completed' THEN 'LeadClosed'
                WHEN i.availability_status='Assigned' THEN
                     CASE WHEN d.availability_status='Busy' THEN 'LeadClosed' ELSE 'LeadAssigned' END
                ELSE 'ManualReset' END
    FROM inserted i LEFT JOIN deleted d ON d.employee_id=i.employee_id
    WHERE d.employee_id IS NULL OR i.availability_status<>d.availability_status;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_ConsultantAssignment_ConsultantStatus ON dbo.ConsultantAssignment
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
    UPDATE s SET availability_status='Assigned',status_changed_at=@now
    FROM dbo.SalesConsultant s JOIN @affected x ON x.consultant_id=s.employee_id
    WHERE s.availability_status IN ('Available','Completed')
      AND EXISTS (SELECT 1 FROM dbo.ConsultantAssignment a WHERE a.consultant_id=s.employee_id AND a.ended_at IS NULL);

    ;WITH Workload AS (
        SELECT x.consultant_id,COUNT(*) AS open_leads,MAX(a.assigned_at) AS latest,
               MAX(CASE WHEN q.status IN ('TestDrive','Negotiation') THEN 1 ELSE 0 END) AS has_busy_lead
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
    CROSS APPLY (VALUES (CASE WHEN w.open_leads IS NULL THEN 'Completed'
                              WHEN w.open_leads>=s.max_open_leads OR w.has_busy_lead=1 THEN 'Busy'
                              ELSE 'Assigned' END)) target(status)
    WHERE s.availability_status IN ('Assigned','Busy');
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Booking_ReserveVehicle ON dbo.Booking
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
              WHERE t.entity_name='Booking' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid Booking status transition.',1;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.booking_id=i.booking_id
        WHERE i.vehicle_id<>d.vehicle_id OR i.inquiry_id<>d.inquiry_id
    )
        THROW 50026,'A booking cannot change its vehicle or inquiry.',1;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN dbo.SalesConsultant s ON s.employee_id=i.consultant_id
        LEFT JOIN deleted d ON d.booking_id=i.booking_id
        WHERE i.status='Confirmed' AND i.discount_amount*100>i.agreed_price*s.discount_limit_pct
          AND (d.booking_id IS NULL OR d.status<>i.status OR d.discount_amount<>i.discount_amount
               OR d.agreed_price<>i.agreed_price OR d.consultant_id<>i.consultant_id)
          AND NOT EXISTS (SELECT 1 FROM dbo.ApprovalRequest a WHERE a.booking_id=i.booking_id
                          AND a.request_type='Discount' AND a.status='Executed' AND a.requested_amount=i.discount_amount)
    )
        THROW 50027,'Confirming this discount requires a matching executed approval.',1;

    DECLARE @now datetime2(3)=SYSUTCDATETIME();
    -- The unique active-vehicle index handles two active bookings in the same statement.
    IF EXISTS (
        SELECT 1 FROM inserted i LEFT JOIN deleted d ON d.booking_id=i.booking_id
        JOIN dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) ON v.vehicle_id=i.vehicle_id
        WHERE d.booking_id IS NULL AND v.status<>'Available'
    )
        THROW 50010,'Vehicle is already booked or unavailable.',1;

    UPDATE v SET status='Reserved',status_changed_at=@now
    FROM dbo.Vehicle v JOIN inserted i ON i.vehicle_id=v.vehicle_id
    LEFT JOIN deleted d ON d.booking_id=i.booking_id
    WHERE d.booking_id IS NULL;

    UPDATE q SET status='Negotiation',status_changed_at=@now
    FROM dbo.Inquiry q JOIN inserted i ON i.inquiry_id=q.inquiry_id
    JOIN deleted d ON d.booking_id=i.booking_id
    WHERE i.status='Cancelled' AND d.status<>'Cancelled' AND q.status='Booked';

    UPDATE v SET status='Available',status_changed_at=@now
    FROM dbo.Vehicle v JOIN inserted i ON i.vehicle_id=v.vehicle_id
    JOIN deleted d ON d.booking_id=i.booking_id
    WHERE i.status='Cancelled' AND d.status<>'Cancelled' AND v.status IN ('Reserved','Sold')
      AND NOT EXISTS (SELECT 1 FROM dbo.Booking b WHERE b.vehicle_id=v.vehicle_id AND b.status IN ('Pending','Confirmed'))
      AND NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer t WHERE t.vehicle_id=v.vehicle_id
                      AND t.status IN ('Requested','Approved','Dispatched'));
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Delivery_Propagate ON dbo.Delivery
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (
        SELECT 1 FROM inserted i JOIN dbo.Booking b ON b.booking_id=i.booking_id
        JOIN dbo.Vehicle v WITH (UPDLOCK,HOLDLOCK) ON v.vehicle_id=b.vehicle_id
        JOIN dbo.Inquiry q ON q.inquiry_id=b.inquiry_id
        WHERE b.status<>'Confirmed' OR b.fully_paid_at IS NULL OR v.status<>'Sold'
           OR v.current_branch_id<>b.branch_id OR q.status<>'Booked' OR i.documents_handed<>1
           OR EXISTS (SELECT 1 FROM dbo.ApprovalRequest a WHERE a.booking_id=b.booking_id
                      AND a.request_type='Refund' AND a.status IN ('Pending','Approved'))
           OR NOT EXISTS (
               SELECT 1 FROM dbo.Invoice f JOIN dbo.Payment p ON p.invoice_id=f.invoice_id
               WHERE f.booking_id=b.booking_id AND f.status='Paid'
               GROUP BY f.invoice_id
               HAVING SUM(CASE WHEN p.payment_type='Refund' THEN -p.amount ELSE p.amount END)
                      =b.agreed_price-b.discount_amount-b.trade_in_credit
           )
    )
        THROW 50028,'Delivery requires a booked inquiry and a settled booking at the selling branch.',1;

    UPDATE b SET status='Delivered'
    FROM dbo.Booking b JOIN inserted i ON i.booking_id=b.booking_id;

    UPDATE v SET status='Delivered',status_changed_at=i.delivered_at
    FROM dbo.Vehicle v JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id
    JOIN inserted i ON i.booking_id=b.booking_id;

    UPDATE q SET status='Delivered',status_changed_at=i.delivered_at,closed_at=i.delivered_at
    FROM dbo.Inquiry q JOIN dbo.Booking b ON b.inquiry_id=q.inquiry_id
    JOIN inserted i ON i.booking_id=b.booking_id;

    UPDATE a SET ended_at=i.delivered_at,outcome='Delivered'
    FROM dbo.ConsultantAssignment a
    JOIN dbo.Booking b ON b.inquiry_id=a.inquiry_id AND b.consultant_id=a.consultant_id
    JOIN inserted i ON i.booking_id=b.booking_id
    WHERE a.ended_at IS NULL;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_VehicleTransfer_StatusGuard ON dbo.VehicleTransfer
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
              WHERE t.entity_name='VehicleTransfer' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid VehicleTransfer status transition.',1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_ProcurementOrder_StatusGuard ON dbo.ProcurementOrder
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
              WHERE t.entity_name='ProcurementOrder' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid ProcurementOrder status transition.',1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_TestDrive_StatusGuard ON dbo.TestDrive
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
              WHERE t.entity_name='TestDrive' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid TestDrive status transition.',1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_ServiceJob_BayStatus ON dbo.ServiceJob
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
              WHERE t.entity_name='ServiceJob' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid ServiceJob status transition.',1;

    DECLARE @entered TABLE(workshop_id int,bay_no tinyint,PRIMARY KEY(workshop_id,bay_no));
    INSERT @entered
    SELECT i.workshop_id,i.bay_no FROM inserted i
    WHERE i.status IN ('InProgress','WaitingParts')
    EXCEPT
    SELECT d.workshop_id,d.bay_no FROM deleted d
    WHERE d.status IN ('InProgress','WaitingParts');

    IF EXISTS (
        SELECT 1 FROM @entered e JOIN dbo.ServiceBay b WITH (UPDLOCK,HOLDLOCK)
          ON b.workshop_id=e.workshop_id AND b.bay_no=e.bay_no
        WHERE b.bay_status<>'Free'
    )
        THROW 50029,'The service bay is not free.',1;

    UPDATE b SET bay_status='Occupied'
    FROM dbo.ServiceBay b JOIN @entered e ON b.workshop_id=e.workshop_id AND b.bay_no=e.bay_no;

    UPDATE b SET bay_status='Free'
    FROM dbo.ServiceBay b
    JOIN (SELECT DISTINCT workshop_id,bay_no FROM deleted WHERE status IN ('InProgress','WaitingParts')) d
      ON b.workshop_id=d.workshop_id AND b.bay_no=d.bay_no
    WHERE b.bay_status='Occupied'
      AND NOT EXISTS (SELECT 1 FROM dbo.ServiceJob j WHERE j.workshop_id=b.workshop_id AND j.bay_no=b.bay_no
                      AND j.status IN ('InProgress','WaitingParts'));
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_ServiceBay_Outbox ON dbo.ServiceBay
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT 'BayStatusChanged','ServiceBay',CONVERT(bigint,w.workshop_id)*100+COALESCE(i.bay_no,d.bay_no),w.branch_id,
           (SELECT w.workshop_id,COALESCE(i.bay_no,d.bay_no) AS bay_no,i.bay_status,CASE WHEN i.bay_no IS NULL THEN 'DELETE' ELSE 'UPSERT' END AS operation FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i FULL JOIN deleted d ON d.workshop_id=i.workshop_id AND d.bay_no=i.bay_no
    JOIN dbo.Workshop w ON w.workshop_id=COALESCE(i.workshop_id,d.workshop_id)
    WHERE i.bay_no IS NULL OR d.bay_no IS NULL OR i.bay_status<>d.bay_status;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_ApprovalRequest_History ON dbo.ApprovalRequest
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
              WHERE t.entity_name='ApprovalRequest' AND t.from_status=COALESCE(d.status,'(start)')
                AND t.to_status=i.status
          )
    )
        THROW 50026,'Invalid ApprovalRequest status transition.',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));
    DECLARE @comment nvarchar(500)=TRY_CONVERT(nvarchar(500),SESSION_CONTEXT(N'scms_approval_comment'));
    IF EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.approval_request_id=i.approval_request_id
        JOIN dbo.AppUser requester ON requester.app_user_id=i.requested_by_user_id
        LEFT JOIN dbo.AppUser decider ON decider.app_user_id=@actor AND decider.is_active=1
        WHERE i.status<>d.status AND i.status IN ('Approved','Rejected')
          AND (decider.app_user_id IS NULL OR decider.employee_id=requester.employee_id OR @actor=i.requested_by_user_id)
    )
        THROW 50019,'The requester and decision maker must be different employees.',1;

    IF NULLIF(TRIM(@comment),N'') IS NULL AND EXISTS (
        SELECT 1 FROM inserted i JOIN deleted d ON d.approval_request_id=i.approval_request_id
        WHERE i.status='Rejected' AND d.status<>i.status
    )
        THROW 50013,'A reason for rejection is required.',1;

    INSERT dbo.ApprovalAction(approval_request_id,action,acted_by_user_id,acted_at,comment)
    SELECT i.approval_request_id,CASE WHEN d.approval_request_id IS NULL THEN 'Submitted' ELSE i.status END,
           @actor,COALESCE(CASE i.status WHEN 'Pending' THEN i.requested_at WHEN 'Executed' THEN i.executed_at
                        WHEN 'Approved' THEN i.decided_at WHEN 'Rejected' THEN i.decided_at END,SYSUTCDATETIME()),
           CASE WHEN i.status IN ('Approved','Rejected') THEN @comment END
    FROM inserted i LEFT JOIN deleted d ON d.approval_request_id=i.approval_request_id
    WHERE d.approval_request_id IS NULL OR i.status<>d.status;

    INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
    SELECT 'ApprovalRequest','DECISION',CONVERT(varchar(100),i.approval_request_id),
           (SELECT d.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
           (SELECT i.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),@actor
    FROM inserted i JOIN deleted d ON d.approval_request_id=i.approval_request_id
    WHERE i.status<>d.status AND i.status IN ('Approved','Rejected');

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT 'ApprovalChanged','ApprovalRequest',i.approval_request_id,i.branch_id,
           (SELECT i.approval_request_id,i.request_type,i.status FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i LEFT JOIN deleted d ON d.approval_request_id=i.approval_request_id
    WHERE d.approval_request_id IS NULL OR i.status<>d.status;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_StockMovement_Apply ON dbo.StockMovement
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50035,'Stock movements are append only. Enter an adjustment.',1;

    DECLARE @movement TABLE(branch_id int,item_id int,delta bigint,moved_at datetime2(3),
                            reserved_delta bigint,
                            PRIMARY KEY(branch_id,item_id));

    INSERT @movement
    SELECT branch_id,item_id,SUM(CASE WHEN movement_type IN ('Sale','Issue','TransferOut')
                                      THEN -CONVERT(bigint,quantity)
                                      WHEN movement_type IN ('Reserve','Release') THEN 0
                                      ELSE CONVERT(bigint,quantity) END),MAX(moved_at),
           SUM(CASE movement_type WHEN 'Reserve' THEN CONVERT(bigint,quantity)
                                  WHEN 'Release' THEN -CONVERT(bigint,quantity) ELSE 0 END)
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
        THROW 50030,'Movement would make available stock negative or exceed the stock limit.',1;

    UPDATE s SET qty_on_hand=s.qty_on_hand+m.delta,qty_reserved=s.qty_reserved+m.reserved_delta,
                 last_movement_at=GREATEST(s.last_movement_at,m.moved_at)
    FROM dbo.BranchStock s JOIN @movement m ON m.branch_id=s.branch_id AND m.item_id=s.item_id
    WHERE m.delta<>0 OR m.reserved_delta<>0 OR s.last_movement_at IS NULL OR m.moved_at>s.last_movement_at;

    INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,qty_reserved,reorder_level,last_movement_at)
    SELECT m.branch_id,m.item_id,m.delta,m.reserved_delta,i.default_reorder_level,m.moved_at
    FROM @movement m JOIN dbo.InventoryItem i ON i.item_id=m.item_id
    WHERE NOT EXISTS (SELECT 1 FROM dbo.BranchStock s WHERE s.branch_id=m.branch_id AND s.item_id=m.item_id);
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_BranchStock_AlertAndOutbox ON dbo.BranchStock
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));

    -- The balance CHECK constraints run before this AFTER trigger.
    UPDATE a SET acknowledged_at=SYSUTCDATETIME(),acknowledged_by_user_id=@actor
    FROM dbo.SystemAlert a
    LEFT JOIN inserted i ON i.branch_id=a.branch_id AND i.item_id=a.item_id
    JOIN deleted d ON d.branch_id=a.branch_id AND d.item_id=a.item_id
    WHERE a.alert_type='LowStock' AND a.acknowledged_at IS NULL
      AND (i.item_id IS NULL OR (
          i.qty_on_hand-i.qty_reserved>i.reorder_level
          AND (i.qty_on_hand<>d.qty_on_hand OR i.qty_reserved<>d.qty_reserved OR i.reorder_level<>d.reorder_level)
      ));

    UPDATE a SET severity=CASE WHEN i.qty_on_hand=i.qty_reserved OR p.is_popular=1 THEN 'Critical' ELSE 'Warning' END
    FROM dbo.SystemAlert a JOIN inserted i ON i.branch_id=a.branch_id AND i.item_id=a.item_id
    JOIN dbo.InventoryItem p ON p.item_id=i.item_id
    LEFT JOIN deleted d ON d.branch_id=i.branch_id AND d.item_id=i.item_id
    WHERE a.alert_type='LowStock' AND a.acknowledged_at IS NULL
      AND i.qty_on_hand-i.qty_reserved<=i.reorder_level
      AND (d.item_id IS NULL OR i.qty_on_hand<>d.qty_on_hand OR i.qty_reserved<>d.qty_reserved
           OR i.reorder_level<>d.reorder_level)
      AND a.severity<>CASE WHEN i.qty_on_hand=i.qty_reserved OR p.is_popular=1 THEN 'Critical' ELSE 'Warning' END;

    INSERT dbo.SystemAlert(alert_type,severity,branch_id,item_id,message)
    SELECT 'LowStock',CASE WHEN i.qty_on_hand=i.qty_reserved OR p.is_popular=1 THEN 'Critical' ELSE 'Warning' END,
           i.branch_id,i.item_id,N'Available stock is at or below the reorder level.'
    FROM inserted i JOIN dbo.InventoryItem p ON p.item_id=i.item_id
    LEFT JOIN deleted d ON d.branch_id=i.branch_id AND d.item_id=i.item_id
    WHERE i.qty_on_hand-i.qty_reserved<=i.reorder_level
      AND (d.item_id IS NULL OR i.qty_on_hand<>d.qty_on_hand OR i.qty_reserved<>d.qty_reserved
           OR i.reorder_level<>d.reorder_level)
      AND NOT EXISTS (SELECT 1 FROM dbo.SystemAlert a WHERE a.branch_id=i.branch_id AND a.item_id=i.item_id
                      AND a.alert_type='LowStock' AND a.acknowledged_at IS NULL);

    INSERT dbo.EventOutbox(event_type,aggregate_type,aggregate_id,branch_id,payload)
    SELECT 'StockChanged','BranchStock',COALESCE(i.item_id,d.item_id),COALESCE(i.branch_id,d.branch_id),
           (SELECT COALESCE(i.item_id,d.item_id) AS item_id,i.qty_on_hand,i.qty_reserved,i.reorder_level,
                   CASE WHEN i.item_id IS NULL THEN 'DELETE' ELSE 'UPSERT' END AS operation FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i FULL JOIN deleted d ON d.branch_id=i.branch_id AND d.item_id=i.item_id
    WHERE i.item_id IS NULL OR d.item_id IS NULL OR i.qty_on_hand<>d.qty_on_hand
       OR i.qty_reserved<>d.qty_reserved OR i.reorder_level<>d.reorder_level;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Payment_PostLedger ON dbo.Payment
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));

    -- A posted payment and its ledger amount must agree. Metadata edits remain auditable.
    IF EXISTS (
        SELECT 1 FROM deleted d JOIN dbo.FinancialTransaction f ON f.payment_id=d.payment_id
        LEFT JOIN inserted i ON i.payment_id=d.payment_id
        WHERE i.payment_id IS NULL OR i.amount<>d.amount OR i.invoice_id<>d.invoice_id
           OR i.payment_type<>d.payment_type OR i.paid_at<>d.paid_at
           OR ISNULL(i.approval_request_id,0)<>ISNULL(d.approval_request_id,0)
    )
        THROW 50031,'Posted payment values are fixed. Use a refund or a reversing entry.',1;

    IF EXISTS (
        SELECT 1 FROM (SELECT invoice_id FROM inserted UNION SELECT invoice_id FROM deleted) touched
        JOIN dbo.Invoice f WITH (UPDLOCK,HOLDLOCK) ON f.invoice_id=touched.invoice_id
        JOIN dbo.Payment p ON p.invoice_id=f.invoice_id
        GROUP BY f.invoice_id
        HAVING SUM(CASE WHEN p.payment_type='Refund' THEN -p.amount ELSE p.amount END)<0
    )
        THROW 50032,'Refunds cannot exceed the amount paid on the invoice.',1;

    INSERT dbo.FinancialTransaction(branch_id,category,sub_category,direction,amount,payment_id,
                                    service_job_id,description,posted_by_user_id,txn_at)
    SELECT f.branch_id,CASE WHEN i.payment_type='Refund' THEN 'Refund' ELSE 'Sale' END,
           CASE i.payment_type WHEN 'Refund' THEN 'BookingRefund' WHEN 'Advance' THEN 'BookingAdvance'
                WHEN 'ServiceBill' THEN 'ServiceBilling' ELSE 'VehicleSale' END,
           CASE WHEN i.payment_type='Refund' THEN 'Out' ELSE 'In' END,i.amount,i.payment_id,
           f.service_job_id,CASE WHEN i.payment_type='Refund' THEN N'Approved booking refund.' ELSE N'Payment received.' END,
           @actor,i.paid_at
    FROM inserted i JOIN dbo.Invoice f ON f.invoice_id=i.invoice_id
    LEFT JOIN deleted d ON d.payment_id=i.payment_id
    WHERE d.payment_id IS NULL;

    -- Lease ciphertext, hashes and instrument references are deliberately excluded.
    INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
    SELECT 'Payment',CASE WHEN d.payment_id IS NULL THEN 'INSERT' WHEN i.payment_id IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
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
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_Invoice_Audit ON dbo.Invoice
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));
    INSERT dbo.AuditLog(table_name,operation,key_value,old_values,new_values,app_user_id)
    SELECT 'Invoice',CASE WHEN d.invoice_id IS NULL THEN 'INSERT' WHEN i.invoice_id IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
           CONVERT(varchar(100),COALESCE(i.invoice_id,d.invoice_id)),
           CASE WHEN d.invoice_id IS NOT NULL THEN
                (SELECT d.invoice_no,d.booking_id,d.service_job_id,d.branch_id,d.issued_by_user_id,d.issued_at,d.tax_amount,d.total_amount,d.status FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER) END,
           CASE WHEN i.invoice_id IS NOT NULL THEN
                (SELECT i.invoice_no,i.booking_id,i.service_job_id,i.branch_id,i.issued_by_user_id,i.issued_at,i.tax_amount,i.total_amount,i.status FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER) END,@actor
    FROM inserted i FULL JOIN deleted d ON d.invoice_id=i.invoice_id
    WHERE i.invoice_id IS NULL OR d.invoice_id IS NULL
       OR EXISTS (SELECT i.invoice_no,i.booking_id,i.service_job_id,i.branch_id,i.issued_by_user_id,i.issued_at,i.tax_amount,i.total_amount,i.status
                  EXCEPT SELECT d.invoice_no,d.booking_id,d.service_job_id,d.branch_id,d.issued_by_user_id,d.issued_at,d.tax_amount,d.total_amount,d.status);
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_FinancialTransaction_Audit ON dbo.FinancialTransaction
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50033,'The financial ledger is append only.',1;

    DECLARE @actor int=TRY_CONVERT(int,SESSION_CONTEXT(N'app_user_id'));
    INSERT dbo.AuditLog(table_name,operation,key_value,new_values,app_user_id)
    SELECT 'FinancialTransaction','INSERT',CONVERT(varchar(100),i.txn_id),
           (SELECT i.branch_id,i.txn_at,i.category,i.sub_category,i.direction,i.amount,i.payment_id,
                   i.procurement_order_id,i.service_job_id,i.transfer_id,i.employee_id,i.reverses_txn_id,
                   i.posted_by_user_id FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER),@actor
    FROM inserted i;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_FinancialTransaction_BudgetGuard ON dbo.FinancialTransaction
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
           CASE WHEN i.category='Procurement' THEN 'Procurement' ELSE i.sub_category END
    FROM inserted i WHERE i.category IN ('Expense','Procurement');
    IF NOT EXISTS (SELECT 1 FROM @affected) RETURN;

    -- Serialize on the same monthly budget rows used by the expense procedures.
    IF EXISTS (
        SELECT 1 FROM @affected x LEFT JOIN dbo.BranchBudget b WITH (UPDLOCK,HOLDLOCK)
          ON b.branch_id=x.branch_id AND b.budget_month=x.budget_month AND b.budget_category=x.budget_category
        WHERE b.budget_id IS NULL
    )
        THROW 50021,'The monthly budget is missing or insufficient.',1;

    INSERT @totals
    SELECT x.branch_id,x.budget_month,x.budget_category,b.amount,
           SUM(CASE f.direction WHEN 'Out' THEN f.amount ELSE -f.amount END),
           SUM(CASE WHEN i.txn_id IS NOT NULL AND f.direction='Out' AND a.approval_request_id IS NULL
                    THEN f.amount ELSE 0 END),
           SUM(CASE WHEN i.txn_id IS NOT NULL AND f.direction='Out' AND a.approval_request_id IS NOT NULL
                    THEN f.amount ELSE 0 END)
    FROM @affected x
    JOIN dbo.BranchBudget b ON b.branch_id=x.branch_id AND b.budget_month=x.budget_month AND b.budget_category=x.budget_category
    JOIN dbo.FinancialTransaction f ON f.branch_id=x.branch_id
         AND ((x.budget_category='Procurement' AND f.category='Procurement')
              OR (f.category='Expense' AND f.sub_category=x.budget_category))
         AND f.txn_at>=DATEADD(hour,-5,CONVERT(datetime2(3),x.budget_month))
         AND f.txn_at<DATEADD(hour,-5,CONVERT(datetime2(3),DATEADD(month,1,x.budget_month)))
    LEFT JOIN inserted i ON i.txn_id=f.txn_id
    LEFT JOIN dbo.ApprovalRequest a ON a.procurement_order_id=f.procurement_order_id
         AND a.branch_id=f.branch_id AND f.category='Procurement'
         AND a.request_type='Procurement' AND a.status='Executed'
    GROUP BY x.branch_id,x.budget_month,x.budget_category,b.amount;

    IF EXISTS (
        SELECT 1 FROM @totals t
        WHERE t.unapproved_spend>0 AND t.spent-t.approved_spend>t.budget
    )
        THROW 50021,'The monthly budget is missing or insufficient.',1;

    INSERT dbo.SystemAlert(alert_type,severity,branch_id,message)
    SELECT CASE WHEN t.spent>t.budget THEN 'BudgetExceeded' ELSE 'BudgetWarning' END,
           CASE WHEN t.spent>t.budget THEN 'Critical' ELSE 'Warning' END,t.branch_id,
           CONCAT(N'Monthly budget ',t.budget_category,N' ',CONVERT(char(7),t.budget_month,120))
    FROM @totals t
    WHERE t.spent>=t.budget*0.9
      AND NOT EXISTS (
          SELECT 1 FROM dbo.SystemAlert a
          WHERE a.branch_id=t.branch_id AND a.acknowledged_at IS NULL
            AND a.alert_type=CASE WHEN t.spent>t.budget THEN 'BudgetExceeded' ELSE 'BudgetWarning' END
            AND a.message=CONCAT(N'Monthly budget ',t.budget_category,N' ',CONVERT(char(7),t.budget_month,120))
      );
END;
GO
