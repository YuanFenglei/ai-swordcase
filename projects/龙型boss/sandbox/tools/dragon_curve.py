"""Sample a glTF main chain in world space and rank windows in body-length units."""
from functools import cache
import numpy as np
from scipy.spatial.transform import Rotation, Slerp

from author_clips import read_glb

KJL = (["head"] + [f"neck_{i:02}" for i in range(9, 0, -1)]
       + [f"spine_{i:02}" for i in range(10, 0, -1)] + ["pelvis"]
       + [f"weiba_{i:02}" for i in range(1, 14)] + [f"WeiBa_{i}" for i in range(18, 23)])
CHINESE = [f"drgon_0{i}" for i in range(25, 2, -1)]


class ChainSource:
    def __init__(self, path, names):
        self.path = path
        self.doc, self.data = read_glb(path)
        self.nodes = self.doc["nodes"]
        named = {n.get("name"): i for i, n in enumerate(self.nodes)}
        self.chain = [named[name] for name in names]
        self.parents = {c: i for i, n in enumerate(self.nodes) for c in n.get("children", [])}

    def values(self, index):
        acc = self.doc["accessors"][index]
        view = self.doc["bufferViews"][acc["bufferView"]]
        width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[acc["type"]]
        assert acc["componentType"] == 5126
        return np.ndarray((acc["count"], width), dtype="<f4", buffer=self.data,
                          offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                          strides=(view.get("byteStride", 4 * width), 4))

    def duration(self, animation):
        return max(self.doc["accessors"][s["input"]]["max"][0] for s in animation["samplers"])

    def sample(self, animation, times):
        tracks = {(c["target"]["node"], c["target"]["path"]): animation["samplers"][c["sampler"]]
                  for c in animation["channels"]}

        def sample_track(i, prop, default):
            track = tracks.get((i, prop))
            if track is None:
                return np.broadcast_to(self.nodes[i].get(prop, default), (len(times), len(default)))
            t = self.values(track["input"]).ravel()
            v = self.values(track["output"])
            evaluate = np.clip(times, t[0], t[-1])
            if track.get("interpolation") == "STEP" or len(t) == 1:
                return v[np.searchsorted(t, evaluate, side="right") - 1]
            if track.get("interpolation", "LINEAR") != "LINEAR":
                raise ValueError("Unsupported source interpolation")
            if prop == "rotation":
                return Slerp(t, Rotation.from_quat(v))(evaluate).as_quat()
            return np.column_stack([np.interp(evaluate, t, col) for col in v.T])

        @cache
        def world(i):
            if "matrix" in self.nodes[i]:
                m = np.broadcast_to(np.array(self.nodes[i]["matrix"]).reshape(4, 4).T,
                                    (len(times), 4, 4))
            else:
                m = np.tile(np.eye(4), (len(times), 1, 1))
                m[:, :3, :3] = (Rotation.from_quat(sample_track(i, "rotation", [0, 0, 0, 1])).as_matrix()
                                 * sample_track(i, "scale", [1, 1, 1])[:, None, :])
                m[:, :3, 3] = sample_track(i, "translation", [0, 0, 0])
            return world(self.parents[i]) @ m if i in self.parents else m

        return np.stack([world(i)[:, :3, 3] for i in self.chain], axis=1)


def features(points, fps):
    size = np.median(np.linalg.norm(np.diff(points, axis=1), axis=2).sum(axis=1))
    p = points / size
    center = p.mean(axis=1)
    head, tail = p[:, 0], p[:, -1]
    def turn(v):
        unit = v / np.maximum(1e-8, np.linalg.norm(v, axis=1)[:, None])
        return np.r_[0, np.arccos(np.clip((unit[1:] * unit[:-1]).sum(axis=1), -1, 1)) * fps]
    return dict(height=center[:, 1], speed=np.linalg.norm(np.gradient(center[:, [0, 2]], axis=0), axis=1)*fps,
                head_y=head[:, 1], tail_y=tail[:, 1], head_turn=turn(head - p[:, 3]),
                tail_turn=turn(tail - p[:, -4]), head_speed=np.linalg.norm(np.gradient(head, axis=0), axis=1)*fps,
                tail_speed=np.linalg.norm(np.gradient(tail[:, [0, 2]], axis=0), axis=1)*fps)


# Source windows are hypotheses based on measurable silhouettes, independent of the tutorial's timecode.
WINDOWS = {"Idle_Air": 4., "Move_Approach": 2., "Atk_Bite": 1.8, "Atk_TailWhip_Air": 2.2,
           "Atk_DragonSpin": 2.8, "Atk_ComboRush": 3., "Atk_LightningCast": 2.6,
           "Trans_DiveLand": 1.1, "Trans_Takeoff": 1.2, "Trans_Phase2Roar": 1.8}


def rate(slot, w):
    h, t = w["head_y"], w["tail_y"]
    if slot == "Idle_Air":
        return np.mean(w["tail_turn"]) * .12 - abs(h[0]-h[-1]) - np.std(w["speed"])
    if slot == "Move_Approach":
        return w["speed"].mean()
    if slot == "Atk_Bite":
        return w["head_speed"].max() + h[0]-h.min()
    if slot == "Atk_TailWhip_Air":
        return np.max(np.maximum.accumulate(t)-t) + np.max(w["tail_turn"]) * .015
    if slot == "Atk_DragonSpin":
        return np.mean(w["tail_speed"]) + .08 * np.mean(w["tail_turn"])
    if slot == "Atk_ComboRush":
        return .5*np.std(w["head_speed"]) + np.mean(w["head_speed"]) + np.std(h)
    if slot == "Atk_LightningCast":
        return (h-w["height"]).mean() - np.mean(w["speed"])
    if slot == "Trans_DiveLand":
        return w["height"][0] - w["height"][-1]
    if slot == "Trans_Takeoff":
        return w["height"][-1] - w["height"][0]
    return h[-1]-h[0] + (h-w["height"]).max()


def scan(sources):
    fps = 12
    best, summaries = {}, []
    for source in sources:
        for i, anim in enumerate(source.doc["animations"]):
            duration = source.duration(anim)
            times = np.arange(int(duration * fps) + 1) / fps
            feat = features(source.sample(anim, times), fps)
            summaries.append(dict(file=source.path.name, animation=anim["name"], seconds=duration,
                                  ranges={k: np.round([v.min(), v.max()], 4).tolist() for k,v in feat.items()}))
            for slot, seconds in WINDOWS.items():
                if (slot == "Idle_Air") != (source.path.name == "Chinese_dragon_57s.glb"):
                    continue
                n = round(seconds * fps)
                for j in range(0, len(times) - n - 1, 3):
                    w = {k:v[j:j+n+1] for k,v in feat.items()}
                    score = float(rate(slot, w))
                    if slot not in best or score > best[slot]["score"]:
                        best[slot] = dict(file=source.path.name, animation=anim["name"], index=i,
                                          start=times[j], end=times[j]+seconds, score=score,
                                          ranges={k: np.round([v.min(),v.max()],4).tolist() for k,v in w.items()})
    return dict(scan_fps=fps, units="body lengths, seconds, radians", animations=summaries, selected=best)
