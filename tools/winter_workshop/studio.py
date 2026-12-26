"""Build, reopen and light a winter prop. Run on an isolated Blender worker with -- NAME."""
import bpy
from pathlib import Path
from mathutils import Matrix, Vector
import numpy as np
import sys
import os
import json
import hashlib

NAMES={"mill":"铜斗飞轮磨豆机","player":"月夜手提唱机","post":"飞信雪顶邮筒","sewing":"冬青针线匣",
       "radio":"松林日出收音机","lamp":"梅花雪檐石灯","musicbox":"雪山小火车八音盒",
       "objects":"街坊店内小物","interior":"主宅木作与地板","till":"栗花收银机","snow":"围巾借你一晚","sofa":"冬青双人沙发","cabinet":"玄关四屉柜","parquet":"主宅地板","exterior":"外墙与门窗","counter":"栗香记柜台"}
DIRECTIONS={"mill":(.62,-1,.32),"player":(.45,-1,.52),"post":(.32,-1,.23),"sewing":(.55,-1,.44),
            "radio":(.34,-1,.20),"lamp":(.54,-1,.24),"musicbox":(.44,-1,.38),"objects":(.22,-1,.68),
            "interior":(.53,-1,.42),"till":(.38,-1,.23),"sofa":(.46,-1,.35),"cabinet":(.46,-1,.33),"parquet":(.45,-1,1.25),
            "exterior":(.54,-1,.36),"counter":(.42,-1,.42)}
BASE=Path(__file__).resolve().parent


def evaluate(code, scope):
    f=BASE/(code+".py")
    exec(compile(f.read_text(encoding="utf8"),str(f),"exec"),scope)


def corners(items):
    dg=bpy.context.evaluated_depsgraph_get()
    pts=[]
    triangles=0
    for item in items:
        ob=item.evaluated_get(dg)
        me=ob.to_mesh()
        if me is None or len(me.polygons)==0:
            raise ValueError("missing geometry "+item.name)
        # Curve bounds in Blender include the control-point radius. Read evaluated surfaces.
        p=np.empty(3*len(me.vertices),dtype=np.float32)
        me.vertices.foreach_get("co",p)
        w=np.asarray(ob.matrix_world)
        pts.append(p.reshape(-1,3)@w[:3,:3].T+w[:3,3])
        triangles+=sum(len(p.vertices)-2 for p in me.polygons)
        ob.to_mesh_clear()
    a=np.concatenate(pts,axis=0)
    assert np.isfinite(a).all()
    return a,triangles


def build(key,dest,*,from_mcp=False):
    if not from_mcp:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.preferences.filepaths.save_version=0
        ns={"__name__":"winter_art","__file__":str(BASE/"form.py")}
        evaluate("form",ns)
        evaluate("hero_"+key,ns)
    scene=bpy.context.scene
    scene.name=NAMES[key]
    scene.cycles.samples=int(os.getenv("SAMPLES","12"))
    bpy.context.view_layer.update()
    body=[o for o in scene.objects if o.type in ('MESH','CURVE') and not o.hide_render]
    if not body:raise ValueError("no parts")
    pts,tris=corners(body)
    lower,upper=pts.min(axis=0),pts.max(axis=0)
    center=Vector((upper+lower)*.5)
    scale=max(upper-lower)/.429
    report={"name":NAMES[key],"id":key,"parts":len(body),"triangles":tris,
            "dimensions_mm":((upper-lower)*1000).round(2).tolist(),
            "low_mm":(lower*1000).round(2).tolist(),"high_mm":(upper*1000).round(2).tolist(),
            "controls":[[o.name,len(o.children)] for o in scene.objects if o.type=="EMPTY"],
            "materials":len(set(m.material.name for ob in body for m in ob.material_slots if m.material))}
    print("PRODUCT",key,len(body),tris,report["dimensions_mm"],"mm",flush=True)
    if from_mcp:
        report["pipeline"]="MCP for Blender 2.7.0 / SSH"
    group=bpy.data.collections.new("90 摄影棚 · 不导出")
    scene.collection.children.link(group)
    bpy.ops.mesh.primitive_cube_add(size=1.,location=(0,0,float(lower[2])-.01018*scale))
    plinth=bpy.context.object
    plinth.name="地台"
    plinth.scale=(8*scale,8*scale,.02*scale)
    for collection in list(plinth.users_collection): collection.objects.unlink(plinth)
    group.objects.link(plinth)
    plinth.data.materials.append(bpy.data.materials["棚拍 · 米灰"])
    for title,p,w,s,col in (
        ("左上窗光",(-.64,-.56,.84),42,.73,(1,.86,.72)),
        ("右侧反光",(.76,-.24,.35),10,.5,(.88,.93,1.)),
        ("后侧暖光",(.12,.54,.67),28,.5,(1,.9,.75)),
        ("柔光",(-.13,-.85,.25),3.1,.45,(1,1,1))):
        data=bpy.data.lights.new(title,type="AREA")
        data.shape="DISK"
        data.energy=w*scale*scale
        data.size=s*scale
        data.color=col
        ob=bpy.data.objects.new(title,data)
        group.objects.link(ob)
        ob.location=center+Vector(p)*scale
        ob.rotation_euler=(-Vector(p)).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("产品视图",bpy.data.cameras.new("产品视图"))
    group.objects.link(cam)
    scene.camera=cam
    cam.data.type='ORTHO'
    cam.data.clip_start=.004
    cam.data.clip_end=80.
    views={"main":DIRECTIONS[key],"front":(0,-1,.04),"back":(-.42,1,.28),"side":(1,-.04,.1),"top":(.12,-.36,1)}
    def set_shot(camera,direction):
        dr=Vector(direction).normalized()
        orient=(-dr).to_track_quat("-Z","Y")
        camera.rotation_euler=orient.to_euler()
        a=(pts-np.asarray(center))@np.asarray(orient.to_matrix())
        mid=(a[:,:2].max(axis=0)+a[:,:2].min(axis=0))*.5
        camera.location=center+dr*scale*1.6+orient@Vector((mid[0],mid[1],0.))
        camera.data.ortho_scale=max(np.ptp(a[:,:2],axis=0))*1.12
        return orient
    rot=set_shot(cam,views["main"])
    scene.render.resolution_x=scene.render.resolution_y=1536
    scene.render.filepath="//"+key+"_preview.png"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type!="VIEW_3D":continue
            sp=area.spaces.active
            sp.clip_start=.001
            sp.overlay.show_extras=False
            sp.overlay.show_relationship_lines=False
            sp.overlay.show_floor=False
            sp.overlay.show_axis_x=False
            sp.overlay.show_axis_y=False
            sp.shading.type="SOLID"
            sp.shading.color_type="MATERIAL"
            sp.shading.show_cavity=True
            reg=sp.region_3d
            reg.view_perspective="ORTHO"
            reg.view_location=center
            reg.view_rotation=rot
            reg.view_distance=scale*.67
    bpy.context.view_layer.update()
    for o in group.objects:o.hide_set(True)
    note=bpy.data.texts.new("打开阅读 · 道具说明")
    note.write(NAMES[key]+" · 原创分件母版\n单位毫米，朝向 -Y。请在大纲中调整独立部件、父级控制环与材质。摄影棚集合只参与出图。\n"+
        "\n".join(n+"  ·  "+str(c)+" 件" for n,c in report["controls"]))
    path=dest/(key+".blend")
    if path.exists():raise FileExistsError(path)
    bpy.ops.wm.save_as_mainfile(filepath=str(path),compress=True,check_existing=False)
    bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False)
    scene=bpy.context.scene
    body2=[o for o in scene.objects if o.type in ("MESH","CURVE") and not o.hide_render and o.name!="地台"]
    pts2,n2=corners(body2)
    assert n2==tris and len(body2)==len(body), (tris,n2,len(body2),len(body))
    assert np.allclose(pts.min(axis=0),pts2.min(axis=0),atol=.000001)
    assert np.allclose(pts.max(axis=0),pts2.max(axis=0),atol=.000001), (pts.max(axis=0),pts2.max(axis=0))
    report["sha256"]=hashlib.sha256(path.read_bytes()).hexdigest()
    report["reopened"]=True
    (dest/(key+".json")).write_text(json.dumps(report,indent=2,ensure_ascii=False),encoding="utf8")
    print("REOPEN_OK",key,flush=True)
    scene.render.resolution_x=scene.render.resolution_y=int(os.getenv("PIXELS","900"))
    for shot in os.getenv("SHOTS","main").split(","):
        if shot=="none":continue
        set_shot(scene.camera,views[shot])
        scene.render.filepath=str(dest/(key+"_"+shot+".png"))
        bpy.ops.render.render(write_still=True)
        print("SHOT",key,shot,flush=True)


if __name__=="__main__":
    target=Path(os.environ["WD"])
    if not target.is_absolute():raise ValueError("WD")
    target.mkdir(parents=True,exist_ok=True)
    for name in sys.argv[sys.argv.index("--")+1:]:
        if name not in NAMES:raise KeyError(name)
        build(name,target)
