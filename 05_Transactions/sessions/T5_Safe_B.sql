USE ScmsDB;
GO
SET NOCOUNT ON;
DECLARE @actor int,@vehicle int,@inquiry bigint,@branch int,@price decimal(14,2),@booking int;
SELECT TOP(1) @actor=u.app_user_id FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
WHERE r.role_name='Administrator' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT @vehicle=v.vehicle_id,@price=m.list_price FROM dbo.Vehicle v WITH (READUNCOMMITTED) JOIN dbo.Variant m ON m.variant_id=v.variant_id
WHERE v.chassis_no='P6BOOKMANUAL';
SELECT @inquiry=inquiry_id,@branch=preferred_branch_id FROM dbo.Inquiry WITH (READUNCOMMITTED) WHERE notes=N'Phase 6 booking fixture MANUAL';
IF @vehicle IS NULL OR @inquiry IS NULL THROW 50024,'Run fixture setup first.',1;
EXEC sys.sp_set_session_context N'app_user_id',@actor;
WAITFOR DELAY '00:00:01';
DECLARE @began datetime2(3)=SYSUTCDATETIME();
BEGIN TRY
    EXEC dbo.usp_BookVehicle @inquiry,@vehicle,@branch,'BK-2026-P6MAN-B',@price;
    THROW 50024,'Second booking unexpectedly succeeded.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>50010 THROW;
    SELECT @@SPID AS booking_b_spid,ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS error_message,
           DATEDIFF(millisecond,@began,SYSUTCDATETIME()) AS attempt_ms;
END CATCH;
EXEC sys.sp_set_session_context N'app_user_id',NULL;
