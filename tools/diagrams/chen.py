"""Chen notation page builder used by erd_layout.py.

The layout script gives explicit centre coordinates for every entity, diamond
and specialization circle, and says on which side of an entity each group of
attributes fans out. This module turns that into shapes and straight edges:
it stacks the attribute ellipses, spreads the connection points along each
entity side in angle order (so lines that meet at one entity never cross each
other), and writes the (min,max) labels next to the entity end of each edge.
"""
import math
import json
from pathlib import Path

import drawio as d

SIB = 14          # gap between ellipses of one fan
CHILD_GAP = 40    # gap between a composite attribute and its components
ATTR_GAP = 60     # minimum gap between an attribute fan and its owner
LABEL_DIST = 34
FAN_SPECS = json.loads(Path(__file__).with_name("chen_fans.json").read_text(encoding="utf-8"))


class Item:
    def __init__(self, name, key=False, partial=False, derived=False, multivalued=False, children=None):
        self.name = name
        self.key = key
        self.partial = partial
        self.derived = derived
        self.multivalued = multivalued
        self.children = children or []

    @property
    def w(self):
        return d.attr_width(self.name)


def items_for(model, ent_name):
    """Chen attributes of an entity in data dictionary order. FKs are drawn as relationships."""
    e = model.entities[ent_name]
    out, comp = [], {}
    keyparts = [a for a in e.attrs if a.kind.startswith("key part") and not a.is_fk]
    for a in e.attrs:
        if a.is_fk or a.kind.startswith("relationship"):
            continue
        if a.kind.startswith("key part"):
            if a is keyparts[0]:
                out.append(Item("transition_key", key=True, children=[Item(k.name) for k in keyparts]))
            continue
        if a.composite:
            parent = a.composite
            if parent not in comp:
                comp[parent] = Item(parent)
                out.append(comp[parent])
            comp[parent].children.append(Item(a.name.split(".", 1)[1]))
            continue
        if a.multivalued:
            out.append(Item(a.name.strip("{}"), multivalued=True,
                            children=[Item(c) for c in a.components()]))
            continue
        out.append(Item(a.name, key=a.is_key and not a.is_partial, partial=a.is_partial,
                        derived=a.is_derived))
    return out


def rel_items(rel):
    return [Item(a.name, derived=a.is_derived) for a in rel.attr_defs]


def key_item(model, ent_name):
    for it in items_for(model, ent_name):
        if it.key or it.partial:
            return it
    return None


class End:
    """One end of an edge that touches a shape side."""

    def __init__(self, shape, side, fixed=None):
        self.shape = shape
        self.side = side
        self.fixed = fixed
        self.frac = None
        self.slot = None

    def port(self):
        if self.fixed is not None:
            return self.fixed
        f = self.frac if self.frac is not None else 0.5
        return {"L": (0, f), "R": (1, f), "T": (f, 0), "B": (f, 1)}[self.side]

    def anchor(self):
        return self.shape.point(*self.port())


CUPS = ("\u222a", "\u2229", "\u2282", "\u2283")
TIPS = {"L": (0, 0.5), "R": (1, 0.5), "T": (0.5, 0), "B": (0.5, 1)}
OPP = {"L": "R", "R": "L", "T": "B", "B": "T"}


def facing(src, dst):
    """Side of src that faces dst, using the larger of the two gaps."""
    dx, dy = dst.cx - src.cx, dst.cy - src.cy
    gx = abs(dx) - (src.w + dst.w) / 2
    gy = abs(dy) - (src.h + dst.h) / 2
    if gx >= gy:
        return "R" if dx > 0 else "L"
    return "B" if dy > 0 else "T"


def _gap(a, b):
    dx = max(b[0] - a[2], a[0] - b[2], 0)
    dy = max(b[1] - a[3], a[1] - b[3], 0)
    return (dx * dx + dy * dy) ** 0.5


def _grow(b, g):
    return (b[0] - g, b[1] - g, b[2] + g, b[3] + g)


def _cross(p1, p2, p3, p4):
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    return o(p3, p4, p1) * o(p3, p4, p2) < 0 and o(p1, p2, p3) * o(p1, p2, p4) < 0


def _seg_box(p, q, b):
    """Segment pq intersects box b (Liang Barsky clipping)."""
    x0, y0, x1, y1 = b
    dx, dy = q[0] - p[0], q[1] - p[1]
    t0, t1 = 0.0, 1.0
    for pp, qq in ((-dx, p[0] - x0), (dx, x1 - p[0]), (-dy, p[1] - y0), (dy, y1 - p[1])):
        if pp == 0:
            if qq < 0:
                return False
        else:
            t = qq / pp
            if pp < 0:
                t0 = max(t0, t)
            else:
                t1 = min(t1, t)
            if t0 > t1:
                return False
    return True


class Chen:
    def __init__(self, model, index, name, width, height, notation="Chen notation with (min,max), Elmasri and Navathe"):
        self.m = model
        self.page = d.Page(index, name, width, height)
        self.notation = notation
        self.ents = {}
        self.links = []   # (eid, End a, End b, label, total, extra)
        self.n = 0
        self.choices = []

    def _id(self, base):
        self.n += 1
        return f"{base}_{self.n}"

    def ent(self, name, cx, cy, border=False):
        e = d.entity("ent_" + name, cx - d.ENTITY_W / 2, cy - d.ENTITY_H / 2, name,
                     weak=self.m.entities[name].weak, border=border)
        self.page.add(e)
        self.ents[name] = e
        return e

    def link(self, a, b, a_side=None, b_side=None, label=None, total=False, extra="", label_dist=LABEL_DIST,
             points=None):
        """Edge from shape a to shape b. Entities get spread ports, others use their tips."""
        a_side = a_side or facing(a, b)
        b_side = b_side or facing(b, a)
        ea = End(a, a_side, None if a.kind == "entity" else TIPS[a_side])
        eb = End(b, b_side, None if b.kind == "entity" else TIPS[b_side])
        ea.points = points or []
        self.links.append([self._id("e"), ea, eb, label, total, extra, label_dist])
        return ea, eb

    def _place_item(self, it, x, y, prefix):
        s = d.attribute(self._id(prefix), x, y, it.name, key=it.key, partial=it.partial,
                        multivalued=it.multivalued, derived=it.derived)
        self.page.add(s)
        return s

    def _fan_layout(self, owner, side, items, gap=None, offset=0):
        """Positions for a fan: list of (item, x, y, parent index or None)."""
        P = d.ATTR_H + SIB
        out = []
        if side in "LR":
            slots = [max(1, len(it.children)) for it in items]
            total_h = sum(slots) * P - SIB
            if gap is None:
                gap = max(ATTR_GAP, int(0.28 * total_h / 2))
            y = owner.cy - total_h / 2 + offset
            for it, s in zip(items, slots):
                block_h = s * P - SIB
                py = y + block_h / 2 - d.ATTR_H / 2
                px = owner.x - gap - it.w if side == "L" else owner.x + owner.w + gap
                pi = len(out)
                out.append((it, px, py, None))
                cy = y
                for ch in it.children:
                    cx = px - CHILD_GAP - ch.w if side == "L" else px + it.w + CHILD_GAP
                    out.append((ch, cx, cy, pi))
                    cy += P
                y += block_h + SIB
        else:
            widths = []
            for it in items:
                cw = sum(c.w for c in it.children) + SIB * (len(it.children) - 1) if it.children else 0
                widths.append(max(it.w, cw))
            total_w = sum(widths) + SIB * (len(items) - 1)
            if gap is None:
                gap = max(ATTR_GAP, int(0.12 * total_w / 2))
            x = owner.cx - total_w / 2 + offset
            for it, bw in zip(items, widths):
                px = x + (bw - it.w) / 2
                py = owner.y - gap - d.ATTR_H if side == "T" else owner.y + owner.h + gap
                pi = len(out)
                out.append((it, px, py, None))
                if it.children:
                    cw = sum(c.w for c in it.children) + SIB * (len(it.children) - 1)
                    cx = x + (bw - cw) / 2
                    cy = py - CHILD_GAP - d.ATTR_H if side == "T" else py + d.ATTR_H + CHILD_GAP
                    for ch in it.children:
                        out.append((ch, cx, cy, pi))
                        cx += ch.w + SIB
                x += bw + SIB
        return out

    def fan(self, owner, side, items, gap=None, offset=0, label=None):
        """Stack items as a column (L, R) or a row (T, B) next to owner and connect them."""
        if not items:
            return []
        shapes, tops = [], []
        for it, x, y, pi in self._fan_layout(owner, side, items, gap, offset):
            sh = self._place_item(it, x, y, "a")
            if pi is None:
                self.link(owner, sh, side, OPP[side])
                tops.append(sh)
            else:
                self.link(shapes[pi], sh, side, OPP[side])
            shapes.append(sh)
        return tops

    def _obstacles(self):
        boxes = [(sh, (sh.x, sh.y, sh.x + sh.w, sh.y + sh.h)) for sh in self.page.shapes]
        segs = []
        for eid, ea, eb, *_ in self.links:
            # an unassigned entity end leaves from the middle of its side
            p = ea.anchor() if ea.fixed is not None else ea.shape.point(*TIPS[ea.side])
            q = eb.anchor() if eb.fixed is not None else eb.shape.point(*TIPS[eb.side])
            segs.append(((ea.shape, eb.shape), p, q))
        return boxes, segs

    def _score(self, owner, side, lay, boxes, segs):
        W, H = self.page.width, self.page.height
        score = 0.0
        tb = (W - d.TITLE_W - 30 - 60, H - d.TITLE_H - 30 - 60, W, H)
        mid = {"L": (owner.x, owner.cy), "R": (owner.x + owner.w, owner.cy),
               "T": (owner.cx, owner.y), "B": (owner.cx, owner.y + owner.h)}[side]
        placed = []
        for it, x, y, pi in lay:
            b = (x, y, x + it.w, y + d.ATTR_H)
            placed.append(b)
            if b[0] < 20 or b[1] < 20 or b[2] > W - 20 or b[3] > H - 20:
                score += 5000
            if _gap(b, tb) < 1:
                score += 5000
            for sh, ob in boxes:
                if sh is owner:
                    continue
                g = _gap(b, ob)
                if g < ATTR_GAP:
                    score += 2000 + (ATTR_GAP - g) * 20
            if pi is None:
                tip = {"L": (b[2], (b[1] + b[3]) / 2), "R": (b[0], (b[1] + b[3]) / 2),
                       "T": ((b[0] + b[2]) / 2, b[3]), "B": ((b[0] + b[2]) / 2, b[1])}[side]
                for sh, ob in boxes:
                    if sh is owner:
                        continue
                    if _seg_box(mid, tip, _grow(ob, 6)):
                        score += 3000
                for (a, bb), p, q in segs:
                    if owner in (a, bb):
                        continue
                    if _cross(mid, tip, p, q):
                        score += 3000
                score += 0.05 * ((tip[0] - mid[0]) ** 2 + (tip[1] - mid[1]) ** 2) ** 0.5
        for (a, bb), p, q in segs:
            # the owner's own relationship lines count too: its attributes must not sit on them
            if a.kind == "attr" and bb is owner or bb.kind == "attr" and a is owner:
                continue
            for b in placed:
                if _seg_box(p, q, _grow(b, 6)):
                    score += 3000
        return score

    def auto(self, name, sides="LRTB", max_row=7, items=None, owner=None):
        """Choose the fan for an entity (or diamond) that collides with nothing nearby."""
        owner = owner or self.ents[name]
        items = items if items is not None else items_for(self.m, name)
        spec = FAN_SPECS.get(f"{self.page.index}:{name}")
        if spec is not None:
            i = 0
            for side, count, gap, offset in spec:
                self.fan(owner, side, items[i:i + count], gap, offset)
                i += count
            if i != len(items):
                raise ValueError(f"Explicit fan for {name} covers {i} of {len(items)} attributes")
            return spec
        n = len(items)
        boxes, segs = self._obstacles()
        cands = []
        for side in sides:
            if side in "LR":
                for off in range(-400, 401, 50):
                    for gx in (None, 100, 160, 240):
                        cands.append([(side, n, gx, off)])
            elif n <= max_row or sides in ("T", "B", "TB"):
                for off in range(-600, 601, 50):
                    for gx in (None, 100, 160):
                        cands.append([(side, n, gx, off)])
        if n >= 6:
            k = (n + 1) // 2
            for a, b in (("L", "R"), ("T", "B"), ("L", "T"), ("R", "T"), ("L", "B"), ("R", "B")):
                if a not in sides or b not in sides:
                    continue
                for off in range(-300, 301, 100):
                    for off2 in range(-300, 301, 100):
                        for kk in sorted({k, max(1, n - max_row)}):
                            if b in "TB" and n - kk > max_row:
                                continue
                            if a in "TB" and kk > max_row:
                                continue
                            cands.append([(a, kk, None, off), (b, n - kk, None, off2)])
        best = None
        for spec in cands:
            sc, i = 0.0, 0
            lays = []
            for side, cnt, gx, off in spec:
                lays.append((side, self._fan_layout(owner, side, items[i:i + cnt], gx, off)))
                i += cnt
            for side, lay in lays:
                sc += self._score(owner, side, lay, boxes, segs)
            if len(lays) == 2:
                for it, x, y, _ in lays[0][1]:
                    for jt, x2, y2, _ in lays[1][1]:
                        if _gap((x, y, x + it.w, y + d.ATTR_H), (x2, y2, x2 + jt.w, y2 + d.ATTR_H)) < ATTR_GAP:
                            sc += 2000
                sc += 40
            if best is None or sc < best[0]:
                best = (sc, spec)
        sc, spec = best
        i = 0
        for side, cnt, gx, off in spec:
            self.fan(owner, side, items[i:i + cnt], gx, off)
            i += cnt
        self.choices.append((name, spec, round(sc)))
        return spec

    def attrs(self, name, spec):
        """spec is a list of (side, count) or (side, count, gap, offset); attributes are taken in order."""
        items = items_for(self.m, name)
        owner = self.ents[name]
        i = 0
        for part in spec:
            side, count = part[0], part[1]
            gap = part[2] if len(part) > 2 else None
            off = part[3] if len(part) > 3 else 0
            self.fan(owner, side, items[i:i + count], gap, off)
            i += count
        if i != len(items):
            raise ValueError(f"{name}: spec covers {i} of {len(items)} attributes")

    def key(self, name, side=None, gap=ATTR_GAP, offset=0):
        it = key_item(self.m, name)
        if not it:
            return
        if side is None:
            self.auto(name, items=[it])
        else:
            self.fan(self.ents[name], side, [it], gap, offset)

    def rel(self, rid, cx=None, cy=None, a_side=None, b_side=None, a_tip=None, b_tip=None,
            attr_side=None, attr_gap=None, attr_offset=0, a_dist=LABEL_DIST, b_dist=LABEL_DIST, ends=None,
            a_points=None, b_points=None, roles=None):
        r = self.m.rel(rid)
        A, B = self.ents[r.a], self.ents[r.b]
        if cx is None:
            cx, cy = (A.cx + B.cx) / 2, (A.cy + B.cy) / 2
        w = d.rel_width(r.name)
        dm = d.relationship("rel_" + rid, cx - w / 2, cy - d.REL_H / 2, r.name, identifying=r.identifying)
        self.page.add(dm)
        endpoints = ((A, a_side, a_tip, r.amm, a_dist, a_points),
                     (B, b_side, b_tip, r.bmm, b_dist, b_points))
        for (ent, side, tip, mm, dist, pts), role in zip(endpoints, roles or ("", "")):
            total = mm[1] != "0"
            label = f"{role} {mm}" if role else mm
            self.link(ent, dm, side, tip, label=label, total=total, label_dist=dist, points=pts)
        if attr_side:
            self.fan(dm, attr_side, rel_items(r), attr_gap, attr_offset)
        return dm

    def isa(self, sup, subs, cx, cy, kind, total, sup_side=None, sub_sides=None):
        c = d.isa_circle("isa_" + sup, cx - d.ISA_D / 2, cy - d.ISA_D / 2, kind)
        self.page.add(c)
        self.link(self.ents[sup], c, sup_side, None, total=total)
        for i, s in enumerate(subs):
            ss = sub_sides[i] if sub_sides else None
            sub = self.ents[s]
            dx, dy = sub.cx - c.cx, sub.cy - c.cy
            # the subset symbol opens towards the superclass circle
            if abs(dy) >= abs(dx):
                cup = CUPS[0] if dy > 0 else CUPS[1]
            else:
                cup = CUPS[3] if dx > 0 else CUPS[2]
            self.link(c, sub, None, ss, label=cup)
            self.links[-1][6] = None
        return c

    def note(self, x, y, w, h, value):
        self.page.add(d.text(self._id("note"), x, y, w, h, value, border=False))

    def _assign_ports(self):
        groups = {}
        for eid, ea, eb, *_ in self.links:
            for me, other in ((ea, eb), (eb, ea)):
                if me.fixed is None:
                    groups.setdefault((me.shape.id, me.side), []).append((me, other))
        for (sid, side), lst in groups.items():
            shape = lst[0][0].shape
            mid = shape.point(*TIPS[side])

            def key(pair):
                o = pair[1]
                me = pair[0]
                if getattr(me, "points", None):
                    ox, oy = me.points[0]
                elif getattr(o, "points", None):
                    ox, oy = o.points[-1]
                else:
                    ox, oy = o.anchor() if o.fixed is not None else (o.shape.cx, o.shape.cy)
                dx, dy = ox - mid[0], oy - mid[1]
                return dy / (abs(dx) + 1e-6) if side in "LR" else dx / (abs(dy) + 1e-6)

            lst.sort(key=key)
            n = len(lst)
            span = 0.8 if n > 1 else 0
            for i, (me, _) in enumerate(lst):
                me.frac = 0.5 if n == 1 else 0.1 + span * i / (n - 1)

    def check_complete(self):
        """Every full entity must show exactly the attributes of the data dictionary."""
        for name, ent in self.ents.items():
            want = len(items_for(self.m, name))
            got = sum(1 for _, ea, eb, *_ in self.links if ea.shape is ent and eb.shape.kind == "attr")
            if ent.meta.get("border"):
                want = 1 if key_item(self.m, name) else 0
            if got != want:
                raise ValueError(f"page {self.page.index}: {name} shows {got} attributes, model has {want}")

    def finish(self):
        self.check_complete()
        self._assign_ports()
        for eid, ea, eb, label, total, extra, dist in self.links:
            label_rel = 0 if label in CUPS else None
            self.page.add(d.edge(ea.shape, eb.shape, label=label, total=total, src_port=ea.port(),
                                 dst_port=eb.port(), label_dist=dist, eid=eid, style_extra=extra,
                                 label_rel=label_rel, points=ea.points))
        if self.page.index in (1, 4, 6):
            from refine_routes import refine
            refine(self.page)
        self.place_labels()
        index = self.page.index
        if 2 <= index <= 6:
            self.page.height += 130
            self.note(40, self.page.height - 100, self.page.width - 480, 66,
                      f"<b>Page {index} · Detailed Conceptual ERD</b><br>"
                      f"Main conceptual overview and legend on page 1. Logical mapping on page {index + 5}. "
                      "Entities repeated from another subject show key context only.")
        self.page.add(d.title_block(self.page, self.page.name, self.notation))
        return self.page

    def place_labels(self):
        """Place each participation label in free space near its entity end."""
        occupied = []
        for edge in self.page.edges:
            if not edge.label or edge.label in CUPS:
                continue
            candidates = []
            distances = (34, 50, 70, 90, 110)
            if " " in edge.label:
                distances += (130, 160, 200, 260, 320)
            for distance in distances:
                if distance > edge.length() - 25:
                    continue
                edge.label_dist = distance
                for dx, dy in ((0, 0), (0, -16), (0, 16), (-20, 0), (20, 0),
                               (-20, -18), (20, -18), (-20, 18), (20, 18), (0, -30), (0, 30)):
                    edge.label_offset = (dx, dy)
                    x, y = edge.label_center()
                    half_width = 3.1 * len(edge.label) + 2
                    box = (x - half_width, y - 9, x + half_width, y + 9)
                    score = 0
                    for shape in self.page.shapes:
                        if _gap(box, (shape.x, shape.y, shape.x + shape.w, shape.y + shape.h)) < 3:
                            score += 1000
                    for other in self.page.edges:
                        if other is edge:
                            continue
                        points = other.path()
                        if any(_seg_box(p, q, _grow(box, 2)) for p, q in zip(points, points[1:])):
                            score += 1000
                    score += sum(1000 for previous in occupied if _gap(box, previous) < 3)
                    candidates.append((score, distance + abs(dx) + abs(dy), distance, dx, dy, box))
            best = min(candidates)
            if best[0]:
                raise ValueError(f"No clear participation label on page {self.page.index}: {edge.id}")
            _, _, edge.label_dist, dx, dy, box = best
            edge.label_offset = (dx, dy)
            occupied.append(box)
