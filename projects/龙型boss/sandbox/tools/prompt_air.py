"""Author the handbook's P1 animation set on the stage dragon's native rig."""
from functools import cache

import numpy as np
from scipy.spatial.transform import Rotation

from author_clips import ASSETS, FPS, FRONT, TAIL, bake, envelope, read_glb, unpack_glb
from skin_clearance import skinned_floor, smooth_clearance
from transition_bridge import tracks


OUT = ASSETS / "prompt_anims"
MODEL = ASSETS / "models/L_龙盘旋.glb"
DURATIONS = {"Idle_Air": 144, "Atk_Bite": 78, "Atk_TailWhip_Air": 90,
             "Trans_AirToApproach": 33, "Trans_ApproachToAir": 36, "Trans_Coil": 33,
             "Trans_AirFlipPrep": 36, "Trans_BiteRecover": 36}
AXIS = "YXZ"
U = np.linspace(0, 1, len(FRONT))
V = np.linspace(0, 1, len(TAIL))
WHISKERS = [["Bone25", "Bone15", "Bone17", "Bone19", "Bone21"],
            ["Bone26", "Bone16", "Bone18", "Bone20", "Bone22"]]


def orient(angles):
    return Rotation.from_euler(AXIS, angles, degrees=True)


def compose(parent, offsets):
    return (orient(parent) * orient(offsets)).as_euler(AXIS, degrees=True)


def pose(front, tail, offset, tuck=.5, whisk=0, phase=0):
    angles = dict(zip(FRONT + TAIL, np.vstack((front, tail))))
    for side, sign, whiskers in zip(("L", "R"), (1, -1), WHISKERS):
        sway = np.sin(phase + sign * .8)
        for part, anchor, flex, swing in (
                ("UpperArm", 7, -16, 14), ("Forearm", 7, -48, 22),
                ("Hand", 7, -59, 55), ("Thigh", 1, -51, 11), ("Calf", 1, -14, 14),
                ("HorseLink", 1, -49, 16), ("Foot", 1, -48, 46)):
            angles[f"Bip001 {side} {part}"] = compose(front[anchor],
                [sign * swing * tuck, flex * tuck + 2.8 * sway, sign * 7 * tuck])
        for index, bone in enumerate(whiskers):
            delay = np.sin(phase - .4 * index) * (2 + index)
            angles[bone] = compose(front[-1], [sign * (whisk + delay), -.6 * delay, 0])
    return angles, np.asarray(offset, dtype=float)


def idle(t):
    phase = 2*np.pi * (t % 4.8) / 4.8
    # A single travelling orientation wave crosses the hip without a phase
    # jump. The head and chest trace a shallow figure eight above the stage.
    front = np.column_stack((43*np.sin(phase + 3*U),
                             9*np.sin(phase + 3*U) + 16*np.sin(np.pi*U) + 5,
                             11*np.cos(phase + 3*U)))
    tail = np.column_stack(((43+9*V)*np.sin(phase - .13 - 3.6*V),
                            9*np.sin(phase - .13 - 3.6*V) - 4,
                            11*np.cos(phase - .13 - 3.6*V)))
    return pose(front, tail, [1.25*np.sin(phase), 2.85+.17*np.cos(2*phase),
                              -.62*np.sin(2*phase)], .42, phase=phase)


def structure(front_yaw, front_pitch, tail_yaw, tail_pitch, roll, shift, tuck, whisk, phase):
    front = np.column_stack((front_yaw, front_pitch, roll*(.4+.6*U)))
    tail = np.column_stack((tail_yaw, tail_pitch, roll*(1-V)*.4))
    return pose(front, tail, shift, tuck, whisk, phase)


def key(t, *pairs):
    return envelope(t, pairs)


def mix(a, b, weight):
    # Spherical interpolation also handles the tucked cruise wrists near 180°.
    if weight <= 0:
        return a
    if weight >= 1:
        return b
    bones = list(a[0])
    start = orient([a[0][bone] for bone in bones])
    end = orient([b[0][bone] for bone in bones])
    rot = start * Rotation.from_rotvec((start.inv()*end).as_rotvec()*weight)
    return dict(zip(bones, rot.as_euler(AXIS, degrees=True))), (1-weight)*a[1]+weight*b[1]


def bite(t):
    # Unequal waves fold the neck twice while the snout remains on target.
    coil = key(t, (0,.77), (.57,1), (.99,0), (2.6,0))
    drive = key(t, (0,0), (.59,0), (1.09,1), (1.29,1), (1.70,.74), (2.6,.26))
    wrench = key(t,(0,0),(1.18,0),(1.43,1),(1.65,.64),(2.22,-.28),(2.6,-.12))
    neck_curve = np.interp(U,[0,.24,.52,.74,.91,1],[3,29,88,25,-56,-28])
    neck_arch = np.interp(U,[0,.22,.51,.70,.90,1],[0,-7,26,91,22,-28])
    yaw = (1-drive)*(17*np.sin(5*U)+coil*neck_curve) + 46*wrench*U**2
    pitch = 9*np.sin(3*U) + coil*neck_arch - drive*(7+21*U) + 10*wrench*U
    tail_yaw = (31+18*V)*np.sin(3.6*V+.4) + 48*V*np.sin(3.4*t-2.3*V)*drive
    return structure(yaw,pitch,tail_yaw,-8*np.sin(3*V)-13*wrench*V,
                     -21*wrench,[.65*wrench,3.32 + .36*coil,-3.2*drive+.50*coil],
                     .55+.35*coil,8*drive,3*t)


def tail_whip(t):
    lift = key(t,(0,.73),(.77,1),(1.33,0),(3,0))
    hit = key(t,(0,0),(.84,0),(1.38,1),(1.50,1),(1.92,-.30),(2.32,.06),(3,0))
    rebound = key(t,(0,0),(1.48,0),(1.90,1),(2.36,.47),(3,0))
    # In the high arc the tail folds above the torso. During the downstroke
    # the base reverses first, and the tip arrives several frames later.
    tail_pitch = []
    for v in V:
        delay=.10*v
        up = key(t-delay,(0,.73),(.77,1),(1.28,0),(3,0))
        down = key(t-delay,(0,0),(.84,0),(1.33,1),(1.43,1),(1.89,-.30),(2.30,.06),(3,0))
        tail_pitch.append(-6 - up*(38+110*v) + down*(-5+75*v**1.7))
    base = structure(13*np.sin(4*U)+lift*17*U,
                     12*np.sin(np.pi*U) - lift*(12+33*np.sin(np.pi*U)) + 12*hit*U,
                     14*np.sin(4*V) + 14*(1-hit)*V,tail_pitch,
                     19*lift-12*hit,[.28*hit,4.2+.92*lift+.95*rebound,-.43*hit],
                     .66+.3*lift,5*hit,3.5*t)
    return mix(base,idle(t-3),key(t,(0,0),(2.08,0),(3,1)))


@cache
def cruise_cycle():
    # Decode the authored low-cruise clip, including its true wrist and hip
    # transforms, so phase zero is exactly reproducible at both AC boundaries.
    doc,data = read_glb(ASSETS/"anims/Move_Approach_LowCruise.glb")
    channels = tracks(doc,data)
    nodes = doc["nodes"]
    parents = {child:i for i,n in enumerate(nodes) for child in n.get("children",[])}
    @cache
    def world(i, animated):
        node = nodes[i]
        q = node.get("rotation",[0,0,0,1])
        if animated:
            q = channels.get((node["name"],"rotation"),q)
        local = Rotation.from_quat(q)
        return world(parents[i],animated)*local if i in parents else local
    names = set(idle(0)[0])
    sample_count = len(channels[FRONT[0],"translation"])
    angles = {}
    for i,n in enumerate(nodes):
        if n["name"] in names:
            rot = world(i,True)*world(i,False).inv()
            angles[n["name"]] = np.broadcast_to(rot.as_euler(AXIS,degrees=True),(sample_count,3))
    hip = next(i for i,n in enumerate(nodes) if n["name"]==FRONT[0])
    offset = (channels[FRONT[0],"translation"]-nodes[hip]["translation"])*nodes[parents[hip]]["scale"]
    return [({name:keys[f] for name,keys in angles.items()},offset[f]) for f in range(sample_count)]


def cruise(t):
    samples = cruise_cycle()
    f = (t*FPS) % (len(samples)-1)
    i = int(f)
    return mix(samples[i],samples[i+1],f-i)


def transition(name, t, duration):
    u = t/duration
    weight = u*u*(3-2*u)
    pulse = np.sin(np.pi*u)**2
    if name=="Trans_AirToApproach":
        result = mix(idle(t),cruise(t-duration),weight)
        neck, flick, height = -13, 21, -.22
    elif name=="Trans_ApproachToAir":
        result = mix(cruise(t),idle(t-duration),weight)
        neck, flick, height = 24, -13, .34
    elif name=="Trans_Coil":
        result = mix(idle(t),bite(0),weight)
        neck, flick, height = 12, 15, .24
    elif name=="Trans_AirFlipPrep":
        result = mix(cruise(t),tail_whip(0),weight)
        neck, flick, height = -22, 12, .53
    else:
        result = mix(bite(2.6),idle(t-duration),weight)
        neck, flick, height = 31, -30, .50
    if pulse < 1e-10:
        return result
    # Add the individual transition's counteraction in world space to the
    # head accessories as well, so the whisker roots remain on the muzzle.
    angles,shift=result
    for i,bone in enumerate(FRONT):
        angles[bone]=compose(angles[bone],[0,neck*U[i]**2*pulse,0])
    for whiskers in WHISKERS:
        for bone in whiskers:
            angles[bone]=compose(angles[bone],[0,neck*pulse,0])
    for i,bone in enumerate(TAIL):
        angles[bone]=compose(angles[bone],[flick*V[i]*pulse,0,0])
    return angles,shift+[0,height*pulse,0]


def main():
    base,data=read_glb(MODEL)
    OUT.mkdir(exist_ok=True)
    states={"Idle_Air":idle,"Atk_Bite":bite,"Atk_TailWhip_Air":tail_whip}
    # The stage floor sits at -0.10. Measure the skinned silhouette, including
    # the forked fin, before pinning the impact and both transition end poses.
    lifts={}
    anchors={"Trans_AirToApproach":("Idle_Air",None),"Trans_ApproachToAir":(None,"Idle_Air"),
             "Trans_Coil":("Idle_Air","Atk_Bite"),"Trans_AirFlipPrep":(None,"Atk_TailWhip_Air"),
             "Trans_BiteRecover":("Atk_Bite","Idle_Air")}
    for clip,n in DURATIONS.items():
        times=np.arange(n+1)/FPS
        if clip in states:
            samples=[states[clip](t) for t in times]
        else:
            samples=[transition(clip,t,n/FPS) for t in times]
        def packed():
            return bake(base,data,clip,n,samples)
        floor=skinned_floor(*unpack_glb(packed()))
        lift=smooth_clearance(floor,np.full(n+1,.22),clip=="Idle_Air")
        if clip=="Atk_TailWhip_Air":
            contact=np.array([key(t,(0,0),(1.15,0),(1.40,1),(1.50,1),(1.72,0),(3,0)) for t in times])
            lift=(1-contact)*lift+contact*(-.083-floor)
        if clip in anchors:
            a,b=anchors[clip]
            begin=lifts[a][-1] if a else 0
            end=lifts[b][0] if b else 0
            u=times/times[-1]
            lift=np.maximum(lift,begin*(1-u)+end*u)
            lift[0],lift[-1]=begin,end
        # Make a new offset, since cruise poses share their cached first key.
        samples=[(angles,off+[0,dy,0]) for (angles,off),dy in zip(samples,lift)]
        lifts[clip]=lift
        payload=packed()
        checked=skinned_floor(*unpack_glb(payload))
        if checked.min()<-.097:
            raise ValueError(f"{clip} penetrates the stage: {checked.min()}")
        (OUT/(clip+".glb")).write_bytes(payload)
        print(f"{clip}: {n/FPS:.2f}s, skinned floor {checked.min():.3f} .. {checked.max():.3f}",flush=True)


if __name__=="__main__":
    main()
