"""TortikOS's mark: a turtle whose shell is a layer cake (a tortik), with
icing over the top and a cherry on it.

One definition, as flat polygons: tools/genmark.py exports it as SVG and PNG
and makes the four pictures the shutdown animation moves (res/mark), and
tools/genboot.py and tools/genhare.py draw it in the boot animation and on
Over The Hare's page. The greens and the cyan are markdef's.

shapes() is back to front, each (part, points, color), in a space where x runs
from about 10 to 318 and y from -10 to 210, y down. `part` is 'head' for the
neck and head, 'tail', 'legs' and 'shell', and the first three lie behind the
shell, so that he can pull them in.
"""
import math

from markdef import BG, LTGRN, MIDGRN, DKGREEN, CYAN

CREAM  = (255, 233, 196)      # the icing, and the cream between the layers
SHINE  = (255, 249, 240)      # the light on it
CHERRY = (232, 72, 90)
GLINT  = (253, 233, 235)      # and on the cherry, and in his eye

BOX = (8.0, -13.0, 321.0, 213.0)     # everything, with a little air
# How far each part goes for him to be all in his shell, which comes down to the
# ground over his feet. By part, in tools/genmark.py's and src/main.c's order
IN = {'head': (-112.0, 21.0), 'tail': (50.0, 11.0), 'legs': (0.0, -3.0), 'shell': (0.0, 21.0)}

CX, BASE = 138.0, 178.0              # the shell's middle, and its foot
A, H = 98.0, 130.0                   # its half width, and height
IA, IH = 102.0, 134.0                # the icing's, a little proud of it


def _edge(y, a, h):
    return a * math.sqrt(max(0.0, 1.0 - ((BASE - y) / h) ** 2))


def _bez(p0, p1, p2, p3, n=14):
    return [tuple((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
                  for a, b, c, d in zip(p0, p1, p2, p3)) for t in (i / n for i in range(1, n + 1))]


def _curve(start, *segs):
    """A closed outline: each segment a point (a line) or three (a cubic)."""
    pts = [start]
    for s in segs:
        pts += _bez(pts[-1], *s) if len(s) == 3 else [s]
    return pts


def _arc(cx, cy, rx, ry, a0, a1, n=24):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def _disc(cx, cy, r):
    return _arc(cx, cy, r, r, 0, 360, 48)[:-1]


def _stroke(line, w):
    """A line with round ends, as an outline."""
    n, left, right = len(line), [], []
    for i, (x, y) in enumerate(line):
        ax, ay = line[max(0, i - 1)]
        bx, by = line[min(n - 1, i + 1)]
        k = w / 2 / math.hypot(bx - ax, by - ay)
        nx, ny = (by - ay) * k, -(bx - ax) * k
        left.append((x + nx, y + ny)); right.append((x - nx, y - ny))

    def cap(a, b):
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        t = math.degrees(math.atan2(a[1] - m[1], a[0] - m[0]))
        return _arc(m[0], m[1], w / 2, w / 2, t, t + 180, 10)[1:-1]
    return left + cap(left[-1], right[-1]) + right[::-1] + cap(right[0], left[0])


def _layer(y0, y1):
    """A band of the cake, bulging toward us, as wide as the shell is there."""
    def line(y):
        out = []
        for i in range(401):
            t = i / 400.0
            x, yy = CX - A - 2 + 2 * (A + 2) * t, y + 20 * t * (1 - t)
            if abs(x - CX) <= _edge(yy, A, H):
                out.append((x, yy))
        return out[::16] + ([out[-1]] if (len(out) - 1) % 16 else [])
    return line(y0) + line(y1)[::-1]


def _icing():
    """Over the top, and down the sides in five round drips."""
    ye, end, gap = 104.0, 23.0, 11.0
    xe = _edge(ye, IA, IH)
    w = (2 * xe - 2 * end - 4 * gap) / 3
    tops, bots = (94, 90, 90, 94), (110, 121, 106)
    a = math.degrees(math.asin((BASE - ye) / IH))
    pts = _arc(CX, BASE, IA, IH, 180 + a, 360 - a, 60)
    x = CX + xe

    def drip(x, y, w):
        return _arc(x - w / 2, y, w / 2, w / 2, 0, 180, 16)

    def notch(x, y):
        return _arc(x - gap / 2, y + gap / 2, gap / 2, gap / 2, 0, -180, 12)
    pts += drip(x, ye, end); x -= end
    for k in (2, 1, 0):
        pts += notch(x, tops[k + 1]); x -= gap
        pts += drip(x, bots[k], w); x -= w
    pts += notch(x, tops[0]); x -= gap
    return pts + drip(x, ye, end)


def _leg(x):
    return _curve((x, 176), (x, 200), ((x, 207), (x + 3, 210), (x + 10, 210)), (x + 37, 210),
                  ((x + 43, 210), (x + 45, 207), (x + 44, 203)), ((x + 43, 198), (x + 39, 195), (x + 34, 195)),
                  (x + 34, 176))


def shapes():
    tail = _curve((48, 168), ((32, 169), (20, 176), (11.5, 186)), ((10, 189), (11, 190.5), (13, 191)),
                  ((27, 196), (42, 193.5), (56, 188)))
    neck = _curve((214, 180), ((240, 178), (249, 160), (249, 134)), ((249, 130), (248, 126), (248, 120)),
                  ((248, 98), (263, 84), (284, 84)), ((305, 84), (318, 96), (318, 111)),
                  ((318, 126), (305, 134), (291, 135)), ((281, 136), (277, 141), (275, 151)),
                  ((270, 174), (250, 188), (222, 188)))
    smile = [(296, 121)] + _bez((296, 121), (302.7, 121), (307.7, 119), (311, 115), 10)
    shell = _arc(CX, BASE, A, H, 180, 360, 80)
    rim = _arc(238, 180.5, 8.5, 8.5, -90, 90, 14) + _arc(38, 180.5, 8.5, 8.5, 90, 270, 14)
    stem = [(139, 18)] + _bez((139, 18), (141, 4), (149, -4), (161, -8))
    glint = [(127, 23)] + _bez((127, 23), (129, 19.7), (131.7, 17.7), (135, 17), 8)
    shine = [(78, 86)] + _bez((78, 86), (84, 76), (92, 69), (103, 64))
    rosette = [_disc(120.7, 48.5, 8.7), _disc(138, 46.5, 8.9), _disc(155.3, 48.5, 8.7)]
    return ([('head', neck, LTGRN), ('head', _disc(291, 104, 5.6), BG), ('head', _disc(293, 102, 1.9), GLINT),
             ('head', _stroke(smile, 3), DKGREEN),
             ('tail', tail, MIDGRN), ('legs', _leg(64), MIDGRN), ('legs', _leg(176), MIDGRN),
             ('shell', shell, LTGRN), ('shell', _layer(128, 137), CREAM), ('shell', _layer(137, 151), MIDGRN),
             ('shell', _layer(151, 159), CYAN), ('shell', rim, LTGRN),
             ('shell', _icing(), CREAM), ('shell', _stroke(shine, 6), SHINE),
             ('shell', _stroke(stem, 4.5), LTGRN), ('shell', _disc(138, 31, 17), CHERRY),
             ('shell', _stroke(glint, 4), GLINT)]
            + [('shell', p, CREAM) for p in rosette])


def draw(d, at, part=None):
    """Onto a PIL ImageDraw, each point put where at(x, y) says."""
    for p, pts, col in shapes():
        if part in (None, p):
            d.polygon([at(x, y) for x, y in pts], fill=col + (255,))
