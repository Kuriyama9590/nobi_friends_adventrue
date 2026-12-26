"""Convert the existing moving snow friend to editable Blender parts. Never infer the pose from a screenshot."""
from collections import defaultdict
from pathlib import Path
import hashlib
import json
import sys
import os
import bpy
import numpy as np
from mathutils import Vector

TITLES={"SnowBody":"01 · 身体雪球","SnowHead":"02 · 头部雪球","BodyTrim":"03 · 纽扣与手套",
        "Scarf0":"11 · 莓果红","Scarf1":"12 · 松针绿","Scarf2":"13 · 晴空蓝","Scarf3":"14 · 葡萄紫",
        "Face0":"21 · 眯眼笑","Face1":"22 · 圆眼睛","Face2":"23 · 眨个眼",
        "Hat0":"31 · 绒线帽","Hat1":"32 · 小鹿角","Hat2":"33 · 小橘子","Hat3":"34 · 小黄桶"}
PIVOTS={"Belly":"01 身体 · 滚动中心","Head":"02 脑袋 · 叠放中心"}
LABEL={"snow":"细雪","soft":"毛线与木件","gloss":"亮面","metal":"金属"}
CONVERT=np.array([[1,0,0],[0,0,1],[0,-1,0]],np.float32)
MODES=[(0,0,0),(1,1,1),(2,2,2),(3,0,3)]
COLOR="原色"


def islands(v):
    # Connect faces by coincident positions even along a hard normal or colour boundary.
    _,idx=np.unique(np.round(v.reshape(-1,3),6),axis=0,return_inverse=True)
    idx=idx.reshape(-1,3)
    ids=np.arange(len(idx))
    a=np.zeros(idx.max()+1,dtype=int)
    while True:
        a.fill(len(idx))
        np.minimum.at(a,idx,ids[:,None])
        nxt=a[idx].min(axis=1)
        if np.array_equal(nxt,ids):break
        ids=nxt
    return ids


def split_name(layer,material,p,rgba):
    x,y,z=p
    side="左" if x<0 else "右"
    r,g,b=rgba[:3]
    if layer.startswith("Snow"):return "圆身" if layer=="SnowBody" else "圆脸"
    if layer=="BodyTrim":
        if abs(x)<.28:return ("上扣" if y>-.05 else "下扣")
        return side+("袖" if material=="snow" else ("手套" if r>g+.10 else "护腕和刺绣"))
    if layer.startswith("Face"):
        if z>.56 and r>.8 and g<.79 and b<.5:return "胡萝卜鼻子"
        if abs(x)<.13:return "笑嘴" if y<-.055 else "鼻尖"
        if r>.82 and g<.85 and b>.55:return side+"腮红"
        return side+"眼睛"
    if layer.startswith("Scarf"):
        if y<-.135:return "流苏与收边"
        if y<.33:return "垂巾与缝线"
        if x>.18 and z>.2 and abs(y-.41)<.1:return "围巾结"
        return "围脖与针脚"
    if layer=="Hat0":
        if y>.58 and r>.8 and g>.74:return "帽球"
        if material=="gloss":return "星扣"
        return "绒帽檐" if g>.7 else "针织帽身"
    if layer=="Hat1":return "发箍" if abs(x)<.18 else side+"鹿角"
    if layer=="Hat2":return "橘子" if r>g else "叶和果柄"
    return {"snow":"桶顶积雪","metal":"把手","soft":"桶身与圈口"}[material]


def new_mat(key):
    mat=bpy.data.materials.new("雪人 · "+LABEL[key])
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value={"snow":.90,"soft":.84,"gloss":.24,"metal":.34}[key]
    bs.inputs["Metallic"].default_value={"gloss":.05,"metal":.58}.get(key,0.)
    if key=="snow":
        bs.inputs["Subsurface Weight"].default_value=.045
        bs.inputs["Subsurface Scale"].default_value=.025
    if key=="soft":bs.inputs["Sheen Weight"].default_value=.075
    c=tree.nodes.new("ShaderNodeVertexColor")
    c.layer_name=COLOR;c.location=(-240,130)
    tree.links.new(c.outputs["Color"],bs.inputs["Base Color"])
    return mat


def geo(name,points,normals,colors,mat,layer,group,piece):
    # Godot uses the clockwise side. Keep the normals as vertex data.
    points=(points[:,::-1,:]@CONVERT).reshape(-1,3)
    normals=(normals[:,::-1,:]@CONVERT).reshape(-1,3)
    colors=colors[:,::-1,:].reshape(-1,4).copy()
    xyz,faces=np.unique(np.round(points,7),axis=0,return_inverse=True)
    faces=faces.reshape(-1,3)
    ok=np.all(np.diff(np.sort(faces,axis=1),axis=1)!=0,axis=1)
    faces=faces[ok]
    normals=normals.reshape(-1,3,3)[ok].reshape(-1,3)
    colors=colors.reshape(-1,3,4)[ok].reshape(-1,4)
    if len(faces)==0:return
    center=(xyz.min(axis=0)+xyz.max(axis=0))*.5
    me=bpy.data.meshes.new(name)
    me.from_pydata((xyz-center).tolist(),[],faces.tolist())
    me.update()
    me.polygons.foreach_set("use_smooth",np.ones(len(faces),dtype=np.bool_))
    me.normals_split_custom_set(normals.tolist())
    colors[:,:3]=np.where(colors[:,:3]<=.04045,colors[:,:3]/12.92,((colors[:,:3]+.055)/1.055)**2.4)
    attr=me.color_attributes.new(name=COLOR,type='FLOAT_COLOR',domain='CORNER')
    attr.data.foreach_set("color",colors.ravel())
    me.materials.append(mat)
    ob=bpy.data.objects.new(name,me)
    layer.objects.link(ob)
    ob.parent=group
    ob.location=center
    ob["yard_path"]=piece["path"]
    ob["yard_finish"]=piece["material"]


def build(folder):
    source=json.loads((folder/"snow.json").read_text(encoding="utf8"))
    b=(folder/"snow.bin").read_bytes()
    assert source["schema"]==1 and hashlib.sha256(b).hexdigest()==source["sha256"]
    scene=bpy.context.scene
    scene["snow_capture"]=source["sha256"]
    scene["snow_source"]=source["source"]
    scene.name="围巾借你一晚 · 堆雪人"
    scene.unit_settings.system='METRIC'
    scene.unit_settings.length_unit='METERS'
    rig=bpy.data.collections.new("00 · 两枚雪球枢轴")
    scene.collection.children.link(rig)
    roots={}
    for key,title in PIVOTS.items():
        ob=bpy.data.objects.new(title,None)
        rig.objects.link(ob)
        ob.location=np.array(source["pivots"][key])@CONVERT
        ob.empty_display_type='CIRCLE';ob.empty_display_size=.34
        ob["yard_pivot"]=key
        roots[key]=ob
    mats={k:new_mat(k) for k in LABEL}
    groups={}
    for key,title in TITLES.items():
        layer=bpy.data.collections.new(title)
        layer["yard_key"]=key
        scene.collection.children.link(layer)
        ob=bpy.data.objects.new(title+" · 总成",None)
        layer.objects.link(ob)
        ob.parent=roots["Belly" if key in ("SnowBody","BodyTrim") or key.startswith("Scarf") else "Head"]
        ob.empty_display_size=.06
        ob["yard_variant"]=key
        groups[key]=(layer,ob)
    for piece in source["pieces"]:
        path=piece["path"].split("/")
        key=path[1]
        finish=piece["material"]
        m,off=piece["vertices"],piece["offset"]
        v=np.frombuffer(b,'<f4',m*3,off).reshape(-1,3,3)
        n=np.frombuffer(b,'<f4',m*3,off+12*m).reshape(-1,3,3)
        c=np.frombuffer(b,'<f4',m*4,off+24*m).reshape(-1,3,4)
        area=np.linalg.norm(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]),axis=1)
        ok=area>1.e-10
        v,n,c=v[ok],n[ok],c[ok]
        parts=islands(v)
        by_name=defaultdict(list)
        for i in np.unique(parts):
            ids=np.flatnonzero(parts==i)
            xyz=v[ids].reshape(-1,3)
            center=(xyz.min(axis=0)+xyz.max(axis=0))*.5
            by_name[split_name(key,finish,center,c[ids[0],0])].append(ids)
        for label,blocks in by_name.items():
            indices=np.concatenate(blocks)
            geo(TITLES[key].split()[-1]+" · "+label+" · "+LABEL[finish],v[indices],n[indices],
                c[indices],mats[finish],*groups[key],piece)
    bpy.context.view_layer.update()
    assert set(ob.get("yard_path") for ob in scene.objects if ob.type=="MESH")==set(p["path"] for p in source["pieces"])
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="OUTLINER":
                area.spaces.active.show_restrict_column_viewport=True
                area.spaces.active.show_restrict_column_render=True
            if area.type!="VIEW_3D":continue
            sp=area.spaces.active
            sp.shading.type='SOLID';sp.shading.color_type='VERTEX';sp.shading.light='STUDIO'
            sp.overlay.show_extras=False;sp.overlay.show_relationship_lines=False;sp.overlay.show_floor=False
            sp.overlay.show_axis_x=False;sp.overlay.show_axis_y=False
            sp.region_3d.view_location=(0,0,1.18)
            sp.region_3d.view_rotation=Vector((-.26,1,-.09)).to_track_quat('-Z','Y')
            sp.region_3d.view_distance=3.9
            sp.region_3d.view_perspective='ORTHO'
    note=bpy.data.texts.new("先读我 · 堆雪人")
    note.write("01、02 是两颗雪球。游戏分别滚动和叠放，身体和脑袋的原点在各自球心。\n03 是穿围巾时才戴的手套和纽扣。\n11–14 围巾、21–23 表情、31–34 帽子，每组只显示一层。切换集合的可见和渲染开关即可查看 48 套穿搭。\n面部、手套、帽子、流苏等分件可单独改网格。顶点色在「原色」，导出时仍使用游戏雪人着色器。\n")
    select(scene,*MODES[0])
    return scene


def select(scene,scarf,face,hat):
    keys={"SnowBody","SnowHead","BodyTrim","Scarf%d"%scarf,"Face%d"%face,"Hat%d"%hat}
    for coll in scene.collection.children:
        if 'yard_key' in coll:
            coll.hide_render=coll.hide_viewport=coll["yard_key"] not in keys
    bpy.context.view_layer.update()


def export(scene,folder):
    # Evaluate every variant once, irrespective of the outfit visible when the artist saved.
    for coll in scene.collection.children:
        if 'yard_key' in coll:coll.hide_viewport=False
    bpy.context.view_layer.update()
    dg=bpy.context.evaluated_depsgraph_get()
    blocks=defaultdict(list)
    all_lo=[];all_hi=[]
    roles={}
    pivots={o["yard_pivot"]:o for o in scene.objects if "yard_pivot" in o}
    assert set(pivots)==set(PIVOTS)
    for ob in scene.objects:
        if not ob.get("yard_path"):continue
        key=ob["yard_path"]
        if key in roles and roles[key]!=ob["yard_finish"]:raise ValueError(key)
        roles[key]=ob["yard_finish"]
        pivot=pivots[key.split('/')[0]]
        parent=ob.parent
        while parent and parent!=pivot:parent=parent.parent
        if parent is None:raise ValueError("detached part "+ob.name)
        item=ob.evaluated_get(dg)
        mesh=item.to_mesh(preserve_all_data_layers=True,depsgraph=dg)
        mesh.calc_loop_triangles()
        tr=np.asarray(pivot.matrix_world.inverted()@item.matrix_world,dtype=np.float32)
        if np.linalg.det(tr[:3,:3])<=0:raise ValueError("flipped scale "+ob.name)
        p=np.empty((len(mesh.vertices),3),dtype=np.float32)
        mesh.vertices.foreach_get("co",p.ravel())
        p=(p@tr[:3,:3].T+tr[:3,3])@CONVERT.T
        # All variants, in the unscaled character's coordinates.
        wp=p@CONVERT+np.asarray(pivot.matrix_world.translation)
        all_lo.append(wp.min(axis=0));all_hi.append(wp.max(axis=0))
        norm=np.empty((len(mesh.loops),3),dtype=np.float32)
        mesh.corner_normals.foreach_get("vector",norm.ravel())
        norm=(norm@np.linalg.inv(tr[:3,:3]))@CONVERT.T
        norm/=np.maximum(1.e-8,np.linalg.norm(norm,axis=1)[:,None])
        col=np.empty((len(mesh.loops),4),dtype=np.float32)
        if COLOR in mesh.color_attributes:
            attr=mesh.color_attributes[COLOR]
            if attr.domain!="CORNER":raise ValueError("expected per-corner colours")
            attr.data.foreach_get("color",col.ravel())
        elif ob.get("yard_accent"):
            col[:]=np.array(ob.active_material.diffuse_color)
        else:raise ValueError("missing colour layer "+ob.name)
        col[:,:3]=np.where(col[:,:3]<=.0031308,col[:,:3]*12.92,1.055*np.maximum(col[:,:3],0)**(1./2.4)-.055)
        colors=np.clip(np.rint(col*255),0,255).astype(np.uint8)
        loops=np.empty((len(mesh.loop_triangles),3),dtype=np.int32)
        mesh.loop_triangles.foreach_get("loops",loops.ravel())
        loops=loops[:,::-1].ravel()
        vid=np.empty(len(mesh.loops),dtype=np.int32)
        mesh.loops.foreach_get("vertex_index",vid)
        data=np.hstack((p[vid],norm,colors.astype(np.float32)))[loops]
        if not np.isfinite(data).all() or np.any(abs(data[:,:3])>1.25):raise ValueError("out of bounds "+key)
        blocks[key].append(data)
        item.to_mesh_clear()
    meta={"schema":1,"capture":scene["snow_capture"],"pieces":[],"parts":sum(map(len,blocks.values()))}
    meta["dimensions_mm"]=np.round((np.max(all_hi,axis=0)-np.min(all_lo,axis=0))*1000.,3).tolist()
    bin_path=folder/"outfit.bin"
    with bin_path.open("xb") as out:
        for path,sub in sorted(blocks.items()):
            data=np.concatenate(sub)
            v,tri=np.unique(data,axis=0,return_inverse=True)
            item={"path":path,"material":roles[path],"offset":out.tell(),"vertices":int(len(v)),"indices":int(tri.size)}
            out.write(v[:,:3].astype('<f4').tobytes())
            out.write(v[:,3:6].astype('<f4').tobytes())
            out.write(v[:,6:].astype('u1').tobytes())
            out.write(tri.astype('<i4').tobytes())
            meta["pieces"].append(item)
    meta["sha256"]=hashlib.sha256(bin_path.read_bytes()).hexdigest()
    (folder/"outfit.json").write_text(json.dumps(meta,ensure_ascii=False,indent=2),encoding="utf8")
    print("EXPORTED",len(blocks),meta["parts"],sum(x["indices"]//3 for x in meta["pieces"]),"triangles",flush=True)


def preview(scene,dest,width=850,samples=10):
    coll=bpy.data.collections.new("90 · 影棚")
    scene.collection.children.link(coll)
    cam=bpy.data.objects.new("镜头",bpy.data.cameras.new("镜头"))
    coll.objects.link(cam)
    scene.camera=cam
    cam.data.type="ORTHO";cam.data.ortho_scale=2.73
    aim=Vector((0,0,1.175))
    cam.location=Vector((1.1,-5.1,1.85));cam.rotation_euler=(aim-cam.location).to_track_quat("-Z","Y").to_euler()
    scene.world=world=bpy.data.worlds.new("雪野")
    world.use_nodes=True
    world.node_tree.nodes["Background"].inputs[0].default_value=(.65,.79,1.,1.)
    world.node_tree.nodes["Background"].inputs[1].default_value=.6
    for idx,(pos,power,c,size) in enumerate([((-2,-3,4.8),330,(1.,.87,.74),3.),
                                  ((3,-1,2.95),165,(.7,.85,1.),2.25),((1,2,3.1),330,(1.,.92,.78),2)]):
        data=bpy.data.lights.new("雪光%d"%idx,'AREA')
        data.energy=power;data.color=c;data.size=size
        ob=bpy.data.objects.new(data.name,data)
        coll.objects.link(ob)
        ob.location=Vector(pos);ob.rotation_euler=(aim-ob.location).to_track_quat("-Z","Y").to_euler()
    bpy.ops.mesh.primitive_plane_add(size=120,location=(0,0,-.003))
    mat=bpy.data.materials.new("舞台");mat.diffuse_color=(.087,.156,.213,1.)
    bpy.context.object.data.materials.append(mat)
    scene.render.engine="CYCLES";scene.cycles.device="CPU"
    scene.cycles.samples=samples;scene.cycles.use_denoising=True;scene.cycles.max_bounces=4
    scene.render.image_settings.file_format="PNG";scene.render.image_settings.color_mode="RGB"
    scene.render.resolution_percentage=100;scene.render.resolution_x=scene.render.resolution_y=width
    scene.view_settings.view_transform="AgX";scene.view_settings.look="AgX - High Contrast";scene.view_settings.exposure=-.62
    for i,mode in enumerate(MODES):
        select(scene,*mode)
        scene.render.filepath=str(dest/("snow_%d.png"%i))
        bpy.ops.render.render(write_still=True)
        print("SNOW_PREVIEW",i,flush=True)


def publish(scene,dest):
    target=dest/"snow.blend"
    if target.exists():raise FileExistsError(target)
    select(scene,*MODES[0])
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(target),compress=True,check_existing=False)
    bpy.ops.wm.open_mainfile(filepath=str(target),load_ui=False,use_scripts=False)
    scene=bpy.context.scene
    if len([k for k in scene.collection.children if k.get("yard_key")])!=14:raise ValueError("variant count")
    export(scene,dest)
    if os.environ.get("SHOTS")!="none":preview(scene,dest,int(os.getenv("PIXELS",850)),int(os.getenv("SAMPLES",10)))


def release(dest):
    publish(bpy.context.scene,dest)
    meta=json.loads((dest/"outfit.json").read_text(encoding="utf8"))
    report={"id":"snow","name":"围巾借你一晚","parts":meta["parts"],
            "triangles":sum(int(row["indices"])//3 for row in meta["pieces"]),
            "dimensions_mm":meta["dimensions_mm"],"dimensions_include_all_outfits":True,
            "controls":list(PIVOTS.values()),"reopened":True,
            "sha256":hashlib.sha256((dest/"snow.blend").read_bytes()).hexdigest(),
            "pipeline":"MCP for Blender 2.7.0 / SSH","capture":meta["capture"]}
    (dest/"snow.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf8")


if __name__=="__main__":
    args=sys.argv[sys.argv.index("--")+1:]
    folder,dest=map(Path,args)
    dest.mkdir(parents=True)
    if folder.suffix==".blend":
        bpy.ops.wm.open_mainfile(filepath=str(folder),load_ui=False,use_scripts=False)
        export(bpy.context.scene,dest)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        publish(build(folder),dest)
