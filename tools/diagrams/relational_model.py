"""Physical dictionary read from the authoritative model, including mapping attributes."""
from pathlib import Path
import re
import model, crowsfoot
ROOT=Path(__file__).resolve().parents[2]

def load():
    m=model.load(); tables=crowsfoot.build_tables(m); raw={}; entity=None; rel=None
    for line in Path(model.MODEL_PATH).read_text(encoding='utf-8').splitlines():
        hit=re.match(r'#### E\d+ (\w+) ',line)
        if hit: entity=hit[1]; rel=None
        if line.startswith('STOCKS ('): rel='BranchStock'
        if line.startswith('USES ('): rel='ServiceJobPart'
        if line.startswith('## 4.'): break
        if line.startswith('| ') and entity:
            cells=[c.strip() for c in line.strip('|').split('|')]
            if len(cells)==7 and cells[0]!='Attribute': raw.setdefault(rel or entity,{})[cells[0]]=cells
    result={}
    for name,t in tables.items():
        cols=[]
        for mark,col in t.rows:
            source=next((v for k,v in raw.get(name,{}).items() if k==col or k.endswith('.'+col)),None)
            if source: _,kind,typ,null,default,check,sensitive=source
            else:
                typ='INT'; null='N'; default=''; check=''; sensitive='none'; kind='mapped key'
                if name=='CustomerPhone':
                    typ={'customer_id':'INT','phone_hash':'CHAR(64)','phone_enc':'VARBINARY(256)','phone_type':'VARCHAR(6)','is_primary':'BIT'}[col]
                    default='0' if col=='is_primary' else ''; check="IN ('Mobile','Home','Office')" if col=='phone_type' else ''
                    sensitive='encrypted' if col=='phone_enc' else 'hashed' if col=='phone_hash' else 'none'
                if col=='granted_at': typ='DATETIME2(3)'; default='SYSUTCDATETIME()'; kind='relationship attribute'
            assert typ and typ!='see left',(name,col)
            fks=[]
            for fc,target,tc,ce,pe in t.fks:
                if fc==col: fks.append(target+'.'+tc)
            if name=='ServiceJob' and col in ('workshop_id','bay_no'):
                fks=[f for f in fks if not f.startswith('ServiceBay.')]+['ServiceBay(workshop_id,bay_no)']
            cols.append(dict(name=col,type=typ,null=null,default=default,check=check,kind=kind,sensitive=sensitive,pk='PK' in mark,fk=fks))
        result[name]=dict(columns=cols,pk=[c['name'] for c in cols if c['pk']],fks=t.fks,
                          area=m.entities[name].area if name in m.entities else crowsfoot.MAPPED_AREAS[name])
    return m,result
