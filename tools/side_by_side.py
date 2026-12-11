"""Side-by-side sheet: Blender target (left) vs game (right) for each view.
python tools/side_by_side.py <game_dir> <out.jpg>"""
import sys, os
from PIL import Image, ImageDraw, ImageFont
gdir, out = sys.argv[1], sys.argv[2]
RIGHT = sys.argv[3] if len(sys.argv) > 3 else "ИГРА (Godot)"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
keys = ["0006", "0080", "0176", "0262"]
W, H = 960, 540
sheet = Image.new("RGB", (W * 2, H * len(keys)), "black")
try: font = ImageFont.truetype("arial.ttf", 26)
except Exception: font = ImageFont.load_default()
d = ImageDraw.Draw(sheet)
for i, k in enumerate(keys):
    a = Image.open(os.path.join(ROOT, "docs/target_look/still_%s.png" % k)).convert("RGB").resize((W, H))
    b = Image.open(os.path.join(gdir, "game_%s.png" % k)).convert("RGB").resize((W, H))
    sheet.paste(a, (0, i * H)); sheet.paste(b, (W, i * H))
    for x, t in ((10, "ЭТАЛОН (Blender Cycles)"), (W + 10, RIGHT)):
        d.rectangle((x - 4, i * H + 6, x + 420, i * H + 40), fill=(0, 0, 0))
        d.text((x, i * H + 8), t, fill=(255, 230, 80), font=font)
sheet.save(out, quality=88)
print("saved", out)
