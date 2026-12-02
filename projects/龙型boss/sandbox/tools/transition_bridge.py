"""Join a sampled target-rig clip to its two states in local joint space."""
import numpy as np
from scipy.spatial.transform import Rotation

from author_clips import ASSETS, FPS, add_accessor, pack_glb, read_glb, unpack_glb
from skin_clearance import skinned_floor, smooth_clearance

DEFAULTS = {"translation": [0., 0., 0.], "rotation": [0., 0., 0., 1.], "scale": [1., 1., 1.]}


def tracks(doc, binary):
    animation = doc["animations"][0]
    result = {}
    for channel in animation["channels"]:
        node = doc["nodes"][channel["target"]["node"]]
        prop = channel["target"]["path"]
        sampler = animation["samplers"][channel["sampler"]]
        a = doc["accessors"][sampler["output"]]
        v = doc["bufferViews"][a["bufferView"]]
        width = len(DEFAULTS[prop])
        result[node["name"], prop] = np.ndarray(
            (a["count"], width), "<f4", buffer=binary,
            offset=v.get("byteOffset", 0) + a.get("byteOffset", 0),
            strides=(v.get("byteStride", width * 4), 4))
    return result


def blend_endpoint(samples, endpoint, weights, rotation):
    # All rotations follow the shortest arc even when the source crosses 180 degrees.
    if rotation:
        start = Rotation.from_quat(endpoint)
        delta = (start.inv() * Rotation.from_quat(samples)).as_rotvec()
        return (start * Rotation.from_rotvec(weights[:, None] * delta)).as_quat()
    return endpoint + (samples - endpoint) * weights[:, None]


def finalize(packed, clip, *, bridge=True):
    doc, data = unpack_glb(packed)
    working = tracks(doc, data)
    n = max(len(values) for values in working.values())
    if n < 13 or any(len(v) not in (1, n) for v in working.values()):
        raise ValueError("Transition requires synchronized 30 fps pose samples")
    base, original = read_glb(ASSETS / "models" / "L_龙盘旋.glb")
    nodes = {node["name"]: i for i, node in enumerate(base["nodes"])}
    base["animations"] = [{"name": clip["clip_id"], "channels": [], "samplers": []}]
    anim = base["animations"][0]
    payload = bytearray(original)
    times = add_accessor(base, payload, np.arange(n) / FPS, "SCALAR")
    endposes = []
    if bridge:
        for state, frame in ((clip["from_state"], -1), (clip["to_state"], 0)):
            data = tracks(*read_glb(ASSETS / "anims" / (state + ".glb")))
            endposes.append({k: samples[frame] for k, samples in data.items()})
    keys = set(working)
    for pose in endposes:
        keys.update(pose)
    keys.add(("Bip001 Pelvis", "translation"))
    phase = np.linspace(0, 1, 6)
    weights = phase ** 2 * (3 - 2 * phase)
    hip_accessor = None
    for name, prop in sorted(keys):
        node = nodes[name]
        rest = np.array(base["nodes"][node].get(prop, DEFAULTS[prop]))
        values = np.broadcast_to(working.get((name, prop), rest), (n, len(rest))).astype(float).copy()
        if bridge and clip["clip_id"] == "Trans_RecoverStand":
            # A spline changes the shape of the body but retains the side-lying
            # roll. Resume weight bearing through the shoulder/hip during the
            # push, leaving the last six frames to settle into the exact stance.
            dest = endposes[1].get((name, prop), rest)
            push = np.clip((np.linspace(0, 1, n)-.16)/.72, 0, 1)
            push = push*push*(3-2*push)
            if prop == "rotation":
                first = Rotation.from_quat(values[0])
                righting = (Rotation.from_quat(dest) * first.inv()).as_rotvec()
                values = (Rotation.from_rotvec(push[:, None]*righting) * Rotation.from_quat(values)).as_quat()
            else:
                values += push[:, None] * (dest-values[0])
        if bridge:
            for pose, section in zip(endposes, [slice(0, 6), slice(-1, -7, -1)]):
                values[section] = blend_endpoint(values[section], pose.get((name, prop), rest),
                                                 weights, prop == "rotation")
        if prop == "rotation":
            signs = np.where(np.sum(values[:-1] * values[1:], axis=1) < 0, -1, 1)
            values[1:] *= np.cumprod(signs)[:, None]
        # Preserve the entire bind skeleton. Omit constant bind tracks.
        if (name, prop) != ("Bip001 Pelvis", "translation") and np.allclose(values, rest, rtol=0, atol=1e-7):
            continue
        out = add_accessor(base, payload, values, "VEC4" if prop == "rotation" else "VEC3")
        if (name, prop) == ("Bip001 Pelvis", "translation"):
            hip_accessor = out
        anim["channels"].append({"sampler": len(anim["samplers"]), "target": {"node": node, "path": prop}})
        anim["samplers"].append({"input": times, "output": out, "interpolation": "LINEAR"})
    floor = skinned_floor(base, payload)
    need = np.maximum(0., -.097 - floor)
    lift = smooth_clearance(floor, np.full(n, -.097), False)
    if bridge:
        # Keep exact endpoints while easing out of the upper-bound floor filter.
        lift[:6] = np.maximum(need[:6], lift[:6] * weights)
        lift[-6:] = np.maximum(need[-6:], lift[-6:] * weights[::-1])
    parent = next(node for node in base["nodes"] if nodes["Bip001 Pelvis"] in node.get("children", []))
    view = base["bufferViews"][base["accessors"][hip_accessor]["bufferView"]]
    hip = np.ndarray((n, 3), "<f4", buffer=payload, offset=view["byteOffset"])
    hip[:, 1] += lift / parent["scale"][1]
    return pack_glb(base, payload)

