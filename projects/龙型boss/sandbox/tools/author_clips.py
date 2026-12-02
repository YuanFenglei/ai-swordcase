"""Bake the sandbox's original dragon poses. Run with Python, NumPy and SciPy."""

import argparse
import copy
import json
import struct
from functools import cache
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation


ASSETS = Path(__file__).resolve().parents[1] / "assets"
FPS = 30
FRONT = ["Bip001 " + name for name in (
    "Pelvis", "Spine", "Spine1", "Spine2", "Spine3", "Spine4", "Spine5",
    "Neck", "Neck1", "Neck2", "Head")]
TAIL = [f"Bone{i}" for i in range(36, 27, -1)]
FOLDED_LIMBS = ["Bip001 R " + name for name in
                ("Thigh", "Calf", "HorseLink", "Foot", "UpperArm", "Forearm", "Hand")]
# Absolute yaw, pitch and roll from bind orientation. The model faces -Z.
STANDING = np.array([
    [0, -12, -24, -22, -2, 18, 30, 21, 0, -16, -14],
    [0, -4, -2, 4, 13, 20, 27, 38, 26, 8, -8],
    [0, -2, -4, -3, 0, 3, 5, 2, 0, -3, -2],
], dtype=float).T
TAIL_REST = np.array([
    [-24, -43, -56, -39, -13, 18, 47, 63, 66],
    [-4, -6, -3, 2, 6, 2, -3, -4, 0],
    [0] * 9,
], dtype=float).T


def envelope(frame, keys):
    """Smooth timing between authored extremes, clamped beyond the last key."""
    for (left, start), (right, end) in zip(keys, keys[1:]):
        if frame <= right:
            u = np.clip((frame - left) / (right - left), 0, 1)
            return start + (end - start) * u * u * (3 - 2 * u)
    return keys[-1][1]


def pose(clip, frame):
    front, tail = STANDING.copy(), TAIL_REST.copy()
    folded = {}
    offset = np.array([0., .28, 0.])
    if clip == "Idle_Base":
        phase = 2 * np.pi * frame / 96
        front[:, 1] += np.linspace(0, 2.8, len(front)) * np.sin(phase)
        tail[:, 0] += 3.5 * (np.sin(phase - np.arange(9) * .38) - np.sin(-np.arange(9) * .38))
        offset[1] += .07 * np.sin(phase)
    elif clip == "Atk_Bite":
        anticipation = envelope(frame, [(0, .78), (15, 1), (21, 0)])
        snap = envelope(frame, [(0, 0), (15, 0), (22, 1), (26, .94), (38, .22), (54, 0)])
        # Coil the neck upright, then straighten from chest to snout.
        front[:, 0] += anticipation * np.array([0, 0, -6, -13, -17, -24, -40, -32, 0, 18, 22])
        front[:, 1] += anticipation * np.array([0, -4, -5, -4, 1, 14, 29, 43, 55, 27, 13])
        front += snap * (np.array([
            [0, -3, -4, 0, 3, 3, 0, -2, -4, -3, -1],
            [0, 1, 2, 3, 3, 4, 5, 0, -4, -8, -11],
            [0] * 11]).T - STANDING)
        offset += np.array([0, -.12, .63]) * anticipation
        offset += np.array([0, .14, -1.72]) * snap
        tail[:, 0] += np.linspace(4, 17, 9) * (anticipation - .8 * snap)
    elif clip == "Atk_TailSweep":
        for i in range(len(tail)):
            delay = .83 * i
            coil = envelope(frame - delay, [(0, .62), (14, 1), (19, 1), (27, 0)])
            lash = envelope(frame - delay, [(0, 0), (18, 0), (28, 1), (34, .95), (51, -.12), (59, 0)])
            tail[i, 0] += (np.linspace(-68, -150, 9)[i] - TAIL_REST[i, 0]) * coil
            tail[i, 0] += (np.linspace(55, 136, 9)[i] - TAIL_REST[i, 0]) * lash
            tail[i, 1] -= (7 + 8 * i / 8) * coil + (4 + 5 * i / 8) * max(0, lash)
        brace = envelope(frame, [(0, 0), (18, 1), (28, -.8), (36, -.6), (60, 0)])
        front[:, 0] += np.array([15, 18, 23, 25, 23, 19, 13, 9, 5, 3, 2]) * brace
        front[:, 2] += np.linspace(12, 3, 11) * brace
    elif clip == "Recovery_Pant":
        slump = envelope(frame, [(0, .76), (11, 1), (63, 1), (84, .86)])
        breath = slump * np.sin(2 * np.pi * (frame - 11) / 23)
        front[:, 1] += slump * np.array([0, 2, 0, -2, -8, -8, -11, -28, -37, -24, -6])
        front[:, 1] += breath * np.array([0, 0, 0, .5, 1, 2, 3.5, 6, 8, 6, 4])
        front[:, 0] += slump * np.linspace(0, -11, 11)
        offset[1] += -.12 * slump + .06 * breath
    elif clip == "Stagger_Down":
        recoil = envelope(frame, [(0, 0), (6, 1), (18, 0)])
        fall = envelope(frame, [(0, .14), (7, .22), (20, 1), (61, 1), (73, .95), (90, .93)])
        impact = envelope(frame, [(0, 0), (19, 0), (25, 1), (37, 0)])
        front[:, 1] += recoil * np.linspace(2, 23, 11)
        front[:, 0] += recoil * np.linspace(0, -23, 11)
        down = np.array([
            [4, -5, -20, -22, 0, 12, 18, 2, -15, -25, -31],
            [0, 0, 0, 0, 2, 2, 3, 0, -2, -5, -5],
            [65, 69, 74, 76, 78, 77, 74, 70, 65, 59, 52],
        ]).T
        front += fall * (down - STANDING)
        front[:, 2] += impact * np.linspace(2, 8, 11)
        tail[:, 2] += fall * np.linspace(62, 4, 9)
        tail[:, 0] += recoil * np.linspace(5, 18, 9) - fall * np.linspace(3, 21, 9)
        tail[:, 1] -= impact * np.linspace(4, 15, 9)
        offset += recoil * np.array([.22, .18, .3]) + fall * np.array([-.76, -.64, .46])
        offset[1] += .20 * np.sin(np.pi * fall)
        # The lower-side legs extend out along the floor as the torso rolls over.
        for name in FOLDED_LIMBS:
            group = 0 if name.endswith(("Thigh", "Calf", "HorseLink", "Foot")) else 7
            folded[name] = (1 - fall) * front[group] + fall * np.array([0, 0, -96])
        folded["Bone26"] = front[-1] - np.array([0, 0, 18 * fall + 7 * impact])
    angles = dict(zip(FRONT + TAIL, np.vstack((front, tail))))
    return angles | folded, offset


def read_glb(path):
    return unpack_glb(path.read_bytes())


def unpack_glb(data):
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), data[28 + size:]


def add_accessor(doc, binary, values, shape):
    data = np.asarray(values, dtype="<f4")
    view = {"buffer": 0, "byteOffset": len(binary), "byteLength": data.nbytes}
    binary.extend(data.tobytes())
    doc["bufferViews"].append(view)
    accessor = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126,
                "count": len(values), "type": shape}
    if shape == "SCALAR":
        accessor.update(min=[float(data.min())], max=[float(data.max())])
    doc["accessors"].append(accessor)
    return len(doc["accessors"]) - 1


def bake(base, original_binary, clip, last_frame, sampled=None):
    doc, binary = copy.deepcopy(base), bytearray(original_binary)
    nodes = doc["nodes"]
    parents = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}
    named = {node["name"]: i for i, node in enumerate(nodes)}
    @cache
    def rest(i):
        local = Rotation.from_quat(nodes[i].get("rotation", [0, 0, 0, 1]))
        return rest(parents[i]) * local if i in parents else local
    if sampled is None:
        sampled = [pose(clip, frame) for frame in range(last_frame + 1)]
    times = add_accessor(doc, binary, np.arange(last_frame + 1) / FPS, "SCALAR")
    animation = {"name": clip, "channels": [], "samplers": []}

    def channel(i, path, samples, shape):
        out = add_accessor(doc, binary, samples, shape)
        animation["channels"].append({"target": {"node": i, "path": path},
                                      "sampler": len(animation["samplers"])})
        animation["samplers"].append({"input": times, "output": out, "interpolation": "LINEAR"})

    # Convert absolute world-space pose directions to local joint rotations.
    # Intermediate unanimated ancestors inherit their nearest authored ancestor's offset.
    global_deltas = {named[name]: Rotation.from_euler("YXZ", [p[name] for p, _ in sampled], degrees=True)
                     for name in sampled[0][0]}
    for i, delta in global_deltas.items():
        parent = parents[i]
        ancestor = parent
        while ancestor in parents and ancestor not in global_deltas:
            ancestor = parents[ancestor]
        parent_delta = global_deltas.get(ancestor, Rotation.identity())
        local = (parent_delta * rest(parent)).inv() * delta * rest(i)
        quats = local.as_quat()
        for frame in range(1, len(quats)):
            if np.dot(quats[frame - 1], quats[frame]) < 0:
                quats[frame] *= -1
        channel(i, "rotation", quats, "VEC4")
    hip = named["Bip001 Pelvis"]
    root_scale = nodes[parents[hip]]["scale"]
    positions = nodes[hip]["translation"] + np.array([offset for _, offset in sampled]) / root_scale
    channel(hip, "translation", positions, "VEC3")
    doc["animations"] = [animation]
    return pack_glb(doc, binary)


def pack_glb(doc, binary):
    doc["buffers"][0]["byteLength"] = len(binary)
    header = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    header += b" " * (-len(header) % 4)
    return (struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(binary))
            + struct.pack("<I4s", len(header), b"JSON") + header
            + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def center_move(source):
    """Prepare the 30 fps retargeted snake clip for an in-place preview loop."""
    doc, original = read_glb(source)
    binary = bytearray(original)
    animation = doc["animations"][0]
    animation["name"] = "Move_Approach"
    for channel in animation["channels"]:
        target = channel["target"]
        prop = target["path"]
        sampler = animation["samplers"][channel["sampler"]]
        accessor = doc["accessors"][sampler["output"]]
        view = doc["bufferViews"][accessor["bufferView"]]
        if prop not in ("translation", "rotation") or sampler["interpolation"] != "LINEAR":
            raise ValueError("Expected the retargeter's translation and rotation tracks")
        width = 4 if prop == "rotation" else 3
        values = np.frombuffer(binary, dtype="<f4", count=accessor["count"] * width,
                               offset=view["byteOffset"] + accessor.get("byteOffset", 0)).reshape(-1, width)
        # Match the first pose AND its outgoing velocity at the end. Only the
        # final six intervals change; interpolate rotations on the unit sphere.
        steps = np.arange(-6, 1)
        blend = np.clip((steps + 6) / 5, 0, 1)
        blend = (blend**2 * (3 - 2 * blend))[:, None]
        if prop == "rotation":
            first, second = Rotation.from_quat(values[:2])
            velocity = (first.inv() * second).as_rotvec()
            target_rots = first * Rotation.from_rotvec(steps[:, None] * velocity)
            original_rots = Rotation.from_quat(values[steps - 1])
            delta = (original_rots.inv() * target_rots).as_rotvec()
            values[steps - 1] = (original_rots * Rotation.from_rotvec(delta * blend)).as_quat()
        else:
            velocity = values[1] - values[0]
            target_pos = values[0] + steps[:, None] * velocity
            values[steps - 1] += blend * (target_pos - values[steps - 1])
        values[-1] = values[0]

        node = doc["nodes"][target["node"]]
        if prop == "translation" and node["name"] == "Bip001 Pelvis":
            # The original root scale is 0.01 metres per file unit.
            planar = values[:, [0, 2]].astype(float)
            planar -= planar[:-1].mean(axis=0)
            planar *= min(1, 45 / np.linalg.norm(planar, axis=1).max())
            values[:, [0, 2]] = np.asarray(node["translation"])[[0, 2]] + planar
            values[:, 1] += 28  # match the original prototypes' 0.28 m hover height
        for field, reduce in (("min", np.min), ("max", np.max)):
            if field in accessor:
                accessor[field] = reduce(values, axis=0).tolist()
    return pack_glb(doc, binary)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--move-source", type=Path, metavar="GLB",
                        help="Only rebuild Move_Approach from the original retargeted snake GLB.")
    parser.add_argument("--kjwl", type=Path, help="Local 511-joint motion reference GLB")
    parser.add_argument("--chinese", type=Path, help="Local 57-second dragon motion reference GLB")
    args = parser.parse_args()
    if args.move_source:
        (ASSETS / "anims/Move_Approach.glb").write_bytes(center_move(args.move_source))
    else:
        base, binary = read_glb(ASSETS / "models" / "L_龙盘旋.glb")
        for clip, frames in {"Idle_Base": 96, "Atk_Bite": 54, "Atk_TailSweep": 66,
                             "Recovery_Pant": 84, "Stagger_Down": 90}.items():
            (ASSETS / "anims" / (clip + ".glb")).write_bytes(bake(base, binary, clip, frames))
        from bake_blueprint import bake_blueprint
        bake_blueprint(base, binary, args.kjwl, args.chinese)


