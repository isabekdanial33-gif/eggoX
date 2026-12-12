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
from mathutils import Vector, Euler, Matrix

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
    print("EXPORTED", out, os.path.getsize(out) // 1024, "KB")

# ---------------------------------------------------------------- the painter
def build_painter():
    clean()
    bm = human({"gender": 1.0, "age": 0.85, "muscle": 0.3, "weight": 0.15, "height": 0.75, "proportions": 0.4,
                "race": {"caucasian": 1.0, "african": 0.0, "asian": 0.0}},
               {"measure-lowerarm-length-incr": 0.6, "measure-upperarm-length-incr": 0.4, "neck/neck-scale-vert-incr": 0.5})
    dress(bm, "old_caucasian_male", ["male_worksuit01", "shoes02"])
    rig = HumanService.add_builtin_rig(bm, "game_engine")
    finish_mesh(bm)
    return bm, rig

BUILDERS = {"painter": build_painter}

for name in (BUILDERS.keys() if WHICH == "all" else [WHICH]):
    bm, rig = BUILDERS[name]()
    print("RIG", rig.name if rig else None, "bones", len(rig.data.bones) if rig else 0)
    print("BONES", [b.name for b in rig.data.bones][:80])
    print("OBJECTS", [(o.name, o.type, len(o.data.vertices) if o.type == "MESH" else 0) for o in bpy.context.scene.objects])
    preview(name, rig, [(1, "front"), (1, "side")], 3.4, 0.95)
