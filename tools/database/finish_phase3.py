"""Complete the generated Phase 3 sources. Uses only Python's standard library."""
from pathlib import Path
import json, re, sys
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/diagrams'))
from relational_model import load
_, tables = load()
def read(p): return (ROOT / p).read_text(encoding='utf-8')
def write(p, s): (ROOT / p).write_text(s, encoding='utf-8')

sql = read('db/02_tables.sql')
def unique(table, name, columns, predicate):
    global sql
    sql += f"IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.{table}') AND name=N'{name}') CREATE UNIQUE INDEX [{name}] ON dbo.[{table}] ({columns}) WHERE {predicate};\nGO\n"
unique('ApprovalRequest','UX_ApprovalRequest_ActiveBooking','request_type, booking_id',"booking_id IS NOT NULL AND status IN ('Pending','Approved')")
for typ, col in [('LowStock','item_id'),('LowVehicleStock','variant_id')]:
    unique('SystemAlert','UX_SystemAlert_'+typ,'branch_id, '+col, f"alert_type = '{typ}' AND acknowledged_at IS NULL")
# A stored hash must be a complete hexadecimal SHA2_256 representation.
for n, t in tables.items():
    for c in t['columns']:
        if c['name'].endswith('_hash') and c['type'] == 'CHAR(64)':
            name = f"CK_{n}_{c['name']}_hex"
            sql += f"IF OBJECT_ID(N'dbo.{name}',N'C') IS NULL ALTER TABLE dbo.[{n}] WITH CHECK ADD CONSTRAINT [{name}] CHECK ([{c['name']}] IS NULL OR (LEN([{c['name']}])=64 AND [{c['name']}] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9A-Fa-f]%'));\nGO\n"
sql = sql.replace('NOT (status = \'InProgress\') OR [driving_licence_enc] IS NOT NULL', "status NOT IN ('InProgress','Completed') OR [driving_licence_enc] IS NOT NULL")
write('db/02_tables.sql', sql)
func = '''USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
-- Callers validate the identifier domain before hashing. We remove common separators.
CREATE OR ALTER FUNCTION dbo.fn_HashText(@text nvarchar(100)) RETURNS char(64)
AS BEGIN RETURN CONVERT(char(64),HASHBYTES('SHA2_256',UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@text)),N'-',N''),N' ',N''))),2); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskCnic(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN RETURN CASE WHEN @text IS NULL THEN NULL WHEN LEN(@text)=15 AND @text LIKE N'[0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9]' THEN N'*****-*******-'+RIGHT(@text,1) ELSE N'[masked]' END; END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskPhone(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN
    DECLARE @digits nvarchar(100)=REPLACE(REPLACE(LTRIM(RTRIM(@text)),N'-',N''),N' ',N'');
    RETURN CASE WHEN @text IS NULL THEN NULL WHEN LEN(@digits)=11 AND @digits LIKE N'03%' AND @digits NOT LIKE N'%[^0-9]%' THEN N'*******'+RIGHT(@digits,4) ELSE N'[masked]' END;
END;
GO
-- The caller opens SymKeyScms on this connection. UDFs cannot open or close keys.
CREATE OR ALTER FUNCTION dbo.fn_EncryptText(@text nvarchar(100)) RETURNS varbinary(256)
AS BEGIN RETURN EncryptByKey(Key_GUID('SymKeyScms'),@text); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_DecryptText(@cipher varbinary(256)) RETURNS nvarchar(100)
AS BEGIN RETURN CONVERT(nvarchar(100),DecryptByKey(@cipher)); END;
GO
-- Invalid inputs return NULL. Explicit UTC evaluation time makes boundary tests repeatable.
CREATE OR ALTER FUNCTION dbo.fn_LeadScore(
 @inquiry_type varchar(10), @channel varchar(10), @payment_preference varchar(11),
 @lease_preapproved bit, @budget_pkr decimal(14,2), @list_price decimal(14,2),
 @inquiry_at datetime2(3), @as_of datetime2(3)) RETURNS tinyint
AS BEGIN
 IF @inquiry_type IS NULL OR @inquiry_type NOT IN ('Purchase','TestDrive','TradeIn','Service')
 OR @channel IS NULL OR @channel NOT IN ('WalkIn','CallCentre','Website','MobileApp')
 OR @payment_preference IS NULL OR @payment_preference NOT IN ('Cash','BankLease','Installment','Undecided')
 OR @lease_preapproved IS NULL OR (@lease_preapproved=1 AND @payment_preference<>'BankLease')
 OR @budget_pkr<0 OR @list_price<=0 OR @inquiry_at IS NULL OR @as_of IS NULL OR @inquiry_at>@as_of RETURN NULL;
 RETURN CASE @inquiry_type WHEN 'Purchase' THEN 30 WHEN 'TestDrive' THEN 25 WHEN 'TradeIn' THEN 20 ELSE 5 END
 + CASE @channel WHEN 'WalkIn' THEN 20 WHEN 'CallCentre' THEN 15 ELSE 10 END
 + CASE WHEN @payment_preference='Cash' OR (@payment_preference='BankLease' AND @lease_preapproved=1) THEN 15 WHEN @payment_preference IN ('BankLease','Installment') THEN 10 ELSE 0 END
 + CASE WHEN @budget_pkr>=@list_price THEN 20 WHEN @budget_pkr>=@list_price*0.9 THEN 10 ELSE 0 END
 + CASE WHEN @inquiry_at>DATEADD(hour,-24,@as_of) THEN 15 WHEN @inquiry_at>DATEADD(hour,-72,@as_of) THEN 8 WHEN @inquiry_at>DATEADD(day,-7,@as_of) THEN 3 ELSE 0 END;
END;
GO
'''
write('db/04_functions.sql', func)
# No user has key permissions or direct access to decrypting helpers.
rbac=read('db/05_db_roles.sql')
for role in ('admin','consultant','workshop','inventory','finance'):
    for fn in ('fn_HashText','fn_MaskCnic','fn_MaskPhone','fn_LeadScore'):
        rbac+=f'GRANT EXECUTE ON OBJECT::dbo.{fn} TO db_role_{role};\n'
    rbac+=f'DENY EXECUTE ON OBJECT::dbo.fn_DecryptText TO db_role_{role};\n'
    rbac+=f'DENY EXECUTE ON OBJECT::dbo.fn_EncryptText TO db_role_{role};\n'
write('db/05_db_roles.sql',rbac+'GO\n')
write('04_SQL/ddl.sql','\n'.join(read('db/'+f) for f in ['00_create_database.sql','01_security_setup.sql','02_tables.sql','03_lookup_data.sql','04_functions.sql','05_db_roles.sql']))
# Record every audited condition, including the future half of mixed-layer rules.
audit=json.loads(read('docs/design/constraint_audit.json'))
mapping=[]
for r in audit:
    n,c=r['table'],r['column']
    names=re.findall(r'ADD CONSTRAINT \[([^]]+)\] CHECK \(([^\n]+)',sql)
    matches=[name for name,p in names if name.startswith('CK_'+n+'_') and re.search(r'\b'+re.escape(c)+r'\b',p)]
    mapping.append(dict(r,phase3_constraints=matches,remaining=r['implementation'] if r['layer']!='Same-row CHECK' else 'None; same-row predicate implemented.'))
assert len(mapping)==224
assert all(r['phase3_constraints'] for r in mapping if r['layer']=='Same-row CHECK'), [r for r in mapping if r['layer']=='Same-row CHECK' and not r['phase3_constraints']]
write('docs/design/phase3_enforcement.json',json.dumps(mapping,indent=2)+'\n')
write('docs/design/phase3_pending_constraints.json',json.dumps([r for r in mapping if r['layer']!='Same-row CHECK'],indent=2)+'\n')
print('Completed Phase 3 sources and mapped all 224 conditions.')

test=read('db/tests/01_constraints_test.sql')
fixtures='''
BEGIN TRY
DECLARE @branch int=(SELECT MIN(branch_id) FROM dbo.Branch), @variant int=(SELECT MIN(variant_id) FROM dbo.Variant);
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
INSERT dbo.Employee(employee_no,first_name,last_name,cnic_enc,cnic_hash,email,job_title,branch_id,hire_date)
VALUES ('EMP-99999',N'Test',N'Only',EncryptByKey(Key_GUID('SymKeyScms'),N'99999-9999999-9'),dbo.fn_HashText(N'99999-9999999-9'),'phase3-test@example.invalid','SalesConsultant',@branch,'20200101');
CLOSE SYMMETRIC KEY SymKeyScms;
DECLARE @employee int=SCOPE_IDENTITY();
INSERT dbo.SalesConsultant(employee_id,specialization) VALUES (@employee,'NewCars');
INSERT dbo.AppUser(username,password_hash,employee_id,role_id) SELECT 'phase3_test', '$2b$'+REPLICATE('x',56),@employee,role_id FROM dbo.Role WHERE role_name='Administrator';
DECLARE @user int=SCOPE_IDENTITY();
INSERT dbo.Customer(first_name,last_name,city) VALUES (N'Test',N'Only','Islamabad');
DECLARE @customer int=SCOPE_IDENTITY();
INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at)
VALUES ('P3TEST12345678901','P3TESTENGINE',@variant,'White',2026,@branch,100,'20260101');
DECLARE @vehicle int=SCOPE_IDENTITY();
INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel) VALUES (@customer,@branch,@variant,'Purchase','WalkIn');
DECLARE @inquiry bigint=SCOPE_IDENTITY();
INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode)
VALUES ('BK-2026-999991',@inquiry,@vehicle,@employee,@branch,100,100,'Cash');
DECLARE @booking int=SCOPE_IDENTITY();
INSERT dbo.Inquiry(customer_id,preferred_branch_id,variant_id,inquiry_type,channel) VALUES (@customer,@branch,@variant,'Purchase','WalkIn');
DECLARE @inquiry2 bigint=SCOPE_IDENTITY();
UPDATE dbo.Branch SET manager_employee_id=@employee WHERE branch_id=@branch;
INSERT dbo.Invoice(invoice_no,booking_id,branch_id,issued_by_user_id) VALUES ('INV-2026-999991',@booking,@branch,@user);
DECLARE @invoice int=SCOPE_IDENTITY();
INSERT dbo.CustomerVehicle(customer_id,vehicle_id) VALUES (@customer,@vehicle);
DECLARE @cv int=SCOPE_IDENTITY(), @workshop int=(SELECT MIN(workshop_id) FROM dbo.Workshop);
INSERT dbo.ServiceJob(job_no,customer_vehicle_id,workshop_id,job_type,complaint,odometer_km,promised_at)
VALUES ('JC-2026-999991',@cv,@workshop,'Repair',N'Test',1,DATEADD(day,1,SYSUTCDATETIME()));
DECLARE @job int=SCOPE_IDENTITY();
INSERT dbo.Part(item_id,part_no,category) VALUES (@item,'P3TESTPART','Engine');
INSERT dbo.ServiceJobPart(service_job_id,item_id,qty_issued,unit_price) VALUES (@job,@item,1,10);
END TRY BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
'''
test=test.replace('DECLARE @passed int=0',fixtures+'\nDECLARE @passed int=0')
cases=[
('Duplicate chassis',"INSERT dbo.Vehicle(chassis_no,engine_no,variant_id,colour,model_year,current_branch_id,purchase_cost,received_at) VALUES ('P3TEST12345678901','P3OTHERENGINE',@variant,'White',2026,@branch,100,'20260101')",2627,'UQ_Vehicle_chassis_no'),
('Second active booking',"INSERT dbo.Booking(booking_no,inquiry_id,vehicle_id,consultant_id,branch_id,list_price_at_booking,agreed_price,payment_mode) VALUES ('BK-2026-999992',@inquiry2,@vehicle,@employee,@branch,100,100,'Cash')",2601,'UX_Booking_ActiveVehicle'),
('Duplicate nonnull manager',"UPDATE dbo.Branch SET manager_employee_id=@employee WHERE branch_id=(SELECT MAX(branch_id) FROM dbo.Branch)",2601,'UX_Branch_manager_employee_id'),
('Negative consumed quantity','UPDATE dbo.ServiceJobPart SET qty_consumed=-1 WHERE service_job_id=@job',547,'CK_ServiceJobPart_qty_consumed'),
('Consumed exceeds issued','UPDATE dbo.ServiceJobPart SET qty_consumed=2 WHERE service_job_id=@job',547,'CK_ServiceJobPart_qty_consumed'),
('Invalid invoice source','UPDATE dbo.Invoice SET booking_id=NULL WHERE invoice_id=@invoice',547,'CK_Invoice_conditional'),
('Wrong discount sign',"INSERT dbo.InvoiceLine(invoice_id,line_no,line_type,description,quantity,unit_price) VALUES (@invoice,1,'Discount',N'Test',1,10)",547,'CK_InvoiceLine_conditional'),
('Duplicate composite bay key','INSERT dbo.ServiceBay(workshop_id,bay_no) SELECT @workshop,MIN(bay_no) FROM dbo.ServiceBay WHERE workshop_id=@workshop',2627,'PK_ServiceBay'),
('Missing composite bay reference','UPDATE dbo.ServiceJob SET bay_no=250 WHERE service_job_id=@job',547,'FK_ServiceJob_ServiceBay'),
('Malformed hash',"UPDATE dbo.Employee SET cnic_hash=REPLICATE('Z',64) WHERE employee_id=@employee",547,'CK_Employee_cnic_hash_hex')]
extra=''
for label,stmt,number,name in cases:
    extra+=f"SAVE TRAN test_case;\nBEGIN TRY\n{stmt};\nSET @failed+=1; PRINT 'FAIL {label}: accepted';\nEND TRY BEGIN CATCH\nIF ERROR_NUMBER()={number} AND CHARINDEX('{name}',ERROR_MESSAGE())>0 BEGIN SET @passed+=1; PRINT 'PASS {label}'; END ELSE BEGIN SET @failed+=1; PRINT 'FAIL {label}: wrong constraint'; END;\nSELECT '{name}' expected_constraint,ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;\nEND CATCH;\nROLLBACK TRAN test_case;\n"
test=test.replace('ROLLBACK;\nSELECT 14 attempted',extra+'ROLLBACK;\nSELECT '+str(14+len(cases))+' attempted')
write('db/tests/01_constraints_test.sql',test)
