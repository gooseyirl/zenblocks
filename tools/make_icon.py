"""Draws the Zen Blocks launcher icon: an ensō (brush circle) around a small
stack of soft pastel blocks."""
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter

BG_TOP = (29, 35, 51); BG_BOTTOM = (44, 58, 74)
COLORS = [(244, 166, 184), (243, 210, 122), (140, 207, 209), (168, 213, 162)]

def block(draw, x, y, s, color):
    r = int(s * 0.24)
    dark = tuple(int(c * 0.72) for c in color)
    light = tuple(int(c + (255 - c) * 0.45) for c in color)
    draw.rounded_rectangle([x, y, x + s, y + s], r, fill=dark)
    draw.rounded_rectangle([x, y, x + s, y + s - s * 0.09], r, fill=color)
    gloss = tuple(int(a * 0.6 + b * 0.4) for a, b in zip(light, color))
    draw.rounded_rectangle([x + s * 0.12, y + s * 0.08, x + s * 0.88, y + s * 0.42], int(r * 0.7), fill=gloss)

def foreground(size, scale=1.0):
    """Transparent foreground art centred in a size x size canvas."""
    ss = 4; S = size * ss
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    cx = cy = S / 2
    # Ensō: a brush ring, thick at the start and tapering, with a gap at the top right.
    R = S * 0.31 * scale; w = S * 0.045 * scale
    steps = 720
    for i in range(steps):
        a0 = math.radians(115 + i * 318 / steps)
        t = i / steps
        thick = w * (0.55 + 0.6 * math.sin(math.pi * min(1, t * 1.6) / 2) - 0.75 * t ** 3)
        x = cx + R * math.cos(a0); y = cy + R * math.sin(a0)
        d.ellipse([x - thick, y - thick, x + thick, y + thick], fill=(243, 239, 230, int(235 - 60 * t)))
    # Blocks: a 2x2 cluster with the top-right one lifted, like a piece being placed.
    s = S * 0.17 * scale; g = s * 0.12
    ox = cx - s - g / 2; oy = cy - s - g / 2 + s * 0.08
    block(d, ox, oy + s + g, s, COLORS[3])
    block(d, ox + s + g, oy + s + g, s, COLORS[2])
    block(d, ox, oy, s, COLORS[0])
    block(d, ox + s + g + s * 0.12, oy - s * 0.22, s, COLORS[1])
    return img.resize((size, size), Image.LANCZOS)

def background(size):
    img = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        d.line([(0, y), (size, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM)))
    return img

def full(size, shape):
    img = background(size)
    img.alpha_composite(foreground(size, 1.25))
    mask = Image.new("L", (size * 4, size * 4), 0)
    md = ImageDraw.Draw(mask)
    if shape == "round": md.ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=255)
    elif shape == "square": md.rectangle([0, 0, size * 4, size * 4], fill=255)
    else: md.rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], size * 4 * 0.18, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask.resize((size, size), Image.LANCZOS))
    return out

res, extra = sys.argv[1], sys.argv[2]
for name, mult in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
    folder = os.path.join(res, f"mipmap-{name}"); os.makedirs(folder, exist_ok=True)
    fg = int(108 * mult); legacy = int(48 * mult)
    foreground(fg).save(os.path.join(folder, "ic_launcher_foreground.png"))
    full(legacy, "rounded").save(os.path.join(folder, "ic_launcher.png"))
    full(legacy, "round").save(os.path.join(folder, "ic_launcher_round.png"))
os.makedirs(extra, exist_ok=True)
full(512, "square").convert("RGB").save(os.path.join(extra, "ic_launcher_512.png"))

# Play Store feature graphic, 1024 x 500.
fw, fh = 1024, 500
fgimg = background(fh).resize((fw, fh))
art = foreground(440, 1.25)
fgimg.alpha_composite(art, (20, 30))
d = ImageDraw.Draw(fgimg)
try:
    from PIL import ImageFont
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 70)
    small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 26)
except OSError:
    font = small = None
d.text((470, 168), "Zen Blocks", fill=(243, 239, 230), font=font)
d.text((474, 268), "No winning. No losing. Just blocks.", fill=(244, 166, 184), font=small)
fgimg.convert("RGB").save(os.path.join(extra, "feature_graphic.png"))
