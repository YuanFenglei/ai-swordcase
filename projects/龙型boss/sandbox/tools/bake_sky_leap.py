"""Original single-pass sky leap: deterministic control curves, no motion files."""
import json
import numpy as np
from scipy.integrate import cumulative_trapezoid
from scipy.interpolate import CubicHermiteSpline
from scipy.spatial.transform import Rotation as R
from bake_sky_weave import FRONT, CHAIN, FPS, unit, bake
from bake_swim import folder, c, rest, dist
from bake_swim_glide import limb
from bake_swim_gaze import look

NAME = 'Move_SkyLeap'
LENGTH = 80.
SECONDS = 6
COUNT = FPS*SECONDS
# Arc stations: gather low, thrust, hang, descend, catch, coast.
clock = CubicHermiteSpline([0,.72,1.62,2.38,3.02,4.12,5.2,6],
                          [0,5,20,29,34,53,71,80],[9,9,16,7,11,20,12,9])
def pulse(q, center, width):
    d = (q-center+40)%LENGTH-40
    return np.exp(-.5*(d/width)**2)

def attitude(q):
    pitch = (1.31*pulse(q,17,5.6)-1.10*pulse(q,39,6.4)
             -.36*pulse(q,4,3.3)+.21*pulse(q,52,4.3))
    yaw = .39*np.sin(q*np.pi/20)+.14*np.sin(q*np.pi/10)
    return yaw,pitch

grid = np.linspace(-40,120,16001)
yaw,pitch = attitude(grid)
forward = np.column_stack((-np.sin(yaw)*np.cos(pitch),np.sin(pitch),-np.cos(yaw)*np.cos(pitch)))
path = cumulative_trapezoid(forward,grid,axis=0,initial=0)
path -= path[4000].copy()
# Close transverse drift, retain longitudinal travel.
path[:,:2] -= grid[:,None]*path[12000,:2]/LENGTH

def point(q):
    return np.array([np.interp(q,grid,v) for v in path.T])+[0,5,0]

def gesture(q,side,rear):
    # Open the hands into ascent; hocks extend later, then fan at the catch.
    drive = pulse(q,9 if rear else 10,3.6)
    catch = pulse(q,46,4.6)
    bank = np.sin(2*np.pi*(q-17)/LENGTH)
    reach = .15+.73*drive+.68*catch+.11*side*bank
    glide = .37+.58*pulse(q,22,7)+.40*pulse(q,37,4)-.28*catch
    return np.clip(reach,0,1),glide,side*bank

def pose(t):
    s = float(clock(t))
    hip = point(s-dist[10])
    out = {}
    for i,key in enumerate(CHAIN):
        j = i-1 if i<=10 else i+1
        j = min(len(CHAIN)-1,max(0,j))
        q = s-(dist[i]+dist[j])*.5
        heading,elevation = attitude(q)
        trail = max(0,(dist[i]-12)/15)
        rip = .075*np.sin(2*np.pi*(s-1.6*dist[i])/20)
        heading += (.65+1.8*trail)*rip
        elevation += .11*trail*np.cos(2*np.pi*(s-1.45*dist[i])/20)
        roll = (.84*pulse(q,27,6)-.51*pulse(q,43,5)+.14*np.sin(q*np.pi/20))
        out[key] = R.from_euler('YXZ',[heading,elevation,roll])
    # Look into the next section of the arc, including the dip before the catch.
    look(out,hip,point(s+5.2))
    for rear in (False,True):
        q = s-dist[10 if rear else 3]
        for side in (-1,1):
            reach,glide,bank = gesture(q,side,rear)
            curl = gesture(q-1.2,side,rear)[0]
            limb(out,rear,side,reach,glide,bank,curl)
    return {k:r.as_euler('YXZ',degrees=True) for k,r in out.items()},hip-rest[FRONT[0]]

if __name__=='__main__':
    poses=[pose(i/FPS) for i in range(COUNT+1)]
    (folder/(NAME+'.glb')).write_bytes(bake(c.doc,c.data,NAME,COUNT,poses))
    follow = [float((r+rest[FRONT[0]])[2]) for _,r in poses]
    (folder/(NAME+'.json')).write_text(json.dumps(follow))
    print('travel',poses[-1][1]-poses[0][1])

