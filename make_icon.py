import math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

out = sys.argv[1]
S = 1024
img = Image.new("RGB", (S, S))
px = img.load()
cx = cy = S / 2
a, b = (0x2A, 0x5B, 0xB8), (0x0E, 0x24, 0x5E)
for y in range(S):
    for x in range(S):
        d = min(math.hypot(x - cx, y - cy) / (S * 0.75), 1)
        px[x, y] = tuple(int(a[i] * (1 - d) + b[i] * d) for i in range(3))

R = S * 0.27
def tri(rot):
    return [(cx + R * math.cos(math.radians(rot + 120 * k)),
             cy + R * math.sin(math.radians(rot + 120 * k)) + S * 0.02) for k in range(3)]

glow = Image.new("RGB", (S, S))
gd = ImageDraw.Draw(glow)
for rot in (-90, 90):
    gd.polygon(tri(rot), outline=(255, 200, 90), width=36)
glow = glow.filter(ImageFilter.GaussianBlur(24))
img = ImageChops.add(img, glow.point(lambda v: int(v * 0.6)))
d = ImageDraw.Draw(img)
for rot in (-90, 90):
    d.polygon(tri(rot), outline=(0xF0, 0xC2, 0x5E), width=28)
img.save(out)
