import React from "react";
import {CloudDragon} from "./CloudDragon";
import {
  AbsoluteFill,
  Composition,
  interpolate,
  registerRoot,
  useCurrentFrame,
} from "remotion";

const Title = () => {
  const frame = useCurrentFrame();
  const reveal = interpolate(frame, [0, 20], [0, 1], {
    extrapolateRight: "clamp",
  });

  return (
    <AbsoluteFill
      style={{
        alignItems: "center",
        justifyContent: "center",
        background: "radial-gradient(ellipse at center, #203332, #0b1316 72%)",
        color: "#f3e8cb",
      }}
    >
      <div
        style={{
          fontFamily: '"SimSun", "Microsoft YaHei", serif',
          fontSize: 100,
          letterSpacing: "0.14em",
          paddingLeft: "0.14em",
          opacity: reveal,
          transform: `translateY(${(1 - reveal) * 14}px)`,
        }}
      >
        万剑匣
      </div>
    </AbsoluteFill>
  );
};

const VideoProject = () => (
  <>
  <Composition
    id="Title"
    component={Title}
    width={1280}
    height={720}
    fps={30}
    durationInFrames={90}
  />
  <Composition id="CloudDragon" component={CloudDragon} width={1920} height={1080}
    fps={24} durationInFrames={288}/>
  </>
);

registerRoot(VideoProject);
