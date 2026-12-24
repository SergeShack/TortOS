#!/usr/bin/env python3
"""Prove src/main.c's numbers for the mark and its accent are the tools'.

tools/turtlecake.py defines the mark and tools/markdef.py the colors, and
src/main.c, being C, can import neither: it hand-keeps the size of the mark's
box, the middle of the shell and how each part goes into it (mark_part), and
MENU_ACCENT, which is markdef.CYAN. An instruction in a comment to change both
is worth about as much as the reader's memory on the day, so it is checked.

Exits non-zero and prints what drifted. No output when everything agrees.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import markdef as m      # noqa: E402
import turtlecake as t   # noqa: E402


def main():
    src = open(os.path.join(ROOT, "src", "main.c"), encoding="utf-8").read()
    x0, y0, x1, y1 = t.BOX
    want = {"MARK_W": x1 - x0, "MARK_H": y1 - y0, "MARK_CX": t.CX - x0}
    bad = []
    for name, w in want.items():
        got = re.search(r"#define %s\s+(-?[\d.]+)f" % name, src)
        if not got or float(got.group(1)) != w:
            bad.append((name, got.group(1) if got else "not found", w))
    table = re.search(r"mark_part\[\] = \{(.*?)\n\};", src, re.S)
    got = [(n, (float(x), float(y))) for n, x, y in re.findall(
        r'\{ "(\w+)", (-?[\d.]+)f, (-?[\d.]+)f \}', table.group(1) if table else "")]
    if got != list(t.IN.items()):
        bad.append(("mark_part", got, list(t.IN.items())))
    accent = re.search(r"#define MENU_ACCENT 0x([0-9A-Fa-f]{6})", src)
    if not accent or accent.group(1).upper() != "%02X%02X%02X" % m.CYAN:
        bad.append(("MENU_ACCENT", accent.group(1) if accent else "not found", m.hexf(m.CYAN)))
    for name, got, w in bad:
        print(f"checkmark: {name} drifted: src/main.c {got}, tools {w}", file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
