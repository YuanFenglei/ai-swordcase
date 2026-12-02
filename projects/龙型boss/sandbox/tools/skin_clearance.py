"""Evaluate actual linearly skinned vertices of the sandbox rig at every authored key."""
from functools import cache
import numpy as np
from scipy.ndimage import gaussian_filter1d, maximum_filter1d
from scipy.spatial.transform import Rotation


def skinned_floor(doc, binary):
    def values(index):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        width = {"VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        dtype = np.dtype({5126:"<f4", 5121:"u1", 5123:"<u2"}[a["componentType"]])
        return np.ndarray((a["count"],width),dtype,buffer=binary,
                          offset=v.get("byteOffset",0)+a.get("byteOffset",0),
                          strides=(v.get("byteStride",width*dtype.itemsize),dtype.itemsize))

    nodes = doc["nodes"]
    parents = {c:i for i,n in enumerate(nodes) for c in n.get("children",[])}
    animation = doc["animations"][0]
    tracks = {(c["target"]["node"],c["target"]["path"]):
              values(animation["samplers"][c["sampler"]]["output"]) for c in animation["channels"]}
    count = max(len(keys) for keys in tracks.values())

    @cache
    def world(i):
        node = nodes[i]
        m = np.tile(np.eye(4), (count,1,1))
        q = tracks.get((i,"rotation"),node.get("rotation",[0,0,0,1]))
        m[:,:3,:3] = Rotation.from_quat(q).as_matrix()*np.asarray(node.get("scale",[1,1,1]))
        m[:,:3,3] = tracks.get((i,"translation"),node.get("translation",[0,0,0]))
        return world(parents[i]) @ m if i in parents else m

    floor = np.full(count,np.inf)
    for node in nodes:
        if "skin" not in node:
            continue
        skin = doc["skins"][node["skin"]]
        inverses = values(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
        # Only the world-Y row of each joint transform contributes to floor contact.
        joint_y = np.stack([world(i)[:,1,:] for i in skin["joints"]],axis=1)
        for primitive in doc["meshes"][node["mesh"]]["primitives"]:
            attr = primitive["attributes"]
            pos, weights, joints = (values(attr[k]) for k in ("POSITION","WEIGHTS_0","JOINTS_0"))
            xyz1 = np.column_stack((pos,np.ones(len(pos))))
            local = np.einsum("vjab,vb->vja",inverses[joints],xyz1)*weights[:,:,None]
            for f,row in enumerate(joint_y):
                y = np.einsum("vjd,vjd->v",row[joints],local)
                floor[f] = min(floor[f],float(y.min()))
    return floor


def smooth_clearance(floor, target, looped):
    # A Gaussian inside a maximum filter's footprint gives a smooth upper bound
    # on the required lift at every frame. Wrap unique samples only on loops.
    need = np.maximum(0,target-floor)
    if looped:
        need = need[:-1]
    mode = "wrap" if looped else "nearest"
    radius = 5
    upper = maximum_filter1d(need,2*radius+1,mode=mode)
    lift = gaussian_filter1d(upper,2.1,mode=mode,radius=radius)
    return np.r_[lift,lift[0]] if looped else lift
