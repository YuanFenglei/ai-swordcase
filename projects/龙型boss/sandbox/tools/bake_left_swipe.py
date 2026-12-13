"""Author the grounded foreclaw strike on the original dragon. Coordinates are glTF Y-up."""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation

from author_clips import ASSETS, FRONT, TAIL, bake
from dragon_curve import ChainSource


FRAMES = (0, 8, 21, 26, 31, 36, 43, 56, 70)
CLIP = "Atk_LeftClawSweep"


def curve(keys):
    return PchipInterpolator(FRAMES, np.asarray(keys), axis=0)(np.arange(FRAMES[-1] + 1))


def unit(v):
    return v / np.linalg.norm(v)


def frame_rotation(bind, posed, bind_plane, pose_plane):
    def basis(direction, plane):
        x = unit(direction)
        z = unit(np.cross(x, plane))
        return np.stack((x, np.cross(z, x), z), axis=1)
    return Rotation.from_matrix(basis(posed, pose_plane) @ basis(bind, bind_plane).T)


def solve_limb(rest, out, bones, shoulder, wrist_goal, pole):
    arm, fore, hand = bones
    upper, lower = rest[fore] - rest[arm], rest[hand] - rest[fore]
    a, b = np.linalg.norm(upper), np.linalg.norm(lower)
    axis = unit(wrist_goal - shoulder)
    d = np.clip(np.linalg.norm(wrist_goal - shoulder), abs(a-b) + 0.005, a+b - 0.005)
    h = (a*a - b*b + d*d) / (2*d)
    elbow = shoulder + axis*h + unit(pole - axis*np.dot(pole, axis))*np.sqrt(max(0, a*a-h*h))
    wrist = shoulder + axis*d
    bind_normal = np.cross(upper, lower)
    normal = np.cross(elbow - shoulder, wrist - elbow)
    out[arm] = frame_rotation(upper, elbow - shoulder, bind_normal, normal)
    out[fore] = frame_rotation(lower, wrist - elbow, bind_normal, normal)
    return wrist


def make_clip(destination):
    model = ChainSource(next((ASSETS / "models").glob("*.glb")), [])
    model.chain = list(range(len(model.nodes)))
    points = model.sample({"channels": []}, np.array([0.0]))[0]
    rest = {node["name"]: p for node, p in zip(model.nodes, points)}
    load = curve([0, .09, .94, 1, -.68, -1, -.74, .12, 0])
    drop = curve([0, .10, .80, .66, .10, .53, .76, .30, 0])
    lift = curve([0, .02, .82, 1, .68, .38, .25, .05, 0])
    # Absolute positions in the stage, relative to the left shoulder's start position.
    reach = curve([[.37,-.94,.37], [.41,-.9,.38], [1.14,.16,.57], [1.23,.46,.42],
                   [1.32,.20,-.93], [.33,-.13,-1.44], [.06,-.27,-1.29],
                   [.83,-.59,-.15], [.37,-.94,.37]])
    palm = curve([[0,0,0], [-4,0,-3], [-59,22,-49], [-77,29,-65], [-10,-9,-46],
                  [39,-18,-27], [49,-13,-18], [6,5,-6], [0,0,0]])
    spread = curve([0, -2, -13, -15, 14, 10, -8, -4, 0])
    curl = curve([0, 0, 26, 32, -4, 3, 26, 9, 0])
    # A long, curved silhouette leaves the face raised above the working forelimb.
    yaw = np.array([4,-12,-27,-21,-3,19,23,15,4,-4,-5])
    pitch = np.array([0,1,3,2,-2,-3,-1,14,26,23,4])
    counter_yaw = np.array([0,0,1,3,4,3,-3,-8,7,16,21])
    poses, shoulder_start = [], {}
    actual_wrist, goal_wrist = [], []
    for f in range(FRAMES[-1]+1):
        out = {}
        for i, name in enumerate(FRONT):
            out[name] = Rotation.from_euler("YXZ", [
                yaw[i] + counter_yaw[i]*load[f], pitch[i] - drop[f]*[0,0,1,2,2,1,0,-1,-4,-5,-5][i] + [0,0,0,0,0,0,0,0,4,8,13][i]*load[f],
                load[f]*[0,0,1,3,5,9,13,15,9,4,2][i]], degrees=True)
        # Keep the pelvis over the hind feet. Delay the response along the curled tail.
        for i, name in enumerate(TAIL):
            behind = load[max(0, f-2-i)]
            out[name] = Rotation.from_euler("YXZ", [
                [-17,-39,-69,-94,-124,-153,-166,-168,-152][i] + (3+1.8*i)*behind,
                [2,2,0,-5,-7,-6,-4,0,4][i] + (1+.25*i)*behind, i*.32*behind], degrees=True)
        hip_shift = np.array([-.09*load[f], -.025*drop[f], .055*load[f]])
        world = {FRONT[0]: rest[FRONT[0]] + hip_shift}
        for parent, child in zip(FRONT, FRONT[1:]):
            world[child] = world[parent] + out[parent].apply(rest[child]-rest[parent])
        for side, sign in (("L",1), ("R",-1)):
            pre = "Bip001 " + side + " "
            clav, arm = pre + "Clavicle", pre + "UpperArm"
            collar = world[FRONT[7]] + out[FRONT[7]].apply(rest[clav]-rest[FRONT[7]])
            out[clav] = out[FRONT[7]] * Rotation.from_euler("Y", (22 if sign==1 else -5)*(-load[f]), degrees=True)
            shoulder = collar + out[clav].apply(rest[arm]-rest[clav])
            if f == 0:
                shoulder_start[side] = shoulder.copy()
            if side == "L":
                target = shoulder_start[side] + reach[f]
                pole = np.array([.28 + .24*lift[f], .15, 1.0])
                hand_rotation = Rotation.from_euler("YXZ", palm[f], degrees=True)
            else:
                target = shoulder_start[side] + [-.38, -.94, .32]
                pole = np.array([-.29, .13, 1.0])
                hand_rotation = Rotation.identity()
            wrist = solve_limb(rest, out, (arm,pre+"Forearm",pre+"Hand"), shoulder, target, pole)
            actual_wrist.append(wrist)
            goal_wrist.append(target)
            out[pre+"Hand"] = hand_rotation
            if side == "L":
                for digit, fan in enumerate([-1.2,-.75,.05,.85]):
                    name = pre + "Finger" + str(digit)
                    direction = unit(rest[name+"1"] - rest[name])
                    bend_axis = unit(np.cross(direction, [0.,-1.,0.]))
                    # Swing fingers within the palm, then bend each about its own knuckle.
                    fan_rot = Rotation.from_euler("Y", -fan*spread[f], degrees=True)
                    for bone, angle in ((name, curl[f]*.65), (name+"1", curl[f]*1.6)):
                        out[bone] = hand_rotation * fan_rot * Rotation.from_rotvec(bend_axis*np.deg2rad(angle))
            # The pelvis barely translates. Compensate the three hind segments with
            # a two-link solve above the hock and a fixed final hock-to-ankle vector.
            thigh, calf, hock, foot = (pre+s for s in ("Thigh","Calf","HorseLink","Foot"))
            hip = world[FRONT[1]] + out[FRONT[1]].apply(rest[thigh]-rest[FRONT[1]])
            if f == 0:
                # Match the lowest hind toe pad to the planted foreclaw's skin height.
                shoulder_start[foot] = hip + rest[foot] - rest[thigh] - [0,.03445,0]
            ankle = shoulder_start[foot]
            solve_limb(rest, out, (thigh,calf,hock), hip, ankle - (rest[foot]-rest[hock]), np.array([.13*sign,-.55,-1]))
            out[hock] = out[foot] = Rotation.identity()
        poses.append(({name:r.as_euler("YXZ", degrees=True) for name,r in out.items()}, hip_shift))
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(bake(model.doc,model.data,CLIP,FRAMES[-1],poses))
    error = np.linalg.norm(np.array(actual_wrist)-goal_wrist, axis=1).reshape(-1,2)
    print("Maximum left / right wrist target error:", error.max(axis=0).round(5))


if __name__ == "__main__":
    make_clip(ASSETS / "anims" / (CLIP + ".glb"))
