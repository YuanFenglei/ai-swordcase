"""Build editable hook rigs, or re-export a .blend with its evaluated Blender poses.

  blender -b -P tools/build_blender_transitions.py
  blender -b blender_work/Trans_Coil.blend -P tools/build_blender_transitions.py -- --export output.glb

The checkout's system Python supplies SciPy for the initial IK endpoint / floor pass.
Every .blend also contains a runnable text for re-exporting its current edit.
"""
import argparse
import json
import math
import shutil
import struct
import subprocess
import sys
import tempfile
from functools import cache
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

TOOLS = Path(__file__).resolve().parent
PROJECT = TOOLS.parent
sys.path.insert(0, str(TOOLS))
from setup_blender_spline_ik import FRONT, TAIL, setup

FPS = 30
WORK = PROJECT / "blender_work"
ANIMS = PROJECT / "assets/anims"
MODEL = PROJECT / "assets/models/L_龙盘旋.glb"
NAMES = FRONT + TAIL
Y_UP = Matrix.Rotation(math.pi / 2, 4, "X")


def import_rig(path):
    bpy.ops.import_scene.gltf(filepath=str(path), bone_heuristic="TEMPERANCE")
    rig, = [obj for obj in bpy.context.selected_objects if obj.type == "ARMATURE"]
    if len(rig.data.bones) != 94:
        raise ValueError(f"{path} does not have the target 94 bones")
    return rig


def load_scene(path, clip, hold=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start = 0
    scene.frame_end = math.floor(FPS * clip["duration"] + .5)
    rig = import_rig(path)
    if hold:
        scene.frame_set(round(rig.animation_data.action.frame_range[1]))
        frozen = {b.name: b.matrix_basis.copy() for b in rig.pose.bones}
        rig.animation_data_clear()
        for b in rig.pose.bones:
            b.matrix_basis = frozen[b.name]
    scene.frame_set(0)
    rig.name = "Dragon • deform"
    scene["deform_rig"] = rig.name
    scene["clip_id"] = clip["clip_id"]
    return scene, rig


def glb_model():
    data = MODEL.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), bytearray(data[28 + size:])


def add_track(doc, binary, samples, kind):
    data = np.asarray(samples, dtype="<f4")
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": data.nbytes})
    binary.extend(data.tobytes())
    accessor = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126,
                "count": len(data), "type": kind}
    if kind == "SCALAR":
        accessor.update(min=[float(data.min())], max=[float(data.max())])
    doc["accessors"].append(accessor)
    return len(doc["accessors"]) - 1


def pack(doc, binary):
    doc["buffers"][0]["byteLength"] = len(binary)
    header = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    header += b" " * (-len(header) % 4)
    return (struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(binary))
            + struct.pack("<I4s", len(header), b"JSON") + header
            + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


@cache
def bind_matrices():
    # The source pelvis has scale 2.54. Blender's edit-bone rest matrices alone
    # omit it. Capture the imported unanimated pose, including importer axis changes.
    current_objects = set(bpy.data.objects)
    rig = import_rig(MODEL)
    bind = {b.name: b.matrix.copy() for b in rig.pose.bones}
    for obj in set(bpy.data.objects) - current_objects:
        bpy.data.objects.remove(obj, do_unlink=True)
    return bind


def evaluated_clip(scene, rig):
    doc, binary = glb_model()
    nodes = doc["nodes"]
    joints = doc["skins"][0]["joints"]
    parent = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}

    @cache
    def rest(i):
        node = nodes[i]
        q = node.get("rotation", [0, 0, 0, 1])
        local = Matrix.LocRotScale(Vector(node.get("translation", [0, 0, 0])),
                                   Quaternion((q[3], *q[:3])), Vector(node.get("scale", [1, 1, 1])))
        return rest(parent[i]) @ local if i in parent else local

    bind = bind_matrices()
    world = rig.matrix_world.copy()
    axis = Y_UP.inverted() @ world
    convert = {i: bind[nodes[i]["name"]].inverted() @ axis.inverted() @ rest(i) for i in joints}
    samples = {(i, prop): [] for i in joints for prop in ("translation", "rotation", "scale")}
    previous = scene.frame_current
    try:
        for f in range(scene.frame_start, scene.frame_end + 1):
            scene.frame_set(f)
            pose = rig.evaluated_get(bpy.context.evaluated_depsgraph_get()).pose.bones
            glob = {i: axis @ pose[nodes[i]["name"]].matrix @ convert[i] for i in joints}
            for i in joints:
                p = parent[i]
                loc, rot, scale = (glob.get(p, rest(p)).inverted() @ glob[i]).decompose()
                q = np.asarray([rot.x, rot.y, rot.z, rot.w])
                qs = samples[i, "rotation"]
                if qs and np.dot(qs[-1], q) < 0:
                    q = -q
                qs.append(q)
                samples[i, "translation"].append(tuple(loc))
                samples[i, "scale"].append(tuple(scale))
    finally:
        scene.frame_set(previous)

    count = scene.frame_end - scene.frame_start + 1
    times = add_track(doc, binary, np.arange(count) * scene.render.fps_base / scene.render.fps, "SCALAR")
    anim = {"name": scene["clip_id"], "channels": [], "samplers": []}
    for (i, prop), points in samples.items():
        default = {"translation": [0, 0, 0], "rotation": [0, 0, 0, 1], "scale": [1, 1, 1]}[prop]
        original = np.array(nodes[i].get(prop, default))
        arr = np.asarray(points)
        if prop == "rotation" and np.dot(arr[0], original) < 0:
            arr = -arr
        tol = {"translation": .0015, "rotation": .000008, "scale": .000015}[prop]
        if np.max(np.abs(arr - original)) <= tol and (i, prop) != (joints[0], "translation"):
            continue
        out = add_track(doc, binary, arr, "VEC4" if prop == "rotation" else "VEC3")
        anim["channels"].append({"target": {"node": i, "path": prop}, "sampler": len(anim["samplers"])})
        anim["samplers"].append({"input": times, "output": out, "interpolation": "LINEAR"})
    doc["animations"] = [anim]
    return pack(doc, binary)


def curve_controls(rig, names):
    bones = [rig.pose.bones[n] for n in names]
    points = np.array([b.head[:] for b in bones] + [bones[-1].tail[:]])
    lengths = np.r_[0., np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
    values = np.linspace(0., lengths[-1], 6)
    return np.stack([np.interp(values, lengths, axis) for axis in points.T], axis=1), lengths[-1]


def key_transform(obj, matrix, frame, previous_rot):
    loc, rot, scale = matrix.decompose()
    if previous_rot is not None:
        rot.make_compatible(previous_rot)
    obj.rotation_mode = "QUATERNION"
    obj.location, obj.rotation_quaternion, obj.scale = loc, rot, scale
    for prop in ("location", "rotation_quaternion", "scale"):
        obj.keyframe_insert(data_path=prop, frame=frame, group="Reference pose")
    return rot


def make_controls(scene, deform, clip, guide=None, apply_spec=False):
    # Only this armature runs Spline IK. The deform rig keeps the exact source
    # roll and limb animation through a calibrated solver-bone -> deform-bone offset.
    solver = deform.copy()
    solver.data = deform.data.copy()
    solver.name = "Spline solver"
    scene.collection.objects.link(solver)
    if guide is not None:
        solver.animation_data_clear()
        for bone in solver.pose.bones:
            bone.matrix_basis = guide["basis"][bone.name]
    bpy.context.view_layer.update()
    paths = setup(solver)
    controls = [h.object for path in paths for h in path.modifiers]
    tech = bpy.data.collections.new("Reference motion • internal")
    scene.collection.children.link(tech)
    trackers = []
    for ctrl in controls:
        tracker = bpy.data.objects.new("Reference " + ctrl.name, None)
        tech.objects.link(tracker)
        tracker.parent = solver
        tracker.location = ctrl.location.copy()
        tracker.hide_set(True)
        ctrl.parent = tracker
        ctrl.location = (0, 0, 0)
        ctrl.color = (.12, .8, 1., 1.) if ctrl.name.startswith("Spine") else (1., .43, .12, 1.)
        trackers.append(tracker)
    if guide is None:
        for f in range(scene.frame_end + 1):
            scene.frame_set(f)
            positions = np.vstack([curve_controls(deform, chain)[0] for chain in (FRONT, TAIL)])
            for obj, pos in zip(trackers, positions):
                obj.location = pos
                obj.keyframe_insert(data_path="location", frame=f, group="Reference motion")
    else:
        for tracker, pos in zip(trackers, guide["points"]):
            tracker.location = pos

    def spec_keys():
        for key in clip["keyframes"]:
            positions = np.array(key["spine"] + key["tail"]) * guide["length"]
            for ctrl, v in zip(controls, positions):
                ctrl.location = v
                ctrl.keyframe_insert(data_path="location", frame=key["t"] / clip["duration"] * scene.frame_end,
                                     group="Authored IK")
        scene.frame_set(0)

    if guide is not None and not apply_spec:
        spec_keys()
    correctors = {}
    for name in NAMES:
        helper = bpy.data.objects.new("Correction " + name, None)
        tech.objects.link(helper)
        helper.hide_set(True)
        c = helper.constraints.new("COPY_TRANSFORMS")
        c.target = solver
        c.subtarget = name
        c.mix_mode = "BEFORE_FULL"
        correctors[name] = helper

    previous = {}
    for frame in range(1 if apply_spec else scene.frame_end + 1):
        scene.frame_set(frame)
        w = deform.matrix_world
        for name, helper in correctors.items():
            solved = solver.matrix_world @ solver.pose.bones[name].matrix
            desired = w @ deform.pose.bones[name].matrix
            previous[name] = key_transform(helper, solved.inverted() @ desired, frame, previous.get(name))
    for name, helper in correctors.items():
        c = deform.pose.bones[name].constraints.new("COPY_TRANSFORMS")
        c.name = "Editable spline pose"
        c.target = helper
    if apply_spec:
        spec_keys()
    scene.frame_set(0)
    solver.hide_set(True)
    deform.hide_set(True)
    for path in paths:
        path.hide_set(True)
    return controls


def held_guide(deform):
    halves = [curve_controls(deform, chain) for chain in (FRONT, TAIL)]
    return {"points": np.vstack([p for p, _ in halves]), "length": sum(l for _, l in halves),
            "basis": {b.name: b.matrix_basis.copy() for b in deform.pose.bones}}


def raw_ik(clip, specs, system_python):
    source = ANIMS / (clip["from_state"] + ".glb")
    scene, rig = load_scene(source, clip, hold=True)
    guide = held_guide(rig)
    make_controls(scene, rig, clip, guide, apply_spec=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "raw.glb"
        raw.write_bytes(evaluated_clip(scene, rig))
        finish = (
            "from pathlib import Path; import json, sys;"
            "from transition_bridge import finalize;"
            "raw, specs, clip_id, output = sys.argv[1:];"
            "clips = json.loads(Path(specs).read_text(encoding='utf-8'))['clips'];"
            "clip = next(c for c in clips if c['clip_id'] == clip_id);"
            "Path(output).write_bytes(finalize(Path(raw).read_bytes(), clip))"
        )
        subprocess.run([system_python, "-c", finish, str(raw), str(specs), clip["clip_id"],
                        str(ANIMS / (clip["clip_id"] + ".glb"))], cwd=TOOLS, check=True)
    return guide


def export_current(output):
    scene = bpy.context.scene
    output = Path(output).resolve()
    packed = evaluated_clip(scene, bpy.data.objects[scene["deform_rig"]])
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(packed)
    print("Exported", scene["clip_id"], "to", output)


EXPORT_TEXT = """# 运行脚本 / Alt-P：以当前网格骨架的实际姿态导出到本工程旁的 exports 目录。
# 在 3D 视图选择 Spine / Tail 彩色球，G 移动，I 插入关键帧。
# 时间线第 0 帧为过渡起点。隐藏的参考动画和校正骨保留原始动作。
import bpy, runpy
from pathlib import Path
here = Path(bpy.data.filepath).resolve().parent
tools = here.parent / "tools" / "build_blender_transitions.py"
module = runpy.run_path(str(tools), run_name="dragon_export")
module["export_current"](here / "exports" / (bpy.context.scene["clip_id"] + ".glb"))
"""


def save_work(scene, rig, controls, clip):
    scene.frame_set(scene.frame_end // 2)
    for obj in bpy.context.selected_objects:
        obj.select_set(False)
    selected = controls[5]
    selected.select_set(True)
    bpy.context.view_layer.objects.active = selected
    text = bpy.data.texts.new("一键导出 GLB.py")
    text.write(EXPORT_TEXT)
    points = [rig.matrix_world @ b.head for b in rig.pose.bones]
    center = sum(points, Vector()) / len(points)
    eye = Vector((1, -.55, .42))
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                view = area.spaces.active
                view.region_3d.view_distance = 42
                view.region_3d.view_location = center
                view.region_3d.view_rotation = eye.to_track_quat("Z", "Y")
                view.clip_end = 500
                view.shading.color_type = "TEXTURE"
                view.overlay.show_relationship_lines = False
            elif area.type == "TEXT_EDITOR":
                area.spaces.active.text = text
    for k in clip.get("keyframes", []):
        scene.timeline_markers.new(k.get("beat", "IK"), frame=round(k["t"] / clip["duration"] * scene.frame_end))
    scene.frame_set(0)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(WORK / (clip["clip_id"] + ".blend")), compress=True)


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--specs", type=Path)
    args.add_argument("--export", type=Path)
    args.add_argument("--only", action="append", help="Build only the named clip (repeatable)")
    args.add_argument("--system-python", default=shutil.which("python"), help="Python with SciPy")
    args.add_argument("--roundtrip", type=Path, help="Reopen every selected .blend and export here")
    opt = args.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    if opt.export:
        export_current(opt.export)
        return
    repo_root = next(p for p in Path(__file__).resolve().parents if (p / "tasks").is_dir())
    task = repo_root / "tasks/2026-12-02-Godot龙形Boss状态机试映台"
    specs = (opt.specs or task / "_local/transition_ref/transition_specs.json").resolve()
    clips = json.loads(specs.read_text(encoding="utf-8"))["clips"]
    WORK.mkdir(exist_ok=True)
    (WORK / ".gdignore").touch()
    chosen = [clip for clip in clips if not opt.only or clip["clip_id"] in opt.only]
    if not chosen or (opt.only and set(opt.only) - {clip["clip_id"] for clip in chosen}):
        raise ValueError("Unknown or empty clip selection")
    for clip in chosen:
        key = clip["clip_id"]
        if opt.roundtrip:
            bpy.ops.wm.open_mainfile(filepath=str(WORK / (key + ".blend")))
            export_current(opt.roundtrip / (key + ".glb"))
            continue
        guide = None
        if clip["channel"] == "blender_spline_ik":
            guide = raw_ik(clip, specs, opt.system_python)
        scene, rig = load_scene(ANIMS / (key + ".glb"), clip)
        controls = make_controls(scene, rig, clip, guide)
        save_work(scene, rig, controls, clip)


if __name__ == "__main__":
    main()
