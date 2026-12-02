"""Bake a separate head-stabilized, low-altitude cruise for the sandbox dragon."""
import numpy as np
from scipy.spatial.transform import Rotation

from author_clips import ASSETS, FRONT, TAIL, bake, unpack_glb
from dragon_curve import ChainSource
from skin_clearance import skinned_floor


def author():
    model = ChainSource(ASSETS / "models/L_龙盘旋.glb", [])
    names = [node["name"] for node in model.nodes]
    model.chain = list(range(len(names)))
    rest = dict(zip(names, model.sample({"channels": []}, np.array([0]))[0]))
    head, hip = rest[FRONT[-1]], rest[FRONT[0]]
    # Fold the elbows and hocks into a trailing silhouette. Specify segment
    # directions in bind-world axes, then attach each fold to its moving trunk.
    folds = {}
    for side, sign in [("L", 1), ("R", -1)]:
        for parent, child, direction, anchor in [
            ("UpperArm", "Forearm", [.20, -.20, 1], FRONT[7]),
            ("Forearm", "Hand", [.10, -.35, .94], FRONT[7]),
            ("Thigh", "Calf", [.14, -.43, .89], FRONT[1]),
            ("Calf", "HorseLink", [.12, .14, .98], FRONT[1]),
            ("HorseLink", "Foot", [.08, -.46, .88], FRONT[1]),
        ]:
            prefix = f"Bip001 {side} "
            src = rest[prefix + child] - rest[prefix + parent]
            dst = np.array(direction) * [sign, 1, 1]
            rotation, _ = Rotation.align_vectors([dst / np.linalg.norm(dst)], [src / np.linalg.norm(src)])
            folds[prefix + parent] = anchor, rotation
        for part, anchor in [("Hand", FRONT[7]), ("Foot", FRONT[1])]:
            folds[f"Bip001 {side} {part}"] = anchor, Rotation.from_euler("YX", [sign * 157, 8], degrees=True)

    poses = []
    frames = 18  # 0.60 s at the rig's native 30 fps
    for frame in range(frames + 1):
        phase = 2 * np.pi * (frame % frames) / frames
        angles = {}
        # Specify lateral displacement at the joints. Increasing rotations
        # alone can cancel by the tip when integrated down a long chain.
        def lateral(distance):
            amplitude = np.interp(distance, [0, 4, 11, 20, 28], [.012, .08, 1.05, 1.65, 2.65])
            return amplitude * np.sin(phase - 2 * np.pi * distance / 18.0)

        children = dict(zip(FRONT, FRONT[1:])) | dict(zip(TAIL, TAIL[1:]))
        for name in FRONT + TAIL:
            distance = rest[name][2] - head[2]
            span = rest[children[name]][2] - rest[name][2] if name in children else .45
            slope = (lateral(distance + span) - lateral(distance)) / span
            yaw = np.rad2deg(np.arcsin(np.clip(slope, -.92, .92)))
            pitch = np.interp(distance, [0, 3, 7, 12, 28], [-3.5, -5, -1.5, 0, 0])
            angles[name] = [yaw, pitch, .07 * yaw]
        def rotation(name):
            return Rotation.from_euler("YXZ", angles[name], degrees=True)
        for name, (anchor, fold) in folds.items():
            angles[name] = (rotation(anchor) * fold).as_euler("YXZ", degrees=True)
        # Integrate the hip-to-head branch backwards so lateral waist impulses
        # do not drag the entire face off the target.
        head_at = hip + sum(rotation(a).apply(rest[b] - rest[a]) for a, b in zip(FRONT, FRONT[1:]))
        shift = np.array([head[0] - head_at[0], .016 * np.cos(2 * phase), head[2] - head_at[2]])
        poses.append((angles, shift))
    clip = "Move_Approach_LowCruise"
    def packed():
        return bake(model.doc, model.data, clip, frames, poses)
    ground = skinned_floor(*unpack_glb(packed()))
    for _, shift in poses:
        shift[1] += .22 - ground.min()
    result = ASSETS / "anims" / (clip + ".glb")
    result.write_bytes(packed())
    print(result)


if __name__ == "__main__":
    author()
