"""Swim -> sky leap -> swim. Compose the two authored clips in one world frame."""
import json
import numpy as np
from scipy.spatial.transform import Rotation
from author_clips import ASSETS, FRONT, FPS, add_accessor, pack_glb, read_glb
from dragon_curve import ChainSource

ROOT = ASSETS/'anims'
NAME = 'Move_SwimLeap'
START = 4
PHASE = 2


def ease(a, b, t):
    u = np.clip((t-a)/(b-a), 0, 1)
    return u**3*(10-15*u+6*u*u)


def load(name):
    src = ChainSource(ROOT/(name+'.glb'), FRONT)
    anim = src.doc['animations'][0]
    tracks = {}
    for channel in anim['channels']:
        target = channel['target']
        sampler = anim['samplers'][channel['sampler']]
        key = src.nodes[target['node']]['name'], target['path']
        tracks[key] = src.values(sampler['output']).copy()
        assert np.allclose(src.values(sampler['input']).ravel(),np.arange(len(tracks[key]))/FPS)
    return tracks


def generate():
    swim, leap = load('Swim_Gaze'),load('Move_SkyLeap')
    assert swim.keys() == leap.keys()
    travel = np.array(json.loads((ROOT/'Swim_Gaze.json').read_text()))
    ns = len(travel)-1
    key = FRONT[0], 'translation'
    nl = len(leap[key])-1
    frame = np.arange(ns+nl+1)
    t = frame/FPS
    # Advance the swimming clock on both sides. Its phase resets only at full leap weight.
    isw = (frame + PHASE*FPS - np.where(t>=7,nl,0))%ns
    ij = (frame-START*FPS)%nl
    w = ease(3.40,4.64,t)*(1-ease(9.08,10.60,t))
    doc, data = read_glb(ASSETS/'models/L_龙盘旋.glb')
    data = bytearray(data)
    nodes = {n['name']:i for i,n in enumerate(doc['nodes'])}
    parent = next(n for n in doc['nodes'] if nodes[FRONT[0]] in n.get('children',[]))
    scale = parent['scale'][2]
    time = add_accessor(doc,data,t,'SCALAR')
    anim = dict(name=NAME,channels=[],samplers=[])
    for (bone,prop),track in swim.items():
        left = track[isw].astype(float)
        right = leap[bone,prop][ij].astype(float)
        if prop=='rotation':
            r = Rotation.from_quat(left)
            diff = (r.inv()*Rotation.from_quat(right)).as_rotvec()
            values = (r*Rotation.from_rotvec(diff*w[:,None])).as_quat()
            flip = (values[1:]*values[:-1]).sum(1)<0
            values[1:] *= np.cumprod(np.where(flip,-1.,1.))[:,None]
            shape = 'VEC4'
        else:
            assert (bone,prop)==key
            values = left+(right-left)*w[:,None]
            # Convert the in-place swim's moving background to root travel.
            # Blend velocities to avoid dragging the hips to a new origin.
            vs = np.diff(track[:,2].astype(float))*scale-np.diff(travel)
            vj = np.diff(leap[key][:,2].astype(float))*scale
            mix = .5*(w[1:]+w[:-1])
            dz = vs[isw[:-1]]*(1-mix)+vj[ij[:-1]]*mix
            assert dz.max()<0
            follow = left[0,2]*scale + np.r_[0.,np.cumsum(dz)]
            values[:,2] = follow/scale
            shape = 'VEC3'
        idx = add_accessor(doc,data,values,shape)
        anim['channels'].append(dict(sampler=len(anim['samplers']),target=dict(node=nodes[bone],path=prop)))
        anim['samplers'].append(dict(input=time,output=idx,interpolation='LINEAR'))
    doc['animations']=[anim]
    (ROOT/(NAME+'.glb')).write_bytes(pack_glb(doc,data))
    (ROOT/(NAME+'.json')).write_text(json.dumps(follow.tolist()))
    print('travel',follow[0]-follow[-1], 'forward speed',-dz.max()*FPS,-dz.min()*FPS)


if __name__=='__main__':
    generate()

