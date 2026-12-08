"""Draws the textures of the action bar and minimap style (HudBars.lua, HudMap.lua) into
addon/Factoruide_Guide/Media/Hud/: smoked glass slots with an ember rim, the amber XP bar, a
parchment globe with a thin gold ring, gold coins for the minimap's buttons.

From the repository root (needs numpy and Pillow; Pillow only for --preview):
    python3 addon/tools/hud_media.py            write the .tga files
    python3 addon/tools/hud_media.py --preview  also a preview.png beside this script's output

Everything is drawn from distance fields, 4x supersampled, written as 32-bit TGA with a top-left
origin like the addon's other textures.
"""

import os
import sys

import numpy as np

OUT = os.path.join(os.path.dirname(__file__), "..", "Factoruide_Guide", "Media", "Hud")
SS = 4  # supersampling

# Colors (0-1).
GOLD_CORE = (1.0, 0.86, 0.62)
GOLD = (0.98, 0.72, 0.36)
EMBER = (1.0, 0.48, 0.12)
SMOKE_TOP = (0.16, 0.13, 0.11)
SMOKE_BOTTOM = (0.05, 0.04, 0.035)


# Drawing helpers ------------------------------------------------------------------------------


def grid(w, h):
    """Pixel centres in texture pixels, supersampled: x, y arrays of shape (h*SS, w*SS)."""
    ys, xs = np.mgrid[0 : h * SS, 0 : w * SS].astype(np.float64)
    return (xs + 0.5) / SS, (ys + 0.5) / SS


def down(img):
    """Average SSxSS blocks (premultiplied, so edges stay clean), back to straight alpha."""
    h, w = img.shape[0] // SS, img.shape[1] // SS
    pre = img.copy()
    pre[..., :3] *= pre[..., 3:4]
    pre = pre.reshape(h, SS, w, SS, 4).mean(axis=(1, 3))
    a = pre[..., 3:4]
    rgb = np.where(a > 1e-6, pre[..., :3] / np.maximum(a, 1e-6), 0)
    return np.concatenate([rgb, a], axis=-1)


def rrect(x, y, cx, cy, hw, hh, r):
    """Signed distance to a rounded rectangle (negative inside)."""
    qx = np.abs(x - cx) - hw + r
    qy = np.abs(y - cy) - hh + r
    outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    inside = np.minimum(np.maximum(qx, qy), 0)
    return outside + inside - r


def circle(x, y, cx, cy, r):
    return np.hypot(x - cx, y - cy) - r


def fill(d, soft=0.0):
    """Coverage of the inside of distance field d, antialiased by supersampling (soft: feather)."""
    if soft <= 0:
        return (d <= 0).astype(np.float64)
    return np.clip(0.5 - d / soft, 0, 1)


def glow(d, sigma):
    """A soft falloff around the line d = 0."""
    return np.exp(-(d**2) / (2 * sigma**2))


def layer(shape):
    return np.zeros(shape + (4,))


def over(dst, rgb, alpha):
    """Paint color rgb (tuple or array) with coverage alpha over dst (straight alpha)."""
    rgb = np.broadcast_to(np.asarray(rgb, dtype=np.float64), dst.shape[:2] + (3,))
    a = np.clip(alpha, 0, 1)[..., None]
    da = dst[..., 3:4]
    oa = a + da * (1 - a)
    orgb = np.where(oa > 1e-6, (rgb * a + dst[..., :3] * da * (1 - a)) / np.maximum(oa, 1e-6), 0)
    dst[..., :3] = orgb
    dst[..., 3:4] = oa
    return dst


def lerp(c1, c2, t):
    t = np.clip(t, 0, 1)[..., None]
    return np.asarray(c1) * (1 - t) + np.asarray(c2) * t


def write_tga(path, img):
    """32-bit uncompressed TGA, top-left origin (descriptor 0x28), as the addon's other textures."""
    h, w = img.shape[:2]
    px = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    bgra = px[..., [2, 1, 0, 3]]
    header = bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w & 255, w >> 8, h & 255, h >> 8, 32, 0x28])
    with open(path, "wb") as f:
        f.write(header)
        f.write(bgra.tobytes())


# Textures -------------------------------------------------------------------------------------


def slot():
    """Smoked glass behind an action button's icon: the button's bounds, rounded corners."""
    n = 64
    x, y = grid(n, n)
    d = rrect(x, y, 32, 32, 31, 31, 11)
    img = layer(x.shape)
    t = y / n
    over(img, lerp(SMOKE_TOP, SMOKE_BOTTOM, t), fill(d) * 0.86)
    # A faint light on the top edge inside, the glass catching it.
    over(img, (1.0, 0.9, 0.75), fill(d) * glow(d + 2.5, 1.4) * np.clip(1.2 - t * 2.2, 0, 1) * 0.35)
    # A dark line on the edge.
    over(img, (0.0, 0.0, 0.0), glow(d + 0.6, 0.7) * 0.6)
    return down(img)


def rim(strength):
    """The ember rim around a button, drawn on a texture 64/52 of the button (6 px of glow around).
    The ring sits on the button's own edge."""
    n = 64
    x, y = grid(n, n)
    d = rrect(x, y, 32, 32, 26, 26, 9.5)
    img = layer(x.shape)
    t = y / n
    # Ember glow, warmer at the bottom (the light of the XP bar below), as in the concept.
    over(img, EMBER, glow(d - 0.5, 2.6) * 0.5 * strength * (0.35 + 0.65 * t))
    over(img, (0.88, 0.72, 0.5), glow(d, 1.0) * 0.85)
    over(img, (1.0, 0.93, 0.8), glow(d, 0.4) * 0.55 * strength)
    return down(img)


def inner_glow():
    """Highlight under the mouse (ADD): the edges lit, fading inwards. Button bounds."""
    n = 64
    x, y = grid(n, n)
    d = rrect(x, y, 32, 32, 31, 31, 11)
    img = layer(x.shape)
    over(img, (1.0, 0.62, 0.25), fill(d) * np.exp(d / 6.0) * 0.85)
    return down(img)


def pushed():
    """Pressed: the glass darkened, a warm edge."""
    n = 64
    x, y = grid(n, n)
    d = rrect(x, y, 32, 32, 31, 31, 11)
    img = layer(x.shape)
    over(img, (0.0, 0.0, 0.0), fill(d) * 0.35)
    over(img, (1.0, 0.55, 0.2), fill(d) * np.exp(d / 3.0) * 0.6)
    return down(img)


def mask(round_):
    """White where the icon shows: rounded square, or a disc."""
    n = 64
    x, y = grid(n, n)
    d = circle(x, y, 32, 32, 31) if round_ else rrect(x, y, 32, 32, 31, 31, 10)
    img = layer(x.shape)
    over(img, (1.0, 1.0, 1.0), fill(d))
    return down(img)


def panel():
    """The smoked glass behind both rows, sliced 32 px on each side (Texture slice margins)."""
    n = 128
    x, y = grid(n, n)
    d = rrect(x, y, 64, 64, 60, 60, 22)
    img = layer(x.shape)
    # A soft shadow outside.
    over(img, (0.0, 0.0, 0.0), np.clip(1 - fill(d), 0, 1) * np.exp(-np.maximum(d, 0) / 2.0) * 0.45)
    t = y / n
    over(img, lerp((0.10, 0.08, 0.07), (0.03, 0.025, 0.02), t), fill(d) * 0.72)
    # The lit rim of the glass: warm, thin, stronger at the bottom.
    over(img, GOLD, glow(d + 1.2, 0.8) * (0.25 + 0.35 * t))
    over(img, (1.0, 0.9, 0.75), fill(d) * glow(d + 3.0, 1.5) * np.clip(1 - t * 3, 0, 1) * 0.12)
    return down(img)


def xp_fill():
    """The XP: amber, brighter along its middle. 256 x 16, stretched."""
    w, h = 256, 16
    x, y = grid(w, h)
    t = np.abs(y - h / 2) / (h / 2)
    img = layer(x.shape)
    over(img, lerp((1.0, 0.82, 0.48), (0.86, 0.38, 0.08), t**1.4), np.ones_like(x))
    return down(img)


def xp_track():
    """The bar's channel: dark glass, a thin warm edge; pill-shaped, sliced 8 px."""
    w, h = 64, 16
    x, y = grid(w, h)
    d = rrect(x, y, 32, 8, 31, 7, 7)
    img = layer(x.shape)
    over(img, (0.04, 0.03, 0.025), fill(d) * 0.85)
    over(img, GOLD, glow(d + 0.6, 0.6) * 0.45)
    return down(img)


def spark():
    """A round glow (the end of the XP, the sun by the clock)."""
    n = 64
    x, y = grid(n, n)
    r = np.hypot(x - 32, y - 32) / 32
    img = layer(x.shape)
    over(img, EMBER, np.exp(-(r**2) / 0.18) * 0.9)
    over(img, GOLD_CORE, np.exp(-(r**2) / 0.025))
    return down(img)


# The minimap's textures cover 512 px for a map of radius R (its edge), so ring and halo fit.
MAP_N = 512
MAP_R = 200.0  # the map's radius on the texture: the texture is 512/400 of the minimap


def map_ring():
    """The thin gold ring on the map's edge, a faint halo arc on the left (the coins sit on it)."""
    n = MAP_N
    x, y = grid(n, n)
    c = n / 2
    r = np.hypot(x - c, y - c)
    d = r - (MAP_R + 1.5)
    img = layer(x.shape)
    over(img, EMBER, glow(d, 4.5) * 0.35)
    over(img, GOLD, glow(d, 1.6) * 0.95)
    over(img, GOLD_CORE, glow(d, 0.7) * 0.9)
    # Halo arc, left side: 110 to 250 degrees (0 = right, counter-clockwise), fading at its ends.
    ang = np.degrees(np.arctan2(-(y - c), x - c)) % 360
    span = np.clip(1 - np.abs(ang - 180) / 70, 0, 1) ** 0.8
    dh = r - (MAP_R + 26)
    over(img, GOLD, glow(dh, 1.2) * span * 0.55)
    over(img, EMBER, glow(dh, 4) * span * 0.18)
    return down(img)


def map_notch():
    """A small arrow notch on the ring at the top, pointing up."""
    n = 64
    x, y = grid(n, n)
    # A chevron: two lines meeting at the top.
    img = layer(x.shape)
    for sign in (-1, 1):
        # Line from (32, 14) to (32 + sign*20, 44).
        ax, ay, bx, by = 32, 14, 32 + sign * 20, 44
        px, py = x - ax, y - ay
        vx, vy = bx - ax, by - ay
        t = np.clip((px * vx + py * vy) / (vx * vx + vy * vy), 0, 1)
        dist = np.hypot(px - t * vx, py - t * vy)
        over(img, EMBER, glow(dist, 4) * 0.4)
        over(img, GOLD, glow(dist, 1.3) * 0.95)
        over(img, GOLD_CORE, glow(dist, 0.6) * 0.8)
    return down(img)


def map_tint():
    """MOD blend over the map: sepia, warmer towards the edge; white (no change) outside."""
    n = 256
    x, y = grid(n, n)
    c = n / 2
    r = np.hypot(x - c, y - c) / (c * MAP_R / (MAP_N / 2))
    img = layer(x.shape)
    col = lerp((1.0, 0.94, 0.82), (0.92, 0.80, 0.62), np.clip((r - 0.3) / 0.7, 0, 1))
    col = np.where((r <= 1.02)[..., None], col, 1.0)
    over(img, col, np.ones_like(x))
    return down(img)


def map_wash():
    """A sandy veil over the map (its strength: a setting), a disc with a soft edge."""
    n = 256
    x, y = grid(n, n)
    c = n / 2
    rad = c * MAP_R / (MAP_N / 2)
    d = np.hypot(x - c, y - c) - rad
    img = layer(x.shape)
    over(img, (0.93, 0.83, 0.64), fill(d, 2.0))
    return down(img)


def map_glass():
    """The globe: a warm vignette on the rim, a soft sheen top left; nothing outside the map."""
    n = MAP_N
    x, y = grid(n, n)
    c = n / 2
    r = np.hypot(x - c, y - c) / MAP_R
    inside = fill((r - 1.0) * MAP_R, 1.5)
    img = layer(x.shape)
    vig = np.clip((r - 0.55) / 0.45, 0, 1) ** 1.8
    over(img, (0.32, 0.19, 0.08), inside * vig * 0.55)
    # Sheen: an ellipse of light, top left.
    sx, sy = (x - (c - MAP_R * 0.35)) / (MAP_R * 0.55), (y - (c - MAP_R * 0.45)) / (MAP_R * 0.35)
    over(img, (1.0, 0.97, 0.9), inside * np.exp(-(sx**2 + sy**2) * 1.6) * 0.16)
    # Inner light along the edge (the globe's glass).
    over(img, (1.0, 0.85, 0.6), inside * glow((r - 0.985) * MAP_R, 2.2) * 0.35)
    return down(img)


def coin():
    """A gold coin for a minimap button: dark warm face, gold rim, a little glow."""
    n = 64
    x, y = grid(n, n)
    d = circle(x, y, 32, 32, 25)
    img = layer(x.shape)
    over(img, EMBER, glow(d, 3.2) * 0.35)
    r = np.hypot(x - 28, y - 26) / 25
    over(img, lerp((0.26, 0.18, 0.11), (0.08, 0.05, 0.03), r), fill(d) * 0.92)
    over(img, GOLD, glow(d + 0.6, 1.2) * 0.95)
    over(img, GOLD_CORE, glow(d + 0.6, 0.5) * 0.7)
    return down(img)


TEXTURES = {
    "Slot": slot,
    "Rim": lambda: rim(1.0),
    "RimHot": lambda: rim(1.8),
    "Highlight": inner_glow,
    "Pushed": pushed,
    "MaskSquare": lambda: mask(False),
    "MaskRound": lambda: mask(True),
    "Panel": panel,
    "XpFill": xp_fill,
    "XpTrack": xp_track,
    "Spark": spark,
    "MapRing": map_ring,
    "MapNotch": map_notch,
    "MapTint": map_tint,
    "MapWash": map_wash,
    "MapGlass": map_glass,
    "Coin": coin,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    images = {}
    for name, draw in TEXTURES.items():
        img = draw()
        images[name] = img
        write_tga(os.path.join(OUT, name + ".tga"), img)
        print(f"{name}.tga {img.shape[1]}x{img.shape[0]}")
    if "--preview" in sys.argv:
        preview(images, sys.argv[sys.argv.index("--preview") + 1] if len(sys.argv) > 2 else "hud-preview.png")


def preview(images, path):
    """The textures on a warm dark ground, and a mock of the two rows and the globe."""
    from PIL import Image

    def pil(img):
        return Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")

    W, H = 1100, 620
    ground = Image.new("RGBA", (W, H), (58, 34, 20, 255))
    # Rows of slots.
    pnl = pil(images["Panel"]).resize((12 * 50 + 40, 2 * 50 + 54))
    ground.alpha_composite(pnl, (40, 40))
    for row in range(2):
        for col in range(12):
            px, py = 60 + col * 50, 60 + row * 50
            ground.alpha_composite(pil(images["Slot"]).resize((44, 44)), (px, py))
            rimg = pil(images["Rim"]).resize((54, 54))
            ground.alpha_composite(rimg, (px - 5, py - 5))
    trk = pil(images["XpTrack"]).resize((12 * 50 - 10, 10))
    ground.alpha_composite(trk, (60, 170))
    fil = pil(images["XpFill"]).resize((340, 6))
    ground.alpha_composite(fil, (62, 172))
    ground.alpha_composite(pil(images["Spark"]).resize((24, 24)), (390, 163))
    # Globe over a sand-coloured "map".
    gx, gy, gs = 720, 60, 400
    mapimg = Image.new("RGBA", (gs, gs), (0, 0, 0, 0))
    rng = np.random.default_rng(1)
    noise = rng.random((gs // 8, gs // 8))
    noise = np.kron(noise, np.ones((8, 8)))
    base = np.stack([150 + 60 * noise, 110 + 50 * noise, 70 + 30 * noise, np.full_like(noise, 255)], -1)
    yy, xx = np.mgrid[0:gs, 0:gs]
    disc = (np.hypot(xx - gs / 2, yy - gs / 2) <= gs * MAP_R / MAP_N).astype(np.float64)
    base[..., 3] = disc * 255
    tint = np.asarray(pil(images["MapTint"]).resize((gs, gs))).astype(np.float64) / 255
    base[..., :3] *= tint[..., :3]
    mapimg = Image.fromarray(base.astype(np.uint8), "RGBA")
    ground.alpha_composite(mapimg, (gx, gy))
    wash = pil(images["MapWash"]).resize((gs, gs))
    wa = np.asarray(wash).copy()
    wa[..., 3] = (wa[..., 3] * 0.3).astype(np.uint8)
    ground.alpha_composite(Image.fromarray(wa, "RGBA"), (gx, gy))
    for name in ("MapGlass", "MapRing"):
        ground.alpha_composite(pil(images[name]).resize((gs, gs)), (gx, gy))
    ground.alpha_composite(pil(images["MapNotch"]).resize((28, 28)), (gx + gs // 2 - 14, gy + 26))
    for i, a in enumerate((165, 195, 225)):
        rad = np.radians(a)
        cx = gx + gs / 2 + np.cos(rad) * (gs * (MAP_R + 26) / MAP_N)
        cy = gy + gs / 2 - np.sin(rad) * (gs * (MAP_R + 26) / MAP_N)
        ground.alpha_composite(pil(images["Coin"]).resize((34, 34)), (int(cx - 17), int(cy - 17)))
    # The textures alone.
    x = 40
    for name, img in images.items():
        p = pil(img)
        s = 48 if max(p.size) <= 64 else 96
        p = p.resize((s, max(4, int(s * p.size[1] / p.size[0]))))
        ground.alpha_composite(p, (x, 520))
        x += s + 10
    ground.convert("RGB").save(path)
    print("preview:", path)


if __name__ == "__main__":
    main()
