USE ScmsDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
DECLARE @vehicle int=(SELECT vehicle_id FROM dbo.Vehicle WHERE chassis_no='P6BOOKMANUAL');
IF NOT EXISTS(SELECT 1 FROM dbo.Booking WHERE vehicle_id=@vehicle AND status='Pending')
    THROW 50024,'A committed fixture booking is required.',1;
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode)
    SELECT 'BK-2026-P6MAN-C',inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode
    FROM dbo.Booking WHERE vehicle_id=@vehicle AND status='Pending';
    THROW 50024,'Filtered index unexpectedly allowed a duplicate.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF ERROR_NUMBER() NOT IN (2601,2627) OR ERROR_MESSAGE() NOT LIKE '%UX_Booking_ActiveVehicle%' THROW;
    SELECT ERROR_NUMBER() AS error_number,ERROR_MESSAGE() AS error_message;
END CATCH;
SELECT COUNT(*) AS active_bookings FROM dbo.Booking WHERE vehicle_id=@vehicle AND status IN ('Pending','Confirmed');
