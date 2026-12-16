"""3A+ axial roll study. Preserve the 3A controls and twist about bind links."""
import json
import numpy as np
from scipy.spatial.transform import Rotation
from bake_swim import N, folder, spine, rest, c, u
from bake_swim_glide import control, limb, lagged
from bake_sky_weave import FRONT, CHAIN, unit, bake


def twist(out, t, degrees):
    for i, key in enumerate(CHAIN):
        if i == 0:
            continue
        s = u[i]
        # Point axis from head to tail, including the reverse-parented neck.
        if i <= 10:
            axis = rest[key] - rest[CHAIN[i-1]]
        elif i < len(CHAIN)-1:
            axis = rest[CHAIN[i+1]] - rest[key]
        else:
            axis = rest[key] - rest[CHAIN[i-1]]
        gain = np.interp(s, [0,.04,.13,.44,.75,1], [0,.34,.84,1,.83,.54])
        phase = 2*t - 4.8*s + .27*np.sin(t-3*s)
        wave = .78*np.sin(phase) - .22*np.cos(t-3.7*s)
        out[key] = out[key] * Rotation.from_rotvec(unit(axis)*np.deg2rad(degrees*gain*wave))


def generate(name, degrees):
    frames = [spine(i*2*np.pi/N) for i in range(N)]
    travel = (folder/'Swim_Glide.json').read_bytes()
    controls = list(control(frames, json.loads(travel)))
    for i,(out,_) in enumerate(frames):
        twist(out,2*np.pi*i/N,degrees)
    for rear,sign,reach,glide,roll in controls:
        delayed = lagged(reach,3 if rear else 2)
        for i,(out,_) in enumerate(frames):
            limb(out,rear,sign,reach[i],glide[i],roll[i],delayed[i])
    poses = [({k:v.as_euler('YXZ',degrees=True) for k,v in r.items()},x[10]-rest[FRONT[0]]) for r,x in frames]
    (folder/(name+'.glb')).write_bytes(bake(c.doc,c.data,name,N,poses+[poses[0]]))
    (folder/(name+'.json')).write_bytes(travel)


if __name__ == '__main__':
    generate('Swim_RollB', 31)
    generate('Swim_RollC', 65)
