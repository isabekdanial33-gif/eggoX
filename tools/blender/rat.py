"""Rigs and animates the Poly Haven "street_rat" scan (CC0) for the game.
blender -b -P tools/blender/rat.py -- <repo> [preview_dir]
-> assets/models/creatures/rat.glb with animations "run" (gallop, 10 frames) and "idle" (sniffing, 60 frames).
The scan comes with the head towards -Y, feet on z = 0; it is scaled to a real rat (~20 cm body + tail).
Skinning: weights by distance to the bones (the scan is too dense / not watertight for heat weights)."""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0] if argv else ".")
PREVIEW = argv[1] if len(argv) > 1 else ""
SCALE = 2.5
FPS = 30

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.render.fps = FPS
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets/models/ph/street_rat/street_rat.gltf"))
rat = [o for o in scn.objects if o.type == "MESH"][0]
rat.name = "rat"
rat.scale = (SCALE, SCALE, SCALE)
bpy.context.view_layer.objects.active = rat
rat.select_set(True)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
co = np.array([v.co[:] for v in rat.data.vertices])
S = SCALE

def P(x, y, z):  # positions measured on the unscaled scan
    return Vector((x * S, y * S, z * S))

# feet: the lowest vertices, split into front/back and left/right
low = co[co[:, 2] < 0.004 * S]
feet = {}
for name, ysel, xs in [("front.L", low[:, 1] < -0.004 * S, 1), ("front.R", low[:, 1] < -0.004 * S, -1),
                       ("back.L", low[:, 1] >= -0.004 * S, 1), ("back.R", low[:, 1] >= -0.004 * S, -1)]:
    sel = low[ysel & (np.sign(low[:, 0]) == xs)]
    sel = sel[sel[:, 1] < 0.035 * S]          # not the tail tip
    feet[name] = Vector(sel.mean(0)) if len(sel) else P(0.007 * xs, -0.02 if "front" in name else 0.015, 0.0)
    print("foot", name, tuple(round(v, 4) for v in feet[name]), len(sel))

# ---------------- armature
arm_data = bpy.data.armatures.new("rat_rig")
arm = bpy.data.objects.new("rat_rig", arm_data)
scn.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones
def bone(name, h, t, parent=None, connect=False):
    b = eb.new(name)
    b.head = h; b.tail = t; b.roll = 0.0
    if parent:
        b.parent = eb[parent]; b.use_connect = connect
    return b
bone("root", P(0, 0.01, 0.0), P(0, -0.01, 0.0))
bone("pelvis", P(0, 0.036, 0.017), P(0, 0.014, 0.019), "root")
bone("spine", P(0, 0.014, 0.019), P(0, -0.006, 0.018), "pelvis", True)
bone("chest", P(0, -0.006, 0.018), P(0, -0.021, 0.016), "spine", True)
bone("head", P(0, -0.021, 0.016), P(0, -0.041, 0.009), "chest", True)
tail_pts = [P(0, 0.036 + i * 0.0142, 0.014 - i * 0.0027) for i in range(6)]
prev = "pelvis"
for i in range(5):
    bone("tail%d" % i, tail_pts[i], tail_pts[i + 1], prev, i > 0)
    prev = "tail%d" % i
for name, f in feet.items():
    top = Vector((f.x * 0.8, f.y + (0.002 if "front" in name else -0.004) * S, 0.012 * S))
    bone("leg." + name, top, Vector((f.x, f.y, 0.0005)), "chest" if "front" in name else "pelvis")
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------- weights: distance to bone segments, legs only for the lower body near each foot
names = [b.name for b in arm_data.bones if b.name != "root"]
segs = {b.name: (np.array(b.head_local[:]), np.array(b.tail_local[:])) for b in arm_data.bones}
def seg_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-12), 0.0, 1.0)
    return np.linalg.norm(p - (a + np.outer(t, ab)), axis=1)
D = np.stack([seg_dist(co, *segs[n]) for n in names], axis=1)
for j, n in enumerate(names):
    if n.startswith("leg."):
        f = feet[n[4:]]
        horiz = np.hypot(co[:, 0] - f.x, co[:, 1] - f.y)
        far = (co[:, 2] > 0.013 * S) | (horiz > 0.011 * S)
        D[far, j] = 1e3
    if n.startswith("tail"):
        D[co[:, 1] < 0.03 * S, j] = 1e3            # the tail does not pull the body
W = 1.0 / (D ** 4 + 1e-14)
# a leg only drives the lower body, fading out from the paw (full) to 1.1 cm up (none)
for j, n in enumerate(names):
    if n.startswith("leg."):
        W[:, j] *= np.clip((0.011 * S - co[:, 2]) / (0.008 * S), 0.0, 1.0) ** 1.5
top3 = np.argsort(-W, axis=1)[:, :3]
for n in names:
    rat.vertex_groups.new(name=n)
for i in range(len(co)):
    ws = W[i, top3[i]]
    ws = ws / ws.sum()
    for k in range(3):
        if ws[k] > 0.02:
            rat.vertex_groups[names[top3[i, k]]].add([i], float(ws[k]), "REPLACE")
mod = rat.modifiers.new("rig", "ARMATURE")
mod.object = arm
rat.parent = arm

# ---------------- animation
pb = arm.pose.bones
for b in pb:
    b.rotation_mode = "XYZ"
def key(frame, **rots):
    for n, v in rots.items():
        b = pb[n]
        b.rotation_euler = v
        b.keyframe_insert("rotation_euler", frame=frame)

def make_action(name, length, pose_fn):
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    for fr in range(length + 1):
        pose_fn(fr / length, fr + 1)
    for b in pb:
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    return act

def run_pose(t, fr):
    w = 2 * math.pi * t
    flex = math.sin(w)
    key(fr,
        pelvis=(0.14 * flex, 0, 0), spine=(-0.08 * flex, 0, 0), chest=(-0.09 * flex, 0, 0), head=(0.08 * flex, 0, 0),
        **{"leg.front.L": (0.42 * math.sin(w + 0.0), 0, 0), "leg.front.R": (0.42 * math.sin(w + 0.35), 0, 0),
           "leg.back.L": (0.5 * math.sin(w + math.pi), 0, 0), "leg.back.R": (0.5 * math.sin(w + math.pi + 0.35), 0, 0)},
        **{"tail%d" % i: (0.05 * math.sin(w - i * 0.7), 0, 0.14 * math.sin(w * 0.5 - i * 0.9)) for i in range(5)})
    pb["root"].location = (0, 0, 0.004 * S * abs(math.sin(w)))
    pb["root"].keyframe_insert("location", frame=fr)

def idle_pose(t, fr):
    w = 2 * math.pi * t
    # sniffing: quick small head twitches over a slow look around, slow breathing, lazy tail
    sniff = 0.06 * math.sin(w * 9) * (0.5 + 0.5 * math.sin(w * 2))
    key(fr,
        head=(0.1 * math.sin(w) + sniff, 0, 0.25 * math.sin(w + 0.6)),
        chest=(0.03 * math.sin(w * 2), 0, 0.08 * math.sin(w + 0.3)),
        spine=(0.02 * math.sin(w * 2 + 1.0), 0, 0), pelvis=(0, 0, 0),
        **{"tail%d" % i: (0.02 * math.sin(w - i), 0, 0.18 * math.sin(w - i * 0.6)) for i in range(5)},
        **{"leg." + n: (0, 0, 0) for n in feet})
    pb["root"].location = (0, 0, 0)
    pb["root"].keyframe_insert("location", frame=fr)

acts = [make_action("run", 10, run_pose), make_action("idle", 60, idle_pose)]
arm.animation_data.action = None
for a in acts:
    tr = arm.animation_data.nla_tracks.new()
    tr.name = a.name
    st = tr.strips.new(a.name, 1, a)
    st.name = a.name
    tr.mute = False

if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scn.collection.objects.link(cam); scn.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 0.42
    cam.location = (0.6, 0.08, 0.06); cam.rotation_euler = (math.radians(90), 0, math.radians(90))
    scn.render.engine = "BLENDER_WORKBENCH"; scn.render.resolution_x = 640; scn.render.resolution_y = 320
    scn.display.shading.color_type = "TEXTURE"
    arm.animation_data.action = acts[0]
    for fr in (1, 3, 6, 8):
        scn.frame_set(fr)
        scn.render.filepath = os.path.join(PREVIEW, "run_%02d.png" % fr)
        bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None

out = os.path.join(ROOT, "assets/models/creatures/rat.glb")
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
rat.select_set(True); arm.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB", export_yup=True,
                          export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True,
                          export_image_format="JPEG", export_jpeg_quality=88)
print("EXPORTED", out)
