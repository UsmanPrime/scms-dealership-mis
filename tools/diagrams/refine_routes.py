"""Short deterministic detours for crowded Chen relationship connectors."""
import math

from chen import _cross, _seg_box, _grow


def refine(page):
    shapes = page.shapes

    def segments(path):
        return list(zip(path, path[1:]))

    def crossings(edge, path):
        return sum(_cross(a, b, c, d) for a, b in segments(path)
                   for other in page.edges if other is not edge
                   for c, d in segments(other.path()))

    candidates = [edge for edge in page.edges if edge.dst.kind == "rel"
                  or (page.index == 1 and "isa" in (edge.src.kind, edge.dst.kind))]
    for edge in sorted(candidates, key=lambda e: (-crossings(e, e.path()), e.id)):
        old = crossings(edge, edge.path())
        if old == 0:
            continue
        start, end = edge.path()[0], edge.path()[-1]

        def outward(shape, port, point):
            fx, fy = port
            dx = -1 if fx == 0 else 1 if fx == 1 else 0
            dy = -1 if fy == 0 else 1 if fy == 1 else 0
            return (point[0] + dx * 24, point[1] + dy * 24)

        first = outward(edge.src, edge.sf, start)
        last = outward(edge.dst, edge.df, end)
        routes = []
        for x in range(40, int(page.width) - 40, 80):
            routes.append([first, (x, first[1]), (x, last[1]), last])
        for y in range(40, int(page.height) - 40, 80):
            routes.append([first, (first[0], y), (last[0], y), last])
        best = (old, edge.length(), edge.points)
        for points in routes:
            path = [start] + points + [end]
            blocked = False
            for shape in shapes:
                if shape is edge.src or shape is edge.dst:
                    test_segments = segments(path)[1:-1]
                else:
                    test_segments = segments(path)
                box = _grow((shape.x, shape.y, shape.x + shape.w, shape.y + shape.h), 6)
                if any(_seg_box(a, b, box) for a, b in test_segments):
                    blocked = True
                    break
            if blocked:
                continue
            count = crossings(edge, path)
            length = sum(math.dist(a, b) for a, b in segments(path))
            if count < old and (count, length) < best[:2]:
                best = (count, length, points)
        edge.points = best[2]
