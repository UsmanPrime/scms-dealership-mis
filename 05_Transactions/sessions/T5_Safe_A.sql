USE ScmsDB;
GO
SET NOCOUNT ON;
DECLARE @actor int,@vehicle int,@inquiry bigint,@branch int,@price decimal(14,2),@booking int;
SELECT TOP(1) @actor=u.app_user_id FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
WHERE r.role_name='Administrator' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT @vehicle=v.vehicle_id,@price=m.list_price FROM dbo.Vehicle v JOIN dbo.Variant m ON m.variant_id=v.variant_id
WHERE v.chassis_no='P6BOOKMANUAL';
SELECT @inquiry=inquiry_id,@branch=preferred_branch_id FROM dbo.Inquiry WHERE notes=N'Phase 6 booking fixture MANUAL';
IF @vehicle IS NULL OR @inquiry IS NULL THROW 50024,'Run fixture setup first.',1;
EXEC sys.sp_set_session_context N'app_user_id',@actor;
SET XACT_ABORT ON;
BEGIN TRAN;
EXEC dbo.usp_BookVehicle @inquiry,@vehicle,@branch,'BK-2026-P6MAN-A',@price,@booking_id=@booking OUTPUT;
SELECT @@SPID AS booking_a_spid,@booking AS uncommitted_booking;
WAITFOR DELAY '00:00:05';
SELECT r.session_id,r.blocking_session_id,r.wait_type,r.wait_time AS wait_ms
FROM sys.dm_exec_requests r WHERE r.blocking_session_id=@@SPID;
IF NOT EXISTS(SELECT 1 FROM sys.dm_exec_requests WHERE blocking_session_id=@@SPID AND wait_type LIKE 'LCK%')
    THROW 50024,'Window B did not wait on Window A.',1;
SELECT l.request_session_id,OBJECT_NAME(p.object_id,l.resource_database_id) AS resource_table,
       l.resource_type,l.request_mode,l.request_status
FROM sys.dm_tran_locks l LEFT JOIN sys.partitions p ON p.hobt_id=l.resource_associated_entity_id
WHERE l.resource_database_id=DB_ID() AND (l.request_session_id=@@SPID OR l.request_session_id IN
      (SELECT session_id FROM sys.dm_exec_requests WHERE blocking_session_id=@@SPID))
  AND (p.object_id=OBJECT_ID('dbo.Vehicle') OR l.request_status='WAIT');
COMMIT;
SELECT v.status,COUNT(b.booking_id) AS active_bookings FROM dbo.Vehicle v
LEFT JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id AND b.status IN ('Pending','Confirmed')
WHERE v.vehicle_id=@vehicle GROUP BY v.status;
EXEC sys.sp_set_session_context N'app_user_id',NULL;
