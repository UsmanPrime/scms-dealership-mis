"""Compare the generated diagram with the authoritative conceptual model."""
from collections import Counter
import html
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET

import chen
import crowsfoot
import model

ROOT = Path(__file__).resolve().parents[2]


def plain(value):
    return re.sub(r"<[^>]+>", "", html.unescape(value or ""))


def audit_uniqueness(m):
    account = next(a for a in m.entities["AppUser"].attrs if a.name == "employee_id")
    assert account.null == "N" and "UNIQUE" not in account.kind
    r03 = m.rel("R03")
    assert (r03.a, r03.amm, r03.b, r03.bmm, r03.ratio) == (
        "AppUser", "(1,1)", "Employee", "(0,N)", "N:1")
    audited = []
    for rel in m.rels.values():
        if rel.ratio != "1:1":
            continue
        if rel.isa:
            subclasses = rel.b.split("|") if "|" in rel.b else [rel.a]
            for name in subclasses:
                keys = m.entities[name].pk()
                assert keys and all(a.is_fk for a in keys), rel.rid
            audited.append({"relationship": rel.rid, "enforcement": "subclass primary key"})
            continue
        fks = [(name, attr) for name in dict.fromkeys((rel.a, rel.b)) for attr in m.entities[name].attrs
               if attr.is_fk and attr.fk_rel == rel.name]
        assert fks, rel.rid
        for name, attr in fks:
            assert attr.is_pk or "UNIQUE" in attr.kind, (rel.rid, name, attr.name)
            if attr.null == "Y":
                assert "UNIQUE where not NULL" in attr.kind, (rel.rid, name, attr.name)
            enforcement = "filtered unique index WHERE column IS NOT NULL" if attr.null == "Y" else "UNIQUE constraint"
            audited.append({"relationship": rel.rid, "column": name + "." + attr.name,
                            "enforcement": enforcement})
    assert len(audited) == 19
    return audited


def verify(path=ROOT / "01_ERD/ERD.drawio"):
    m = model.load()
    uniqueness_audit = audit_uniqueness(m)
    diagrams = ET.parse(path).getroot().findall("diagram")
    assert len(diagrams) == 11
    assert len(m.entities) == 46 and len(m.rels) == 111
    assert len(m.core_entities()) == 24
    complete_entities, diamonds, isas = Counter(), Counter(), Counter()
    attrs_checked, ends_checked = 0, 0
    for number, diagram in enumerate(diagrams[:6], 1):
        cells = diagram.findall("mxGraphModel/root/mxCell")
        byid = {c.get("id"): c for c in cells}
        entities = {c.get("id")[4:] for c in cells
                    if c.get("id", "").startswith("ent_") and c.get("parent") == "1"}
        if number == 1:
            assert entities == set(m.core_entities())
        area = list(model.AREAS.values())[number - 2] if number > 1 else None
        for name in entities:
            if number == 1 or m.entities[name].area != area:
                continue
            complete_entities[name] += 1
            owner = "ent_" + name
            expected = chen.items_for(m, name)

            def attributes(cid):
                found = []
                for edge in cells:
                    target = edge.get("target", "")
                    if edge.get("source") == cid and target.startswith("a_"):
                        cell = byid[target]
                        found.append((plain(cell.get("value")), attributes(target)))
                return found

            def wanted(items):
                return [(it.name, wanted(it.children)) for it in items]

            assert attributes(owner) == wanted(expected), (number, name, attributes(owner), wanted(expected))
            def check_symbols(cid, items):
                children = [byid[c.get("target")] for c in cells if c.get("source") == cid
                            and c.get("target", "").startswith("a_")]
                for shape, item in zip(children, items):
                    style = shape.get("style", "")
                    assert ("fontStyle=4;" in style) == item.key, (name, item.name, "key")
                    assert ("dashed=1;" in style) == item.derived, (name, item.name, "derived")
                    assert (shape.get("id") + "_in" in byid) == item.multivalued, (name, item.name, "multivalued")
                    assert (shape.get("id") + "_pk" in byid) == item.partial, (name, item.name, "partial")
                    check_symbols(shape.get("id"), item.children)
            check_symbols(owner, expected)
            attrs_checked += len(expected)
            if m.entities[name].weak:
                assert owner + "_in" in byid, name
                for attr in m.entities[name].attrs:
                    if attr.is_partial:
                        shape = next(c for c in cells if plain(c.get("value")) == attr.name)
                        assert shape.get("id") + "_pk" in byid
        for cell in cells:
            cid = cell.get("id", "")
            if cell.get("parent") != "1":
                continue
            if cid.startswith("isa_") and number > 1:
                isas[cid[4:]] += 1
                assert plain(cell.get("value")) == "d"
            if not cid.startswith("rel_"):
                continue
            rid = cid[4:]
            rel = m.rels[rid]
            assert plain(cell.get("value")) == rel.name
            ends = [c for c in cells if c.get("target") == cid]
            assert len(ends) == 2
            actual = Counter((c.get("source")[4:], plain(c.get("value"))) for c in ends)
            assert actual == Counter([(rel.a, rel.amm), (rel.b, rel.bmm)]), rid
            for edge in ends:
                total = plain(edge.get("value"))[1] != "0"
                assert ("shape=link;" in edge.get("style", "")) == total, rid
                ends_checked += 1
            if rel.identifying:
                assert cid + "_in" in byid, rid
            if number > 1:
                diamonds[rid] += 1
                actual_attrs = []
                for edge in cells:
                    if edge.get("source") == cid and edge.get("target", "").startswith("a_"):
                        actual_attrs.append(plain(byid[edge.get("target")].get("value")))
                assert actual_attrs == [a.name for a in rel.attr_defs], (rid, actual_attrs)
    assert complete_entities == Counter(m.entities.keys())
    assert diamonds == Counter(r.rid for r in m.rels.values() if not r.isa)
    assert isas == Counter(["Employee", "Vehicle", "InventoryItem"])
    # R45 is one documented specialization with two subclass connectors.
    for number, diagram in enumerate(diagrams[:6], 1):
        cells = diagram.findall("mxGraphModel/root/mxCell")
        for superclass, subclasses, total in (("Employee", ["SalesConsultant"], False),
                                              ("Vehicle", ["UsedVehicleDetail"], False),
                                              ("InventoryItem", ["Part", "Accessory"], True)):
            isa = "isa_" + superclass
            if not any(c.get("id") == isa for c in cells):
                continue
            parent = next(c for c in cells if c.get("source") == "ent_" + superclass and c.get("target") == isa)
            assert ("shape=link;" in parent.get("style", "")) == total
            assert {c.get("target")[4:] for c in cells if c.get("source") == isa} == set(subclasses)

    complete_tables, connectors, stubs = Counter(), 0, 0
    expected_tables = crowsfoot.build_tables(m)
    for number, diagram in enumerate(diagrams[6:], 7):
        cells = diagram.findall("mxGraphModel/root/mxCell")
        byid = {c.get("id"): c for c in cells}
        area = list(model.AREAS.values())[number - 7]
        page_fk_count = 0
        for cell in cells:
            cid = cell.get("id", "")
            if cid.startswith("tbl_") and cell.get("parent") == "1":
                name = cid[4:]
                complete_tables[name] += 1
                assert (m.entities[name].area if name in m.entities else crowsfoot.MAPPED_AREAS[name]) == area
                expected = expected_tables[name]
                actual = [(plain(c.get("value")), plain(byid[c.get("id")[:-2]].get("value")))
                          for c in cells if c.get("parent") == cid and c.get("id", "").endswith(".m")]
                assert actual == expected.rows, name
                for col, target, tcol, ce, pe in expected.fks:
                    edge = byid[f"fk_{name}_{col}"]
                    assert edge.get("source") == f"tbl_{name}.{col}"
                    assert edge.get("referencedTable") == target
                    if name == "ServiceJob" and col == "bay_no":
                        assert edge.get("fkColumns") == "workshop_id,bay_no"
                        assert edge.get("referencedColumns") == "workshop_id,bay_no"
                    else:
                        assert edge.get("fkColumns") == col and edge.get("referencedColumns") == tcol
                    assert f"startArrow={ce};" in edge.get("style")
                    assert f"endArrow={pe};" in edge.get("style")
                    assert edge.get("target") == f"ref_{name}_{col}.{tcol}.m"
                    assert plain(byid[f"ref_{name}_{col}.head"].get("value")) == target + " [ref]"
                    pkcols = [c for mark, c in expected_tables[target].rows if "PK" in mark]
                    actual_pkcols = [plain(c.get("value")) for c in cells
                                     if c.get("parent") == f"ref_{name}_{col}" and
                                     not c.get("id").endswith((".head", ".m"))]
                    assert actual_pkcols == pkcols
                    connectors += 1
                    page_fk_count += 1
            elif cid.startswith("ref_") and cell.get("parent") == "1":
                stubs += 1
        assert sum(c.get("edge") == "1" for c in cells) == page_fk_count
    assert complete_tables == Counter(expected_tables.keys())
    assert len(complete_tables) == 50 and connectors == stubs == 117
    result = {"conceptual_entities": 46, "core_entities": 24, "supporting_entities": 22,
              "relationships": 111, "relationship_diamonds": sum(diamonds.values()),
              "identifying": [r.rid + " " + r.name for r in m.rels.values() if r.identifying],
              "specializations": 3, "unary": "R97 REVERSES", "participation_ends_checked": ends_checked,
              "entity_attribute_groups_checked": attrs_checked, "complete_tables": 50,
              "fk_constraints_and_connectors": connectors, "reference_stubs": stubs,
              "account_relationship": "AppUser (1,1) to Employee (0,N), N:1; employee_id is not UNIQUE",
              "one_to_one_uniqueness_audit": uniqueness_audit,
              "composite_fk": "ServiceJob(workshop_id,bay_no) -> ServiceBay(workshop_id,bay_no)",
              "result": "PASS"}
    return result


if __name__ == "__main__":
    result = verify()
    output = Path(__file__).with_name("coverage_report.json")
    output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, indent=2))
