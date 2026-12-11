# Preview of the floor template in Cycles from the target-look camera points.
#   blender -b tools/blender/floor_template.blend -P tools/blender/render_template.py -- <repo> <outdir> [samples]
# The template is built in game coordinates, which mirror the old target scene in Y,
# so the renders are flipped back horizontally to line up with docs/target_look.
import bpy, math, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
ROOT, OUT = argv[0], argv[1]
SAMPLES = int(argv[2]) if len(argv) > 2 else 48
os.makedirs(OUT, exist_ok=True)
FH, SLAB, HALF = 3.3, 0.2, 1.65
scn = bpy.context.scene
storey = bpy.data.collections["Storey"]
lamp = bpy.data.collections["Lamp"]
rail = bpy.data.collections["WallRail"]
door = bpy.data.collections["DoorLeaf"]
for c in (storey, lamp, rail, door):
    scn.collection.children.unlink(c)

def g2b(x, y, z):            # game -> blender
    return Vector((x, -z, y))

def inst(coll, loc, rot=None, scale=None, name="inst"):
    o = bpy.data.objects.new(name, None)
    o.instance_type = "COLLECTION"; o.instance_collection = coll
    m = Matrix.Translation(loc)
    if rot is not None: m = m @ rot
    if scale is not None: m = m @ Matrix.Diagonal(scale).to_4x4()
    o.matrix_world = m
    scn.collection.objects.link(o)
    return o

diff = bpy.data.materials["diffuser"].node_tree.nodes["Principled BSDF"]
for f in range(1, -6, -1):
    base = g2b(0, f * FH, 0)
    inst(storey, base, name=f"storey_{f}")
    for (x, y, z, key) in ((1.4, FH - SLAB, 0.8, "land"), (1.4, FH - HALF - SLAB, 5.65, "mid")):
        p = g2b(x, f * FH + y, z)
        inst(lamp, p, name=f"lamp_{f}_{key}")
        ld = bpy.data.lights.new(f"L_{f}_{key}", "AREA"); ld.shape = "DISK"; ld.size = 0.32
        ld.energy = 38 if f > -3 else 0; ld.color = (0.96, 0.98, 1.0)
        lo = bpy.data.objects.new(ld.name, ld); lo.location = p + Vector((0, 0, -0.07))
        scn.collection.objects.link(lo)
    # wooden wall rails (game: beams along the flights)
    for (a, b) in (((2.75, 0.88, 1.3), (2.75, -HALF + 0.88, 5.2)), ((2.75, 0.68, 1.3), (2.75, -HALF + 0.68, 5.2)),
                   ((0.05, -HALF + 0.88, 5.2), (0.05, -FH + 0.88, 1.3)), ((0.05, -HALF + 0.68, 5.2), (0.05, -FH + 0.68, 1.3))):
        A = g2b(a[0], f * FH + a[1], a[2]); B = g2b(b[0], f * FH + b[1], b[2])
        d = B - A
        # local -Y (blender) of the rail object = game -Z = rail axis
        q = (-d).to_track_quat("Y", "Z").to_matrix().to_4x4()
        inst(rail, (A + B) / 2, q, (1, d.length, 1), name="rail")
    inst(door, g2b(0.3, f * FH, -0.065), name=f"door_{f}")
    # dark hall behind the door
    bpy.ops.mesh.primitive_cube_add(size=1, location=g2b(1.4, f * FH + 1.5, -2.6))
    h = bpy.context.object; h.scale = (5.6, 4.6, 3.0)
    hm = bpy.data.materials.new("hall"); hm.use_nodes = True
    hm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.2, 0.19, 1)
    h.data.materials.append(hm)
    for poly in h.data.polygons: poly.flip() if False else None
    h.modifiers.new("s", "SOLIDIFY").thickness = 0.05

# ----- cameras from target_look (old-scene blender coords) -----
VIEWS = {
    "0006": ((1.2941, 1.2971, 1.6206), ((-0.97982, -0.00384, 0.19984), (0.19985, -0.00352, 0.97982), (-0.00306, 0.99999, 0.00421))),
    "0080": ((2.156, 1.763, 1.5393), ((0.99946, -0.02755, 0.01817), (0.03121, 0.61059, -0.79133), (0.01071, 0.79147, 0.61112))),
    "0176": ((1.4199, 4.9751, -0.294), ((-0.99995, -0.00211, 0.00936), (0.00438, -0.96804, 0.25074), (0.00853, 0.25077, 0.96801))),
    "0262": ((0.6356, 2.484, -1.2239), ((-0.88983, -0.10388, -0.44432), (-0.4562, 0.18185, 0.8711), (-0.00969, 0.97782, -0.20921))),
}
cd = bpy.data.cameras.new("Cam"); cd.lens = 22; cd.sensor_width = 36; cd.clip_start = 0.05
cam = bpy.data.objects.new("Cam", cd); scn.collection.objects.link(cam); scn.camera = cam

r = scn.render
r.engine = "CYCLES"; r.resolution_x = 1280; r.resolution_y = 720
c = scn.cycles
prefs = bpy.context.preferences.addons["cycles"].preferences
for dev in ("OPTIX", "CUDA"):
    try:
        prefs.compute_device_type = dev; prefs.get_devices()
        for d in prefs.devices: d.use = d.type == dev
        c.device = "GPU"; break
    except Exception as e:
        print("no", dev, e)
c.samples = SAMPLES; c.use_denoising = True
c.max_bounces = 6; c.diffuse_bounces = 3; c.glossy_bounces = 3
c.sample_clamp_indirect = 6.0
scn.view_settings.view_transform = "AgX"; scn.view_settings.look = "AgX - Medium High Contrast"
scn.view_settings.exposure = 0.6
scn.world = bpy.data.worlds.new("W"); scn.world.use_nodes = True
scn.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0

for key, (p, m) in VIEWS.items():
    pos = Vector((p[0], -p[1], p[2]))
    col1 = Vector((m[0][1], -m[1][1], m[2][1]))      # up
    col2 = Vector((m[0][2], -m[1][2], m[2][2]))      # back
    z = col2.normalized(); y = (col1 - z * col1.dot(z)).normalized(); x = y.cross(z)
    cam.matrix_world = Matrix.Translation(pos) @ Matrix((x, y, z)).transposed().to_4x4()
    r.filepath = os.path.join(OUT, f"raw_{key}.png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", key)
