"""Five logical subject pages with complete tables and nearby PK-only references.

Each foreign key has its own horizontal lane and a labelled reference stub.
Composite attributes are flattened; unstored derived values remain in Chen.
"""
import drawio as d

CARD = {"(0,1)": "ERzeroToOne", "(1,1)": "ERmandOne", "(0,N)": "ERzeroToMany", "(1,N)": "ERoneToMany"}


class Table:
    def __init__(self, name):
        self.name = name
        self.rows = []      # (marker, column)
        self.fks = []       # (column, target table, target column, child end, parent end)

    def add(self, col, pk=False, fk=False):
        mark = "PK,FK" if pk and fk else "PK" if pk else "FK" if fk else ""
        self.rows.append((mark, col))


def build_tables(m):
    tables = {}
    for name in m.order:
        e = m.entities[name]
        t = Table(name)
        for a in e.attrs:
            if a.multivalued:
                continue
            if a.is_derived and not a.is_stored:
                continue
            col = a.name.split(".", 1)[1] if a.composite else a.name
            t.add(col, pk=a.is_pk, fk=a.is_fk)
        tables[name] = t
    for name in m.order:
        e = m.entities[name]
        t = tables[name]
        for a in e.attrs:
            if not a.is_fk:
                continue
            target, rel = m.fk_target(name, a)
            if a.kind.startswith("relationship"):
                continue
            tcol = tables[target].rows[0][1] if target != name else t.rows[0][1]
            if a.name == "bay_no":
                tcol = "bay_no"
            if rel is None:
                child_end, parent_end = "ERzeroToOne", "ERmandOne"
            elif rel.isa:
                child_end, parent_end = "ERzeroToOne", "ERmandOne"
            else:
                parent_mm = rel.mm(target) if rel.a != rel.b else rel.bmm
                child_mm = rel.mm(name) if rel.a != rel.b else rel.amm
                child_end, parent_end = CARD[parent_mm], CARD[child_mm]
            t.fks.append((a.name, target, tcol, child_end, parent_end))
    cp = Table("CustomerPhone")
    cp.add("customer_id", pk=True, fk=True)
    cp.add("phone_hash", pk=True)
    for c in ("phone_enc", "phone_type", "is_primary"):
        cp.add(c)
    cp.fks.append(("customer_id", "Customer", "customer_id", "ERzeroToMany", "ERmandOne"))
    rp = Table("RolePermission")
    rp.add("role_id", pk=True, fk=True)
    rp.add("permission_id", pk=True, fk=True)
    rp.add("granted_at")
    rp.fks += [("role_id", "Role", "role_id", "ERoneToMany", "ERmandOne"),
               ("permission_id", "Permission", "permission_id", "ERoneToMany", "ERmandOne")]
    bs = Table("BranchStock")
    bs.add("branch_id", pk=True, fk=True)
    bs.add("item_id", pk=True, fk=True)
    for a in m.rel("R46").attr_defs:
        if not (a.is_derived and not a.is_stored):
            bs.add(a.name)
    bs.fks += [("branch_id", "Branch", "branch_id", "ERzeroToMany", "ERmandOne"),
               ("item_id", "InventoryItem", "item_id", "ERzeroToMany", "ERmandOne")]
    sp = Table("ServiceJobPart")
    sp.add("service_job_id", pk=True, fk=True)
    sp.add("item_id", pk=True, fk=True)
    for a in m.rel("R80").attr_defs:
        if a.is_derived and not a.is_stored:
            continue
        sp.add(a.name, fk="FK" in a.kind)
    sp.fks += [("service_job_id", "ServiceJob", "service_job_id", "ERzeroToMany", "ERmandOne"),
               ("item_id", "Part", "item_id", "ERzeroToMany", "ERmandOne"),
               ("issued_by_user_id", "AppUser", "app_user_id", "ERzeroToMany", "ERzeroToOne")]
    for t in (cp, rp, bs, sp):
        tables[t.name] = t
    return tables


MAPPED_AREAS = {
    "CustomerPhone": "Sales and CRM",
    "RolePermission": "Organisation and Security",
    "BranchStock": "Vehicles and Inventory",
    "ServiceJobPart": "Workshop",
}


def logical_pages(m):
    tables = build_tables(m)
    pages = []
    for index, area in enumerate(mdl_areas(m), 7):
        names = [n for n in tables if (m.entities[n].area if n in m.entities else MAPPED_AREAS[n]) == area]
        panels = []
        for name in names:
            t = tables[name]
            fkcols = {f[0] for f in t.fks}
            heights = [100 if col in fkcols else d.ROW_H for _, col in t.rows]
            full = d.table_box("tbl_" + name, 0, 0, name, t.rows, width=300, row_heights=heights)
            panels.append((name, full))
        # Each column owns its complete table and nearby references. No wire leaves a panel.
        columns = 3 if len(panels) > 6 else 2
        col_width = 850
        column_y = [100] * columns
        placed = []
        for name, full in panels:
            col = min(range(columns), key=lambda i: (column_y[i], i))
            x, y = 60 + col * col_width, column_y[col]
            full.x, full.y = x, y
            for child in full.children:
                child.x += x
                child.y += y
            column_y[col] += full.h + 100
            placed.append((name, full))
        width = columns * col_width + 60
        height = max(column_y) + 140
        page = d.Page(index, "Logical: " + area, width, height)
        page.add(d.text("legend", 60, 20, width - 120, 50,
                        "Complete tables show all stored columns. [ref] boxes repeat primary keys only. "
                        "Each connector is one FK constraint. Compound FK columns are labelled together."))
        for name, full in placed:
            page.add(full)
            for seq, (col, target, tcol, ce, pe) in enumerate(tables[name].fks):
                pkrows = [("PK", c) for mark, c in tables[target].rows if "PK" in mark]
                _, source_cell = full.meta["rows"][col]
                pk_index = next(i for i, (_, c) in enumerate(pkrows) if c == tcol)
                sy = source_cell.cy
                stub_y = sy - d.HEAD_H - pk_index * d.ROW_H - d.ROW_H / 2
                stub = d.table_box(f"ref_{name}_{col}", full.x + 490, stub_y, target,
                                   pkrows, width=290, reference=True)
                page.add(stub)
                dst_marker, _ = stub.meta["rows"][tcol]
                label = "(workshop_id, bay_no)" if name == "ServiceJob" and col == "bay_no" else None
                style = f"startArrow={ce};endArrow={pe};startFill=0;endFill=0;startSize=12;endSize=12;"
                edge = d.edge(source_cell, dst_marker, label=label, src_port=(1, .5), dst_port=(0, .5),
                              eid=f"fk_{name}_{col}", style_extra=style)
                edge.properties = {"fkTable": name, "fkColumns": col, "referencedTable": target,
                                   "referencedColumns": tcol}
                if label:
                    edge.properties.update(fkColumns="workshop_id,bay_no", referencedColumns="workshop_id,bay_no")
                page.add(edge)
        page.add(d.title_block(page, page.name, "Crow's foot notation; [ref] = repeated primary key"))
        pages.append(page)
    return pages


def mdl_areas(m):
    return list(dict.fromkeys(m.entities[n].area for n in m.order))
