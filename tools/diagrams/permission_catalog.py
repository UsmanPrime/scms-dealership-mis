"""Expand the approved matrix into deterministic atomic seed definitions."""
from pathlib import Path
import json,re
ROOT=Path(__file__).resolve().parents[2]
ROLES=['Administrator','SalesConsultant','WorkshopManager','InventoryManager','FinanceOfficer']
VERBS={'C':'create','R':'read','U':'update','D':'delete'}
def expand(rows):
    permissions={}; grants={}
    for code,cells in rows:
        for role,cell in zip(ROLES,cells):
            if not cell: continue
            hit=re.match(r'^([CRUD](?:\s+[CRUD])*)\b(.*)$',cell); assert hit,(code,cell)
            ops=hit[1].split(); scope=hit[2].strip().strip('()') or 'all'
            for op in ops:
                atomic=code.rsplit('.',1)[0]+'.'+VERBS[op] if code.endswith('.manage') else code
                assert atomic not in permissions or permissions[atomic]['crud_type']==op,atomic
                permissions[atomic]=dict(code=atomic,module=atomic.split('.')[0],crud_type=op,description='Allows '+atomic)
                key=(role,atomic)
                previous=grants.get(key)
                assert previous is None or previous==scope or 'all' in (previous,scope),(key,previous,scope)
                grants[key]='all' if 'all' in (previous,scope) else scope
    return sorted(permissions.values(),key=lambda p:p['code']),grants

def read_matrix():
    source=(ROOT/'docs/design/conceptual_model.md').read_text(encoding='utf-8')
    section=source.split('| Permission | CRUD |',1)[1].split('\nNote on approval.decide',1)[0]
    permissions=[]; grants={}
    for line in section.splitlines()[2:]:
        if not line.startswith('|'):continue
        cells=[c.strip() for c in line.strip('|').split('|')]
        assert len(cells)==7,cells
        code,op,*scopes=cells
        assert op in VERBS and not code.endswith('.manage'),(code,op)
        permissions.append(dict(code=code,module=code.split('.')[0],crud_type=op,description='Allows '+code))
        for role,scope in zip(ROLES,scopes):
            if scope:grants[(role,code)]=scope
    assert len({p['code'] for p in permissions})==len(permissions)
    return sorted(permissions,key=lambda p:p['code']),grants

def main():
    path=ROOT/'docs/design/permission_seed_manifest.json'
    legacy=json.loads(path.read_text(encoding='utf-8'))['legacy_matrix']
    permissions,grants=read_matrix()
    expected,old_grants=expand(legacy)
    assert permissions==expected and grants==old_grants,'The approved authorization intent changed'
    manifest=dict(roles=ROLES,permissions=permissions,
                  role_permissions=[dict(role_name=r,permission_code=c) for r,c in sorted(grants)],
                  scope_policy=[dict(role_name=r,permission_code=c,scope=s) for (r,c),s in sorted(grants.items())],
                  legacy_matrix=legacy)
    path.write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    print(len(permissions),'atomic permissions;',len(grants),'role grants')
    print({r:sum(role==r for role,code in grants) for r in ROLES})
if __name__=='__main__':main()
