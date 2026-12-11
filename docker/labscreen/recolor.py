#!/usr/bin/env python3
"""Recolour the bought carysaurus sprites (sprites/orig/ -> sprites/) toward the warm look the
owner picked: tan coat with two-tone shading, brown points, soft brown outline, bright cyan eyes.
The PNGs are not in git (license forbids redistribution); this script is. Run: python3 recolor.py"""
import glob, os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
COAT, LINE = (0xC0, 0xB1, 0x9A), (0x1B, 0x13, 0x0C)
MAP = {COAT: (0xDF, 0xBA, 0x8E), LINE: (0x3E, 0x26, 0x1E),
       (0x81, 0x6D, 0x52): (0xA9, 0x7C, 0x57),   # coat shadow
       (0x42, 0x29, 0x07): (0x6B, 0x44, 0x33),   # points
       (0x55, 0x3F, 0x1F): (0x85, 0x58, 0x43),   # light points
       (0x3A, 0x23, 0x03): (0x55, 0x34, 0x28),   # dark points
       (0x4D, 0x9C, 0xAF): (0x2F, 0xC4, 0xDA), (0x6D, 0xC7, 0xDE): (0x8C, 0xF2, 0xFF)}  # eyes
LIGHT, SHADE = (0xEE, 0xD2, 0xAE), (0xC6, 0x98, 0x6E)


def recolor(im):
    im = im.convert("RGBA"); src = im.load(); w, h = im.size; out = im.copy(); px = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = src[x, y]
            if not a:
                continue
            c = (r, g, b)
            if c == COAT:  # two-tone: lit along the top edge, shaded along the bottom edge
                up = src[x, y - 1][:3] if y else None
                down = [src[x, y + k][:3] if y + k < h else None for k in (1, 2)]
                c = LIGHT if up == LINE else SHADE if LINE in down else MAP[COAT]
            else:
                c = MAP.get(c, c)
            px[x, y] = c + (a,)
    return out


if __name__ == "__main__":
    for f in sorted(glob.glob(os.path.join(HERE, "sprites/orig/Siamese-*.png"))):
        recolor(Image.open(f)).save(os.path.join(HERE, "sprites", os.path.basename(f)))
    # self-check: a coat pixel under an outline becomes the light tone, the outline turns brown
    t = Image.new("RGBA", (1, 4)); t.putdata([LINE + (255,), COAT + (255,), COAT + (255,), COAT + (255,)])
    assert list(recolor(t).getdata())[:2] == [MAP[LINE] + (255,), LIGHT + (255,)]
    print("recoloured, self-check ok")
