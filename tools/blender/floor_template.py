# The Backstairs — floor TEMPLATE (one storey of the endless stairwell), real modelling.
# Built directly in GAME coordinates (Godot: X width, Y up, Z depth) and rotated +90deg about X
# at the end, so the glTF export lands 1:1 on the game's Dims (no mirroring).
#
#   blender -b -P tools/blender/floor_template.py -- <repo_root> [--render <outdir>] [--samples N]
#
# Outputs:
#   assets/models/floor_template.glb   static visual geometry of one floor (no collision)
#   assets/models/wall_rail.glb        one wooden wall rail, 1 m long along -Z (breakable in game)
#   assets/models/door_leaf.glb        steel fire door leaf, origin = hinge
#   assets/models/lamp.glb             round ceiling lamp ("tablet"), diffuser = material "diffuser"
#   tools/blender/floor_template.blend
# Object names start with a group prefix the game uses:  S_ (always), T_ (finish: tiles/skirting,
# hidden on unfinished floors), R_ (steel railing, hidden where railings are missing).
# Material names are the keys of src/world/mats.gd.
import bpy, bmesh, math, sys, os, random
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0]) if argv else os.getcwd()
RENDER = argv[argv.index("--render") + 1] if "--render" in argv else ""
SAMPLES = int(argv[argv.index("--samples") + 1]) if "--samples" in argv else 64
TEXP = os.path.join(ROOT, "assets", "textures", "pbr")
TEXO = os.path.join(ROOT, "tools", "blender", "tex")
rng = random.Random(2026)

# ---------------- dimensions (must match src/world/dims.gd) ----------------
W, FW, GAP = 2.8, 1.25, 0.36
XB1, XA0 = FW, FW + GAP
YL, NST, TR, RI = 1.6, 11, 0.30, 0.15
ZM0 = YL + TR * NST          # 4.9
ZM1 = ZM0 + 1.5              # 6.4
FH = RI * NST * 2            # 3.3
HALF = FH / 2
SLAB, WT = 0.2, 0.15
DX0, DX1, DH = 0.3, 1.3, 2.15
RAIL_H = 0.95
TILE_T = 0.012               # porcelain thickness (top at walking level)
TREAD_T = 0.02
NOSE = 0.018                 # tread nosing overhang
SKIRT_H, SKIRT_T = 0.08, 0.01
A_END = YL + TR * (NST - 1)  # 4.6: last tread of flight A ends, mid landing begins on A side
B_END = ZM0 + YL - A_END     # 1.9: flight B's last tread ends, floor landing extends on B side

def wipe():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for c in list(bpy.data.collections): bpy.data.collections.remove(c)
    for m in list(bpy.data.meshes): bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials): bpy.data.materials.remove(m)
    for c in list(bpy.data.curves): bpy.data.curves.remove(c)
wipe()
scn = bpy.context.scene

# ============================ materials (preview / bake look) ============================
def img(path, nonc=False):
    im = bpy.data.images.load(path, check_existing=True)
    if nonc: im.colorspace_settings.name = "Non-Color"
    return im

def new_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    return m, nt, b

def boxtex(nt, path, scale, nonc=False):
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (scale,) * 3
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img(path, nonc)
    t.projection = "BOX"; t.projection_blend = 0.3
    nt.links.new(mp.outputs[0], t.inputs[0])
    return t

def add_normal(nt, b, path, scale, strength):
    t = boxtex(nt, path, scale, True)
    n = nt.nodes.new("ShaderNodeNormalMap"); n.inputs["Strength"].default_value = strength
    nt.links.new(t.outputs[0], n.inputs["Color"]); nt.links.new(n.outputs[0], b.inputs["Normal"])

def tint(nt, color_socket, rgb, fac=1.0, blend="MULTIPLY"):
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = blend
    mx.inputs[0].default_value = fac
    nt.links.new(color_socket, mx.inputs[6]); mx.inputs[7].default_value = rgb + (1,)
    return mx.outputs[2]

def remap(nt, sock, mul, add):
    m = nt.nodes.new("ShaderNodeMath"); m.operation = "MULTIPLY_ADD"
    m.inputs[1].default_value = mul; m.inputs[2].default_value = add
    nt.links.new(sock, m.inputs[0]); return m.outputs[0]

def P(n): return os.path.join(TEXP, n)

MAT = {}
# olive matte paint over plaster, white scuffs/scratches
m, nt, b = new_mat("wall")
d = boxtex(nt, P("painted_plaster_wall_diff.jpg"), 0.45)
bw = nt.nodes.new("ShaderNodeRGBToBW"); nt.links.new(d.outputs[0], bw.inputs[0])
v = remap(nt, bw.outputs[0], 0.55, 0.62)
cc = nt.nodes.new("ShaderNodeCombineColor")
for i in range(3): nt.links.new(v, cc.inputs[i])
col = tint(nt, cc.outputs[0], (0.118, 0.142, 0.052))
sc = boxtex(nt, os.path.join(TEXO, "scratches.png"), 0.32, True)
scm = nt.nodes.new("ShaderNodeMath"); scm.operation = "MULTIPLY"; scm.inputs[1].default_value = 0.5
nt.links.new(sc.outputs[0], scm.inputs[0])
mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"
nt.links.new(scm.outputs[0], mx.inputs[0]); nt.links.new(col, mx.inputs[6]); mx.inputs[7].default_value = (0.40, 0.42, 0.34, 1)
nt.links.new(mx.outputs[2], b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.83
add_normal(nt, b, P("painted_plaster_wall_nor.jpg"), 0.45, 0.45)
MAT["wall"] = m

m, nt, b = new_mat("ceiling")
d = boxtex(nt, P("plastered_wall_04_diff.jpg"), 0.4)
bw = nt.nodes.new("ShaderNodeRGBToBW"); nt.links.new(d.outputs[0], bw.inputs[0])
nt.links.new(remap(nt, bw.outputs[0], 0.25, 0.55), b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.92
add_normal(nt, b, P("plastered_wall_04_nor.jpg"), 0.4, 0.3)
MAT["ceiling"] = m

def porcelain(name, scale, base):
    m, nt, b = new_mat(name)
    d = boxtex(nt, P("concrete_floor_worn_001_diff.jpg"), scale)
    hs = nt.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Saturation"].default_value = 0.15; hs.inputs["Value"].default_value = 1.9
    nt.links.new(d.outputs[0], hs.inputs["Color"])
    calm = nt.nodes.new("ShaderNodeMix"); calm.data_type = "RGBA"; calm.inputs[0].default_value = 0.35
    nt.links.new(hs.outputs[0], calm.inputs[6]); calm.inputs[7].default_value = base + (1,)
    nt.links.new(calm.outputs[2], b.inputs["Base Color"])
    r = boxtex(nt, P("concrete_floor_worn_001_rough.jpg"), scale, True)
    nt.links.new(remap(nt, r.outputs[0], 0.35, 0.2), b.inputs["Roughness"])
    add_normal(nt, b, P("concrete_floor_worn_001_nor.jpg"), scale, 0.25)
    return m
MAT["tile"] = porcelain("tile", 0.55, (0.62, 0.62, 0.61))
MAT["step"] = porcelain("step", 0.8, (0.64, 0.64, 0.63))

def flat(name, rgb, rough, metal=0.0, coat=0.0):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = rgb + (1,); b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal; b.inputs["Coat Weight"].default_value = coat
    MAT[name] = m; return m, nt, b
m, nt, b = flat("steel", (0.80, 0.80, 0.82), 0.12, 1.0)
nz = nt.nodes.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 60
nt.links.new(remap(nt, nz.outputs[0], 0.1, 0.07), b.inputs["Roughness"])
flat("black", (0.017, 0.017, 0.019), 0.5)
flat("plastic", (0.76, 0.76, 0.74), 0.35)
flat("grout", (0.22, 0.22, 0.215), 0.9)
flat("rubber", (0.05, 0.05, 0.05), 0.7)
flat("door", (0.035, 0.037, 0.04), 0.45, 0.6)
m, nt, b = flat("diffuser", (0.97, 0.98, 1.0), 0.3)
b.inputs["Emission Color"].default_value = (0.97, 0.98, 1.0, 1); b.inputs["Emission Strength"].default_value = 6.0
m, nt, b = new_mat("wood")
d = boxtex(nt, os.path.join(TEXO, "dark_wood_diff.jpg"), 1.2)
hs = nt.nodes.new("ShaderNodeHueSaturation"); hs.inputs["Value"].default_value = 1.15
nt.links.new(d.outputs[0], hs.inputs["Color"]); nt.links.new(hs.outputs[0], b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.45; b.inputs["Coat Weight"].default_value = 0.3
add_normal(nt, b, os.path.join(TEXO, "dark_wood_nor.jpg"), 1.2, 0.4)
MAT["wood"] = m

# ============================ mesh building (game coords) ============================
PARTS = {}   # object name -> (bmesh, [material names])
_TMP = bpy.data.meshes.new("_tmp")

def part(name):
    if name not in PARTS: PARTS[name] = [bmesh.new(), []]
    return PARTS[name]

GRAIN = {}   # part name -> wood grain direction (game coords); its main UV runs along it instead of a cube projection

def _commit(name, mat, t, smooth=False):
    """append temp bmesh t (all faces get material `mat`) to part `name`"""
    p = part(name)
    if mat not in p[1]: p[1].append(mat)
    idx = p[1].index(mat)
    for f in t.faces:
        f.material_index = idx
        f.smooth = smooth
    t.to_mesh(_TMP); t.free()
    p[0].from_mesh(_TMP)

def _bevel(t, bev, seg):
    bmesh.ops.bevel(t, geom=t.edges[:] + t.verts[:], offset=bev, segments=seg, profile=0.5,
                    affect="EDGES", clamp_overlap=True)

def box(name, mat, x0, y0, z0, x1, y1, z1, bev=0.0, seg=1):
    if x1 - x0 < 1e-4 or y1 - y0 < 1e-4 or z1 - z0 < 1e-4: return
    t = bmesh.new()
    M = Matrix.Translation(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)) @ Matrix.Diagonal((x1 - x0, y1 - y0, z1 - z0, 1))
    bmesh.ops.create_cube(t, size=1.0, matrix=M)
    if bev > 0: _bevel(t, min(bev, (x1 - x0) / 3, (y1 - y0) / 3, (z1 - z0) / 3), seg)
    _commit(name, mat, t)

def obox(name, mat, center, basis, size, bev=0.0):
    t = bmesh.new()
    M = Matrix.Translation(center) @ basis.to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1))
    bmesh.ops.create_cube(t, size=1.0, matrix=M)
    if bev > 0: _bevel(t, bev, 1)
    _commit(name, mat, t)

def prism_x(name, mat, x0, x1, pts, bev=0.0):
    """extrude a (z,y) polygon (any shape, no self-intersections) along x"""
    t = bmesh.new()
    a = [t.verts.new((x0, y, z)) for z, y in pts]
    c = [t.verts.new((x1, y, z)) for z, y in pts]
    n = len(pts); t.faces.new(a); t.faces.new(list(reversed(c)))
    for i in range(n):
        j = (i + 1) % n
        t.faces.new((a[i], c[i], c[j], a[j]))
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
    if bev > 0: _bevel(t, bev, 1)
    _commit(name, mat, t)

def cyl(name, mat, p1, p2, r, seg=16, caps=True, r2=None):
    t = bmesh.new()
    p1, p2 = Vector(p1), Vector(p2); dd = p2 - p1
    rot = dd.to_track_quat("Z", "Y").to_matrix().to_4x4()
    M = Matrix.Translation((p1 + p2) / 2) @ rot
    bmesh.ops.create_cone(t, cap_ends=caps, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=dd.length, matrix=M)
    _commit(name, mat, t, smooth=True)

def tube(name, mat, pts, r, seg=16, fillet=0.06):
    """swept circle along a polyline with rounded (filleted) corners - railings"""
    P0 = [Vector(p) for p in pts]
    path = [P0[0]]
    for i in range(1, len(P0) - 1):
        a, b_, c = P0[i - 1], P0[i], P0[i + 1]
        d1 = (b_ - a).normalized(); d2 = (c - b_).normalized()
        ang = d1.angle(d2)
        if ang < 1e-3:
            path.append(b_); continue
        f = min(fillet, (b_ - a).length * 0.45, (c - b_).length * 0.45)
        s, e = b_ - d1 * f, b_ + d2 * f
        n = max(3, int(ang / 0.2))
        for k in range(n + 1):
            tt = k / n
            path.append((1 - tt) ** 2 * s + 2 * (1 - tt) * tt * b_ + tt * tt * e)
    path.append(P0[-1])
    t = bmesh.new()
    rings = []; prev_n = None
    for i, p in enumerate(path):
        if i == 0: tng = (path[1] - p).normalized()
        elif i == len(path) - 1: tng = (p - path[i - 1]).normalized()
        else: tng = ((path[i + 1] - p).normalized() + (p - path[i - 1]).normalized()).normalized()
        if prev_n is None:
            up = Vector((0, 1, 0)) if abs(tng.y) < 0.9 else Vector((1, 0, 0))
            nrm = tng.cross(up).normalized()
        else:
            nrm = (prev_n - tng * prev_n.dot(tng)).normalized()
        prev_n = nrm
        bi = tng.cross(nrm)
        rings.append([t.verts.new(p + (nrm * math.cos(2 * math.pi * k / seg) + bi * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for i in range(len(rings) - 1):
        for k in range(seg):
            k2 = (k + 1) % seg
            t.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    t.faces.new(list(reversed(rings[0]))); t.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
    _commit(name, mat, t, smooth=True)

# ============================ the storey ============================
def tile_field(name, x0, x1, z0, z1, y, size=0.6, ox=0.0, oz=0.0, mat="tile", gap=0.0025):
    """real porcelain tiles with bevelled edges over a dark grout bed"""
    box(name, "grout", x0, y - TILE_T, z0, x1, y - 0.003, z1)
    i0 = math.floor((x0 - ox) / size); i1 = math.ceil((x1 - ox) / size)
    j0 = math.floor((z0 - oz) / size); j1 = math.ceil((z1 - oz) / size)
    for i in range(i0, i1):
        for j in range(j0, j1):
            a = max(x0, ox + i * size + gap / 2); b_ = min(x1, ox + (i + 1) * size - gap / 2)
            c = max(z0, oz + j * size + gap / 2); d = min(z1, oz + (j + 1) * size - gap / 2)
            if b_ - a < 0.015 or d - c < 0.015: continue
            dy = rng.uniform(-0.0006, 0.0004)
            box(name, mat, a, y - TILE_T + 0.002, c, b_, y + dy, d, bev=0.0015)

def flight(z_of, y0, x0, x1, side_x, wall_x):
    """one flight of NST-1 treads going down by RI per tread. z_of(s) maps the canonical
    run coordinate s (0 at the top nosing .. TR*(NST-1)) to world z. y0 = level at the top."""
    flip = z_of(1.0) < z_of(0.0)
    zz = lambda s: z_of(s)
    # ---- concrete core: zigzag under the finish + sloped soffit (painted white)
    pts = []
    for i in range(NST - 1):
        s0 = TR * i - 0.01
        top = y0 - RI * (i + 1) - TREAD_T
        pts += [(s0, top + RI), (s0, top)] if i else [(s0, y0 - TILE_T), (s0, top)]
    s_last = TR * (NST - 1) - 0.01
    pts += [(s_last, y0 - RI * (NST - 1) - TREAD_T), (s_last, y0 - HALF - TILE_T)]
    # soffit parallel to the pitch line, meeting both landing slabs
    pts += [(s_last + 0.07, y0 - HALF - SLAB), (-0.24, y0 - SLAB)]
    zy = [(zz(s), y) for s, y in pts]
    if flip: zy = list(reversed(zy))
    prism_x("S_struct", "ceiling", x0, x1, zy)
    # ---- treads, risers, anti-slip grooves, stepped skirting on the wall side
    for i in range(NST - 1):
        top = y0 - RI * (i + 1)
        sa, sb = TR * i, TR * (i + 1) + NOSE
        za, zb = sorted((zz(sa - 0.003), zz(sb)))
        box("T_steps", "step", x0 - 0.008, top - TREAD_T, za, x1, top, zb, bev=0.004, seg=2)
        # two grooves near the nosing
        for g in (0.03, 0.055):
            zg0, zg1 = sorted((zz(TR * (i + 1) + NOSE - g), zz(TR * (i + 1) + NOSE - g - 0.007)))
            box("T_steps", "grout", x0 + 0.03, top - 0.0005, zg0, x1 - 0.03, top + 0.0004, zg1)
        # riser tile under this tread's nosing
        rz0, rz1 = sorted((zz(TR * (i + 1) - 0.011), zz(TR * (i + 1) - 0.001)))
        box("T_steps", "step", x0 - 0.002, top - RI - 0.0, rz0, x1, top - TREAD_T, rz1, bev=0.001)
    # first riser (below the upper landing's nosing)
    rz0, rz1 = sorted((zz(-0.011), zz(-0.001)))
    box("T_steps", "step", x0 - 0.002, y0 - RI, rz0, x1, y0 - TILE_T, rz1, bev=0.001)
    # stepped skirting along the wall
    sk = []
    for i in range(NST - 1):
        top = y0 - RI * (i + 1)
        sk += [(TR * i, top + SKIRT_H + RI), (TR * i, top + SKIRT_H)] if i else [(-0.02, top + SKIRT_H + RI), (0.0, top + SKIRT_H)]
    sk += [(TR * (NST - 1), y0 - HALF + SKIRT_H), (TR * (NST - 1) + 0.02, y0 - HALF + SKIRT_H)]
    lower = [(TR * (NST - 1) + 0.02, y0 - HALF), (TR * (NST - 1), y0 - HALF)]
    for i in range(NST - 2, -1, -1):
        top = y0 - RI * (i + 1)
        lower += [(TR * (i + 1), top), (TR * i, top)]
    lower += [(-0.02, y0)]
    poly = sk + lower
    zy = [(zz(s), y) for s, y in poly]
    if flip: zy = list(reversed(zy))
    wx0, wx1 = (wall_x - SKIRT_T, wall_x) if wall_x > 1 else (wall_x, wall_x + SKIRT_T)
    prism_x("T_skirt", "step", wx0, wx1, zy)
    # well-side edge: plaster stringer band
    return

def storey():
    # ---------- slabs (structural, ceiling below is the underside)
    box("S_struct", "ceiling", -WT, -SLAB, -WT, W + WT, -TILE_T, YL)                       # floor landing
    box("S_struct", "ceiling", 0, -SLAB, YL, XB1, -TILE_T, B_END)                          # B-side extension
    box("S_struct", "ceiling", XA0 - 0.02, -HALF - SLAB, A_END, W, -HALF - TILE_T, ZM0)    # A-side extension
    box("S_struct", "ceiling", -WT, -HALF - SLAB, ZM0, W + WT, -HALF - TILE_T, ZM1 + WT)    # mid landing
    # ---------- floor tiles (600x600 porcelain), grid starts at the door wall corner
    tile_field("T_floor", 0.0, W, 0.0, YL + NOSE, 0.0, ox=0.0, oz=0.0)
    tile_field("T_floor", 0.0, XB1, YL + NOSE, B_END, 0.0, ox=0.0, oz=0.0)
    tile_field("T_floor", 0.0, W, ZM0, ZM1, -HALF, ox=0.0, oz=ZM1)
    tile_field("T_floor", XA0 - 0.008, W, A_END, ZM0, -HALF, ox=0.0, oz=ZM1)
    # landing nosing edges (A side drop at the floor landing, B side drop at the mid landing)
    box("T_floor", "step", XA0 - 0.008, -TREAD_T, YL - 0.25, W, 0.0005, YL + NOSE, bev=0.004, seg=2)
    box("T_floor", "step", 0.0, -HALF - TREAD_T, ZM0 - NOSE, XB1 + 0.008, -HALF + 0.0005, ZM0 + 0.25, bev=0.004, seg=2)
    # slab edges facing the well (plaster)
    box("S_struct", "ceiling", XB1, -SLAB, YL, XA0, -0.02, YL + 0.01)
    # ---------- flights
    flight(lambda s: YL + s, 0.0, XA0, W, XA0, W)
    flight(lambda s: ZM0 - s, -HALF, 0.0, XB1, XB1, 0.0)
    # ---------- walls (one storey high: y 0..FH)
    box("S_wall", "wall", -WT, 0, -WT, 0, FH, ZM1 + WT)                 # B side wall (x=0)
    box("S_wall", "wall", W, 0, -WT, W + WT, FH, ZM1 + WT)              # A side wall (x=W)
    box("S_wall", "wall", 0, 0, ZM1, W, FH, ZM1 + WT)                   # back wall
    # door wall with opening + black band with the floor number
    box("S_wall", "wall", 0, 0, -WT, DX0 - 0.07, 2.25, 0)
    box("S_wall", "wall", DX1 + 0.07, 0, -WT, W, 2.25, 0)
    box("S_wall", "wall", DX0 - 0.07, DH + 0.07, -WT, DX1 + 0.07, 2.25, 0)
    box("S_wall", "black", 0, 2.25, -WT, W, FH - SLAB + 0.001, 0.003)
    # ---------- skirting on landings
    def skirt_x(x, z0, z1, y):
        box("T_skirt", "step", x - SKIRT_T if x > 1 else x, y, z0, x if x > 1 else x + SKIRT_T, y + SKIRT_H, z1, bev=0.001)
    def skirt_z(z, x0, x1, y):
        box("T_skirt", "step", x0, y, z - SKIRT_T if z > 1 else z, x1, y + SKIRT_H, z if z > 1 else z + SKIRT_T, bev=0.001)
    skirt_x(0.0, 0.0, B_END, 0.0)
    skirt_x(W, 0.0, YL, 0.0)
    skirt_z(0.0, 0.0, DX0 - 0.07, 0.0)
    skirt_z(0.0, DX1 + 0.07, W, 0.0)
    skirt_x(0.0, ZM0, ZM1, -HALF)
    skirt_x(W, A_END, ZM1, -HALF)
    skirt_z(ZM1, 0.0, W, -HALF)
    # ---------- door frame (black steel, profiled) + threshold
    fx0, fx1 = DX0 - 0.07, DX1 + 0.07
    for (a, b_) in ((fx0, DX0), (DX1, fx1)):
        box("S_door", "black", a, 0, -WT - 0.012, b_, DH + 0.07, -WT + 0.03, bev=0.003)
        box("S_door", "black", a, 0, -0.03, b_, DH + 0.07, 0.012, bev=0.003)
    box("S_door", "black", fx0, DH, -WT - 0.012, fx1, DH + 0.07, -WT + 0.03, bev=0.003)
    box("S_door", "black", fx0, DH, -0.03, fx1, DH + 0.07, 0.012, bev=0.003)
    box("S_door", "black", DX0 - 0.005, DH - 0.003, -WT, DX1 + 0.005, DH + 0.003, 0.0)         # head stop
    box("S_door", "steel", DX0, -0.004, -WT, DX1, 0.006, 0.0, bev=0.002)                         # threshold
    # hinges (3) on the hinge side, stair side
    for hy in (0.25, 1.05, 1.9):
        cyl("S_door", "steel", (DX0 + 0.004, hy, 0.005), (DX0 + 0.004, hy + 0.12, 0.005), 0.009, 10)
    # card reader with bevelled housing (LED itself comes from the game)
    box("S_door", "black", DX1 + 0.14, 1.15, 0.0, DX1 + 0.22, 1.30, 0.022, bev=0.004, seg=2)
    box("S_door", "plastic", DX1 + 0.155, 1.17, 0.0215, DX1 + 0.205, 1.22, 0.0235)
    # ---------- ceiling details (landing ceiling = underside of the storey above, y = FH-SLAB)
    yc = FH - SLAB
    cyl("S_fix", "plastic", (0.62, yc - 0.035, 0.62), (0.62, yc, 0.62), 0.055, 24)                # smoke detector
    cyl("S_fix", "plastic", (0.62, yc - 0.045, 0.62), (0.62, yc - 0.035, 0.62), 0.03, 24)
    box("S_fix", "plastic", 0.0, yc - 0.025, 0.0, 0.04, yc, ZM1)                                  # cable channel
    box("S_fix", "plastic", 0.0, 2.25, 0.0, 0.03, yc, 0.04)                                      # riser channel
    box("S_fix", "plastic", 0.03, yc - 0.06, 0.2, 0.13, yc, 0.3, bev=0.004)                       # junction box
    box("S_fix", "plastic", 0.04, yc - 0.02, 0.78, 1.25, yc, 0.82)                                # feed to the lamp
    # mid landing ceiling (underside of next storey's flight soffit is sloped; lamp hangs on slab)
    ym = FH - HALF - SLAB
    box("S_fix", "plastic", 0.0, ym - 0.025, ZM0, 0.04, ym, ZM1)
    box("S_fix", "plastic", 0.04, ym - 0.02, 5.63, 1.25, ym, 5.67)
    # exit sign housing (face drawn by the game at x = W-0.032)
    box("S_fix", "plastic", W - 0.03, 1.81, 0.71, W, 1.99, 1.09, bev=0.004, seg=2)
    # ---------- wooden wall rails: steel brackets (the beams are wall_rail.glb, breakable)
    for (xw, y_top, z0_, z1_, slope) in ((W, 0.0, YL - 0.3, ZM0 + 0.3, 1), (0.0, -HALF, ZM0 + 0.3, YL - 0.3, -1)):
        for t in (0.12, 0.5, 0.88):
            z = z0_ + (z1_ - z0_) * t
            s = (z - YL) if slope > 0 else (ZM0 - z)
            yb = y_top - 0.5 * s
            for dz_ in (0.88, 0.68):
                y = yb + dz_ - 0.05
                inward = -1 if xw > 1 else 1
                cyl("S_fix", "steel", (xw, y, z), (xw + inward * 0.012, y, z), 0.025, 16)
                cyl("S_fix", "steel", (xw + inward * 0.012, y, z), (xw + inward * 0.03, y + 0.03, z), 0.006, 8)
    # ---------- wooden wall rails, one object each (W_rail_i): baked with the storey, hidden in game when broken off
    rails = [((W - 0.05, 0.88, YL - 0.3), (W - 0.05, -HALF + 0.88, ZM0 + 0.3)),
             ((W - 0.05, 0.68, YL - 0.3), (W - 0.05, -HALF + 0.68, ZM0 + 0.3)),
             ((0.05, -HALF + 0.88, ZM0 + 0.3), (0.05, -FH + 0.88, YL - 0.3)),
             ((0.05, -HALF + 0.68, ZM0 + 0.3), (0.05, -FH + 0.68, YL - 0.3))]
    for i, (a, b) in enumerate(rails):
        a, b = Vector(a), Vector(b)
        zax = (a - b).normalized()
        xax = Vector((0, 1, 0)).cross(zax).normalized()
        yax = zax.cross(xax)
        basis = Matrix((xax, yax, zax)).transposed()
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1.0, matrix=Matrix.Translation((a + b) / 2) @ basis.to_4x4() @ Matrix.Diagonal((0.045, 0.07, (a - b).length, 1)))
        _bevel(t, 0.012, 3)
        _commit(f"W_rail_{i}", "wood", t)
        GRAIN[f"W_rail_{i}"] = zax.copy()
    # ---------- steel railing (handrail + 4 bars + posts with flanges)
    xa, xb = XB1 - 0.04, XA0 + 0.04
    nose = lambda z: -0.5 * (z - YL)                 # pitch line of flight A
    noseB = lambda z: -HALF - 0.5 * (ZM0 - z)         # pitch line of flight B
    path = [
        (xa, 0.075, YL + 0.15),                       # meets flight B of the storey above
        (xa, 0.0, YL - 0.12), (xb, 0.0, YL - 0.12),
        (xb, nose(YL + 0.15), YL + 0.15),
        (xb, nose(ZM0 - 0.15), ZM0 - 0.15),
        (xb, -HALF, ZM0 + 0.12), (xa, -HALF, ZM0 + 0.12),
        (xa, noseB(ZM0 - 0.15), ZM0 - 0.15),
        (xa, noseB(YL + 0.15), YL + 0.15),            # continues into the storey below
    ]
    def lift(h): return [(x, y + h, z) for x, y, z in path]
    tube("R_rail", "steel", lift(RAIL_H), 0.025, 20, 0.07)
    for hh in (0.2, 0.38, 0.56, 0.74):
        tube("R_rail", "steel", lift(hh), 0.0085, 10, 0.07)
    posts = [(xa, 0.0, YL - 0.12), (xb, 0.0, YL - 0.12), (xb, -HALF, ZM0 + 0.12), (xa, -HALF, ZM0 + 0.12)]
    for i in (1, 4, 7):
        z = YL + TR * i + TR * 0.5
        posts.append((xb, -RI * (i + 1), z))
        zb = ZM0 - TR * i - TR * 0.5
        posts.append((xa, -HALF - RI * (i + 1), zb))
    for (x, yb, z) in posts:
        # rail height above the pitch line at this z
        corner = abs(z - (YL - 0.12)) < 1e-3 or abs(z - (ZM0 + 0.12)) < 1e-3
        if abs(z - (YL - 0.12)) < 1e-3: ytop = RAIL_H
        elif abs(z - (ZM0 + 0.12)) < 1e-3: ytop = -HALF + RAIL_H
        elif x > 1.4: ytop = nose(z) + RAIL_H
        else: ytop = noseB(z) + RAIL_H
        # flight posts stand 1.5 cm further in, so the base flange sits fully on the tread
        # (on the edge chamfer it looked like the post was hanging in the air)
        xp = x if corner else x + (0.015 if x > 1.4 else -0.015)
        cyl("R_rail", "steel", (xp, yb, z), (xp, ytop, z), 0.02, 16)
        cyl("R_rail", "steel", (xp, yb, z), (xp, yb + 0.01, z), 0.038, 24)        # flange
        cyl("R_rail", "steel", (xp, yb + 0.01, z), (xp, yb + 0.028, z), 0.025, 16, r2=0.021)

def finish(objs_coll):
    out = []
    for name, (bm, mats) in PARTS.items():
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        for mn in mats: me.materials.append(MAT[mn])
        ob = bpy.data.objects.new(name, me); objs_coll.objects.link(ob)
        # game coords -> Blender Z-up: rotate +90 deg about X, then apply
        me.transform(Matrix.Rotation(math.radians(90), 4, "X"))
        # auto-smooth-ish: flat by default except curved parts already tagged smooth
        out.append(ob)
    PARTS.clear()
    return out

def lightmap_uv(objs):
    for ob in objs:
        me = ob.data
        if "uv_main" not in me.uv_layers: me.uv_layers.new(name="uv_main")
        if "uv_lm" not in me.uv_layers: me.uv_layers.new(name="uv_lm")
    # main UV: cube projection 1 unit = 1 m (games uses world triplanar anyway)
    for ob in objs:
        bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        ob.data.uv_layers.active = ob.data.uv_layers["uv_main"]
        bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.cube_project(cube_size=1.0)
        ob.data.uv_layers.active = ob.data.uv_layers["uv_lm"]
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.004)
        bpy.ops.object.mode_set(mode="OBJECT")
        ob.data.uv_layers["uv_main"].active_render = True
        if ob.name in GRAIN:
            g = GRAIN[ob.name]
            along_uv(ob, Vector((g.x, -g.z, g.y)))   # game -> Blender axes

def along_uv(ob, d):
    """U along the grain direction d, V around the profile: the wood texture's fibres follow the rail
    (a cube projection switches axis on every bevel facet and paints chevrons)"""
    me = ob.data; uv = me.uv_layers["uv_main"].data; d = d.normalized()
    for poly in me.polygons:
        t = poly.normal.cross(d)
        if t.length < 1e-4: t = Vector((0, 0, 1)).cross(d) if abs(d.z) < 0.9 else Vector((1, 0, 0)).cross(d)
        t.normalize()
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv[li].uv = (co.dot(d), co.dot(t))

def export(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_image_format="NONE",
                              export_texcoords=True, export_normals=True, export_extras=False)
    print("EXPORTED", path)

models = os.path.join(ROOT, "assets", "models"); os.makedirs(models, exist_ok=True)
coll = bpy.data.collections.new("Storey"); scn.collection.children.link(coll)
storey()
storey_objs = finish(coll)
lightmap_uv(storey_objs)
export(storey_objs, os.path.join(models, "floor_template.glb"))

# ---- wall rail: rounded 45x70 profile, 1 m long along -Z, centred
c2 = bpy.data.collections.new("WallRail"); scn.collection.children.link(c2)
box("S_wall_rail", "wood", -0.0225, -0.035, -0.5, 0.0225, 0.035, 0.5, bev=0.012, seg=3)
GRAIN["S_wall_rail"] = Vector((0, 0, 1))
rail_objs = finish(c2); lightmap_uv(rail_objs); export(rail_objs, os.path.join(models, "wall_rail.glb"))

# ---- door leaf: origin at hinge, leaf along +X, thickness centred on z=0
c3 = bpy.data.collections.new("DoorLeaf"); scn.collection.children.link(c3)
lw = DX1 - DX0
box("S_door_leaf", "door", 0.004, 0.006, -0.026, lw - 0.004, DH - 0.004, 0.026, bev=0.004, seg=2)
for zs in (-1, 1):   # pressed panel lines + kick plate + lever handle each side
    z = 0.026 * zs
    box("S_door_leaf", "door", 0.09, 0.32, z - 0.002 * (zs < 0), lw - 0.09, DH - 0.12, z + 0.002 * (zs > 0), bev=0.002)
    box("S_door_leaf", "steel", 0.03, 0.02, z - 0.0015 * (zs < 0), lw - 0.03, 0.22, z + 0.0015 * (zs > 0), bev=0.001)
    zz2 = z + 0.012 * zs
    cyl("S_door_leaf", "steel", (lw - 0.07, 1.02, z), (lw - 0.07, 1.02, zz2 + 0.035 * zs), 0.011, 16)
    cyl("S_door_leaf", "steel", (lw - 0.07, 1.02, zz2 + 0.035 * zs), (lw - 0.20, 1.02, zz2 + 0.045 * zs), 0.01, 16)
    box("S_door_leaf", "steel", lw - 0.085, 0.93, z - 0.004 * (zs < 0), lw - 0.055, 1.12, z + 0.004 * (zs > 0), bev=0.002)
    cyl("S_door_leaf", "black", (lw - 0.07, 0.96, z), (lw - 0.07, 0.96, z + 0.006 * zs), 0.009, 12)
# closer on the hall side
box("S_door_leaf", "black", 0.08, DH - 0.11, -0.026 - 0.055, 0.36, DH - 0.04, -0.026, bev=0.006, seg=2)
door_objs = finish(c3); lightmap_uv(door_objs); export(door_objs, os.path.join(models, "door_leaf.glb"))

# ---- lamp: round surface-mounted "tablet", origin at the ceiling surface
c4 = bpy.data.collections.new("Lamp"); scn.collection.children.link(c4)
cyl("S_lamp", "plastic", (0, 0, 0), (0, -0.045, 0), 0.19, 48)
cyl("S_lamp", "plastic", (0, -0.045, 0), (0, -0.055, 0), 0.19, 48, r2=0.182)
cyl("S_lamp_diffuser", "diffuser", (0, -0.05, 0), (0, -0.062, 0), 0.165, 48, r2=0.16)
lamp_objs = finish(c4); lightmap_uv(lamp_objs); export(lamp_objs, os.path.join(models, "lamp.glb"))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools", "blender", "floor_template.blend"))
print("TEMPLATE DONE")
