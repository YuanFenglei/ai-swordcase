"""Bake the original dragon's airborne figure eight. No animation inputs."""
import numpy as np
from numpy import sin, cos, pi
from scipy.spatial.transform import Rotation as R
from author_clips import ASSETS, FRONT, TAIL, FPS, bake
from bake_left_swipe import solve_limb, unit
from dragon_curve import ChainSource

CLIP = "Idle_SkyWeave"
SECONDS = 12
CHAIN = FRONT[::-1] + TAIL
UP = np.array([0., 1., 0.])


def route(t):
    # The crossing has two separate flight levels.
    return np.stack([11*sin(t), 7+3.1*cos(t)+.85*sin(2*t+.35), 6.6*sin(2*t)], -1)


grid = np.linspace(0, 2*pi, 8193)
arc = np.r_[0, np.cumsum(np.linalg.norm(np.diff(route(grid), axis=0), axis=1))]


def point(s):
    return route(np.interp(s % arc[-1], arc, grid))


def orient(forward, bank):
    z = -unit(forward)
    x = unit(np.cross(UP, z))
    return R.from_matrix(np.stack([x, np.cross(z, x), z], 1)) * R.from_euler("Z", bank)


def limbs(rest, out, phase):
    for side, sign in [('L', 1), ('R', -1)]:
        pre = 'Bip001 '+side+' '
        for rear in (False, True):
            base = out[FRONT[1 if rear else 7]]
            bank = base.apply([1.,0.,0.])[1]
            beat = 2*phase - (1.25 if rear else 0) + sign*.87
            fold = .5 + .28*sin(beat) + .22*sign*bank
            # Solve in the moving shoulder/hip frame, independent of root translation.
            if rear:
                joints = [pre+k for k in ('Thigh','Calf','HorseLink')]
                goal = [sign*(.19+.14*fold), -.47+.25*fold, .22+.48*fold]
                pole = [sign*.18,-.68,-1.]
                end = pre+'Foot'
                digit = 'Toe'
                out[joints[2]] = base * R.from_euler('X', -.32-.51*fold)
            else:
                joints = [pre+k for k in ('UpperArm','Forearm','Hand')]
                goal = [sign*(.54-.24*fold), -1.17+.55*fold, .36+.62*fold+.21*cos(beat)]
                pole = [sign*.36,.08,1.]
                end = joints[2]
                digit = 'Finger'
                out[pre+'Clavicle'] = base * R.from_euler('Y', -sign*.21*cos(beat))
            target = base.apply(goal)
            reached = solve_limb(rest, out, joints, np.zeros(3), target, base.apply(pole))
            assert np.linalg.norm(reached-target) < 1e-6
            out[end] = base * R.from_euler('YXZ', [-sign*.18, -.40-.78*fold, sign*.18*cos(beat)])
            for i in range(4):
                root = pre+digit+str(i)
                axis = unit(np.cross(rest[root+'1']-rest[root], -UP))
                fan = R.from_euler('Y', sign*(i-1.5)*.12*(fold-.5))
                for joint, gain in [(root,.4),(root+'1',1.)]:
                    out[joint] = out[end]*fan*R.from_rotvec(axis*gain*(.1+.5*fold))


def stroke(rest, out, phase, angles=None):
    for side, sign in [('L', 1), ('R', -1)]:
        pre = 'Bip001 '+side+' '
        for rear in (False, True):
            base = out[FRONT[1 if rear else 7]]
            bank = base.apply([1.,0.,0.])[1]
            # Diagonal pairs. Lead with the front limb, follow through at the hock.
            beat = 4*phase + .32*sin(2*phase) + sign*1.38 - (3.78 if rear else 0)
            if angles is not None:
                beat = angles[(0 if side == "L" else 1) + 2*int(rear)]
            pull, down = cos(beat), sin(beat)
            fold = .5-.5*down
            if rear:
                joints = [pre+k for k in ('Thigh','Calf','HorseLink')]
                goal = [sign*(.34+.13*down+.11*sign*bank), -.60-.20*down, .30-.54*pull]
                pole = [sign*.33,-.74,-1.]
                end = pre+'Foot'
                digit = 'Toe'
                out[joints[2]] = base * R.from_euler('X', -.53+.57*pull)
            else:
                joints = [pre+k for k in ('UpperArm','Forearm','Hand')]
                goal = [sign*(.58+.21*down+.16*sign*bank), -.93-.45*down, .19-1.04*pull]
                pole = [sign*.55,.26,1.]
                end = joints[2]
                digit = 'Finger'
                out[pre+'Clavicle'] = base * R.from_euler('Y', sign*.39*pull)
            target = base.apply(goal)
            reached = solve_limb(rest, out, joints, np.zeros(3), target, base.apply(pole))
            assert np.linalg.norm(reached-target) < 1e-6
            out[end] = base * R.from_euler('YXZ', [-sign*.21, -.42+.54*pull-.53*fold, sign*.32*down])
            for i in range(4):
                root = pre+digit+str(i)
                axis = unit(np.cross(rest[root+'1']-rest[root], -UP))
                fan = R.from_euler('Y', sign*(i-1.5)*.22*(fold-.5))
                for joint, gain in [(root,.5),(root+'1',1.)]:
                    out[joint] = out[end]*fan*R.from_rotvec(axis*gain*(.04+.76*fold))


def pose(rest, offsets, phase, limb_solver=limbs):
    s = arc[-1]*(phase-.105*sin(2*phase))/(2*pi)
    out = {}
    for i, name in enumerate(CHAIN):
        lag = offsets[i]
        q = s-lag
        width = 2.5 + .08*lag
        tangent = point(q+width)-point(q-width)
        left = unit(point(q)-point(q-width))
        right = unit(point(q+width)-point(q))
        bank = -.83*np.cross(left,right)[1]
        wave = 3*phase-.39*lag
        roll = bank+.13*sin(wave)
        if i < 3:
            # Let the eyes lead the bend, keeping the horizon steadier than the chest.
            tangent += (3-i)*.14*(point(q+3)-point(q))
            roll *= .38+.2*i
            tangent[1] -= (3-i)*.28
        amp = .09+.24*(lag/offsets[-1])**3
        rot = orient(tangent, roll)*R.from_euler('YX',[amp*sin(wave),amp*cos(wave)])
        out[name] = rot
    # Spread tight bends over the long tail links while retaining the delayed wave.
    original = out.copy()
    for i in range(len(FRONT), len(CHAIN)-1):
        neighbors = CHAIN[i-1:i+2]
        out[CHAIN[i]] = R.concatenate([original[n] for n in neighbors]).mean([.25,.50,.25])
    # The front chain is parented from the pelvis toward the head.
    hip = point(s)
    for parent, child in zip(FRONT, FRONT[1:]):
        hip -= out[parent].apply(rest[child]-rest[parent])
    limb_solver(rest, out, phase)
    return {k:v.as_euler('YXZ',degrees=True) for k,v in out.items()}, hip-rest[FRONT[0]]


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('--stride', action='store_true', help='Bake the more active limb cycle')
    active = parser.parse_args().stride
    clip_name = CLIP + ('_Stride' if active else '')
    model = ChainSource(ASSETS/'models/L_龙盘旋.glb', [])
    model.chain = list(range(len(model.nodes)))
    rest = dict(zip([n['name'] for n in model.nodes],model.sample({'channels':[]},np.array([0.]))[0]))
    offsets = np.r_[0,np.cumsum(np.linalg.norm(np.diff([rest[n] for n in CHAIN],axis=0),axis=1))]
    frames = SECONDS*FPS
    poses = [pose(rest,offsets,2*pi*f/frames, stroke if active else limbs) for f in range(frames)]
    poses.append(poses[0])
    (ASSETS/'anims'/(clip_name+'.glb')).write_bytes(bake(model.doc,model.data,clip_name,frames,poses))
