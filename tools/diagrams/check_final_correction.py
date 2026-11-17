"""Validate atomic authorization intent, NULL guards and unchanged physical structure."""
import hashlib
import itertools
import json
import xml.etree.ElementTree as ET
from relational_model import ROOT, load
from permission_catalog import ROLES, expand, read_matrix

PHYSICAL_SIGNATURE = '2ba7cb1f7429ee4ea0c3211c5abfe860ac4c10dee48c8bfbc556d937abd3b6e7'


def sql_and(a, b):
    if a is False or b is False:
        return False
    return None if a is None or b is None else True


def sql_or(a, b):
    if a is True or b is True:
        return True
    return None if a is None or b is None else False


def null_guard_cases():
    count = 0
    # SQL CHECK accepts UNKNOWN. Explicit presence tests must remove that gap.
    assert None is not False
    for start, end in itertools.product([None, 1, 2], repeat=2):
        comparison = None if None in (start, end) else end >= start
        safe = sql_or(end is None, sql_and(start is not None, comparison))
        expected = end is None or (start is not None and end >= start)
        assert safe is expected
        if start is None and end is not None:
            assert comparison is None and safe is False
        count += 1
    for condition, value in itertools.product([False, True], [None, 0, 1]):
        required = not condition or value is not None
        only = value is None or condition
        exact = (condition and value is not None) or (not condition and value is None)
        assert exact == (required and only)
        if condition and value is None:
            assert only and not required and not exact
        count += 1
    for a, b in itertools.product([None, 1], repeat=2):
        safe = (a is not None and b is None) or (a is None and b is not None)
        assert safe == (sum(x is not None for x in [a, b]) == 1)
        count += 1
    for issued, consumed, returned in itertools.product([1, 2], [-1, 0, 1, 2], [-1, 0, 1, 2]):
        safe = issued > 0 and consumed >= 0 and returned >= 0 and consumed + returned <= issued
        assert safe == (0 <= consumed <= issued and 0 <= returned <= issued - consumed)
        count += 1
    for credit, valuation in itertools.product([-1, 0, 1], [None, 1]):
        safe = credit >= 0 and (valuation is not None or credit == 0)
        assert safe == (credit >= 0 if valuation is not None else credit == 0)
        count += 1
    for line_type, price in itertools.product(['Vehicle', 'Part', 'Accessory', 'Labour', 'Discount', 'TradeInCredit'], [-1, 0, 1]):
        negative_type = line_type in ('Discount', 'TradeInCredit')
        safe = (negative_type and price < 0) or (not negative_type and price >= 0)
        assert safe == (price < 0 if negative_type else price >= 0)
        count += 1
    return count


def main():
    model, tables = load()
    structure = {n: dict(columns=[(c['name'], c['type'], c['null'], c['pk'], c['fk'])
                                 for c in t['columns']], fks=t['fks']) for n, t in tables.items()}
    signature = hashlib.sha256(json.dumps(structure, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
    assert signature == PHYSICAL_SIGNATURE, 'Columns, types, nullability, keys or FK mappings changed'
    assert len(model.entities) == 46 and len(model.rels) == 111
    assert len(tables) == 50 and sum(len(t['columns']) for t in tables.values()) == 472
    assert sum(len(t['fks']) for t in tables.values()) == 117
    assert tables['Permission']['columns'][3]['name'] == 'crud_type'
    assert tables['Permission']['columns'][3]['type'] == 'CHAR(1)'
    assert [c['name'] for c in tables['RolePermission']['columns']] == ['role_id', 'permission_id', 'granted_at']

    manifest = json.loads((ROOT/'docs/design/permission_seed_manifest.json').read_text(encoding='utf-8'))
    expected, original_grants = expand(manifest['legacy_matrix'])
    permissions, grants = read_matrix()
    assert manifest['roles'] == ROLES
    assert permissions == manifest['permissions'] == expected
    assert grants == original_grants
    assert manifest['role_permissions'] == [dict(role_name=r, permission_code=c) for r, c in sorted(grants)]
    assert manifest['scope_policy'] == [dict(role_name=r, permission_code=c, scope=s) for (r, c), s in sorted(grants.items())]
    assert len(permissions) == 102 and len(grants) == 234
    counts = {r: sum(role == r for role, _ in grants) for r in ROLES}
    assert list(counts.values()) == [102, 32, 25, 37, 38]
    assert all(len(p['code']) <= 60 and len(p['module']) <= 30 and p['crud_type'] in 'CRUD'
               and not p['code'].endswith('.manage') for p in permissions)
    assert all(('Administrator', p['code']) in grants for p in permissions)
    for domain in ['catalogue', 'item', 'supplier']:
        assert ('InventoryManager', domain+'.delete') not in grants
        assert all(('InventoryManager', domain+'.'+op) in grants for op in ['create', 'read', 'update'])
    assert ('FinanceOfficer', 'supplier.read') in grants
    assert all(('FinanceOfficer', 'supplier.'+op) not in grants for op in ['create', 'update', 'delete'])
    assert ('InventoryManager', 'ledger.read') not in grants
    assert ('InventoryManager', 'customer.read') not in grants
    assert ('SalesConsultant', 'vehicle.cost.read') not in grants
    assert ('WorkshopManager', 'item.cost.read') not in grants
    assert grants['SalesConsultant', 'customer.pii.read'] == 'own open leads, phone only'
    assert grants['WorkshopManager', 'customer.pii.read'] == 'own open jobs, phone only'

    audit = json.loads((ROOT/'docs/design/constraint_audit.json').read_text(encoding='utf-8'))
    conditions = {(n, c['name']): c['check'] for n, t in tables.items() for c in t['columns'] if c['check']}
    assert len(audit) == len(conditions) == 224
    assert {(r['table'], r['column']): r['declared_rule'] for r in audit} == conditions
    allowed = {'Same-row CHECK', 'CHECK plus procedure/trigger', 'CHECK plus reversal trigger',
               'CHECK plus workflow procedure', 'Descriptive/procedure input', 'FK plus trusted procedure'}
    assert all(r['layer'] in allowed and r['implementation'] for r in audit)
    layer_counts = {layer: sum(r['layer'] == layer for r in audit) for layer in sorted(allowed)}
    assert 'qty_consumed >= 0' in conditions['ServiceJobPart', 'qty_consumed']

    dias = ET.parse(ROOT/'02_Schema/Relational_Schema.drawio').getroot().findall('diagram')
    arrows = sum(len(d.findall("mxGraphModel/root/mxCell[@edge='1']")) for d in dias)
    assert len(dias) == 5 and arrows == 118
    erd = ET.parse(ROOT/'01_ERD/ERD.drawio').getroot().findall('diagram')
    assert len(erd) == 11
    baseline = ROOT/'tools/diagrams/preview/final_correction_baseline.json'
    preservation = {}
    if baseline.exists():
        old = json.loads(baseline.read_text(encoding='utf-8'))['files']
        for name in ['01_ERD/ERD.drawio', '01_ERD/ERD.pdf', '02_Schema/Relational_Schema.drawio',
                     '02_Schema/Relational_Schema.pdf', '03_Normalization/Normalization.md', '03_Normalization/Normalization.pdf']:
            digest = hashlib.sha256((ROOT/name).read_bytes()).hexdigest()
            assert digest == old[name], (name, 'Unrelated artifact changed')
            preservation[name] = dict(sha256=digest, unchanged=True)
    result = dict(result='PASS', conceptual_entities=46, relationships=111, tables=50, columns=472,
                  fk_constraints=117, component_arrows=118, atomic_permissions=102, role_grants=234,
                  grants_per_role=counts, authorization_intent='Exact approved legacy expansion, no broader grants',
                  physical_signature=signature, audited_conditions=224, constraint_layers=layer_counts,
                  null_and_sign_cases=null_guard_cases(), sql_server_execution='Not performed; specification validation only',
                  preserved_artifacts=preservation)
    (ROOT/'tools/diagrams/final_correction_validation.json').write_text(json.dumps(result, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
