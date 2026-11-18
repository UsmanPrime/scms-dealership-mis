USE ScmsDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @tag varchar(10)=COALESCE(TRY_CONVERT(varchar(10),SESSION_CONTEXT(N'phase6_fixture')),'MANUAL');
IF @tag LIKE '%[^A-Z0-9]%' OR LEN(@tag)=0 THROW 50024,'Invalid fixture tag.',1;
DECLARE @actor int,@consultant int,@branch int,@customer int,@variant int,@price decimal(14,2),
        @vehicle int,@inquiry bigint,@chassis varchar(17)=CONCAT('P6BOOK',@tag);
SELECT TOP(1) @actor=u.app_user_id FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
WHERE r.role_name='Administrator' AND u.is_active=1 ORDER BY u.app_user_id;
SELECT TOP(1) @consultant=s.employee_id,@branch=e.branch_id FROM dbo.SalesConsultant s
JOIN dbo.Employee e ON e.employee_id=s.employee_id JOIN dbo.Branch b ON b.branch_id=e.branch_id
WHERE e.is_active=1 AND b.is_active=1 AND b.branch_type='Showroom' ORDER BY s.employee_id;
SELECT TOP(1) @customer=customer_id FROM dbo.Customer WHERE cnic_hash IS NOT NULL ORDER BY customer_id;
SELECT TOP(1) @variant=variant_id,@price=list_price FROM dbo.Variant ORDER BY variant_id;
BEGIN TRAN;
IF EXISTS (SELECT 1 FROM dbo.Vehicle WHERE chassis_no=@chassis) THROW 50024,'Fixture already exists.',1;
INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
VALUES (@chassis,CONCAT('P6ENG',@tag),@variant,'White',2026,@branch,@price*0.8,CONVERT(date,SYSUTCDATETIME()));
SET @vehicle=SCOPE_IDENTITY();
INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel,status,notes)
VALUES (@customer,@branch,@variant,'Purchase','WalkIn','Contacted',CONCAT(N'Phase 6 booking fixture ',@tag));
SET @inquiry=SCOPE_IDENTITY();
INSERT dbo.ConsultantAssignment(inquiry_id,consultant_id,assigned_by_user_id) VALUES (@inquiry,@consultant,@actor);
COMMIT;
SELECT @actor AS actor,@vehicle AS vehicle,@inquiry AS inquiry,@branch AS branch,@price AS price,@chassis AS chassis;
