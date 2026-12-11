# The Backstairs — test stairwell scene (Blender 4.5, Cycles)
# Run: blender -b -P build_scene.py -- <tex_dir> <out_blend>
import bpy, bmesh, math, random, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
TEX = argv[0]; OUT = argv[1]
random.seed(21)

# ---------------- dimensions (metres) ----------------
W = 2.8            # inner width (x)
FW = 1.25          # flight width
GAP = 0.36         # stair well gap
XA0, XA1 = FW + GAP, W     # flight A (goes down from floor landing) x-range
XB0, XB1 = 0.0, FW         # flight B (goes down from mid landing)
Y_L = 1.6          # floor landing depth
NST = 11           # risers per flight
TR, RI = 0.30, 0.15
Y_M0 = Y_L + TR * NST       # 4.9 mid landing start
Y_M1 = Y_M0 + 1.5           # 6.4 back wall
FH = RI * NST * 2           # 3.3 floor height
SLAB = 0.2
FLOORS = list(range(1, -9, -1))   # +1 .. -8
WT = 0.15                          # wall thickness

scn = bpy.context.scene
for o in list(bpy.data.objects): bpy.data.objects.remove(o)

# ---------------- materials ----------------
def img(path, nonc=False):
    im = bpy.data.images.load(os.path.join(TEX, path), check_existing=True)
    if nonc: im.colorspace_settings.name = "Non-Color"
    return im

def new_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    return m, nt, bsdf

def boxtex(nt, image, scale, nonc=False):
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img(image, nonc)
    t.projection = "BOX"; t.projection_blend = 0.25
    nt.links.new(mp.outputs[0], t.inputs[0])
    return t

def normal(nt, bsdf, image, scale, strength):
    t = boxtex(nt, image, scale, True)
    n = nt.nodes.new("ShaderNodeNormalMap"); n.inputs["Strength"].default_value = strength
    nt.links.new(t.outputs[0], n.inputs["Color"]); nt.links.new(n.outputs[0], bsdf.inputs["Normal"])

def math_node(nt, op, a=None, b=None):
    n = nt.nodes.new("ShaderNodeMath"); n.operation = op
    if a is not None and not hasattr(a, "links"): n.inputs[0].default_value = a
    if b is not None and not hasattr(b, "links"): n.inputs[1].default_value = b
    return n

def mix(nt, fac, a, b, blend="MIX"):
    n = nt.nodes.new("ShaderNodeMix"); n.data_type = "RGBA"; n.blend_type = blend
    for sock, v in ((0, fac), (6, a), (7, b)):
        if isinstance(v, (int, float)): n.inputs[sock].default_value = v
        elif isinstance(v, tuple): n.inputs[sock].default_value = v
        else: nt.links.new(v, n.inputs[sock])
    return n

def ao_dirt(nt, color_out, dist=0.35, amount=0.55):
    return color_out
def _ao_dirt_slow(nt, color_out, dist=0.35, amount=0.55):
    """darken corners with ambient occlusion -> grime"""
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = dist; ao.samples = 8
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25; ramp.color_ramp.elements[0].color = (1 - amount,) * 3 + (1,)
    ramp.color_ramp.elements[1].position = 0.9; ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(ao.outputs["AO"], ramp.inputs[0])
    m = mix(nt, 1.0, color_out, ramp.outputs[0], "MULTIPLY")
    return m.outputs[2]

# wall: olive paint + plaster variation + scratches + grime
M_wall, nt, b = new_mat("Wall_Olive")
pl = boxtex(nt, "plaster_grey_04_diff.jpg", 0.35)
bw = nt.nodes.new("ShaderNodeRGBToBW"); nt.links.new(pl.outputs[0], bw.inputs[0])
var = math_node(nt, "MULTIPLY_ADD"); var.inputs[1].default_value = 0.45; var.inputs[2].default_value = 0.78
nt.links.new(bw.outputs[0], var.inputs[0])
olive = mix(nt, 1.0, (0.105, 0.135, 0.043, 1), (1, 1, 1, 1), "MULTIPLY")
vcol = nt.nodes.new("ShaderNodeCombineColor")
nt.links.new(var.outputs[0], vcol.inputs[0]); nt.links.new(var.outputs[0], vcol.inputs[1]); nt.links.new(var.outputs[0], vcol.inputs[2])
nt.links.new(vcol.outputs[0], olive.inputs[7])
sc = boxtex(nt, "scratches.png", 0.3, True)
scm = math_node(nt, "MULTIPLY", None, 0.45); nt.links.new(sc.outputs[0], scm.inputs[0])
scr = mix(nt, 0.0, olive.outputs[2], (0.42, 0.44, 0.36, 1))
nt.links.new(scm.outputs[0], scr.inputs[0])
nt.links.new(ao_dirt(nt, scr.outputs[2], 0.4, 0.6), b.inputs["Base Color"])
rr = mix(nt, 0.0, (0.82, 0.82, 0.82, 1), (0.55, 0.55, 0.55, 1)); nt.links.new(scm.outputs[0], rr.inputs[0])
nt.links.new(rr.outputs[2], b.inputs["Roughness"])
normal(nt, b, "plaster_grey_04_nor.jpg", 0.35, 0.35)

# white ceiling / slab undersides
M_white, nt, b = new_mat("Plaster_White")
pl = boxtex(nt, "plaster_grey_04_diff.jpg", 0.3)
bw = nt.nodes.new("ShaderNodeRGBToBW"); nt.links.new(pl.outputs[0], bw.inputs[0])
v = math_node(nt, "MULTIPLY_ADD"); v.inputs[1].default_value = 0.15; v.inputs[2].default_value = 0.62
nt.links.new(bw.outputs[0], v.inputs[0])
nt.links.new(ao_dirt(nt, v.outputs[0], 0.3, 0.35), b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.9
normal(nt, b, "plaster_grey_04_nor.jpg", 0.3, 0.25)

# porcelain floor tile (light grey speckled) with grout
def stone_mat(name, grout):
    m, nt, b = new_mat(name)
    t = boxtex(nt, "concrete_floor_01_diff.jpg", 1.3)
    hs = nt.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Saturation"].default_value = 0.1; hs.inputs["Value"].default_value = 2.0
    nt.links.new(t.outputs[0], hs.inputs["Color"])
    calm = mix(nt, 0.6, hs.outputs[0], (0.50, 0.50, 0.49, 1))
    col = calm.outputs[2]
    if grout:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        br = nt.nodes.new("ShaderNodeTexBrick")
        br.offset = 0.0; br.squash = 1.0
        br.inputs["Scale"].default_value = 1.0
        br.inputs["Mortar Size"].default_value = 0.0025
        br.inputs["Brick Width"].default_value = 0.6; br.inputs["Row Height"].default_value = 0.6
        br.inputs["Color1"].default_value = (1, 1, 1, 1); br.inputs["Color2"].default_value = (0.96, 0.96, 0.96, 1)
        br.inputs["Mortar"].default_value = (0.35, 0.35, 0.34, 1)
        nt.links.new(tc.outputs["Object"], br.inputs["Vector"])
        col = mix(nt, 1.0, col, br.outputs["Color"], "MULTIPLY").outputs[2]
    nt.links.new(ao_dirt(nt, col, 0.3, 0.5), b.inputs["Base Color"])
    r = boxtex(nt, "concrete_floor_01_rough.jpg", 0.5, True)
    rm = math_node(nt, "MULTIPLY_ADD"); rm.inputs[1].default_value = 0.35; rm.inputs[2].default_value = 0.22
    nt.links.new(r.outputs[0], rm.inputs[0]); nt.links.new(rm.outputs[0], b.inputs["Roughness"])
    normal(nt, b, "concrete_floor_01_nor.jpg", 0.5, 0.2)
    return m
M_tile = stone_mat("Floor_Tile", True)
M_step = stone_mat("Step_Stone", False)

M_steel, nt, b = new_mat("Steel")
b.inputs["Base Color"].default_value = (0.78, 0.78, 0.8, 1); b.inputs["Metallic"].default_value = 1.0
nz = nt.nodes.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 40
rm = math_node(nt, "MULTIPLY_ADD"); rm.inputs[1].default_value = 0.12; rm.inputs[2].default_value = 0.1
nt.links.new(nz.outputs[0], rm.inputs[0]); nt.links.new(rm.outputs[0], b.inputs["Roughness"])

M_wood, nt, b = new_mat("Wood_Rail")
t = boxtex(nt, "dark_wood_diff.jpg", 1.2)
hs = nt.nodes.new("ShaderNodeHueSaturation"); hs.inputs["Value"].default_value = 1.15
nt.links.new(t.outputs[0], hs.inputs["Color"]); nt.links.new(hs.outputs[0], b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.45; b.inputs["Coat Weight"].default_value = 0.3
normal(nt, b, "dark_wood_nor.jpg", 1.2, 0.4)

M_black, nt, b = new_mat("Black_Paint")
b.inputs["Base Color"].default_value = (0.018, 0.018, 0.02, 1); b.inputs["Roughness"].default_value = 0.55
M_glass, nt, b = new_mat("Glass")
b.inputs["Transmission Weight"].default_value = 1.0; b.inputs["Roughness"].default_value = 0.04
b.inputs["Base Color"].default_value = (0.85, 0.9, 0.88, 1)
M_hall, nt, b = new_mat("Hall_Dark")
b.inputs["Base Color"].default_value = (0.25, 0.25, 0.24, 1); b.inputs["Roughness"].default_value = 0.6
M_lamp_body, nt, b = new_mat("Lamp_Body")
b.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1); b.inputs["Roughness"].default_value = 0.4
M_plastic_white, nt, b = new_mat("Plastic_White")
b.inputs["Base Color"].default_value = (0.75, 0.75, 0.73, 1); b.inputs["Roughness"].default_value = 0.35

def emissive_img(name, image, strength):
    m, nt, b = new_mat(name)
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img(image)
    nt.links.new(t.outputs[0], b.inputs["Base Color"]); nt.links.new(t.outputs[0], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = strength; b.inputs["Roughness"].default_value = 0.3
    return m
M_exit = emissive_img("Exit_Sign", "exit_sign.png", 2.5)

def number_mat(name, image):
    m, nt, b = new_mat(name)
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img(image)
    b.inputs["Base Color"].default_value = (0.85, 0.85, 0.82, 1); b.inputs["Roughness"].default_value = 0.6
    nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
    return m

M_label, nt, b = new_mat("Paint_Label")
t = nt.nodes.new("ShaderNodeTexImage"); t.image = img("paint_label.png")
tc = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ")
nt.links.new(tc.outputs["Generated"], sep.inputs[0])
sx = math_node(nt, "SUBTRACT", None, 0.5); sy = math_node(nt, "SUBTRACT", None, 0.5)
nt.links.new(sep.outputs[0], sx.inputs[0]); nt.links.new(sep.outputs[1], sy.inputs[0])
at = math_node(nt, "ARCTAN2"); nt.links.new(sy.outputs[0], at.inputs[0]); nt.links.new(sx.outputs[0], at.inputs[1])
u = math_node(nt, "MULTIPLY_ADD"); u.inputs[1].default_value = 1 / (2 * math.pi); u.inputs[2].default_value = 0.5
nt.links.new(at.outputs[0], u.inputs[0])
cmb = nt.nodes.new("ShaderNodeCombineXYZ"); nt.links.new(u.outputs[0], cmb.inputs[0]); nt.links.new(sep.outputs[2], cmb.inputs[1])
nt.links.new(cmb.outputs[0], t.inputs[0])
nt.links.new(t.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = 0.35
M_lid, nt, b = new_mat("Bucket_Lid")
b.inputs["Base Color"].default_value = (0.05, 0.17, 0.32, 1); b.inputs["Roughness"].default_value = 0.4
M_barrel_out, nt, b = new_mat("Barrel_Out")
b.inputs["Base Color"].default_value = (0.35, 0.12, 0.05, 1); b.inputs["Roughness"].default_value = 0.5
b.inputs["Metallic"].default_value = 0.4
M_barrel_in, nt, b = new_mat("Barrel_In")
b.inputs["Base Color"].default_value = (0.10, 0.22, 0.40, 1); b.inputs["Roughness"].default_value = 0.6
M_board, nt, b = new_mat("Tile_Board")
t = boxtex(nt, "plaster_grey_04_diff.jpg", 1.0)
hs = nt.nodes.new("ShaderNodeHueSaturation"); hs.inputs["Value"].default_value = 1.5
hs.inputs["Hue"].default_value = 0.52; hs.inputs["Saturation"].default_value = 1.4
nt.links.new(t.outputs[0], hs.inputs["Color"]); nt.links.new(hs.outputs[0], b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.5

def emit_mat(name, color, strength):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = color; b.inputs["Emission Color"].default_value = color
    b.inputs["Emission Strength"].default_value = strength
    return m

# ---------------- geometry helpers ----------------
BM = {}   # key -> (bmesh, material)
def bm_for(key, mat):
    if key not in BM: BM[key] = (bmesh.new(), mat)
    return BM[key][0]

def box(key, mat, x0, x1, y0, y1, z0, z1):
    bm = bm_for(key, mat)
    M = Matrix.Translation(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)) @ Matrix.Diagonal((x1 - x0, y1 - y0, z1 - z0, 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=M)

def prism_yz(key, mat, x0, x1, pts):
    """extrude a convex (y,z) polygon along x"""
    bm = bm_for(key, mat)
    a = [bm.verts.new((x0, y, z)) for y, z in pts]
    c = [bm.verts.new((x1, y, z)) for y, z in pts]
    n = len(pts)
    bm.faces.new(list(reversed(a))); bm.faces.new(c)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], c[j], c[i]))

def cyl(key, mat, p1, p2, r, seg=16, caps=True):
    bm = bm_for(key, mat)
    p1, p2 = Vector(p1), Vector(p2); d = p2 - p1; L = d.length
    rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    M = Matrix.Translation((p1 + p2) / 2) @ rot
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=L, matrix=M, calc_uvs=True)

def beam(key, mat, p1, p2, w, h):
    """rectangular beam between two points (w across in x/y plane, h vertical-ish)"""
    bm = bm_for(key, mat)
    p1, p2 = Vector(p1), Vector(p2); d = p2 - p1
    rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    M = Matrix.Translation((p1 + p2) / 2) @ rot @ Matrix.Diagonal((w, h, d.length, 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=M)

def finish(bevel_keys=()):
    for key, (bm, mat) in BM.items():
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new(key); bm.to_mesh(me); bm.free()
        ob = bpy.data.objects.new(key, me); scn.collection.objects.link(ob)
        me.materials.append(mat)
        for p in me.polygons: p.use_smooth = key.startswith(("steel", "bucket", "barrel", "lamp"))
        if any(key.startswith(k) for k in bevel_keys):
            md = ob.modifiers.new("bev", "BEVEL"); md.width = 0.006; md.segments = 2
            md.limit_method = "ANGLE"; md.harden_normals = False
    BM.clear()

def quad(name, w, h, loc, rot, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata([(-w/2, -h/2, 0), (w/2, -h/2, 0), (w/2, h/2, 0), (-w/2, h/2, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new()
    for i, c in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]): uv.data[i].uv = c
    ob = bpy.data.objects.new(name, me); scn.collection.objects.link(ob)
    ob.location = loc; ob.rotation_euler = [math.radians(a) for a in rot]; me.materials.append(mat)
    return ob

# ---------------- build floors ----------------
lamps = {}   # (floor, 'land'|'mid') -> (light obj, emission node)
num_mats = {"2": number_mat("Num_2", "num_2.png"), "21": number_mat("Num_21", "num_21.png")}

def lamp(floor, kind, x, y, zc):
    body_key = f"lamp_body_{floor}_{kind}"
    cyl(body_key, M_lamp_body, (x, y, zc - 0.055), (x, y, zc), 0.19, 32)
    m = emit_mat(f"Diffuser_{floor}_{kind}", (0.97, 0.98, 1.0, 1), 6.0)
    cyl(f"lamp_diff_{floor}_{kind}", m, (x, y, zc - 0.062), (x, y, zc - 0.054), 0.165, 32)
    ld = bpy.data.lights.new(f"L_{floor}_{kind}", "AREA"); ld.shape = "DISK"; ld.size = 0.32
    ld.energy = 38; ld.color = (0.96, 0.98, 1.0)
    lo = bpy.data.objects.new(f"L_{floor}_{kind}", ld); lo.location = (x, y, zc - 0.07)
    scn.collection.objects.link(lo)
    em = m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"]
    lamps[(floor, kind)] = (ld, em, m)

for f in FLOORS:
    Z = f * FH
    k = f"f{f}"
    # floor landing slab + tile
    box(f"white_{k}", M_white, 0, W, 0, Y_L, Z - SLAB, Z - 0.02)
    box(f"tile_{k}", M_tile, 0, W, 0, Y_L, Z - 0.02, Z)
    # mid landing (belongs to floor f, at Z-FH/2)
    Zm = Z - FH / 2
    box(f"white_{k}", M_white, 0, W, Y_M0, Y_M1, Zm - SLAB, Zm - 0.02)
    box(f"tile_{k}", M_tile, 0, W, Y_M0, Y_M1, Zm - 0.02, Zm)
    # flight A: from floor landing (Z) down to mid landing (Zm), along +y, x in [XA0,XA1]
    for i in range(NST - 1):
        y0 = Y_L + TR * i; ztop = Z - RI * (i + 1)
        prism_yz(f"step_{k}", M_step, XA0, XA1, [(y0, ztop), (y0 + TR, ztop), (y0 + TR, ztop - 0.40), (y0, ztop - 0.25)])
    # sloped slab under flight A
    prism_yz(f"white_{k}", M_white, XA0, XA1, [(Y_L, Z - 0.17), (Y_L, Z - 0.42), (Y_M0, Zm - 0.42), (Y_M0, Zm - 0.17)])
    # flight B: from mid landing (Zm) down to next floor landing (Z-FH), along -y, x in [XB0,XB1]
    for i in range(NST - 1):
        y1 = Y_M0 - TR * i; ztop = Zm - RI * (i + 1)
        prism_yz(f"step_{k}", M_step, XB0, XB1, [(y1 - TR, ztop), (y1, ztop), (y1, ztop - 0.25), (y1 - TR, ztop - 0.40)])
    prism_yz(f"white_{k}", M_white, XB0, XB1, [(Y_L, Z - FH - 0.17), (Y_L, Z - FH - 0.42), (Y_M0, Zm - 0.42), (Y_M0, Zm - 0.17)])

    # ---- steel railing on well side ----
    H_R = 0.95
    def rail_run(x, ya, za, yb, zb, key):
        # posts
        n = 4
        for t in [i / (n - 1) for i in range(n)]:
            y = ya + (yb - ya) * t; z = za + (zb - za) * t
            cyl(key, M_steel, (x, y, z), (x, y, z + H_R), 0.02)
        cyl(key, M_steel, (x, ya, za + H_R), (x, yb, zb + H_R), 0.024)
        for hgt in (0.18, 0.36, 0.54, 0.72):
            cyl(key, M_steel, (x, ya, za + hgt), (x, yb, zb + hgt), 0.008, 10)
    sk = f"steel_{k}"
    rail_run(XA0 + 0.04, Y_L + 0.15, Z - 0.075, Y_M0 - 0.15, Zm + 0.075, sk)
    rail_run(XB1 - 0.04, Y_M0 - 0.15, Zm - 0.075, Y_L + 0.15, Z - FH + 0.075, sk)
    # turn around the well end at the mid landing
    for (xa, xb) in [(XB1 - 0.04, XA0 + 0.04)]:
        yy = Y_M0 + 0.12
        cyl(sk, M_steel, (xa, Y_M0 - 0.15, Zm - 0.075 + H_R), (xa, yy, Zm + H_R), 0.024)
        cyl(sk, M_steel, (xb, Y_M0 - 0.15, Zm + 0.075 + H_R), (xb, yy, Zm + H_R), 0.024)
        cyl(sk, M_steel, (xa, yy, Zm + H_R), (xb, yy, Zm + H_R), 0.024)
        for px in (xa, xb): cyl(sk, M_steel, (px, yy, Zm), (px, yy, Zm + H_R), 0.02)
        for hgt in (0.18, 0.36, 0.54, 0.72): cyl(sk, M_steel, (xa, yy, Zm + hgt), (xb, yy, Zm + hgt), 0.008, 10)
    # turn at floor landing
    yy = Y_L - 0.12
    cyl(sk, M_steel, (XA0 + 0.04, Y_L + 0.15, Z - 0.075 + H_R), (XA0 + 0.04, yy, Z + H_R), 0.024)
    cyl(sk, M_steel, (XB1 - 0.04, Y_L + 0.15, Z + 0.075 + H_R), (XB1 - 0.04, yy, Z + H_R), 0.024)
    cyl(sk, M_steel, (XB1 - 0.04, yy, Z + H_R), (XA0 + 0.04, yy, Z + H_R), 0.024)
    for px in (XB1 - 0.04, XA0 + 0.04): cyl(sk, M_steel, (px, yy, Z), (px, yy, Z + H_R), 0.02)

    # ---- double wooden wall rails ----
    wk = f"wood_{k}"
    for dz in (0.88, 0.68):
        beam(wk, M_wood, (W - 0.05, Y_L - 0.3, Z + dz), (W - 0.05, Y_M0 + 0.3, Zm + dz), 0.045, 0.07)
        beam(wk, M_wood, (0.05, Y_M0 + 0.3, Zm + dz), (0.05, Y_L - 0.3, Z - FH + dz), 0.045, 0.07)

    # ---- front wall (door wall) with door opening, y in [-WT, 0] ----
    DX0, DX1, DH = 0.3, 1.3, 2.15
    box(f"wall_{k}", M_wall, -WT, DX0, -WT, 0, Z, Z + FH)
    box(f"wall_{k}", M_wall, DX1, W + WT, -WT, 0, Z, Z + 2.25)
    box(f"wall_{k}", M_wall, DX0, DX1, -WT, 0, Z + DH, Z + 2.25)
    # black band at top with floor number (like the video)
    box(f"black_{k}", M_black, -WT, W + WT, -WT, 0.0, Z + 2.25, Z + FH - SLAB)
    box(f"black_{k}", M_black, DX0 - 0.06, DX1 + 0.06, -0.01, 0.005, Z, Z + DH + 0.06)   # frame
    # door leaf (closed): black frame + glass
    box(f"black_{k}", M_black, DX0, DX0 + 0.08, -0.09, -0.04, Z, Z + DH)
    box(f"black_{k}", M_black, DX1 - 0.08, DX1, -0.09, -0.04, Z, Z + DH)
    box(f"black_{k}", M_black, DX0, DX1, -0.09, -0.04, Z + DH - 0.08, Z + DH)
    box(f"black_{k}", M_black, DX0, DX1, -0.09, -0.04, Z, Z + 0.25)
    box(f"glass_{k}", M_glass, DX0 + 0.08, DX1 - 0.08, -0.07, -0.06, Z + 0.25, Z + DH - 0.08)
    cyl(f"steel_{k}", M_steel, (DX1 - 0.14, -0.03, Z + 0.95), (DX1 - 0.14, -0.03, Z + 1.35), 0.014)  # handle
    # card reader + LED
    box(f"black_{k}", M_black, DX1 + 0.14, DX1 + 0.22, 0.0, 0.025, Z + 1.15, Z + 1.3)
    led_col = (1.0, 0.05, 0.03, 1) if f == 0 else (0.05, 0.25, 1.0, 1)
    box(f"led_{k}", emit_mat(f"LED_{f}", led_col, 40), DX1 + 0.17, DX1 + 0.19, 0.025, 0.03, Z + 1.27, Z + 1.285)
    # dark hall behind the door
    box(f"hall_{k}", M_hall, -1.0, W + 1.0, -4.0, -3.9, Z, Z + 3.0)
    box(f"hall_{k}", M_hall, -1.0, W + 1.0, -4.0, -WT, Z - 0.05, Z)
    box(f"hall_{k}", M_hall, -1.0, W + 1.0, -4.0, -WT, Z + 3.0, Z + 3.05)
    box(f"hall_{k}", M_hall, -1.1, -1.0, -4.0, -WT, Z, Z + 3.0)
    box(f"hall_{k}", M_hall, W + 1.0, W + 1.1, -4.0, -WT, Z, Z + 3.0)
    hl = bpy.data.lights.new(f"Hall_{f}", "POINT"); hl.energy = 14 if f != 0 else 10; hl.color = (0.8, 0.9, 1.0)
    ho = bpy.data.objects.new(f"Hall_{f}", hl); ho.location = (1.0, -2.5, Z + 2.6); scn.collection.objects.link(ho)

    # floor number on black band
    num = "21" if f == -1 else "2"
    quad(f"num_{k}", 0.62, 0.62, (1.95, 0.004, Z + 2.68), (90, 0, 180), num_mats[num])
    # exit sign on right wall at landing
    quad(f"exit_{k}", 0.34, 0.17, (W - 0.004, 0.9, Z + 1.9), (90, 0, -90), M_exit)

    # ceiling lamps + smoke detectors
    lamp(f, "land", 1.4, 0.8, Z + FH - SLAB)
    lamp(f, "mid", 1.4, 5.65, Zm + FH - SLAB)
    cyl(f"plastic_{k}", M_plastic_white, (0.6, 0.6, Z + FH - SLAB - 0.04), (0.6, 0.6, Z + FH - SLAB), 0.055, 20)
    # cable channel along ceiling edge
    box(f"plastic_{k}", M_plastic_white, 0.0, 0.03, 0.0, Y_M1, Z + FH - SLAB - 0.02, Z + FH - SLAB)

# side + back walls, continuous
ZTOP = max(FLOORS) * FH + FH; ZBOT = min(FLOORS) * FH - FH
box("wall_side", M_wall, -WT, 0, -WT, Y_M1 + WT, ZBOT, ZTOP)
box("wall_side", M_wall, W, W + WT, -WT, Y_M1 + WT, ZBOT, ZTOP)
box("wall_side", M_wall, -WT, W + WT, Y_M1, Y_M1 + WT, ZBOT, ZTOP)
box("wall_side", M_wall, -WT, W + WT, -WT, Y_M1 + WT, ZTOP, ZTOP + 0.2)

# ---------------- props ----------------
def bucket(x, y, z, r=0.15, h=0.3, rot=0.0):
    k = f"bucket_{x:.2f}_{y:.2f}_{z:.2f}"
    cyl(k + "_label", M_label, (x, y, z), (x, y, z + h), r, 40, caps=False)
    cyl(k + "_lid", M_lid, (x, y, z + h), (x, y, z + h + 0.025), r + 0.008, 40)
    cyl(k + "_lid", M_lid, (x, y, z - 0.005), (x, y, z + 0.01), r - 0.005, 40)
# stack near door on floor 0 and in mid landing corners
for (x, y, f) in [(2.55, 0.3, 0), (2.55, 6.15, 0), (0.3, 6.1, -1), (2.5, 0.35, -2), (2.5, 6.1, -3)]:
    Z = f * FH - (FH / 2 if y > 3 else 0)
    n = random.choice([2, 3, 3])
    for i in range(n):
        bucket(x + random.uniform(-0.02, 0.02), y + random.uniform(-0.02, 0.02), Z + i * 0.33)
    bucket(x - 0.33, y + random.uniform(-0.05, 0.05), Z)

# blue-inside barrel on mid landing of floor 0
Zm0 = -FH / 2
cyl("barrel_out", M_barrel_out, (0.35, 6.05, Zm0), (0.35, 6.05, Zm0 + 0.42), 0.2, 40, caps=False)
cyl("barrel_in", M_barrel_in, (0.35, 6.05, Zm0 + 0.01), (0.35, 6.05, Zm0 + 0.415), 0.193, 40, caps=False)
cyl("barrel_in", M_barrel_in, (0.35, 6.05, Zm0 + 0.005), (0.35, 6.05, Zm0 + 0.02), 0.19, 40)
cyl("barrel_rim", M_steel, (0.35, 6.05, Zm0 + 0.41), (0.35, 6.05, Zm0 + 0.425), 0.203, 40, caps=False)
# leaning tile boards
for i, ang in enumerate((0.18, 0.22, 0.26)):
    bm = bm_for("board", M_board)
    M = (Matrix.Translation((W - 0.12 - i * 0.03, 5.4 + i * 0.05, Zm0 + 0.33)) @ Matrix.Rotation(-ang, 4, "Y")
         @ Matrix.Diagonal((0.012, 0.6, 0.6, 1)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=M)
# white plastic corner strips on the floor
for i in range(3):
    bm = bm_for("plastic_strips", M_plastic_white)
    M = (Matrix.Translation((2.2 + i * 0.05, 5.95 - i * 0.12, Zm0 + 0.006)) @ Matrix.Rotation(0.3 + i * 0.4, 4, "Z")
         @ Matrix.Diagonal((0.04, 0.7, 0.012, 1)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=M)

finish(bevel_keys=("step_", "wood_"))

# ---------------- camera path ----------------
cam_d = bpy.data.cameras.new("Cam"); cam_d.lens = 22; cam_d.sensor_width = 36
cam_d.clip_start = 0.05
cam = bpy.data.objects.new("Cam", cam_d); scn.collection.objects.link(cam); scn.camera = cam

E = 1.62
def stairA(y): return -0.5 * (y - Y_L)                       # floor height on flight A (floor 0)
def stairB(y): return -FH / 2 - 0.5 * (Y_M0 - y)             # floor height on flight B
# (frame, position, look target)
KEYS = [
    (1,   (1.30, 1.30, E),                  (0.80, -1.0, 1.60)),
    (34,  (1.26, 1.26, E),                  (0.95, -1.0, 1.45)),
    (62,  (1.55, 1.15, E),                  (2.7, 3.6, 0.2)),
    (84,  (2.12, 1.55, E),                  (2.15, 4.6, -0.7)),
    (165, (2.12, 4.55, stairA(4.55) + E),   (2.0, 6.6, -0.6)),
    (186, (1.95, 5.45, -FH / 2 + E),        (0.9, 6.0, -0.45)),
    (206, (1.43, 5.00, -FH / 2 + 1.36),     (1.43, 1.2, -FH / 2 - 13)),
    (240, (1.43, 4.93, -FH / 2 + 1.30),     (1.43, 0.9, -FH / 2 - 16)),
    (258, (0.75, 5.05, -FH / 2 + E),        (0.62, 2.0, -2.3)),
    (322, (0.62, 2.35, stairB(2.35) + E),   (1.95, 0.0, -FH + 2.66)),
    (360, (0.62, 2.25, stairB(2.25) + E),   (1.95, 0.0, -FH + 2.72)),
]
FRAMES = 360
def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
def sample(fr, idx):
    pts = [Vector(k[idx]) for k in KEYS]; fs = [k[0] for k in KEYS]
    for i in range(len(KEYS) - 1):
        if fs[i] <= fr <= fs[i + 1]:
            t = (fr - fs[i]) / (fs[i + 1] - fs[i]); t = t * t * (3 - 2 * t) * 0.5 + t * 0.5
            p0 = pts[max(i - 1, 0)]; p3 = pts[min(i + 2, len(pts) - 1)]
            return catmull(p0, pts[i], pts[i + 1], p3, t)
    return pts[-1]
prev = None; dist = 0.0
for fr in range(1, FRAMES + 1):
    p = sample(fr, 1); tg = sample(fr, 2)
    if prev is not None: dist += (p - prev).length
    prev = p.copy()
    ph = dist / 0.62 * math.pi            # one step every ~0.62 m of travel
    bob = Vector((0.012 * math.sin(ph), 0, 0.018 * abs(math.sin(ph))))
    sway = Vector((math.sin(fr * 0.05) * 0.01, math.sin(fr * 0.037) * 0.01, math.sin(fr * 0.043) * 0.008))
    cam.location = p + bob
    d = (tg + sway * 6) - cam.location
    q = d.to_track_quat("-Z", "Y")
    e = q.to_euler(); e.y += 0.012 * math.sin(ph * 0.5) + 0.004 * math.sin(fr * 0.11)
    cam.rotation_euler = e
    cam.keyframe_insert("location", frame=fr); cam.keyframe_insert("rotation_euler", frame=fr)

# ---------------- flicker ----------------
def key_lamp(key, fr, v):
    ld, em, m = lamps[key]
    ld.energy = 38 * v; em.default_value = 6.0 * v
    ld.keyframe_insert("energy", frame=fr); em.keyframe_insert("default_value", frame=fr)
def set_const(key):
    ld, em, m = lamps[key]
    for t in (ld, m.node_tree):
        if t.animation_data and t.animation_data.action:
            for fc in t.animation_data.action.fcurves:
                for kp in fc.keyframe_points: kp.interpolation = "CONSTANT"
rng = random.Random(5)
def flicker(key, f0, f1, base=1.0, p_off=0.35):
    fr = f0
    while fr <= f1:
        v = 0.0 if rng.random() < p_off else base * rng.uniform(0.55, 1.05)
        key_lamp(key, fr, v); fr += rng.choice([1, 1, 2, 2, 3, 5, 8])
# defaults: all on
for key in lamps: key_lamp(key, 1, 1.0)
# floor 0 mid lamp: flickers while we look down the well
key_lamp((0, "mid"), 196, 1.0); flicker((0, "mid"), 197, 236, 1.0, 0.3); key_lamp((0, "mid"), 237, 1.0)
# floor -1 landing lamp: motion sensor - off, switches on with warm-up when we reach the mid landing,
# then fails at the end (blackout under the wrong number "21")
key_lamp((-1, "land"), 1, 0.0); key_lamp((-1, "land"), 205, 0.0)
flicker((-1, "land"), 206, 214, 0.9, 0.5); key_lamp((-1, "land"), 215, 1.0)
key_lamp((-1, "land"), 318, 1.0); flicker((-1, "land"), 319, 345, 1.0, 0.55)
key_lamp((-1, "land"), 346, 0.0); key_lamp((-1, "land"), 352, 0.8); key_lamp((-1, "land"), 354, 0.0)
key_lamp((-1, "mid"), 340, 1.0); key_lamp((-1, "mid"), 344, 0.0)
# deep floors: dead and strobing lamps visible down the well
for f in FLOORS:
    if f <= -3:
        for kind in ("land", "mid"):
            r = rng.random()
            if r < 0.35: key_lamp((f, kind), 1, 0.0)
            elif r < 0.6: flicker((f, kind), 1, FRAMES, 0.9, 0.5)
            elif f <= -6: key_lamp((f, kind), 1, 0.45)
for key in lamps: set_const(key)

# ---------------- render settings ----------------
scn.render.engine = "CYCLES"
c = scn.cycles
c.device = "CPU"; c.samples = 20; c.use_adaptive_sampling = True; c.adaptive_threshold = 0.06
c.use_denoising = True; c.denoiser = "OPENIMAGEDENOISE"
c.max_bounces = 4; c.diffuse_bounces = 2; c.glossy_bounces = 2; c.transmission_bounces = 3
c.use_fast_gi = True; c.fast_gi_method = "ADD"
c.sample_clamp_indirect = 4.0; c.caustics_reflective = False; c.caustics_refractive = False
c.use_light_tree = True
scn.render.use_persistent_data = True
scn.render.use_motion_blur = True; scn.render.motion_blur_shutter = 0.5
scn.render.resolution_x = 1280; scn.render.resolution_y = 720; scn.render.resolution_percentage = 100
scn.render.fps = 24; scn.frame_start = 1; scn.frame_end = 300
scn.render.frame_map_old = FRAMES; scn.render.frame_map_new = 300   # retime 360 -> 300 frames (12.5 s)
scn.view_settings.view_transform = "AgX"; scn.view_settings.look = "AgX - Medium High Contrast"
scn.view_settings.exposure = 0.6
scn.world = bpy.data.worlds.new("W"); scn.world.use_nodes = True
scn.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
scn.render.film_transparent = False
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("SAVED", OUT, "objects:", len(bpy.data.objects), "lights:", len(lamps))
