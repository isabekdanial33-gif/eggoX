# Bakes the stairwell lighting of ONE storey (the template) with Cycles, per lamp, and re-exports
# the template GLB with the shared lightmap UV (UV2).
#
#   blender -b tools/blender/floor_template.blend -P tools/blender/bake_lightmaps.py -- <repo> [size] [samples]
#
# Lamps that light a storey's geometry (game coords, storey f):
#   0  L(f)    landing lamp, ceiling above the floor landing
#   1  M(f)    mid-landing lamp
#   2  L(f-1)  landing lamp of the storey below (lights flight B's lower half + slab undersides)
#   3  M(f-1)  mid lamp of the storey below (lights the soffit of flight A from underneath)
# Output (assets/lightmaps/):
#   storey_all.exr   RGB irradiance with every lamp on (includes colour bleeding, bounces)
#   storey_frac.png  RGBA share of each lamp in that irradiance (R=L(f) G=M(f) B=L(f-1) A=M(f-1))
# The game shader: light = all.rgb * dot(frac, lamp_brightness).
import bpy, bmesh, math, sys, os
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
ROOT = os.path.abspath(argv[0])
SIZE = int(argv[1]) if len(argv) > 1 else 2048
SAMPLES = int(argv[2]) if len(argv) > 2 else 512
OUTD = os.path.join(ROOT, "assets", "lightmaps"); os.makedirs(OUTD, exist_ok=True)
TMP = os.path.join(ROOT, "build", "bake"); os.makedirs(TMP, exist_ok=True)
FH, SLAB, HALF = 3.3, 0.2, 1.65
scn = bpy.context.scene

storey = bpy.data.collections["Storey"]
targets = [o for o in storey.objects if o.type == "MESH" and not o.name.startswith("R_")]
others = [o for o in storey.objects if o not in targets]

# ---------------- drop faces nobody can ever see ----------------
# Eye points fill the walkable volume of this storey and its neighbours (the well shows them);
# a face survives if at least one eye on its front side has a clear line to one of its sample points.
from mathutils.bvhtree import BVHTree
def world_tris(objs, offsets):
    verts, polys = [], []
    for o in objs:
        me = o.data
        for off in offsets:
            base = len(verts)
            verts += [o.matrix_world @ v.co + off for v in me.vertices]
            polys += [[base + i for i in p.vertices] for p in me.polygons]
    return BVHTree.FromPolygons(verts, polys, epsilon=0.0)
OFFS = [Vector((0, 0, k * FH)) for k in (-2, -1, 0, 1, 2)]
occluders = [o for o in storey.objects if o.type == "MESH"]
bvh = world_tris(occluders, OFFS)
def walk_y(x, z):
    if z < 1.6: return 0.0
    if z > 4.9: return -HALF
    return -0.5 * (z - 1.6) if x > 1.5 else -HALF - 0.5 * (4.9 - z)
EYES = []
for k in (-1, 0, 1):
    for xi in range(6):
        x = 0.2 + xi * 0.48
        for zi in range(14):
            z = 0.1 + zi * 0.46
            if 1.25 < x < 1.61 and 1.5 < z < 5.0: continue        # the well itself
            for h in (0.25, 1.1, 1.9):
                EYES.append(Vector((x, -z, walk_y(x, z) + h + k * FH)))
    # the hall behind the door: doors open (intro, false entrances), so the door wall is seen from there too
    for xi in range(6):
        for zi in range(4):
            for h in (0.6, 1.6, 2.6):
                EYES.append(Vector((-0.8 + xi * 0.8, 0.6 + zi * 1.1, h + k * FH)))
print("cull eyes", len(EYES))
removed = 0
for o in targets:
    bm = bmesh.new(); bm.from_mesh(o.data)
    kill = []
    for f in bm.faces:
        n = f.normal
        pts = [f.calc_center_median()] + [f.calc_center_median().lerp(v.co, 0.85) for v in f.verts]
        seen = False
        for p0 in pts:
            p = p0 + n * 0.003
            for e in EYES:
                d = p - e
                if d.dot(n) >= 0: continue            # eye behind the face
                L = d.length
                hit = bvh.ray_cast(e, d / L, L - 0.004)
                if hit[0] is None:
                    seen = True; break
            if seen: break
        if not seen and not any(o.data.materials[f.material_index].name == "grout" for _ in (0,)):
            kill.append(f)
    removed += len(kill)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(o.data); bm.free()
print("CULLED faces:", removed)

# ---------------- joint lightmap UV for all baked objects ----------------
bpy.ops.object.select_all(action="DESELECT")
for o in targets:
    o.select_set(True)
    o.data.uv_layers.active = o.data.uv_layers["uv_lm"]
bpy.context.view_layer.objects.active = targets[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.0, scale_to_bounds=False)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=6.0 / SIZE)
bpy.ops.object.mode_set(mode="OBJECT")
area = sum(p.area for o in targets for p in o.data.polygons)
print("LIGHTMAP surfaces m2: %.1f  texels/m: %.1f" % (area, SIZE / math.sqrt(area * 1.6)))

# ---------------- bake scene: storeys +1..-2 around the template ----------------
def g2b(x, y, z): return Vector((x, -z, y))
def dup_coll(coll, offset, name):
    for o in coll.objects:
        if o.type != "MESH": continue
        d = o.copy(); d.name = f"{name}_{o.name}"
        d.matrix_world = Matrix.Translation(offset) @ o.matrix_world
        scn.collection.objects.link(d)
for f in (2, 1, -1, -2):
    dup_coll(storey, Vector((0, 0, f * FH)), f"st{f}")
door = bpy.data.collections["DoorLeaf"]; rail = bpy.data.collections["WallRail"]; lampc = bpy.data.collections["Lamp"]
for c in (storey,):
    pass
for f in (2, 1, 0, -1, -2):
    dup_coll(door, g2b(0.3, f * FH, -0.065), f"door{f}")
    for (x, y, z) in ((1.4, FH - SLAB, 0.8), (1.4, FH - HALF - SLAB, 5.65)):
        dup_coll(lampc, g2b(x, f * FH + y, z), f"lampbody{f}")
# dark hall boxes behind the doors (so light leaking through the glass-less door frame is plausible)
for f in (2, 1, 0, -1, -2):
    bpy.ops.mesh.primitive_cube_add(size=1, location=g2b(1.4, f * FH + 1.5, -2.6))
    h = bpy.context.object; h.scale = (5.6, 4.6, 3.0)
for coll in (door, rail, lampc):
    for o in coll.objects: o.hide_render = True
# diffusers must not glow during the bake (the area lights do the lighting)
bpy.data.materials["diffuser"].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.0

LAMPS = []
LAMP_STOREYS = (0, 0, -1, -1, 1, 1)   # frac1 = L(f) M(f) L(f-1) M(f-1), frac2 = L(f+1) M(f+1)
for (f, x, y, z) in [(f, 1.4, FH - SLAB, 0.8) if i % 2 == 0 else (f, 1.4, FH - HALF - SLAB, 5.65) for i, f in enumerate(LAMP_STOREYS)]:
    ld = bpy.data.lights.new(f"bake_{len(LAMPS)}", "AREA"); ld.shape = "DISK"; ld.size = 0.32
    ld.energy = 38; ld.color = (0.96, 0.98, 1.0)
    lo = bpy.data.objects.new(ld.name, ld); lo.location = g2b(x, f * FH + y, z) + Vector((0, 0, -0.07))
    scn.collection.objects.link(lo); LAMPS.append(lo)
scn.world = bpy.data.worlds.new("W"); scn.world.use_nodes = True
scn.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0

# ---------------- cycles ----------------
scn.render.engine = "CYCLES"
c = scn.cycles
prefs = bpy.context.preferences.addons["cycles"].preferences
for dev in ("OPTIX", "CUDA"):
    try:
        prefs.compute_device_type = dev; prefs.get_devices()
        for d in prefs.devices: d.use = d.type == dev
        c.device = "GPU"; break
    except Exception as e:
        print("no", dev, e)
c.samples = SAMPLES; c.use_denoising = False
c.max_bounces = 6; c.diffuse_bounces = 4; c.glossy_bounces = 2
c.sample_clamp_indirect = 8.0
bk = scn.render.bake
bk.use_pass_direct = True; bk.use_pass_indirect = True; bk.use_pass_color = False
bk.margin = 6; bk.margin_type = "EXTEND"; bk.target = "IMAGE_TEXTURES"

# one bake image shared by every material of the target objects
img = bpy.data.images.new("lm_bake", SIZE, SIZE, float_buffer=True, alpha=False)
mats = {m for o in targets for m in o.data.materials if m}
nodes = {}
for m in mats:
    n = m.node_tree.nodes.new("ShaderNodeTexImage"); n.image = img
    uvn = m.node_tree.nodes.new("ShaderNodeUVMap"); uvn.uv_map = "uv_lm"
    m.node_tree.links.new(uvn.outputs[0], n.inputs[0])
    m.node_tree.nodes.active = n; nodes[m] = n
    # metals bake as black diffuse: treat everything as dielectric for the irradiance bake
    b = m.node_tree.nodes.get("Principled BSDF")
    if b: b.inputs["Metallic"].default_value = 0.0

bpy.ops.object.select_all(action="DESELECT")
for o in targets:
    o.select_set(True)
    o.data.uv_layers.active = o.data.uv_layers["uv_lm"]
bpy.context.view_layer.objects.active = targets[0]

def px(image):
    a = np.empty(SIZE * SIZE * 4, dtype=np.float32); image.pixels.foreach_get(a)
    return a.reshape(SIZE, SIZE, 4)[:, :, :3].copy()

layers = []
for i, lo in enumerate(LAMPS):
    for j, l2 in enumerate(LAMPS): l2.data.energy = 38 if j == i else 0
    img.pixels.foreach_set(np.zeros(SIZE * SIZE * 4, dtype=np.float32))
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, use_clear=False, margin=6)
    a = px(img); layers.append(a)
    print("BAKED lamp", i, "max %.3f mean %.4f" % (a.max(), a.mean()))

# ambient occlusion within 35 cm: where dust and dirt collect (step/riser joints, wall bottoms, corners)
scn.world.light_settings.distance = 0.35
img.pixels.foreach_set(np.zeros(SIZE * SIZE * 4, dtype=np.float32))
bpy.ops.object.bake(type="AO", use_clear=False, margin=6)
ao = px(img)[:, :, 0]
print("BAKED ao mean %.3f" % ao.mean())

# ---------------- denoise-ish + combine ----------------
def blur3(a):
    p = np.pad(a, ((1, 1), (1, 1), (0, 0)), mode="edge")
    return (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + 4 * p[1:-1, 1:-1]) / 8.0
layers = [blur3(a) for a in layers]
total = sum(layers)
lum = lambda a: a[:, :, 0] * 0.2126 + a[:, :, 1] * 0.7152 + a[:, :, 2] * 0.0722
lt = lum(total)
fr = [lum(a) / np.maximum(lt, 1e-6) for a in layers]
z = np.zeros_like(lt)
frac = np.stack(fr[:4], axis=-1)
frac2 = np.stack([fr[4], fr[5], z, z], axis=-1)
frac = np.clip(frac, 0, 1); frac2 = np.clip(frac2, 0, 1)

np.save(os.path.join(TMP, "total.npy"), total.astype(np.float32))
np.save(os.path.join(TMP, "frac.npy"), frac.astype(np.float32))
np.save(os.path.join(TMP, "frac2.npy"), frac2.astype(np.float32))
np.save(os.path.join(TMP, "ao.npy"), blur3(ao[:, :, None])[:, :, 0].astype(np.float32))
print("SAVED npy -> run tools/blender/write_lightmaps.py")

# ---------------- re-export the template with the shared UV2 ----------------
for m, n in nodes.items(): m.node_tree.nodes.remove(n)
bpy.ops.object.select_all(action="DESELECT")
exp = [o for o in storey.objects if o.type == "MESH"]
for o in exp:
    o.select_set(True)
    o.data.uv_layers["uv_main"].active_render = True
bpy.context.view_layer.objects.active = exp[0]
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets", "models", "floor_template.glb"), use_selection=True,
                          export_format="GLB", export_yup=True, export_apply=True, export_materials="EXPORT",
                          export_image_format="NONE", export_texcoords=True, export_normals=True)
print("BAKE DONE")
