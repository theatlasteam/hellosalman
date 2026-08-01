"""Generates the tileable texture PNGs used by house.py / salman_house.py.
Plain Pillow (no bpy) since it's pure 2D raster work -- run with plain
python3, not through Blender.
"""
import random
from PIL import Image, ImageDraw

OUT_DIR = "/run/media/udc/Files/hellosalman/assets/textures"
SIZE = 256


def save(img, name):
    img.save(f"{OUT_DIR}/{name}")
    print("Wrote", name)


def gen_siding():
    """Player house exterior: warm horizontal wood siding, one texture
    tile = 1 world meter (matches uv_scale=1.0 in house.py).
    """
    img = Image.new("RGB", (SIZE, SIZE), (196, 168, 128))
    draw = ImageDraw.Draw(img)
    random.seed(1)
    plank_h = SIZE // 5
    for i in range(6):
        y = i * plank_h
        shade = random.randint(-14, 10)
        base = (196 + shade, 168 + shade, 128 + shade)
        draw.rectangle([0, y, SIZE, y + plank_h - 4], fill=base)
        draw.rectangle([0, y + plank_h - 4, SIZE, y + plank_h], fill=(90, 72, 52))
        for _ in range(30):
            gx = random.randint(0, SIZE - 1)
            gy = random.randint(y, y + plank_h - 5)
            g = random.randint(-10, 8)
            draw.point((gx, gy), fill=(base[0] + g, base[1] + g, base[2] + g))
    save(img, "house_siding.png")


def gen_sick_panel():
    """Salman's house exterior: desaturated, blotchy, faintly rusted/sick
    green-grey panel siding -- one tile = 1 world meter.
    """
    img = Image.new("RGB", (SIZE, SIZE), (95, 104, 88))
    draw = ImageDraw.Draw(img)
    random.seed(7)
    panel_h = SIZE // 4
    for i in range(5):
        y = i * panel_h
        draw.rectangle([0, y + panel_h - 3, SIZE, y + panel_h], fill=(48, 52, 44))
    for _ in range(140):
        gx = random.randint(0, SIZE - 1)
        gy = random.randint(0, SIZE - 1)
        r = random.randint(2, 10)
        stain = random.choice([(70, 60, 40), (60, 70, 55), (40, 45, 38)])
        alpha_img = Image.new("RGB", (SIZE, SIZE))
        d2 = ImageDraw.Draw(img)
        d2.ellipse([gx - r, gy - r, gx + r, gy + r], fill=stain)
    save(img, "salman_panel.png")


def gen_wallpaper():
    """Player house interior: cozy, muted damask/diamond wallpaper pattern,
    seamlessly tileable -- one tile = 1 world meter.
    """
    img = Image.new("RGB", (SIZE, SIZE), (222, 202, 176))
    draw = ImageDraw.Draw(img)
    accent = (150, 92, 78)
    accent2 = (176, 150, 108)
    cell = SIZE // 4
    for gy in range(-1, 5):
        for gx in range(-1, 5):
            cx = gx * cell + (cell // 2 if gy % 2 else 0)
            cy = gy * cell
            pts = [(cx, cy - cell // 3), (cx + cell // 3, cy),
                   (cx, cy + cell // 3), (cx - cell // 3, cy)]
            draw.polygon(pts, outline=accent, width=2)
            draw.ellipse([cx - 3, cy - 3, cx + 3, cy + 3], fill=accent2)
    save(img, "wallpaper.png")


if __name__ == "__main__":
    gen_siding()
    gen_sick_panel()
    gen_wallpaper()
