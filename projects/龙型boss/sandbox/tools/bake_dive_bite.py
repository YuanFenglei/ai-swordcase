"""Single aerial strike on the studio dragon. Travel is baked into the pelvis."""
import json
import numpy as np
from scipy.integrate import cumulative_trapezoid
from scipy.interpolate import CubicHermiteSpline
from scipy.spatial.transform import Rotation as R
from bake_swim import c, rest, dist, folder, CHAIN, FRONT, bake, FPS, ChainSource
from bake_swim_glide import limb
from bake_swim_gaze import look
from author_clips import unpack_glb, pack_glb, add_accessor
from skin_clearance import skinned_floor

NAME = 'Atk_DiveBite'
COUNT = 150
clock = CubicHermiteSpline([0,.57,.93,1.65,2.2,2.42,3.35,5],
                           [0,2.4,4.1,12,23,25.35,36,54],[7,1.6,8,19,16,7,13,9])

def pulse(x, m, w):
    return np.exp(-.5*((x-m)/w)**2)

def ease(a,b,x):
    v = np.clip((x-a)/(b-a),0,1)
    return v*v*(3-2*v)

def attitude(q):
    return (.52*np.sin((q-5)*.21)*(.98-.86*pulse(q,19,9)),
            .42*pulse(q,1,3)-1.17*pulse(q,14,5.9)+.82*pulse(q,31,4.6)-.24*pulse(q,45,4))

grid = np.linspace(-35,70,10501)
yaw,pitch = attitude(grid)
path = cumulative_trapezoid(np.column_stack((-np.sin(yaw)*np.cos(pitch),np.sin(pitch),
                                            -np.cos(yaw)*np.cos(pitch))),grid,axis=0,initial=0)
path -= path[5800].copy()
path[:,1] += 3.65

def point(q):
    return np.array([np.interp(q,grid,v) for v in path.T])

def jaw_skin():
    # This mesh has a modeled lip cleft. Keep upper canines and long whiskers on their
    # original joints. Blend the chin into the cheek at the corner of the mouth.
    buf = bytearray(c.data)
    x,y,z = c.values(0).T/100
    assert len(x)==5386 and c.doc['accessors'][3]['componentType']==5121
    joints = np.frombuffer(buf,'u1',len(x)*4,c.doc['bufferViews'][4]['byteOffset']).reshape(-1,4)
    weights = np.frombuffer(buf,'<f4',len(x)*4,c.doc['bufferViews'][5]['byteOffset']).reshape(-1,4)
    names = [c.nodes[i]['name'] for i in c.doc['skins'][0]['joints']]
    depth = -z
    lip = np.interp(depth,[6.23,6.32,6.48,6.68],[1.22,1.26,1.19,1.13])
    amount = ease(6.12,6.43,depth)
    amount[y<1.02] = 1
    mask = (depth>6.12)&(depth<6.695)&(y<lip)&(joints[:,0]==names.index(FRONT[-1]))
    # Separate fangs by connected surface beyond the mouth corner. A height
    # threshold alone catches the tips of the upper canines in the jaw.
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    faces = np.frombuffer(buf,'<u2',c.doc['accessors'][5]['count'],
                          c.doc['bufferViews'][6]['byteOffset']).reshape(-1,3)
    _,ix = np.unique(np.c_[x,y,z].round(4),axis=0,return_inverse=True)
    front = ix[faces[(depth[faces]>6.36).all(axis=1)]]
    graph = coo_matrix((np.ones(front.size),(front.ravel(),np.roll(front,1,1).ravel())),
                       shape=(ix.max()+1,)*2)
    components = connected_components(graph,directed=False)[1][ix]
    chin = np.unique(components[(depth>6.36)&(y<1)])
    mask[depth>6.36] = np.isin(components[depth>6.36],chin)
    assert np.all(weights[mask,2:]==0)
    joints[mask,1] = names.index('Bone14')
    weights[mask,0] = 1-amount[mask]
    weights[mask,1] = amount[mask]
    print('jaw vertices',mask.sum())
    return buf

def reach(t,side,rear):
    delay = (.32 if rear else 0)+side*.045
    return (.09+.39*pulse(t-delay,.57,.23)
            +(.66 if rear else .89)*pulse(t-delay,2.27,.23)
            +.24*pulse(t-delay,3.55,.38))

def hinged(data):
    # Rotate about a virtual hinge behind Bone14, preserving the rest skeleton.
    doc,raw = unpack_glb(data)
    buf = bytearray(raw)
    skin = doc['skins'][0]
    joint = next(i for i in skin['joints'] if c.nodes[i]['name']=='Bone14')
    parent = c.parents[joint]
    view = doc['bufferViews'][doc['accessors'][skin['inverseBindMatrices']]['bufferView']]
    inv = np.frombuffer(raw,'<f4',16*len(skin['joints']),view['byteOffset']).reshape(-1,4,4)
    basis = inv[skin['joints'].index(parent)].T[:3,:3].copy()
    lever = np.array([0.,.065,-.265])
    delta = np.array([R.from_euler('X',jaw_angle(i/FPS),degrees=True).apply(lever)-lever
                      for i in range(COUNT+1)])
    local = c.nodes[joint]['translation']+100*delta@basis.T
    anim = doc['animations'][0]
    anim['channels'].append({'target':{'node':joint,'path':'translation'},'sampler':len(anim['samplers'])})
    anim['samplers'].append({'input':anim['samplers'][0]['input'],'output':add_accessor(doc,buf,local,'VEC3'),'interpolation':'LINEAR'})
    return pack_glb(doc,buf)

def opening(t):
    return ease(1.51,2.02,t)*(1-ease(62/FPS,66/FPS,t))

def jaw_angle(t):
    return 5-36*opening(t)+4*pulse(t,2.225,.083)

def pose(t):
    s = float(clock(t))
    head = point(s)
    out = {}
    for i,key in enumerate(CHAIN):
        j = np.clip(i-1 if i<=10 else i+1,0,len(CHAIN)-1)
        q = s-(dist[i]+dist[j])*.5
        a,b = attitude(q)
        u = dist[i]/dist[-1]
        a += (.06+.51*u**2)*np.sin(.32*s-9*u)+.38*pulse(t,.57,.31)*np.sin(8*u-1)
        b += .17*u*np.cos(.34*s-10*u)
        bank = .54*pulse(q,4,5)-.43*pulse(q,26,4)+.21*np.sin(.23*q-2*u)
        out[key] = R.from_euler('YXZ',[a,b,bank])
    # Anchor the skull on the arc. Ease from target lock to the exit tangent
    # before crossing the target, so the neck never turns back on the strike.
    def span():
        return sum(out[k].apply(rest[n]-rest[k]) for k,n in zip(FRONT,FRONT[1:]))
    aim = point(23)+[0,-.72,-1.3]
    blend = ease(17,22.6,s)
    guide = point(s+3.4)+[0,-1.42*pulse(t,2.2,.12),0]
    look(out,head-span(),(1-blend)*aim+blend*guide)
    hip = head-span()
    gape = opening(t)
    bite = pulse(t,2.225,.083)
    out[FRONT[-1]] *= R.from_euler('X',.34*gape-.105*bite)
    out['Bone14'] = out[FRONT[-1]]*R.from_euler('X',jaw_angle(t),degrees=True)
    for rear in (False,True):
        for side in (-1,1):
            r = reach(t,side,rear)
            g = .38+.59*pulse(t,1.55+.22*rear,.34)-.31*r
            limb(out,rear,side,r,g,side*np.sin(.22*s),reach(t-(3 if rear else 2)/FPS,side,rear))
    return {k:v.as_euler('YXZ',degrees=True) for k,v in out.items()},hip-rest[FRONT[0]]

if __name__=='__main__':
    poses = [pose(i/FPS) for i in range(COUNT+1)]
    file = folder/(NAME+'.glb')
    file.write_bytes(hinged(bake(c.doc,jaw_skin(),NAME,COUNT,poses)))
    src = ChainSource(file,CHAIN)
    anim = src.doc['animations'][0]
    pts = src.sample(anim,np.arange(COUNT+1)/FPS)
    floor = skinned_floor(src.doc,src.data)
    err = abs(np.linalg.norm(np.diff(pts,axis=1),axis=2)-np.diff(dist)).max()
    print('floor',floor.min(),'length error',err,'root',pts[-1,10]-pts[0,10])
    print('low frames',pts[:,[0,4,10,19],1].argmin(0))
    assert np.isfinite(pts).all() and err<1e-4 and floor.min()>0
    angles = {}
    for ch in anim['channels']:
        if ch['target']['path']=='rotation':
            rot = R.from_quat(src.values(anim['samplers'][ch['sampler']]['output']))
            angles[src.nodes[ch['target']['node']]['name']] = np.degrees((rot[1:]*rot[:-1].inv()).magnitude()).max()
    print(sorted(angles.items(),key=lambda x:-x[1])[:5])
    file.with_suffix('.json').write_text(json.dumps(pts[:,[0,10,19]].tolist()))
