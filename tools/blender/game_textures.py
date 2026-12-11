# Bakes light 1024px textures for the browser game
import sys, os
from PIL import Image, ImageOps, ImageEnhance, ImageChops, ImageDraw
SRC, OUT = sys.argv[1], sys.argv[2]
def load(n): return Image.open(os.path.join(SRC, n)).convert("RGB").resize((1024, 1024), Image.LANCZOS)
def save(im, n, q=84): im.save(os.path.join(OUT, n), quality=q, optimize=True)
# wall: olive paint over plaster variation + scratches
L = ImageOps.grayscale(load("plaster_grey_04_diff.jpg"))
L = ImageOps.autocontrast(L, cutoff=2)
olive = (95, 107, 60)
def tint(L, base, amt):
    px = L.load(); im = Image.new("RGB", L.size); po = im.load()
    for y in range(L.size[1]):
        for x in range(L.size[0]):
            k = 0.86 + amt * (px[x, y] / 255 - 0.5)
            po[x, y] = tuple(max(0, min(255, int(c * k))) for c in base)
    return im
wall = tint(L, olive, 0.35)
sc = Image.open(os.path.join(SRC, "scratches.png")).convert("L").resize((1024, 1024), Image.LANCZOS)
sc = sc.point(lambda v: int(v * 0.55))
light = Image.new("RGB", wall.size, (150, 156, 128))
wall = Image.composite(light, wall, sc)
save(wall, "wall_diff.jpg")
save(load("plaster_grey_04_nor.jpg"), "plaster_nor.jpg", 80)
save(tint(L, (214, 214, 208), 0.12), "ceil_diff.jpg")
# stone (floor tiles + steps)
st = load("concrete_floor_01_diff.jpg")
st = ImageEnhance.Color(st).enhance(0.12)
st = ImageEnhance.Brightness(st).enhance(2.0)
st = Image.blend(st, Image.new("RGB", st.size, (184, 184, 182)), 0.6)
save(st, "step_diff.jpg")
fl = st.copy(); d = ImageDraw.Draw(fl)
for p in (0, 512):
    d.rectangle([p - 2, 0, p + 1, 1024], fill=(120, 120, 118)); d.rectangle([0, p - 2, 1024, p + 1], fill=(120, 120, 118))
save(fl, "floor_diff.jpg")
save(load("concrete_floor_01_nor.jpg"), "stone_nor.jpg", 80)
wd = ImageEnhance.Brightness(load("dark_wood_diff.jpg")).enhance(1.15).resize((512, 512), Image.LANCZOS)
save(wd, "wood_diff.jpg")
for n in ("exit_sign.png", "paint_label.png"):
    Image.open(os.path.join(SRC, n)).save(os.path.join(OUT, n), optimize=True)
print("done")
