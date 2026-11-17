"""Reads entities, attributes and relationships from docs/design/conceptual_model.md.

The ERD scripts never retype a name or a (min,max) pair. They take them from the
conceptual model, so the drawing cannot drift from the single source of truth.
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODEL_PATH = os.path.join(ROOT, "docs", "design", "conceptual_model.md")

AREAS = {
    "3.1": "Organisation and Security",
    "3.2": "Sales and CRM",
    "3.3": "Vehicles and Inventory",
    "3.4": "Workshop",
    "3.5": "Finance, Approvals and Audit",
}


class Attribute:
    def __init__(self, name, kind, sqltype, null):
        self.name = name
        self.kind = kind
        self.sqltype = sqltype
        self.null = null

    @property
    def is_fk(self):
        return "FK" in self.kind

    @property
    def is_key(self):
        k = self.kind
        return k.startswith("key") or "natural key" in k

    @property
    def is_pk(self):
        return self.kind.startswith("key") or self.kind.startswith("partial key")

    @property
    def is_partial(self):
        return self.kind.startswith("partial key")

    @property
    def is_derived(self):
        return self.kind.startswith("derived")

    @property
    def is_stored(self):
        return bool(self.sqltype.strip())

    @property
    def composite(self):
        m = re.match(r"composite \((\w+)\)", self.kind)
        return m.group(1) if m else None

    @property
    def multivalued(self):
        return self.kind.startswith("multivalued")

    def components(self):
        body = self.kind.split(":", 1)[1]
        return [part.strip().split()[0] for part in body.split(",")]

    @property
    def fk_rel(self):
        m = re.search(r"FK(?: part)? \(([A-Z_]+)", self.kind)
        return m.group(1) if m else None

    @property
    def fk_isa(self):
        m = re.search(r"IS_A (\w+)", self.kind)
        return m.group(1) if m else None


class Entity:
    def __init__(self, code, name, tags, area):
        self.code = code
        self.name = name
        self.tags = tags
        self.area = area
        self.attrs = []

    @property
    def weak(self):
        return "weak" in self.tags

    @property
    def core(self):
        return self.tags.startswith("core")

    @property
    def superclass(self):
        m = re.search(r"subclass of (\w+)", self.tags)
        return m.group(1) if m else None

    def pk(self):
        return [a for a in self.attrs if a.is_pk]


class Relationship:
    def __init__(self, rid, name, qual, a, amm, b, bmm, ratio, attrs, ident):
        self.rid = rid
        self.name = name
        self.qual = qual
        self.a, self.amm = a, amm
        self.b, self.bmm = b, bmm
        self.ratio = ratio
        self.attrs = attrs
        self.identifying = ident
        self.attr_defs = []

    @property
    def isa(self):
        return self.name == "IS_A"

    def other(self, ent):
        return self.b if self.a == ent else self.a

    def mm(self, ent):
        return self.amm if self.a == ent else self.bmm

    def __repr__(self):
        return f"{self.rid} {self.name} {self.a}{self.amm} {self.b}{self.bmm}"


def _cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def _side(text):
    m = re.match(r"^(.*?)\s*\((\d),(\w)\)$", text)
    who, mn, mx = m.group(1), m.group(2), m.group(3)
    who = who.replace(" as reversal", "").replace(" as original", "")
    return who, f"({mn},{mx})"


def load(path=MODEL_PATH):
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    entities, rels, order = {}, {}, []
    pending = {}
    core_table = {}
    area = None
    current = None
    rel_attr_target = None
    section = None
    for i, line in enumerate(lines):
        if line.startswith("## "):
            section = line[3:5].strip(". ")
        m = re.match(r"^### (3\.\d) ", line)
        if m:
            area = AREAS[m.group(1)]
        m = re.match(r"^#### (E\d\d) (\w+) \((.*)\)", line)
        if m:
            current = Entity(m.group(1), m.group(2), m.group(3), area)
            entities[current.name] = current
            order.append(current.name)
            rel_attr_target = None
            continue
        m = re.match(r"^(STOCKS|USES) \(", line)
        if m:
            rel_attr_target = m.group(1)
            continue
        if section == "3" and line.startswith("| ") and not line.startswith("| Attribute") and current:
            c = _cells(line)
            if len(c) < 4 or set(c[0]) <= set("-"):
                continue
            attr = Attribute(c[0], c[1], c[2], c[3])
            if rel_attr_target:
                pending.setdefault(rel_attr_target, []).append(attr)
            else:
                current.attrs.append(attr)
        if section == "4" and re.match(r"^\| R\d+ ", line):
            c = _cells(line)
            name = c[1]
            qual = ""
            mq = re.match(r"^(\w+)\s*\((.*)\)$", name)
            if mq:
                name, qual = mq.group(1), mq.group(2)
            if name == "IS_A" and " or " in c[3]:
                a, amm = _side(c[2])
                b, bmm = "Part|Accessory", "(1,1)"
            else:
                a, amm = _side(c[2])
                b, bmm = _side(c[3])
            r = Relationship(c[0], name, qual, a, amm, b, bmm, c[4],
                             [x.strip() for x in c[6].split(",") if x.strip()], c[7] == "yes")
            rels[r.rid] = r
        if section == "1" and line.startswith("| ") and "Core (overview page)" not in line:
            c = _cells(line)
            if len(c) == 3 and not set(c[0]) <= set("-") and c[0] != "Subject area":
                core_table[c[0]] = ([x.strip() for x in c[1].split(",")],
                                    [x.strip() for x in c[2].split(",")])
    for name, attrs in pending.items():
        target = next(r for r in rels.values() if r.name == name)
        target.attr_defs = [a for a in attrs if not a.kind.startswith("key")]
    for r in rels.values():
        if r.attrs and not r.attr_defs:
            r.attr_defs = [Attribute(n, "relationship attribute", "", "N") for n in r.attrs]
    core_table = {k: v for k, v in core_table.items() if all(x in entities for x in v[0] + v[1])}
    return Model(entities, order, rels, core_table)


class Model:
    def __init__(self, entities, order, rels, core_table):
        self.entities = entities
        self.order = order
        self.rels = rels
        self.core_table = core_table

    def rel(self, rid):
        return self.rels[rid]

    def rels_of(self, ent):
        return [r for r in self.rels.values() if ent in (r.a, r.b) or (r.b == "Part|Accessory" and ent in ("Part", "Accessory"))]

    def fk_target(self, ent, attr):
        """Entity referenced by an FK attribute of ent, and the relationship behind it."""
        if attr.fk_isa:
            return attr.fk_isa, None
        name = attr.fk_rel
        if name is None:
            return None, None
        cands = [r for r in self.rels.values() if r.name == name and ent in (r.a, r.b)]
        if not cands:
            raise ValueError(f"no relationship {name} for {ent}.{attr.name}")
        r = cands[0]
        return (r.other(ent) if r.a != r.b else ent), r

    def core_entities(self):
        out = []
        for core, _ in self.core_table.values():
            out += core
        return out


if __name__ == "__main__":
    m = load()
    print(len(m.entities), "entities,", len(m.rels), "relationships")
    for n in m.order:
        e = m.entities[n]
        print(e.code, n, e.area, "weak" if e.weak else "", e.superclass or "", len(e.attrs))
    for r in m.rels.values():
        print(r, r.attrs, [a.name for a in r.attr_defs])
    print(m.core_entities())
