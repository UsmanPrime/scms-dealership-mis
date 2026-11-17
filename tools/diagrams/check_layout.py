"""Checks the layout of every page of a .drawio file.

Usage: python check_layout.py [file.drawio] [--verbose]

Per page it reports
  (a) overlapping shape bounding boxes,
  (b) edge segments that pass through a shape they are not attached to,
  (c) the number of edge crossings,
  (d) shapes or edge points outside the page area,
  (e) styles that use a colour other than #000000 or #FFFFFF,
and two extra checks we use while tuning coordinates:
  (f) spacing: attribute closer than 60 px to a shape outside its own fan,
      entity closer than 120 px to one of its diamonds,
  (g) (min,max) labels that touch a shape, another edge or another label.
"""
import math
import os
import re
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "01_ERD", "ERD.drawio")


def parse_style(s):
    out = {}
    for part in (s or "").split(";"):
        if not part:
            continue
        if "=" in part:
            k, v = part.split("=", 1)
            out[k] = v
        else:
            out[part] = "1"
    return out


class V:
    def __init__(self, cell, style, x, y, w, h, parent):
        self.id = cell.get("id")
        self.value = cell.get("value") or ""
        self.style = style
        self.x, self.y, self.w, self.h = x, y, w, h
        self.parent = parent

    @property
    def shape(self):
        if "ellipse" in self.style:
            return "ellipse"
        if self.style.get("shape") == "rhombus":
            return "rhombus"
        return "rect"

    @property
    def kind(self):
        sid = self.id
        if sid.startswith("ent_"):
            return "entity"
        if sid.startswith("rel_"):
            return "rel"
        if sid.startswith("isa_"):
            return "isa"
        if sid.startswith("a_"):
            return "attr"
        if sid.startswith("tbl_"):
            return "table"
        return "other"

    def box(self, grow=0):
        return (self.x - grow, self.y - grow, self.x + self.w + grow, self.y + self.h + grow)


class E:
    def __init__(self, cell, style, pts, label, source, target):
        self.id = cell.get("id")
        self.style = style
        self.pts = pts
        self.label = label
        self.source, self.target = source, target
        off = cell.find("mxGeometry/mxPoint[@as='offset']")
        self.label_offset = (float(off.get("x", 0)), float(off.get("y", 0))) if off is not None else (0, 0)


def load(path):
    root = ET.parse(path).getroot()
    pages = []
    for dia in root.findall("diagram"):
        model = dia.find("mxGraphModel")
        W, H = float(model.get("pageWidth")), float(model.get("pageHeight"))
        cells = model.find("root").findall("mxCell")
        byid = {c.get("id"): c for c in cells}
        verts = {}

        def absolute(cid):
            if cid in verts:
                return verts[cid]
            c = byid[cid]
            g = c.find("mxGeometry")
            x, y = float(g.get("x", 0)), float(g.get("y", 0))
            w, h = float(g.get("width", 0)), float(g.get("height", 0))
            p = c.get("parent")
            if p not in ("0", "1"):
                pv = absolute(p)
                x, y = x + pv.x, y + pv.y
            v = V(c, parse_style(c.get("style")), x, y, w, h, p if p not in ("0", "1") else None)
            verts[cid] = v
            return v

        for c in cells:
            if c.get("vertex") == "1":
                absolute(c.get("id"))
        edges = []
        for c in cells:
            if c.get("edge") != "1":
                continue
            st = parse_style(c.get("style"))
            s, t = verts[c.get("source")], verts[c.get("target")]
            p0 = (s.x + float(st.get("exitX", .5)) * s.w, s.y + float(st.get("exitY", .5)) * s.h)
            p1 = (t.x + float(st.get("entryX", .5)) * t.w, t.y + float(st.get("entryY", .5)) * t.h)
            mids = []
            g = c.find("mxGeometry")
            arr = g.find("Array")
            if arr is not None:
                mids = [(float(p.get("x")), float(p.get("y"))) for p in arr.findall("mxPoint")]
            pts = [p0] + mids + [p1]
            label = None
            if c.get("value"):
                rel = float(g.get("x", 0))
                label = (c.get("value"), rel)
            edges.append(E(c, st, pts, label, s, t))
        pages.append((dia.get("name"), W, H, verts, edges, [c.get("style") or "" for c in cells]))
    return pages


def seg_intersect(p1, p2, p3, p4):
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    d1, d2, d3, d4 = o(p3, p4, p1), o(p3, p4, p2), o(p1, p2, p3), o(p1, p2, p4)
    return ((d1 > 1e-9 and d2 < -1e-9) or (d1 < -1e-9 and d2 > 1e-9)) and \
           ((d3 > 1e-9 and d4 < -1e-9) or (d3 < -1e-9 and d4 > 1e-9))


def seg_hits_shape(p, q, v, shrink=1.5):
    """True when segment pq enters the interior of shape v (shrunk a little)."""
    x0, y0, x1, y1 = v.box(-shrink)
    if max(p[0], q[0]) < x0 or min(p[0], q[0]) > x1 or max(p[1], q[1]) < y0 or min(p[1], q[1]) > y1:
        return False
    if x1 <= x0 or y1 <= y0:
        return False
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    a, b = (x1 - x0) / 2, (y1 - y0) / 2
    n = max(8, int(math.dist(p, q) / 2))
    for i in range(n + 1):
        t = i / n
        x, y = p[0] + t * (q[0] - p[0]), p[1] + t * (q[1] - p[1])
        u, w = (x - cx) / a, (y - cy) / b
        if v.shape == "ellipse":
            inside = u * u + w * w < 1
        elif v.shape == "rhombus":
            inside = abs(u) + abs(w) < 1
        else:
            inside = abs(u) < 1 and abs(w) < 1
        if inside:
            return True
    return False


def seg_box_dist(p, q, box):
    """Distance from segment pq to an axis aligned box (0 if they touch)."""
    x0, y0, x1, y1 = box
    dx, dy = q[0] - p[0], q[1] - p[1]
    lo, hi = 0.0, 1.0
    for pp, qq in ((-dx, p[0]-x0), (dx, x1-p[0]), (-dy, p[1]-y0), (dy, y1-p[1])):
        if pp == 0:
            if qq < 0:
                break
        else:
            t = qq / pp
            if pp < 0:
                lo = max(lo, t)
            else:
                hi = min(hi, t)
            if lo > hi:
                break
    else:
        return 0
    def point_dist(a, b, c):
        ux, uy = c[0]-b[0], c[1]-b[1]
        den = ux*ux + uy*uy
        t = max(0, min(1, ((a[0]-b[0])*ux + (a[1]-b[1])*uy) / den)) if den else 0
        return math.hypot(a[0]-b[0]-t*ux, a[1]-b[1]-t*uy)
    endpoint = min(math.hypot(max(x0-a[0],0,a[0]-x1), max(y0-a[1],0,a[1]-y1)) for a in (p,q))
    return min(endpoint, *(point_dist(c,p,q) for c in ((x0,y0),(x1,y0),(x1,y1),(x0,y1))))


def box_gap(a, b):
    dx = max(b[0] - a[2], a[0] - b[2], 0)
    dy = max(b[1] - a[3], a[1] - b[3], 0)
    return math.hypot(dx, dy)


def overlap(a, b, tol=0.5):
    return a[0] < b[2] - tol and b[0] < a[2] - tol and a[1] < b[3] - tol and b[1] < a[3] - tol


def label_box(e):
    text, rel = e.label
    text = re.sub(r"<[^>]+>", "", text)
    pts = e.pts
    L = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
    target = (rel + 1) / 2 * L
    for i in range(len(pts) - 1):
        seg = math.dist(pts[i], pts[i + 1])
        if target <= seg or i == len(pts) - 2:
            t = target / seg if seg else 0
            x = pts[i][0] + t * (pts[i + 1][0] - pts[i][0])
            y = pts[i][1] + t * (pts[i + 1][1] - pts[i][1])
            break
        target -= seg
    w = 6.2 * len(text) + 2
    x += e.label_offset[0]
    y += e.label_offset[1]
    return (x - w / 2, y - 7, x + w / 2, y + 7)


def name_of(v):
    return re.sub(r"<[^>]+>", "", v.value or v.id)[:24]


def family(v, verts):
    """Ids of a shape, its parent and its children (they belong together)."""
    out = {v.id}
    if v.parent:
        out.add(v.parent)
    for o in verts.values():
        if o.parent == v.id:
            out.add(o.id)
    return out


COLOR_KEYS = re.compile(r"(\w*[Cc]olor)=([^;]+)")


def check_page(name, W, H, verts, edges, styles, verbose=False):
    top = [v for v in verts.values() if v.parent is None]
    rep = {k: [] for k in "abcdefg"}
    # (a)
    for i in range(len(top)):
        for j in range(i + 1, len(top)):
            if overlap(top[i].box(), top[j].box()):
                rep["a"].append(f"{top[i].id} / {top[j].id}")
    # (b)
    fam = {v.id: family(v, verts) for v in verts.values()}
    for e in edges:
        own = fam[e.source.id] | fam[e.target.id]
        for v in top:
            if v.id in own or (e.source.parent and v.id == e.source.parent) or \
                    (e.target.parent and v.id == e.target.parent):
                continue
            if v.kind == "table" and (e.source.parent == v.id or e.target.parent == v.id):
                continue
            for k in range(len(e.pts) - 1):
                if seg_hits_shape(e.pts[k], e.pts[k + 1], v):
                    rep["b"].append(f"{e.id} [{name_of(e.source)} - {name_of(e.target)}] through {v.id} {name_of(v)}")
                    break
    # (c)
    segs = []
    for e in edges:
        for k in range(len(e.pts) - 1):
            segs.append((e, e.pts[k], e.pts[k + 1]))
    for i in range(len(segs)):
        for j in range(i + 1, len(segs)):
            a, b = segs[i], segs[j]
            if a[0] is b[0]:
                continue
            if seg_intersect(a[1], a[2], b[1], b[2]):
                rep["c"].append(f"{a[0].id} [{name_of(a[0].source)} - {name_of(a[0].target)}] x "
                                f"{b[0].id} [{name_of(b[0].source)} - {name_of(b[0].target)}]")
    # (d)
    for v in verts.values():
        x0, y0, x1, y1 = v.box()
        if x0 < 0 or y0 < 0 or x1 > W or y1 > H:
            rep["d"].append(v.id)
    for e in edges:
        for p in e.pts:
            if not (0 <= p[0] <= W and 0 <= p[1] <= H):
                rep["d"].append(e.id)
                break
    # (e)
    for s in styles:
        for k, val in COLOR_KEYS.findall(s):
            if val.upper() not in ("#000000", "#FFFFFF", "NONE", "DEFAULT"):
                rep["e"].append(f"{k}={val}")
    # (f) spacing
    conn = {}
    for e in edges:
        conn.setdefault(e.source.id, set()).add(e.target.id)
        conn.setdefault(e.target.id, set()).add(e.source.id)

    def fan_root(v):
        # the entity or diamond an attribute belongs to
        seen = {v.id}
        stack = [v.id]
        while stack:
            cur = stack.pop()
            for o in conn.get(cur, ()):
                if o in seen:
                    continue
                if verts[o].kind in ("entity", "rel"):
                    return o
                if verts[o].kind == "attr":
                    seen.add(o)
                    stack.append(o)
        return None

    roots = {v.id: fan_root(v) for v in top if v.kind == "attr"}
    for v in top:
        if v.kind != "attr":
            continue
        for o in top:
            if o is v or o.kind in ("other", "table"):
                continue
            if o.kind == "attr" and roots.get(o.id) == roots[v.id]:
                if box_gap(v.box(), o.box()) < 10:
                    rep["f"].append(f"{v.id} {v.value} near {o.id} {o.value} (same fan)")
                continue
            limit = 60
            if box_gap(v.box(), o.box()) < limit - 0.5:
                rep["f"].append(f"{v.id} {v.value} {box_gap(v.box(), o.box()):.0f}px from {o.id} {o.value}")
    for e in edges:
        a, b = e.source, e.target
        if {a.kind, b.kind} == {"entity", "rel"}:
            g = box_gap(a.box(), b.box())
            if g < 119.5:
                rep["f"].append(f"{a.id}-{b.id} only {g:.0f}px")
    # edges passing very close to unrelated shapes
    for e in edges:
        own = fam[e.source.id] | fam[e.target.id]
        for v in top:
            if v.id in own or v.kind in ("other", "table"):
                continue
            for k in range(len(e.pts) - 1):
                dd = seg_box_dist(e.pts[k], e.pts[k + 1], v.box())
                if dd < 8:
                    rep["f"].append(f"{e.id} passes {dd:.0f}px from {v.id} {v.value}")
                    break
    # (g) labels
    labs = [(e, label_box(e)) for e in edges if e.label and e.label[0] not in "∪∩⊂⊃"]
    for i, (e, b) in enumerate(labs):
        for v in top:
            if v.id in (e.source.id, e.target.id) or v.kind in ("other",):
                continue
            if overlap(b, v.box(), 0):
                rep["g"].append(f"label of {e.id} on {v.id}")
        for o in edges:
            if o is e:
                continue
            for k in range(len(o.pts) - 1):
                if seg_box_dist(o.pts[k], o.pts[k + 1], b) < 1:
                    rep["g"].append(f"label of {e.id} touches {o.id}")
                    break
        for o, ob in labs[i + 1:]:
            if overlap(b, ob, 0):
                rep["g"].append(f"label of {e.id} on label of {o.id}")
    return rep


NAMES = {"a": "overlapping shapes", "b": "edges through shapes", "c": "edge crossings",
         "d": "outside page", "e": "colour styles", "f": "spacing warnings", "g": "label conflicts"}


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    verbose = "--verbose" in sys.argv
    path = args[0] if args else DEFAULT
    total_bad = 0
    diagrams = ET.parse(path).getroot().findall("diagram")
    page_ids = [dia.get("id") for dia in diagrams]
    if any(not pid or not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_.-]*", pid) for pid in page_ids) or len(set(page_ids)) != len(page_ids):
        print("Invalid or duplicate page identifiers")
        total_bad += 1
    for dia in diagrams:
        ids = [c.get("id") for c in dia.findall("mxGraphModel/root/mxCell")]
        if len(ids) != len(set(ids)):
            print("Duplicate cell identifiers:", dia.get("name"))
            total_bad += 1
    for i, (name, W, H, verts, edges, styles) in enumerate(load(path), 1):
        rep = check_page(name, W, H, verts, edges, styles, verbose)
        ents = sum(1 for v in verts.values() if v.kind in ("entity", "table") and v.parent is None)
        rels = sum(1 for v in verts.values() if v.kind == "rel" and v.parent is None)
        print(f"Page {i} {name} ({int(W)}x{int(H)}): {ents} entities or tables, {rels} relationships, "
              f"{len(edges)} edges")
        for k in "abcdefg":
            items = sorted(set(rep[k]))
            print(f"  ({k}) {NAMES[k]}: {len(items)}")
            if items and (verbose or k in "abde"):
                for it in items[:40]:
                    print("      " + it)
        total_bad += sum(len(set(rep[k])) for k in "abde")
        total_bad += len(set(rep["g"]))
        if name.startswith("Logical:") and len(set(rep["c"])) > 3:
            total_bad += 1
    return 1 if total_bad else 0


if __name__ == "__main__":
    sys.exit(main())
