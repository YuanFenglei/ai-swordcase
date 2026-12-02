"""Bake the six source-specific routes between the handbook's three AC layers."""
from functools import cache

import numpy as np
from scipy.spatial.transform import Rotation

from author_clips import ASSETS, FPS, FRONT, TAIL, add_accessor, bake, pack_glb, read_glb, unpack_glb
from prompt_air import U, V, structure
from prompt_ground import GroundRig, ground_idle, ramp
from skin_clearance import skinned_floor
from transition_bridge import DEFAULTS, tracks


OUT = ASSETS / "prompt_anims"
MODEL = ASSETS / "models/L_龙盘旋.glb"
ROUTES = {
    "Trans_Takeoff": ("Idle_Ground", "Idle_Air", 54),
    "Trans_Takeoff_FromEnrage": ("Idle_Enrage", "Idle_Air", 54),
    "Trans_DiveLand": ("Idle_Air", "Idle_Ground", 54),
    "Trans_DiveLand_FromEnrage": ("Idle_Enrage", "Idle_Ground", 54),
    "Trans_Phase2Roar": ("Idle_Ground", "Idle_Enrage", 69),
    "Trans_Phase2Roar_FromAir": ("Idle_Air", "Idle_Enrage", 69),
}


def planted(rig, crouch):
    p = ground_idle(0)
    p.hip += [0, -.23*crouch, .05*crouch]
    p.front[:, 1] += np.array([0, -2, -3, -3, -3, -2, -1, 0, 7, 18, 16])*crouch
    p.tail[:, 0] -= 12*V*crouch
    return rig.pose(p)


def aerial(shape):
    if shape in ("climb", "unroll"):
        late = int(shape == "unroll")
        yaw = 31*np.sin(3.8*U+.7+late) - 18*U
        front = (31-14*late)*np.sin(2.5*U) + (32-19*late)*U
        tail = -11*np.sin(3*V-1.4*late) - 16*V*late
        return structure(yaw, front, (44+15*V)*np.sin(3.8*V-1.1*late), tail,
                         16-9*late, [.42*late, 2.8, -1.4+.4*late], .52+.23*late, 4, 1.7+late)
    if shape in ("wheel", "dive", "flare"):
        yaw, pitch, turn, offset = {
            "wheel": (46*np.sin(3.1*U)-34*U, 11*np.sin(2.6*U)-22*U, 24, [1.0,3.3,-.45]),
            "dive": (16*np.sin(4.1*U)-7*U, -8-20*U, 13, [.5,2.,-2.55]),
            "flare": (12*np.sin(5.4*U), 7*np.sin(2.8*U)+27*U, -10, [0,1.35,-2.25]),
        }[shape]
        tail_pitch = {"wheel": -12, "dive": -25, "flare": -7}[shape]
        return structure(yaw,pitch,38*np.sin(3.3*V+.4),tail_pitch*np.sin(2.1*V),
                         turn,offset,.25 if shape=="flare" else .78,3,2.)
    if shape=="gather":
        return structure(49*np.sin(4.2*U)-23*U, 9*np.sin(3.7*U)-13*U,
                         -45-127*V, -6*np.sin(3*V),-8,[-.15,1.1,-1.],
                         .94,-5,1.)
    # Push the shoulders up and open all four limbs. The repeating inhale and
    # head tremor are phase-specific while the roar holds its skyward line.
    phase = {"call": 0, "crest": 1, "echo": 2}[shape]
    yaw = 23*np.sin(3.4*U) - 14*U + 3*phase*U
    pitch = np.interp(U,[0,.24,.53,.74,1],[0,12,40,64,80]) + [0,5,-4][phase]*U
    return structure(yaw,pitch,(-39-81*V)+12*np.sin(4*V+phase),
                     -14*np.sin(2.7*V+phase), -5+3*phase,[0,2.4,-.7+.2*phase],
                     -.35+phase*.05, [18,30,17][phase], .8+.85*phase)


def build():
    base, binary=read_glb(MODEL)
    rig=GroundRig(base)
    nodes={n["name"]:i for i,n in enumerate(base["nodes"])}
    hip=(FRONT[0],"translation")
    parent=rig.parents[FRONT[0]]
    scale=base["nodes"][nodes[parent]]["scale"][1]

    @cache
    def state(name, edge):
        doc,payload=read_glb(OUT/(name+".glb"))
        return {key:val[edge] for key,val in tracks(doc,payload).items()},skinned_floor(doc,payload)[edge]

    @cache
    def special(name):
        if name=="push":
            pose=planted(rig,1)
        elif name=="land":
            pose=planted(rig,.62)
        else:
            pose=aerial(name)
        doc,payload=unpack_glb(bake(base,binary,name,1,[pose,pose]))
        return {key:val[0] for key,val in tracks(doc,payload).items()}

    for clip,(source,dest,n) in ROUTES.items():
        start,floor0=state(source,-1)
        finish,floor1=state(dest,0)
        # Each tuple is (30-fps key, authored shape, lowest skinned vertex Y).
        # A rage-to-air launch first drops onto the planted push pose from
        # the tighter airborne rage idle. Both landing routes plant at f42.
        if clip.startswith("Trans_Takeoff"):
            beats=[(12,"push",-.094),(27,"climb",1.48),(40,"unroll",2.80)]
        elif clip.startswith("Trans_DiveLand"):
            beats=[(10,"wheel",floor0+.45),(25,"dive",.53),(34,"flare",.24),(42,"land",-.094)]
        else:
            beats=[(16,"gather",max(-.07,floor0-.67)),(31,"call",1.60),
                   (39,"crest",1.93),(48,"echo",1.74)]
        keys=[(0,start,floor0)]+[(f,special(k),h) for f,k,h in beats]+[(n,finish,floor1)]
        doc,raw=read_glb(MODEL)
        data=bytearray(raw)
        animation={"name":clip,"channels":[],"samplers":[]}
        doc["animations"]=[animation]
        time=add_accessor(doc,data,np.arange(n+1)/FPS,"SCALAR")
        all_tracks=sorted(set().union(*(pose for _,pose,_ in keys)))
        goal=np.zeros(n+1)
        for key in all_tracks:
            bone,prop=key
            index=nodes[bone]
            rest=doc["nodes"][index].get(prop,DEFAULTS[prop])
            values=np.empty((n+1,len(rest)))
            for (first,lhs,lo),(last,rhs,hi) in zip(keys,keys[1:]):
                a=np.asarray(lhs.get(key,rest))
                b=np.asarray(rhs.get(key,rest))
                frames=np.arange(first,last+1)
                blend=ramp(frames,first,last)[:,None]
                if prop=="rotation":
                    start_rot=Rotation.from_quat(a)
                    delta=(start_rot.inv()*Rotation.from_quat(b)).as_rotvec()
                    values[frames]=(start_rot*Rotation.from_rotvec(blend*delta)).as_quat()
                else:
                    values[frames]=a+blend*(b-a)
                goal[frames]=lo+(hi-lo)*blend[:,0]
            if prop=="rotation":
                dots=np.sum(values[:-1]*values[1:],axis=1)
                values[1:]*=np.cumprod(np.where(dots<0,-1,1))[:,None]
            output=add_accessor(doc,data,values,"VEC4" if prop=="rotation" else "VEC3")
            animation["channels"].append({"sampler":len(animation["samplers"]),
                                          "target":{"node":index,"path":prop}})
            animation["samplers"].append({"input":time,"output":output,"interpolation":"LINEAR"})
        actual=skinned_floor(doc,data)
        positions=tracks(doc,data)[hip]
        positions[1:-1,1]+=(goal[1:-1]-actual[1:-1])/scale
        verified=skinned_floor(doc,data)
        if np.max(np.abs(verified-goal))>.0001 or np.min(verified)<-.097:
            raise ValueError(f"{clip} floor mismatch")
        (OUT/(clip+".glb")).write_bytes(pack_glb(doc,data))
        print(clip, f"{n/FPS:.2f}s", "lowest vertex at keys:",
              [round(float(verified[f]),3) for f,_,_ in keys],flush=True)


if __name__=="__main__":
    build()
