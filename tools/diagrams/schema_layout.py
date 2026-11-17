"""Generate mapping, full dictionary and horizontal textbook schema rows."""
from pathlib import Path
from html import escape
import json
import sys
import drawio as d
from relational_model import load,ROOT

def step(m,n):
    if n not in m.entities: return 6 if n=='CustomerPhone' else 5
    e=m.entities[n]; return 2 if e.weak else 8 if e.superclass else 1

def row(sid,x,y,name,cols,reference=False,widths=None):
    widths=widths or [max(180,len(c['name'])*7+30) for c in cols]
    group=d.Shape(sid,'table',x,y,(0 if reference else 210)+sum(widths),70 if reference else 40,'',d.BASE)
    if not reference: group.children.append(d.Shape(sid+'.relation_name','row',x,y,210,40,escape(name),d.BASE+'fontSize=12;'))
    else: group.children.append(d.Shape(sid+'.label','row',x,y+40,sum(widths),30,escape(name+' [ref]'),d.BASE+'fontSize=12;'))
    group.meta['cols']={}; cx=x+(0 if reference else 210)
    for c,w in zip(cols,widths):
        label=c['name']+('<br>FK' if c.get('fk') and not reference else '')
        sh=d.Shape(sid+'.'+c['name'],'row',cx,y,w,40,label,d.BASE+'fontSize=11;'+('fontStyle=4;' if c['pk'] else ''))
        group.children.append(sh); group.meta['cols'][c['name']]=sh; cx+=w
    return group

def main():
    m,tables=load(); dictionary=['# SCMS relational schema data dictionary\n','We mapped the corrected conceptual model into 50 relations. The companion Relational_Schema.pdf contains five actual schema diagram pages. Relational_Schema_Tables.pdf contains this full dictionary.\n','Money is DECIMAL(14,2), timestamps are UTC DATETIME2(3), ciphertext is VARBINARY(256), hashes are CHAR(64), and Vehicle.row_ver is ROWVERSION. IDENTITY is a key generation property, not a separate column. SQL DDL is deferred to Phase 3.\n']
    mapping=['# ER and EER to relational mapping\n','We follow the Elmasri and Navathe mapping sequence. The local course chapters 3, 4, 5, 9, normalization slides and Lecture 8 were not present in the repository. We used the project documents and corrected ERD. No new n-ary relationship or surrogate key was invented.\n']
    for st,title in [(1,'Regular entities'),(2,'Weak entities'),(3,'Binary 1:1 relationships'),(4,'Binary 1:N relationships'),(5,'Binary M:N relationships'),(6,'Multivalued phone'),(7,'N-ary relationships'),(8,'EER specialization')]:
        mapping.append(f'## Step {st}. {title}\n')
        if st in (1,2,5,6,8):
            if st==1: mapping.append('We create 39 regular relations. Composite name and address components become atomic columns. Unstored derived attributes stay outside physical rows. Natural keys remain alternate keys; stable integer identifiers keep references narrow. StatusTransition retains its three-column natural primary key.\n')
            if st==2: mapping.append('We copy the owner key and combine it with the partial key: HAS_BAY gives ServiceBay(workshop_id,bay_no), ITEMISES gives InvoiceLine(invoice_id,line_no), and CONTAINS gives ProcurementOrderLine(procurement_order_id,line_no). The owner FK is mandatory. No extra identity is needed.\n')
            if st==5: mapping.append('GRANTS becomes RolePermission(role_id,permission_id,granted_at). STOCKS becomes BranchStock(branch_id,item_id, quantities and reorder facts). USES becomes ServiceJobPart(service_job_id,item_id, issued/consumed/returned quantities, price, warranty and issue facts). Each pair is the composite PK because its attributes describe that pair.\n')
            if st==6: mapping.append('CustomerPhone uses (customer_id,phone_hash) as PK. The hash identifies a number within one customer without putting random ciphertext in the key. phone_enc, phone_type and is_primary belong to this pair. customer_id references Customer. A filtered unique index on customer_id WHERE is_primary = 1 permits at most one primary phone.\n')
            if st==8: mapping.append('We choose option 8A for all three specializations: retain a relation for the superclass and each subclass. Employee/SalesConsultant is disjoint and partial; Vehicle/UsedVehicleDetail is disjoint and partial; InventoryItem/Part/Accessory is disjoint and total. Subclass PKs are also superclass FKs. PK/FK constraints ensure existence and at most one row in each subclass. They do not enforce discriminator agreement or total/disjoint membership across Part and Accessory. Procedures and set based triggers must enforce those constraints. 8B loses nonmember rows in partial specializations; 8C creates nullable subtype columns; 8D is unnecessary for these disjoint types.\n')
            for n,t in tables.items():
                if step(m,n)!=st: continue
                entity=m.entities.get(n)
                key_notes=''
                if entity:
                    section=Path(model_path()).read_text(encoding='utf-8').split('#### '+entity.code+' '+n+' ',1)[1].split('#### ',1)[0]
                    key_notes=' '.join(x for x in section.splitlines() if x.startswith(('Natural key','Surrogate:','Key:')))
                mapping.append(f"- {n}: PK ({', '.join(t['pk'])}); transferred columns: {', '.join(c['name'] for c in t['columns'])}. {key_notes}\n")
        if st in (3,4):
            mapping.append('The FK is placed in the dependent or many-side row. A NOT NULL FK enforces that row\'s mandatory parent. It cannot force a parent to have a child; minimum child counts need transaction-level procedures or triggers. Nullable 1:1 FKs require filtered unique indexes WHERE column IS NOT NULL, including R02, R70, R95 and R107.\n' if st==3 else 'R03 maps AppUser.employee_id NOT NULL to Employee.employee_id without uniqueness: an employee can own many separate accounts.\n')
            mapping.append('| Relationship | FK placement | NULL | Enforcement and reason |\n|---|---|---|---|')
            for n,t in tables.items():
                if n not in m.entities: continue
                for a in m.entities[n].attrs:
                    if not a.is_fk or a.fk_isa: continue
                    target,r=m.fk_target(n,a)
                    if not r or r.isa or r.a==r.b or (r.ratio=='1:1')!=(st==3): continue
                    if r.ratio=='M:N': continue
                    mapping.append(f"| {r.rid} {r.name} | {n}.{a.name} to {target} | {a.null} | {'Unique on the non-NULL FK; stores the optional dependent link' if st==3 else 'Many-side FK; repeated parent references allowed'} |")
        if st==7: mapping.append('There is no genuine n-ary relationship. ConsultantAssignment has its own identity and history and references Inquiry and SalesConsultant. Branch is reached through the inquiry and employee. Step 7 creates zero relations.\n')
    mapping.append('## Recursive relationship\n\nR97 REVERSES maps FinancialTransaction.reverses_txn_id to FinancialTransaction.txn_id. Its nullable filtered unique index allows at most one reversal per original. A CHECK rejects self-reference; cross-row validation checks opposite direction and valid reversal amounts. This unary relationship adds no table.\n')
    mapping.append('## Complete reconciliation\n\n39 regular + 3 weak + 4 subclass + 3 M:N + 1 multivalued = 50 relations. Step 3 and Step 4 add FKs, not relations. The dictionary supplies all CHECK and DEFAULT details.\n\n| Relation | Step and source | PK | Foreign keys | Important uniqueness |\n|---|---|---|---|---|')
    pages=[]; manifest=[]
    for area in dict.fromkeys(t['area'] for t in tables.values()):
        names=[n for n,t in tables.items() if t['area']==area]; panels=[]; W=0; y=100
        for n in names:
            t=tables[n]; widths=[400 if n=='ServiceJob' and c['name'] in ('workshop_id','bay_no') else max(180,len(c['name'])*7+30) for c in t['columns']]
            full=row('tbl_'+n,40,y,n,t['columns'],widths=widths); shapes=[full]; edges=[]
            for fc,target,tc,ce,pe in t['fks']:
                pairs=[(fc,tc)]
                if n=='ServiceJob' and fc=='bay_no': pairs=[('workshop_id','workshop_id'),('bay_no','bay_no')]
                for j,(sc,dc) in enumerate(pairs):
                    src=full.meta['cols'][sc]; pk=[c for c in tables[target]['columns'] if c['pk']]
                    special=n=='ServiceJob' and fc in ('workshop_id','bay_no')
                    sw=140 if special else (src.w-20)/len(pk)
                    sx=src.x+(240 if special and fc=='workshop_id' else 0)
                    sy=y+(100 if not special or fc=='workshop_id' else 180)
                    stub=row(f'ref_{n}_{fc}_{j}',sx,sy,target,pk,True,[sw]*len(pk)); dst=stub.meta['cols'][dc]
                    port=(dst.cx-src.x)/src.w
                    edge=d.edge(src,dst,src_port=(port,1),dst_port=(.5,0),eid=f'fk_{n}_{fc}_{j}',style_extra='endArrow=open;endSize=8;')
                    edge.properties={'fkId':f'{n}.{fc}','fkTable':n,'fkColumn':sc,'referencedTable':target,'referencedColumn':dc}
                    shapes.append(stub); edges.append(edge)
            panels.append((shapes,edges)); W=max(W,full.x+full.w+40); y+=280
        page=d.Page(len(pages)+1,area,int(W),y+140)
        page.add(d.text('legend',40,20,W-80,50,'Relational schema. Underline = PK; FK = foreign key. [ref] repeats an existing primary key. Two component arrows share one composite FK.'))
        for shapes,edges in panels:
            for x in shapes+edges: page.add(x)
        page.add(d.title_block(page,area,'Textbook relational schema; see Relational_Schema_Tables.pdf'))
        pages.append(page)
    for n,t in tables.items():
        fks='; '.join(f'{c} to {target}.{tc}' for c,target,tc,*_ in t['fks']) or 'None'
        if n=='ServiceJob': fks=fks.replace('bay_no to ServiceBay.bay_no','(workshop_id,bay_no) to ServiceBay(workshop_id,bay_no)')
        unique='; '.join(c['name']+': '+c['kind'] for c in t['columns'] if 'UNIQUE' in c['kind']) or 'PK only'
        if n=='ConsultantAssignment': unique='UNIQUE(inquiry_id,consultant_id,assigned_at); one open assignment per inquiry'
        mapping.append(f"| {n} | {step(m,n)}: {n if n in m.entities else {'RolePermission':'GRANTS','BranchStock':'STOCKS','ServiceJobPart':'USES','CustomerPhone':'Customer.phone'}[n]} | {', '.join(t['pk'])} | {fks} | {unique} |")
        dictionary.append(f'## {n}\n\nPK: ({", ".join(t["pk"])}). Subject: {t["area"]}.\n')
        dictionary.append('| Column | Type | NULL | Keys and uniqueness | CHECK or business condition | DEFAULT | Description |\n|---|---|---|---|---|---|---|')
        for c in t['columns']:
            keys=('PK; ' if c['pk'] else '')+'; '.join('FK to '+x for x in c['fk'])
            if 'UNIQUE' in c['kind']: keys+='; '+c['kind']
            dictionary.append('| '+' | '.join([c['name'],c['type'],'NULL' if c['null']=='Y' else 'NOT NULL',keys or 'None',c['check'] or 'None',c['default'] or 'None',('Stable internal identifier.' if c['pk'] and 'IDENTITY' in c['type'] else 'References '+', '.join(c['fk'])+'.' if c['fk'] else c['name'].replace('_',' ').capitalize()+' in PKR.' if c['type']=='DECIMAL(14,2)' else c['name'].replace('_',' ').capitalize()+'.')+' Visibility: '+c['sensitive']])+ ' |')
        if n in m.entities:
            derived=[a.name for a in m.entities[n].attrs if a.is_derived and not a.is_stored]
            notes=Path(model_path()).read_text(encoding='utf-8').split('#### '+m.entities[n].code+' '+n+' ',1)[1].split('#### ',1)[0]
            dictionary.append('\nKey and purpose notes: '+ ' '.join(x for x in notes.splitlines() if x.startswith(('Purpose:','Natural key','Surrogate:','Key:')))+'\n')
            dictionary.append('Conceptual derived values not stored: '+(', '.join(derived) or 'None')+'.\n')
    dictionary.append('''## Constraints that need more than a CHECK

UX_Booking_ActiveVehicle is a unique filtered index on Booking(vehicle_id) WHERE status IN ('Pending','Confirmed'). Nullable unique attributes use WHERE column IS NOT NULL. Composite natural uniqueness also covers ConsultantAssignment(inquiry_id,consultant_id,assigned_at), VehicleModel(make_id,model_name), Variant(model_id,variant_name), and BranchBudget(branch_id,budget_month,budget_category). CustomerPhone permits one primary number per customer through a filtered unique index. ConsultantAssignment has one open assignment per inquiry; ServiceJob has one active job per bay; SystemAlert has one open alert per target; ApprovalRequest has one pending or approved request per applicable target. The model's stricter lifetime unique transfer/order references also apply.

Dictionary CHECK descriptions containing lookups, copied defaults, time-dependent computations or comparisons to other tables are business conditions, not legal inline SQL CHECK expressions. Phase 3 must distinguish them. Negative-stock prevention needs set based source triggers and the BranchStock CHECK safety net. Approval limits, no self approval, invoice totals, ledger posting, discriminator agreement, mandatory child counts, bay allocation, customer CNIC before booking and terminal status propagation require the procedures/triggers in model sections 5 and 6. SESSION_CONTEXT supplies the authenticated account. No SQL DDL was implemented here.

We widened seven monetary DECIMAL(12,2) declarations to DECIMAL(14,2), matching the model convention and current task. GRANTS.granted_at received its explicit UTC timestamp type and default. Re-upload conceptual_model.md. Permission and BR43 corrections are resolved in conceptual_model.md section 7, authorization_scopes.md and constraint_audit.md. Permission seeds use atomic codes with one CRUD classification; RolePermission grants do not bypass runtime scopes.
''')
    if '--docs-only' not in sys.argv:
        d.save(ROOT/'02_Schema/Relational_Schema.drawio',pages)
    dictionary.append('## Atomic permissions and enforcement audit\n\nThe exact 102-code permission catalogue and 234 role grants are in docs/design/permission_seed_manifest.json and conceptual_model.md section 7. No compound manage wildcard is a valid permission. Scope enforcement is specified in docs/design/authorization_scopes.md. Full CHECK, NULL-semantics, key, cross-row and pre-encryption classifications are in docs/design/constraint_audit.md. These definitions are required input for Phase 3; RolePermission still stores only its original columns.\n\nCHECK rejects FALSE but accepts UNKNOWN. Conditional required values need explicit IS NOT NULL guards. For example an optional end after a nullable start requires end IS NULL OR (start IS NOT NULL AND end >= start). InvoiceLine discount/credit prices are negative; refunds are positive Payment amounts. ServiceJobPart consumed quantity is nonnegative in addition to the sum bound. Plaintext CNIC/phone/licence format is checked before encryption. UNIQUE and FK declarations remain key/index mechanisms; payment sums, stock propagation, approval matching and status transitions need trusted procedures and set based triggers. No table-reading CHECK is proposed.\n')
    mapping.append('## Atomic permission mapping and constraint layers\n\nPermission remains keyed by permission_id with unique code and one CHAR(1) crud_type. GRANTS still maps to RolePermission(role_id,permission_id,granted_at). Section 7 of the model and permission_seed_manifest.json give the exact atomic catalogue and grants. No new table, column, relationship or scope field was introduced. Runtime resource predicates and column restrictions are enforced by views/procedures using SESSION_CONTEXT; a grant alone is insufficient. See authorization_scopes.md and constraint_audit.md for the completed enforcement and NULL-semantics audit.\n')
    (ROOT/'02_Schema/Relational_Schema.md').write_text('\n'.join(dictionary),encoding='utf-8')
    (ROOT/'docs/design/mapping.md').write_text('\n'.join(mapping),encoding='utf-8')
    (ROOT/'tools/diagrams/schema_model.json').write_text(json.dumps(tables,indent=2),encoding='utf-8')
    print('Generated',len(tables),'relations;',sum(len(t['fks']) for t in tables.values()),'FK constraints')

def model_path():
    return ROOT/'docs/design/conceptual_model.md'
if __name__=='__main__': main()
