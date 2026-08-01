"""Generates a blue-sky-with-clouds equirectangular panorama for the game's
Sky (PanoramaSkyMaterial). Plain Pillow, no bpy -- run with plain python3.
"""
import random
import math
from PIL import Image, ImageDraw, ImageFilter

OUT_PATH = "/run/media/udc/Files/hellosalman/assets/textures/sky_panorama.png"
W, H = 1024, 512


def gen_sky():
    img = Image.new("RGB", (W, H), (0, 0, 0))
    px = img.load()

    # Vertical gradient: deep blue at zenith (top) down through sky blue to a
    # paler horizon band, then a darker ground band below the horizon line
    # (equirectangular row H*0.5 is the horizon).
    horizon_row = int(H * 0.5)
    zenith = (0.10, 0.35, 0.75)
    sky_blue = (0.35, 0.62, 0.92)
    horizon = (0.75, 0.85, 0.95)
    ground = (0.20, 0.22, 0.18)

    def lerp(a, b, t):
        return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

    for y in range(H):
        if y <= horizon_row:
            t = y / max(1, horizon_row)
            if t < 0.6:
                col = lerp(zenith, sky_blue, t / 0.6)
            else:
                col = lerp(sky_blue, horizon, (t - 0.6) / 0.4)
        else:
            t = (y - horizon_row) / max(1, H - horizon_row)
            col = lerp(horizon, ground, min(1.0, t * 2.0))
        r, g, b = (int(c * 255) for c in col)
        for x in range(W):
            px[x, y] = (r, g, b)

    # Clouds: soft white blobs scattered across the upper sky band, drawn on
    # a separate alpha layer and blurred for a puffy look, then composited.
    cloud_layer = Image.new("L", (W, H), 0)
    cdraw = ImageDraw.Draw(cloud_layer)
    random.seed(42)
    band_top = int(H * 0.08)
    band_bottom = int(horizon_row * 0.85)
    for _ in range(28):
        cx = random.randint(0, W - 1)
        cy = random.randint(band_top, band_bottom)
        puff_count = random.randint(4, 8)
        base_r = random.randint(18, 36)
        for _ in range(puff_count):
            ox = cx + random.randint(-base_r, base_r)
            oy = cy + random.randint(-base_r // 2, base_r // 2)
            r = random.randint(base_r // 2, base_r)
            alpha = random.randint(140, 210)
            cdraw.ellipse([ox - r, oy - r, ox + r, oy + r], fill=alpha)
            # Wrap horizontally so clouds don't seam at the panorama edge.
            if ox - r < 0:
                cdraw.ellipse([ox - r + W, oy - r, ox + r + W, oy + r], fill=alpha)
            if ox + r > W:
                cdraw.ellipse([ox - r - W, oy - r, ox + r - W, oy + r], fill=alpha)

    cloud_layer = cloud_layer.filter(ImageFilter.GaussianBlur(radius=6))
    white = Image.new("RGB", (W, H), (255, 255, 255))
    img = Image.composite(white, img, cloud_layer)

    img.save(OUT_PATH)
    print("Wrote", OUT_PATH)


if __name__ == "__main__":
    gen_sky()
