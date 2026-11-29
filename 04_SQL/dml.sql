-- Sample data
USE ScmsDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
IF CONVERT(int,SERVERPROPERTY('ProductMajorVersion'))<>16
    THROW 50004,'Data generation requires SQL Server 2022.',1;

DECLARE @lock int;
EXEC @lock=sys.sp_getapplock @Resource='SCMS Phase 4',@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=10000;
IF @lock<0 THROW 50005,'Could not acquire the data-generation lock.',1;

BEGIN TRY
BEGIN TRAN;
IF NOT EXISTS (SELECT 1 FROM dbo.Booking WHERE booking_no='BK-2026-DEMO01')
BEGIN
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
DECLARE @asof datetime2(0)='20261118', @start datetime2(0)='20261001 12:00';

INSERT dbo.Branch(branch_code,name,street,city,opened_on,created_at)
SELECT x.code,CONCAT('SCMS ',x.city,' ',x.street),x.street,x.city,'20200101','20200101'
FROM (VALUES ('ISB-02','I-9','Islamabad'),('RWP-02','Chaklala','Rawalpindi'),
 ('LHR-02','Gulberg','Lahore'),('LHR-03','Johar Town','Lahore'),
 ('KHI-01','Shahrah-e-Faisal','Karachi'),('KHI-02','Clifton','Karachi'),
 ('PSH-01','University Road','Peshawar'),('MUL-01','Bosan Road','Multan'),
 ('FSD-01','Canal Road','Faisalabad')) x(code,street,city)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Branch b WHERE b.branch_code=x.code);

INSERT dbo.Workshop(branch_id,name)
SELECT b.branch_id,CONCAT(b.name,' Workshop') FROM dbo.Branch b
WHERE b.branch_code IN ('ISB-02','RWP-02','LHR-02','LHR-03','KHI-01','KHI-02','PSH-01','MUL-01','FSD-01')
AND NOT EXISTS (SELECT 1 FROM dbo.Workshop w WHERE w.branch_id=b.branch_id);
INSERT dbo.ServiceBay(workshop_id,bay_no,bay_type)
SELECT w.workshop_id,x.n,x.kind FROM dbo.Workshop w CROSS JOIN (VALUES (1,'General'),(2,'Lift'),(3,'Diagnostics')) x(n,kind)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ServiceBay b WHERE b.workshop_id=w.workshop_id AND b.bay_no=x.n);

INSERT dbo.Make(name,country_of_origin,local_assembler)
SELECT x.* FROM (VALUES ('Hyundai','South Korea','Hyundai Nishat'),('KIA','South Korea','Lucky Motor'),
 ('Changan','China','Master Changan'),('MG','United Kingdom','MG JW'),('Haval','China','Sazgar')) x(make_name,country,assembler)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Make m WHERE m.name=x.make_name);

DECLARE @catalog TABLE(make_name varchar(40),model_name varchar(40),body_type varchar(10),variant_name varchar(60),
 cc smallint,fuel varchar(8),transmission varchar(9),price decimal(14,2),popular bit);
INSERT @catalog VALUES
 ('Toyota','Yaris','Sedan','ATIV CVT',1329,'Petrol','CVT',4750000,1),
 ('Toyota','Fortuner','SUV','Legender',2755,'Diesel','Automatic',19000000,0),
 ('Toyota','Hilux','Pickup','Revo V',2755,'Diesel','Automatic',13500000,0),
 ('Honda','Civic','Sedan','Oriel',1498,'Petrol','CVT',8700000,1),
 ('Honda','HR-V','Crossover','VTi-S',1498,'Petrol','CVT',8000000,0),
 ('Suzuki','Alto','Hatchback','VXR',658,'Petrol','Manual',2850000,1),
 ('Suzuki','Cultus','Hatchback','VXL',998,'Petrol','Manual',4100000,1),
 ('Hyundai','Tucson','SUV','GLS Sport',1999,'Petrol','Automatic',8750000,0),
 ('Hyundai','Elantra','Sedan','GLS',1999,'Petrol','Automatic',6900000,0),
 ('KIA','Sportage','SUV','FWD',1999,'Petrol','Automatic',8700000,0),
 ('KIA','Picanto','Hatchback','Automatic',998,'Petrol','Automatic',3900000,0),
 ('Changan','Alsvin','Sedan','Lumiere DCT',1480,'Petrol','DCT',4600000,0),
 ('MG','HS','SUV','Essence',1490,'Petrol','DCT',8300000,0),
 ('Haval','H6','SUV','HEV',1497,'Hybrid','Automatic',11800000,0);
INSERT dbo.VehicleModel(make_id,model_name,body_type,segment)
SELECT m.make_id,c.model_name,c.body_type,CASE WHEN c.body_type='Pickup' THEN 'Commercial' ELSE 'Passenger' END
FROM @catalog c JOIN dbo.Make m ON m.name=c.make_name
WHERE NOT EXISTS (SELECT 1 FROM dbo.VehicleModel x WHERE x.make_id=m.make_id AND x.model_name=c.model_name);
INSERT dbo.Variant(model_id,variant_name,engine_cc,fuel_type,transmission,list_price,is_popular)
SELECT x.model_id,c.variant_name,c.cc,c.fuel,c.transmission,c.price,c.popular
FROM @catalog c JOIN dbo.Make m ON m.name=c.make_name
JOIN dbo.VehicleModel x ON x.make_id=m.make_id AND x.model_name=c.model_name
WHERE NOT EXISTS (SELECT 1 FROM dbo.Variant v WHERE v.model_id=x.model_id AND v.variant_name=c.variant_name);

DECLARE @staff TABLE(n int PRIMARY KEY,branch_code varchar(6),first_name nvarchar(50),last_name nvarchar(50),job varchar(20));
INSERT @staff VALUES
 (1,'ISB-01',N'Sana',N'Qureshi','Administrator'),(2,'ISB-01',N'Bilal',N'Khan','SalesConsultant'),
 (3,'ISB-01',N'Nida',N'Farooq','WorkshopManager'),(4,'ISB-01',N'Adeel',N'Malik','InventoryManager'),
 (5,'ISB-01',N'Mariam',N'Shah','FinanceOfficer'),(6,'LHR-01',N'Zain',N'Raza','SalesConsultant'),
 (7,'KHI-01',N'Ayesha',N'Memon','SalesConsultant'),(8,'RWP-01',N'Faizan',N'Abbasi','SalesConsultant'),
 (9,'ISB-02',N'Julia',N'Masih','SalesConsultant'),(10,'RWP-02',N'Saad',N'Kiani','SalesConsultant'),
 (11,'LHR-02',N'Rida',N'Sheikh','SalesConsultant'),(12,'LHR-03',N'Hassan',N'Butt','SalesConsultant'),
 (13,'KHI-02',N'Anum',N'Siddiqui','SalesConsultant'),(14,'PSH-01',N'Usman',N'Yusufzai','SalesConsultant'),
 (15,'MUL-01',N'Zoya',N'Gillani','SalesConsultant'),(16,'FSD-01',N'Ali',N'Warraich','SalesConsultant'),
 (17,'PSH-01',N'Iqra',N'Javed','WorkshopManager'),(18,'LHR-01',N'Waqar',N'Awan','FinanceOfficer'),
 (19,'FSD-01',N'Hira',N'Riaz','Technician'),(20,'KHI-01',N'Asad',N'Soomro','ServiceAdvisor');
DECLARE @people TABLE(n int PRIMARY KEY,first_name nvarchar(50),last_name nvarchar(50),city varchar(40));
INSERT @people VALUES
 (1,N'Hamza',N'Siddiqui','Rawalpindi'),(2,N'Noor',N'Fatima','Lahore'),(3,N'Ahmed',N'Memon','Karachi'),
 (4,N'Amina',N'Khan','Peshawar'),(5,N'Umar',N'Sheikh','Rawalpindi'),(6,N'Alina',N'Masih','Islamabad'),
 (7,N'Ahsan',N'Ali','Multan'),(8,N'Mehreen',N'Raza','Faisalabad'),(9,N'Ali',N'Qureshi','Karachi'),
 (10,N'Hiba',N'Shah','Lahore'),(11,N'Sameer',N'Akram','Lahore'),(12,N'Nimra',N'Khalid','Karachi'),
 (13,N'Muneeb',N'Kiani','Rawalpindi'),(14,N'Sara',N'Gillani','Multan'),(15,N'Rehan',N'Khan','Peshawar'),
 (16,N'Rabia',N'Gill','Faisalabad'),(17,N'Asim',N'Naeem','Islamabad'),(18,N'Sadia',N'Rauf','Rawalpindi'),
 (19,N'Talha',N'Anwar','Karachi'),(20,N'Zara',N'Bukhari','Lahore'),(21,N'Furqan',N'Aziz','Islamabad'),
 (22,N'Fatima',N'Javed','Lahore'),(23,N'Imran',N'Baig','Karachi'),(24,N'Maham',N'Aslam','Multan');

DECLARE @ids TABLE(group_code char(1),n int,cnic nvarchar(15),phone nvarchar(12),PRIMARY KEY(group_code,n));
INSERT @ids
SELECT g,n,CONCAT(prefix,'-',RIGHT(CONCAT('0000000',n),7),'-',n%10),CONCAT(phone_prefix,'-',RIGHT(CONCAT('0000000',n),7))
FROM (SELECT 'E' g,n,'90001' prefix,'0300' phone_prefix FROM @staff
      UNION ALL SELECT 'C',n,'90002','0310' FROM @people) x;
IF EXISTS (SELECT 1 FROM @ids WHERE dbo.fn_MaskCnic(cnic)='[masked]' OR dbo.fn_MaskPhone(phone)='[masked]')
    THROW 50006,'Invalid synthetic identifier.',1;

INSERT dbo.Employee(employee_no,first_name,last_name,cnic_enc,cnic_hash,phone_enc,email,job_title,branch_id,hire_date,monthly_salary)
SELECT CONCAT('EMP-',RIGHT(CONCAT('00000',s.n),5)),s.first_name,s.last_name,dbo.fn_EncryptText(i.cnic),dbo.fn_HashText(i.cnic),
 dbo.fn_EncryptText(i.phone),CONCAT('staff',s.n,'@scms.example'),s.job,b.branch_id,'20240401',65000+3500*s.n
FROM @staff s JOIN @ids i ON i.group_code='E' AND i.n=s.n JOIN dbo.Branch b ON b.branch_code=s.branch_code;
INSERT dbo.SalesConsultant(employee_id,specialization,discount_limit_pct,status_changed_at)
SELECT employee_id,'NewCars',2,'20240401' FROM dbo.Employee WHERE email LIKE 'staff%@scms.example' AND job_title='SalesConsultant';

INSERT dbo.AppUser(username,password_hash,employee_id,role_id,created_at,password_changed_at)
SELECT a.username,a.password_hash,e.employee_id,r.role_id,'20250901','20250901'
FROM (VALUES
 ('demo.admin','$2b$12$Rx50EK/SrnbUPqgEgyqpDurGiz4zn2FIebC/aXunW/b0heV6mQhVq',1,'Administrator'),
 ('demo.sales','$2b$12$6kpcrhEw9dT85ipYK0dBT.U8fFgkGEDQ8XCgH/5W0tOHfncAdNSa.',2,'SalesConsultant'),
 ('demo.sales.training','$2b$12$TllSmG1Zk3KrPaOMrSE61ucGcvLQ0d3YyrO/G/HbDvioH6mpLSFNy',2,'SalesConsultant'),
 ('demo.workshop','$2b$12$X1n4I8sU6qD5o00iXtYRkejz.BwL/tkmOnzBMuM4/L9kbBtJf8JiO',3,'WorkshopManager'),
 ('demo.inventory','$2b$12$FY0HYxyhbBjpApeXd.YhWuj14e.Bj7goMkhYdMCY6LRDizxdv7hiC',4,'InventoryManager'),
 ('demo.finance','$2b$12$RxLsj/O3FXbddNNUHLgCyeNmxdBv/0RljeyufUyEbmGILG2oCCstq',5,'FinanceOfficer')
) a(username,password_hash,n,role_name)
JOIN dbo.Employee e ON e.email=CONCAT('staff',a.n,'@scms.example')
JOIN dbo.Role r ON r.role_name=a.role_name;

DECLARE @admin int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.admin'),
 @sales int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.sales'),
 @finance int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.finance'),
 @inventory int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.inventory'),
 @workuser int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.workshop'),
 @isb int=(SELECT branch_id FROM dbo.Branch WHERE branch_code='ISB-01'),
 @rwp int=(SELECT branch_id FROM dbo.Branch WHERE branch_code='RWP-01'),
 @lhr int=(SELECT branch_id FROM dbo.Branch WHERE branch_code='LHR-01'),
 @khi int=(SELECT branch_id FROM dbo.Branch WHERE branch_code='KHI-01'),
 @psh int=(SELECT branch_id FROM dbo.Branch WHERE branch_code='PSH-01');

INSERT dbo.Customer(first_name,last_name,cnic_enc,cnic_hash,email,city,created_at)
SELECT p.first_name,p.last_name,dbo.fn_EncryptText(i.cnic),dbo.fn_HashText(i.cnic),CONCAT('demo',p.n,'@customers.example'),p.city,'20260920'
FROM @people p JOIN @ids i ON i.group_code='C' AND i.n=p.n;
INSERT dbo.CustomerPhone(customer_id,phone_hash,phone_enc,phone_type,is_primary)
SELECT c.customer_id,dbo.fn_HashText(i.phone),dbo.fn_EncryptText(i.phone),'Mobile',1
FROM @ids i JOIN dbo.Customer c ON c.email=CONCAT('demo',i.n,'@customers.example') WHERE i.group_code='C';

DECLARE @demo TABLE(n int PRIMARY KEY,customer_id int,branch_id int,variant_id int,price decimal(14,2),consultant int,chassis varchar(17),opened datetime2(0), inquiry_id bigint NULL,vehicle_id int NULL);
INSERT @demo(n,customer_id,branch_id,variant_id,price,consultant,chassis,opened)
SELECT p.n,c.customer_id,b.branch_id,v.variant_id,v.list_price,e.employee_id,
 CASE WHEN p.n=1 THEN 'NFBFE1650NR012345' ELSE CONCAT('SCMSDEMO',RIGHT(CONCAT('000000000',p.n),9)) END,
 DATEADD(day,p.n-1,@start)
FROM @people p JOIN dbo.Customer c ON c.email=CONCAT('demo',p.n,'@customers.example')
CROSS APPLY (SELECT CASE p.n WHEN 1 THEN 'ISB-01' WHEN 2 THEN 'LHR-01' WHEN 3 THEN 'KHI-01' WHEN 4 THEN 'PSH-01' WHEN 5 THEN 'RWP-01' WHEN 6 THEN 'ISB-01'
 ELSE (SELECT MIN(branch_code) FROM dbo.Branch WHERE city=p.city) END code,
 CASE p.n WHEN 1 THEN 'Oriel' WHEN 2 THEN 'Altis X' WHEN 3 THEN 'GLX CVT' WHEN 4 THEN 'Aspire' WHEN 5 THEN 'ATIV CVT' WHEN 6 THEN 'VXR' ELSE CHOOSE(p.n%6+1,'VXR','Altis X','Aspire','ATIV CVT','GLX CVT','Oriel') END variant) x
JOIN dbo.Branch b ON b.branch_code=x.code JOIN dbo.Variant v ON v.variant_name=x.variant
JOIN dbo.Employee e ON e.branch_id=b.branch_id AND e.job_title='SalesConsultant';

INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,condition,current_branch_id,status,status_changed_at,purchase_cost,asking_price,received_at,is_demo)
SELECT d.chassis,CONCAT('DEMO-ENG-',n),variant_id,CHOOSE(n%4+1,'White','Silver','Graphite','Black'),
 CASE WHEN n=7 THEN 2021 ELSE 2026 END,CASE WHEN n=7 THEN 'Used' ELSE 'New' END,
 branch_id,CASE WHEN n IN (1,2) THEN 'Delivered' ELSE 'Available' END,
 CASE WHEN n IN (1,2) THEN DATEADD(day,7,opened) WHEN n=5 THEN DATEADD(day,5,opened) ELSE DATEADD(day,-8,opened) END,
 ROUND(price*CASE WHEN n=7 THEN 0.60 ELSE 0.89 END,0),CASE WHEN n=7 THEN ROUND(price*0.66,0) ELSE price END,
 DATEADD(day,-8,opened),CASE WHEN n>2 THEN 1 ELSE 0 END
FROM @demo d;
UPDATE d SET vehicle_id=v.vehicle_id FROM @demo d JOIN dbo.Vehicle v ON v.chassis_no=d.chassis;

DECLARE @demoHistory TABLE(n int,seq int,from_status varchar(11),to_status varchar(11),stamp datetime2(0));
INSERT @demoHistory
SELECT d.n,h.seq,h.prev,h.next,DATEADD(hour,h.hrs,d.opened)
FROM @demo d CROSS JOIN (VALUES
 (1,0,NULL,'New'),(2,21,'New','Contacted'),(3,23,'Contacted','TestDrive'),(4,48,'TestDrive','Negotiation'),
 (5,72,'Negotiation','Booked'),(6,168,'Booked','Delivered'),(7,120,'Booked','Negotiation'),
 (8,144,'Negotiation','Lost'),(9,72,'Contacted','Lost')) h(seq,hrs,prev,next)
WHERE h.seq=1 OR (h.seq=2 AND d.n<=15) OR (d.n IN (1,2) AND h.seq BETWEEN 3 AND 6)
 OR (d.n=5 AND h.seq IN (3,4,5,7,8)) OR (d.n=3 AND h.seq=9) OR (d.n=6 AND h.seq=3);

INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel,payment_preference,budget_pkr,inquiry_at,status,status_changed_at,score_updated_at,first_contact_at,closed_at,lost_reason,notes)
SELECT d.customer_id,d.branch_id,d.variant_id,CASE WHEN d.n=7 THEN 'TradeIn' ELSE 'Purchase' END,
 CHOOSE(d.n%4+1,'Website','WalkIn','CallCentre','MobileApp'),CASE WHEN d.n=1 THEN 'BankLease' ELSE 'Cash' END,
 d.price,d.opened,h.to_status,h.stamp,d.opened,CASE WHEN d.n<=15 THEN DATEADD(hour,21,d.opened) END,
 CASE WHEN h.to_status IN ('Delivered','Lost') THEN h.stamp END,
 CASE d.n WHEN 3 THEN 'BoughtElsewhere' WHEN 5 THEN 'BookingCancelled' END,CONCAT('P4 demo ',d.n)
FROM @demo d CROSS APPLY (SELECT TOP(1) to_status,stamp FROM @demoHistory h WHERE h.n=d.n ORDER BY stamp DESC) h;
UPDATE d SET inquiry_id=i.inquiry_id FROM @demo d JOIN dbo.Inquiry i ON i.customer_id=d.customer_id AND i.notes=CONCAT('P4 demo ',d.n);
INSERT dbo.InquiryStatusHistory(inquiry_id,from_status,to_status,changed_at,changed_by_user_id)
SELECT d.inquiry_id,h.from_status,h.to_status,h.stamp,CASE WHEN h.seq>1 THEN @sales END
FROM @demoHistory h JOIN @demo d ON d.n=h.n;

INSERT dbo.ConsultantAssignment(inquiry_id,consultant_id,assigned_at,ended_at,outcome)
SELECT d.inquiry_id,d.consultant,DATEADD(hour,1,d.opened),
 CASE WHEN i.status IN ('Delivered','Lost') THEN i.closed_at END,
 CASE WHEN i.status IN ('Delivered','Lost') THEN i.status END
FROM @demo d JOIN dbo.Inquiry i ON i.inquiry_id=d.inquiry_id WHERE d.n<=15;

INSERT dbo.TestDrive(inquiry_id,vehicle_id,consultant_id,scheduled_at,started_at,ended_at,status,driving_licence_enc,odometer_start_km,odometer_end_km,rating)
SELECT inquiry_id,vehicle_id,consultant,CASE WHEN n=6 THEN DATEADD(day,2,@asof) ELSE DATEADD(hour,46,opened) END,
 CASE WHEN n<>6 THEN DATEADD(hour,46,opened) END,CASE WHEN n<>6 THEN DATEADD(hour,47,opened) END,
 CASE WHEN n=6 THEN 'Scheduled' ELSE 'Completed' END,
 CASE WHEN n<>6 THEN dbo.fn_EncryptText(CONCAT('DEMO-DL-',n)) END,
 CASE WHEN n<>6 THEN 12 END,CASE WHEN n<>6 THEN 26 END,CASE WHEN n<>6 THEN 5 END
FROM @demo WHERE n IN (1,2,5,6);

INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,discount_amount,payment_mode,lease_bank,status,booked_at,confirmed_at,fully_paid_at,cancelled_at,cancel_reason,expected_delivery_date)
SELECT CONCAT('BK-2026-DEMO0',n),inquiry_id,vehicle_id,consultant,branch_id,price,price,
 CASE WHEN n IN (2,5) THEN price*0.03 ELSE 0 END,
 CASE WHEN n=1 THEN 'BankLease' ELSE 'Cash' END,CASE WHEN n=1 THEN 'Meezan' END,
 CASE WHEN n=5 THEN 'Cancelled' ELSE 'Delivered' END,DATEADD(day,3,opened),
 CASE WHEN n<>5 THEN DATEADD(day,4,opened) END,CASE WHEN n<>5 THEN DATEADD(day,6,opened) END,
 CASE WHEN n=5 THEN DATEADD(day,5,opened) END,CASE WHEN n=5 THEN 'DiscountRejected' END,DATEADD(day,7,opened)
FROM @demo WHERE n IN (1,2,5);

INSERT dbo.VehicleStatusHistory(vehicle_id,from_status,to_status,branch_id,changed_at)
SELECT d.vehicle_id,h.prev,h.next,d.branch_id,DATEADD(day,h.days,d.opened)
FROM @demo d CROSS JOIN (VALUES (-8,NULL,'Available'),(3,'Available','Reserved'),(5,'Reserved','Available'),
 (6,'Reserved','Sold'),(7,'Sold','Delivered')) h(days,prev,next)
WHERE h.days=-8 OR (d.n IN (1,2) AND h.days IN (3,6,7)) OR (d.n=5 AND h.days IN (3,5));

INSERT dbo.Invoice(invoice_no,booking_id,branch_id,issued_by_user_id,issued_at,total_amount,status)
SELECT CONCAT('INV-DEMO-S',d.n),b.booking_id,b.branch_id,@finance,b.booked_at,b.agreed_price-b.discount_amount,'Paid'
FROM @demo d JOIN dbo.Booking b ON b.inquiry_id=d.inquiry_id WHERE d.n IN (1,2);
INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,vehicle_id,unit_price)
SELECT i.invoice_id,1,'Vehicle',N'Vehicle sale',b.vehicle_id,b.agreed_price
FROM dbo.Invoice i JOIN dbo.Booking b ON b.booking_id=i.booking_id WHERE i.invoice_no IN ('INV-DEMO-S1','INV-DEMO-S2');
INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
SELECT i.invoice_id,2,'Discount',N'Approved Lahore promotion',-b.discount_amount
FROM dbo.Invoice i JOIN dbo.Booking b ON b.booking_id=i.booking_id WHERE i.invoice_no='INV-DEMO-S2';

INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,paid_at,received_by_user_id,lease_bank,lease_reference_enc,lease_reference_hash)
SELECT CONCAT('RCP-DEMO-S',d.n,'-',x.part),i.invoice_id,
 CASE WHEN x.part=1 THEN 'Advance' WHEN d.n=1 THEN 'LeaseDisbursement' ELSE 'Full' END,
 CASE WHEN x.part=2 AND d.n=1 THEN 'BankLease' ELSE 'BankTransfer' END,
 CASE WHEN x.part=1 THEN i.total_amount*0.20 ELSE i.total_amount*0.80 END,
 CASE WHEN x.part=1 THEN b.confirmed_at ELSE b.fully_paid_at END,@finance,
 CASE WHEN x.part=2 AND d.n=1 THEN 'Meezan' END,
 CASE WHEN x.part=2 AND d.n=1 THEN dbo.fn_EncryptText(N'DEMO-MEEZAN-2026-0001') END,
 CASE WHEN x.part=2 AND d.n=1 THEN dbo.fn_HashText(N'DEMO-MEEZAN-2026-0001') END
FROM @demo d JOIN dbo.Booking b ON b.inquiry_id=d.inquiry_id JOIN dbo.Invoice i ON i.booking_id=b.booking_id
CROSS JOIN (VALUES (1),(2)) x(part);

INSERT dbo.Delivery(booking_id,delivered_by_employee_id,delivered_at,odometer_km,documents_handed,remarks)
SELECT b.booking_id,d.consultant,DATEADD(day,7,d.opened),28,1,N'Keys, warranty booklet and sale documents handed over.'
FROM @demo d JOIN dbo.Booking b ON b.inquiry_id=d.inquiry_id WHERE d.n IN (1,2);

INSERT dbo.VehicleTransfer(vehicle_id,from_branch_id,to_branch_id,reason,requested_at)
SELECT vehicle_id,@rwp,@isb,N'Restock the Blue Area showroom before the weekend.','20261117'
FROM @demo WHERE n=13;
DECLARE @transfer int=SCOPE_IDENTITY();

INSERT dbo.ApprovalRequest(request_type,status,policy_id,requested_by_user_id,branch_id,booking_id,requested_amount,requested_discount_pct,reason,requested_at,decided_at,executed_at)
SELECT 'Discount',CASE WHEN d.n=2 THEN 'Executed' ELSE 'Rejected' END,p.policy_id,@sales,b.branch_id,b.booking_id,b.discount_amount,3,
 CASE WHEN d.n=2 THEN N'Lahore showroom promotion.' ELSE N'Customer requested a discount above the limit.' END,
 b.booked_at,DATEADD(hour,1,b.booked_at),CASE WHEN d.n=2 THEN DATEADD(hour,2,b.booked_at) END
FROM @demo d JOIN dbo.Booking b ON b.inquiry_id=d.inquiry_id CROSS JOIN dbo.ApprovalPolicy p
WHERE d.n IN (2,5) AND p.request_type='Discount';
INSERT dbo.ApprovalRequest(request_type,policy_id,requested_by_user_id,branch_id,transfer_id,reason,requested_at)
SELECT 'Transfer',policy_id,@inventory,@rwp,@transfer,N'Pending review for showroom replenishment.','20261117'
FROM dbo.ApprovalPolicy WHERE request_type='Transfer';

INSERT dbo.UsedVehicleDetail(vehicle_id,registration_no,registration_city,mileage_km,inspection_grade,inspected_on,inspected_by_employee_id)
SELECT vehicle_id,'DMO-267','Multan',38500,'B',DATEADD(day,-8,opened),consultant FROM @demo WHERE n=7;
INSERT dbo.TradeInValuation(customer_id,inquiry_id,evaluator_employee_id,variant_id,registration_no,chassis_no,model_year,mileage_km,condition_grade,offered_price,internal_market_value,valued_at,valid_until)
SELECT customer_id,inquiry_id,consultant,variant_id,'DMO-738','SCMSTRADE00000001',2020,61000,'B',2400000,2600000,DATEADD(day,1,opened),DATEADD(day,14,opened)
FROM @demo WHERE n=7;

INSERT dbo.Supplier(name,supplier_type,city)
VALUES ('Capital Auto Components Demo','PartsDistributor','Islamabad');
DECLARE @supplier int=SCOPE_IDENTITY();
INSERT dbo.InventoryItem(sku,name,item_type,unit_cost,unit_price,is_popular,supplier_id)
VALUES ('DEMO-FILTER',N'Civic oil filter','Part',1800,2400,1,@supplier),
 ('DEMO-SENSOR',N'City wheel speed sensor','Part',9500,12200,1,@supplier),
 ('DEMO-MATS',N'Cabin floor mat set','Accessory',3700,5000,0,@supplier);
INSERT dbo.Part(item_id,part_no,category,is_warranty_eligible)
SELECT item_id,sku,CASE WHEN sku='DEMO-FILTER' THEN 'Filters' ELSE 'Electrical' END,1
FROM dbo.InventoryItem WHERE sku IN ('DEMO-FILTER','DEMO-SENSOR');
INSERT dbo.Accessory(item_id,accessory_type,brand,fitting_minutes)
SELECT item_id,'FloorMats','SCMS Demo',15 FROM dbo.InventoryItem WHERE sku='DEMO-MATS';

INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at,ordered_at,received_at)
VALUES ('PO-DEMO-FILTER',@supplier,@isb,'Parts','Received',@inventory,'20261001','20261002','20261006');
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost,qty_received)
SELECT SCOPE_IDENTITY(),1,item_id,20,unit_cost,20 FROM dbo.InventoryItem WHERE sku='DEMO-FILTER';
INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at)
VALUES ('PO-DEMO-SENSOR',@supplier,@psh,'Parts','PendingApproval',@inventory,'20261117');
DECLARE @po int=SCOPE_IDENTITY();
INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost)
SELECT @po,1,item_id,250,unit_cost FROM dbo.InventoryItem WHERE sku='DEMO-SENSOR';
INSERT dbo.ApprovalRequest(request_type,policy_id,requested_by_user_id,branch_id,procurement_order_id,requested_amount,reason,requested_at)
SELECT 'Procurement',policy_id,@inventory,@psh,@po,2375000,N'Replenish warranty stock across the workshop network.','20261117'
FROM dbo.ApprovalPolicy WHERE request_type='Procurement';
INSERT dbo.ApprovalAction(approval_request_id,action,acted_by_user_id,acted_at,comment)
SELECT r.approval_request_id,x.action,x.actor,x.stamp,x.comment
FROM dbo.ApprovalRequest r CROSS APPLY (VALUES
 ('Submitted',r.requested_by_user_id,r.requested_at,NULL),
 (CASE WHEN r.status='Rejected' THEN 'Rejected' ELSE 'Approved' END,@admin,r.decided_at,
  CASE WHEN r.status='Rejected' THEN N'Requested discount exceeds the campaign allowance.' END),
 ('Executed',@admin,r.executed_at,NULL)) x(action,actor,stamp,comment)
WHERE x.stamp IS NOT NULL AND (r.transfer_id=@transfer OR r.procurement_order_id=@po OR EXISTS
 (SELECT 1 FROM dbo.Booking b WHERE b.booking_id=r.booking_id AND b.booking_no IN ('BK-2026-DEMO02','BK-2026-DEMO05')));

INSERT dbo.CustomerVehicle(customer_id,vehicle_id,variant_id,chassis_no,model_year,warranty_expires_on)
SELECT customer_id,CASE WHEN n=1 THEN vehicle_id END,CASE WHEN n=4 THEN variant_id END,
 CASE WHEN n=4 THEN 'SCMSOWNED00000004' END,CASE WHEN n=1 THEN 2026 ELSE 2025 END,'20281001'
FROM @demo WHERE n IN (1,4);
INSERT dbo.ServiceJob(job_no,customer_vehicle_id,workshop_id,bay_no,advisor_employee_id,job_type,priority,status,complaint,odometer_km,opened_at,promised_at,started_at,completed_at,closed_at,escalation_level,escalated_at,labour_charge)
SELECT CONCAT('JC-DEMO-',d.n),cv.customer_vehicle_id,w.workshop_id,CASE WHEN d.n=4 THEN 1 ELSE 2 END,
 CASE WHEN d.n=4 THEN (SELECT employee_id FROM dbo.Employee WHERE email='staff17@scms.example') ELSE (SELECT employee_id FROM dbo.AppUser WHERE username='demo.workshop') END,
 CASE WHEN d.n=4 THEN 'Warranty' ELSE 'Periodic' END,CASE WHEN d.n=4 THEN 'Urgent' ELSE 'Normal' END,
 CASE WHEN d.n=4 THEN 'WaitingParts' ELSE 'Closed' END,
 CASE WHEN d.n=4 THEN N'ABS warning and intermittent wheel speed signal. Warranty eligibility confirmed.' ELSE N'First 1000 km service after delivery.' END,
 CASE WHEN d.n=4 THEN 15600 ELSE 1021 END,
 CASE WHEN d.n=4 THEN '20261115 05:00' ELSE '20261029 05:00' END,
 CASE WHEN d.n=4 THEN '20261116 08:00' ELSE '20261029 09:00' END,
 CASE WHEN d.n=4 THEN '20261115 06:00' ELSE '20261029 06:00' END,
 CASE WHEN d.n=1 THEN '20261029 08:00' END,CASE WHEN d.n=1 THEN '20261029 08:30' END,
 CASE WHEN d.n=4 THEN 3 ELSE 0 END,CASE WHEN d.n=4 THEN '20261117 08:00' END,CASE WHEN d.n=1 THEN 1500 ELSE 0 END
FROM @demo d JOIN dbo.CustomerVehicle cv ON cv.customer_id=d.customer_id JOIN dbo.Workshop w ON w.branch_id=d.branch_id
WHERE d.n IN (1,4);

UPDATE b SET bay_status='Occupied'
FROM dbo.ServiceBay b JOIN dbo.ServiceJob j ON j.workshop_id=b.workshop_id AND j.bay_no=b.bay_no
WHERE j.job_no='JC-DEMO-4';

INSERT dbo.ServiceJobPart(service_job_id,item_id,qty_issued,qty_consumed,unit_price,is_warranty_claim,issued_at,issued_by_user_id)
SELECT j.service_job_id,i.item_id,1,1,CASE WHEN j.job_type='Warranty' THEN 0 ELSE i.unit_price END,
 CASE WHEN j.job_type='Warranty' THEN 1 ELSE 0 END,DATEADD(minute,15,j.started_at),@workuser
FROM dbo.ServiceJob j JOIN dbo.InventoryItem i ON i.sku=CASE j.job_no WHEN 'JC-DEMO-1' THEN 'DEMO-FILTER' ELSE 'DEMO-SENSOR' END
WHERE j.job_no IN ('JC-DEMO-1','JC-DEMO-4');

INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,procurement_order_id,performed_by_user_id,remarks)
SELECT l.item_id,p.branch_id,'Purchase',l.qty_received,l.unit_cost,p.received_at,p.procurement_order_id,@inventory,N'Demo parts receipt.'
FROM dbo.ProcurementOrder p JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=p.procurement_order_id WHERE p.po_no='PO-DEMO-FILTER';
INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,performed_by_user_id,remarks)
SELECT item_id,CASE WHEN sku='DEMO-SENSOR' THEN @psh ELSE @isb END,'Adjustment',CASE WHEN sku='DEMO-SENSOR' THEN 2 ELSE 4 END,
 unit_cost,'20261001',@inventory,N'Opening stock counted before Phase 4 demo.'
FROM dbo.InventoryItem WHERE sku IN ('DEMO-SENSOR','DEMO-MATS');
INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,service_job_id,performed_by_user_id)
SELECT p.item_id,w.branch_id,'Issue',p.qty_issued,i.unit_cost,p.issued_at,j.service_job_id,@workuser
FROM dbo.ServiceJobPart p JOIN dbo.ServiceJob j ON j.service_job_id=p.service_job_id
JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id JOIN dbo.InventoryItem i ON i.item_id=p.item_id
WHERE j.job_no IN ('JC-DEMO-1','JC-DEMO-4');
INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,reorder_level,last_movement_at)
SELECT m.branch_id,m.item_id,SUM(CASE WHEN m.movement_type='Issue' THEN -m.quantity ELSE m.quantity END),
 i.default_reorder_level,MAX(m.moved_at)
FROM dbo.StockMovement m JOIN dbo.InventoryItem i ON i.item_id=m.item_id
WHERE i.sku IN ('DEMO-FILTER','DEMO-SENSOR','DEMO-MATS')
GROUP BY m.branch_id,m.item_id,i.default_reorder_level;

INSERT dbo.Invoice(invoice_no,service_job_id,branch_id,issued_by_user_id,issued_at,total_amount,status)
SELECT 'INV-DEMO-J1',service_job_id,@isb,@finance,completed_at,3900,'Paid' FROM dbo.ServiceJob WHERE job_no='JC-DEMO-1';
INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,item_id,unit_price)
SELECT i.invoice_id,x.n,x.kind,x.description,CASE WHEN x.n=2 THEN p.item_id END,CASE WHEN x.n=2 THEN p.unit_price ELSE j.labour_charge END
FROM dbo.Invoice i JOIN dbo.ServiceJob j ON i.service_job_id=j.service_job_id JOIN dbo.ServiceJobPart p ON p.service_job_id=j.service_job_id
CROSS JOIN (VALUES (1,'Labour',N'First service labour'),(2,'Part',N'Oil filter')) x(n,kind,description)
WHERE i.invoice_no='INV-DEMO-J1';
INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,paid_at,received_by_user_id)
SELECT 'RCP-DEMO-J1',i.invoice_id,'ServiceBill','Card',i.total_amount,j.closed_at,@finance
FROM dbo.Invoice i JOIN dbo.ServiceJob j ON j.service_job_id=i.service_job_id WHERE i.invoice_no='INV-DEMO-J1';

INSERT dbo.BranchBudget(branch_id,budget_month,budget_category,amount,set_by_user_id,set_at)
VALUES (@isb,'20261001','Procurement',400000,@finance,'20260928'),
 (@isb,'20261001','Other',1600000,@finance,'20260928'),
 (@psh,'20261101','WorkshopCost',220000,@finance,'20261028');
INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,payment_id,description,posted_by_user_id)
SELECT i.branch_id,p.paid_at,'Sale',CASE p.payment_type WHEN 'Advance' THEN 'BookingAdvance' WHEN 'ServiceBill' THEN 'ServiceBilling' ELSE 'VehicleSale' END,
 'In',p.amount,p.payment_id,N'Demo receipt posting',@finance
FROM dbo.Payment p JOIN dbo.Invoice i ON i.invoice_id=p.invoice_id WHERE p.receipt_no LIKE 'RCP-DEMO-%';
INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,procurement_order_id,description,posted_by_user_id)
SELECT branch_id,received_at,'Procurement','PartsProcurement','Out',36000,procurement_order_id,N'Paid filter supplier invoice',@finance
FROM dbo.ProcurementOrder WHERE po_no='PO-DEMO-FILTER';
INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,service_job_id,description,posted_by_user_id)
SELECT @psh,'20261115 06:15','Expense','WorkshopCost','Out',9500,service_job_id,N'Warranty sensor charged to dealership',@finance
FROM dbo.ServiceJob WHERE job_no='JC-DEMO-4';
INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,description,posted_by_user_id)
VALUES (@isb,'20261022','Expense','Other','Out',18600,N'Showroom electricity and meter service',@finance);

UPDATE sc SET availability_status=CASE WHEN a.open_leads>=sc.max_open_leads THEN 'Busy' ELSE 'Assigned' END,
 status_changed_at=a.last_assigned,last_assigned_at=a.last_assigned
FROM dbo.SalesConsultant sc CROSS APPLY
 (SELECT COUNT(*) open_leads,MAX(assigned_at) last_assigned FROM dbo.ConsultantAssignment a WHERE a.consultant_id=sc.employee_id AND a.ended_at IS NULL) a
WHERE a.open_leads>0;

CLOSE SYMMETRIC KEY SymKeyScms;
SELECT 'Demo inserted' result,(SELECT COUNT(*) FROM @people) customers,(SELECT COUNT(*) FROM @staff) employees,
 (SELECT COUNT(*) FROM @demo) vehicles_and_inquiries,(SELECT COUNT(*) FROM dbo.Booking WHERE booking_no LIKE 'BK-2026-DEMO%') bookings,
 (SELECT COUNT(*) FROM dbo.Payment WHERE receipt_no LIKE 'RCP-DEMO-%') payments;
END
ELSE PRINT 'Demo already loaded.';

INSERT dbo.AppUser(username,password_hash,employee_id,role_id,created_at,password_changed_at)
SELECT a.username,a.password_hash,e.employee_id,r.role_id,'20250901','20250901'
FROM (VALUES
 ('demo.sales.lahore','$2b$12$ayIvHYR/Hhj/ZCRTyd/ub.64FoFkCW6BkflGm2c2XIbLBwHsHXEG6',6,'SalesConsultant'),
 ('demo.sales.rawalpindi','$2b$12$z/EKUYepOYptHM1rRPRvOOOlUoF6EcIlXDbAB1ghj5hnxRlEG4Vi6',8,'SalesConsultant'),
 ('demo.workshop.peshawar','$2b$12$NXgIQXWI1swpY37eWYPADuE3A3rqkfF2mVW2V9x2bfXqk.ZpVRgTW',17,'WorkshopManager')
) a(username,password_hash,n,role_name)
JOIN dbo.Employee e ON e.email=CONCAT('staff',a.n,'@scms.example')
JOIN dbo.Role r ON r.role_name=a.role_name
WHERE NOT EXISTS (SELECT 1 FROM dbo.AppUser u WHERE u.username=a.username);

UPDATE w SET manager_employee_id=e.employee_id
FROM dbo.Workshop w JOIN dbo.Employee e ON e.branch_id=w.branch_id AND e.email IN ('staff3@scms.example','staff17@scms.example')
WHERE w.manager_employee_id IS NULL;

UPDATE a SET requested_by_user_id=u.app_user_id
FROM dbo.ApprovalRequest a JOIN dbo.Booking b ON b.booking_id=a.booking_id
JOIN dbo.AppUser u ON u.employee_id=b.consultant_id AND u.username IN ('demo.sales.lahore','demo.sales.rawalpindi')
WHERE a.request_type='Discount' AND b.booking_no IN ('BK-2026-DEMO02','BK-2026-DEMO05')
 AND a.requested_by_user_id<>u.app_user_id;
UPDATE a SET acted_by_user_id=r.requested_by_user_id
FROM dbo.ApprovalAction a JOIN dbo.ApprovalRequest r ON r.approval_request_id=a.approval_request_id
JOIN dbo.Booking b ON b.booking_id=r.booking_id
WHERE a.action='Submitted' AND a.acted_by_user_id<>r.requested_by_user_id AND r.request_type='Discount'
 AND b.booking_no IN ('BK-2026-DEMO02','BK-2026-DEMO05');

DECLARE @peshawarUser int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.workshop.peshawar');
UPDATE p SET issued_by_user_id=@peshawarUser
FROM dbo.ServiceJobPart p JOIN dbo.ServiceJob j ON j.service_job_id=p.service_job_id
WHERE j.job_no='JC-DEMO-4' AND p.issued_by_user_id<>@peshawarUser;
UPDATE m SET performed_by_user_id=@peshawarUser
FROM dbo.StockMovement m JOIN dbo.ServiceJob j ON j.service_job_id=m.service_job_id
WHERE j.job_no='JC-DEMO-4' AND m.movement_type='Issue' AND m.performed_by_user_id<>@peshawarUser;

COMMIT;
EXEC sys.sp_releaseapplock @Resource='SCMS Phase 4',@LockOwner='Session';
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name='SymKeyScms') CLOSE SYMMETRIC KEY SymKeyScms;
    EXEC sys.sp_releaseapplock @Resource='SCMS Phase 4',@LockOwner='Session';
    THROW;
END CATCH;
GO

-- Bulk data
USE ScmsDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
IF CONVERT(int,SERVERPROPERTY('ProductMajorVersion'))<>16
    THROW 50004,'Data generation requires SQL Server 2022.',1;

DECLARE @scale int=COALESCE(TRY_CONVERT(int,SESSION_CONTEXT(N'scms_bulk_percent')),100);
DECLARE @lock int;
EXEC @lock=sys.sp_getapplock @Resource='SCMS Phase 4',@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=10000;
IF @lock<0 THROW 50005,'Could not acquire the data-generation lock.',1;

BEGIN TRY
IF @scale NOT BETWEEN 1 AND 100 OR NOT EXISTS (SELECT 1 FROM dbo.Booking WHERE booking_no='BK-2026-DEMO01')
    THROW 50007,'Load sample data first and choose a scale from 1 to 100.',1;

DECLARE @anchor datetime2(0)='20261118', @staffStart date='20240901';
DECLARE @finance int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.finance'),
        @inventory int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.inventory'),
        @admin int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.admin'),
        @supplier int=(SELECT supplier_id FROM dbo.Supplier WHERE name='Capital Auto Components Demo'),
        @filter int=(SELECT item_id FROM dbo.InventoryItem WHERE sku='DEMO-FILTER');

DROP TABLE IF EXISTS #N, #Branches, #Variants, #Done, #Staff, #Customer, #Vehicle, #Lead, #LeadMap, #Shop, #BookingMap, #InvoiceMap, #JobMap, #Receipts;
WITH Digit AS (SELECT n FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) d(n))
SELECT TOP (5000) CONVERT(int,ROW_NUMBER() OVER (ORDER BY a.n,b.n,c.n,d.n)) n INTO #N
FROM Digit a CROSS JOIN Digit b CROSS JOIN Digit c CROSS JOIN Digit d;
CREATE UNIQUE CLUSTERED INDEX ix_n ON #N(n);

SELECT CONVERT(int,ROW_NUMBER() OVER (ORDER BY b.branch_code)) n,b.branch_id,w.workshop_id,b.city,
       SUM(CASE b.city WHEN 'Karachi' THEN 16 WHEN 'Lahore' THEN 12 ELSE 5 END)
       OVER(ORDER BY b.branch_code) weight_end
INTO #Branches FROM dbo.Branch b JOIN dbo.Workshop w ON w.branch_id=b.branch_id
WHERE b.branch_code IN ('FSD-01','ISB-01','ISB-02','KHI-01','KHI-02','LHR-01','LHR-02','LHR-03','MUL-01','PSH-01','RWP-01','RWP-02');

SELECT v.variant_id,v.list_price,m.model_name,
       SUM(CASE k.name WHEN 'Toyota' THEN 9 WHEN 'Suzuki' THEN 13 WHEN 'Honda' THEN 5 ELSE 2 END)
       OVER(ORDER BY k.name,m.model_name,v.variant_name) weight_end
INTO #Variants FROM dbo.Variant v JOIN dbo.VehicleModel m ON m.model_id=v.model_id
JOIN dbo.Make k ON k.make_id=m.make_id WHERE v.is_active=1;

SELECT TRY_CONVERT(int,SUBSTRING(notes,5,3)) band INTO #Done
FROM dbo.Inquiry WHERE notes LIKE 'P4 B[0-9][0-9][0-9] #1';
DECLARE @weight int=(SELECT MAX(weight_end) FROM #Branches),
        @variantWeight int=(SELECT MAX(weight_end) FROM #Variants);

OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
BEGIN TRAN;
-- The entire staffing and budget setup commits with band 1.
IF NOT EXISTS (SELECT 1 FROM #Done WHERE band=1)
BEGIN
    SELECT n.n,b.branch_id,CONCAT('EMP-',RIGHT(CONCAT('00000',1000+n.n),5)) employee_no,
        CONCAT('90003-',RIGHT(CONCAT('0000000',n.n),7),'-',n.n%10) cnic,
        CONCAT('0330-',RIGHT(CONCAT('0000000',n.n),7)) phone
    INTO #Staff FROM #N n JOIN #Branches b ON b.n=1+(n.n-1)%12 WHERE n.n<=280;
    IF EXISTS (SELECT 1 FROM #Staff WHERE dbo.fn_MaskCnic(cnic)='[masked]' OR dbo.fn_MaskPhone(phone)='[masked]')
        THROW 50006,'Invalid synthetic identifier.',1;

    INSERT dbo.Employee(employee_no,first_name,last_name,cnic_enc,cnic_hash,phone_enc,email,job_title,branch_id,hire_date,monthly_salary)
    SELECT s.employee_no,
        CHOOSE(s.n%12+1,N'Abdullah',N'Areeba',N'Fahad',N'Farah',N'Tariq',N'Mahnoor',N'Imran',N'Hina',N'Mustafa',N'Amna',N'Danial',N'Rania'),
        CHOOSE((s.n/9)%12+1,N'Malik',N'Khan',N'Bukhari',N'Sheikh',N'Riaz',N'Kiani',N'Anwar',N'Gill',N'Memon',N'Rana',N'Naqvi',N'Aziz'),
        dbo.fn_EncryptText(s.cnic),dbo.fn_HashText(s.cnic),dbo.fn_EncryptText(s.phone),
        CONCAT('staff.bulk.',s.n,'@scms.example'),
        CASE WHEN (s.n-1)/12<18 THEN 'SalesConsultant' ELSE CHOOSE((s.n-1)/12-17,'Technician','ServiceAdvisor','BranchManager','InventoryManager','FinanceOfficer','Technician') END,
        s.branch_id,@staffStart,52000+(s.n*127)%80000
    FROM #Staff s;

    INSERT dbo.SalesConsultant(employee_id,specialization,max_open_leads,status_changed_at)
    SELECT employee_id,'NewCars',8,@staffStart FROM dbo.Employee WHERE email LIKE 'staff.bulk.%@scms.example' AND job_title='SalesConsultant';
    INSERT dbo.ConsultantStatusHistory(consultant_id,to_status,reason,changed_at,changed_by_user_id)
    SELECT sc.employee_id,'Available','ManualReset',@staffStart,@admin
    FROM dbo.SalesConsultant sc JOIN dbo.Employee e ON e.employee_id=sc.employee_id WHERE e.email LIKE 'staff.bulk.%@scms.example';

    INSERT dbo.BranchBudget(branch_id,budget_month,budget_category,amount,set_by_user_id,set_at)
    SELECT b.branch_id,DATEADD(month,n.n-1,CONVERT(date,'20250901')),x.category,x.amount,@finance,'20250825'
    FROM #Branches b JOIN #N n ON n.n<=15
    CROSS JOIN (VALUES ('Other',8500000),('Procurement',1600000),('WorkshopCost',650000)) x(category,amount)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.BranchBudget d
        WHERE d.branch_id=b.branch_id AND d.budget_category=x.category AND d.budget_month=DATEADD(month,n.n-1,CONVERT(date,'20250901')));
END;

DECLARE @band int=1,@started datetime2(3),@message nvarchar(2048);
WHILE @band<=@scale
BEGIN
    IF EXISTS (SELECT 1 FROM #Done WHERE band=@band)
    BEGIN
        SET @band+=1;
        CONTINUE;
    END;
    IF @@TRANCOUNT=0 BEGIN TRAN;
    SET @started=SYSUTCDATETIME();

    DECLARE @inq int=299976*@band/100-299976*(@band-1)/100,
        @cust int=49976*@band/100-49976*(@band-1)/100,
        @veh int=39976*@band/100-39976*(@band-1)/100,
        @salesCount int=38998*@band/100-38998*(@band-1)/100,
        @bookingCount int=59997*@band/100-59997*(@band-1)/100,
        @jobs int=79998*@band/100-79998*(@band-1)/100,
        @ledger int=499992*@band/100-499992*(@band-1)/100;
    DECLARE @leadOffset int=299976*(@band-1)/100, @customerOffset int=49976*(@band-1)/100,
        @vehicleOffset int=39976*(@band-1)/100, @jobOffset int=79998*(@band-1)/100;

    DROP TABLE IF EXISTS #Customer, #Vehicle, #Lead, #LeadMap, #Shop, #BookingMap, #InvoiceMap, #JobMap, #Receipts;
    SELECT n.n,b.city,CONCAT('bulk',@customerOffset+n.n,'@customers.example') email,
        CONCAT('90004-',RIGHT(CONCAT('0000000',@customerOffset+n.n),7),'-',n.n%10) cnic,
        CONCAT('0320-',RIGHT(CONCAT('0000000',@customerOffset+n.n),7)) phone,
        CONVERT(int,NULL) customer_id
    INTO #Customer FROM #N n JOIN #Branches b ON b.n=1+((@customerOffset+n.n)*11)%12 WHERE n.n<=@cust;
    CREATE UNIQUE CLUSTERED INDEX ix_c_n ON #Customer(n);
    IF EXISTS (SELECT 1 FROM #Customer WHERE dbo.fn_MaskCnic(cnic)='[masked]' OR dbo.fn_MaskPhone(phone)='[masked]')
        THROW 50006,'Invalid synthetic identifier.',1;

    INSERT dbo.Customer(first_name,last_name,cnic_enc,cnic_hash,email,city,created_at)
    SELECT CHOOSE((@customerOffset+n)%16+1,N'Usman',N'Ayesha',N'Omer',N'Hira',N'Haris',N'Anam',N'Hamza',N'Zoya',N'Saif',N'Amina',N'Zain',N'Alina',N'Adeel',N'Iman',N'Adnan',N'Hiba'),
        CHOOSE((@customerOffset+n)/13%14+1,N'Gill',N'Malik',N'Khan',N'Sheikh',N'Memon',N'Naqvi',N'Raza',N'Rana',N'Aziz',N'Chaudhry',N'Soomro',N'Shah',N'Awan',N'Abbas'),
        dbo.fn_EncryptText(cnic),dbo.fn_HashText(cnic),email,city,'20250901'
    FROM #Customer;
    UPDATE c SET customer_id=d.customer_id FROM #Customer c JOIN dbo.Customer d ON d.cnic_hash=dbo.fn_HashText(c.cnic);
    INSERT dbo.CustomerPhone(customer_id,phone_hash,phone_enc,phone_type,is_primary)
    SELECT customer_id,dbo.fn_HashText(phone),dbo.fn_EncryptText(phone),'Mobile',1 FROM #Customer;

    SELECT n.n,b.branch_id,v.variant_id,v.list_price,
        CONCAT('SCMSBULK',RIGHT(CONCAT('000000000',s.serial),9)) chassis,
        DATEADD(day,-(1+(CHECKSUM(s.serial,'arrival') & 2147483647)%420),@anchor) arrival,
        CONVERT(datetime2(0),NULL) sale_opened,CONVERT(int,NULL) vehicle_id
    INTO #Vehicle
    FROM #N n CROSS APPLY (SELECT @vehicleOffset+n.n serial) s
    CROSS APPLY (SELECT TOP(1) branch_id FROM #Branches WHERE weight_end>(CHECKSUM(s.serial,'stock branch') & 2147483647)%@weight ORDER BY weight_end) b
    CROSS APPLY (SELECT TOP(1) variant_id,list_price FROM #Variants WHERE weight_end>(CHECKSUM(s.serial,'stock variant') & 2147483647)%@variantWeight ORDER BY weight_end) v
    WHERE n.n<=@veh;
    CREATE UNIQUE CLUSTERED INDEX ix_v_n ON #Vehicle(n);
    UPDATE #Vehicle SET sale_opened=DATEADD(hour,CONVERT(int,12+(CHECKSUM(n,@band,'sale time') & 2147483647)%6),
        DATEADD(day,12,CASE WHEN arrival>DATEADD(day,-25,@anchor) THEN DATEADD(day,-25,@anchor) ELSE arrival END)),
        arrival=CASE WHEN arrival>DATEADD(day,-25,@anchor) THEN DATEADD(day,-25,@anchor) ELSE arrival END
    WHERE n<=@salesCount;

    INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,status,status_changed_at,purchase_cost,asking_price,received_at)
    SELECT chassis,CONCAT('BULK-ENG-',@vehicleOffset+n),variant_id,CHOOSE((n+@band)%5+1,'White','Silver','Black','Graphite','Blue'),
        YEAR(arrival),branch_id,CASE WHEN n<=@salesCount THEN 'Delivered' WHEN @band>=89 AND n=@salesCount+1 THEN 'Reserved' ELSE 'Available' END,
        CASE WHEN @band>=89 AND n=@salesCount+1 THEN DATEADD(hour,21,DATEADD(day,-1,@anchor)) ELSE COALESCE(DATEADD(day,6,sale_opened),arrival) END,ROUND(list_price*(0.86+(n%5)*0.01),0),list_price,arrival FROM #Vehicle;
    UPDATE x SET vehicle_id=v.vehicle_id FROM #Vehicle x JOIN dbo.Vehicle v ON v.chassis_no=x.chassis;

    SELECT n.n,c.customer_id,COALESCE(x.branch_id,b.branch_id) branch_id,COALESCE(x.variant_id,v.variant_id) variant_id,
        COALESCE(x.list_price,v.list_price) price,x.vehicle_id,
        CASE WHEN n.n<=@salesCount THEN 'Delivered'
             WHEN @band>=89 AND n.n=@bookingCount THEN 'Pending'
             WHEN n.n<=@bookingCount THEN 'Cancelled'
             WHEN h.bucket<9 THEN 'New' WHEN h.bucket<20 THEN 'Contacted'
             WHEN h.bucket<41 THEN 'Negotiation' ELSE 'Lost' END scenario,
        CASE WHEN n.n<=@salesCount THEN x.sale_opened
             WHEN @band>=89 AND n.n=@bookingCount THEN DATEADD(hour,9,DATEADD(day,-1,@anchor))
             WHEN n.n<=@bookingCount THEN DATEADD(day,-8,x.sale_opened)
             ELSE DATEADD(hour,CASE WHEN h.bucket%5<3 THEN 13+h.bucket%5 ELSE 6+h.bucket%6 END,
                 DATEADD(day,CASE WHEN h.bucket%5<3 THEN h.week*7+5+h.bucket%2 ELSE h.week*7+h.bucket%5 END,CONVERT(datetime2(0),'20250901'))) END opened,
        h.bucket,CONCAT('P4 B',RIGHT(CONCAT('000',@band),3),' #',n.n) marker
    INTO #Lead FROM #N n
    JOIN #Customer c ON c.n=1+(CHECKSUM(@leadOffset+n.n,'buyer') & 2147483647)%@cust
    LEFT JOIN #Vehicle x ON x.n=CASE WHEN n.n<=@salesCount THEN n.n WHEN @band>=89 AND n.n=@bookingCount THEN @salesCount+1 WHEN n.n<=@bookingCount THEN n.n-@salesCount END
    CROSS APPLY (SELECT (CHECKSUM(@leadOffset+n.n,'pipeline') & 2147483647)%100 bucket,
                        (CHECKSUM(@leadOffset+n.n,'week') & 2147483647)%62 week) h
    CROSS APPLY (SELECT TOP(1) branch_id FROM #Branches WHERE weight_end>(CHECKSUM(@leadOffset+n.n,'lead branch') & 2147483647)%@weight ORDER BY weight_end) b
    CROSS APPLY (SELECT TOP(1) variant_id,list_price FROM #Variants WHERE weight_end>(CHECKSUM(@leadOffset+n.n,'interest') & 2147483647)%@variantWeight ORDER BY weight_end) v
    WHERE n.n<=@inq;
    ALTER TABLE #Lead ADD consultant int NULL;
    UPDATE l SET consultant=c.employee_id FROM #Lead l
    CROSS APPLY (SELECT employee_id FROM dbo.Employee WHERE branch_id=l.branch_id AND email LIKE 'staff.bulk.%@scms.example'
        AND job_title='SalesConsultant' ORDER BY employee_id
        OFFSET (CHECKSUM(l.n,@band,'assigned') & 2147483647)%18 ROWS FETCH NEXT 1 ROW ONLY) c
    WHERE l.scenario IN ('Delivered','Cancelled','Pending');

    CREATE TABLE #LeadMap(n int PRIMARY KEY,inquiry_id bigint NOT NULL);
    -- The inserted identity is captured beside its source row number.
    MERGE dbo.Inquiry AS target
    USING (
      SELECT p.*,score.value lead_value FROM (
        SELECT l.*,
            CASE scenario WHEN 'Delivered' THEN 144 WHEN 'Cancelled' THEN 120 WHEN 'New' THEN 0
                 WHEN 'Contacted' THEN 12 WHEN 'Pending' THEN 12 WHEN 'Negotiation' THEN 24 ELSE 36 END last_hour,
            CASE WHEN scenario='Lost' AND bucket%4=0 THEN 0 ELSE 12 END contact_hours,
            CHOOSE(bucket%4+1,'Website','WalkIn','CallCentre','MobileApp') channel,
            CASE WHEN scenario IN ('Delivered','Cancelled') THEN 'Cash'
                 ELSE CHOOSE(bucket%4+1,'Cash','Undecided','Installment','BankLease') END preference
        FROM #Lead l
    ) AS p
    CROSS APPLY (SELECT dbo.fn_LeadScore('Purchase',p.channel,p.preference,0,p.price*(0.82+p.bucket%8*0.035),p.price,p.opened,p.opened) value) score
    ) AS s ON 1=0
    WHEN NOT MATCHED THEN INSERT
      (customer_id,preferred_branch_id,variant_id,inquiry_type,channel,payment_preference,budget_pkr,inquiry_at,status,status_changed_at,
       score_updated_at,lead_score,priority,first_contact_at,closed_at,lost_reason,notes)
    VALUES(s.customer_id,s.branch_id,s.variant_id,'Purchase',s.channel,s.preference,s.price*(0.82+s.bucket%8*0.035),
      s.opened,CASE s.scenario WHEN 'Cancelled' THEN 'Lost' WHEN 'Pending' THEN 'Booked' ELSE s.scenario END,
      DATEADD(hour,s.last_hour,s.opened),s.opened,s.lead_value,
      CASE WHEN s.lead_value>=70 THEN 'Hot' WHEN s.lead_value>=40 THEN 'Warm' ELSE 'Cold' END,
      CASE WHEN s.scenario='Pending' THEN DATEADD(hour,6,s.opened) WHEN s.scenario<>'New' AND s.contact_hours>0 THEN DATEADD(hour,12,s.opened) END,
      CASE WHEN s.scenario IN ('Delivered','Cancelled','Lost') THEN DATEADD(hour,s.last_hour,s.opened) END,
      CASE WHEN s.scenario='Cancelled' THEN 'BookingCancelled' WHEN s.scenario='Lost' THEN
        CHOOSE(s.bucket%6+1,'PriceTooHigh','BoughtElsewhere','FinancingRejected','NoResponse','ChangedMind','StockUnavailable') END,s.marker)
    OUTPUT s.n,inserted.inquiry_id INTO #LeadMap;

    INSERT dbo.InquiryStatusHistory(inquiry_id,from_status,to_status,changed_at)
    SELECT map.inquiry_id,h.prev,h.next,DATEADD(hour,h.hrs,l.opened)
    FROM #Lead l JOIN #LeadMap map ON map.n=l.n
    CROSS APPLY (VALUES
      (1,0,NULL,'New'),(2,12,'New','Contacted'),(3,24,'Contacted','Negotiation'),
      (4,48,'Negotiation','Booked'),(5,144,'Booked','Delivered'),
      (6,24,'Contacted','Booked'),(7,96,'Booked','Negotiation'),(8,120,'Negotiation','Lost'),
      (9,36,'New','Lost'),(10,36,'Contacted','Lost'),(11,36,'Negotiation','Lost'),
      (12,6,'New','Contacted'),(13,12,'Contacted','Booked')
    ) h(step,hrs,prev,next)
    WHERE h.step=1
      OR (h.step=2 AND l.scenario NOT IN ('New','Pending') AND (l.scenario<>'Lost' OR l.bucket%4<>0))
      OR (h.step=3 AND (l.scenario IN ('Delivered','Negotiation') OR (l.scenario='Lost' AND l.bucket%4 IN (2,3))))
      OR (h.step IN (4,5) AND l.scenario='Delivered')
      OR (h.step BETWEEN 6 AND 8 AND l.scenario='Cancelled')
      OR (h.step IN (12,13) AND l.scenario='Pending')
      OR (l.scenario='Lost' AND h.step=CASE l.bucket%4 WHEN 0 THEN 9 WHEN 1 THEN 10 ELSE 11 END);

    INSERT dbo.ConsultantAssignment(inquiry_id,consultant_id,assigned_at,ended_at,outcome)
    SELECT m.inquiry_id,l.consultant,DATEADD(hour,1,l.opened),
        CASE WHEN l.scenario<>'Pending' THEN DATEADD(hour,CASE WHEN l.scenario='Delivered' THEN 144 ELSE 120 END,l.opened) END,
        CASE l.scenario WHEN 'Delivered' THEN 'Delivered' WHEN 'Cancelled' THEN 'Lost' END
    FROM #Lead l JOIN #LeadMap m ON m.n=l.n WHERE l.consultant IS NOT NULL;

    INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode,status,
        booked_at,confirmed_at,fully_paid_at,cancelled_at,cancel_reason,expected_delivery_date)
    SELECT CONCAT('BK-',YEAR(l.opened),'-B',@leadOffset+l.n),m.inquiry_id,l.vehicle_id,l.consultant,l.branch_id,l.price,l.price,'Cash',
        l.scenario,DATEADD(hour,CASE l.scenario WHEN 'Delivered' THEN 48 WHEN 'Pending' THEN 12 ELSE 24 END,l.opened),
        CASE WHEN l.scenario='Delivered' THEN DATEADD(hour,54,l.opened) WHEN l.n=@salesCount+1 THEN DATEADD(hour,28,l.opened) END,
        CASE WHEN l.scenario='Delivered' THEN DATEADD(hour,120,l.opened) END,
        CASE WHEN l.scenario='Cancelled' THEN DATEADD(hour,96,l.opened) END,
        CASE WHEN l.scenario='Cancelled' THEN CASE WHEN l.n=@salesCount+1 THEN 'CustomerRequest' ELSE 'Expired' END END,
        DATEADD(day,6,l.opened)
    FROM #Lead l JOIN #LeadMap m ON m.n=l.n WHERE l.scenario IN ('Delivered','Cancelled','Pending');

    SELECT l.n,b.booking_id INTO #BookingMap
    FROM #Lead l JOIN dbo.Booking b ON b.booking_no=CONCAT('BK-',YEAR(l.opened),'-B',@leadOffset+l.n)
    WHERE l.n<=@bookingCount;
    CREATE UNIQUE CLUSTERED INDEX ix_b_n ON #BookingMap(n);

    INSERT dbo.VehicleStatusHistory(vehicle_id,branch_id,from_status,to_status,changed_at)
    SELECT vehicle_id,branch_id,NULL,'Available',CONVERT(date,arrival) FROM #Vehicle
    UNION ALL
    SELECT l.vehicle_id,l.branch_id,h.prev,h.next,DATEADD(hour,
      CASE WHEN l.scenario='Cancelled' AND h.step=1 THEN 24 WHEN l.scenario='Cancelled' THEN 96 ELSE h.hrs END,l.opened)
    FROM #Lead l CROSS JOIN (VALUES (1,48,'Available','Reserved'),(2,120,'Reserved','Sold'),
        (3,144,'Sold','Delivered'),(4,96,'Reserved','Available')) h(step,hrs,prev,next)
    WHERE (l.scenario='Delivered' AND h.step<4) OR (l.scenario='Cancelled' AND h.step IN (1,4))
    UNION ALL SELECT vehicle_id,branch_id,'Available','Reserved',DATEADD(hour,12,opened) FROM #Lead WHERE scenario='Pending';

    UPDATE sc SET availability_status=CASE WHEN a.open_count>=sc.max_open_leads THEN 'Busy' ELSE 'Assigned' END,
      last_assigned_at=a.last_at,status_changed_at=a.last_at
    FROM dbo.SalesConsultant sc JOIN #Lead l ON l.consultant=sc.employee_id AND l.scenario='Pending'
    CROSS APPLY (SELECT COUNT(*) open_count,MAX(assigned_at) last_at FROM dbo.ConsultantAssignment a
        WHERE a.consultant_id=sc.employee_id AND a.ended_at IS NULL) a;

    INSERT dbo.Invoice(invoice_no,booking_id,branch_id,issued_by_user_id,issued_at,total_amount,status)
    SELECT CONCAT('INV-B-S',@leadOffset+m.n),b.booking_id,b.branch_id,@finance,b.booked_at,b.agreed_price,
        CASE WHEN b.status='Cancelled' THEN 'Void' ELSE 'Paid' END
    FROM #BookingMap m JOIN dbo.Booking b ON b.booking_id=m.booking_id WHERE m.n<=@salesCount+1;

    SELECT m.n,i.invoice_id INTO #InvoiceMap
    FROM #BookingMap m JOIN dbo.Invoice i ON i.booking_id=m.booking_id;
    CREATE UNIQUE CLUSTERED INDEX ix_i_n ON #InvoiceMap(n);

    INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,vehicle_id,unit_price)
    SELECT m.invoice_id,1,'Vehicle',N'Vehicle sale',b.vehicle_id,b.agreed_price
    FROM #InvoiceMap m JOIN #BookingMap bm ON bm.n=m.n JOIN dbo.Booking b ON b.booking_id=bm.booking_id;

    DECLARE @refundRequest int;
    INSERT dbo.ApprovalRequest(request_type,status,policy_id,requested_by_user_id,branch_id,booking_id,
      requested_amount,reason,requested_at,decided_at,executed_at)
    SELECT 'Refund','Executed',p.policy_id,@admin,b.branch_id,b.booking_id,ROUND(b.agreed_price*0.20,2),
        N'Customer asked to cancel before settlement.',DATEADD(hour,-24,b.cancelled_at),
        DATEADD(hour,-1,b.cancelled_at),b.cancelled_at
    FROM #BookingMap x JOIN dbo.Booking b ON b.booking_id=x.booking_id
    CROSS JOIN dbo.ApprovalPolicy p WHERE x.n=@salesCount+1 AND p.request_type='Refund';
    SET @refundRequest=SCOPE_IDENTITY();

    INSERT dbo.ApprovalAction(approval_request_id,action,acted_by_user_id,acted_at)
    SELECT r.approval_request_id,x.action,x.actor,x.stamp
    FROM dbo.ApprovalRequest r CROSS APPLY (VALUES ('Submitted',@admin,r.requested_at),
      ('Approved',@finance,r.decided_at),('Executed',@finance,r.executed_at)) x(action,actor,stamp)
    WHERE r.approval_request_id=@refundRequest;

    CREATE TABLE #Receipts(payment_id int PRIMARY KEY,invoice_id int,payment_type varchar(17),amount decimal(14,2),paid_at datetime2(3));
    INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,paid_at,received_by_user_id,approval_request_id)
    OUTPUT inserted.payment_id,inserted.invoice_id,inserted.payment_type,inserted.amount,inserted.paid_at INTO #Receipts
    SELECT CONCAT('RCP-B-S',@leadOffset+m.n,'-',x.part),m.invoice_id,
      CASE WHEN x.part=1 THEN 'Advance' WHEN b.status='Cancelled' THEN 'Refund' ELSE 'Full' END,'BankTransfer',
      CASE WHEN x.part=1 OR b.status='Cancelled' THEN ROUND(b.agreed_price*0.20,2) ELSE b.agreed_price-ROUND(b.agreed_price*0.20,2) END,
      CASE WHEN x.part=1 THEN b.confirmed_at WHEN b.status='Cancelled' THEN b.cancelled_at ELSE b.fully_paid_at END,
      @finance,CASE WHEN x.part=2 AND b.status='Cancelled' THEN @refundRequest END
    FROM #InvoiceMap m JOIN #BookingMap bm ON bm.n=m.n JOIN dbo.Booking b ON b.booking_id=bm.booking_id
    CROSS JOIN (VALUES (1),(2)) x(part);

    INSERT dbo.Delivery(booking_id,delivered_by_employee_id,delivered_at,odometer_km,documents_handed)
    SELECT bm.booking_id,l.consultant,DATEADD(hour,144,l.opened),8+l.n%31,1
    FROM #BookingMap bm JOIN #Lead l ON l.n=bm.n WHERE bm.n<=@salesCount;

    SELECT n.n,b.branch_id,b.workshop_id,v.variant_id,c.customer_id,
        CONCAT('SVCBULK',RIGHT(CONCAT('0000000000',@jobOffset+n.n),10)) chassis,
        DATEADD(day,(CHECKSUM(@jobOffset+n.n,'first service') & 2147483647)%110,CONVERT(datetime2(0),'20251001 06:00')) first_opened,
        CONVERT(int,NULL) customer_vehicle_id
    INTO #Shop FROM #N n JOIN #Customer c ON c.n=n.n
    CROSS APPLY (SELECT TOP(1) branch_id,workshop_id FROM #Branches WHERE weight_end>(CHECKSUM(@jobOffset+n.n,'service branch') & 2147483647)%@weight ORDER BY weight_end) b
    CROSS APPLY (SELECT TOP(1) variant_id FROM #Variants WHERE weight_end>(CHECKSUM(@jobOffset+n.n,'shop model') & 2147483647)%@variantWeight ORDER BY weight_end) v
    WHERE n.n<=(@jobs+3)/4;
    CREATE UNIQUE CLUSTERED INDEX ix_shop_n ON #Shop(n);

    INSERT dbo.CustomerVehicle(customer_id,variant_id,chassis_no,registration_no,model_year,warranty_expires_on)
    SELECT customer_id,variant_id,chassis,CONCAT('SVC-',@jobOffset+n),2025,'20281231' FROM #Shop;
    UPDATE x SET customer_vehicle_id=cv.customer_vehicle_id
    FROM #Shop x JOIN dbo.CustomerVehicle cv ON cv.registration_no=CONCAT('SVC-',@jobOffset+x.n);

    INSERT dbo.ServiceJob(job_no,customer_vehicle_id,workshop_id,bay_no,job_type,priority,status,complaint,odometer_km,
      opened_at,promised_at,started_at,completed_at,closed_at,labour_charge)
    SELECT CONCAT('JC-B-',@jobOffset+n.n),s.customer_vehicle_id,s.workshop_id,
      CASE WHEN x.active=1 THEN 3 END,
      CASE WHEN x.warranty=1 THEN 'Warranty' WHEN x.urgent=1 THEN 'Repair' ELSE 'Periodic' END,
      CASE WHEN x.urgent=1 THEN 'Urgent' ELSE 'Normal' END,
      CASE WHEN x.active=1 THEN 'InProgress' WHEN x.warranty=1 THEN 'Completed' ELSE 'Closed' END,
      CASE WHEN x.warranty=1 THEN N'Warranty inspection for intermittent dashboard warning.'
           WHEN x.urgent=1 THEN N'Check steering vibration reported by customer.'
           ELSE CHOOSE(n.n%3+1,N'Routine oil and fluid inspection.',N'Scheduled inspection and wheel alignment.',N'Periodic safety inspection.') END,
      1000+n.n%8200+((n.n-1)%4)*5000,x.opened,DATEADD(hour,6,x.opened),DATEADD(hour,1,x.opened),
      CASE WHEN x.active=0 THEN DATEADD(hour,3,x.opened) END,
      CASE WHEN x.active=0 AND x.warranty=0 THEN DATEADD(hour,4,x.opened) END,
      CASE WHEN x.warranty=0 THEN 1600+n.n%5400 ELSE 0 END
    FROM #N n JOIN #Shop s ON s.n=(n.n-1)/4+1
    CROSS APPLY (SELECT CASE WHEN @band=1 AND n.n=4 THEN 1 ELSE 0 END active,
       CASE WHEN (n.n+@band)%7=0 THEN 1 ELSE 0 END warranty,
       CASE WHEN (n.n+@band)%13=0 THEN 1 ELSE 0 END urgent,
       CASE WHEN @band=1 AND n.n=4 THEN DATEADD(hour,-8,@anchor)
            ELSE DATEADD(day,((n.n-1)%4)*89,s.first_opened) END opened) x
    WHERE n.n<=@jobs;
    SELECT n.n,j.service_job_id,w.branch_id,j.completed_at,j.closed_at,j.labour_charge INTO #JobMap
    FROM #N n JOIN dbo.ServiceJob j ON j.job_no=CONCAT('JC-B-',@jobOffset+n.n) JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
    WHERE n.n<=@jobs;
    UPDATE b SET bay_status='Occupied' FROM dbo.ServiceBay b JOIN dbo.ServiceJob j
       ON j.workshop_id=b.workshop_id AND j.bay_no=b.bay_no WHERE j.job_no='JC-B-4' AND @band=1;

    INSERT dbo.Invoice(invoice_no,service_job_id,branch_id,issued_by_user_id,issued_at,total_amount,status)
    SELECT CONCAT('INV-B-J',@jobOffset+n),service_job_id,branch_id,@finance,completed_at,labour_charge,'Paid'
    FROM #JobMap WHERE closed_at IS NOT NULL;
    INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
    SELECT i.invoice_id,1,'Labour',N'Workshop labour charge',m.labour_charge
    FROM #JobMap m JOIN dbo.Invoice i ON i.service_job_id=m.service_job_id WHERE m.closed_at IS NOT NULL;
    INSERT dbo.Payment(receipt_no,invoice_id,payment_type,method,amount,paid_at,received_by_user_id)
    OUTPUT inserted.payment_id,inserted.invoice_id,inserted.payment_type,inserted.amount,inserted.paid_at INTO #Receipts
    SELECT CONCAT('RCP-B-J',@jobOffset+m.n),i.invoice_id,'ServiceBill',CHOOSE(m.n%3+1,'Card','Cash','BankTransfer'),
      i.total_amount,m.closed_at,@finance
    FROM #JobMap m JOIN dbo.Invoice i ON i.service_job_id=m.service_job_id WHERE m.closed_at IS NOT NULL;

    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,payment_id,description,posted_by_user_id)
    SELECT i.branch_id,p.paid_at,CASE WHEN p.payment_type='Refund' THEN 'Refund' ELSE 'Sale' END,
        CASE p.payment_type WHEN 'Advance' THEN 'BookingAdvance' WHEN 'ServiceBill' THEN 'ServiceBilling'
             WHEN 'Refund' THEN 'BookingRefund' ELSE 'VehicleSale' END,
        CASE WHEN p.payment_type='Refund' THEN 'Out' ELSE 'In' END,p.amount,p.payment_id,N'Receipt posting',@finance
    FROM #Receipts p JOIN dbo.Invoice i ON i.invoice_id=p.invoice_id;
    DECLARE @expenseRows int=@ledger-@@ROWCOUNT-1;

    DECLARE @poBranch int=(SELECT branch_id FROM #Branches WHERE n=1+@band%12),
            @poDate datetime2(0)=DATEADD(day,(@band*29)%400,CONVERT(datetime2(0),'20250905 05:00'));
    INSERT dbo.ProcurementOrder(po_no,supplier_id,branch_id,order_type,status,created_by_user_id,created_at,ordered_at,received_at)
    VALUES (CONCAT('PO-B-',@band),@supplier,@poBranch,'Parts','Received',@inventory,DATEADD(day,-3,@poDate),DATEADD(day,-2,@poDate),@poDate);
    DECLARE @poId int=SCOPE_IDENTITY(),@supplies int=24+@band%24;
    INSERT dbo.ProcurementOrderLine(procurement_order_id,line_no,item_id,quantity,unit_cost,qty_received)
    VALUES (@poId,1,@filter,@supplies,1800,@supplies);
    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,procurement_order_id,performed_by_user_id)
    VALUES (@filter,@poBranch,'Purchase',@supplies,1800,@poDate,@poId,@inventory);
    UPDATE dbo.BranchStock SET qty_on_hand+=@supplies,last_movement_at=GREATEST(last_movement_at,@poDate)
    WHERE branch_id=@poBranch AND item_id=@filter;
    IF @@ROWCOUNT=0 INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,reorder_level,last_movement_at)
        VALUES (@poBranch,@filter,@supplies,5,@poDate);

    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,procurement_order_id,description,posted_by_user_id)
    VALUES (@poBranch,@poDate,'Procurement','PartsProcurement','Out',1800*@supplies,@poId,N'Workshop filter replenishment',@finance);

    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,description,posted_by_user_id)
    SELECT b.branch_id,DATEADD(day,(CHECKSUM(n.n,@band,'expense date') & 2147483647)%430,CONVERT(datetime2(0),'20250901 07:00')),
        'Expense','Other','Out',120+(CHECKSUM(n.n,@band,'expense amount') & 2147483647)%650,
        CHOOSE(1+n.n%8,N'Local courier and delivery',N'Workshop cleaning supplies',N'Printed vehicle documents',
        N'Customer lounge supplies',N'Showroom display materials',N'Staff travel reimbursement',N'Office stationery',N'Local vendor service charge'),@finance
    FROM #N n CROSS APPLY (SELECT TOP(1) branch_id FROM #Branches
        WHERE weight_end>(CHECKSUM(n.n,@band,'expense branch') & 2147483647)%@weight ORDER BY weight_end) b
    WHERE n.n<=@expenseRows;

    COMMIT;
    SET @message=CONCAT('Band ',@band,' committed. Customers ',@cust,', vehicles ',@veh,
        ', inquiries ',@inq,', bookings ',@bookingCount,', jobs ',@jobs,', ledger ',@ledger,', ms ',
        DATEDIFF(millisecond,@started,SYSUTCDATETIME()),', log used percent ',
        (SELECT CONVERT(decimal(6,2),used_log_space_in_percent) FROM sys.dm_db_log_space_usage));
    RAISERROR('%s',10,1,@message) WITH NOWAIT;
    SET @band+=1;
END;
IF @@TRANCOUNT>0 COMMIT;

-- Zero-balance warranty jobs close on a paid zero invoice without a cash receipt.
BEGIN TRAN;
INSERT dbo.Invoice(invoice_no,service_job_id,branch_id,issued_by_user_id,issued_at,total_amount,status)
SELECT CONCAT('INV-B-J',SUBSTRING(j.job_no,6,15)),j.service_job_id,w.branch_id,@finance,j.completed_at,0,'Paid'
FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
WHERE j.job_no LIKE 'JC-B-%' AND j.job_type='Warranty' AND j.status='Completed' AND j.labour_charge=0
AND NOT EXISTS (SELECT 1 FROM dbo.Invoice i WHERE i.service_job_id=j.service_job_id);

DECLARE @warrantyInvoices int=@@ROWCOUNT;
INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,unit_price)
SELECT i.invoice_id,1,'Labour',N'Warranty inspection at no charge',0
FROM dbo.Invoice i JOIN dbo.ServiceJob j ON j.service_job_id=i.service_job_id
WHERE j.job_no LIKE 'JC-B-%' AND j.job_type='Warranty' AND j.status='Completed' AND i.total_amount=0
AND NOT EXISTS (SELECT 1 FROM dbo.InvoiceLine l WHERE l.invoice_id=i.invoice_id);

UPDATE j SET status='Closed',closed_at=j.completed_at
FROM dbo.ServiceJob j JOIN dbo.Invoice i ON i.service_job_id=j.service_job_id
WHERE j.job_no LIKE 'JC-B-%' AND j.job_type='Warranty' AND j.status='Completed' AND i.status='Paid' AND i.total_amount=0;
-- Add a completed test drive to a reproducible subset of bulk sales.
DROP TABLE IF EXISTS #Drive;
WITH Candidates AS (
    SELECT b.inquiry_id,b.vehicle_id,b.consultant_id,i.inquiry_at,h.history_id,h.from_status,
      ROW_NUMBER() OVER(PARTITION BY b.consultant_id,CONVERT(date,i.inquiry_at) ORDER BY b.booking_no) seq
    FROM dbo.Booking b JOIN dbo.Inquiry i ON i.inquiry_id=b.inquiry_id
    JOIN dbo.InquiryStatusHistory h ON h.inquiry_id=i.inquiry_id AND h.to_status='Negotiation'
    WHERE i.notes LIKE 'P4 B%' AND b.status='Delivered' AND b.booking_no LIKE 'BK-____-B%'
      AND TRY_CONVERT(int,SUBSTRING(b.booking_no,10,11))%13=0
)
SELECT c.inquiry_id,c.vehicle_id,c.consultant_id,c.inquiry_at,c.history_id INTO #Drive
FROM Candidates c WHERE c.seq=1 AND c.from_status='Contacted'
AND NOT EXISTS (SELECT 1 FROM dbo.TestDrive t WHERE t.inquiry_id=c.inquiry_id);

INSERT dbo.TestDrive(inquiry_id,vehicle_id,consultant_id,scheduled_at,started_at,ended_at,status,driving_licence_enc,
  odometer_start_km,odometer_end_km)
SELECT d.inquiry_id,d.vehicle_id,d.consultant_id,DATEADD(hour,19,d.inquiry_at),DATEADD(hour,19,d.inquiry_at),
    DATEADD(minute,35,DATEADD(hour,19,d.inquiry_at)),'Completed',
    dbo.fn_EncryptText(CONCAT(N'BULK-DL-',d.inquiry_id)),2,8 FROM #Drive d;
INSERT dbo.InquiryStatusHistory(inquiry_id,from_status,to_status,changed_at)
SELECT inquiry_id,'Contacted','TestDrive',DATEADD(hour,13,inquiry_at) FROM #Drive;
UPDATE h SET from_status='TestDrive' FROM dbo.InquiryStatusHistory h JOIN #Drive d ON d.history_id=h.history_id;

-- Carry less common variants in a subset of unreserved opening stock.
UPDATE v SET variant_id=x.variant_id,purchase_cost=ROUND(x.list_price*(0.86+(serial.n%5)*0.01),0),asking_price=x.list_price
FROM dbo.Vehicle v
CROSS APPLY (SELECT TRY_CONVERT(int,RIGHT(v.chassis_no,9)) n) serial
JOIN dbo.VehicleModel m ON m.model_name=CHOOSE(serial.n/3%7+1,'Alsvin','City','HR-V','Tucson','Picanto','Sportage','Civic')
JOIN dbo.Variant x ON x.model_id=m.model_id AND x.variant_name=CHOOSE(serial.n/3%7+1,'Lumiere DCT','Aspire','VTi-S','GLS Sport','Automatic','FWD','Oriel')
WHERE v.chassis_no LIKE 'SCMSBULK%' AND serial.n%3=0 AND v.status='Available' AND v.variant_id<>x.variant_id
AND NOT EXISTS (SELECT 1 FROM dbo.VehicleStatusHistory h WHERE h.vehicle_id=v.vehicle_id AND h.from_status IS NOT NULL)
AND NOT EXISTS (SELECT 1 FROM dbo.TestDrive t WHERE t.vehicle_id=v.vehicle_id)
AND NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer t WHERE t.vehicle_id=v.vehicle_id);
DECLARE @stockMixAdjusted int=@@ROWCOUNT;
SELECT (SELECT COUNT(*) FROM #Drive) historical_test_drives_inserted,@stockMixAdjusted opening_stock_variants_adjusted;
DECLARE @partJobsAdded int=0, @partMovementsAdded int=0, @warrantyCostsAdded int=0;
IF @scale=100
BEGIN
    DECLARE @workshopCatalog TABLE (
        sku varchar(20) PRIMARY KEY, part_name nvarchar(100), category varchar(12),
        unit_cost decimal(14,2), list_price decimal(14,2), warranty_eligible bit, reorder_level int
    );
    INSERT @workshopCatalog VALUES
        ('P4-WS-CLIP',N'Steering loom retaining clip','Electrical',95,160,0,8),
        ('P4-WS-GROMMET',N'Steering column loom grommet','Body',180,280,0,7),
        ('P4-WS-SEAL',N'Electrical connector seal','Electrical',140,220,1,8),
        ('P4-WS-TERMINAL',N'Dashboard sensor connector terminal','Electrical',115,190,1,9),
        ('P4-WS-FUSE',N'Diagnostic mini fuse','Electrical',75,125,1,7);

    INSERT dbo.InventoryItem(sku,name,item_type,unit_cost,unit_price,default_reorder_level,is_popular,supplier_id)
    SELECT c.sku,c.part_name,'Part',c.unit_cost,c.list_price,c.reorder_level,1,@supplier
    FROM @workshopCatalog c
    WHERE NOT EXISTS (SELECT 1 FROM dbo.InventoryItem i WHERE i.sku=c.sku);
    INSERT dbo.Part(item_id,part_no,category,warranty_months,is_warranty_eligible)
    SELECT i.item_id,c.sku,c.category,CASE WHEN c.warranty_eligible=1 THEN 12 ELSE 0 END,c.warranty_eligible
    FROM @workshopCatalog c JOIN dbo.InventoryItem i ON i.sku=c.sku
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Part p WHERE p.item_id=i.item_id);

    DROP TABLE IF EXISTS #WorkshopParts,#WorkshopStock,#WorkshopBalance;
    SELECT j.service_job_id,inv.invoice_id,w.branch_id,b.n branch_no,j.job_type,inv.issued_at completed_at,
        DATEADD(minute,20+(mix.selection%35),j.started_at) issued_at,i.item_id,i.unit_cost,i.default_reorder_level,
        i.name part_name, qty.consumed,qty.returned
    INTO #WorkshopParts
    FROM dbo.ServiceJob j
    JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
    JOIN #Branches b ON b.branch_id=w.branch_id
    JOIN dbo.Invoice inv ON inv.service_job_id=j.service_job_id AND inv.status='Paid'
    CROSS APPLY (SELECT TRY_CONVERT(int,SUBSTRING(j.job_no,6,15)) serial) s
    CROSS APPLY (SELECT (CONVERT(bigint,s.serial)*7919/17)%100 selection,
                        (CONVERT(bigint,s.serial)*5003/23)%100 detail) mix
    CROSS APPLY (SELECT CASE WHEN j.job_type='Repair' THEN
                        CASE WHEN mix.detail<68 THEN 'P4-WS-CLIP' ELSE 'P4-WS-GROMMET' END
                        ELSE CASE WHEN mix.detail<47 THEN 'P4-WS-SEAL' WHEN mix.detail<81 THEN 'P4-WS-TERMINAL' ELSE 'P4-WS-FUSE' END END sku,
                        CASE WHEN mix.detail%5=0 THEN 2 ELSE 1 END consumed,
                        CASE WHEN mix.detail%7=0 THEN 1 ELSE 0 END returned) qty
    JOIN dbo.InventoryItem i ON i.sku=qty.sku
    WHERE j.job_no LIKE 'JC-B-%' AND j.status='Closed'
      AND ((j.job_type='Repair' AND mix.selection<25) OR (j.job_type='Warranty' AND mix.selection<16))
      AND NOT EXISTS (SELECT 1 FROM dbo.ServiceJobPart p WHERE p.service_job_id=j.service_job_id);

    SELECT branch_id,item_id,MAX(unit_cost) unit_cost,MAX(default_reorder_level) reorder_level,
        SUM(consumed+returned)+MIN(2+(branch_no+item_id%5)%8) opening_quantity
    INTO #WorkshopStock FROM #WorkshopParts GROUP BY branch_id,item_id;

    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,remarks)
    SELECT s.item_id,s.branch_id,'Adjustment',s.opening_quantity,s.unit_cost,'20250925 04:00',N'Phase 4 workshop opening count'
    FROM #WorkshopStock s
    WHERE NOT EXISTS (SELECT 1 FROM dbo.BranchStock b WHERE b.branch_id=s.branch_id AND b.item_id=s.item_id);
    SET @partMovementsAdded=@@ROWCOUNT;

    INSERT dbo.ServiceJobPart(service_job_id,item_id,qty_issued,qty_consumed,qty_returned,unit_price,is_warranty_claim,issued_at)
    SELECT service_job_id,item_id,consumed+returned,consumed,returned,0,
        CASE WHEN job_type='Warranty' THEN 1 ELSE 0 END,issued_at FROM #WorkshopParts;
    SET @partJobsAdded=@@ROWCOUNT;

    INSERT dbo.StockMovement(item_id,branch_id,movement_type,quantity,unit_cost,moved_at,service_job_id,invoice_id)
    SELECT item_id,branch_id,'Issue',consumed+returned,unit_cost,issued_at,service_job_id,invoice_id FROM #WorkshopParts
    UNION ALL
    SELECT item_id,branch_id,'Return',returned,unit_cost,DATEADD(minute,20,issued_at),service_job_id,invoice_id
    FROM #WorkshopParts WHERE returned>0;
    SET @partMovementsAdded+=@@ROWCOUNT;

    INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,item_id,quantity,unit_price)
    SELECT invoice_id,2,'Part',
        CONCAT(part_name,CASE WHEN job_type='Warranty' THEN N' (warranty)' ELSE N' (included in repair charge)' END),
        item_id,consumed,0 FROM #WorkshopParts;

    INSERT dbo.FinancialTransaction(branch_id,txn_at,category,sub_category,direction,amount,service_job_id,description,posted_by_user_id)
    SELECT branch_id,completed_at,'Expense','WorkshopCost','Out',consumed*unit_cost,service_job_id,
        N'Phase 4 warranty parts consumed',@finance FROM #WorkshopParts WHERE job_type='Warranty';
    SET @warrantyCostsAdded=@@ROWCOUNT;

    IF EXISTS (
        SELECT 1 FROM (
            SELECT SUM(CASE m.movement_type WHEN 'Issue' THEN -m.quantity ELSE m.quantity END)
                OVER(PARTITION BY m.branch_id,m.item_id ORDER BY m.moved_at,m.movement_id ROWS UNBOUNDED PRECEDING) on_hand
            FROM dbo.StockMovement m JOIN #WorkshopStock s ON s.branch_id=m.branch_id AND s.item_id=m.item_id
        ) balance WHERE balance.on_hand<0
    ) THROW 50009,'Workshop seed movement would overdraw branch stock.',1;

    SELECT m.branch_id,m.item_id,
        SUM(CASE m.movement_type WHEN 'Issue' THEN -m.quantity ELSE m.quantity END) on_hand,
        MAX(m.moved_at) last_movement_at
    INTO #WorkshopBalance
    FROM dbo.StockMovement m JOIN #WorkshopStock s ON s.branch_id=m.branch_id AND s.item_id=m.item_id
    GROUP BY m.branch_id,m.item_id;

    UPDATE b SET qty_on_hand=s.on_hand,last_movement_at=s.last_movement_at
    FROM dbo.BranchStock b JOIN #WorkshopBalance s ON s.branch_id=b.branch_id AND s.item_id=b.item_id;

    INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,reorder_level,last_movement_at)
    SELECT b.branch_id,b.item_id,b.on_hand,s.reorder_level,b.last_movement_at
    FROM #WorkshopBalance b JOIN #WorkshopStock s ON s.branch_id=b.branch_id AND s.item_id=b.item_id
    WHERE NOT EXISTS (SELECT 1 FROM dbo.BranchStock x WHERE x.branch_id=b.branch_id AND x.item_id=b.item_id);
END;

COMMIT;
SELECT @partJobsAdded workshop_jobs_enriched,@partMovementsAdded workshop_movements_added,@warrantyCostsAdded warranty_costs_added;
SELECT @warrantyInvoices warranty_zero_balance_invoices_inserted;
SELECT @scale requested_percent,COUNT(*) previously_committed_bands FROM #Done;
CLOSE SYMMETRIC KEY SymKeyScms;
EXEC sys.sp_releaseapplock @Resource='SCMS Phase 4',@LockOwner='Session';
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF EXISTS (SELECT 1 FROM sys.openkeys WHERE key_name='SymKeyScms') CLOSE SYMMETRIC KEY SymKeyScms;
    EXEC sys.sp_releaseapplock @Resource='SCMS Phase 4',@LockOwner='Session';
    THROW;
END CATCH;
GO
