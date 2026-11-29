import React, {useEffect, useLayoutEffect, useMemo, useState} from "react";
import {ThreeCanvas} from "@remotion/three";
import {Audio} from "@remotion/media";
import {useLoader, useThree} from "@react-three/fiber";
import * as T from "three";
import {
  AbsoluteFill, Img, Sequence, staticFile, useCurrentFrame, useDelayRender, useVideoConfig,
} from "remotion";

const asset = (name) => staticFile("cloud-dragon/" + name);
const smooth = (v) => {
  const x = Math.max(0, Math.min(1, v));
  return x*x*(3-2*x);
};
const ease = (time, start, end) => smooth((time-start)/(end-start));
const decode = (encoded, Type) => new Type(Uint8Array.from(atob(encoded), c => c.charCodeAt(0)).buffer);

function useDragonAssets() {
  const {delayRender, continueRender, cancelRender} = useDelayRender();
  const [handle] = useState(() => delayRender("Loading dragon mesh and recovered animation"));
  const [data, setData] = useState(null);
  useEffect(() => {
    let active = true;
    async function read(name, mode) {
      const response = await fetch(asset(name));
      if (!response.ok) throw new Error("Failed to load " + name);
      return response[mode]();
    }
    Promise.all([read("rig.json","json"), read("poses.bin","arrayBuffer"), read("camera.json","json")]).then(([rig, poses, cameras]) => {
      if (!active) return;
      setData({
        positions: decode(rig.pos, Float32Array), normals: decode(rig.normal, Float32Array),
        uv: decode(rig.uv, Float32Array), indices: decode(rig.faces, Uint16Array),
        weights: decode(rig.weight, Float32Array), joints: decode(rig.ids, Uint8Array),
        cameras, poses: new Float32Array(poses), bones: rig.bones, frames: rig.frames,
      });
    }).catch(cancelRender);
    return () => {active = false;};
  }, [cancelRender]);
  useEffect(() => {if (data) continueRender(handle);}, [data, handle, continueRender]);
  return data;
}

function makeGeometry(rig) {
  const geo = new T.BufferGeometry();
  for (const key of ["position", "normal"]) {
    geo.setAttribute(key, new T.BufferAttribute(new Float32Array(rig.positions.length),3));
  }
  geo.setAttribute("uv",new T.BufferAttribute(rig.uv,2));
  const indices = rig.indices.slice();
  for (let face=0; face<indices.length; face+=3) {
    [indices[face+1],indices[face+2]] = [indices[face+2],indices[face+1]];
  }
  geo.setIndex(new T.BufferAttribute(indices,1));
  return geo;
}

function poseMesh(geo, rig, frame) {
  const {positions, normals, poses, weights, joints} = rig;
  const pos = geo.attributes.position.array, norm = geo.attributes.normal.array;
  pos.fill(0); norm.fill(0);
  const start = Math.min(frame,rig.frames-1)*rig.bones*12;
  for (let i=0; i<positions.length/3; i++) {
    const p = i*3;
    for (let j=0; j<4; j++) {
      const influence = weights[i*4+j];
      if (!influence) continue;
      const bone = start+joints[i*4+j]*12;
      for (let axis=0; axis<3; axis++) {
        const m = bone+axis*4;
        pos[p+axis] += .001*influence*(poses[m]*positions[p]+poses[m+1]*positions[p+1]+poses[m+2]*positions[p+2]+poses[m+3]);
        norm[p+axis] += influence*(poses[m]*normals[p]+poses[m+1]*normals[p+1]+poses[m+2]*normals[p+2]);
      }
    }
  }
  geo.attributes.position.needsUpdate = true;
  geo.attributes.normal.needsUpdate = true;
}

function AnimatedMesh({rig, frame}) {
  const [texture,relief] = useLoader(T.TextureLoader,[asset("scales.png"),asset("scale-relief.png")]);
  const geo = useMemo(() => makeGeometry(rig),[rig]);
  const material = useMemo(() => {
    texture.flipY=false; texture.colorSpace=T.SRGBColorSpace;
    texture.wrapS=texture.wrapT=T.RepeatWrapping;
    texture.anisotropy=8; texture.needsUpdate=true;
    relief.flipY=false; relief.wrapS=relief.wrapT=T.RepeatWrapping; relief.needsUpdate=true;
    const mat = new T.MeshStandardMaterial({
      map:texture, roughness:.48, metalness:.17, side:T.DoubleSide,
      normalMap:relief, normalScale:new T.Vector2(.66,-.66),
    });
    return mat;
  },[texture,relief]);
  useLayoutEffect(() => {
    poseMesh(geo,rig,frame);
  },[geo,rig,frame]);
  useEffect(() => () => {geo.dispose(); material.dispose();},[geo,material]);
  return <mesh geometry={geo} material={material} frustumCulled={false}/>;
}

const camera = {fov:36,position:[-1,0,0],near:.02,far:15};
const renderer = {alpha:true,antialias:true,preserveDrawingBuffer:true};

function OrbitCamera({shot}) {
  const lens = useThree(state => state.camera);
  useLayoutEffect(() => {
    lens.position.fromArray(shot.eye);
    lens.lookAt(...shot.target);
    lens.updateMatrixWorld();
  },[lens,shot]);
  return null;
}

// These three-dimensional banks share the dragon's depth buffer. A section in
// front of the bank stays sharp while a section behind the same bank disappears.
const banks = [
  {map:0, p:[-.27,.055,-.115], drift:[.016,-.019,-.042], size:[1.05,.67], opacity:.98},
  {map:2, p:[-.64,.092,-.43], drift:[-.018,-.014,-.046], size:[1.4,.96], opacity:.99},
  {map:2, p:[-.19,.125,-.38], drift:[.009,.021,-.019], size:[1.12,.61], opacity:.96},
  {map:1, p:[-.31,-.085,-.40], drift:[-.022,-.021,-.008], size:[.94,.58], opacity:.91},
  {map:1, p:[.27,.22,-.43], drift:[.017,.022,-.014], size:[.97,.52], opacity:.94},
  {map:0, p:[.28,-.32,.02], drift:[.012,-.019,-.005], size:[1.32,.72], opacity:.8},
  {map:2, p:[-.58,.35,-.78], drift:[-.01,.013,-.012], size:[1.49,.72], opacity:.65},
];

function CloudBanks({time}) {
  const textures = useLoader(T.TextureLoader,[0,1,2].map(i=>asset(`cloud-${i}.png`)));
  const clearing = 1-.92*ease(time,6.5,10.5);
  return banks.map((bank,index) => {
    const position = bank.p.map((v,i)=>v+time*bank.drift[i]);
    const texture = textures[bank.map];
    texture.colorSpace = T.SRGBColorSpace;
    return <sprite key={index} position={position} scale={[...bank.size,1]}>
      <spriteMaterial map={texture} transparent depthTest depthWrite={false}
        opacity={bank.opacity*clearing} toneMapped={false}/>
    </sprite>;
  });
}

function Flight() {
  const rig = useDragonAssets();
  const frame = useCurrentFrame();
  const {width,height,fps} = useVideoConfig();
  if (!rig) return null;
  return <ThreeCanvas name="侧面绕至正面的连续镜头" width={width} height={height} camera={camera} gl={renderer} dpr={1}>
    <OrbitCamera shot={rig.cameras[frame]}/>
    <hemisphereLight args={["#e7f6ff","#748999",1.25]}/>
    <directionalLight position={[-3,4,-1.5]} color="#ffe2ac" intensity={4.5}/>
    <directionalLight position={[-2,1.8,3.3]} color="#ffe8ce" intensity={2.2}/>
    <directionalLight position={[3,.6,-1]} color="#9cdeed" intensity={3}/>
    <AnimatedMesh rig={rig} frame={frame}/>
    <CloudBanks time={frame/fps}/>
  </ThreeCanvas>;
}

const fill = {width:"100%",height:"100%",objectFit:"cover"};
function Sky() {
  const t = useCurrentFrame()/useVideoConfig().fps;
  const lift = ease(t,1,9);
  return <Img src={asset("storm-sky.png")} style={{...fill,
    transform:`translate(${1.9-3.6*lift}%,${-4.3+8.1*lift}%) scale(${1.23-.115*lift})`,
    filter:`brightness(${.76+.18*ease(t,.8,7)}) saturate(.86)`,
  }}/>;
}

export function CloudDragon() {
  return <AbsoluteFill style={{background:"#17272e",overflow:"hidden"}}>
    <Sequence name="风暴云海"><Sky/></Sequence>
    <Flight/>
    <AbsoluteFill style={{background:"radial-gradient(ellipse at 51% 47%,transparent 47%,rgba(8,17,23,.20) 100%)"}}/>
    <Audio src={asset("storm.wav")} name="高空风声与远雷"/>
  </AbsoluteFill>;
}
