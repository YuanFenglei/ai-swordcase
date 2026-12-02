"""Author the handbook's ground actions on the 94-joint dragon and bake 30 fps GLBs."""

from dataclasses import astuple, dataclass
from functools import cache


import numpy as np
from scipy.spatial.transform import Rotation

from author_clips import ASSETS, FPS, FRONT, TAIL, add_accessor, bake, pack_glb, read_glb, unpack_glb
from skin_clearance import skinned_floor
from transition_bridge import tracks

FRAMES = {"Idle_Ground": 132, "Atk_TailSweep": 90, "Recovery_Pant": 114,
          "Stagger_Down": 114, "Trans_SweepPrep": 30, "Trans_SweepToPant": 36,
          "Trans_StaggerBreak": 30, "Trans_RecoverStand": 45}
GRID = -.10
TAU = 2 * np.pi


def ramp(t, a, b):
    s = np.clip((t - a) / (b - a), 0, 1)
    return s * s * (3 - 2 * s)


def curve(t, *keys):
    for (start, low), (end, high) in zip(keys, keys[1:]):
        if t <= end:
            return low + (high - low) * ramp(t, start, end)
    return keys[-1][1]


@dataclass
class Posture:
    front: np.ndarray
    tail: np.ndarray
    hip: np.ndarray
    fall: float = 0.
    slip: float = 0.
    scrabble: float = 0.
    jaw: float = 0.
    whisker: float = 0.


def mix(a, b, w):
    return Posture(*(x + (y - x) * w for x, y in zip(astuple(a), astuple(b))))


def angles(yaw, pitch, roll=0.):
    return np.column_stack(np.broadcast_arrays(yaw, pitch, roll)).astype(float)


def ground_idle(t):
    phase = t * TAU / 4.4
    front = angles([2, 13, 23, 19, 2, -21, -31, -24, -12, 7, 11],
                   [0, -2, -3, -2, 2, 5, 11, 32, 39, 25, 7])
    front[4:, 1] += np.sin(phase) * np.array([.5, .7, 1, 2, 4, 3, 2])
    front[7:, 0] += np.sin(phase) * np.array([3, 5, 8, 11])
    tail = angles([-22, -53, -78, -102, -130, -151, -168, -185, -191],
                  [1.4, 2.9, 5, 2, 3, 2, 0, 1, 0])
    tail[5:, 0] += (np.sin(phase - np.arange(4) * .24) - np.sin(-np.arange(4) * .24)) * [1, 2, 4, 7]
    return Posture(front, tail, np.array([0., -.24, -1.6]), whisker=np.sin(phase))


def wound():
    p = ground_idle(0.)
    p.front[5:, 0] += [3, 7, 13, 29, 39, 45]
    p.front[7:, 1] -= [15, 21, 17, 13]
    p.tail[:, 0] = [-77, -105, -122, -138, -151, -162, -177, -191, -202]
    return p


def sweep(t):
    p = wound()
    # The first 0.7 seconds close the last few degrees of coil. The lash
    # travels from the hip to the tip over 0.15 seconds, then rings down.
    for i in range(9):
        delay = .019 * i
        s = t - delay
        p.tail[i, 0] += curve(s, (0, 0), (.63, -8), (.70, -8),
                              (1.25, [166, 208, 232, 252, 273, 294, 311, 332, 350][i]),
                              (1.52, [179, 227, 256, 275, 293, 314, 331, 350, 366][i]),
                              (2.00, [166, 217, 240, 263, 282, 302, 318, 333, 349][i]),
                              (2.75, [171, 221, 245, 268, 288, 305, 320, 336, 349][i]))
    transfer = ramp(t, .59, 1.30)
    p.front[5:, 0] -= transfer * np.array([4, 9, 20, 44, 56, 64])
    p.front[7:, 1] += transfer * np.array([4, 6, 6, 5])
    p.whisker = -2.2 * np.sin(np.pi * ramp(t, .62, 1.5))
    return p


def pant(t):
    p = sweep(3.)
    p.front[:, 1] = [0, -3, -5, -3, 2, 6, 9, 6, 2, 0, 4]
    # An asymmetric breath: long gathering inhale and short heavy exhale.
    cycle = t / .95
    breath = np.sin(TAU * cycle - .38 * np.sin(TAU * cycle))
    p.front[4:, 1] += breath * np.array([.4, 1.2, 2.6, 5.1, 4.8, 2.6, 2.1])
    p.front[7:, 0] -= [3, 5, 10, 12]
    p.hip[1] -= .04
    p.jaw = 9. + 3.5 * breath
    p.tail[6:, 0] += np.sin(TAU * t / 1.9) * np.array([1, 1.5, 2])
    p.whisker = -1. + .55 * breath
    return p


def reeling():
    p = pant(0.)
    p.front[:, 1] += [0, 0, 0, 1, 3, 7, 10, 18, 24, 26, 18]
    p.front[:, 2] = np.linspace(16, 35, 11)
    p.hip += [-.24, .04, .14]
    p.fall, p.slip, p.jaw = .17, .6, 18.
    return p


def on_side():
    p = pant(0.)
    p.front = angles([3, 13, 20, 16, 1, -17, -24, -19, -27, -33, -38],
                     [0, 0, 0, 1, -2, -1, 2, 14, 15, 10, 3],
                     [86, 96, 104, 113, 118, 119, 114, 106, 99, 92, 88])
    p.tail[:, 2] = [88, 79, 64, 54, 42, 35, 22, 13, 9]
    p.tail[:, 1] = [0, 1, 2, 1, 1, 2, 0, 1, 0]
    p.hip += [-.82, -.20, .31]
    p.fall, p.slip, p.jaw, p.whisker = 1., 1., 9., -.6
    return p


def down(t):
    drop = curve(t, (0, 0), (.24, .12), (.67, 1.), (.82, .91), (1.02, 1.))
    p = mix(reeling(), on_side(), drop)
    struggle = np.sin(2. * TAU * t) * (ramp(t, .85, 1.20) - ramp(t, 2.0, 2.5))
    attempt = np.sin(np.pi * ramp(t, 2.5, 3.55))
    p.front[6:, 0] += struggle * np.array([2, 3, 7, 9, 12])
    p.front[:7, 2] -= attempt * np.array([20, 17, 11, 9, 6, 4, 2])
    p.tail[:, 1] -= (1 - ramp(t, .80, 1.35)) * np.sin(np.pi * ramp(t, .51, 1.12)) * np.linspace(0, 12, 9)
    p.scrabble = struggle + .5 * attempt
    return p


def posture(clip, t):
    if clip == "Idle_Ground":
        return ground_idle(t)
    if clip == "Atk_TailSweep":
        return sweep(t)
    if clip == "Recovery_Pant":
        return pant(t)
    if clip == "Stagger_Down":
        return down(t)
    if clip == "Trans_SweepPrep":
        return mix(ground_idle(0), wound(), ramp(t, .04, .96))
    if clip == "Trans_SweepToPant":
        p = mix(sweep(3.), pant(0), ramp(t, .08, 1.14))
        p.front[7:, 1] -= np.sin(np.pi * ramp(t, .24, 1.14)) * np.array([3, 5, 5, 2])
        return p
    if clip == "Trans_StaggerBreak":
        p = mix(pant(3.8), reeling(), ramp(t, .08, .96))
        hit = np.sin(np.pi * ramp(t, .08, .54))
        p.front[5:, 1] += hit * np.array([3, 6, 8, 12, 16, 19])
        p.jaw += hit * 12
        return p
    if clip == "Trans_RecoverStand":
        p = mix(down(3.8), ground_idle(0), ramp(t, .08, 1.35))
        p.scrabble += np.sin(np.pi * ramp(t, .02, .38))
        shake = np.sin(TAU * 2 * np.clip((t - .70) / .69, 0, 1)) * np.sin(np.pi * ramp(t, .70, 1.39))
        p.front[8:, 0] += shake * np.array([7, 18, 33])
        p.whisker += 2 * shake
        return p
    raise KeyError(clip)


def rotate_along(reference, goal):
    """Shortest rotation between two vectors, preserving limb twist."""
    v, w = reference / np.linalg.norm(reference), goal / np.linalg.norm(goal)
    axis = np.cross(v, w)
    length = np.linalg.norm(axis)
    return Rotation.from_rotvec(axis * (np.arctan2(length, v @ w) / max(1e-9, length)))


class GroundRig:
    def __init__(self, doc):
        nodes = doc["nodes"]
        self.parents = {nodes[c]["name"]: n["name"] for n in nodes for c in n.get("children", [])}
        named = {n["name"]: n for n in nodes}

        @cache
        def world(name):
            n = named[name]
            m = np.eye(4)
            m[:3, :3] = Rotation.from_quat(n.get("rotation", [0, 0, 0, 1])).as_matrix() * n.get("scale", [1]*3)
            m[:3, 3] = n.get("translation", [0]*3)
            return world(self.parents[name]) @ m if name in self.parents else m

        self.bind = {name: world(name)[:3, 3] for name in named}
        idle = ground_idle(0)
        upright = self.world_solver(dict(zip(FRONT, idle.front)), idle.hip)
        self.anchors = {}
        for side, sign in (("L", 1), ("R", -1)):
            for root, end in (("UpperArm", "Hand"), ("Thigh", "Foot")):
                stem = f"Bip001 {side} "
                mount, pad = stem + root, stem + end
                anchor = upright(mount) + self.bind[pad] - self.bind[mount]
                anchor[0] += sign * .2
                anchor[1] = self.bind[pad][1] + GRID + (.034 if end == "Hand" else .071)
                self.anchors[pad] = anchor

    def world_solver(self, targets, hip):
        @cache
        def direction(name):
            if name in targets:
                return Rotation.from_euler("YXZ", targets[name], degrees=True)
            parent = self.parents.get(name)
            return direction(parent) if parent else Rotation.identity()

        @cache
        def joint(name):
            if name == FRONT[0]:
                return self.bind[name] + hip
            parent = self.parents[name]
            return joint(parent) + direction(parent).apply(self.bind[name] - self.bind[parent])
        return joint

    def pose(self, p):
        targets = dict(zip(FRONT + TAIL, np.vstack([p.front, p.tail])))
        joint = self.world_solver(targets, p.hip)
        for side, sign in (("L", 1), ("R", -1)):
            for rear in (False, True):
                stem = f"Bip001 {side} "
                names = ("Calf", "HorseLink", "Foot") if rear else ("UpperArm", "Forearm", "Hand")
                a, b, c = (stem + n for n in names)
                if rear:
                    targets[stem + "Thigh"] = np.array([sign * -8., 5., 0.])
                base = joint(a)
                goal = self.anchors[c] + np.array([-.61, 0., .16]) * (p.slip if not rear else 0.)
                axis = goal - base
                distance = np.linalg.norm(axis)
                axis /= distance
                v, w = self.bind[b] - self.bind[a], self.bind[c] - self.bind[b]
                l1, l2 = np.linalg.norm(v), np.linalg.norm(w)
                h = np.clip(distance, abs(l1 - l2) + 1e-5, l1 + l2 - 1e-5)
                along = (l1*l1 - l2*l2 + h*h) / (2*h)
                pole = v - axis * (axis @ v)
                pole /= np.linalg.norm(pole)
                elbow = along * axis + np.sqrt(max(0, l1*l1 - along*along)) * pole
                locked = [rotate_along(v, elbow), rotate_along(w, axis*h - elbow), Rotation.identity()]
                # Once the torso tips over, feet lose their anchors. The lower
                # limbs sweep sideways, upper limbs curl and claw at the air.
                roll = (99 if sign > 0 else -71) + sign * 15 * p.scrabble
                rest_angles = [(sign * 28, 8 + 21*p.scrabble, roll),
                               (-sign * 16, -8 - 12*p.scrabble, roll - sign*28),
                               (sign * 18, 9*p.scrabble, roll + 15)]
                for name, planted, fallen in zip((a, b, c), locked, rest_angles):
                    free = Rotation.from_euler("YXZ", fallen, degrees=True)
                    if sign < 0:
                        # The lower-side pads slide out from under the belly.
                        # Drag the upper leg along the floor, extending the wrist
                        # just above it so the rib cage bears the impact.
                        if name == c:
                            free = Rotation.from_euler("Y", -52., degrees=True)
                        else:
                            segment = v if name == a else w
                            free = rotate_along(segment, np.array([-.85, .36, .45 if name == a else -.40]))
                    rot = planted * Rotation.from_rotvec((planted.inv() * free).as_rotvec() * p.fall)
                    targets[name] = rot.as_euler("YXZ", degrees=True)
                if rear:
                    lower = np.array([sign*8, 8*p.scrabble, roll])
                    if sign < 0:
                        thigh = self.bind[a] - self.bind[stem + "Thigh"]
                        lower = rotate_along(thigh, np.array([-.8, .36, -.45])).as_euler("YXZ", degrees=True)
                    targets[stem + "Thigh"] = (1-p.fall)*targets[stem+"Thigh"] + p.fall*lower
        for j, side in enumerate(("Bone25", "Bone26")):
            targets[side] = p.front[-1].copy()
            targets[side][0] += (-1)**j * 3 * p.whisker
            targets[side][1] += 3 * p.whisker
            targets[side][2] *= 1 - .8 * p.fall
        targets["Bone14"] = p.front[-1] - [0, p.jaw, 0]
        return targets, p.hip


def build():
    base, binary = read_glb(ASSETS / "models/L_龙盘旋.glb")
    out = ASSETS / "prompt_anims"
    out.mkdir(exist_ok=True)
    rig = GroundRig(base)
    for clip, frames in FRAMES.items():
        samples = [rig.pose(posture(clip, f / FPS)) for f in range(frames + 1)]
        doc, encoded = unpack_glb(bake(base, binary, clip, frames, samples))
        buf = bytearray(encoded)
        floor = skinned_floor(doc, buf)
        positions = tracks(doc, buf)["Bip001 Pelvis", "translation"]
        # Project the lowest actual skinned vertex to the visible grid at each
        # authored sample, including whiskers and rolled shoulder at touchdown.
        positions[:, 1] += (GRID + .006 - floor) / base["nodes"][0]["scale"][1]
        if clip == "Trans_RecoverStand":
            # Opposed limb rotations can lower the skin between authored keys.
            # Keep the state joins intact and raise only neighboring samples.
            from copy import deepcopy
            sample_doc, probe = deepcopy(doc), bytearray(buf)
            source = tracks(doc, buf)
            gaps = np.zeros(frames)
            for fraction in (.25, .5, .75):
                for channel in sample_doc["animations"][0]["channels"]:
                    target = channel["target"]
                    prop = target["path"]
                    joint = doc["nodes"][target["node"]]["name"]
                    values = source[joint, prop]
                    subkeys = (1-fraction)*values[:-1] + fraction*values[1:]
                    if prop == "rotation":
                        subkeys /= np.linalg.norm(subkeys, axis=1)[:, None]
                    out_idx = add_accessor(sample_doc, probe, subkeys, "VEC4" if prop == "rotation" else "VEC3")
                    sample_doc["animations"][0]["samplers"][channel["sampler"]]["output"] = out_idx
                gaps = np.maximum(gaps, GRID + .004 - skinned_floor(sample_doc, probe))
            positions[1:-1, 1] += np.maximum(gaps[:-1], gaps[1:]) / base["nodes"][0]["scale"][1]
        packed = pack_glb(doc, buf)
        target = out / (clip + ".glb")
        if not target.exists() or target.read_bytes() != packed:
            target.write_bytes(packed)
        print(clip, frames, "frames", flush=True)


if __name__ == "__main__":
    build()





