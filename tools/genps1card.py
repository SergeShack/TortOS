#!/usr/bin/env python3
"""Draw the PlayStation's card: res/cards/classic/PS1.png.

The classic set's marks are each console's own shape or sign, simplified. The
PlayStation's is the four signs on its pad's buttons; Sony's own logo is left
alone. Measured to the set as tools/genlorecard.py's card is, and
in the accent config/systems-rk3566.cfg gives.

There is no fancy card: that set is photographs, and a fancy shelf borrows this
one (see sys_card_paths in src/main.c).

    tools/genps1card.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, "res", "fonts", "menu.ttf")
CLASSIC = os.path.join(ROOT, "res", "cards", "classic", "PS1.png")

GRAY = (0x8C, 0x93, 0xA8)
W, H = 640, 820
STOCK = (28, 31, 42)
LABEL = (239, 239, 244)
RULE_Y, RULE_H, RADIUS, SS = 587, 12, 28, 4
CX, CY = W // 2 * SS, 300 * SS


def shapes(d, fill):
    """The four signs on the pad's buttons, where they are on it."""
    r, w, off = 48 * SS, 20 * SS, 120 * SS

    def line(points):
        d.line(points, fill=fill, width=w)
        for x, y in points:
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=fill)

    x, y, k = CX, CY - off + 8 * SS, r * 0.94
    tri = [(x, y - r), (x + k, y + r * 0.62), (x - k, y + r * 0.62)]
    line(tri + tri[:2])
    x, y = CX + off, CY
    d.ellipse([x - r - w / 2, y - r - w / 2, x + r + w / 2, y + r + w / 2],
              outline=fill, width=w)
    x, y, k = CX, CY + off, r * 0.84
    line([(x - k, y - k), (x + k, y + k)])
    line([(x - k, y + k), (x + k, y - k)])
    x, y, k = CX - off, CY, r * 0.88
    line([(x - k, y - k), (x + k, y - k), (x + k, y + k), (x - k, y + k), (x - k, y - k)])


def card(name, color):
    im = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, W * SS - 1, H * SS - 1], radius=RADIUS * SS,
                        fill=STOCK + (255,))
    d.rectangle([0, RULE_Y * SS, W * SS - 1, (RULE_Y + RULE_H) * SS - 1],
                fill=color + (255,))
    shapes(d, color + (255,))
    im = im.resize((W, H), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.text((W // 2, 727), name, font=ImageFont.truetype(FONT, 54),
           fill=LABEL + (255,), anchor="ms")
    return im


if __name__ == "__main__":
    card("PLAYSTATION", GRAY).save(CLASSIC)
    print(CLASSIC)
