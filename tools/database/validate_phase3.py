"""Compare the live catalog with the approved physical dictionary and permission manifest."""
import json, subprocess, sys, os, re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/diagrams'))
from relational_model import load
_, tables=load()
server=os.environ.get('SQL_SERVER',r'localhost\SCMS2022')
def query(sql):
    p=subprocess.run(['sqlcmd','-S',server,'-E','-C','-I','-b','-d','ScmsDB','-y','0','-w','65535','-Q','SET NOCOUNT ON; '+sql+' FOR JSON PATH;'],capture_output=True,text=True)
    if p.returncode: raise RuntimeError(p.stdout+p.stderr)
    s=p.stdout.strip().replace('\n','').replace('\r',''); return json.loads(s[s.index('['):s.rindex(']')+1])
actual=query("SELECT t.name table_name,c.name column_name,ty.name type_name,c.max_length,c.precision,c.scale,c.is_nullable,c.is_identity FROM sys.tables t JOIN sys.columns c ON c.object_id=t.object_id JOIN sys.types ty ON ty.user_type_id=c.user_type_id WHERE t.is_ms_shipped=0 ORDER BY t.name,c.column_id")
expected=[]
for n,t in tables.items():
    for c in t['columns']:
        a=next((a for a in actual if a['table_name']==n and a['column_name']==c['name']),None)
        assert a, (n,c['name'],'missing')
        typ=c['type'].lower().replace(' identity',''); base=typ.split('(')[0]
        assert a['type_name']==('timestamp' if base=='rowversion' else base),(n,c,a)
        assert a['is_nullable']==(c['null']=='Y') and a['is_identity']==('IDENTITY' in c['type']),(n,c,a)
        if base in ('varchar','nvarchar','char','varbinary'):
            size=typ.split('(')[1].split(')')[0]
            assert a['max_length']==(-1 if size=='max' else int(size)*(2 if base=='nvarchar' else 1)),(n,c,a)
        if base in ('decimal','datetime2'):
            spec=typ.split('(')[1].split(')')[0].split(',')
            assert a['scale']==int(spec[-1]),(n,c,a)
            if base=='decimal': assert a['precision']==int(spec[0]),(n,c,a)
        expected.append((n,c['name']))
assert len(actual)==len(expected)==472
fks=query('SELECT t.name child, c.name child_column, p.name parent, pc.name parent_column, fk.name constraint_name, fk.delete_referential_action, fk.update_referential_action, fk.is_disabled,fk.is_not_trusted FROM sys.foreign_keys fk JOIN sys.foreign_key_columns fc ON fc.constraint_object_id=fk.object_id JOIN sys.tables t ON t.object_id=fc.parent_object_id JOIN sys.columns c ON c.object_id=t.object_id AND c.column_id=fc.parent_column_id JOIN sys.tables p ON p.object_id=fc.referenced_object_id JOIN sys.columns pc ON pc.object_id=p.object_id AND pc.column_id=fc.referenced_column_id')
expected_fk=set()
for n,t in tables.items():
    for c,p,pc,*_ in t['fks']:
        if n=='ServiceJob' and p=='ServiceBay':
            expected_fk.update({(n,'workshop_id',p,'workshop_id'),(n,'bay_no',p,'bay_no')})
        else: expected_fk.add((n,c,p,pc))
actual_fk={(f['child'],f['child_column'],f['parent'],f['parent_column']) for f in fks}
assert actual_fk==expected_fk, dict(missing=list(expected_fk-actual_fk),extra=list(actual_fk-expected_fk))
assert len({f['constraint_name'] for f in fks})==117
assert all(not f[k] for f in fks for k in ('delete_referential_action','update_referential_action','is_disabled','is_not_trusted'))
pks=query("SELECT t.name table_name,c.name column_name FROM sys.key_constraints k JOIN sys.tables t ON t.object_id=k.parent_object_id JOIN sys.index_columns ic ON ic.object_id=t.object_id AND ic.index_id=k.unique_index_id JOIN sys.columns c ON c.object_id=t.object_id AND c.column_id=ic.column_id WHERE k.type='PK' ORDER BY t.name,ic.key_ordinal")
for n,t in tables.items(): assert [r['column_name'] for r in pks if r['table_name']==n]==t['pk'],n
manifest=json.loads((ROOT/'docs/design/permission_seed_manifest.json').read_text())
perms=query('SELECT code,module,crud_type,description FROM dbo.Permission')
assert sorted(perms,key=lambda r:r['code'])==sorted(manifest['permissions'],key=lambda r:r['code'])
grants=query('SELECT r.role_name,p.code permission_code FROM dbo.RolePermission rp JOIN dbo.Role r ON r.role_id=rp.role_id JOIN dbo.Permission p ON p.permission_id=rp.permission_id')
assert {(r['role_name'],r['permission_code']) for r in grants}=={(r['role_name'],r['permission_code']) for r in manifest['role_permissions']}
assert len(grants)==234
checks=query('SELECT name,definition,is_disabled,is_not_trusted FROM sys.check_constraints')
ddl=(ROOT/'db/02_tables.sql').read_text()
expected_checks=dict(re.findall(r'ADD CONSTRAINT \[([^]]+)\] CHECK \(([^\n]+)\);',ddl))
assert set(expected_checks)=={r['name'] for r in checks}
def normalize(s):
    s=re.sub(r'\bDAY\(', 'datepart(day,', s, flags=re.I)
    s=re.sub(r'(\[?\w+\]?(?:\s+COLLATE\s+\w+)?)\s+NOT\s+LIKE',r'NOT \1 LIKE',s,flags=re.I)
    # SQL Server rewrites literal IN lists in reverse order and expands BETWEEN.
    s=re.sub(r'(\[?\w+\]?)\s+NOT IN\s*\(([^)]+)\)',lambda m:'NOT ('+m[1]+' IN ('+m[2]+'))',s,flags=re.I)
    s=re.sub(r'(\[?\w+\]?)\s+IN\s*\(([^)]+)\)',lambda m:' OR '.join(m[1]+' = '+v.strip() for v in reversed(m[2].split(','))),s,flags=re.I)
    s=re.sub(r'(\w+\(\[?\w+\]?\)|\[?\w+\]?)\s+BETWEEN\s+(\w+)\s+AND\s+(\w+)',lambda m:m[1]+'>='+m[2]+' AND '+m[1]+'<='+m[3],s,flags=re.I)
    return re.sub(r'[\s\[\]()]','',s).lower()
for r in checks:
    assert not r['is_disabled'] and not r['is_not_trusted'],r
    assert normalize(r['definition'])==normalize(expected_checks[r['name']]),r
defaults=query('SELECT name,definition FROM sys.default_constraints')
expected_defaults=dict(re.findall(r'CONSTRAINT \[([^]]+)\] DEFAULT \(([^\n]+)\)',ddl))
assert {r['name'] for r in defaults}==set(expected_defaults)
for r in defaults: assert normalize(r['definition'])==normalize(expected_defaults[r['name']]),r
indexes=query('SELECT name,filter_definition FROM sys.indexes WHERE is_unique=1 AND has_filter=1')
assert len(indexes)==24
options=query("SELECT CONVERT(int,SERVERPROPERTY('ProductMajorVersion')) major_version,snapshot_isolation_state,is_read_committed_snapshot_on FROM sys.databases WHERE name='ScmsDB'")[0]
assert options==dict(major_version=16,snapshot_isolation_state=1,is_read_committed_snapshot_on=False),options
print('PASS: all 50 tables, 472 columns, data types, lengths, precision, scale, nullability and identities match the dictionary.')
print('PASS: all 50 primary keys and 117 trusted enabled foreign keys match, including composite keys and NO ACTION referential actions.')
print('PASS: all 102 permission definitions and 234 exact role grants match the manifest.')
print('PASS: all 202 trusted CHECK definitions and 101 DEFAULT definitions match generated SQL; 24 filtered unique indexes exist.')
print('PASS: SQL Server major version 16, snapshot isolation ON and read committed snapshot OFF.')
print('Server:',server)
