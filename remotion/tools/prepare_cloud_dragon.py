"""Prepare the recovered Mesh and ANI preview for the CloudDragon composition.

Usage: python prepare_cloud_dragon.py path/to/dragon.Mesh path/to/preview.html
"""
import argparse
import base64
import json
import re
import struct
from pathlib import Path
from PIL import Image

import cv2
import numpy as np
from scipy.interpolate import CubicSpline
from scipy.io import wavfile
from scipy.ndimage import gaussian_filter1d
from scipy.signal import butter, sosfilt
from scipy.spatial.transform import Rotation

OUT = Path(__file__).resolve().parents[1] / "public" / "cloud-dragon"
FPS, SECONDS = 24, 12


def smooth(value):
    v = np.clip(value, 0, 1)
    return v * v * (3 - 2 * v)


def read_joints(path):
    data = path.read_bytes()
    integer = lambda at: struct.unpack_from("<I", data, at)[0]
    offset = integer(188)
    count = integer(offset)
    offset += 4
    names, parents, joints = [], [], []
    for _ in range(count):
        for target in (names, parents):
            target.append(data[offset:offset+30].split(b"\0")[0].decode("gbk"))
            offset += 30
        offset += 4 + 30 * integer(offset)
        inverse = np.frombuffer(data, "<f4", 16, offset).reshape(4, 4).T
        joints.append(np.linalg.inv(inverse)[:3, 3])
        offset += 132 + 8 * integer(offset + 128)
    return names, parents, np.array(joints)


def prepare_rig(mesh, preview):
    embedded = re.search(r"const a=(\{.*?\}),T=THREE", preview.read_text("utf8")).group(1)
    data = json.loads(embedded)
    (OUT / "scales.png").write_bytes(base64.b64decode(data.pop("tex")))
    normal_file = mesh.parents[4] / "特效" / "贴图" / "qt_其他" / "Z_龙舞a01_NRM.dds"
    Image.open(normal_file).convert("RGB").save(OUT / "scale-relief.png")
    names, parents, joints = read_joints(mesh)
    bone_count = len(names)
    original = np.frombuffer(base64.b64decode(data.pop("mat")), "<f4").reshape(-1, bone_count, 3, 4)
    chain_names = ["Bip001 Head", "Bip001 Neck2", "Bip001 Neck1", "Bip001 Neck"]
    chain_names += ["Bip001 Spine" + str(i) for i in range(5, 0, -1)] + ["Bip001 Spine", "Bip001 Pelvis"]
    chain_names += ["Bone" + str(i) for i in range(36, 27, -1)]
    chain = [names.index(n) for n in chain_names]
    owner = []
    for bone in range(bone_count):
        parent = bone
        while parent not in chain:
            parent = names.index(parents[parent])
        owner.append(parent)
    distances = np.r_[0, np.cumsum(np.linalg.norm(np.diff(joints[chain], axis=0), axis=1))]
    # One world-space flight path. Each joint reaches the same bend as the head,
    # delayed by its distance down the spine. Coordinates are in source mesh units.
    guides = np.array([
        [0,-95,960], [0,-42,715], [0,6,520], [5,42,285],
        [38,7,64], [156,-20,-126], [335,152,-208], [448,395,-305],
        [349,627,-375], [110,734,-415], [-170,679,-418], [-401,503,-389],
        [-545,299,-288], [-550,75,-192], [-422,-83,-135],
        [-225,-155,-164], [-15,-168,-300], [166,-125,-520],
        [364,-28,-749], [405,-2,-1050], [461,51,-1420]
    ], dtype=float)
    knots = np.r_[0, np.cumsum(np.linalg.norm(np.diff(guides, axis=0), axis=1))]
    samples = np.linspace(0, knots[-1], 12000)
    rough_path = CubicSpline(knots, guides, bc_type="natural")(samples)
    soft_path = gaussian_filter1d(rough_path, 90/(samples[1]-samples[0]), axis=0, mode="nearest")
    spline = CubicSpline(samples, soft_path, bc_type="natural")
    arc = np.r_[0, np.cumsum(np.linalg.norm(np.diff(spline(samples), axis=0), axis=1))]
    final_station = np.interp(knots[2], samples, arc)
    times = np.arange(SECONDS*FPS) / FPS
    packed, cameras, centers = [], [], []
    for t in times:
        progress = t / SECONDS
        # Constant forward motion with a broad acceleration as the head clears the bank.
        travel = 460 * (.45*progress + .55*smooth(progress))
        lead = final_station + 460 - travel
        path_distances = lead + distances
        coeff = np.interp(path_distances, arc, samples)
        positions_chain = spline(coeff)
        tangent = spline(coeff, 1)
        tangent /= np.linalg.norm(tangent, axis=1)[:,None]
        right = np.cross([0,1,0], tangent)
        right /= np.linalg.norm(right, axis=1)[:,None]
        frames = np.stack([right,np.cross(tangent,right),tangent],axis=2)
        bank = 13*np.sin(path_distances/460 + .12*t)
        frames = frames @ Rotation.from_euler("z",bank[:,None],degrees=True).as_matrix()
        # Animate claws and whiskers locally from the recovered ANI; their parents
        # get the new spine pose without inheriting its old turn.
        sample = (len(original)-1) * smooth(progress)
        i = int(sample)
        src = original[i] + (sample-i)*(original[min(i+1,len(original)-1)]-original[i])
        old_r = Rotation.from_matrix(src[:,:,:3]).as_matrix()
        old_p = np.einsum("bij,bj->bi",src[:,:,:3],joints)+src[:,:,3]
        rotations = dict(zip(chain,frames))
        positions = dict(zip(chain,positions_chain))
        centers.append(positions_chain)
        head = positions_chain[0]/1000
        front = -tangent[0]
        # The lens itself travels a continuous arc about the moving head.
        orbit = smooth((t-.85)/8.15)
        azimuth = np.arctan2(front[0],front[2]) - np.deg2rad(88*(1-orbit))
        elevation = np.deg2rad(-5 - 17*smooth((t-2)/7))
        direction = np.array([np.sin(azimuth)*np.cos(elevation), np.sin(elevation),
                              np.cos(azimuth)*np.cos(elevation)])
        dist = 1.3 - .36*smooth((t-1.4)/3.7) + .04*smooth((t-6.2)/3.6)
        eye = head + dist*direction
        target = head - front*(.24*(1-orbit)) + np.array([0,.025-.015*orbit,0])
        cameras.append(dict(eye=eye.tolist(),target=target.tolist()))
        matrices = []
        for b,anchor in enumerate(owner):
            relative = rotations[anchor]@old_r[anchor].T
            rot = relative@old_r[b]
            pos = positions[anchor]+relative@(old_p[b]-old_p[anchor])
            matrices.append(np.column_stack([rot,pos-rot@joints[b]]))
        packed.append(matrices)
    centers = np.array(centers)
    segments = np.diff(centers, axis=1)
    lengths = np.linalg.norm(segments, axis=2)
    directions = segments / lengths[:,:,None]
    angles = np.degrees(np.arccos(np.clip(np.sum(directions[:,:-1]*directions[:,1:],axis=2),-1,1)))
    print(f"5–6 s: max adjacent segment bend {angles[5*FPS:6*FPS+1].max():.1f} degrees; "
          f"max inter-frame joint movement {np.linalg.norm(np.diff(centers[5*FPS:6*FPS+1],axis=0),axis=2).max():.2f} model units")
    (OUT/"camera.json").write_text(json.dumps(cameras,separators=(",",":")),encoding="utf8")
    np.array(packed,dtype="<f4").tofile(OUT / "poses.bin")
    data.update(frames=len(times),fps=FPS)
    (OUT / "rig.json").write_text(json.dumps(data,separators=(",",":")),encoding="utf8")


def make_clouds():
    # Integrate a lit 3D density field into soft particles. Their transparent
    # boundaries and depth-tested placement allow solid body sections to cross them.
    from scipy.ndimage import shift
    w,h,depth = 416,256,44
    z,y,x = np.ogrid[-1:1:depth*1j,-1:1:h*1j,-1:1:w*1j]
    for seed in range(3):
        rng = np.random.default_rng(4073+seed)
        noise = np.zeros((depth,h,w),np.float32)
        for freq,amp in [(3,.42),(6,.21),(12,.12),(24,.07),(48,.033),(80,.017)]:
            coarse = rng.normal(size=(max(3,freq//2),freq,freq*2)).astype("f")
            sheets = [cv2.resize(layer,(w,h),interpolation=cv2.INTER_CUBIC) for layer in coarse]
            for i,at in enumerate(np.linspace(0,len(sheets)-1.001,depth)):
                k=int(at)
                noise[i] += amp*(sheets[k]+smooth(at-k)*(sheets[k+1]-sheets[k]))
        shape = np.zeros_like(noise)
        for cx,cy,cz,rx,ry,rz in [
            (-.44,.09,0,.48,.41,.69),(-.13,-.17,.07,.53,.52,.73),
            (.24,.11,-.14,.55,.52,.65),(.56,.16,.09,.37,.33,.54),
            (-.65,.24,-.15,.29,.28,.42)]:
            shape = np.maximum(shape,1.05-((x-cx)/rx)**2-((y-cy)/ry)**2-((z-cz)/rz)**2)
        envelope=np.clip(1-abs(x)**7-abs(y)**7,0,1)
        density=np.maximum(0,shape-.29+.48*noise)*envelope
        # Shadow toward the upper-left light; integrate from the back of the bank.
        shadow=np.zeros_like(density)
        for step in [1,3,6,10,15]:
            shadow += shift(density,(step*.45,step*1.7,step*2.6),order=1,prefilter=False)*.36
        rgb=np.zeros((h,w,3))
        opacity=np.zeros((h,w))
        for i in range(depth):
            a=1-np.exp(-density[i]*.27)
            light=np.exp(-shadow[i]*1.9)
            shade = np.array([42,56,65])+light[:,:,None]*np.array([109,105,92])
            rgb=rgb*(1-a[:,:,None])+shade*a[:,:,None]
            opacity=opacity*(1-a)+a
        rgb/=np.maximum(opacity[:,:,None],1e-5)
        pixels=np.uint8(np.clip(np.dstack([rgb,255*opacity]),0,255))
        Image.fromarray(pixels).save(OUT/f"cloud-{seed}.png")


def make_atmosphere():
    sr=48000
    t=np.arange(SECONDS*sr)/sr
    rng=np.random.default_rng(952)
    def band(lo,hi):
        v=sosfilt(butter(3,[lo,hi],fs=sr,btype="bandpass",output="sos"),rng.normal(size=t.size))
        return v/(np.std(v)+1e-9)
    thunder=np.zeros_like(t)
    for start,level in [(0.35,.8),(4.8,.55),(7.58,1)]:
        age=np.maximum(0,t-start)
        thunder+=level*(1-np.exp(-age*5))*np.exp(-age*1.15)
    bass=band(24,95)*(.026+.10*thunder)
    wind=band(120,1350)*(.012+.011*np.sin(t*.83)**2)
    passing=np.exp(-((t-4.25)/1.12)**2)
    air=band(380,2600)*passing*.031
    tone=.031*np.sin(2*np.pi*(41*t+.7*np.sin(t*.8)))+.018*np.sin(2*np.pi*61.74*t)
    env=smooth(t/.55)*smooth((SECONDS-t)/.9)
    stereo=np.column_stack([bass+tone+wind+air,bass+tone+.82*np.roll(wind,471)+.92*np.roll(air,277)])
    wavfile.write(OUT/"storm.wav",sr,np.int16(np.clip(stereo*env[:,None],-.98,.98)*32767))


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("mesh",type=Path)
    parser.add_argument("preview",type=Path)
    args=parser.parse_args()
    OUT.mkdir(parents=True,exist_ok=True)
    prepare_rig(args.mesh,args.preview)
    make_clouds()
    make_atmosphere()
