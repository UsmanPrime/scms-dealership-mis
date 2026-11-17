from pathlib import Path
import sys,json,re
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/diagrams'))
from relational_model import load
_,tables=load()
audit=json.loads((ROOT/'docs/design/constraint_audit.json').read_text())
head='USE ScmsDB;\nGO\nSET ANSI_NULLS ON;\nSET QUOTED_IDENTIFIER ON;\nSET ANSI_PADDING ON;\nSET ANSI_WARNINGS ON;\nSET CONCAT_NULL_YIELDS_NULL ON;\nSET ARITHABORT ON;\nSET NUMERIC_ROUNDABORT OFF;\nGO\n'
def write(p,s): (ROOT/p).write_text(s,encoding='utf-8')
def q(s):return "N'"+s.replace("'","''")+"'"
def cols(cs):return ', '.join('['+c+']' for c in cs)
sql=head
for n,t in tables.items():
 lines=[]
 for c in t['columns']:
  typ=c['type'].replace('INT IDENTITY','INT IDENTITY(1,1)')
  d=c['default']; default=''
  if d and d not in ('automatic','copied from default_reorder_level'):default=f" CONSTRAINT [DF_{n}_{c['name']}] DEFAULT ({d})"
  lines.append(f"    [{c['name']}] {typ} {'NULL' if c['null']=='Y' else 'NOT NULL'}{default}")
 lines.append(f'    CONSTRAINT [PK_{n}] PRIMARY KEY ({cols(t["pk"])})')
 sql+=f"IF OBJECT_ID(N'dbo.{n}', N'U') IS NULL\nBEGIN\nCREATE TABLE dbo.[{n}] (\n"+',\n'.join(lines)+'\n);\nEND;\nGO\n'
for n,t in tables.items():
 seen=set()
 for fc,p,pc,*_ in t['fks']:
  if n=='ServiceJob' and p=='ServiceBay':
   fc=['workshop_id','bay_no'];pc=['workshop_id','bay_no']
  else:fc=[fc];pc=[pc]
  key=(tuple(fc),p)
  if key in seen:continue
  seen.add(key)
  name=f'FK_{n}_{p}'+('_'+fc[0] if sum(f[1]==p for f in t['fks'])>1 and p!='ServiceBay' else '')
  sql+=f"IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'{name}')\nALTER TABLE dbo.[{n}] WITH CHECK ADD CONSTRAINT [{name}] FOREIGN KEY ({cols(fc)}) REFERENCES dbo.[{p}] ({cols(pc)}) ON DELETE NO ACTION ON UPDATE NO ACTION;\nGO\n"
compound={'VehicleModel':['make_id','model_name'],'Variant':['model_id','variant_name'],'BranchBudget':['branch_id','budget_month','budget_category'],'ConsultantAssignment':['inquiry_id','consultant_id','assigned_at']}
def unique(n,cs,f=None,label=None):
 global sql
 name=label or ('UX_' if f else 'UQ_')+n+'_'+'_'.join(cs)
 if f:sql+=f"IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.{n}') AND name=N'{name}') CREATE UNIQUE INDEX [{name}] ON dbo.[{n}] ({cols(cs)}) WHERE {f};\nGO\n"
 else:sql+=f"IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name=N'{name}') ALTER TABLE dbo.[{n}] ADD CONSTRAINT [{name}] UNIQUE ({cols(cs)});\nGO\n"
for n,t in tables.items():
 for c in t['columns']:
  if 'UNIQUE' in c['kind'] and 'with ' not in c['kind'] and 'part of UNIQUE' not in c['kind']:
   unique(n,[c['name']],f"[{c['name']}] IS NOT NULL" if c['null']=='Y' else None)
for n,cs in compound.items():unique(n,cs)
unique('Booking',['vehicle_id'],"status IN ('Pending','Confirmed')",'UX_Booking_ActiveVehicle')
unique('CustomerPhone',['customer_id'],'is_primary = 1','UX_CustomerPhone_Primary')
unique('ConsultantAssignment',['inquiry_id'],'ended_at IS NULL','UX_ConsultantAssignment_OpenInquiry')
unique('ServiceJob',['workshop_id','bay_no'],"bay_no IS NOT NULL AND status IN ('InProgress','WaitingParts')",'UX_ServiceJob_ActiveBay')
# Each emitted check has an explicit predicate. Untranslated descriptions are recorded for review.
pending=[]; checks=[]
for r in audit:
 n,c,rule=r['table'],r['column'],r['declared_rule'];base=rule.split(';')[0];expr=None
 if base.startswith(('IN (','LIKE ','BETWEEN ')):expr=f'[{c}] {base}'
 elif re.fullmatch(r'(>=|>|<|<=|<>) (\d+|\w+|\x27[^\x27]+\x27)',base):
  expr=f'[{c}] {base}'
  rhs=base.split(' ',1)[1]
  if rhs in [x['name'] for x in tables[n]['columns']] and next(x for x in tables[n]['columns'] if x['name']==rhs)['null']=='Y':expr=f'[{rhs}] IS NOT NULL AND ({expr})'
 elif base.startswith('LEN = '):expr=f'LEN([{c}]) = '+base[6:]
 elif base.startswith('LEN BETWEEN '):expr=f'LEN([{c}]) '+base[4:]
 elif base.startswith('LEN >= '):expr=f'LEN([{c}]) '+base[4:]
 elif base.startswith(('LEN(','ISJSON(','DAY(','qty_consumed >=','quantity <>')):expr=base
 elif n=='BranchStock' and c in ('qty_on_hand','qty_reserved'):expr='qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_reserved <= qty_on_hand'
 elif 'status list' in base or 'same list' in base:
  target={'ConsultantStatusHistory':'SalesConsultant','InquiryStatusHistory':'Inquiry','VehicleStatusHistory':'Vehicle'}[n]
  domain=next(x['check'] for x in tables[target]['columns'] if x['name'] in ('status','availability_status'))
  expr=f'[{c}] {domain}'
 if expr:
  # Parenthetical explanations are not SQL.
  expr=re.sub(r' \(a refund.*','',expr)
  nullable=next(x for x in tables[n]['columns'] if x['name']==c)['null']=='Y'
  if nullable:expr=f'[{c}] IS NULL OR ({expr})'
  name=f'CK_{n}_{c}'
  sql+=f"IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'{name}') ALTER TABLE dbo.[{n}] WITH CHECK ADD CONSTRAINT [{name}] CHECK ({expr});\nGO\n"
  checks.append((n,c,expr))
 if not expr or ';' in rule or ' when ' in rule or ' only ' in rule:pending.append(r)
write('db/02_tables.sql',sql)
write('docs/design/phase3_pending_constraints.json',json.dumps(pending,indent=2)+'\n')
print('Generated',len(tables),'tables',sum(len(t['columns']) for t in tables.values()),'columns;',len(checks),'baseline checks;',len(pending),'conditions need explicit review')

# Add the conditional predicates separately from value domains.
extra={
'Employee':"hire_date >= '20000101'",
'Inquiry':"(variant_id IS NOT NULL OR inquiry_type = 'Service') AND (lease_preapproved = 0 OR payment_preference = 'BankLease')",
'Booking':"discount_amount >= 0 AND discount_amount < agreed_price AND trade_in_credit >= 0 AND (trade_in_valuation_id IS NOT NULL OR trade_in_credit = 0)",
'Vehicle':"condition = 'New' OR asking_price IS NOT NULL",
'ProcurementOrderLine':"(item_id IS NOT NULL AND variant_id IS NULL) OR (item_id IS NULL AND variant_id IS NOT NULL)",
'CustomerVehicle':"((vehicle_id IS NOT NULL AND variant_id IS NULL) OR (vehicle_id IS NULL AND variant_id IS NOT NULL)) AND (vehicle_id IS NULL OR chassis_no IS NULL)",
'Invoice':"(booking_id IS NOT NULL AND service_job_id IS NULL) OR (booking_id IS NULL AND service_job_id IS NOT NULL)",
'InvoiceLine':"(line_type IN ('Discount','TradeInCredit') AND unit_price < 0) OR (line_type NOT IN ('Discount','TradeInCredit') AND unit_price >= 0)",
'Payment':"amount > 0 AND ((method = 'BankLease' AND payment_type = 'LeaseDisbursement') OR (method <> 'BankLease' AND payment_type <> 'LeaseDisbursement')) AND ((lease_reference_enc IS NULL AND lease_reference_hash IS NULL) OR (lease_reference_enc IS NOT NULL AND lease_reference_hash IS NOT NULL))",
'Customer':"(cnic_enc IS NULL AND cnic_hash IS NULL) OR (cnic_enc IS NOT NULL AND cnic_hash IS NOT NULL)",
'FinancialTransaction':"(reverses_txn_id IS NOT NULL OR (category = 'Sale' AND direction = 'In') OR (category <> 'Sale' AND direction = 'Out')) AND ((category='Sale' AND sub_category IN ('VehicleSale','BookingAdvance','ServiceBilling','AccessorySale','PartsSale')) OR (category='Expense' AND sub_category IN ('Transport','Commission','WorkshopCost','Other')) OR (category='Procurement' AND sub_category IN ('ManufacturerProcurement','PartsProcurement','TradeInPurchase')) OR (category='Refund' AND sub_category='BookingRefund'))",
'ApprovalAction':"action NOT IN ('Rejected','Commented') OR (comment IS NOT NULL AND LEN(LTRIM(RTRIM(comment))) > 0)"
}
for r in pending:
 n,c,rule=r['table'],r['column'],r['declared_rule']
 cond=re.search(r'NOT NULL (exactly when|only when|when|once) (.*)',rule)
 if cond:
  mode,p=cond.groups();p=p.replace('status is InProgress',"status = 'InProgress'")
  if p=='ended_at is NOT NULL':p='ended_at IS NOT NULL'
  if mode=='exactly when':e=f'(({p}) AND [{c}] IS NOT NULL) OR (NOT ({p}) AND [{c}] IS NULL)'
  elif mode=='only when':e=f'[{c}] IS NULL OR ({p})'
  else:e=f'NOT ({p}) OR [{c}] IS NOT NULL'
  extra[n]=f'({extra[n]}) AND ({e})' if n in extra else e
for n,e in extra.items():
 name='CK_'+n+'_conditional'
 sql+=f"IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name=N'{name}') ALTER TABLE dbo.[{n}] WITH CHECK ADD CONSTRAINT [{name}] CHECK ({e});\nGO\n"
write('db/02_tables.sql',sql)
manifest=json.loads((ROOT/'docs/design/permission_seed_manifest.json').read_text())
roles=['db_role_admin','db_role_consultant','db_role_workshop','db_role_inventory','db_role_finance']
seed=head+'SET XACT_ABORT ON;\nBEGIN TRAN;\n'
def insert(n,values,key):
 global seed
 names=list(values)
 seed+=f"IF NOT EXISTS (SELECT 1 FROM dbo.[{n}] WHERE {key}) INSERT dbo.[{n}] ({cols(names)}) VALUES ({', '.join(values.values())});\n"
for r,db in zip(manifest['roles'],roles):insert('Role',dict(role_name=q(r),db_role_name=q(db),description=q(r)),f'role_name={q(r)}')
for p in manifest['permissions']:insert('Permission',{k:q(p[k]) for k in ('code','module','crud_type','description')},f"code={q(p['code'])}")
for g in manifest['role_permissions']:
 r=f"(SELECT role_id FROM dbo.Role WHERE role_name={q(g['role_name'])})";p=f"(SELECT permission_id FROM dbo.Permission WHERE code={q(g['permission_code'])})"
 insert('RolePermission',dict(role_id=r,permission_id=p,granted_at="'20261117'"),f'role_id={r} AND permission_id={p}')
entity=None
for line in (ROOT/'docs/design/conceptual_model.md').read_text(encoding='utf-8').splitlines():
 hit=re.match(r'### 5\.\d+ (\w+)',line)
 if hit:entity=hit[1]
 if line.startswith('## 6.'):break
 if entity and line.startswith('| ') and not line.startswith('| From'):
  cs=[x.strip() for x in line.strip('|').split('|')]
  if len(cs)!=3:continue
  fr,to,by=cs
  if 'fully_paid_at' in to:continue
  for f in fr.split(', '):
   for dest in to.split(', '):
    insert('StatusTransition',dict(entity_name=q(entity),from_status=q(f),to_status=q(dest),performed_by=q((re.search(r'(?:usp_|trg_)\w+',by)[0] if re.search(r'(?:usp_|trg_)\w+',by) else 'Administrator')[:80])),f'entity_name={q(entity)} AND from_status={q(f)} AND to_status={q(dest)}')
for typ,role,amount in [('Discount','Administrator','NULL'),('Transfer','InventoryManager','NULL'),('Refund','FinanceOfficer','NULL'),('Procurement','FinanceOfficer','2000000')]:
 insert('ApprovalPolicy',dict(request_type=q(typ),threshold_amount=amount,approver_role_id=f'(SELECT role_id FROM dbo.Role WHERE role_name={q(role)})'),f'request_type={q(typ)}')
seed+='COMMIT;\nGO\n'
write('db/03_lookup_data.sql',seed)
security=head+'''IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='##MS_DatabaseMasterKey##')
BEGIN
    DECLARE @password nvarchar(128)=CONVERT(nvarchar(128),SESSION_CONTEXT(N'scms_dev_key_password'));
    IF @password IS NULL THROW 50001, 'Initialize the development key password on this connection.', 1;
    DECLARE @sql nvarchar(max)=N'CREATE MASTER KEY ENCRYPTION BY PASSWORD = '+QUOTENAME(@password,CHAR(39))+N';';
    EXEC sys.sp_executesql @sql;
END;
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name='CertScms')
    CREATE CERTIFICATE CertScms WITH SUBJECT='SCMS development data protection';
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='SymKeyScms')
    CREATE SYMMETRIC KEY SymKeyScms WITH ALGORITHM=AES_256 ENCRYPTION BY CERTIFICATE CertScms;
GO
'''
write('db/01_security_setup.sql',security)
rbac=head
for role in roles:
 user=role.replace('db_role_','test_')
 rbac+=f"IF DATABASE_PRINCIPAL_ID(N'{role}') IS NULL CREATE ROLE [{role}] AUTHORIZATION dbo;\nIF DATABASE_PRINCIPAL_ID(N'{user}') IS NULL CREATE USER [{user}] WITHOUT LOGIN;\nALTER ROLE [{role}] ADD MEMBER [{user}];\n"
 for n in tables:rbac+=f'DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.[{n}] TO [{role}];\n'
 for n in ('Make','VehicleModel','Variant','Role','Permission','StatusTransition'):
  rbac+=f'REVOKE SELECT ON OBJECT::dbo.[{n}] FROM [{role}];\nGRANT SELECT ON OBJECT::dbo.[{n}] TO [{role}];\n'
 rbac+=f'DENY VIEW DEFINITION ON SYMMETRIC KEY::SymKeyScms TO [{role}];\n'
rbac+='DENY SELECT ON OBJECT::dbo.Vehicle (purchase_cost) TO db_role_consultant;\nGO\n'
write('db/05_db_roles.sql',rbac)
write('db/04_functions.sql',head+'''CREATE OR ALTER FUNCTION dbo.fn_HashText(@text nvarchar(100)) RETURNS char(64)
AS BEGIN RETURN CONVERT(char(64),HASHBYTES('SHA2_256',@text),2); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskCnic(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN RETURN CASE WHEN @text IS NULL THEN NULL ELSE N'*****-*******-'+RIGHT(@text,1) END; END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskPhone(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN RETURN CASE WHEN @text IS NULL THEN NULL ELSE N'*******'+RIGHT(@text,4) END; END;
GO
''')

import secrets
p=ROOT/'db/security.local.sql'
if not p.exists():p.write_text("EXEC sys.sp_set_session_context @key=N'scms_dev_key_password', @value=N'"+secrets.token_urlsafe(48)+"';\nGO\n")

# Reference data only. Business records belong to Phase 4.
seed=seed.replace('COMMIT;\nGO\n','')
for name,country,assembler,model,variant,cc,price in [('Toyota','Japan','Indus Motor','Corolla','Altis X',1598,6000000),('Honda','Japan','Honda Atlas','City','Aspire',1497,5800000),('Suzuki','Japan','Pak Suzuki','Swift','GLX CVT',1197,4700000)]:
 insert('Make',dict(name=q(name),country_of_origin=q(country),local_assembler=q(assembler)),f'name={q(name)}')
 make=f'(SELECT make_id FROM dbo.Make WHERE name={q(name)})'
 insert('VehicleModel',dict(make_id=make,model_name=q(model),body_type=q('Hatchback' if name=='Suzuki' else 'Sedan'),segment=q('Passenger')),f'make_id={make} AND model_name={q(model)}')
 mid=f'(SELECT model_id FROM dbo.VehicleModel WHERE make_id={make} AND model_name={q(model)})'
 insert('Variant',dict(model_id=mid,variant_name=q(variant),engine_cc=str(cc),fuel_type=q('Petrol'),transmission=q('CVT'),list_price=str(price)),f'model_id={mid} AND variant_name={q(variant)}')
for code,city,street in [('ISB-01','Islamabad','Blue Area'),('RWP-01','Rawalpindi','Murree Road'),('LHR-01','Lahore','Jail Road')]:
 insert('Branch',dict(branch_code=q(code),name=q('SCMS '+city),street=q(street),city=q(city),opened_on="'20200101'"),f'branch_code={q(code)}')
 bid=f'(SELECT branch_id FROM dbo.Branch WHERE branch_code={q(code)})'
 insert('Workshop',dict(branch_id=bid,name=q(city+' Workshop')),f'branch_id={bid}')
 wid=f'(SELECT workshop_id FROM dbo.Workshop WHERE branch_id={bid})'
 for bay in range(1,4):insert('ServiceBay',dict(workshop_id=wid,bay_no=str(bay)),f'workshop_id={wid} AND bay_no={bay}')
seed+='COMMIT;\nGO\n';write('db/03_lookup_data.sql',seed)
# The combined submission is always copied from the numbered sources.
write('04_SQL/ddl.sql','\n'.join((ROOT/'db'/f).read_text() for f in ['00_create_database.sql','01_security_setup.sql','02_tables.sql','03_lookup_data.sql','04_functions.sql','05_db_roles.sql']))
validation=head+'''SET NOCOUNT ON;
SELECT CONVERT(varchar(128),@@SERVERNAME) server_name, CONVERT(varchar(80),SERVERPROPERTY('Edition')) edition, CONVERT(varchar(30),SERVERPROPERTY('ProductVersion')) version, ORIGINAL_LOGIN() original_login, DB_NAME() database_name;
SELECT COUNT(*) tables FROM sys.tables WHERE is_ms_shipped=0;
SELECT COUNT(*) columns FROM sys.columns WHERE object_id IN (SELECT object_id FROM sys.tables WHERE is_ms_shipped=0);
SELECT COUNT(*) primary_keys FROM sys.key_constraints WHERE type='PK';
SELECT COUNT(*) foreign_keys FROM sys.foreign_keys;
SELECT COUNT(*) checks FROM sys.check_constraints;
SELECT COUNT(*) defaults FROM sys.default_constraints;
SELECT name,filter_definition FROM sys.indexes WHERE is_unique=1 AND has_filter=1 ORDER BY name;
SELECT COUNT(*) permissions FROM dbo.Permission;
SELECT r.role_name,COUNT(*) grants FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id GROUP BY r.role_name;
SELECT name,algorithm_desc,key_length FROM sys.symmetric_keys;
SELECT name,subject FROM sys.certificates WHERE name='CertScms';
SELECT name,type_desc FROM sys.database_principals WHERE name LIKE 'db_role_%' OR name LIKE 'test_%';
'''
validation+='DECLARE @expected TABLE(role_name varchar(30), code varchar(100));\nINSERT @expected VALUES\n'+',\n'.join('('+q(g['role_name'])+','+q(g['permission_code'])+')' for g in manifest['role_permissions'])+';\n'
validation+='''SELECT 'missing' difference,* FROM (SELECT * FROM @expected EXCEPT SELECT r.role_name,p.code FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id JOIN dbo.Permission p ON p.permission_id=rp.permission_id) d;
SELECT 'extra' difference,* FROM (SELECT r.role_name,p.code FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id JOIN dbo.Permission p ON p.permission_id=rp.permission_id EXCEPT SELECT * FROM @expected) d;
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
DECLARE @plain nvarchar(100)=N'12345-1234567-1', @enc varbinary(256);
SET @enc=EncryptByKey(Key_GUID('SymKeyScms'),@plain);
SELECT CASE WHEN @enc IS NOT NULL AND CONVERT(nvarchar(100),DecryptByKey(@enc))=@plain THEN 'PASS' ELSE 'FAIL' END encryption_roundtrip,
CASE WHEN dbo.fn_HashText(@plain)=dbo.fn_HashText(N'12345-1234567-1') AND dbo.fn_HashText(@plain)<>dbo.fn_HashText(N'other') THEN 'PASS' ELSE 'FAIL' END hash_equality,
CASE WHEN @enc<>CONVERT(varbinary(256),@plain) THEN 'PASS' ELSE 'FAIL' END ciphertext_differs;
CLOSE SYMMETRIC KEY SymKeyScms;
GO
'''
for role in roles:
 user=role.replace('db_role_','test_')
 validation+=f"EXECUTE AS USER=N'{user}';\nSELECT USER_NAME() test_user, HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT') allowed_catalogue_read, HAS_PERMS_BY_NAME('dbo.Customer','OBJECT','SELECT') forbidden_customer_read, HAS_PERMS_BY_NAME('dbo.Vehicle','OBJECT','SELECT','purchase_cost','COLUMN') forbidden_cost_read;\nBEGIN TRY SELECT TOP (1) name FROM dbo.Make; PRINT 'Allowed catalogue SELECT succeeded'; END TRY BEGIN CATCH PRINT ERROR_MESSAGE(); END CATCH;\nBEGIN TRY SELECT TOP (1) first_name FROM dbo.Customer; PRINT 'FAIL: customer access allowed'; END TRY BEGIN CATCH SELECT ERROR_NUMBER() denied_error,ERROR_MESSAGE() denied_message; END CATCH;\nREVERT;\nGO\n"
write('db/tests/02_catalog_security_test.sql',validation)
tests=[
('Invalid role domain',"UPDATE dbo.Role SET role_name='Unknown' WHERE role_name='Administrator'",547,'CK_Role_role_name'),
('Invalid CRUD letter',"UPDATE dbo.Permission SET crud_type='X' WHERE code='alert.read'",547,'CK_Permission_crud_type'),
('Duplicate permission code',"INSERT dbo.Permission(code,module,crud_type,description) SELECT code,module,crud_type,description FROM dbo.Permission WHERE code='alert.read'",2627,'UQ_Permission_code'),
('Duplicate branch natural key',"INSERT dbo.Branch(branch_code,name,street,city,opened_on) SELECT branch_code,name,street,city,opened_on FROM dbo.Branch WHERE branch_code='ISB-01'",2627,'UQ_Branch_branch_code'),
('Invalid branch type',"UPDATE dbo.Branch SET branch_type='Other' WHERE branch_code='ISB-01'",547,'CK_Branch_branch_type'),
('Negative variant price',"UPDATE dbo.Variant SET list_price=-1",547,'CK_Variant_list_price'),
('Invalid variant fuel',"UPDATE dbo.Variant SET fuel_type='Water'",547,'CK_Variant_fuel_type'),
('Invalid model FK',"UPDATE dbo.Variant SET model_id=-1",547,'FK_Variant_VehicleModel'),
('Invalid engine capacity',"UPDATE dbo.Variant SET engine_cc=1",547,'CK_Variant_engine_cc'),
('Invalid workshop hours',"UPDATE dbo.Workshop SET closing_time='08:00'",547,'CK_Workshop_closing_time'),
('Invalid bay status',"UPDATE dbo.ServiceBay SET bay_status='Invalid'",547,'CK_ServiceBay_bay_status'),
('Negative approval threshold',"UPDATE dbo.ApprovalPolicy SET threshold_amount=-1",547,'CK_ApprovalPolicy_threshold_amount'),
('Negative on hand stock',"UPDATE dbo.BranchStock SET qty_on_hand=-1",547,'CK_BranchStock_qty_on_hand'),
('Reserved exceeds on hand',"UPDATE dbo.BranchStock SET qty_reserved=2",547,'CK_BranchStock_qty_on_hand')]
test=head+'''SET NOCOUNT ON;
SET XACT_ABORT OFF;
BEGIN TRAN;
INSERT dbo.InventoryItem(sku,name,item_type,unit_of_measure,unit_cost,unit_price,default_reorder_level) VALUES ('TEST-P3-ROLLBACK','Test part','Part','Piece',100,150,0);
DECLARE @item int=SCOPE_IDENTITY();
INSERT dbo.BranchStock(branch_id,item_id,qty_on_hand,qty_reserved,reorder_level) SELECT TOP (1) branch_id,@item,1,0,0 FROM dbo.Branch;
DECLARE @passed int=0,@failed int=0;
'''
for label,statement,num,name in tests:
 test+=f"SAVE TRAN test_case;\nBEGIN TRY\n{statement};\nSET @failed+=1; PRINT {q('FAIL '+label+': operation accepted')};\nEND TRY\nBEGIN CATCH\nIF ERROR_NUMBER()={num} AND ERROR_MESSAGE() LIKE '%{name}%' BEGIN SET @passed+=1; PRINT {q('PASS '+label)}; END ELSE BEGIN SET @failed+=1; PRINT {q('FAIL '+label+': wrong error')}; END;\nSELECT {num} expected_error, {q(name)} expected_constraint, ERROR_NUMBER() actual_error,ERROR_MESSAGE() actual_message;\nEND CATCH;\nROLLBACK TRAN test_case;\n"
test+="ROLLBACK;\nSELECT "+str(len(tests))+" attempted,@passed passed,@failed failed;\nSELECT COUNT(*) remaining_test_rows FROM dbo.InventoryItem WHERE sku='TEST-P3-ROLLBACK';\nIF @failed>0 THROW 50002, 'Phase 3 constraint test failure.', 1;\nGO\n"
write('db/tests/01_constraints_test.sql',test)

import runpy
runpy.run_path(str(ROOT/'tools/database/finish_phase3.py'))
