"""Independent checks of schema XML, dictionary and normalization examples."""
import itertools,json,sys,xml.etree.ElementTree as ET
from pathlib import Path
from relational_model import load,ROOT
import check_layout

def closure(key,fds):
    out=set(key)
    while True:
        old=set(out)
        for a,b in fds:
            if set(a)<=out: out.update(b)
        if old==out:return out

def cases():
    return [
    ('Customer',['C H Name City P Type Primary','C1 H1 Hamza Rawalpindi P1 Mobile 1','C1 H1 Hamza Rawalpindi P2 Home 0','C2 H2 Ayesha Lahore P3 Mobile 1'], [('C','H Name City'),('H','C'),('C P','Type Primary')],['C H Name City','C P Type Primary']),
    ('Inquiry',['A I C Name Branch E EName Time','A1 I1 C1 Hamza ISB E1 Usman 09','A2 I1 C1 Hamza ISB E2 Alishba 11'], [('A','I E Time'),('I E Time','A'),('I','C Branch'),('C','Name'),('E','EName')],['A I E Time','I C Branch','C Name','E EName']),
    ('Vehicle',['V Chassis Q QName M MName K KName Price','V1 VIN1 Q1 Grande M1 Corolla K1 Toyota 7500000','V2 VIN2 Q1 Grande M1 Corolla K1 Toyota 7500000'], [('V','Chassis Q'),('Chassis','V'),('Q','QName M Price'),('M','MName K'),('K','KName')],['V Chassis Q','Q QName M Price','M MName K','K KName']),
    ('Payment',['P Receipt N B I C V Chassis Agreed Amount','P1 R1 N1 B1 I1 C1 V1 VIN1 7500000 1000000','P2 R2 N1 B1 I1 C1 V1 VIN1 7500000 6500000'], [('P','Receipt N Amount'),('Receipt','P'),('N','B'),('B','I V Agreed'),('I','C'),('V','Chassis')],['P Receipt N Amount','N B','B I V Agreed','I C','V Chassis']),
    ('Workshop',['J CV Reg W WName T TName Issued Price','J1 CV1 LEA1234 W1 Lahore T1 OilFilter 2 1200','J1 CV1 LEA1234 W1 Lahore T2 BrakePad 1 8000'], [('J','CV W'),('CV','Reg'),('W','WName'),('T','TName'),('J T','Issued Price')],['J CV W','CV Reg','W WName','T TName','J T Issued Price']),
    ('Stock',['B BName T TName Qty Reorder','B1 Islamabad T1 OilFilter 8 3','B1 Islamabad T2 BrakePad 4 2','B2 Lahore T1 OilFilter 20 5'], [('B','BName'),('T','TName'),('B T','Qty Reorder')],['B BName','T TName','B T Qty Reorder'])]

def normalization():
    results=[]
    for name,lines,fdtext,decomp in cases():
        columns=lines[0].split(); rows=[dict(zip(columns,x.split())) for x in lines[1:]]
        fds=[(a.split(),b.split()) for a,b in fdtext]
        for a,b in fds:
            seen={}
            for row in rows:
                k=tuple(row[x] for x in a); value=tuple(row[x] for x in b)
                assert k not in seen or seen[k]==value,(name,a,b)
                seen[k]=value
        keys=[]
        for n in range(1,len(columns)+1):
            for key in itertools.combinations(columns,n):
                if not any(set(k)<=set(key) for k in keys) and closure(key,fds)==set(columns):keys.append(key)
        projected=[list({tuple((c,row[c]) for c in part.split()) for row in rows}) for part in decomp]
        joined=[{}]
        for part in projected:
            joined=[a|dict(b) for a in joined for b in part if all(k not in a or a[k]==v for k,v in b)]
        assert {tuple(r[c] for c in columns) for r in joined}=={tuple(r[c] for c in columns) for r in rows},name
        local=[]
        for part in decomp:
            attrs=part.split()
            for n in range(1,len(attrs)+1):
                for subset in itertools.combinations(attrs,n):
                    derived=closure(subset,fds)&set(attrs)-set(subset)
                    if derived:local.append((subset,derived))
        assert all(set(b)<=closure(a,local) for a,b in fds),name
        results.append(dict(example=name,candidate_keys=keys,sample_fds='PASS',sample_rejoin='PASS',dependency_preservation='PASS'))
    fds=[(['S','C'],['T']),(['T'],['C'])]
    assert closure(['S','C'],fds)==closure(['S','T'],fds)=={'S','C','T'}
    assert closure(['T'],fds)=={'T','C'}
    assert 'T' not in closure(['S','C'],[(['T'],['C'])])
    return results

def main():
    m,tables=load(); diagrams=ET.parse(ROOT/'02_Schema/Relational_Schema.drawio').getroot().findall('diagram'); assert len(diagrams)==5
    assert len(tables)==50
    complete={}; fkids=set(); arrows=0; pages=[]
    dictionary=(ROOT/'02_Schema/Relational_Schema.md').read_text(encoding='utf-8')
    for i,(dia,layout) in enumerate(zip(diagrams,check_layout.load(ROOT/'02_Schema/Relational_Schema.drawio')),1):
        cells=dia.findall('mxGraphModel/root/mxCell'); byid={c.get('id'):c for c in cells}; assert len(byid)==len(cells)
        rep=check_layout.check_page(*layout); assert not any(rep[k] for k in 'abcdeg'),(i,rep)
        count=0
        for c in cells:
            sid=c.get('id','')
            if sid.startswith('tbl_') and c.get('parent')=='1':
                n=sid[4:]; assert n not in complete; complete[n]=i; count+=1
                actual=[x.get('id').split('.',1)[1] for x in cells if x.get('parent')==sid and x.get('id')!=sid+'.relation_name']
                assert actual==[x['name'] for x in tables[n]['columns']],n
                if n in m.entities:
                    direct=[a.name.split('.',1)[1] if a.composite else a.name for a in m.entities[n].attrs if not a.multivalued and not (a.is_derived and not a.is_stored)]
                    assert actual==direct,(n,'source columns')
                section=dictionary.split('## '+n+'\n',1)[1].split('\n## ',1)[0]
                for col in tables[n]['columns']:
                    row=next(x for x in section.splitlines() if x.startswith('| '+col['name']+' |'))
                    assert '| '+col['type']+' |' in row,(n,col)
                    assert ('fontStyle=4;' in byid[sid+'.'+col['name']].get('style'))==col['pk']
            if c.get('edge')=='1':
                arrows+=1; fkids.add(c.get('fkId'))
                source=c.get('fkTable'); col=c.get('fkColumn'); target=c.get('referencedTable'); tc=c.get('referencedColumn')
                assert any(a['name']==col for a in tables[source]['columns'])
                fc=c.get('fkId').split('.',1)[1]
                expected_fk=next(f for f in tables[source]['fks'] if f[0]==fc)
                assert target==expected_fk[1]
                assert tc==(col if source=='ServiceJob' and fc=='bay_no' else expected_fk[2])
                assert tc in tables[target]['pk']
                assert c.get('source')==f'tbl_{source}.{col}'
                assert c.get('target').endswith('.'+tc)
                assert 'endArrow=open;' in c.get('style')
                assert c.get('target').split('.')[0]+'.label' in byid
        pages.append(dict(page=i,title=dia.get('name'),width=layout[1],height=layout[2],relations=count,crossings=0))
    assert set(complete)==set(tables)
    expected={n+'.'+fc for n,t in tables.items() for fc,*_ in t['fks']}; assert fkids==expected
    assert len(expected)==117 and arrows==118
    import check_coverage
    check_coverage.audit_uniqueness(m)
    for n,key in [('ServiceBay',['workshop_id','bay_no']),('InvoiceLine',['invoice_id','line_no']),('ProcurementOrderLine',['procurement_order_id','line_no'])]: assert tables[n]['pk']==key
    result=dict(tables=50,columns=sum(len(t['columns']) for t in tables.values()),fk_constraints=len(fkids),component_arrows=arrows,pages=pages,normalization=normalization(),teaching_example='3NF not BCNF; lossless BCNF split loses SC -> T',result='PASS')
    (ROOT/'tools/diagrams/phase2b_validation.json').write_text(json.dumps(result,indent=2),encoding='utf-8');print(json.dumps(result,indent=2))
if __name__=='__main__':main()
