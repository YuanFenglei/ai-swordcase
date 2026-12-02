"""Fit the original attack clips to the local skin at the source sample times. Run from any directory."""
from pathlib import Path
import sys
import numpy as np
from scipy.spatial.transform import Rotation as R

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tools"))
from author_clips import ASSETS, FRONT, TAIL, add_accessor, pack_glb
from dragon_curve import ChainSource, KJL

X = np.array([1., 0., 0.])
Y = np.array([0., 1., 0.])
TURN = R.from_euler("y", 180, degrees=True)
SOURCE_PREFIX = "AS_LYS_KJLDragon_"


def unit(v):
    return v / np.maximum(1.e-12, np.linalg.norm(v, axis=-1, keepdims=True))


def basis(direction, side):
    """An orthonormal segment frame retaining axial roll."""
    z = unit(direction)
    x = unit(side - np.sum(side*z, axis=-1, keepdims=True)*z)
    return R.from_matrix(np.stack((x, np.cross(z, x), z), axis=-1))


def between(rest, goal, rest_side, side):
    return basis(goal, side) * basis(rest, rest_side).inv()


def stabilize_twist(orientations, rest_direction):
    """Spread abrupt axial flips across nearby samples without moving the segment tip."""
    axes = orientations.apply(unit(rest_direction))
    # Remove the minimal swing between successive segment directions. What remains
    # is a signed roll about the new direction, independent of the glTF bone axes.
    cross = np.cross(axes[:-1], axes[1:])
    swing = R.from_quat(np.column_stack((cross, 1.+(axes[:-1]*axes[1:]).sum(axis=1))))
    relative = orientations[1:] * (swing*orientations[:-1]).inv()
    roll_steps = (relative.as_rotvec()*axes[1:]).sum(axis=1)
    spikes = np.flatnonzero(abs(roll_steps)>np.deg2rad(85))
    if not len(spikes):
        return orientations
    roll = np.r_[0., np.cumsum(roll_steps)]
    corrected = roll.copy()
    mask = np.zeros(len(roll),dtype=bool)
    for i in spikes:
        mask[max(i-2,1):min(i+4,len(roll)-1)] = True
    frames = np.arange(len(roll))
    corrected[mask] = np.interp(frames[mask], frames[~mask], roll[~mask])
    return R.from_rotvec(axes*(corrected-roll)[:,None])*orientations


def solve_joint(a, b, end, pole):
    """Intermediate point of a two-link chain with a preferred bend plane."""
    axis = unit(end)
    distance = np.clip(np.linalg.norm(end, axis=-1), abs(a-b)+1.e-5, a+b-1.e-5)
    along = ((distance**2+a*a-b*b)/(2*distance))[:, None]
    normal = unit(pole-np.sum(pole*axis, axis=-1, keepdims=True)*axis)
    return along*axis + np.sqrt(np.maximum(0., a*a-along**2))*normal


def sample_rig(rig, names, anim, times):
    # Child markers expose evaluated bone axes through the existing world-point sampler.
    node_count = len(rig.nodes)
    indices = {n["name"]: i for i,n in enumerate(rig.nodes)}
    chain = []
    for name in names:
        idx = indices[name]
        chain.append(idx)
        for v in [X, Y]:
            marker = len(rig.nodes)
            rig.nodes.append({"translation": v.tolist()})
            rig.parents[marker] = idx
            chain.append(marker)
    rig.chain = chain
    def evaluate(clip, t):
        points = rig.sample(clip, t).reshape(len(t), len(names), 3, 3)
        result = {}
        for i, name in enumerate(names):
            p, px, py = points[:, i].transpose(1, 0, 2)
            x, y = unit(px-p), unit(py-p)
            result[name] = (p, R.from_matrix(np.stack((x,y,np.cross(x,y)), axis=-1)))
        return result
    rest = evaluate({"channels":[]}, np.array([0.]))
    posed = evaluate(anim, times) if anim else None
    # Remove measurement nodes before exporting the target.
    del rig.nodes[node_count:]
    return rest, posed


def bake_clip(source, anim):
    local_name = anim["name"].removeprefix(SOURCE_PREFIX).replace(".", "_") + "_Local"
    target = ChainSource(ASSETS / "models/L_龙盘旋.glb", [])
    times = np.arange(round(source.duration(anim)*24)+1)/24
    leg_sources = ["upperarm", "lowerarm", "hand", "middle_01", "thigh", "calf", "foot", "middletoe_01"]
    src_names = KJL + [f"{b}_{s}" for s in "lr" for b in leg_sources]
    src, motion = sample_rig(source, src_names, anim, times)
    dst_names = [target.nodes[i]["name"] for i in target.doc["skins"][0]["joints"]]
    dst, _ = sample_rig(target, dst_names, None, times)
    pos = {k: v[0][0] for k,v in dst.items()}
    rest_rot = {k: v[1][0] for k,v in dst.items()}
    def p(name):
        return motion[name][0]
    def delta(name):
        return motion[name][1] * src[name][1].inv()
    def side(name):
        return delta(name).apply(-X)
    turns = {}
    def aim(name, child, direction, lateral):
        rest = pos[child]-pos[name]
        turns[name] = stabilize_twist(between(rest, direction, X, lateral), rest)

    # Resample each branch in rest arc length; solve length-constrained directions.
    # The two branches share one hip rotation, which is set from the trunk.
    lengths = []
    for dest, donor in [(FRONT, KJL[20::-1]), ([FRONT[0]] + TAIL, KJL[20:])]:
        lengths_src = np.r_[0, np.cumsum([np.linalg.norm(src[b][0]-src[a][0]) for a,b in zip(donor,donor[1:])])]
        lengths_dst = np.r_[0, np.cumsum([np.linalg.norm(pos[b]-pos[a]) for a,b in zip(dest,dest[1:])])]
        lengths.append((lengths_src[-1], lengths_dst[-1]))
        u = lengths_dst/lengths_dst[-1]*lengths_src[-1]
        spans = np.clip(np.searchsorted(lengths_src,u,side="right")-1,0,len(donor)-2)
        goals = []
        sides = []
        for distance, i in zip(u, spans):
            w = (distance-lengths_src[i])/(lengths_src[i+1]-lengths_src[i])
            a,b = donor[i:i+2]
            goals.append((1-w)*p(a)+w*p(b))
            sides.append(unit((1-w)*side(a)+w*side(b)))
        # Distribute endpoint error over all segment directions. Each update lies
        # in its segment's tangent plane, so bone lengths and the hip stay fixed.
        steps = np.diff(lengths_dst)
        if dest[0] not in turns:
            aim(dest[0],dest[1],goals[1]-goals[0],sides[0])
        kept = turns[dest[0]].apply(pos[dest[1]]-pos[dest[0]])
        dirs = np.stack([unit(goals[i+1]-goals[i]) for i in range(1,len(steps))],axis=1)
        endpoint = (goals[-1]-goals[0])*(lengths_dst[-1]/lengths_src[-1])
        for _ in range(8):
            residual = endpoint-kept-np.einsum("j,fjk->fk",steps[1:],dirs)
            planes = np.eye(3)-dirs[:,:,:,None]*dirs[:,:,None,:]
            jacobian = np.einsum("j,fjkl->fkl",steps[1:],planes)
            adjust = np.linalg.solve(jacobian+0.15*np.eye(3),residual[:,:,None])
            correction = (planes@adjust[:,None]).squeeze(-1)
            magnitude = np.linalg.norm(correction,axis=-1,keepdims=True)
            dirs = unit(dirs+correction/np.maximum(1.,magnitude/.12))
        for i in range(1,len(steps)):
            aim(dest[i],dest[i+1],dirs[:,i-1],sides[i])
        turns[dest[-1]] = delta(donor[-1])*TURN

    # Solve relative to each target shoulder/hip, keeping all local attachment offsets.
    # The rigs face opposite bind directions and label their +X limbs "left" in both.
    # Pair sides by spatial position after the 180-degree facing alignment.
    for label, s in [("L","r"),("R","l")]:
        prefix = "Bip001 "+label+" "
        for front in [True,False]:
            dn = ["UpperArm","Forearm","Hand","Finger1"] if front else ["Thigh","Calf","Foot","Toe1"]
            sn = ["upperarm","lowerarm","hand","middle_01"] if front else ["thigh","calf","foot","middletoe_01"]
            a,b,c,tip = [prefix+n for n in dn]
            sa,sb,sc,st = [n+"_"+s for n in sn]
            first, second = pos[b]-pos[a], pos[c]-pos[b]
            la, lb = np.linalg.norm(first),np.linalg.norm(second)
            donor_reach = sum(np.linalg.norm(src[v][0]-src[k][0]) for k,v in [(sa,sb),(sb,sc)])
            wrist = (p(sc)-p(sa)) * ((la+lb)/donor_reach)
            elbow = solve_joint(la,lb,wrist,p(sb)-p(sa))
            aim(a,b,elbow,side(sa))
            fore = unit(wrist-elbow)*lb
            if front:
                aim(b,c,fore,side(sb))
            else:
                hock = prefix+"HorseLink"
                virtual = between(second,fore,X,side(sb))
                intermediate = virtual.apply(pos[hock]-pos[b])
                aim(b,hock,intermediate,side(sb))
                aim(hock,c,fore-intermediate,side(sc))
            aim(c,tip,p(st)-p(sc),side(sc))

    # Convert desired world rotations to local quaternions without modifying the bind pose.
    doc, payload = target.doc, bytearray(target.data)
    indices = {n["name"]:i for i,n in enumerate(target.nodes)}
    ti = add_accessor(doc,payload,times,"SCALAR")
    clip = {"name":local_name,"channels":[],"samplers":[]}
    def channel(name, prop, values, shape):
        oi = add_accessor(doc,payload,values,shape)
        clip["channels"].append({"target":{"node":indices[name],"path":prop},"sampler":len(clip["samplers"])})
        clip["samplers"].append({"input":ti,"output":oi,"interpolation":"LINEAR"})
    for name, world in turns.items():
        parent = target.parents[indices[name]]
        base_parent = R.identity()
        if target.nodes[parent]["name"] in dst:
            base_parent = rest_rot[target.nodes[parent]["name"]]
        while parent in target.parents and target.nodes[parent]["name"] not in turns:
            parent = target.parents[parent]
        parent_delta = turns.get(target.nodes[parent]["name"],R.identity())
        q = ((parent_delta*base_parent).inv()*world*rest_rot[name]).as_quat()
        signs = np.r_[1.,np.cumprod(np.where((q[1:]*q[:-1]).sum(axis=1)<0,-1.,1.))]
        channel(name,"rotation",q*signs[:,None],"VEC4")
    scale = sum(t for _,t in lengths)/sum(s for s,_ in lengths)
    hip = FRONT[0]
    parent = target.nodes[target.parents[indices[hip]]]
    rest_local = target.nodes[indices[hip]]["translation"]
    # Shared origin and uniform body-length scale preserve horizontal travel and elevation.
    scaled_hip = p("pelvis")*scale
    channel(hip,"translation",rest_local+(scaled_hip-pos[hip])/np.asarray(parent["scale"]),"VEC3")
    doc["animations"]=[clip]
    dest = HERE/"baked"/(local_name+".glb")
    packed = pack_glb(doc,payload)
    if not dest.exists() or dest.read_bytes() != packed:
        dest.write_bytes(packed)
    print(f"{local_name}: {len(times)} samples, {len(turns)} rotated joints, source units -> local {scale:.10f}")


if __name__ == "__main__":
    source = ChainSource(ASSETS / "original/kjwl.glb", [])
    for anim in source.doc["animations"]:
        if anim["name"].startswith(SOURCE_PREFIX + "Atk_"):
            bake_clip(source, anim)
