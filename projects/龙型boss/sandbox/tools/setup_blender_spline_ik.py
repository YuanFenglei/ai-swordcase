"""Run in Blender's Text Editor on the imported dragon, or headless with -- MODEL.glb.

Move the six sphere empties on each curve to pose the spine or tail. Re-running on
the same rig rebuilds its controls. No edit bones or mesh data are changed.
"""
import sys
from pathlib import Path

import bpy
from mathutils import Vector

FRONT = ["Bip001 " + s for s in ("Pelvis", "Spine", "Spine1", "Spine2", "Spine3",
                                  "Spine4", "Spine5", "Neck", "Neck1", "Neck2", "Head")]
TAIL = [f"Bone{i}" for i in range(36, 27, -1)]
PREFIX = "Dragon spline IK"


def spline(rig, collection, label, names):
    bones = [rig.pose.bones[n] for n in names]
    if any(child.parent != parent for parent, child in zip(bones, bones[1:])):
        raise ValueError(f"{label}: selected bones are not a continuous parent chain")
    points = [b.head.copy() for b in bones] + [bones[-1].tail.copy()]
    lengths = [0.]
    for a,b in zip(points, points[1:]):
        lengths.append(lengths[-1] + (b-a).length)
    data = bpy.data.curves.new(f"{PREFIX} {label}", "CURVE")
    data.dimensions = "3D"
    data.resolution_u = 16
    path = bpy.data.objects.new(data.name, data)
    collection.objects.link(path)
    path.parent = rig
    segment = data.splines.new("NURBS")
    segment.points.add(5)
    segment.order_u = 4
    segment.use_endpoint_u = True
    for i,p in enumerate(segment.points):
        distance = i*lengths[-1]/5
        j = next((n for n in range(len(points)-1) if lengths[n+1] >= distance),len(points)-2)
        pos = points[j].lerp(points[j+1],(distance-lengths[j])/max(1.e-8,lengths[j+1]-lengths[j]))
        p.co = (*pos,1.)
        ctrl = bpy.data.objects.new(f"{label} {i+1:02}",None)
        collection.objects.link(ctrl)
        ctrl.parent = rig
        ctrl.location = pos
        ctrl.empty_display_type = "SPHERE"
        ctrl.empty_display_size = lengths[-1]/48
        ctrl.show_in_front = True
        bpy.context.view_layer.update()
        hook = path.modifiers.new(ctrl.name,"HOOK")
        hook.object = ctrl
        hook.vertex_indices_set([i])
        hook.matrix_inverse = ctrl.matrix_world.inverted_safe() @ path.matrix_world
    constraint = bones[-1].constraints.new("SPLINE_IK")
    constraint.name = f"{PREFIX} {label}"
    constraint.target = path
    constraint.chain_count = len(bones)
    constraint.y_scale_mode = "BONE_ORIGINAL"
    constraint.xz_scale_mode = "BONE_ORIGINAL"
    return path


def setup(rig):
    group = f"{PREFIX} [{rig.name}]"
    for bone in rig.pose.bones:
        for c in list(bone.constraints):
            if c.name.startswith(PREFIX):
                bone.constraints.remove(c)
    collection = bpy.data.collections.get(group)
    if collection is None:
        collection = bpy.data.collections.new(group)
        bpy.context.scene.collection.children.link(collection)
    for obj in list(collection.objects):
        data = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if isinstance(data,bpy.types.Curve) and not data.users:
            bpy.data.curves.remove(data)
    bpy.context.view_layer.update()
    paths = [spline(rig,collection,label,names) for label,names in (("Spine",FRONT),("Tail",TAIL))]
    bpy.context.view_layer.update()
    for p in paths:
        assert len(p.modifiers)==6
    return paths


if __name__ == "__main__":
    if "--" in sys.argv:
        bpy.ops.import_scene.gltf(filepath=str(Path(sys.argv[sys.argv.index("--")+1]).resolve()))
    rigs = [r for r in bpy.context.scene.objects if r.type=="ARMATURE"
            and all(name in r.pose.bones for name in FRONT+TAIL)]
    active = bpy.context.object
    if active in rigs:
        rig = active
    elif len(rigs)==1:
        rig = rigs[0]
    else:
        raise RuntimeError("Select the dragon armature before building its spline controls")
    paths=setup(rig)
    print("Dragon spline IK:",rig.name,len(rig.pose.bones),"bones;",
          sum(len(p.modifiers) for p in paths),"hook controls;",len(paths),"chains")
