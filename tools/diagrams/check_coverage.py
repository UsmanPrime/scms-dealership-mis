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
from relational_model import load as load_dictionary
from sql_keys import core_keys, ends as sql_ends, read_keys
from erd_layout import overview_rels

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
            assert {cid for cid in byid if re.fullmatch(r"rel_R\d+", cid)} == {
                "rel_" + rid for rid in overview_rels(m)}
            connected = {edge.get("source")[4:] for edge in cells
                         if edge.get("source", "").startswith("ent_") and
                         edge.get("target", "").startswith(("rel_", "isa_"))}
            connected.update(edge.get("target")[4:] for edge in cells
                             if edge.get("source", "").startswith("isa_") and
                             edge.get("target", "").startswith("ent_"))
            assert connected == entities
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
            actual = Counter((c.get("source")[4:], plain(c.get("value")).split()[-1]) for c in ends)
            assert actual == Counter([(rel.a, rel.amm), (rel.b, rel.bmm)]), rid
            if rid == "R97":
                assert {plain(edge.get("value")) for edge in ends} == {"original (0,1)", "reversal (0,1)"}
            for edge in ends:
                total = plain(edge.get("value")).split()[-1][1] != "0"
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
    assert diagrams[0].find("mxGraphModel/root/mxCell[@id='rel_R110']") is not None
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
    expected_tables = core_keys()
    assert expected_tables == read_keys((ROOT / "04_SQL/ddl.sql").read_text(encoding="utf-8"))
    differences = check_sql_mapping(m, expected_tables)
    logical_counts = {}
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
                fkcols = {col for _, fk, _, _ in expected["fks"] for col in fk}
                expected_rows = [(",".join(mark for mark, keys in (("PK", expected["pk"]), ("FK", fkcols))
                                           if col in keys), col) for col in expected["nullable"]]
                actual = [(plain(c.get("value")), plain(byid[c.get("id")[:-2]].get("value")))
                          for c in cells if c.get("parent") == cid and c.get("id", "").endswith(".m")]
                assert actual == expected_rows, name
                for constraint, fk, target, referenced in expected["fks"]:
                    col, tcol = fk[-1], referenced[-1]
                    ce, pe = sql_ends(expected, fk)
                    edge = byid[f"fk_{name}_{col}"]
                    assert edge.get("source") == f"tbl_{name}.{col}"
                    assert edge.get("fkName") == constraint and edge.get("fkTable") == name
                    assert edge.get("referencedTable") == target
                    assert edge.get("fkColumns") == ",".join(fk)
                    assert edge.get("referencedColumns") == ",".join(referenced)
                    assert plain(edge.get("value")) == ("(" + ", ".join(fk) + ")" if len(fk) > 1 else "")
                    assert f"startArrow={ce};" in edge.get("style")
                    assert f"endArrow={pe};" in edge.get("style")
                    assert edge.get("target") == f"ref_{name}_{col}.{tcol}.m"
                    assert plain(byid[f"ref_{name}_{col}.head"].get("value")) == target + " [ref]"
                    pkcols = list(expected_tables[target]["pk"])
                    actual_pkcols = [plain(c.get("value")) for c in cells
                                     if c.get("parent") == f"ref_{name}_{col}" and
                                     not c.get("id").endswith((".head", ".m"))]
                    assert actual_pkcols == pkcols
                    connectors += 1
                    page_fk_count += 1
            elif cid.startswith("ref_") and cell.get("parent") == "1":
                stubs += 1
        assert sum(c.get("edge") == "1" for c in cells) == page_fk_count
        logical_counts[number] = {"tables": sum(c.get("id", "").startswith("tbl_") and c.get("parent") == "1"
                                                 for c in cells), "foreign_keys": page_fk_count}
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
              "logical_pages": logical_counts, "compared_with": ["db/02_tables.sql", "04_SQL/ddl.sql",
                                                                 "02_Schema/Relational_Schema.drawio"],
              "conceptual_only_parent_minima": differences,
              "composite_fk": "ServiceJob(workshop_id,bay_no) -> ServiceBay(workshop_id,bay_no)",
              "result": "PASS"}
    return result


def check_sql_mapping(m, ddl):
    _, dictionary = load_dictionary()
    dictionary_text = (ROOT / "02_Schema/Relational_Schema.md").read_text(encoding="utf-8")
    relational = ET.parse(ROOT / "02_Schema/Relational_Schema.drawio").getroot().findall("diagram")
    arrows = Counter(
        (edge.get("fkTable"), edge.get("fkId"), edge.get("fkColumn"),
         edge.get("referencedTable"), edge.get("referencedColumn"))
        for diagram in relational for edge in diagram.findall("mxGraphModel/root/mxCell[@edge='1']")
    )
    expected_arrows = Counter()
    differences = []
    mapping = crowsfoot.build_tables(m)
    for name, table in ddl.items():
        assert tuple(dictionary[name]["pk"]) == table["pk"], name
        assert {col["name"]: col["null"] == "Y" for col in dictionary[name]["columns"]} == table["nullable"], name
        sql_types = {col: sql_type.removesuffix("(1,1)") if " IDENTITY(" in sql_type else sql_type
                     for col, sql_type in table["types"].items()}
        assert {col["name"]: col["type"] for col in dictionary[name]["columns"]} == sql_types, name
        section = dictionary_text.split(f"## {name}\n", 1)[1].split("\n## ", 1)[0]
        assert f"PK: ({', '.join(table['pk'])})." in section, name
        rows = [line.split(" | ")[:5] for line in section.splitlines() if line.startswith("| ")]
        for column in dictionary[name]["columns"]:
            row = next(row for row in rows if row[0] == "| " + column["name"])
            assert row[1:3] == [column["type"], "NULL" if column["null"] == "Y" else "NOT NULL"], (name, row)
            assert all("FK to " + target in row[3] for target in column["fk"]), (name, row)
        for constraint, fk, parent, target in table["fks"]:
            for local, referenced in zip(fk, target):
                expected_arrows[name, f"{name}.{fk[-1]}", local, parent, referenced] += 1
            match = [f for f in mapping[name].fks if f[:3] == (fk[-1], parent, target[-1])]
            assert len(match) == 1, constraint
            conceptual_child, conceptual_parent = match[0][3:]
            sql_child, sql_parent = sql_ends(table, fk)
            assert (conceptual_parent == sql_parent and
                    conceptual_child in (sql_child, {"ERzeroToMany": "ERoneToMany",
                                                     "ERzeroToOne": "ERmandOne"}[sql_child])), constraint
            if conceptual_child != sql_child:
                differences.append(constraint)
    assert arrows == expected_arrows
    assert len(ddl) == 50 and sum(len(t["nullable"]) for t in ddl.values()) == 472
    assert {name for name, t in ddl.items() if not t["fks"] and name not in {
        parent for info in ddl.values() for _, _, parent, _ in info["fks"]
    }} == {"EventOutbox", "StatusTransition"}
    return differences


if __name__ == "__main__":
    result = verify()
    output = Path(__file__).with_name("coverage_report.json")
    output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, indent=2))
