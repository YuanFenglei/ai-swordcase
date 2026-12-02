"""Bake blueprint clips from body curves and independent pose timing; output only target rig data."""
import json

import numpy as np
from scipy.ndimage import gaussian_filter1d

from author_clips import ASSETS, FPS, FRONT, TAIL, STANDING, TAIL_REST, bake, envelope, unpack_glb
from dragon_curve import CHINESE, KJL, ChainSource
from skin_clearance import skinned_floor, smooth_clearance

# Selected by slice_scan/scan.py, in source seconds; indices are checked against the names.
SLICES = {
    "Idle_Air": ("Take 001", 30.50, 120),
    "Atk_TailWhip_Air": ("AS_LYS_KJLDragon_Atk_06", 5.25, 66),
    "Atk_ComboRush": ("AS_LYS_KJLDragon_Atk_09", 9.25, 90),
    "Atk_LightningCast": ("AS_LYS_KJLDragon_Atk_01", 7.75, 78),
    "Atk_DragonSpin": ("AS_LYS_KJLDragon_Atk_06", 3.00, 84),
}
AUTHORED = dict(Idle_Ground=96, Idle_Enrage=72)


def sample_curve(points, rest):
    """Resample each half by physical arc length, keeping the pelvis attachment fixed."""
    u = np.r_[0., np.cumsum(np.linalg.norm(np.diff(rest, axis=0), axis=1))]
    u /= u[-1]
    out = []
    for p in points:
        lengths = np.r_[0., np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        out.append(np.column_stack([np.interp(u * lengths[-1], lengths, axis) for axis in p.T]))
    return np.array(out)


def retarget(source, target_rest, clip, anim_name, start, frames, *, end=None, anchor=None):
    anim = next(a for a in source.doc["animations"] if a["name"] == anim_name)
    t = np.arange(frames+1) / FPS
    pts = source.sample(anim, start+t if end is None else np.linspace(start,end,frames+1))
    if anchor is None:
        anchor = 9 if clip == "Idle_Air" else KJL.index("pelvis")
    a = sample_curve(pts[:, :anchor+1], target_rest[:11])
    b = sample_curve(pts[:, anchor:], target_rest[10:])
    p = np.concatenate((a, b[:, 1:]), axis=1)
    back = np.diff(p, axis=1)
    # The forward branch poses its child towards the head, the tail branch away from the hip.
    back = back[:, [0,*range(1,10),10,*range(11,19),18]]
    horizontal = np.hypot(back[:,:,0],back[:,:,2])
    yaw = np.unwrap(np.unwrap(np.arctan2(back[:,:,0],back[:,:,2]),axis=1),axis=0)
    # Near-vertical source segments have an ambiguous heading. Keep them upright and
    # compress bends into the target rig's range rather than copying source bone roll.
    yaw -= yaw[0,10].copy()
    pitch = -np.arctan2(back[:,:,1], horizontal)
    angles = np.stack((np.rad2deg(yaw),np.rad2deg(pitch)), axis=-1)
    angles = gaussian_filter1d(angles, 1.7, axis=0, mode="nearest")
    angles = gaussian_filter1d(angles, .75, axis=1, mode="nearest")
    initial = angles[0].copy()
    limits = np.array([95.,47.])
    neutral = np.vstack((STANDING[::-1],TAIL_REST))
    curve = .47 * limits * np.tanh(initial/limits) + limits * np.tanh((angles-initial)/limits)
    if end is not None:
        # The reference dragons can spin around their entire arena. Keep their
        # changing curvature relative to the pelvis while facing the sandbox stage.
        facing = curve[:, 10:11, 0]
        relative = curve[:, :, 0] - facing
        curve[:, :, 0] = 25*np.tanh(facing/55) + 38*np.tanh(relative/65)
        if clip in ("Trans_Takeoff", "Trans_DiveLand", "Trans_Phase2Roar", "Trans_SpinCoil", "Trans_Coil"):
            length = np.linalg.norm(np.diff(pts[0], axis=0), axis=1).sum()
            normalized = pts / length
            head = normalized[:, 0]
            hip = normalized[:, anchor]
            tail = normalized[:, -1]
            neck_y = head[:, 1] - hip[:, 1]
            def unit(signal):
                return np.clip(signal/max(1e-6, np.max(np.abs(signal))), -1, 1)[:, None]
            # The two branches run head->pelvis and pelvis->tail in this array.
            neck = np.linspace(1, 0, 11)
            tip = np.linspace(.08, 1, 9)
            curve[:, :, 0] *= .55
            curve[:, :, 1] = 12*np.tanh(curve[:, :, 1]/30)
            if clip == "Trans_Takeoff":
                # Head leads the rise; the opening tail gradually straightens.
                lead = unit(head[:, 1]-head[0, 1])
                opened = np.linalg.norm(tail-hip, axis=1)
                curve[:, :11, 1] += 26*lead*neck
                curve[:, 11:, 0] += 38*(1-unit(opened-opened[0]))*tip
            elif clip == "Trans_DiveLand":
                speed = -np.gradient(gaussian_filter1d(head[:, 1], 1.5))
                drive = unit(np.maximum(0, speed))
                curve[:, :11, 1] -= 28*drive*np.sin(neck*np.pi*.6)
                curve[:, 11:, 1] -= 22*drive*tip
            elif clip == "Trans_Phase2Roar":
                raised = unit(neck_y-neck_y[0])
                curve[:, :11, 1] += 53*raised*np.sin(neck*np.pi*.56)
                curve[:, :11, 0] -= 23*raised*np.sin(neck*np.pi)
                curve[:, 11:, 0] += 64*raised*tip
            else:
                # Express the donor's chord shortening as curvature on the much
                # longer oriental dragon rather than copying a steep pelvis roll.
                chord = np.linalg.norm((tail if clip == "Trans_SpinCoil" else head)-hip, axis=1)
                folded = unit(np.maximum(0, chord[0]-chord))
                folded = np.sin(.5*np.pi*np.sqrt(folded))
                if clip == "Trans_SpinCoil":
                    # Wrap both halves onto a common circle around the pelvis.
                    curve[:, :11, 0] -= 151*folded*neck
                    curve[:, 11:, 0] += 146*folded*tip
                    curve[:, :11, 1] += 23*folded*np.sin(neck*np.pi)
                else:
                    # Flex the base, lift the middle and turn the snout back down.
                    curve[:, :11, 0] -= 61*folded*np.sin(neck*np.pi)
                    curve[:, :11, 1] += folded*(69*np.sin(neck*np.pi)-28*neck)
                    curve[:, 11:, 0] += 35*folded*tip
    displacement = pts[:,anchor]-pts[0,anchor]
    length = np.linalg.norm(np.diff(pts[0],axis=0),axis=1).sum()
    displacement = np.tanh(displacement/max(length*.12,1.e-8)) * [.6,.55,.6]
    if clip == "Idle_Air":
        # Hermite correction matches position AND outgoing velocity at the wrap.
        def close(array):
            n = len(array)-1
            s = np.linspace(0,1,n+1).reshape((-1,)+(1,)*(array.ndim-1))
            return (array + (3*s**2-2*s**3)*(array[0]-array[-1])
                    + (s**3-s**2)*n*((array[1]-array[0])-(array[-1]-array[-2])))
        curve = close(curve)
        displacement = close(displacement)
    result=[]
    for f in range(frames+1):
        progress = f/frames
        weight = (1. if clip == "Idle_Air" or end is not None else
                  envelope(progress, [(0,.65),(.07,1),(.95,1),(1,.65)]))
        ang = neutral.copy()
        ang[:,:2] += curve[f]*weight
        shift = np.array([0.,.85,0.])+displacement[f]*weight
        if clip=="Atk_ComboRush":
            # Two distinct strikes under the sampled horizontal and vertical trajectory.
            thrust=envelope(progress,[(0,0),(.19,-.25),(.28,1),(.44,-.38),(.58,1),(.72,.52),(1,0)])
            ang[:10,1] -= np.linspace(22,0,10)*thrust
            shift[2] -= .95*thrust
        elif clip=="Atk_DragonSpin":
            carried=envelope(progress,[(0,1),(.13,.86),(.32,0),(1,0)])
            ang[:11,0] -= 84*carried*np.linspace(1,0,11)
            ang[11:,0] += 92*carried*np.linspace(.08,1,9)
        elif clip=="Atk_TailWhip_Air":
            lift=envelope(progress,[(0,0),(.36,1),(.54,-.72),(.7,-.22),(1,0)])
            ang[11:,1] -= lift*np.linspace(12,40,9)
        elif clip=="Atk_LightningCast":
            focus=envelope(progress,[(0,0),(.34,1),(.60,1),(.68,-.4),(1,0)])
            ang[:9,1] += np.linspace(25,2,9)*focus
        # Limit neighboring angular changes around the pelvis. A near-vertical
        # source tangent can otherwise kink the shorter target tail at full extension.
        for branch in (range(9,-1,-1),range(11,20)):
            parent=10
            for joint in branch:
                delta=ang[joint]-ang[parent]
                ang[joint]=ang[parent]+np.clip(delta,[-38,-25,-20],[38,25,20])
                parent=joint
        # Project each target segment above the stage, starting at the pelvis.
        # Only pitch is reduced where the sampled curve would cross the ground.
        for branch in (range(9,-1,-1),range(11,20)):
            parent=10
            height=target_rest[parent,1]+shift[1]
            for joint in branch:
                segment=target_rest[joint]-target_rest[parent]
                slope_owner=parent
                tilt=np.deg2rad(ang[slope_owner,1])
                step=segment[1]*np.cos(tilt)-segment[2]*np.sin(tilt)
                if height+step<.65:
                    span=np.hypot(segment[1],segment[2])
                    desired=np.clip((.65-height)/span,-1,1)
                    flat=np.arctan2(segment[1],abs(segment[2]))
                    ang[slope_owner,1]=np.rad2deg((flat-np.arcsin(desired))*np.sign(segment[2]))
                    step=.65-height
                height+=step
                parent=joint
        result.append((dict(zip(FRONT[::-1]+TAIL,ang)),shift))
    return result


def authored_pose(clip,f,n):
    t=f/n
    front,tail=STANDING.copy(),TAIL_REST.copy()
    u,v=np.linspace(0,1,11),np.linspace(0,1,9)
    phase=2*np.pi*t
    shift=np.array([0.,.28,0.])
    if clip=="Idle_Ground":
        front[:,1] -= 7*u
        front[:,0] += 12*np.sin(3*u)+2*u*np.sin(phase)
        tail[:,0] += 25*v+3*np.sin(phase-2*v)
        shift[1] = .06+.035*np.sin(phase)
    elif clip=="Idle_Enrage":
        front[:,1] += 12*u+7*u*np.sin(2*phase-3*u)
        front[:,0] += 12*u*np.sin(phase-3*u)
        tail[:,0] += 18*v*np.sin(2*phase-4*v)
        tail[:,1] += 9*v*np.sin(phase-4*v)
        shift[1]=.86+.14*np.sin(2*phase)
    return dict(zip(FRONT+TAIL,np.vstack((front,tail)))),shift


def bake_blueprint(base,binary,kjwl=None,chinese=None):
    repo_root = next(p for p in Path(__file__).resolve().parents if (p / "tasks").is_dir())
    tasks = repo_root / "tasks"
    sources=[ChainSource(kjwl or next(tasks.rglob("kjwl.glb")),KJL),
             ChainSource(chinese or next(tasks.rglob("Chinese_dragon_57s.glb")),CHINESE)]
    target=ChainSource(next((ASSETS/"models").glob("*.glb")),FRONT[::-1]+TAIL)
    rest=target.sample({"channels":[]},np.array([0]))[0]
    def write_clip(clip,n,samples):
        packed=bake(base,binary,clip,n,samples)
        doc,payload=unpack_glb(packed)
        floor=skinned_floor(doc,payload)
        # The scene floor lies at -0.10. Keep grounded toes close to the
        # surface and leave a visible air gap in hovering and airborne poses.
        target=np.full(n+1,.24)
        if clip=="Idle_Ground":
            target[:]=-.075
        elif clip == "Idle_Air":
            target[:] = 2.15
        lift=smooth_clearance(floor,target,clip.startswith("Idle"))
        for (_,offset),height in zip(samples,lift):
            offset[1]+=height
        (ASSETS/"anims"/(clip+".glb")).write_bytes(bake(base,binary,clip,n,samples))

    for clip,(sequence,start,n) in SLICES.items():
        samples=retarget(sources[int(clip=="Idle_Air")],rest,clip,sequence,start,n)
        write_clip(clip,n,samples)
    for clip,n in AUTHORED.items():
        samples=[authored_pose(clip,f,n) for f in range(n+1)]
        write_clip(clip,n,samples)





    from transition_bridge import finalize
    spec_dir = tasks / "2026-12-02-Godot龙形Boss状态机试映台" / "_local" / "transition_ref"
    specs = json.loads((spec_dir / "transition_specs.json").read_text(encoding="utf-8"))
    root = tasks.parent
    libraries = {s.path.resolve(): s for s in sources}
    for clip in specs["clips"]:
        if clip["channel"] != "retarget_3d":
            continue
        selection = clip["source"]
        path = (root / selection["file"]).resolve()
        if path not in libraries:
            libraries[path] = ChainSource(path, selection["chain"])
        source = libraries[path]
        name = clip["clip_id"]
        frames = int(np.floor(clip["duration"] * FPS + .5))
        samples = retarget(source, rest, name, selection["animation"], selection["start"], frames,
                           end=selection["end"], anchor=selection["anchor"])
        if name in ("Trans_Takeoff", "Trans_DiveLand"):
            # Retain the measured acceleration and braking. Normalize stage travel
            # independently from the source model's units and absolute altitude.
            anim = next(a for a in source.doc["animations"] if a["name"] == selection["animation"])
            seconds = np.linspace(selection["start"], selection["end"], frames+1)
            body_height = source.sample(anim, seconds)[:, :, 1].mean(axis=1)
            travel = (body_height-body_height[0]) / (body_height[-1]-body_height[0])
            air = travel if name == "Trans_Takeoff" else 1.-travel
            actual = skinned_floor(*unpack_glb(bake(base,binary,name,frames,samples)))
            for (_, offset), dy in zip(samples, -.065 + 2.215 * air - actual):
                offset[1] += dy
        packed = finalize(bake(base, binary, name, frames, samples), clip)
        (ASSETS / "anims" / (name + ".glb")).write_bytes(packed)
