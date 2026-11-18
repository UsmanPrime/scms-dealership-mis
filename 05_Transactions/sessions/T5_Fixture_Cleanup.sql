USE ScmsDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @tag varchar(10)=COALESCE(TRY_CONVERT(varchar(10),SESSION_CONTEXT(N'phase6_fixture')),'MANUAL');
DECLARE @vehicle int,@inquiry bigint;
SELECT @vehicle=vehicle_id FROM dbo.Vehicle WHERE chassis_no=CONCAT('P6BOOK',@tag) AND engine_no=CONCAT('P6ENG',@tag);
SELECT @inquiry=inquiry_id FROM dbo.Inquiry WHERE notes=CONCAT(N'Phase 6 booking fixture ',@tag);
BEGIN TRAN;
IF EXISTS(SELECT 1 FROM dbo.Booking WHERE (vehicle_id=@vehicle AND inquiry_id<>@inquiry)
                                     OR (inquiry_id=@inquiry AND vehicle_id<>@vehicle))
    THROW 50024,'Fixture has unexpected booking links.',1;
DELETE FROM dbo.Booking WHERE vehicle_id=@vehicle AND inquiry_id=@inquiry;
DELETE FROM dbo.InquiryStatusHistory WHERE inquiry_id=@inquiry;
DELETE FROM dbo.VehicleStatusHistory WHERE vehicle_id=@vehicle;
DELETE FROM dbo.ConsultantAssignment WHERE inquiry_id=@inquiry;
DELETE FROM dbo.Inquiry WHERE inquiry_id=@inquiry AND notes=CONCAT(N'Phase 6 booking fixture ',@tag);
DELETE FROM dbo.Vehicle WHERE vehicle_id=@vehicle AND chassis_no=CONCAT('P6BOOK',@tag);
COMMIT;
SELECT 'fixture removed' AS cleanup,@vehicle AS removed_vehicle,@inquiry AS removed_inquiry;
