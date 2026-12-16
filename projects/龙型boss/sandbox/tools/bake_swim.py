"""Two in-place swim studies. Forward speed is integrated separately for the flowing background."""
from bake_sky_weave import *
from bake_sky_weave import stroke
import json
from pathlib import Path

N=240
dt=1/FPS
folder=ASSETS/'anims'
c=ChainSource(ASSETS/'models/L_龙盘旋.glb',[])
c.chain=list(range(len(c.nodes)))
rest=dict(zip([n['name'] for n in c.nodes],c.sample({'channels':[]},np.array([0.]))[0]))
dist=np.r_[0,np.cumsum(np.linalg.norm(np.diff([rest[n] for n in CHAIN],axis=0),axis=1))]
u=dist/dist[-1]


def tucked():
    # Collapse the limb regions on this preview mesh only, preserving seam triangles.
    buf=bytearray(c.data)
    def arr(i):
        a=c.doc['accessors'][i]; v=c.doc['bufferViews'][a['bufferView']]
        return np.frombuffer(buf,{5123:'<u2',5121:'u1',5126:'<f4'}[a['componentType']],
            a['count']*{'VEC3':3,'VEC4':4}[a['type']],v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],-1)
    x,j,w=arr(0),arr(3),arr(4)
    names=[c.nodes[i]['name'] for i in c.doc['skins'][0]['joints']]
    for k,name in enumerate(names):
        if not name.startswith(('Bip001 L ','Bip001 R ')): continue
        mask=(j[np.arange(len(x)),w.argmax(1)]==k)
        rear=name.split()[2].startswith(('Thigh','Calf','Horse','Foot','Toe'))
        x[mask]=np.column_stack((np.sign(x[mask,0])*(59 if rear else 53),np.full(mask.sum(),132),np.full(mask.sum(),638 if rear else -239)))
        j[mask]=names.index(FRONT[1 if rear else 7])
        w[mask]=[1,0,0,0]
    return buf


def spine(t):
    # A slow change of heading superimposed on three posterior travelling waves.
    phase=3*t+.43*sin(2*t)
    turn=.59*sin(t-3.7*u)
    wave=phase-7.8*u
    yaw=turn+(.14+.83*u)*sin(wave)
    pitch=.16*cos(2*t-4*u)+.09*cos(wave)
    bank=-.24*cos(t-3.7*u)+.12*sin(wave)
    r=R.from_euler('YXZ',np.stack([yaw,pitch,bank],1))
    out=dict(zip(CHAIN,r))
    pts=[np.zeros(3)]
    for i,(a,b) in enumerate(zip(CHAIN,CHAIN[1:])):
        pts.append(pts[-1]+out[b if i<10 else a].apply(rest[b]-rest[a]))
    pts=np.array(pts)
    pts-=np.average(pts,axis=0,weights=1-.55*u)
    pts[:,0]+=1.45*sin(t-.7)
    pts[:,1]+=5+.45*cos(t)
    return out,pts


def flow(x,extra):
    # Lumped axial momentum, anisotropic quadratic resistance on each segment.
    seg=np.diff(x[:,:,[0,2]],axis=1)
    length=np.linalg.norm(seg,axis=2)
    normal=seg[:,:,[1,0]]*[1,-1]/length[:,:,None]
    mid=(x[:,:-1]+x[:,1:])*.5
    vel=(np.roll(mid,-1,0)-np.roll(mid,1,0))[:,:,[0,2]]/(2*dt)
    speed=2.
    run=[]
    for i in list(range(N))*10:
        vn=((vel[i]-[0,speed])*normal[i]).sum(1)
        thrust=np.average(vn*abs(vn)*normal[i,:,1],weights=length[i]*(1-u[:-1]*.65))
        speed+=dt*(thrust+extra[i]-.105*speed*abs(speed))*.45
        run.append(speed)
    assert abs(run[-1]-run[-N-1])<1e-4
    return np.cumsum([0]+run[-N:])*dt


def rhythm():
    # Four phase oscillators, entrained to the travelling wave and diagonal partners.
    lag=np.array([0.,pi,pi+.57,.57])
    q=lag.copy()
    seq=[]
    for k in range(N*6):
        t=k*2*pi/N
        seq.append(q.copy())
        err=q-lag
        q+=dt*(6*pi/8+4*sin(3*t+.43*sin(2*t)-err)+2*sin(err[None,:]-err[:,None]).mean(1))
    return np.array(seq[-N:])



if __name__=='__main__':
    phases=rhythm()
    frames=[spine(i*2*pi/N) for i in range(N)]
    for active,name in enumerate(['Swim_Wave','Swim_Paddle']):
        poses=[]
        for i,(r,x) in enumerate(frames):
            out=r.copy()
            if active: stroke(rest,out,0,angles=phases[i])
            poses.append(({k:v.as_euler('YXZ',degrees=True) for k,v in out.items()},x[10]-rest[FRONT[0]]))
        thrust=active*.92*np.square(np.maximum(0,sin(phases))).sum(1)
        travel=flow(np.array([x for _,x in frames]),thrust)
        print(name,travel[-1],np.diff(travel).min()/dt,np.diff(travel).max()/dt)
        path=folder/(name+'.glb')
        path.write_bytes(bake(c.doc,c.data if active else tucked(),name,N,poses+[poses[0]]))
        path.with_suffix('.json').write_text(json.dumps(travel.tolist()))
