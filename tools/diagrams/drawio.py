"""Small helper that writes uncompressed draw.io XML (mxfile > diagram > mxGraphModel > root).

Every shape is black on white. Edges are straight segments between exact
perimeter points (exitX/exitY/entryX/entryY with perimeter projection off), so
check_layout.py can recompute every line exactly as draw.io draws it.
"""
import math
from xml.sax.saxutils import escape, quoteattr

BASE = ("strokeColor=#000000;fillColor=#FFFFFF;fontColor=#000000;strokeWidth=1;shadow=0;"
        "rounded=0;fontFamily=Helvetica;html=1;whiteSpace=wrap;")
EDGE_BASE = ("endArrow=none;startArrow=none;html=1;rounded=0;strokeColor=#000000;strokeWidth=1;"
             "fontFamily=Helvetica;fontColor=#000000;fontSize=11;labelBackgroundColor=#FFFFFF;"
             "edgeStyle=none;shadow=0;")

ENTITY_W, ENTITY_H = 140, 50
REL_W, REL_H = 140, 70
ATTR_H = 36
ISA_D = 30
TOTAL_GAP = 4


def attr_width(name):
    return max(80, 7 * len(name) + 30)


def rel_width(name):
    # Capitals in Helvetica 12 are about 8.4 px wide. The text sits on the centre
    # line, where the diamond is 77 percent of its full width once the line height
    # is taken off, so long names need a wider diamond.
    need = (8.4 * len(name) + 16) / 0.77
    return max(REL_W, int(math.ceil(need / 10.0)) * 10)


def _fmt(v):
    v = round(v, 2)
    return str(int(v)) if v == int(v) else str(v)


class Shape:
    """A vertex. Coordinates are absolute page coordinates (top left corner)."""

    def __init__(self, sid, kind, x, y, w, h, value="", style="", parent=None):
        self.id = sid
        self.kind = kind
        self.x, self.y, self.w, self.h = x, y, w, h
        self.value = value
        self.style = style
        self.parent = parent
        self.children = []
        self.meta = {}

    @property
    def cx(self):
        return self.x + self.w / 2

    @property
    def cy(self):
        return self.y + self.h / 2

    def point(self, fx, fy):
        return (self.x + fx * self.w, self.y + fy * self.h)

    def cells(self):
        out = [_vertex(self.id, self.value, self.style, self.x, self.y, self.w, self.h, "1")]
        for c in self.children:
            out.append(_vertex(c.id, c.value, c.style, c.x - self.x, c.y - self.y, c.w, c.h, self.id))
        return out


class Edge:
    def __init__(self, eid, src, dst, sfx, sfy, dfx, dfy, label=None, total=False,
                 label_dist=None, points=None, style_extra="", label_rel=None):
        self.id = eid
        self.src, self.dst = src, dst
        self.sf = (sfx, sfy)
        self.df = (dfx, dfy)
        self.label = label
        self.total = total
        self.label_dist = label_dist
        self.points = points or []
        self.style_extra = style_extra
        self.label_rel = label_rel
        self.label_offset = (0, 0)
        self.properties = {}

    def path(self):
        return [self.src.point(*self.sf)] + list(self.points) + [self.dst.point(*self.df)]

    def length(self):
        p = self.path()
        return sum(math.dist(p[i], p[i + 1]) for i in range(len(p) - 1))

    def label_x(self):
        if self.label_rel is not None:
            return self.label_rel
        if self.label_dist is None:
            return 0
        L = self.length() or 1
        return max(-1, min(1, -1 + 2 * self.label_dist / L))

    def label_center(self):
        p = self.path()
        L = self.length()
        target = (self.label_x() + 1) / 2 * L
        for i in range(len(p) - 1):
            seg = math.dist(p[i], p[i + 1])
            if target <= seg or i == len(p) - 2:
                t = target / seg if seg else 0
                return (p[i][0] + t * (p[i + 1][0] - p[i][0]) + self.label_offset[0],
                        p[i][1] + t * (p[i + 1][1] - p[i][1]) + self.label_offset[1])
            target -= seg
        return p[-1]

    def cells(self):
        style = EDGE_BASE + self.style_extra
        if self.total:
            style += f"shape=link;width={TOTAL_GAP};"
        style += (f"exitX={_fmt(self.sf[0])};exitY={_fmt(self.sf[1])};exitDx=0;exitDy=0;exitPerimeter=0;"
                  f"entryX={_fmt(self.df[0])};entryY={_fmt(self.df[1])};entryDx=0;entryDy=0;entryPerimeter=0;")
        value = escape(self.label or "")
        pts = ""
        if self.points:
            pts = '<Array as="points">' + "".join(
                f'<mxPoint x="{_fmt(x)}" y="{_fmt(y)}"/>' for x, y in self.points) + "</Array>"
        geo = (f'<mxGeometry x="{_fmt(self.label_x())}" relative="1" as="geometry">{pts}'
               f'<mxPoint x="{_fmt(self.label_offset[0])}" y="{_fmt(self.label_offset[1])}" as="offset"/></mxGeometry>')
        properties = "".join(f" {key}={quoteattr(val)}" for key, val in sorted(self.properties.items()))
        return [f'<mxCell id={quoteattr(self.id)} value={quoteattr(value)} style={quoteattr(style)}{properties} '
                f'edge="1" parent="1" source={quoteattr(self.src.id)} target={quoteattr(self.dst.id)}>'
                f'{geo}</mxCell>']


def _vertex(cid, value, style, x, y, w, h, parent):
    return (f'<mxCell id={quoteattr(cid)} value={quoteattr(value)} style={quoteattr(style)} '
            f'vertex="1" parent={quoteattr(parent)}>'
            f'<mxGeometry x="{_fmt(x)}" y="{_fmt(y)}" width="{_fmt(w)}" height="{_fmt(h)}" as="geometry"/>'
            f'</mxCell>')


def entity(id, x, y, name, weak=False, border=False):
    style = BASE + "fontSize=12;verticalAlign=middle;align=center;"
    s = Shape(id, "entity", x, y, ENTITY_W, ENTITY_H, escape(name), style)
    s.meta["name"] = name
    s.meta["border"] = border
    if weak:
        inner = Shape(id + "_in", "inner", x + 6, y + 6, ENTITY_W - 12, ENTITY_H - 12, "",
                      BASE.replace("fillColor=#FFFFFF", "fillColor=none") + "fontSize=12;")
        s.children.append(inner)
    return s


def relationship(id, x, y, name, identifying=False, width=None):
    w = width or rel_width(name)
    style = BASE + "shape=rhombus;perimeter=rhombusPerimeter;fontSize=12;"
    s = Shape(id, "rel", x, y, w, REL_H, escape(name), style)
    s.meta["name"] = name
    if identifying:
        d = 5.0
        side = math.hypot(w / 2, REL_H / 2)
        a = w / 2 - d * side / (REL_H / 2)
        b = REL_H / 2 - d * side / (w / 2)
        inner = Shape(id + "_in", "inner", x + w / 2 - a, y + REL_H / 2 - b, 2 * a, 2 * b, "",
                      BASE.replace("fillColor=#FFFFFF", "fillColor=none")
                      + "shape=rhombus;perimeter=rhombusPerimeter;fontSize=12;")
        s.children.append(inner)
    return s


def attribute(id, x, y, name, key=False, partial=False, multivalued=False, derived=False,
              composite_parent=None, width=None):
    w = width or attr_width(name)
    style = BASE + "ellipse;perimeter=ellipsePerimeter;fontSize=11;"
    if key:
        style += "fontStyle=4;"
    if derived:
        style += "dashed=1;dashPattern=4 3;"
    s = Shape(id, "attr", x, y, w, ATTR_H, escape(name), style)
    s.meta.update(name=name, composite_parent=composite_parent)
    if multivalued:
        s.children.append(Shape(id + "_in", "inner", x + 4, y + 4, w - 8, ATTR_H - 8, "",
                                BASE.replace("fillColor=#FFFFFF", "fillColor=none")
                                + "ellipse;perimeter=ellipsePerimeter;"))
    if partial:
        tw = 6.2 * len(name)
        s.children.append(Shape(id + "_pk", "inner", x + (w - tw) / 2, y + ATTR_H / 2 + 6, tw, 2, "",
                                "line;strokeColor=#000000;fillColor=none;strokeWidth=1;dashed=1;"
                                "dashPattern=3 2;html=1;"))
    return s


def isa_circle(id, x, y, kind):
    style = BASE + "ellipse;perimeter=ellipsePerimeter;fontSize=12;aspect=fixed;"
    return Shape(id, "isa", x, y, ISA_D, ISA_D, kind, style)


def edge(src, dst, label=None, total=False, src_port=None, dst_port=None, label_dist=None,
         points=None, eid=None, style_extra="", label_rel=None):
    """Straight connector. src_port and dst_port are (fx, fy) fractions of the shapes' bounds."""
    sp = src_port or (0.5, 0.5)
    dp = dst_port or (0.5, 0.5)
    return Edge(eid or f"e_{src.id}_{dst.id}", src, dst, sp[0], sp[1], dp[0], dp[1], label, total,
                label_dist, points, style_extra, label_rel)


def text(id, x, y, w, h, value, border=False, align="left", font_size=11):
    stroke = "#000000" if border else "none"
    style = (f"text;html=1;strokeColor={stroke};fillColor=#FFFFFF;fontColor=#000000;fontFamily=Helvetica;"
             f"fontSize={font_size};align={align};verticalAlign=middle;whiteSpace=wrap;spacingLeft=8;"
             f"spacingRight=8;strokeWidth=1;rounded=0;shadow=0;")
    return Shape(id, "text", x, y, w, h, value, style)


TITLE_W, TITLE_H = 380, 84


def title_block(page, title, notation):
    value = (f"<b>{escape(title)}</b><br>Smart Car Showroom MIS<br>"
             f"Usman Ibrahim 24i-2038, Alishba Inam 24i-2036<br>{escape(notation)}")
    return text(f"title_{page.index}", page.width - TITLE_W - 30, page.height - TITLE_H - 30,
                TITLE_W, TITLE_H, value, border=True)


ROW_H = 20
HEAD_H = 30
MARK_W = 46


def table_box(id, x, y, name, rows, width=None, row_heights=None, reference=False):
    """Crow's foot table: a header row and one row per (marker, column).

    Returns the container shape. Each row is a child shape whose id is
    f"{id}.{column}", so connectors can attach to the exact row.
    """
    w = width or max(150, MARK_W + 16 + int(6.6 * max([len(c) for _, c in rows] + [len(name) + 2])))
    row_heights = row_heights or [ROW_H] * len(rows)
    h = HEAD_H + sum(row_heights)
    t = Shape(id, "table", x, y, w, h, "",
              "rounded=0;strokeColor=#000000;fillColor=#FFFFFF;strokeWidth=1;shadow=0;html=1;"
              "container=1;collapsible=0;recursiveResize=0;")
    t.meta["name"] = name
    heading = name + (" [ref]" if reference else "")
    head = Shape(id + ".head", "row", x, y, w, HEAD_H, f"<b>{escape(heading)}</b>",
                 BASE + "fontSize=12;align=center;verticalAlign=middle;")
    t.children.append(head)
    t.meta["rows"] = {}
    ry = y + HEAD_H
    for (mark, col), rh in zip(rows, row_heights):
        m = Shape(f"{id}.{col}.m", "row", x, ry, MARK_W, rh, escape(mark),
                  BASE + "fontSize=10;align=center;verticalAlign=middle;")
        c = Shape(f"{id}.{col}", "row", x + MARK_W, ry, w - MARK_W, rh, escape(col),
                  BASE + "fontSize=11;align=left;verticalAlign=middle;spacingLeft=6;")
        t.children += [m, c]
        t.meta["rows"][col] = (m, c)
        ry += rh
    return t


class Page:
    def __init__(self, index, name, width, height):
        self.index = index
        self.name = name
        self.width, self.height = width, height
        self.shapes = []
        self.edges = []

    def add(self, item):
        if isinstance(item, Edge):
            self.edges.append(item)
        else:
            self.shapes.append(item)
        return item

    def xml(self):
        cells = ['<mxCell id="0"/>', '<mxCell id="1" parent="0"/>']
        for s in self.shapes:
            cells += s.cells()
        for e in self.edges:
            cells += e.cells()
        body = "".join(cells)
        return (f'<diagram id="page{self.index}" name={quoteattr(self.name)}>'
                f'<mxGraphModel dx="1400" dy="900" grid="1" gridSize="10" guides="1" tooltips="1" '
                f'connect="1" arrows="1" fold="1" page="1" pageScale="1" pageWidth="{self.width}" '
                f'pageHeight="{self.height}" math="0" shadow="0" background="#FFFFFF">'
                f'<root>{body}</root></mxGraphModel></diagram>')


def save(path, pages):
    xml = ('<mxfile host="drawio" agent="tools/diagrams/drawio.py" version="24.0.0" compressed="false">'
           + "\n".join(p.xml() for p in pages) + "</mxfile>\n")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(xml)
