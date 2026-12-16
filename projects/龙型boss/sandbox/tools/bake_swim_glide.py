"""Stage 3A. Compare passive trim and steering against Swim_Paddle at equal speed."""
from scipy.ndimage import gaussian_filter1d
from bake_swim import N, dt, folder, spine, rest, c
from bake_sky_weave import FRONT, UP, solve_limb, bake, unit
from scipy.spatial.transform import Rotation as R
import json
import numpy as np


def lagged(signal, delay):
    return np.roll(gaussian_filter1d(signal, 3, mode='wrap'), delay)


def control(frames, travel):
    speed = np.diff(travel)/dt
    accel = (np.roll(speed,-1)-np.roll(speed,1))/(2*dt)
    glide = lagged((speed-speed.min())/np.ptp(speed), 2)
    brake = lagged(np.maximum(-accel,0)/max(-accel), 1)
    for rear in (False, True):
        anchor = FRONT[1 if rear else 7]
        axis = np.array([r[anchor].apply([0.,0.,-1.]) for r,_ in frames])
        yaw = np.arctan2(-axis[:,0], -axis[:,2])
        turn = lagged((np.roll(yaw,-1)-np.roll(yaw,1))/(2*dt), 4 if rear else 2)
        for sign in (1,-1):
            spread = np.clip(sign*turn/max(abs(turn)),0,1)
            reach = lagged(.83*spread**2 + .75*brake, 4 if rear else 0)
            yield rear, sign, np.clip(reach,0,1), glide, turn*sign


def limb(out,rear,sign,reach,glide,roll,relax):
    pre = 'Bip001 '+('L ' if sign==1 else 'R ')
    base = out[FRONT[1 if rear else 7]]
    if rear:
        bones = ('Thigh','Calf','HorseLink')
        end,digit = 'Foot','Toe'
        goal = [sign*(.25+.38*reach),-.38-.34*reach,.40+.29*glide-.85*reach]
        pole = [sign*.39,-.62,-1.]
        out[pre+bones[2]] = base*R.from_euler('X',-.78-.33*glide+.92*reach)
        angle = -.90-.32*glide+.92*relax
    else:
        bones = ('UpperArm','Forearm','Hand')
        end,digit = 'Hand','Finger'
        goal = [sign*(.34+.53*reach),-.78+.19*glide-.32*reach,.95+.34*glide-1.52*reach]
        pole = [sign*.33,.12,1.]
        out[pre+'Clavicle'] = base*R.from_euler('Y',sign*(.39*reach-.17))
        angle = -1.24-.28*glide+1.35*relax
    target = base.apply(goal)
    hit = solve_limb(rest,out,[pre+b for b in bones],np.zeros(3),target,base.apply(pole))
    assert np.linalg.norm(hit-target)<1e-5
    palm = base*R.from_euler('YXZ',[-sign*(.20+.28*reach),angle,.26*sign*roll])
    out[pre+end] = palm
    for j in range(4):
        root = pre+digit+str(j)
        axis = unit(np.cross(rest[root+'1']-rest[root],-UP))
        fan = R.from_euler('Y',sign*(j-1.5)*.19*(.48-relax))
        for key,gain in [(root,.52),(root+'1',1.)]:
            out[key] = palm*fan*R.from_rotvec(axis*gain*(.52-.41*relax))


if __name__=='__main__':
    frames = [spine(i*2*np.pi/N) for i in range(N)]
    travel = (folder/'Swim_Paddle.json').read_bytes()
    for rear,sign,reach,glide,roll in control(frames,json.loads(travel)):
        delayed = lagged(reach,3 if rear else 2)
        for i,(out,_) in enumerate(frames):
            limb(out,rear,sign,reach[i],glide[i],roll[i],delayed[i])
    poses = [({k:v.as_euler('YXZ',degrees=True) for k,v in r.items()},x[10]-rest[FRONT[0]]) for r,x in frames]
    name = 'Swim_Glide'
    (folder/(name+'.glb')).write_bytes(bake(c.doc,c.data,name,N,poses+[poses[0]]))
    (folder/(name+'.json')).write_bytes(travel)
