"""Turns the arrays from bake_lightmaps.py into game textures (system Python + Pillow).
python tools/blender/write_lightmaps.py <repo>
  assets/lightmaps/storey_all.hdr   RGBE (Radiance) HDR irradiance, all lamps on
  assets/lightmaps/storey_frac.png  RGBA8 share of each lamp
Blender image rows start at the bottom, so arrays are flipped to top-down here."""
import sys, os
import numpy as np
from PIL import Image
root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
tmp = os.path.join(root, "build", "bake"); out = os.path.join(root, "assets", "lightmaps")
os.makedirs(out, exist_ok=True)
total = np.load(os.path.join(tmp, "total.npy"))[::-1]
frac = np.load(os.path.join(tmp, "frac.npy"))[::-1]
frac2 = np.load(os.path.join(tmp, "frac2.npy"))[::-1]

def write_hdr(path, rgb):
    h, w, _ = rgb.shape
    rgb = np.maximum(rgb, 0).astype(np.float64)
    m = rgb.max(axis=2)
    e = np.where(m > 1e-32, np.floor(np.log2(np.maximum(m, 1e-32))) + 1, 0)
    sc = np.where(m > 1e-32, 256.0 / np.power(2.0, e), 0)
    rgbe = np.zeros((h, w, 4), np.uint8)
    rgbe[:, :, :3] = np.clip(rgb * sc[:, :, None], 0, 255).astype(np.uint8)
    rgbe[:, :, 3] = np.where(m > 1e-32, e + 128, 0).astype(np.uint8)
    with open(path, "wb") as f:
        f.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (h, w))
        f.write(rgbe.tobytes())
write_hdr(os.path.join(out, "storey_all.hdr"), total)
Image.fromarray((np.clip(frac, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, "storey_frac.png"))
Image.fromarray((np.clip(frac2, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, "storey_frac2.png"))
ao_p = os.path.join(tmp, "ao.npy")
if os.path.exists(ao_p):   # dust / grime mask (1 = open, 0 = deep corner)
    ao = np.load(ao_p)[::-1]
    Image.fromarray((np.clip(ao, 0, 1) * 255 + 0.5).astype(np.uint8), "L").save(os.path.join(out, "storey_ao.png"))
# preview for humans
prev = total / (1 + total)
Image.fromarray((np.clip(prev, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)).save(os.path.join(tmp, "preview_all.png"))
print("written", total.shape, "max %.2f" % total.max())
