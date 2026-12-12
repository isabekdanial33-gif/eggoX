# Construction debris props from the reference videos, intact and battered variants.
#   blender -b -P tools/blender/props.py -- <repo>
# Built in game coordinates (Y up), origin on the floor at the prop's centre; exported to assets/models/props/.
# Material names are keys of src/world/mats.gd ("label" = paint-can label, wrapped around the can).
import bpy, bmesh, math, sys, os, random
from mathutils import Vector, Matrix, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0]) if argv else os.getcwd()
OUT = os.path.join(ROOT, "assets", "models", "props"); os.makedirs(OUT, exist_ok=True)
rng = random.Random(11)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
MATS = {}
def mat(name):
    if name not in MATS:
        MATS[name] = bpy.data.materials.new(name)
    return MATS[name]

class Part:
    def __init__(s): s.bm = bmesh.new(); s.mats = []
    def mi(s, m):
        if m not in s.mats: s.mats.append(m)
        return s.mats.index(m)
    def add(s, t, m, smooth=False):
        i = s.mi(m)
        for f in t.faces: f.material_index = i; f.smooth = smooth
        me = bpy.data.meshes.new("_t"); t.to_mesh(me); t.free(); s.bm.from_mesh(me); bpy.data.meshes.remove(me)

def cyl_t(r0, r1, y0, y1, seg=40, caps=True, uv=False):
    t = bmesh.new()
    M = Matrix.Translation((0, (y0 + y1) / 2, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    bmesh.ops.create_cone(t, cap_ends=caps, cap_tris=False, segments=seg, radius1=r0, radius2=r1,
                          depth=y1 - y0, matrix=M, calc_uvs=uv)
    return t

def wrap_uv(t, y0, y1):
    """cylindrical label UVs: u = angle around Y, v = height (0 bottom .. 1 top); faces across the seam get u+1"""
    uvl = t.loops.layers.uv.verify()
    for f in t.faces:
        us = [(-math.atan2(l.vert.co.z, l.vert.co.x) / (2 * math.pi)) % 1.0 for l in f.loops]
        if max(us) - min(us) > 0.5: us = [u + 1.0 if u < 0.5 else u for u in us]
        for l, u in zip(f.loops, us):
            l[uvl].uv = (u, (l.vert.co.y - y0) / (y1 - y0))
    return t

def tube_t(r_out, r_in, y0, y1, seg=40):
    """open-ended thick-walled cylinder (can/bucket wall), outer + inner + rim"""
    t = bmesh.new()
    ring = lambda r, y: [t.verts.new((r * math.cos(2 * math.pi * k / seg), y, r * math.sin(2 * math.pi * k / seg))) for k in range(seg)]
    a, b, c, d = ring(r_out, y0), ring(r_out, y1), ring(r_in, y1), ring(r_in, y0)
    for k in range(seg):
        k2 = (k + 1) % seg
        t.faces.new((a[k], a[k2], b[k2], b[k]))
        t.faces.new((b[k], b[k2], c[k2], c[k]))
        t.faces.new((c[k], c[k2], d[k2], d[k]))
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
    return t

def box_t(x0, y0, z0, x1, y1, z1, bev=0.0):
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1, matrix=Matrix.Translation(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)) @ Matrix.Diagonal((x1 - x0, y1 - y0, z1 - z0, 1)))
    if bev: bmesh.ops.bevel(t, geom=t.edges[:] + t.verts[:], offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
    return t

def dent(t, amount, seed):
    """push vertices in with low-frequency noise: battered look"""
    o = Vector((seed * 3.1, seed * 1.7, seed * 0.3))
    for v in t.verts:
        n = noise.noise(v.co * 9.0 + o)
        if n > 0.15:
            d = Vector((v.co.x, 0, v.co.z))
            if d.length > 1e-4: v.co -= d.normalized() * amount * (n - 0.15)
    return t

def export(name, part):
    me = bpy.data.meshes.new(name); part.bm.to_mesh(me); part.bm.free()
    for m in part.mats: me.materials.append(mat(m))
    me.transform(Matrix.Rotation(math.radians(90), 4, "X"))   # game Y-up -> blender Z-up
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_format="GLB",
                              export_yup=True, export_apply=True, export_materials="EXPORT", export_image_format="NONE")
    bpy.data.objects.remove(ob)
    print("PROP", name)

R, H = 0.15, 0.30
# ---- paint can 10 L: closed, intact
def can(closed=True, battered=0.0, seed=0):
    p = Part()
    w = wrap_uv(cyl_t(R, R, 0.012, H - 0.012, 48, caps=False, uv=True), 0.012, H - 0.012)
    if battered: dent(w, battered, seed)
    p.add(w, "label", True)
    p.add(cyl_t(R + 0.004, R + 0.004, 0.0, 0.014, 48), "lid", True)                 # bottom chime
    p.add(tube_t(R + 0.005, R - 0.004, H - 0.016, H, 48), "lid", True)              # top chime
    if closed:
        p.add(cyl_t(R - 0.003, R - 0.003, H - 0.012, H - 0.004, 48), "lid", True)
        p.add(cyl_t(0.03, 0.03, H - 0.004, H + 0.002, 16), "lid", True)            # pour cap
    else:
        inner = tube_t(R - 0.001, R - 0.006, 0.01, H - 0.012, 48)
        if battered: dent(inner, battered, seed)    # same dents as the wall, so the inside never pokes through
        p.add(inner, "barrel_in", True)  # blue inside
        p.add(cyl_t(R - 0.006, R - 0.006, 0.01, 0.016, 48), "barrel_in", True)
        dry = cyl_t(R - 0.007, R - 0.007, 0.016, 0.02 + rng.uniform(0, 0.03), 48)
        p.add(dry, "barrel_in", True)
    # wire handle lugs
    for s in (-1, 1):
        p.add(box_t(s * (R + 0.001) - 0.006, H - 0.07, -0.012, s * (R + 0.001) + 0.006, H - 0.045, 0.012), "lid")
    return p
export("paint_can", can(True))
export("paint_can_open", can(False))
export("paint_can_dented", can(False, 0.02, 3))

# ---- blue builder's bucket (12 L) with handle
def bucket(battered=0.0):
    p = Part()
    w = tube_t(0.0, 0.0, 0, 0, 4); w.free()
    wall = bmesh.new()
    seg = 40
    def ring(r, y): return [wall.verts.new((r * math.cos(2 * math.pi * k / seg), y, r * math.sin(2 * math.pi * k / seg))) for k in range(seg)]
    a, b, c, d = ring(0.125, 0.0), ring(0.16, 0.29), ring(0.153, 0.29), ring(0.118, 0.008)
    for k in range(seg):
        k2 = (k + 1) % seg
        for (u, v) in ((a, b), (b, c), (c, d)):
            wall.faces.new((u[k], u[k2], v[k2], v[k]))
    bmesh.ops.recalc_face_normals(wall, faces=wall.faces[:])
    if battered: dent(wall, battered, 7)
    p.add(wall, "bucket_blue", True)
    p.add(cyl_t(0.125, 0.125, 0.0, 0.008, seg), "bucket_blue", True)
    p.add(tube_t(0.166, 0.152, 0.27, 0.295, seg), "bucket_blue", True)               # rim bead
    # handle: steel wire arc
    pts = [Vector((0.165 * math.cos(math.pi * k / 16), 0.27 + 0.16 * math.sin(math.pi * k / 16), 0)) for k in range(17)]
    for i in range(16):
        t = bmesh.new()
        A, B = pts[i], pts[i + 1]; dd = B - A
        bmesh.ops.create_cone(t, cap_ends=False, segments=8, radius1=0.003, radius2=0.003, depth=dd.length,
                              matrix=Matrix.Translation((A + B) / 2) @ dd.to_track_quat("Z", "Y").to_matrix().to_4x4())
        p.add(t, "steel", True)
    return p
export("bucket_blue", bucket())
export("bucket_blue_cracked", bucket(0.03))

# ---- porcelain tile board 600x600x10 (leaning against walls), chipped variant
def board(chipped=False):
    p = Part()
    t = box_t(-0.3, 0.0, -0.005, 0.3, 0.6, 0.005, 0.0015)
    if chipped:
        bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=(0.22, 0.6, 0), plane_no=(0.7, 0.7, 0), clear_outer=True)
        bmesh.ops.contextual_create(t, geom=[e for e in t.edges if e.is_boundary])
    p.add(t, "tile")
    return p
export("tile_board", board())
export("tile_board_chipped", board(True))

# ---- white plastic corner profile (L section), 1.2 m
p = Part()
p.add(box_t(-0.6, 0.0, 0.0, 0.6, 0.002, 0.025), "plastic")
p.add(box_t(-0.6, 0.0, 0.0, 0.6, 0.025, 0.002), "plastic")
export("corner_strip", p)

# ---- cardboard box (closed / crushed)
def carton(crushed=False):
    p = Part()
    t = box_t(-0.2, 0.0, -0.15, 0.2, 0.3, 0.15, 0.004)
    if crushed:
        for v in t.verts:
            v.co.y *= 0.55 + 0.25 * max(0, noise.noise(v.co * 6))
            v.co.x += 0.03 * noise.noise(v.co * 5 + Vector((1, 2, 3)))
    p.add(t, "cardboard")
    p.add(box_t(-0.2, 0.297 if not crushed else 0.16, -0.025, 0.2, 0.302 if not crushed else 0.165, 0.025), "tape")
    return p
export("carton", carton())
export("carton_crushed", carton(True))
print("PROPS DONE")
