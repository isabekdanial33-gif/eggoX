# Generates sign / label / scratch textures for the test scene
import random, math, sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
out = sys.argv[1]
B = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
random.seed(7)

# --- exit sign: green, white running man + door + arrow
W, H = 600, 300
im = Image.new("RGB", (W, H), (18, 140, 78)); d = ImageDraw.Draw(im)
d.rectangle([8, 8, W-9, H-9], outline=(235, 245, 238), width=6)
# door
d.rectangle([400, 50, 520, 250], fill=(235, 245, 238)); d.rectangle([415, 65, 505, 250], fill=(18, 140, 78))
# man
c = (235, 245, 238); lw = 22
d.ellipse([300, 45, 345, 90], fill=c)
d.line([(315, 100), (280, 180)], fill=c, width=lw)          # torso
d.line([(310, 115), (360, 140), (390, 120)], fill=c, width=16)  # arm front
d.line([(305, 115), (260, 130), (235, 165)], fill=c, width=16)  # arm back
d.line([(280, 180), (330, 215), (320, 255)], fill=c, width=lw)  # leg front
d.line([(280, 180), (240, 225), (195, 225)], fill=c, width=lw)  # leg back
# arrow
d.polygon([(40, 150), (110, 95), (110, 130), (190, 130), (190, 170), (110, 170), (110, 205)], fill=c)
im.save(os.path.join(out, "exit_sign.png"))

# --- floor numbers: white glyph with corner bracket, transparent
def floor_num(txt, fn):
    im = Image.new("RGBA", (600, 600), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    f = ImageFont.truetype(B, 400 if len(txt) == 1 else 300)
    bb = d.textbbox((0, 0), txt, font=f)
    x = 80 - bb[0]; y = 140 - bb[1]
    d.text((x, y), txt, font=f, fill=(245, 245, 240, 255))
    r = d.textbbox((x, y), txt, font=f)
    t = 26
    d.rectangle([r[2] + 30, r[1] - 40, r[2] + 30 + t, r[1] + 140], fill=(245, 245, 240, 255))
    d.rectangle([r[2] - 110, r[1] - 40, r[2] + 30 + t, r[1] - 40 + t], fill=(245, 245, 240, 255))
    im.save(os.path.join(out, fn))
floor_num("2", "num_2.png"); floor_num("21", "num_21.png"); floor_num("2", "num_2b.png")

# --- scratches mask (white = scratch)
S = 2048
im = Image.new("L", (S, S), 0); d = ImageDraw.Draw(im)
for cluster in range(14):
    cx, cy = random.randint(0, S), random.randint(0, S)
    for _ in range(random.randint(10, 40)):
        x, y = cx + random.gauss(0, 140), cy + random.gauss(0, 100)
        ang = random.uniform(-1.2, 1.2) + (math.pi if random.random() < .5 else 0)
        L = random.uniform(20, 180); pts = []
        for k in range(8):
            t = k / 7
            pts.append((x + math.cos(ang) * L * t + math.sin(t * 3) * 6, y + math.sin(ang) * L * t))
            ang += random.uniform(-0.15, 0.15)
        d.line(pts, fill=random.randint(120, 255), width=random.choice([1, 1, 2, 2, 3]))
for _ in range(400):  # scuffs / dots
    x, y = random.randint(0, S), random.randint(0, S); r = random.uniform(1, 4)
    d.ellipse([x-r, y-r, x+r, y+r], fill=random.randint(60, 160))
im = im.filter(ImageFilter.GaussianBlur(0.7)); im.save(os.path.join(out, "scratches.png"))

# --- paint bucket label (wraps around cylinder)
W, H = 1600, 400
im = Image.new("RGB", (W, H), (240, 238, 232)); d = ImageDraw.Draw(im)
d.rectangle([0, 0, W, 150], fill=(150, 22, 38)); d.rectangle([0, 330, W, H], fill=(150, 22, 38))
f1 = ImageFont.truetype(B, 90); f2 = ImageFont.truetype(B, 48); f3 = ImageFont.truetype(B, 34)
for off in (0, 800):
    d.text((60 + off, 25), "ГРАНД", font=f1, fill=(250, 240, 230))
    d.text((60 + off, 175), "ВД-АК интерьерная", font=f2, fill=(60, 50, 50))
    d.text((60 + off, 245), "матовая · 14 кг", font=f3, fill=(90, 80, 80))
    d.ellipse([560 + off, 170, 720 + off, 320], fill=(60, 120, 190))
im.save(os.path.join(out, "paint_label.png"))
print("ok")
