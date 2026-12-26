"""Make private studio previews of reopened Blender room files. No file is saved over a source."""
import argparse
from pathlib import Path
import sys
import bpy
import numpy as np
from mathutils import Vector, Matrix


def view(path, output, key, width, samples, detail):
    bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False)
    scene=bpy.context.scene
    if scene.get("workshop_key") != key:raise ValueError(key)
    shop=key.startswith("shop_")
    home=key in ("house_bottom","house_top")
    for collection in scene.collection.children:
        if "门廊墙" in collection.name or "天花" in collection.name or "楼南墙" in collection.name:
            collection.hide_render = True
        if (shop or home) and "东墙" in collection.name:
            collection.hide_render = True
    bpy.context.view_layer.update()
    if detail:
        for coll in scene.collection.children:
            coll.hide_render=not any(k in coll.name for k in detail)
    meshes=[o for o in scene.objects if o.type=="MESH" and not o.hide_render and
            any(not c.hide_render for c in o.users_collection)]
    if key in ("facade","garden") and not detail:
        # Keep neighbouring blocks and the street's long curb in the file, outside this portrait.
        for ob in meshes:
            c = ob.matrix_world @ (sum((Vector(v) for v in ob.bound_box), Vector()) / 8)
            if ob.dimensions.length>45. or not (-4 < c.x < 27 and -24 < c.y < 16):
                ob.hide_render=True
        meshes=[o for o in meshes if not o.hide_render]
    if not meshes: raise ValueError("no visible assets")
    boxes=np.array([(o.matrix_world@Vector(c))[:] for o in meshes for c in o.bound_box])
    mid=np.asarray((boxes.min(axis=0)+boxes.max(axis=0))/2)
    width_m=max(np.ptp(boxes,axis=0))
    cam=bpy.data.objects.new("样片相机",bpy.data.cameras.new("样片相机"))
    scene.collection.objects.link(cam)
    scene.camera=cam
    if home or shop: offset=(.45,-1.,.92)
    else: offset=(.5,-1.,.72)
    if key=="facade": offset=(-.57,-1.,.49)
    if detail:offset=(.25,-1.,.22)
    q=(-Vector(offset)).to_track_quat("-Z","Y")
    projected=(boxes-mid)@np.asarray(q.to_matrix())
    center=(projected.max(axis=0)+projected.min(axis=0))*.5
    aspect=1.5
    cam.rotation_euler=q.to_euler()
    cam.data.type="ORTHO"
    cam.data.clip_start=.009
    cam.data.clip_end=max(2000.,width_m*6.)
    cam.data.ortho_scale=1.076*max(np.ptp(projected[:,0]),aspect*np.ptp(projected[:,1]))
    cam.location=Vector(mid)+q@Vector((center[0],center[1],2*width_m))
    world=scene.world=bpy.data.worlds.new("冬日画台")
    world.use_nodes=True
    world.node_tree.nodes["Background"].inputs[0].default_value=(.78,.85,1.,1.)
    world.node_tree.nodes["Background"].inputs[1].default_value=.63
    for idx,(xyz,w,col,size) in enumerate((
            ((-.37,-.53,.8),18,(1.,.84,.68),.85),((.74,-.4,.36),8,(.82,.91,1.),.6),
            ((.05,.47,.85),15,(1.,.9,.76),.63))):
        light=bpy.data.lights.new("窗光"+str(idx),'AREA')
        light.energy=w*width_m**2
        light.color=col
        light.size=width_m*size
        ob=bpy.data.objects.new(light.name,light)
        scene.collection.objects.link(ob)
        ob.location=Vector(mid)+Vector(xyz)*width_m
        ob.rotation_euler=(-Vector(xyz)).to_track_quat("-Z","Y").to_euler()
    floor=boxes[:,2].min()-.005*width_m
    bpy.ops.mesh.primitive_plane_add(size=width_m*16,location=(mid[0],mid[1],floor))
    bg=bpy.data.materials.new("底板")
    bg.diffuse_color=(.82,.76,.65,1.)
    bpy.context.object.data.materials.append(bg)
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    scene.cycles.samples=samples
    scene.cycles.use_denoising=True
    scene.cycles.max_bounces=4
    scene.render.resolution_percentage=100
    scene.render.resolution_x=width
    scene.render.resolution_y=round(width/aspect)
    scene.render.image_settings.file_format="PNG"
    scene.render.image_settings.color_mode="RGB"
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look="AgX - High Contrast"
    scene.view_settings.exposure=-.85
    scene.render.filepath=str(output)
    bpy.ops.render.render(write_still=True)
    print("ROOM_VIEW",key,len(meshes),tuple(round(v,2) for v in mid),round(width_m,2),flush=True)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("models",type=Path)
    p.add_argument("folder",type=Path)
    p.add_argument("--only",default="")
    p.add_argument("--part",type=int,default=0)
    p.add_argument("--workers",type=int,default=1)
    p.add_argument("--width",type=int,default=960)
    p.add_argument("--samples",type=int,default=6)
    p.add_argument("--detail",default="")
    a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
    a.folder.mkdir(parents=True,exist_ok=True)
    names=a.only.split(",") if a.only else sorted(f.stem for f in a.models.glob("*.blend"))
    for k in names[a.part::a.workers]:
        target=a.folder/(k+".png")
        if not target.exists():
            view(a.models/(k+".blend"),target,k,a.width,a.samples,a.detail.split(",") if a.detail else [])
