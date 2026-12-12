# The jacket hanging over the stair rail (anomaly "jacket_on_rail" and the intro pickup).
# A cloth simulation drapes a flat jacket pattern over the rail tube, then the result is frozen and exported.
#   blender -b -P tools/blender/jacket.py -- <repo>
# Game coordinates (Y up). Origin = rail axis; the rail runs along X. Material "jacket" -> src/world/mats.gd.
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0]) if argv else os.getcwd()
OUT = os.path.join(ROOT, "assets", "models", "props"); os.makedirs(OUT, exist_ok=True)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
sc = bpy.context.scene
RAIL_R = 0.025

def link(ob):
    sc.collection.objects.link(ob)
    return ob

# --- the railing around the hanging spot, as collision tubes (copied from floor_template.py: landing segment
#     xa..xb at the rail axis, posts at both ends, side rails turning into the flights, 4 bars underneath).
#     Game coords (x, y, z) -> Blender (x, -z, y). Origin = middle of the landing segment, at the handrail axis.
HALFX = 0.22
def g2b(p): return Vector((p[0], -p[2], p[1]))
COLS = []
def tube_col(a, b, r):
    a, b = g2b(a), g2b(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.rotation_mode = "QUATERNION"; o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    o.modifiers.new("col", "COLLISION"); o.collision.thickness_outer = 0.004; o.collision.cloth_friction = 40.0
    COLS.append(o)
def rail_path(h):       # h = height above the landing floor; the handrail itself is h = RAIL_H (y = 0 here)
    y = h - 0.95
    return [(-HALFX, y + 0.075 + 0.5 * 0.6, 0.87), (-HALFX, y + 0.075, 0.27), (-HALFX, y, 0.0),
            (HALFX, y, 0.0), (HALFX, y - 0.075, 0.27), (HALFX, y - 0.075 - 0.5 * 0.6, 0.87)]
for h, r in ((0.95, RAIL_R), (0.74, 0.0085), (0.56, 0.0085), (0.38, 0.0085), (0.2, 0.0085)):
    pts = rail_path(h)
    for a, b in zip(pts, pts[1:]): tube_col(a, b, r)
for x in (-HALFX, HALFX): tube_col((x, -0.95, 0.0), (x, 0.0, 0.0), 0.02)

# --- flat jacket pattern (front view, sleeves spread) cut from ONE grid, so every part is stitched together.
#     The rail crosses it at the waist: shoulders + sleeves fall to one side, the hem to the other.
STEP = 0.02
HEM, SHO, COL = 0.0, 0.70, 0.78      # pattern Y: hem, shoulder line, top of the collar
BW, SLV, SWD = 0.29, 0.62, 0.17      # half body width, sleeve length, sleeve width
RAIL_Y = 0.40
def inside(x, y):
    if abs(x) <= BW and HEM <= y <= SHO: return True                         # body
    if BW <= abs(x) <= BW + SLV and SHO - SWD - (abs(x) - BW) * 0.12 <= y <= SHO - (abs(x) - BW) * 0.10: return True   # sleeves, slightly down-angled
    if abs(x) <= 0.11 and SHO <= y <= COL: return True                       # collar
    return False
bm = bmesh.new()
NX = round(2 * (BW + SLV) / STEP); NY = round((COL - HEM) / STEP)
vid = {}
def V(i, j):
    if (i, j) not in vid:
        vid[(i, j)] = bm.verts.new((-(BW + SLV) + i * STEP, HEM + j * STEP - RAIL_Y, 0))
    return vid[(i, j)]
for i in range(NX):
    for j in range(NY):
        cx = -(BW + SLV) + (i + 0.5) * STEP; cy = HEM + (j + 0.5) * STEP
        if inside(cx, cy):
            bm.faces.new((V(i, j), V(i + 1, j), V(i + 1, j + 1), V(i, j + 1)))
me = bpy.data.meshes.new("jacket_flat"); bm.to_mesh(me); bm.free()
pat = [(v.co.x, v.co.y + RAIL_Y) for v in me.vertices]    # pattern coords, kept for quilting after the sim
cloth = link(bpy.data.objects.new("jacket", me))
cloth.location = (0.02, 0.0, RAIL_R + 0.008)
cloth.rotation_euler = (0, 0, math.radians(3))
pin = cloth.vertex_groups.new(name="pin")
pin.add([k for k, (x, y) in enumerate(pat) if abs(y - RAIL_Y) < 0.025 and abs(x) < BW - 0.01], 1.0, "REPLACE")
cm = cloth.modifiers.new("cloth", "CLOTH")
s = cm.settings
s.quality = 12
s.mass = 0.08
s.tension_stiffness = 40; s.compression_stiffness = 40; s.shear_stiffness = 10
s.bending_stiffness = 0.15                   # thick padded fabric
s.air_damping = 2.0
s.vertex_group_mass = "pin"
cm.collision_settings.distance_min = 0.006
cm.collision_settings.use_self_collision = True
cm.collision_settings.self_distance_min = 0.004
cm.point_cache.frame_start = 1; cm.point_cache.frame_end = 120
for f in range(1, 121):
    sc.frame_set(f)

# freeze the draped shape
dg = bpy.context.evaluated_depsgraph_get()
ev = cloth.evaluated_get(dg)
frozen = bpy.data.meshes.new_from_object(ev)
frozen.transform(cloth.matrix_world)
jo = link(bpy.data.objects.new("jacket_rail", frozen))
bpy.data.objects.remove(cloth)
bpy.context.view_layer.objects.active = jo; jo.select_set(True)
# puffer quilting: thickness varies across horizontal channels 9 cm apart (sleeves too); thinner at seams/edges
qg = jo.vertex_groups.new(name="puff")
for k, (x, y) in enumerate(pat):
    ch = abs(math.sin(math.pi * y / 0.09)) ** 0.6
    if abs(x) > BW: ch = 0.35 if abs(x) < BW + SLV - 0.06 else 0.1   # sleeves: thin, cuffs thinner
    if y > SHO: ch = 0.5
    qg.add([k], 0.25 + 0.75 * ch, "REPLACE")
sol = jo.modifiers.new("thick", "SOLIDIFY"); sol.thickness = 0.045; sol.offset = 0.0
sol.vertex_group = "puff"; sol.thickness_vertex_group = 0.25
sub = jo.modifiers.new("smooth", "SUBSURF"); sub.levels = 1; sub.render_levels = 1
for p in jo.data.polygons: p.use_smooth = True
mt = bpy.data.materials.new("jacket"); jo.data.materials.append(mt)
bpy.ops.object.modifier_apply(modifier="thick"); bpy.ops.object.modifier_apply(modifier="smooth")
zs = [v.co.z for v in jo.data.vertices]
print("JACKET verts", len(jo.data.vertices), "drop z", round(min(zs), 3), "top z", round(max(zs), 3))
PREV = argv[1] if len(argv) > 1 else ""
if PREV:   # quick look render (background, no window)
    for loc, rot, nm in [((0.9, 1.3, 0.15), (math.radians(92), 0, math.radians(145)), "a"), ((0.9, -1.4, 0.0), (math.radians(92), 0, math.radians(32)), "b"), ((0.0, 0.0, 1.8), (0, 0, 0), "top")]:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); link(cam)
        cam.location = loc; cam.rotation_euler = rot; cam.data.lens = 30
        sc.camera = cam
        sc.render.engine = "BLENDER_WORKBENCH"; sc.render.resolution_x = 900; sc.render.resolution_y = 900
        sc.display.shading.light = "STUDIO"; sc.display.shading.show_cavity = True
        sc.render.filepath = os.path.join(PREV, "jacket_" + nm + ".png"); bpy.ops.render.render(write_still=True)
    bpy.ops.object.select_all(action="DESELECT"); jo.select_set(True); bpy.context.view_layer.objects.active = jo
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "jacket_rail.glb"), use_selection=True, export_format="GLB",
                          export_yup=True, export_apply=True, export_materials="EXPORT", export_image_format="NONE")
print("PROP jacket_rail")
