"""Author the seven Phase 2 clips from the prompt manual on the stage dragon."""

from dataclasses import dataclass

import numpy as np

from author_clips import ASSETS, FPS, FRONT, TAIL, bake, envelope, read_glb, unpack_glb
from skin_clearance import skinned_floor


# Body tangent headings are in world space, starting from the pelvis on each branch.
FRONT_U = np.linspace(0, 1, len(FRONT))
TAIL_U = np.linspace(0, 1, len(TAIL))


@dataclass
class Pose:
    front: np.ndarray
    tail: np.ndarray
    offset: np.ndarray
    # Left/right foreclaw extension, rear leg tuck, finger curl and whisker sweep.
    claws: np.ndarray

    def between(self, other, weight):
        def mix(a, b):
            return a + (b - a) * weight
        return Pose(mix(self.front, other.front), mix(self.tail, other.tail),
                    mix(self.offset, other.offset), mix(self.claws, other.claws))


def branch(yaw, pitch, roll):
    count = max(len(yaw), len(pitch), len(roll))
    u = np.linspace(0, 1, count)
    return np.column_stack([np.interp(u, np.linspace(0, 1, len(axis)), axis)
                            for axis in (yaw, pitch, roll)])


def idle(seconds=0):
    phase = 2 * np.pi * seconds / 4
    u, v = FRONT_U, TAIL_U
    front = branch([0, -24, -54, -72, -71, -47, -19, 9, 21, 17, 5],
                   [4, 7, 13, 22, 32, 43, 45, 38, 25, 8, -7], [2, -8, 10, -4])
    tail = branch([14, 50, 84, 113, 142, 165, 183, 199, 212],
                  [-5, -6, -4, 0, 6, 11, 13, 8, 3], [2, 8, 0])
    front[:, 0] += 8*np.sin(3*phase - 3.6*u) + 6*u**3*np.sin(5*phase)
    front[:, 1] += 4*u*np.sin(2*phase - 3*u)
    tail[:, 0] += (6+8*v)*np.sin(3*phase - 4.8*v)
    tail[:, 1] += (3+3*v)*np.sin(2*phase - 4*v)
    return Pose(front, tail, np.array([.12*np.sin(phase), 1.25+.12*np.sin(2*phase), -2.]),
                np.array([7+5*np.sin(3*phase), 7-5*np.sin(3*phase), 9,
                          14+5*np.cos(3*phase), 2*np.sin(3*phase)]))


def crouch():
    return Pose(branch([-5,-25,-53,-78,-92,-88,-60,-32,-11,8,16],
                       [0,3,8,18,26,19,5,-15,-22,-13,-4], [6, -8, 3]),
                branch([10,45,73,101,126,142,150,163,176],
                       [0,1,4,8,15,18,21,15,11], [2,10,0]),
                np.array([0., .50, -1.45]), np.array([20, 20, 20, 22, -6]))


def vertical():
    return Pose(branch([3,-9,-18,-23,-19,-13,-4,4,9,10,10],
                       [15, 28, 48, 62, 72, 77, 82, 80, 74, 65, 58], [3,8,0]),
                branch([23,59,95,131,163,190,216,236,251],
                       [16,14,13,11,7,2,-4,-5,-4], [1,9,3]),
                np.array([0., 1.8, -3.]), np.array([-12, -12, -6, 6, -10]))


def coil():
    return Pose(branch([-9,-32,-57,-82,-106,-130,-151,-167,-182,-191,-201],
                       [8,14,24,33,37,38,33,26,20,10,2], [10,30,37,15]),
                branch([12,51,90,127,159,184,201,219,234],
                       [9,10,8,4,-3,-7,-10,-8,-1], [10,26,12]),
                np.array([0., 1.9, -3.5]), np.array([-34, -34, 34, 28, 15]))


def stage(t, *keys):
    return envelope(t, keys)


def prep(t, target, duration, kind):
    w = stage(t, (0,0), (duration,1))
    pose = idle().between(target, w)
    swing = np.sin(np.pi*w)
    if kind == "Trans_EnrageLungePrep":
        pose.front[:, 1] += swing*(10*np.sin(np.pi*FRONT_U) - 10*FRONT_U)
        pose.tail[:, 0] -= 13*swing*TAIL_U
    elif kind == "Trans_CastRise":
        pose.front[:, 1] += 10*swing*FRONT_U
        pose.tail[:, 0] += 21*swing*TAIL_U
    else:
        pose.front[:, 2] += 24*swing*FRONT_U
        pose.tail[:, 2] -= 14*swing*TAIL_U
    return pose


def rush(t):
    strike = Pose(branch([2,3,7,10,12,13,10,7,3,0,-3],
                         [2,3,6,9,10,7,0,-7,-11,-10,-5], [0,10,0]),
                  branch([4,9,20,36,51,62,68,70,73],
                         [-2,-3,-3,-2,0,5,10,15,19], [0,13,0]),
                  np.zeros(3), np.array([38, 38, 14, 5, 25]))
    lunge = stage(t,(0,0),(.4,0),(.93,1),(1.16,.91),(1.54,.12),(1.72,.08),
                  (2.17,1),(2.42,.94),(3,0))
    turn = stage(t,(0,0),(1.08,0),(1.52,1),(1.75,.77),(2.17,0),(3,0))
    recoil = stage(t,(0,0),(.36,1),(.69,0),(3,0))
    pose = crouch().between(strike,lunge)
    pose.front[:,0] += 54*turn*np.sin(2.5*FRONT_U)
    pose.tail[:,0] -= 72*turn*TAIL_U
    pose.front[:,2] -= 45*turn*np.sin(np.pi*FRONT_U)
    pose.front[:,1] += 27*turn*FRONT_U + 16*recoil*np.sin(np.pi*FRONT_U)
    heading = stage(t,(0,0),(.93,-38),(1.18,-33),(1.72,18),(2.17,43),(2.48,38),(3,0))
    pose.front[:,0] += heading
    pose.tail[:,0] += heading
    pose.offset = np.array([
        stage(t,(0,0),(.4,-.4),(.93,2.6),(1.26,2.8),(1.7,1.8),(2.17,-3.4),(2.49,-3.65),(3,0)),
        .50+.68*turn+.18*lunge,
        stage(t,(0,-1.45),(.4,-1.),(.93,-5.),(1.26,-5.1),(1.68,-2.65),(2.17,-6.0),(2.47,-6.15),(3,-2.))])
    # Successive forearms lead, cross and retract independently of the trunk.
    left = stage(t,(0,0),(.48,-14),(.81,37),(1.08,-26),(1.46,0),(1.91,-18),(2.24,32),(2.57,0))
    right = stage(t,(0,0),(.60,-15),(.97,32),(1.34,-13),(1.72,-15),(2.03,40),(2.34,-14),(2.57,0))
    pose.claws[:2] += [left, right]
    return pose.between(idle(),stage(t,(0,0),(2.51,0),(3,1)))


def cast(t):
    start = idle().between(vertical(), .68)
    pose = start.between(vertical(),stage(t,(0,0),(.90,1)))
    nod = stage(t,(0,0),(1.13,0),(1.40,1),(1.67,0),(1.90,0),(2.133,1),(2.40,0))
    pose.front[:,1] -= nod*(13*FRONT_U + 46*FRONT_U**2)
    pose.front[:,0] += 5*nod*FRONT_U
    pose.offset[1] -= .32*nod
    pose.claws += nod*np.array([12,12,4,6,14])
    return pose.between(idle(),stage(t,(0,0),(2.4,0),(3.5,1)))


def spin(t):
    start = idle().between(coil(), .70)
    pose = start.between(coil(),stage(t,(0,0),(.87,1)))
    extended = Pose(branch([0,1,3,6,9,12,15,17,17,15,12],
                           [1,3,5,7,8,7,6,3,2,0,-1],[0,15,3]),
                    branch([-3,-7,-11,-16,-21,-27,-31,-33,-35],
                           [-2,-3,-4,-3,0,3,5,7,8],[0,16,5]),
                    np.array([0., .75, -4.8]), np.array([-18,-18,28,23,27]))
    pose = pose.between(extended,stage(t,(0,0),(.91,0),(1.18,1),(2.52,1)))
    pose = pose.between(idle(),stage(t,(0,0),(2.42,0),(3.5,1)))
    # Integrate a trapezoidal angular velocity so the extended dragon crosses
    # each quadrant without coming to rest at internal position keys.
    ramp, sweep, brake = .32, 1.4, .90
    speed = 720 / (ramp/2 + sweep + brake/2)
    winding = np.clip(t-(1.-ramp),0,ramp)
    striking = np.clip(t-1.,0,sweep)
    stopping = np.clip(t-2.4,0,brake)
    yaw = speed*(winding**2/(2*ramp) + striking + stopping - stopping**2/(2*brake))
    pose.front[:,0] += yaw
    pose.tail[:,0] += yaw
    return pose


def skeleton(pose):
    front, tail = pose.front, pose.tail
    joints = dict(zip(FRONT+TAIL, np.vstack((front,tail))))
    left, right, tuck, curl, sweep = pose.claws
    for side, reach, sign in (("L",left,1),("R",right,-1)):
        arm = "Bip001 "+side+" "
        shoulder = front[7].copy()
        # Upper arm points back in bind pose. The forearm points down.
        shoulder[1] *= .6
        joints[arm+"UpperArm"] = shoulder + [sign*(-14-.32*reach), .64*reach, sign*4]
        joints[arm+"Forearm"] = shoulder + [sign*(-10-.22*reach), .92*reach, sign*(4+.20*reach)]
        joints[arm+"Hand"] = shoulder + [sign*.24*reach, .20*reach-10, sign*7]
        rear = front[1]
        joints[arm+"Thigh"] = rear + [sign*8, -.5*tuck, sign*.25*tuck]
        joints[arm+"Calf"] = rear + [-sign*6, -.9*tuck, -sign*.35*tuck]
        joints[arm+"Foot"] = rear + [sign*5, .4*tuck, sign*5]
        for digit in range(4):
            finger = arm+"Finger"+str(digit)
            joints[finger] = joints[arm+"Hand"] + [sign*(digit-1.5)*.42*curl, -curl, 0]
    for bone, sign in (("Bone25",1),("Bone26",-1)):
        joints[bone] = front[-1] + [sign*.45*sweep, -.35*sweep, sign*.33*sweep]
    return joints, pose.offset


CLIPS = {
    "Idle_Enrage": (4.,idle), "Atk_ComboRush": (3.,rush),
    "Atk_LightningCast": (3.5,cast), "Atk_DragonSpin": (3.5,spin),
}
for name, duration, target in (
        ("Trans_EnrageLungePrep",1.,rush(0)),
        ("Trans_CastRise",1.2,cast(0)), ("Trans_SpinCoil",1.,spin(0))):
    CLIPS[name] = (duration,lambda t, p=target, d=duration, k=name: prep(t,p,d,k))


def main():
    output = ASSETS/"prompt_anims"
    output.mkdir(exist_ok=True)
    base, binary = read_glb(ASSETS/"models"/"L_龙盘旋.glb")
    for name, (duration, choreography) in CLIPS.items():
        frames = round(FPS*duration)
        samples = [skeleton(choreography(frame/FPS)) for frame in range(frames+1)]
        floor = skinned_floor(*unpack_glb(bake(base,binary,name,frames,samples)))
        # Enforce the same contact bound per pose, including shared seam keys.
        # Softplus avoids an abrupt root velocity change at the minimum height.
        for (_, position), minimum in zip(samples, floor):
            position[1] += .10*np.logaddexp(0.,(.20-minimum)/.10)
        (output/(name+".glb")).write_bytes(bake(base,binary,name,frames,samples))


if __name__ == "__main__":
    main()
