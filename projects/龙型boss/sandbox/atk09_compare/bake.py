"""Fit the original attack clips to the local skin at the source sample times. Run from any directory."""
from pathlib import Path
import sys
import numpy as np
from scipy.ndimage import convolve1d, maximum_filter1d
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


def project(v, axis):
    return v - np.sum(v * axis, axis=-1, keepdims=True) * axis


def swing(a, b, previous_side):
    """Shortest rotation between unit tangents; use the carried side at an antipode."""
    cross = np.cross(a, b)
    dot = np.sum(a * b, axis=-1)
    quat = np.concatenate((cross, (1. + dot)[..., None]), axis=-1)
    opposite = dot < -1. + 1.e-10
    quat[opposite, :3] = previous_side[opposite]
    quat[opposite, 3] = 0.
    return R.from_quat(quat)


def smooth5(values):
    return convolve1d(values, [1/16, 4/16, 6/16, 4/16, 1/16], axis=0, mode="nearest")


def smoothstep(t):
    t = np.clip(t, 0., 1.)
    return t*t*(3.-2.*t)


def stabilize_twist(orientations, rest_direction):
    """Filter the unwrapped twist over five frames; retain the exact fitted tangent."""
    axes = orientations.apply(unit(rest_direction))
    side = orientations.apply(unit(project(X, unit(rest_direction))))
    step = orientations[1:] * (swing(axes[:-1], axes[1:], side[:-1]) * orientations[:-1]).inv()
    roll = np.r_[0., np.cumsum(np.sum(step.as_rotvec() * axes[1:], axis=1))]
    filtered = smooth5(roll)
    limit = np.deg2rad(35.)
    for i in range(1, len(roll)):
        step = filtered[i]-filtered[i-1]
        if abs(step) > .75*limit:
            soft = limit*(1.-.25*np.exp(-4.*(abs(step)/limit-.75)))
            filtered[i] = filtered[i-1]+np.copysign(soft, step)
    return R.from_rotvec(axes * (filtered-roll)[:, None]) * orientations


def transported_frame(old_axis, axis, carried, source_side):
    carried = swing(old_axis, axis, carried).apply(carried)
    projected = project(source_side, axis)
    weight = .38 * smoothstep(np.linalg.norm(projected, axis=-1, keepdims=True) / .65)
    return unit((1.-weight)*carried + weight*unit(projected))


def smooth_bend_changes(dirs, root_axis):
    """Project neighboring bend-angle differences in tangent space (root fixed)."""
    tangents = np.concatenate((root_axis[:, None], dirs), axis=1)
    left, right = tangents[:, :-1], tangents[:, 1:]
    cosines = np.sum(left*right, axis=2, keepdims=True)
    bends = np.arccos(np.clip(cosines, -1., 1.))
    # Derivatives of each included angle w.r.t. its two unit directions.
    # A nearly straight joint has no reliable bend plane. Attenuate its
    # gradient rather than opening it toward an arbitrary cross product.
    divisor = np.sqrt(np.maximum(0., 1.-cosines**2) + .12**2)
    dl = (cosines*left-right)/divisor
    dr = (cosines*right-left)/divisor
    dl[:, 0] = 0.
    change = np.diff(bends, axis=1)
    excess = change-np.clip(change, -np.deg2rad(17.), np.deg2rad(17.))
    ga, gb, gc = -dl[:, :-1], dl[:, 1:]-dr[:, :-1], dr[:, 1:]
    norm2 = np.sum(ga*ga+gb*gb+gc*gc, axis=2, keepdims=True)
    step = -.65*excess/np.maximum(norm2, 1.e-8)
    corr = np.zeros_like(tangents)
    corr[:, :-2] += step*ga
    corr[:, 1:-1] += step*gb
    corr[:, 2:] += step*gc
    # The leaf continues the final tangent, so the last geometric bend
    # also neighbors a near-zero bend at the fin.
    last = np.maximum(0., bends[:, -1]-np.deg2rad(18.))
    corr[:, -2] -= .4*last*dl[:, -1]
    corr[:, -1] -= .4*last*dr[:, -1]
    return unit(dirs+corr[:, 1:])


def fit_directions(dirs, steps, kept, endpoint, tail):
    sampled = dirs
    root_axis = unit(kept)
    eye = np.eye(3)
    for _ in range(24 if tail else 8):
        residual = endpoint-kept-np.einsum("j,fjk->fk", steps, dirs)
        planes = eye-dirs[:, :, :, None]*dirs[:, :, None, :]
        jacobian = np.einsum("j,fjkl->fkl", steps, planes)
        adjust = np.linalg.solve(jacobian+.15*eye, residual[:, :, None])
        correction = (planes @ adjust[:, None]).squeeze(-1)
        if tail:
            neighbors = np.concatenate((root_axis[:, None], dirs, dirs[:, -1:]), axis=1)
            laplacian = np.diff(neighbors, n=2, axis=1)
            correction += project(.20*laplacian + .24*sampled, dirs)
        magnitude = np.linalg.norm(correction, axis=-1, keepdims=True)
        dirs = unit(dirs+correction/np.maximum(1., magnitude/.12))

        if tail:
            dirs = smooth_bend_changes(dirs, root_axis)
    if tail:
        dirs = unit(smooth5(dirs))
        for _ in range(24):
            change = smooth_bend_changes(dirs, root_axis)-dirs
            # Share corrections across samples: near a straight joint either
            # bend plane fits a single frame but only one fits its neighbors.
            dirs = unit(dirs + .08*change + .92*smooth5(change))
    return dirs


def soft_end(a, b, end):
    """Ease into the last 3% of reach, with a continuous slope and a 98.5% ceiling."""
    reach = a+b
    length = np.linalg.norm(end, axis=-1)
    excess = np.maximum(length/reach-.97, 0.)
    soft = reach*(.97+.015*(-np.expm1(-excess/.015)))
    length = np.clip(np.minimum(length, soft), abs(a-b)+1.e-6, .985*reach)
    return unit(end)*length[:, None]


def solve_joint(a, b, end, pole):
    """Solve the two-link triangle against the same softened endpoint used for FK."""
    end = soft_end(a, b, end)
    axis = unit(end)
    d = np.linalg.norm(end, axis=-1)
    along = ((d*d+a*a-b*b)/(2*d))[:, None]
    joint = along*axis + np.sqrt(np.maximum(0., a*a-along**2))*unit(project(pole, axis))
    return joint, end


def limb_pole(body, axis, donor_axis, reference, rest_bend, outward, stretch):
    # Filter in the moving attachment frame so a turning torso does not smear the pole.
    local_axis = body.inv().apply(axis)
    # Measure bend around the source shoulder-wrist line before redirecting
    # the wrist. Otherwise a straight donor can acquire a fictitious pole.
    donor_axis = unit(body.inv().apply(donor_axis))
    donor_bend = project(body.inv().apply(reference), donor_axis)
    bend = swing(donor_axis, local_axis, unit(project(outward, donor_axis))).apply(donor_bend)
    filtered = project(smooth5(bend), local_axis)
    anatomical = project(unit(rest_bend)+.35*outward, local_axis)
    backup = project(outward, local_axis)
    anatomical = unit(np.where(np.linalg.norm(anatomical, axis=1)[:, None] > .08, anatomical, backup))
    trust = (1.-smoothstep((stretch-.96)/.025)) * smoothstep(np.linalg.norm(filtered, axis=1)/.16)
    donor = unit(filtered)
    return body.apply(unit((1.-trust[:, None])*anatomical + trust[:, None]*donor))


def filter_joint(rotation):
    """Round sharp IK transitions in local rotation space and bound the residual step."""
    q = rotation.as_quat()
    q[1:] *= np.cumprod(np.where((q[1:]*q[:-1]).sum(1)<0., -1., 1.))[:, None]
    speed = np.r_[0., (rotation[1:] * rotation[:-1].inv()).magnitude()]
    weight = smoothstep(maximum_filter1d(speed, size=5)/np.deg2rad(27.))
    filtered = R.from_quat((1.-weight[:, None])*q + weight[:, None]*smooth5(q))
    limit = np.deg2rad(29.)
    # Spread a fast transition to both sides of the source frame before the
    # hard bound. A solely causal clamp makes the wrist lag behind the shoulder.
    for _ in range(8):
        speed = np.r_[0., (filtered[1:]*filtered[:-1].inv()).magnitude()]
        if speed.max() <= limit:
            break
        weight = smoothstep((maximum_filter1d(speed, size=5)-.8*limit)/(.2*limit))
        q = filtered.as_quat()
        filtered = R.from_quat((1.-weight[:, None])*q + weight[:, None]*smooth5(q))
    quats = filtered.as_quat()
    fast = (filtered[1:]*filtered[:-1].inv()).magnitude() > limit
    corrected = False
    for i, above_limit in enumerate(fast, 1):
        if above_limit or corrected:
            prev = R.from_quat(quats[i-1])
            step = (filtered[i]*prev.inv()).as_rotvec()
            length = np.linalg.norm(step)
            corrected = length > limit
            if corrected:
                quats[i] = (R.from_rotvec(step*(limit/length))*prev).as_quat()
    return R.from_quat(quats)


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

    def arc_length(points):
        return sum(np.linalg.norm(b-a) for a,b in zip(points, points[1:]))
    scale = (arc_length([pos[n] for n in FRONT[::-1]+TAIL]) /
             arc_length([src[n][0] for n in KJL]))

    # Resample each branch in rest arc length; solve length-constrained directions.
    # The two branches share one hip rotation, which is set from the trunk.
    for dest, donor in [(FRONT, KJL[20::-1]), ([FRONT[0]] + TAIL, KJL[20:])]:
        lengths_src = np.r_[0, np.cumsum([np.linalg.norm(src[b][0]-src[a][0]) for a,b in zip(donor,donor[1:])])]
        lengths_dst = np.r_[0, np.cumsum([np.linalg.norm(pos[b]-pos[a]) for a,b in zip(dest,dest[1:])])]
        u = lengths_dst/lengths_dst[-1]*lengths_src[-1]
        spans = np.clip(np.searchsorted(lengths_src,u,side="right")-1,0,len(donor)-2)
        goals = []
        sides = []
        for distance, i in zip(u, spans):
            w = (distance-lengths_src[i])/(lengths_src[i+1]-lengths_src[i])
            a,b = donor[i:i+2]
            goals.append((1-w)*p(a)+w*p(b))
            sides.append((1-w)*side(a)+w*side(b))
        # Distribute endpoint error over all segment directions. Each update lies
        # in its segment's tangent plane, so bone lengths and the hip stay fixed.
        steps = np.diff(lengths_dst)
        tail = dest[-1] == TAIL[-1]
        if not tail:
            # The source pelvis supplies a world-space seed even if the first
            # resampled chord is perpendicular to its bind direction.
            root_axis = unit(goals[1]-goals[0])
            bind_axis = unit(pos[dest[1]]-pos[dest[0]])
            seed = delta("pelvis")*TURN
            root_side = swing(seed.apply(bind_axis), root_axis, seed.apply(X)).apply(seed.apply(X))
            rest = pos[dest[1]]-pos[dest[0]]
            turns[dest[0]] = stabilize_twist(between(rest, root_axis, X, root_side), rest)
        rest = pos[dest[1]]-pos[dest[0]]
        kept = turns[dest[0]].apply(rest)
        dirs = np.stack([unit(b-a) for a,b in zip(goals[1:-1], goals[2:])], axis=1)
        endpoint = (goals[-1]-goals[0])*(scale if tail else lengths_dst[-1]/lengths_src[-1])
        dirs = fit_directions(dirs, steps[1:], kept, endpoint, tail)
        previous = unit(kept)
        carried = unit(project(turns[dest[0]].apply(X), previous))
        for i, name in enumerate(dest[1:-1], 1):
            axis = dirs[:, i-1]
            carried = transported_frame(previous, axis, carried, sides[i])
            rest = pos[dest[i+1]]-pos[name]
            turns[name] = stabilize_twist(between(rest, axis, X, carried), rest)
            previous = axis
        if tail:
            # Extend the incoming bind tangent through the leaf. Transfer only
            # a small lateral (yaw) component from the source fin.
            rest = pos[dest[-1]]-pos[dest[-2]]
            source_tip = (delta(donor[-1])*TURN).apply(unit(rest))
            yaw = .06 * np.sum(source_tip * carried, axis=1, keepdims=True)
            carried = unit(project(turns[dest[-2]].apply(X), previous))
            tip_axis = unit(previous+yaw*carried)
            turns[dest[-1]] = stabilize_twist(between(rest, tip_axis, X, carried), rest)
        else:
            turns[dest[-1]] = delta(donor[-1])*TURN

    # Resolve the attachment origins in the baked pose, including the unanimated clavicle.
    spine_pos = {FRONT[0]: p("pelvis")*scale}
    for parent, child in zip(FRONT, FRONT[1:]):
        spine_pos[child] = spine_pos[parent]+turns[parent].apply(pos[child]-pos[parent])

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
            la, lb = np.linalg.norm(first), np.linalg.norm(second)
            donor_reach = sum(np.linalg.norm(src[v][0]-src[k][0]) for k,v in [(sa,sb),(sb,sc)])
            reach_vector = p(sc)-p(sa)
            stretch = np.linalg.norm(reach_vector, axis=1)/donor_reach
            mount = "Bip001 Neck" if front else "Bip001 Spine"
            body = turns[mount]
            outward = X if label == "L" else -X
            if not front:
                hock = prefix+"HorseLink"
                shin, heel = np.linalg.norm(pos[hock]-pos[b]), np.linalg.norm(pos[c]-pos[hock])
                # The hock opens with extension. Its chord participates in the
                # hip/knee solve, then the shin and pastern close the same triangle.
                bend = np.deg2rad(110.-78.*smoothstep((stretch-.50)/.50))
                lb = np.sqrt(shin**2+heel**2+2.*shin*heel*np.cos(bend))
            wrist = reach_vector * np.asarray((la+lb)/donor_reach)[..., None]
            shoulder = spine_pos[mount]+body.apply(pos[a]-pos[mount])
            offset = scale*p(sc)-shoulder-wrist
            # Retain the donor gesture while reaching partway across the real
            # shoulder/hip placement difference; cap the offset in limb lengths.
            wrist += .40*offset/np.maximum(1., np.linalg.norm(offset, axis=1, keepdims=True)/la)
            local_wrist = body.inv().apply(wrist)
            width = abs(pos[a][0])
            clearance = .40*width
            lateral = local_wrist @ outward
            local_wrist += (np.logaddexp(0., (clearance-lateral)/.07)*.07)[:, None]*outward
            wrist = body.apply(local_wrist)
            rest_axis = unit(pos[c]-pos[a])
            rest_bend = project(first, rest_axis)
            pole = limb_pole(body, unit(wrist), unit(reach_vector), (p(sb)-p(sa))/donor_reach,
                             rest_bend, outward, stretch)
            elbow, wrist = solve_joint(la, lb, wrist, pole)
            fore = wrist-elbow
            normal = unit(np.cross(wrist, pole))
            rest_normal = unit(np.cross(rest_axis, rest_bend))
            turns[a] = between(first, elbow, rest_normal, normal)
            if front:
                turns[b] = between(second, fore, rest_normal, normal)
            else:
                # The hock folds to the opposite side of the stifle in the same plane.
                hock_pole = -np.cross(normal, unit(fore))
                intermediate, _ = solve_joint(shin, heel, fore, hock_pole)
                turns[b] = between(pos[hock]-pos[b], intermediate, rest_normal, normal)
                turns[hock] = between(pos[c]-pos[hock], fore-intermediate, rest_normal, normal)
            # Carry the source paw's twist while aligning the actual finger/toe ray.
            paw = delta(sc)*TURN
            ray = unit(pos[tip]-pos[c])
            turns[c] = swing(paw.apply(ray), unit(p(st)-p(sc)), paw.apply(unit(project(X, ray)))) * paw

    # Convert desired world rotations to local quaternions without modifying the bind pose.
    doc, payload = target.doc, bytearray(target.data)
    indices = {n["name"]:i for i,n in enumerate(target.nodes)}
    ti = add_accessor(doc,payload,times,"SCALAR")
    clip = {"name":local_name,"channels":[],"samplers":[]}
    def channel(name, prop, values, shape):
        if not np.isfinite(values).all():
            raise ValueError(f"{local_name}: non-finite {prop} for {name}")
        oi = add_accessor(doc,payload,values,shape)
        clip["channels"].append({"target":{"node":indices[name],"path":prop},"sampler":len(clip["samplers"])})
        clip["samplers"].append({"input":ti,"output":oi,"interpolation":"LINEAR"})
    baked_world = {}
    for name, world in turns.items():
        parent = target.parents[indices[name]]
        base_parent = R.identity()
        if target.nodes[parent]["name"] in dst:
            base_parent = rest_rot[target.nodes[parent]["name"]]
        while parent in target.parents and target.nodes[parent]["name"] not in turns:
            parent = target.parents[parent]
        parent_delta = baked_world.get(target.nodes[parent]["name"], R.identity())
        parent_world = parent_delta*base_parent
        local = parent_world.inv()*world*rest_rot[name]
        if name not in FRONT and name not in TAIL:
            local = filter_joint(local)
        baked_world[name] = parent_world*local*rest_rot[name].inv()
        q = local.as_quat()
        signs = np.r_[1.,np.cumprod(np.where((q[1:]*q[:-1]).sum(axis=1)<0,-1.,1.))]
        channel(name,"rotation",q*signs[:,None],"VEC4")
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
