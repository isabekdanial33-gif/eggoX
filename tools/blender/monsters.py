"""Monsters for The Backstairs, built from MakeHuman (MPFB2, CC0 base mesh and system assets) and
animated here with keyframes on the MPFB "game_engine" rig.
blender -b -P tools/blender/monsters.py -- <repo> <which|all> [preview_dir]
  painter    «Маляр»: a gaunt old man in a work suit spattered with paint, face whitewashed over
  flickerer  «Мерцатель»: too tall, too thin, grey skin, limbs a little too long
  crawler    «Ползун»: emaciated, bald, drags itself on its hands
-> assets/models/creatures/<which>.glb with animations idle / walk / run / attack / hurt / death
   (crawler: idle / walk(crawl) / run / attack / hurt / death as well)
Needs the MPFB2 extension and the MakeHuman system assets pack in its user data folder."""
import bpy, sys, os, math, random
import numpy as np
from mathutils import Vector, Euler, Matrix, Quaternion

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0] if argv else ".")
WHICH = argv[1] if len(argv) > 1 else "all"
PREVIEW = argv[2] if len(argv) > 2 else ""
FPS = 30

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService
from bl_ext.user_default.mpfb.services.locationservice import LocationService

USER = LocationService.get_user_data()
def ud(*p):
    return os.path.join(USER, *p)

def clean():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS

def target(basemesh, name, w):
    path = TargetService.target_full_path(name)
    if path is None:
        print("NO TARGET", name)
        return
    TargetService.load_target(basemesh, path, weight=w, name=name)

def human(macro, targets):
    m = TargetService.get_default_macro_info_dict()
    for k, v in macro.items():
        if k == "race":
            m["race"].update(v)
        else:
            m[k] = v
    bm = HumanService.create_human(macro_detail_dict=m, scale=0.1)
    for n, w in targets.items():
        target(bm, n, w)
    return bm

def dress(bm, skin, clothes, eyes="low-poly"):
    HumanService.set_character_skin(ud("skins", skin, skin + ".mhmat"), bm, skin_type="GAMEENGINE")
    out = []
    if eyes:
        out.append(HumanService.add_mhclo_asset(ud("eyes", eyes, eyes + ".mhclo"), bm, asset_type="Eyes", subdiv_levels=0, material_type="GAMEENGINE"))
    for c in clothes:
        out.append(HumanService.add_mhclo_asset(ud("clothes", c, c + ".mhclo"), bm, asset_type="Clothes", subdiv_levels=0, material_type="GAMEENGINE"))
    return out

def finish_mesh(bm):
    """Targets -> mesh, helpers removed (Mask modifier applied)."""
    bpy.context.view_layer.objects.active = bm
    TargetService.bake_targets(bm)
    for mod in list(bm.modifiers):
        if mod.type == "MASK":
            bpy.ops.object.select_all(action="DESELECT")
            bm.select_set(True)
            bpy.context.view_layer.objects.active = bm
            bpy.ops.object.modifier_apply(modifier=mod.name)

def find_rig():
    for o in bpy.context.scene.objects:
        if o.type == "ARMATURE":
            return o
    return None

def preview(name, rig, frames=None, cam_dist=3.2, height=1.0):
    if not PREVIEW:
        return
    os.makedirs(PREVIEW, exist_ok=True)
    scn = bpy.context.scene
    cam = bpy.data.objects.get("pcam")
    if cam is None:
        cam = bpy.data.objects.new("pcam", bpy.data.cameras.new("pcam"))
        scn.collection.objects.link(cam)
        sun = bpy.data.objects.new("psun", bpy.data.lights.new("psun", "SUN"))
        sun.data.energy = 3.0
        sun.rotation_euler = (math.radians(50), 0, math.radians(30))
        scn.collection.objects.link(sun)
        bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0))
        fl = bpy.context.active_object
        fl.name = "pfloor"
        fm = bpy.data.materials.new("pfloor")
        fm.diffuse_color = (0.25, 0.25, 0.25, 1)
        fl.data.materials.append(fm)
    scn.camera = cam
    cam.data.lens = 50
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 900
    scn.render.resolution_y = 900
    scn.world = bpy.data.worlds.new("w")
    scn.world.color = (0.05, 0.05, 0.05)
    for f, view in (frames or [(1, "front")]):
        scn.frame_set(f)
        if view == "front":
            cam.location = (0, -cam_dist, height)
            cam.rotation_euler = (math.radians(90), 0, 0)
        elif view == "side":
            cam.location = (cam_dist, 0, height)
            cam.rotation_euler = (math.radians(90), 0, math.radians(90))
        else:
            cam.location = (cam_dist * 0.7, -cam_dist * 0.7, height + 0.3)
            cam.rotation_euler = (math.radians(84), 0, math.radians(45))
        scn.render.filepath = os.path.join(PREVIEW, "%s_%s_%03d.png" % (name, view, f))
        bpy.ops.render.render(write_still=True)

def export(name, rig):
    out = os.path.join(ROOT, "assets/models/creatures/%s.glb" % name)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for c in rig.children_recursive:
        c.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_skins=True, export_image_format="JPEG", export_jpeg_quality=85,
                              export_morph=False)
    fix_glb_jpegs(out)
    print("EXPORTED", out, os.path.getsize(out) // 1024, "KB")

def _strip_jpeg(b):
    """Drop APP1/APP2/COM segments: Godot's libjpeg-turbo loader rejects Blender's (OIIO) comment blocks."""
    if b[:2] != b"\xff\xd8":
        return b
    out = bytearray(b[:2])
    i = 2
    while i + 4 <= len(b):
        m = b[i + 1]
        if m == 0xDA:
            out += b[i:]
            return bytes(out)
        ln = int.from_bytes(b[i + 2:i + 4], "big")
        if m not in (0xE1, 0xE2, 0xFE):
            out += b[i:i + 2 + ln]
        i += 2 + ln
    return b

def fix_glb_jpegs(path):
    import json, struct
    d = open(path, "rb").read()
    jl = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + jl])
    bl = struct.unpack("<I", d[20 + jl:24 + jl])[0]
    old = d[28 + jl:28 + jl + bl]
    img_views = {im["bufferView"] for im in j.get("images", []) if "bufferView" in im and im.get("mimeType") == "image/jpeg"}
    order = sorted(range(len(j["bufferViews"])), key=lambda k: j["bufferViews"][k].get("byteOffset", 0))
    new = bytearray()
    for k in order:
        bv = j["bufferViews"][k]
        o = bv.get("byteOffset", 0)
        data = old[o:o + bv["byteLength"]]
        if k in img_views:
            data = _strip_jpeg(data)
        while len(new) % 4:
            new += b"\0"
        bv["byteOffset"] = len(new)
        bv["byteLength"] = len(data)
        new += data
    while len(new) % 4:
        new += b"\0"
    j["buffers"][0]["byteLength"] = len(new)
    js = json.dumps(j, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(new)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack("<II", len(new), 0x004E4942)); f.write(new)


# ---------------------------------------------------------------- textures
def _img_np(img):
    a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)

def _smooth_noise(h, w, cells, rng):
    small = rng.random((cells + 1, cells + 1)).astype(np.float32)
    ys = np.linspace(0, cells, h, dtype=np.float32)
    xs = np.linspace(0, cells, w, dtype=np.float32)
    y0 = np.floor(ys).astype(int).clip(0, cells - 1); x0 = np.floor(xs).astype(int).clip(0, cells - 1)
    fy = (ys - y0)[:, None]; fx = (xs - x0)[None, :]
    fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
    a = small[y0][:, x0]; b = small[y0][:, x0 + 1]; c = small[y0 + 1][:, x0]; d = small[y0 + 1][:, x0 + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

def retint(obj, name, fn, seed=1, size=1024):
    """Replace every image texture of obj's materials with fn(rgba ndarray) -> rgba: opaque, size x size,
    so it goes out as a JPEG and the game material stays opaque (casts shadows, no sorting trouble)."""
    done = {}
    tmp = os.path.join(bpy.app.tempdir or os.environ.get("TEMP", "."), "bs_monsters")
    os.makedirs(tmp, exist_ok=True)
    for ms in obj.material_slots:
        if not (ms.material and ms.material.node_tree):
            continue
        for nd in ms.material.node_tree.nodes:
            if nd.type != "TEX_IMAGE" or nd.image is None:
                continue
            if "normal" in nd.image.name.lower() or "normal" in (nd.label or "").lower() or \
                    any(l.to_node.type == "NORMAL_MAP" for l in nd.outputs["Color"].links):
                continue                       # relief, not colour: leave it alone
            src = nd.image
            if src.name not in done:
                px = _img_np(src)
                out = fn(px, np.random.default_rng(seed))
                out = out.copy()
                out[..., 3] = 1.0
                img = bpy.data.images.new("%s_%s" % (name, src.name), src.size[0], src.size[1], alpha=False)
                img.pixels.foreach_set(np.ascontiguousarray(out, dtype=np.float32).ravel())
                if src.size[0] > size:
                    img.scale(size, size)
                img.filepath_raw = os.path.join(tmp, "%s_%s.png" % (name, os.path.splitext(src.name)[0]))
                img.file_format = "PNG"
                img.save()
                done[src.name] = img
            nd.image = done[src.name]
        for nd in ms.material.node_tree.nodes:
            if nd.type == "BSDF_PRINCIPLED":
                for l in list(nd.inputs["Alpha"].links):
                    ms.material.node_tree.links.remove(l)
                nd.inputs["Alpha"].default_value = 1.0
        ms.material.blend_method = "OPAQUE" if hasattr(ms.material, "blend_method") else None

def _blob_noise(h, w, sigma, rng, res=256):
    """Soft organic blotches: blurred white noise (Gaussian in Fourier space), upsampled, 0..1."""
    n = rng.random((res, res)).astype(np.float32)
    fy = np.fft.fftfreq(res)[:, None]
    fx = np.fft.rfftfreq(res)[None, :]
    k = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    n = np.fft.irfft2(np.fft.rfft2(n) * k, s=(res, res)).astype(np.float32)
    n = (n - n.min()) / max(1e-6, float(n.max() - n.min()))
    ys = np.linspace(0, res - 1, h, dtype=np.float32)
    xs = np.linspace(0, res - 1, w, dtype=np.float32)
    y0 = np.floor(ys).astype(int).clip(0, res - 2); x0 = np.floor(xs).astype(int).clip(0, res - 2)
    fy2 = (ys - y0)[:, None]; fx2 = (xs - x0)[None, :]
    a = n[y0][:, x0]; b = n[y0][:, x0 + 1]; c = n[y0 + 1][:, x0]; d = n[y0 + 1][:, x0 + 1]
    return (a * (1 - fx2) + b * fx2) * (1 - fy2) + (c * (1 - fx2) + d * fx2) * fy2

def corpse_skin(px, rng, tint=(0.74, 0.78, 0.76), desat=0.78, dark=0.8, grime=0.35):
    rgb = px[..., :3]
    lum = (rgb * np.array([0.3, 0.59, 0.11], dtype=np.float32)).sum(-1, keepdims=True)
    out = (rgb * (1 - desat) + lum * desat) * np.array(tint, dtype=np.float32) * dark
    h, w = px.shape[:2]
    n = _blob_noise(h, w, 9.0, rng) * 0.65 + _blob_noise(h, w, 2.5, rng) * 0.35
    blot = np.clip((n - 0.5) * 2.4, 0, 1)[..., None]
    out = out * (1 - grime * blot) + np.array([0.09, 0.07, 0.06], dtype=np.float32) * grime * blot * 0.5
    px = px.copy()
    px[..., :3] = np.clip(out, 0, 1)
    return px

def cloudy_eyes(px, rng):
    px = px.copy()
    rgb = px[..., :3]
    lum = (rgb * np.array([0.3, 0.59, 0.11], dtype=np.float32)).sum(-1, keepdims=True)
    px[..., :3] = np.clip(lum * 0.35 + 0.55, 0, 1) * np.array([0.92, 0.93, 0.88], dtype=np.float32)
    return px

# ---------------------------------------------------------------- posing by directions
def upd():
    bpy.context.view_layer.update()

def reset_pose(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)

def aim(pb, d, twist=0.0):
    """Turn a posed bone (about its head) so it points along d (armature space)."""
    d = Vector(d).normalized()
    m = pb.matrix.copy()
    y = m.to_3x3().col[1].normalized()
    q = y.rotation_difference(d)
    if twist:
        q = Quaternion(d, twist) @ q
    head = m.translation.copy()
    pb.matrix = Matrix.Translation(head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-head) @ m
    upd()

def place_root(rig, offset, yaw=0.0):
    pb = rig.pose.bones["Root"]
    rest = rig.data.bones["Root"].matrix_local
    pb.matrix = Matrix.Translation(Vector(offset)) @ Matrix.Rotation(yaw, 4, "Z") @ rest
    upd()

def two_bone(rig, upper, lower, target, pole):
    """Aim upper/lower so lower's tail reaches target; the joint bends towards pole."""
    pu = rig.pose.bones[upper]
    pl = rig.pose.bones[lower]
    S = pu.head.copy()
    T = Vector(target)
    L1 = pu.length
    L2 = pl.length
    v = T - S
    d = min(v.length, (L1 + L2) * 0.999)
    u = v.normalized()
    ca = (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d)
    al = math.acos(max(-1.0, min(1.0, ca)))
    pv = Vector(pole) - u * Vector(pole).dot(u)
    if pv.length < 1e-6:
        pv = Vector((0, 1, 0)) - u * u.y
    pv.normalize()
    E = S + (u * math.cos(al) + pv * math.sin(al)) * L1
    aim(pu, E - S)
    aim(pl, (S + u * d) - pl.head)

def key_all(rig, frame, prev):
    for pb in rig.pose.bones:
        q = pb.rotation_quaternion.copy()
        p = prev.get(pb.name)
        if p is not None and p.dot(q) < 0:
            q.negate()
            pb.rotation_quaternion = q
        prev[pb.name] = q
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)

def make_action(rig, name, frames, pose_fn, loop=True):
    act = bpy.data.actions.new(name)
    rig.animation_data_create()
    rig.animation_data.action = act
    prev = {}
    n = frames if loop else frames - 1
    for f in range(frames + (1 if loop else 0)):
        t = (f % frames) / frames if loop else f / max(1, n)
        reset_pose(rig)
        upd()
        pose_fn(t)
        key_all(rig, f + 1, prev)
    rig.animation_data.action = None
    tr = rig.animation_data.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, 1, act)
    st.name = name
    return act

def lowest_z(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world, dtype=np.float32)
    w = co @ mw[:3, :3].T + mw[:3, 3]
    return float(w[:, 2].min())

def dir_pitch(p_deg, yaw=0.0, side=0.0):
    """Unit vector pointing forward (-Y) and up by p_deg; turned by yaw (rad) around Z."""
    p = math.radians(p_deg)
    v = Vector((side, -math.cos(p), math.sin(p)))
    return Matrix.Rotation(yaw, 3, "Z") @ v

# ---------------------------------------------------------------- the crawler: animation
class CrawlerPose:
    """The crawler on knees and hands: hips low, chest propped up on long arms, head up and forward."""
    HIP_H = 0.2

    def __init__(self, rig, body):
        self.rig = rig
        self.body = body
        self.dz = 0.0
        # find the root height that puts the knees on the floor in the base pose
        self.pose(dict())
        self.dz = -lowest_z(body)

    def pose(self, c):
        rig = self.rig
        pb = rig.pose.bones
        g = lambda k, d=0.0: c.get(k, d)
        yaw = g("yaw")
        place_root(rig, (g("x"), 0.32 + g("y"), -0.945 + self.HIP_H + self.dz + g("z")), yaw)
        pitch = 26.0 + g("pitch")
        roll = g("roll")
        aim(pb["pelvis"], dir_pitch(pitch - 14.0, yaw), roll * 0.5)
        aim(pb["spine_01"], dir_pitch(pitch - 4.0, yaw + g("twist") * 0.3), roll * 0.7)
        aim(pb["spine_02"], dir_pitch(pitch + 4.0, yaw + g("twist") * 0.6), roll)
        aim(pb["spine_03"], dir_pitch(pitch + 10.0 + g("chest"), yaw + g("twist")), roll)
        aim(pb["neck_01"], dir_pitch(48.0 + g("neck"), yaw + g("head_yaw") * 0.4))
        hd = dir_pitch(84.0 + g("head"), yaw + g("head_yaw"))
        aim(pb["head"], hd, g("head_roll"))
        # legs trail behind, knees on the floor, tops of the feet dragging
        for s, sx in (("l", 1.0), ("r", -1.0)):
            spread = g("leg_" + s)
            aim(pb["thigh_" + s], Vector((sx * (0.16 + spread), 0.92, -0.36)))
            aim(pb["calf_" + s], Vector((sx * (0.05 + spread * 0.5), 1.0, -0.04 + g("calf_lift_" + s))))
            aim(pb["foot_" + s], Vector((sx * 0.05, 0.55, -0.83)))
            aim(pb["ball_" + s], Vector((0.0, 1.0, -0.15)))
        # arms: hands on the floor ahead of the shoulders (or wherever c puts them), elbows out and back
        for s, sx in (("l", 1.0), ("r", -1.0)):
            sh = pb["upperarm_" + s].head
            hx = sh.x + sx * (0.07 + g("hand_out_" + s))
            hy = sh.y + g("hand_y_" + s, -0.16)
            hz = 0.045 + g("hand_z_" + s)
            two_bone(rig, "upperarm_" + s, "lowerarm_" + s, (hx, hy, hz), (sx * 0.8, 0.6, 0.15))
            aim(pb["hand_" + s], Vector((sx * 0.18, -1.0, -0.12 + g("hand_pitch_" + s))))
            for f in ("index", "middle", "ring", "pinky"):
                curl = 0.25 + g("claw_" + s)
                for i in (1, 2, 3):
                    bn = "%s_0%d_%s" % (f, i, s)
                    if bn in pb:
                        q = Quaternion(Vector((1, 0, 0)), curl * (0.6 if i == 1 else 1.0))
                        pb[bn].rotation_quaternion = q
        upd()

def crawl_cycle(P, stride, lift, bob, sway):
    def fn(t):
        c = {}
        for s, ph in (("l", 0.0), ("r", 0.5)):
            u = (t + ph) % 1.0
            if u < 0.6:              # planted: the body slides forward over the hand
                k = u / 0.6
                c["hand_y_" + s] = -0.16 - stride * 0.5 + stride * k
                c["hand_z_" + s] = 0.0
                c["claw_" + s] = 0.35
            else:                    # reaching forward
                k = (u - 0.6) / 0.4
                e = 0.5 - 0.5 * math.cos(math.pi * k)
                c["hand_y_" + s] = -0.16 + stride * 0.5 - stride * e
                c["hand_z_" + s] = lift * math.sin(math.pi * k)
                c["hand_pitch_" + s] = 0.5 * math.sin(math.pi * k)
                c["claw_" + s] = 0.35 + 0.5 * math.sin(math.pi * k)
        w = 2 * math.pi * t
        c["roll"] = math.radians(7.0) * math.sin(w) * sway
        c["yaw"] = math.radians(5.0) * math.sin(w) * sway
        c["x"] = 0.025 * math.sin(w) * sway
        c["z"] = bob * (0.5 + 0.5 * math.cos(2 * w))
        c["pitch"] = 4.0 * math.cos(2 * w) * (bob / 0.02)
        c["twist"] = -math.radians(6.0) * math.sin(w) * sway
        c["head_yaw"] = -math.radians(5.0) * math.sin(w) * sway
        c["leg_l"] = 0.05 * math.sin(w)
        c["leg_r"] = -0.05 * math.sin(w)
        c["calf_lift_l"] = 0.06 * max(0.0, math.sin(w))
        c["calf_lift_r"] = 0.06 * max(0.0, -math.sin(w))
        P.pose(c)
    return fn

def crawler_idle(P):
    def fn(t):
        w = 2 * math.pi * t
        breath = math.sin(w * 3)
        # the head: still, then a sudden tilt, held, then back (wrong, birdlike)
        jt = (t * 2.0) % 1.0
        snap = 1.0 if 0.35 < jt < 0.75 else 0.0
        c = {"pitch": 1.5 * breath, "chest": 2.0 * breath, "z": 0.006 * breath,
             "head_roll": math.radians(28.0) * snap * (1 if t < 0.5 else -1),
             "head_yaw": math.radians(10.0) * math.sin(w),
             "head": 6.0 * snap, "claw_l": 0.3 + 0.25 * max(0.0, math.sin(w * 4)),
             "claw_r": 0.3 + 0.25 * max(0.0, math.sin(w * 4 + 2.0))}
        P.pose(c)
    return fn

def crawler_attack(P):
    def fn(t):
        c = {}
        if t < 0.45:                       # rears up, right arm drawn back and up
            k = math.sin(0.5 * math.pi * t / 0.45)
            c.update(pitch=22 * k, z=0.12 * k, y=0.05 * k, head=-10 * k, neck=-8 * k,
                     hand_y_r=-0.16 + 0.1 * k, hand_z_r=0.42 * k, hand_out_r=0.12 * k, hand_pitch_r=1.0 * k,
                     claw_r=0.9 * k, head_roll=math.radians(10) * k)
        elif t < 0.6:                      # lunge: chest drops forward, the claw rakes down and ahead
            k = (t - 0.45) / 0.15
            c.update(pitch=22 - 30 * k, z=0.12 - 0.12 * k, y=0.05 - 0.2 * k, head=-10 + 10 * k, neck=-8 + 8 * k,
                     hand_y_r=-0.06 - 0.5 * k, hand_z_r=0.42 - 0.42 * k, hand_out_r=0.12 - 0.1 * k,
                     hand_pitch_r=1.0 - 1.3 * k, claw_r=0.9 - 0.6 * k)
        else:                              # settles back
            k = 0.5 - 0.5 * math.cos(math.pi * (t - 0.6) / 0.4)
            c.update(pitch=-8 + 8 * k, y=-0.15 + 0.15 * k, hand_y_r=-0.56 + 0.4 * k,
                     hand_out_r=0.02 - 0.02 * k, hand_pitch_r=-0.3 + 0.3 * k, claw_r=0.3)
        P.pose(c)
    return fn

def crawler_hurt(P):
    def fn(t):
        k = math.sin(math.pi * min(1.0, t / 0.35)) if t < 0.35 else math.exp(-(t - 0.35) * 6) * 0.0 + max(0.0, 1 - (t - 0.35) / 0.65) * 0.0
        e = math.sin(math.pi * t) if t < 1 else 0
        c = {"pitch": 14 * e, "y": 0.09 * e, "z": 0.05 * e, "head": -22 * e, "neck": -12 * e,
             "head_roll": math.radians(-18) * e, "roll": math.radians(8) * e,
             "hand_y_l": -0.16 + 0.06 * e, "hand_y_r": -0.16 + 0.08 * e, "claw_l": 0.3 + 0.6 * e, "claw_r": 0.3 + 0.6 * e}
        P.pose(c)
    return fn

def crawler_death(P):
    def fn(t):
        k = min(1.0, t / 0.55)
        e = k * k * (3 - 2 * k)
        d = max(0.0, (t - 0.55) / 0.45)
        c = {"pitch": -24 * e, "z": -0.16 * e, "chest": -6 * e, "neck": -30 * e - 10 * d, "head": -50 * e,
             "head_roll": math.radians(55) * e, "head_yaw": math.radians(25) * e,
             "hand_y_l": -0.16 - 0.2 * e, "hand_out_l": 0.18 * e, "hand_z_l": 0.0,
             "hand_y_r": -0.16 + 0.12 * e, "hand_out_r": 0.25 * e,
             "claw_l": 0.3 + 0.7 * d, "claw_r": 0.3 + 0.5 * d, "roll": math.radians(12) * e,
             "leg_l": 0.06 * e, "leg_r": 0.1 * e}
        P.pose(c)
    return fn

def animate_crawler(bm, rig):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    reset_pose(rig)
    upd()
    P = CrawlerPose(rig, bm)
    make_action(rig, "idle", 72, crawler_idle(P))
    make_action(rig, "walk", 24, crawl_cycle(P, 0.5, 0.11, 0.015, 1.0))
    make_action(rig, "run", 16, crawl_cycle(P, 0.72, 0.16, 0.03, 1.4))
    make_action(rig, "attack", 30, crawler_attack(P), loop=False)
    make_action(rig, "hurt", 12, crawler_hurt(P), loop=False)
    make_action(rig, "death", 45, crawler_death(P), loop=False)
    reset_pose(rig)
    bpy.ops.object.mode_set(mode="OBJECT")
    return P

def preview_action(name, rig, act_name, frames, views, cam_dist=2.6, height=0.35):
    if not PREVIEW:
        return
    for tr in rig.animation_data.nla_tracks:
        tr.mute = tr.name != act_name
    out = []
    for f in frames:
        for v in views:
            out.append((f, v))
    preview(name + "_" + act_name, rig, out, cam_dist, height)
    for tr in rig.animation_data.nla_tracks:
        tr.mute = False

# ---------------------------------------------------------------- upright monsters: pose + clips
def bend(pb, rx=0.0, ry=0.0, rz=0.0):
    """Rotate a posed bone about its head by world-axis angles (X: + leans forward, Y: + rolls to its
    left side down, Z: + turns left). Children follow."""
    if not (rx or ry or rz):
        return
    r = Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X")
    m = pb.matrix.copy()
    h = m.translation.copy()
    pb.matrix = Matrix.Translation(h) @ r @ Matrix.Translation(-h) @ m
    upd()

def place_root_full(rig, offset, yaw=0.0, fall=0.0, side=0.0):
    pb = rig.pose.bones["Root"]
    rest = rig.data.bones["Root"].matrix_local
    pb.matrix = (Matrix.Translation(Vector(offset)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(fall, 4, "X")
                 @ Matrix.Rotation(side, 4, "Y") @ rest)
    upd()

class UprightPose:
    """A person standing / walking. c keys (all optional, 0 = rest-like stance):
    x y z yaw fall side | lean chest neck head head_yaw head_roll twist hip_roll |
    foot_y_l foot_z_l foot_x_l foot_pitch_l (same _r) | arm_l arm_r (swing, rad) arm_out_l/_r elbow_l/_r
    reach_l/_r (0..1 arms forward-up) | claw_l/_r"""

    def __init__(self, rig, crouch=0.06, hunch=0.0, arm_hang=0.16, wide=0.0, body=None):
        self.rig = rig
        self.body = body
        self.crouch = crouch
        self.hunch = hunch
        self.arm_hang = arm_hang
        self.wide = wide
        pb = rig.pose.bones
        self.ankle = {s: rig.data.bones["foot_" + s].head_local.copy() for s in "lr"}

    def pose(self, c):
        rig = self.rig
        pb = rig.pose.bones
        g = lambda k, d=0.0: c.get(k, d)
        place_root_full(rig, (g("x"), g("y"), g("z") - self.crouch), g("yaw"), g("fall"), g("side"))
        lean = self.hunch + g("lean")
        bend(pb["pelvis"], rx=lean * 0.25, ry=g("hip_roll"))
        bend(pb["spine_01"], rx=lean * 0.25, rz=g("twist") * 0.3)
        bend(pb["spine_02"], rx=lean * 0.25, rz=g("twist") * 0.3)
        bend(pb["spine_03"], rx=lean * 0.25 + g("chest"), rz=g("twist") * 0.4, ry=-g("hip_roll") * 0.6)
        bend(pb["neck_01"], rx=-lean * 0.45 + g("neck"))
        bend(pb["head"], rx=-lean * 0.2 + g("head"), rz=g("head_yaw"), ry=g("head_roll"))
        # legs: the ankles go where c says (relative to the rest stance, in the root's frame), knees forward
        R = pb["Root"].matrix @ rig.data.bones["Root"].matrix_local.inverted()
        for s, sx in (("l", 1.0), ("r", -1.0)):
            a0 = self.ankle[s]
            t = Vector((a0.x + sx * (self.wide + g("foot_x_" + s)), a0.y + g("foot_y_" + s), a0.z + g("foot_z_" + s)))
            tw = R @ t
            fwd = (R.to_3x3() @ Vector((0, -1, 0.15))).normalized()
            two_bone(rig, "thigh_" + s, "calf_" + s, tw, pb["thigh_" + s].head + fwd)
            fd = R.to_3x3() @ (Matrix.Rotation(g("foot_pitch_" + s), 3, "X") @ Vector((sx * 0.06, -0.9, -0.42)))
            aim(pb["foot_" + s], fd)
            aim(pb["ball_" + s], R.to_3x3() @ (Matrix.Rotation(g("foot_pitch_" + s) * 0.5, 3, "X") @ Vector((0, -1, 0.05))))
        # arms: hanging (not the A-pose), swung, raised forward with reach
        for s, sx in (("l", 1.0), ("r", -1.0)):
            up = pb["upperarm_" + s]
            reach = g("reach_" + s)
            base = Vector((sx * (self.arm_hang + g("arm_out_" + s)), -0.05 - 0.9 * reach, -1.0 + 1.25 * reach))
            aim(up, pb["spine_03"].matrix.to_3x3() @ (rig.data.bones["spine_03"].matrix_local.to_3x3().inverted() @ base))
            bend(up, rx=-g("arm_" + s))
            lo = pb["lowerarm_" + s]
            elbow = 0.25 + g("elbow_" + s)
            d = up.matrix.to_3x3().col[1].normalized()
            side_ax = d.cross(Vector((sx, 0, 0))).normalized() if abs(d.x) < 0.95 else Vector((0, 1, 0))
            aim(lo, Matrix.Rotation(-elbow, 3, Vector((1, 0, 0))) @ d)
            aim(pb["hand_" + s], lo.matrix.to_3x3().col[1])
            for f in ("index", "middle", "ring", "pinky", "thumb"):
                curl = 0.2 + g("claw_" + s)
                for i in (1, 2, 3):
                    bn = "%s_0%d_%s" % (f, i, s)
                    if bn in pb:
                        pb[bn].rotation_quaternion = Quaternion(Vector((1, 0, 0)), curl * (0.5 if i == 1 else 1.0))
        upd()
        gr = g("ground")
        if gr > 0.0 and self.body is not None:
            # lying down: lift/lower the whole pose so the lowest point of the body touches the floor
            low = lowest_z(self.body)
            rp = pb["Root"]
            rp.matrix = Matrix.Translation(Vector((0, 0, -low * gr))) @ rp.matrix
            upd()

def gait(P, frames_per_cycle, stride, lift, bob, arm, extra=None):
    """In-place walk: stance foot slides back under the body, swing foot lifts and comes forward."""
    def fn(t):
        c = {}
        for s, ph in (("l", 0.0), ("r", 0.5)):
            u = (t + ph) % 1.0
            if u < 0.55:
                k = u / 0.55
                c["foot_y_" + s] = -stride * 0.5 + stride * k
                c["foot_z_" + s] = 0.0
                c["foot_pitch_" + s] = 0.0
            else:
                k = (u - 0.55) / 0.45
                e = 0.5 - 0.5 * math.cos(math.pi * k)
                c["foot_y_" + s] = stride * 0.5 - stride * e
                c["foot_z_" + s] = lift * math.sin(math.pi * k)
                c["foot_pitch_" + s] = -0.35 * math.sin(math.pi * k)
        w = 2 * math.pi * t
        c["z"] = -bob * (0.5 + 0.5 * math.cos(2 * w))
        c["hip_roll"] = 0.05 * math.sin(w)
        c["twist"] = 0.08 * math.sin(w)
        c["arm_l"] = -arm * math.sin(w)
        c["arm_r"] = arm * math.sin(w)
        c["x"] = 0.02 * math.sin(w)
        if extra:
            extra(c, t)
        P.pose(c)
    return fn

def make_upright_clips(rig, P, spec):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for name, frames, fn, loop in spec:
        make_action(rig, name, frames, fn, loop=loop)
    reset_pose(rig)
    bpy.ops.object.mode_set(mode="OBJECT")

def smooth01(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)

# ---------------------------------------------------------------- the painter
def painter_skin(px, rng):
    """Old skin; the whole head painted over with thick off-white paint (it has no eyes left to see with)."""
    out = corpse_skin(px, rng, tint=(0.95, 0.9, 0.86), desat=0.45, dark=0.92, grime=0.25)
    h, w = px.shape[:2]
    v = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    u = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    head = ((u > 0.63) & (v > 0.15) & (v < 0.83)).astype(np.float32)
    n = _blob_noise(h, w, 3.0, rng)
    cover = np.clip((n - 0.18) * 4.0, 0, 1) * head
    paint = np.array([0.86, 0.85, 0.8], dtype=np.float32) * (0.82 + 0.18 * _blob_noise(h, w, 1.2, rng))[..., None]
    out[..., :3] = out[..., :3] * (1 - cover[..., None]) + paint * cover[..., None]
    return out

def paint_spatter(px, rng):
    """Work clothes caked with old paint: drops, smears, a darker grime layer."""
    out = px.copy()
    h, w = px.shape[:2]
    rgb = out[..., :3] * 0.8
    dirt = _blob_noise(h, w, 8.0, rng)
    rgb = rgb * (0.75 + 0.35 * dirt[..., None])
    for col, sig, thr in (((0.86, 0.85, 0.8), 1.4, 0.74), ((0.85, 0.84, 0.78), 4.0, 0.8), ((0.33, 0.4, 0.24), 1.8, 0.83),
                          ((0.62, 0.15, 0.1), 1.2, 0.88)):
        n = _blob_noise(h, w, sig, rng)
        m = np.clip((n - thr) * 18.0, 0, 1)[..., None]
        rgb = rgb * (1 - m) + np.array(col, dtype=np.float32) * m
    out[..., :3] = np.clip(rgb, 0, 1)
    return out

def white_eyes(px, rng):
    out = px.copy()
    out[..., :3] = np.array([0.84, 0.83, 0.78], dtype=np.float32)
    return out

def build_painter():
    clean()
    bm = human({"gender": 1.0, "age": 0.85, "muscle": 0.3, "weight": 0.15, "height": 0.55, "proportions": 0.4,
                "race": {"caucasian": 1.0, "african": 0.0, "asian": 0.0}},
               {"measure-lowerarm-length-incr": 0.6, "measure-upperarm-length-incr": 0.4, "measure-neck-height-incr": 0.5,
                "l-cheek-volume-decr": 0.7, "r-cheek-volume-decr": 0.7})
    rig = HumanService.add_builtin_rig(bm, "game_engine")      # rig first: clothes then get its weights
    clothes = dress(bm, "old_caucasian_male", ["male_worksuit01", "shoes02"])
    finish_mesh(bm)
    retint(bm, "painter", painter_skin, seed=3)
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o is bm:
            continue
        if "low-poly" in o.name or "eye" in o.name.lower():
            retint(o, "painter_eye", white_eyes)
        else:
            retint(o, "painter_" + o.name.split(".")[-1], paint_spatter, seed=hash(o.name) % 1000)
    # blind, old, hunched; listens with its head cocked; arms hang a little forward
    P = UprightPose(rig, crouch=0.08, hunch=0.32, arm_hang=0.14, body=bm)
    def idle(t):
        w = 2 * math.pi * t
        listen = smooth01((math.sin(w) + 0.2) * 2.0)
        P.pose({"head_roll": 0.35 * listen, "head_yaw": 0.25 * math.sin(w * 0.5), "chest": 0.02 * math.sin(w * 3),
                "arm_l": 0.05, "arm_r": 0.08, "claw_l": 0.3, "claw_r": 0.35, "z": -0.005 * math.sin(w * 3)})
    def walk_extra(c, t):
        c["head_roll"] = 0.2
        c["head_yaw"] = 0.15 * math.sin(2 * math.pi * t * 0.5)
    def run_extra(c, t):
        c["lean"] = 0.25
        c["reach_l"] = 0.25
        c["reach_r"] = 0.25
        c["claw_l"] = 0.6
        c["claw_r"] = 0.6
    def attack(t):
        # 0.7 s wind-up (21 of 36 frames): both arms go up high, then hammer down
        if t < 0.58:
            k = smooth01(t / 0.58)
            P.pose({"reach_l": 1.15 * k, "reach_r": 1.2 * k, "lean": -0.25 * k, "head": -0.2 * k, "elbow_l": 0.4 * k,
                    "elbow_r": 0.4 * k, "claw_l": 0.7 * k, "claw_r": 0.7 * k, "foot_y_l": -0.18 * k, "z": 0.02 * k})
        elif t < 0.7:
            k = smooth01((t - 0.58) / 0.12)
            P.pose({"reach_l": 1.15 - 1.0 * k, "reach_r": 1.2 - 1.05 * k, "lean": -0.25 + 0.75 * k, "head": -0.2 + 0.3 * k,
                    "elbow_l": 0.4 - 0.3 * k, "elbow_r": 0.4 - 0.3 * k, "claw_l": 0.7, "claw_r": 0.7, "foot_y_l": -0.18 - 0.1 * k,
                    "z": 0.02 - 0.1 * k})
        else:
            k = smooth01((t - 0.7) / 0.3)
            P.pose({"reach_l": 0.15 * (1 - k), "reach_r": 0.15 * (1 - k), "lean": 0.5 * (1 - k), "head": 0.1 * (1 - k),
                    "claw_l": 0.7 * (1 - k), "claw_r": 0.7 * (1 - k), "foot_y_l": -0.28 * (1 - k), "z": -0.08 * (1 - k)})
    def hurt(t):
        e = math.sin(math.pi * t)
        P.pose({"lean": -0.35 * e, "head": -0.4 * e, "head_roll": -0.3 * e, "reach_l": 0.3 * e, "reach_r": 0.2 * e,
                "elbow_l": 0.8 * e, "elbow_r": 0.7 * e, "foot_y_r": 0.15 * e, "claw_l": 0.8 * e, "claw_r": 0.8 * e})
    def death(t):
        k1 = smooth01(t / 0.35)              # knees give way
        k2 = smooth01((t - 0.25) / 0.6)      # falls forward on its face
        P.pose({"z": -0.25 * k1 * (1 - k2), "fall": 1.52 * k2, "ground": k2, "lean": 0.3 * k1 * (1 - k2) - 0.32 * k2,
                "head": 0.2 * k1 * (1 - k2) - 0.15 * k2,
                "head_roll": 0.5 * k2, "reach_l": 0.05 * k2, "reach_r": 0.0, "arm_out_l": 0.35 * k2, "arm_out_r": 0.2 * k2,
                "elbow_l": 0.5 * k2, "elbow_r": 0.2 * k2, "foot_y_l": 0.15 * k1, "claw_l": 0.8 * k2, "claw_r": 0.6 * k2})
    make_upright_clips(rig, P, [
        ("idle", 90, idle, True),
        ("walk", 36, gait(P, 36, 0.42, 0.07, 0.02, 0.18, walk_extra), True),
        ("run", 22, gait(P, 22, 0.7, 0.13, 0.04, 0.3, run_extra), True),
        ("attack", 36, attack, False),
        ("hurt", 14, hurt, False),
        ("death", 50, death, False),
    ])
    return bm, rig

# ---------------------------------------------------------------- the flickerer
def grey_skin(px, rng):
    return corpse_skin(px, rng, tint=(0.8, 0.82, 0.84), desat=0.9, dark=0.62, grime=0.2)

def black_eyes(px, rng):
    out = px.copy()
    out[..., :3] = np.array([0.015, 0.012, 0.012], dtype=np.float32)
    return out

def dull_cloth(px, rng):
    out = px.copy()
    h, w = px.shape[:2]
    lum = (px[..., :3] * np.array([0.3, 0.59, 0.11], dtype=np.float32)).sum(-1, keepdims=True)
    rgb = (px[..., :3] * 0.4 + lum * 0.6) * 0.55
    dirt = _blob_noise(h, w, 7.0, rng)[..., None]
    out[..., :3] = np.clip(rgb * (0.7 + 0.45 * dirt), 0, 1)
    return out

def build_flickerer():
    clean()
    t = {"measure-lowerarm-length-incr": 1.0, "measure-upperarm-length-incr": 1.0, "measure-neck-height-incr": 1.0,
         "measure-neck-circ-decr": 0.8, "upperlegs-height-incr": 0.35, "lowerlegs-height-incr": 0.35, "measure-waist-circ-decr": 0.5, "stomach-pregnant-decr": 1.0,
         "head-scale-vert-incr": 0.3, "head-fat-decr": 1.0, "l-cheek-volume-decr": 1.0, "r-cheek-volume-decr": 1.0,
         "measure-shoulder-dist-decr": 0.4}
    for side in "lr":
        for part in ("lowerarm", "upperarm", "lowerleg", "upperleg"):
            t["%s-%s-fat-decr" % (side, part)] = 1.0
    bm = human({"gender": 0.9, "age": 0.5, "muscle": 0.1, "weight": 0.0, "height": 0.72, "proportions": 0.1,
                "race": {"caucasian": 1.0, "african": 0.0, "asian": 0.0}}, t)
    rig = HumanService.add_builtin_rig(bm, "game_engine")
    dress(bm, "middleage_caucasian_male", ["male_casualsuit04", "shoes03"])
    finish_mesh(bm)
    retint(bm, "flickerer", grey_skin, seed=11)
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o is bm:
            continue
        if "low-poly" in o.name or "eye" in o.name.lower():
            retint(o, "flickerer_eye", black_eyes)
        else:
            retint(o, "flickerer_" + o.name.split(".")[-1], dull_cloth, seed=5)
    # stands too straight, head a little to one side, arms hanging long; moves in jerks
    P = UprightPose(rig, crouch=0.03, hunch=0.05, arm_hang=0.1, body=bm)
    def jerk(x, steps=6):
        return math.floor(x * steps) / steps + (x * steps % 1.0) ** 6 / steps
    def idle(t):
        w = 2 * math.pi * t
        P.pose({"head_roll": 0.32 + 0.04 * math.sin(w * 7) * (1 if (t * 3) % 1 > 0.8 else 0),
                "head_yaw": 0.1 * math.sin(w), "arm_l": 0.02, "arm_r": -0.03, "claw_l": 0.5, "claw_r": 0.4})
    def walk_extra(c, t):
        c["head_roll"] = 0.3
        c["lean"] = 0.08
    def run_extra(c, t):
        c["lean"] = 0.45
        c["head"] = -0.25
        c["reach_l"] = 0.45
        c["reach_r"] = 0.45
        c["arm_l"] = 0.0
        c["arm_r"] = 0.0
        c["claw_l"] = 0.8
        c["claw_r"] = 0.8
    def attack(t):
        # 0.4 s wind-up (12 of 27 frames): arms spread, then both claw forward at once
        if t < 0.44:
            k = smooth01(t / 0.44)
            P.pose({"reach_l": 0.6 * k, "reach_r": 0.6 * k, "arm_out_l": 0.6 * k, "arm_out_r": 0.6 * k, "lean": -0.1 * k,
                    "head": -0.25 * k, "claw_l": 0.9 * k, "claw_r": 0.9 * k, "foot_y_r": 0.15 * k})
        elif t < 0.56:
            k = smooth01((t - 0.44) / 0.12)
            P.pose({"reach_l": 0.6 + 0.4 * k, "reach_r": 0.6 + 0.4 * k, "arm_out_l": 0.6 - 0.75 * k, "arm_out_r": 0.6 - 0.75 * k,
                    "lean": -0.1 + 0.55 * k, "head": -0.25 + 0.1 * k, "claw_l": 0.9, "claw_r": 0.9, "foot_y_r": 0.15,
                    "foot_y_l": -0.3 * k, "y": -0.15 * k})
        else:
            k = smooth01((t - 0.56) / 0.44)
            P.pose({"reach_l": 1.0 * (1 - k), "reach_r": 1.0 * (1 - k), "arm_out_l": -0.15 * (1 - k), "arm_out_r": -0.15 * (1 - k),
                    "lean": 0.45 * (1 - k), "head": -0.15 * (1 - k), "claw_l": 0.9 * (1 - k), "claw_r": 0.9 * (1 - k),
                    "foot_y_l": -0.3 * (1 - k), "foot_y_r": 0.15 * (1 - k), "y": -0.15 * (1 - k)})
    def hurt(t):
        e = math.sin(math.pi * t)
        P.pose({"lean": -0.25 * e, "head": -0.5 * e, "head_roll": 0.32 - 0.6 * e, "twist": 0.3 * e, "foot_y_l": 0.18 * e,
                "elbow_l": 0.6 * e, "elbow_r": 0.6 * e})
    def death(t):
        k1 = smooth01(t / 0.3)
        k2 = smooth01((t - 0.2) / 0.55)
        P.pose({"z": -0.2 * k1 * (1 - k2), "fall": -1.52 * k2, "ground": k2, "lean": -0.2 * k1 * (1 - k2) - 0.05 * k2,
                "head": 0.15 * k2, "head_roll": 0.32 + 0.4 * k2,
                "reach_l": 0.08 * k2, "reach_r": 0.12 * k2, "arm_out_l": 0.75 * k2, "arm_out_r": 0.45 * k2, "foot_y_l": -0.2 * k1,
                "claw_l": 0.9 * k2, "claw_r": 0.9 * k2})
    make_upright_clips(rig, P, [
        ("idle", 90, idle, True),
        ("walk", 26, gait(P, 26, 0.62, 0.09, 0.02, 0.1, walk_extra), True),
        ("run", 16, gait(P, 16, 1.0, 0.16, 0.05, 0.0, run_extra), True),
        ("attack", 27, attack, False),
        ("hurt", 12, hurt, False),
        ("death", 40, death, False),
    ])
    return bm, rig

# ---------------------------------------------------------------- the crawler
def build_crawler():
    clean()
    thin = {"measure-lowerarm-length-incr": 0.5, "measure-upperarm-length-incr": 0.35,
            "stomach-pregnant-decr": 1.0, "stomach-tone-decr": 0.4, "measure-waist-circ-decr": 0.55,
            "torso-scale-depth-decr": 0.5, "measure-hips-circ-decr": 0.6, "measure-neck-circ-decr": 1.0,
            "measure-neck-height-incr": 0.6, "l-cheek-volume-decr": 1.0, "r-cheek-volume-decr": 1.0,
            "head-fat-decr": 1.0, "measure-thigh-circ-decr": 1.0, "measure-calf-circ-decr": 1.0,
            "measure-upperarm-circ-decr": 1.0}
    for side in "lr":
        for part in ("lowerarm", "upperarm"):
            thin["%s-%s-fat-decr" % (side, part)] = 1.0
            thin["%s-%s-muscle-decr" % (side, part)] = 0.6
        for part in ("lowerleg", "upperleg"):
            thin["%s-%s-fat-decr" % (side, part)] = 1.0
            thin["%s-%s-muscle-decr" % (side, part)] = 0.5
    bm = human({"gender": 0.85, "age": 0.62, "muscle": 0.0, "weight": 0.0, "height": 0.55, "proportions": 0.3,
                "race": {"caucasian": 1.0, "african": 0.0, "asian": 0.0}}, thin)
    eyes = dress(bm, "old_caucasian_male", [])
    rig = HumanService.add_builtin_rig(bm, "game_engine")
    finish_mesh(bm)
    retint(bm, "crawler", corpse_skin, seed=7)
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and o is not bm:
            retint(o, "crawler_eye", cloudy_eyes)
    animate_crawler(bm, rig)
    return bm, rig

BUILDERS = {"painter": build_painter, "crawler": build_crawler, "flickerer": build_flickerer}

for name in (BUILDERS.keys() if WHICH == "all" else [WHICH]):
    bm, rig = BUILDERS[name]()
    print("RIG", rig.name if rig else None, "bones", len(rig.data.bones) if rig else 0)
    print("OBJECTS", [(o.name, o.type, len(o.data.vertices) if o.type == "MESH" else 0, o.parent.name if o.parent else "-",
                       [m.type for m in o.modifiers] if o.type == "MESH" else []) for o in bpy.context.scene.objects])
    print("HEIGHT %s %.2f m (rest mesh top)" % (name, max((bm.matrix_world @ v.co).z for v in bm.data.vertices)))
    if name == "crawler":
        preview_action(name, rig, "idle", [1], ["front", "side", "q"], 2.4, 0.35)
        preview_action(name, rig, "walk", [1, 7, 13, 19], ["side"], 2.4, 0.35)
        preview_action(name, rig, "attack", [13, 16], ["side"], 2.4, 0.4)
        preview_action(name, rig, "death", [45], ["q"], 2.4, 0.3)
    else:
        preview_action(name, rig, "idle", [1], ["front", "q"], 4.6, 1.05)
        preview_action(name, rig, "walk", [1, 9], ["side"], 4.6, 1.05)
        preview_action(name, rig, "attack", [12, 22, 24] if name == "painter" else [10, 15], ["side"], 4.6, 1.05)
        preview_action(name, rig, "death", [50 if name == "painter" else 40], ["q"], 4.2, 0.5)
    if "--export" in sys.argv:
        export(name, rig)
