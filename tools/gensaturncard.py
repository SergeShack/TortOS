#!/usr/bin/env python3
"""Draw the Saturn's card: res/cards/classic/SATURN.png.

The classic set's marks are each console's own shape or sign, simplified. The
Saturn's is the planet, with its ring in front and behind; Sega's own ringed
logo is left alone. Measured to the set as tools/genlorecard.py's card is, and
in the accent config/systems-rk3566.cfg gives.

There is no fancy card: that set is photographs, and a fancy shelf borrows this
one (see sys_card_paths in src/main.c).

    tools/gensaturncard.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, "res", "fonts", "menu.ttf")
CLASSIC = os.path.join(ROOT, "res", "cards", "classic", "SATURN.png")

STEEL = (0x9D, 0xB2, 0xCC)
W, H = 640, 820
STOCK = (28, 31, 42)
LABEL = (239, 239, 244)
RULE_Y, RULE_H, RADIUS, SS = 587, 12, 28, 4
CX, CY = W // 2 * SS, 300 * SS


def planet(im, fill, stock):
    """The planet over the far half of its ring, the near half over it, with a
    line of card stock between them; tilted."""
    r, rx, ry, w, gap = 112 * SS, 214 * SS, 58 * SS, 26 * SS, 12 * SS

    def ring(d, grow, color, start, end):
        d.arc([CX - rx - grow, CY - ry - grow, CX + rx + grow, CY + ry + grow],
              start, end, fill=color, width=w + 2 * grow)

    m = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(m)
    ring(d, 0, fill, 180, 360)
    d.ellipse([CX - r - gap, CY - r - gap, CX + r + gap, CY + r + gap], fill=stock)
    d.ellipse([CX - r, CY - r, CX + r, CY + r], fill=fill)
    ring(d, gap, stock, 20, 160)
    ring(d, 0, fill, 0, 180)
    im.alpha_composite(m.rotate(18, Image.BICUBIC, center=(CX, CY)))


def card(name, color):
    im = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, W * SS - 1, H * SS - 1], radius=RADIUS * SS,
                        fill=STOCK + (255,))
    d.rectangle([0, RULE_Y * SS, W * SS - 1, (RULE_Y + RULE_H) * SS - 1],
                fill=color + (255,))
    planet(im, color + (255,), STOCK + (255,))
    im = im.resize((W, H), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.text((W // 2, 727), name, font=ImageFont.truetype(FONT, 54),
           fill=LABEL + (255,), anchor="ms")
    return im


if __name__ == "__main__":
    card("SATURN", STEEL).save(CLASSIC)
    print(CLASSIC)
