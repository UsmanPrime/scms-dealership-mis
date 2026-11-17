"""Approximate SVG preview renderer retained for quick layout debugging.

Use export_drawio.py for actual draw.io Desktop PNG and PDF deliverables.

It draws each page of a .drawio file as SVG with the same geometry that
check_layout.py computes, then asks headless Microsoft Edge (already on the
machine) to save a PNG. It only approximates draw.io's text rendering, so the
final check is still a look in draw.io itself.

Usage: python preview.py [file.drawio] [outdir] [page numbers...]
"""
import html
import math
import os
import re
import subprocess
import sys

import check_layout as cl

EDGE_EXE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"


def esc(s):
    return html.escape(s, quote=True)


def text_lines(value):
    v = html.unescape(value or "")
    v = v.replace("<br>", "\n").replace("<br/>", "\n")
    bold = "<b>" in v
    v = re.sub(r"<[^>]+>", "", v)
    return v.split("\n"), bold


def marker(x, y, ang, kind):
    """Crow's foot end drawn at point (x, y); ang points from the end into the edge."""
    ux, uy = math.cos(ang), math.sin(ang)
    px, py = -uy, ux
    out = []

    def line(a, b):
        out.append(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" stroke="black"/>')

    def bar(t):
        c = (x + ux * t, y + uy * t)
        line((c[0] + px * 6, c[1] + py * 6), (c[0] - px * 6, c[1] - py * 6))

    def circle(t):
        c = (x + ux * t, y + uy * t)
        out.append(f'<circle cx="{c[0]:.1f}" cy="{c[1]:.1f}" r="4" fill="white" stroke="black"/>')

    def crow():
        tip = (x + ux * 10, y + uy * 10)
        line(tip, (x + px * 7, y + py * 7))
        line(tip, (x - px * 7, y - py * 7))

    if kind == "ERmandOne":
        bar(6); bar(10)
    elif kind == "ERzeroToOne":
        bar(6); circle(14)
    elif kind == "ERzeroToMany":
        crow(); circle(14)
    elif kind == "ERoneToMany":
        crow(); bar(13)
    elif kind == "ERmany":
        crow()
    return "".join(out)


def render(name, W, H, verts, edges):
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{int(W)}" height="{int(H)}" '
           f'font-family="Helvetica, Arial, sans-serif">',
           f'<rect width="{int(W)}" height="{int(H)}" fill="white"/>']
    order = sorted(verts.values(), key=lambda v: (v.parent is not None, v.id))
    for v in order:
        st = v.style
        dash = ' stroke-dasharray="4 3"' if st.get("dashed") == "1" else ""
        fill = "none" if st.get("fillColor") == "none" else "white"
        stroke = "none" if st.get("strokeColor") == "none" else "black"
        x, y, w, h = v.x, v.y, v.w, v.h
        if "line" in st and v.shape == "rect" and h <= 4:
            out.append(f'<line x1="{x:.1f}" y1="{y + h / 2:.1f}" x2="{x + w:.1f}" y2="{y + h / 2:.1f}" '
                       f'stroke="black" stroke-dasharray="3 2"/>')
            continue
        if v.shape == "ellipse":
            out.append(f'<ellipse cx="{x + w / 2:.1f}" cy="{y + h / 2:.1f}" rx="{w / 2:.1f}" ry="{h / 2:.1f}" '
                       f'fill="{fill}" stroke="{stroke}"{dash}/>')
        elif v.shape == "rhombus":
            pts = f"{x + w / 2},{y} {x + w},{y + h / 2} {x + w / 2},{y + h} {x},{y + h / 2}"
            out.append(f'<polygon points="{pts}" fill="{fill}" stroke="{stroke}"{dash}/>')
        else:
            out.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="{fill}" '
                       f'stroke="{stroke}"{dash}/>')
        lines, bold = text_lines(v.value)
        if any(lines):
            fs = float(st.get("fontSize", 11))
            under = ' text-decoration="underline"' if st.get("fontStyle") == "4" else ""
            align = st.get("align", "center")
            lh = fs * 1.2
            y0 = y + h / 2 - lh * (len(lines) - 1) / 2 + fs * 0.35
            for i, ln in enumerate(lines):
                if align == "left":
                    tx, anchor = x + float(st.get("spacingLeft", 2)) + 2, "start"
                else:
                    tx, anchor = x + w / 2, "middle"
                weight = ' font-weight="bold"' if bold and i == 0 else ""
                out.append(f'<text x="{tx:.1f}" y="{y0 + i * lh:.1f}" font-size="{fs}" text-anchor="{anchor}"'
                           f'{under}{weight}>{esc(ln)}</text>')
    for e in edges:
        pts = e.pts
        if e.style.get("shape") == "link":
            gap = float(e.style.get("width", 4)) / 2
            for sgn in (1, -1):
                seg = []
                for i in range(len(pts) - 1):
                    (x0, y0), (x1, y1) = pts[i], pts[i + 1]
                    L = math.dist(pts[i], pts[i + 1]) or 1
                    nx, ny = -(y1 - y0) / L * gap * sgn, (x1 - x0) / L * gap * sgn
                    seg.append(f"M{x0 + nx:.1f},{y0 + ny:.1f} L{x1 + nx:.1f},{y1 + ny:.1f}")
                out.append(f'<path d="{" ".join(seg)}" stroke="black" fill="none"/>')
        else:
            d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in pts)
            out.append(f'<path d="{d}" stroke="black" fill="none"/>')
        for key, a, b in (("startArrow", pts[0], pts[1]), ("endArrow", pts[-1], pts[-2])):
            k = e.style.get(key, "none")
            if k.startswith("ER"):
                out.append(marker(a[0], a[1], math.atan2(b[1] - a[1], b[0] - a[0]), k))
        if e.label:
            bx0, by0, bx1, by1 = cl.label_box(e)
            txt = re.sub(r"<[^>]+>", "", html.unescape(e.label[0]))
            out.append(f'<rect x="{bx0:.1f}" y="{by0:.1f}" width="{bx1 - bx0:.1f}" height="{by1 - by0:.1f}" '
                       f'fill="white"/>')
            out.append(f'<text x="{(bx0 + bx1) / 2:.1f}" y="{(by0 + by1) / 2 + 4:.1f}" font-size="11" '
                       f'text-anchor="middle">{esc(txt)}</text>')
    out.append("</svg>")
    return "\n".join(out)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    path = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else cl.DEFAULT
    outdir = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else os.path.join(here, "preview")
    only = {int(a) for a in sys.argv[3:]}
    outdir = os.path.abspath(outdir)
    os.makedirs(outdir, exist_ok=True)
    for i, (name, W, H, verts, edges, _) in enumerate(cl.load(path), 1):
        if only and i not in only:
            continue
        svg = os.path.join(outdir, f"page_{i}.svg")
        with open(svg, "w", encoding="utf-8") as f:
            f.write(render(name, W, H, verts, edges))
        png = os.path.join(outdir, f"page_{i}.png")
        for _ in range(3):
            try:
                subprocess.run([EDGE_EXE, "--headless", "--disable-gpu", "--hide-scrollbars",
                                f"--screenshot={png}", f"--window-size={int(W)},{int(H)}",
                                "file:///" + svg.replace("\\", "/")], capture_output=True, timeout=120)
                break
            except subprocess.TimeoutExpired:
                continue
        print(png)


if __name__ == "__main__":
    main()
