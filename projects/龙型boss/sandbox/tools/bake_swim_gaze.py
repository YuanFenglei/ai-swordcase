"""3B: gaze in the in-place swim study. Coordinates are glTF Y-up."""
import json
import numpy as np
from scipy.spatial.transform import Rotation as R
from bake_sky_weave import FRONT, unit, orient, bake
from bake_swim import N, spine, rest, c, folder
from bake_swim_glide import control, limb, lagged
from bake_swim_roll import twist

TARGET = np.array([2.6, 5.5, -16.2])
FORWARD = np.array([0.,0.,-1.])


def look(out, hip, target):
    # Soft chest assistance outside a 22 degree cone. Neck compensates
    # for residual heading and progressively removes the body's bank.
    origin = hip.copy()
    for i, key in enumerate(FRONT):
        if i >= 4:
            aim = unit(target-origin)
            raw = out[key]
            error = np.arccos(np.clip(aim @ raw.apply(FORWARD), -1, 1))
            assist = np.clip((np.degrees(error)-22)/40,0,1)
            assist = assist**2*(3-2*assist)
            if i < 7:
                weight = (.08,.19,.34)[i-4]*assist
                axis = np.cross(raw.apply(FORWARD),aim)
                out[key] = R.from_rotvec(axis*weight*error/max(1e-8,np.linalg.norm(axis)))*raw
            else:
                weight = (.32+.16*assist,.63+.09*assist,.89,1.)[i-7]
                delta = (orient(aim,0)*raw.inv()).as_rotvec()
                out[key] = R.from_rotvec(weight*delta)*raw
        if i < 10:
            child = FRONT[i+1]
            origin += out[key].apply(rest[child]-rest[key])


def generate():
    frames = [spine(i*2*np.pi/N) for i in range(N)]
    travel = (folder/'Swim_RollB.json').read_bytes()
    controls = list(control(frames,json.loads(travel)))
    for i,(out,x) in enumerate(frames):
        twist(out,2*np.pi*i/N,31)
        look(out,x[10],TARGET)
    for rear,sign,reach,glide,roll in controls:
        delayed = lagged(reach,3 if rear else 2)
        for i,(out,_) in enumerate(frames):
            limb(out,rear,sign,reach[i],glide[i],roll[i],delayed[i])
    poses = [({k:v.as_euler('YXZ',degrees=True) for k,v in r.items()},x[10]-rest[FRONT[0]]) for r,x in frames]
    name = 'Swim_Gaze'
    (folder/(name+'.glb')).write_bytes(bake(c.doc,c.data,name,N,poses+[poses[0]]))
    (folder/(name+'.json')).write_bytes(travel)
    (folder/'gaze_target.json').write_text(json.dumps(TARGET.tolist()))


if __name__=='__main__':
    generate()
