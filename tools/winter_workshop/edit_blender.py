"""Blender 5.2 background tools. One file per room or coherent street layer.
Source and edited objects are distinguished by stable ID and a snapshot digest.
"""
import argparse
import json
import hashlib
import math
import sys
from pathlib import Path
from collections import Counter, defaultdict

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
from layout import Layout, OBJECTS, short_layer, write_json

# Godot (X,Y,Z) -> Blender (X,-Z,Y), both in meters.
CHANGE = Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)))
INV = CHANGE.transposed()
AX = np.asarray([list(row)[:3] for row in list(CHANGE)[:3]],dtype=np.float32)
MAT_NAMES = {1:"透光",2:"木纹",3:"织物",4:"釉面",5:"五金",10:"漆面",21:"暖色",
             22:"底色",27:"雪",28:"布面",29:"织纹",30:"石面",31:"底漆"}
KINDS = {"0":"板件","1":"球面","4":"软边板","J1":"软边板","J0":"木作","J2":"圆珠","J3":"圆柱",
         "J4":"尖锥","J5":"雪沿","J6":"雪沿","J7":"雪沿","J8":"瓦","J9":"椭球","J10":"圆盘",
         "Stones":"台阶石","Linen":"床品"}
GROUPS = {"shelf_unit","peg_rail","peg_cloth","peg_tool","wainscot_z","art_frame","plaque","clock_face"}


def trans(s):
    return Matrix((s[:4],s[4:8],s[8:12],(0.,0.,0.,1.)))


def srgb(c):
    return c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4


def unsrgb(c):
    return 12.92*c if c<=.0031308 else 1.055*c**(1/2.4)-.055


def signature(me):
    h=hashlib.sha256()
    for items,attr,dtype,width in [(me.vertices,"co",np.float32,3),(me.loops,"vertex_index",np.int32,1),
                                   (me.polygons,"loop_total",np.int32,1)]:
        a=np.empty(width*len(items),dtype=dtype)
        items.foreach_get(attr,a)
        h.update(a.tobytes())
    return h.hexdigest()


def geo(layout, field, cols, dtype="<f4"):
    return np.frombuffer(layout.bank,dtype=dtype,offset=field[0],count=field[1]//4).reshape(-1,cols)


def build_mesh(layout, sid, scales, placeholder):
    shape=layout.src["meshes"][sid]
    if len(shape["surfaces"]) != 1 or shape["surfaces"][0]["mode"]!=3:
        raise ValueError("unexpected surface format")
    a=shape["surfaces"][0]
    points=geo(layout,a["v"],3)
    normals=geo(layout,a["n"],3)
    # The rounded cube in district.scn stores signs, not the visible positions.
    # Replicate town.gdshader in the editor. The game keeps its original vertex encoding.
    special=(np.abs(points[:,0])>1.5) & (layout.kinds.get(sid) in ("4","J1"))
    rounded=bool(np.any(special))
    if rounded:
        radius=min(.135,min(scales)*.31)
        points=points.copy()
        normals=normals.copy()
        dim=np.array(scales,dtype=np.float32)
        points[special]=(np.sign(points[special])*(.5*dim-radius)+normals[special]*radius)/dim
        normals[special]*=dim
        normals/=np.maximum(np.linalg.norm(normals,axis=1)[:,None],1.e-12)
    points=points@AX.T
    normals=normals@AX.T
    idx=(geo(layout,a["f"],3,"<i4") if "f" in a else np.arange(len(points),dtype=np.int32).reshape(-1,3))
    # Source art is drawn with cull_disabled. Opposite sides of a panel can
    # have the same winding. Match each Blender face to the source normals.
    idx=idx.copy()
    tri=points[idx]
    facing=np.einsum("ij,ij->i",np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),normals[idx].sum(axis=1))
    flip=facing<0
    idx[flip]=idx[flip][:,[0,2,1]]
    # Join shared positions for Edit Mode without welding distant seams or losing corner normals.
    _,first,inverse=np.unique(np.round(points,7),axis=0,return_index=True,return_inverse=True)
    vertices=points[first]
    faces=inverse.reshape(-1)[idx]
    keep=(faces[:,0]!=faces[:,1]) & (faces[:,0]!=faces[:,2]) & (faces[:,2]!=faces[:,1])
    faces=faces[keep]
    idx=idx[keep]
    if not len(faces) or not np.isfinite(vertices).all():
        raise ValueError(f"empty or invalid geometry {sid}")
    name=KINDS.get(layout.kinds.get(sid),"造型")+" · M%03d"%sid
    me=bpy.data.meshes.new(name)
    me.from_pydata(vertices.tolist(),[],faces.tolist())
    me.update()
    me.materials.append(placeholder)
    me.polygons.foreach_set("use_smooth",np.ones(len(faces),dtype=np.bool_))
    me.normals_split_custom_set(normals[idx].reshape(-1,3).tolist())
    if "uv" in a:
        uv=geo(layout,a["uv"],2)[idx].reshape(-1,2).copy()
        uv[:,1]=1.-uv[:,1]
        me.uv_layers.new(name="UVMap").data.foreach_set("uv",uv.reshape(-1))
    if "c" in a:
        rgba=geo(layout,a["c"],4)[idx].reshape(-1,4)
        me.color_attributes.new(name="原顶点色",type="FLOAT_COLOR",domain="CORNER").data.foreach_set("color",rgba.reshape(-1))
    me["source_shape"]=sid
    me["base_topology"]=signature(me)
    return me


def color_mat(tag, values, palette):
    key=tuple(values)
    if key in palette:
        return palette[key]
    hexcolor="".join(f"{round(255*x):02X}" for x in values[:3])
    mat=bpy.data.materials.new(f"{MAT_NAMES.get(tag,'配色')} · {hexcolor} · {tag:02d}")
    mat.diffuse_color=(*[srgb(c) for c in values[:3]],1.)
    mat.roughness={2:.51,3:.79,4:.26,5:.34,10:.36}.get(tag,.57)
    mat.metallic=.63 if tag==5 else .0
    shader=mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=mat.diffuse_color
    shader.inputs["Roughness"].default_value=mat.roughness
    shader.inputs["Metallic"].default_value=mat.metallic
    if tag==1:
        shader.inputs["Emission Color"].default_value=mat.diffuse_color
        shader.inputs["Emission Strength"].default_value=2.8
    if tag in (4,10):
        shader.inputs["Coat Weight"].default_value=.16
    mat["surface_code"]=values[3]
    palette[key]=mat
    return mat


def category(layer,r,v,scale,topic,kind):
    path=r["path"]
    sx,sy,sz=scale
    thin=min(sx,sz)
    if path.startswith("Rooms/Wall") or any("/"+p+"/" in path for p in ("West","East","Back","Front")):
        return "02 "+layer
    if "/Ceiling/" in path or "Lid/" in path or "/Roof/" in path:
        return "08 "+layer
    if r["phase"]=="native":
        return "09 "+layer
    if topic in GROUPS:
        return "04 挂件与搁板"
    if topic:
        return "05 陈设与手边物"
    if sy<.65 and thin>2.5 and max(sx,sz)>4.8 and kind in ("0","J0"):
        return "01 地板与铺地"
    if layer in ("店内","起居室","楼上"):
        if (sy>1.8 and max(sx,sz)>1.1 and thin<.8) or (sy>2. and thin<.25):
            return "03 隔墙与立柱"
        if v[7]>2.5+(3.6 if layer=="楼上" else 0):
            return "07 高处与悬挂"
        if max(scale)>.6:
            return "04 家具与大件"
        return "06 室内细部"
    return "06 "+layer


def add_handle(name,loc,coll,parent=None):
    ctrl=bpy.data.objects.new(name,None)
    ctrl.empty_display_type='CIRCLE'
    ctrl.empty_display_size=.095 if parent else .32
    ctrl.location=loc
    ctrl.parent=parent
    ctrl.show_name=False
    coll.objects.link(ctrl)
    return ctrl


def setup_view(center, radius, is_shop=False):
    for sc in bpy.data.screens:
        for area in sc.areas:
            if area.type!="VIEW_3D":
                continue
            sp=area.spaces.active
            sp.clip_start=.003
            sp.clip_end=3000
            sp.overlay.show_extras=False
            sp.overlay.show_relationship_lines=False
            sp.overlay.show_floor=False
            sp.overlay.show_axis_x=False
            sp.overlay.show_axis_y=False
            sp.shading.type="SOLID"
            sp.shading.color_type="MATERIAL"
            sp.shading.show_cavity=True
            sp.shading.cavity_type="WORLD"
            sp.shading.curvature_ridge_factor=1.2
            region=sp.region_3d
            region.view_perspective="ORTHO"
            region.view_rotation=Vector((-.22,1.,-.82 if is_shop else -.95)).to_track_quat("-Z","Y")
            region.view_location=center
            region.view_distance=max(.45,radius*1.34)


def unit_controls(scene,grouped,plan):
    """An editor-only hierarchy; children keep their original visibility collections."""
    if plan is None:return {},{}
    locs={u:m.translation.copy() for rows in grouped.values() for u,m,*_ in rows}
    units={}
    slots={}
    folders=defaultdict(list)
    for j,(zone,title,ids,kinds) in enumerate(plan["groups"]):
        a=np.asarray([locs[u] for u in ids])
        center=Vector((a.max(axis=0)+a.min(axis=0))*.5)
        folders[zone].append((j,title,ids,kinds,center))
    root=bpy.data.collections.new("00 · 按件移动")
    scene.collection.children.link(root)
    for z,items in sorted(folders.items()):
        area=bpy.data.collections.new(z)
        root.children.link(area)
        a=np.asarray([q[-1] for q in items])
        mid=Vector((a.max(axis=0)+a.min(axis=0))*.5)
        handle=add_handle("分区 · "+z,mid,area)
        handle["zone"]=z
        for j,title,ids,kinds,center in items:
            ctrl=add_handle("整件 · "+title,center-mid,area,handle)
            ctrl["unit_id"]=j
            ctrl["item"]=title
            ctrl["zone"]=z
            ctrl["pieces"]=len(ids)
            ctrl["rule"]="/".join(kinds)
            slots[j]=[z,title,len(ids)]
            for u in ids:
                if u in units:raise ValueError("part assigned twice: "+str(u))
                units[u]=(ctrl,center,j)
    if set(units)!=set(locs):raise ValueError("unit inventory is incomplete")
    return units,slots


def make_room(layout,key,folder,plan=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.name=layout.names[key]
    scene["layout_id"]=layout.digest
    scene["workshop_key"]=key
    scene.unit_settings.system="METRIC"
    scene.unit_settings.length_unit="METERS"
    scene.unit_settings.scale_length=1.
    placeholder=bpy.data.materials.new("00 每件单独选漆")
    palette={}
    shapes={}
    collections={}
    ctrls={}
    grouped=defaultdict(list)
    main_indices=layout.buckets[key]
    transforms={i:CHANGE@trans(layout.rows[i]["transform"]) for i in main_indices}
    all_points=[]
    for uid in layout.records(key):
        i=layout.at[uid]
        r=layout.rows[i]
        v=layout.record(uid)
        src,topic,group_id=layout.tags(uid)
        mat=trans(v)
        scale=tuple(mat.to_scale())
        w=transforms[i]@mat@INV
        layer=short_layer(r["path"])
        part=category(layer,r,v,scale,topic,layout.kinds.get(r["shape"]))
        if part not in collections:
            c=bpy.data.collections.new(part)
            scene.collection.children.link(c)
            collections[part]=c
        grouped[part].append((uid,w,topic,group_id,scale,src))
        if r["phase"]!="native":
            all_points.append(w.translation[:])
    units,items=unit_controls(scene,grouped,plan)
    for part,records in grouped.items():
        coll=collections[part]
        arr=np.asarray([x[1].translation[:] for x in records])
        point=Vector((arr.max(axis=0)+arr.min(axis=0))*.5)
        if key=="house_linen":
            point=Vector((10.,-6.,4.))
        if plan is None:
            ctrl=add_handle("整组 · "+part,point,coll)
            ctrl["editor_group"]=part
        for uid,w,topic,group_id,scale,src in records:
            i=layout.at[uid]
            r=layout.rows[i]
            v=layout.record(uid)
            if plan is not None:
                ctrl,point,unit=units[uid]
            parent=ctrl
            local=point
            title=OBJECTS.get(topic,topic)
            if group_id:
                group_key=(group_id,unit if plan is not None else part)
                if group_key not in ctrls:
                    args=layout.src["events"][group_id-1][1]
                    piv=next((Vector(p) for p in args if isinstance(p,list) and len(p)==3),None)
                    center=(transforms[i]@piv) if piv is not None else w.translation.copy()
                    pivot=add_handle(f"{title} · {group_id:03d}",center-point,ctrl.users_collection[0],ctrl)
                    pivot["assembly_id"]=group_id
                    ctrls[group_key]=(pivot,center)
                parent,local=ctrls[group_key]
            sid=r["shape"]
            token=(sid,tuple(round(z,7) for z in scale)) if layout.kinds.get(sid) in ("4","J1") else (sid,None)
            if token not in shapes:
                shapes[token]=build_mesh(layout,sid,scale,placeholder)
            me=shapes[token]
            name=title or (items[unit][1] if plan is not None else short_layer(r["path"])) or part
            if part.startswith("01 "):
                name="整板 · "+name
            ob=bpy.data.objects.new(f"{name} · {KINDS.get(layout.kinds.get(sid),'造型')} {uid:06d}",me)
            coll.objects.link(ob)
            ob.parent=parent
            w.translation-=local
            ob.matrix_basis=w
            ob["part_id"]=uid
            if plan is not None:
                ob["unit_id"]=unit
                src=src or plan["source"].get(str(uid),"")
            if src:ob["origin"]=src
            ob.material_slots[0].link="OBJECT"
            ob.material_slots[0].material=color_mat(round(v[15]),v[12:16],palette)
        # These layers overlap in the source file and are switched independently by the game.
        if ((key.startswith("shop_") and (part.startswith("08 ") or "门廊墙" in part)) or
            (key=="house_linen" and "各自盖被" not in part) or
            (key.startswith("house_") and ("楼南墙" in part or "上菜后" in part))):
            coll.hide_viewport=True
            coll.hide_render=True
    if all_points:
        a=np.array(all_points)
        center=Vector((a.min(axis=0)+a.max(axis=0))*.5)
        size=float(np.max(a.max(axis=0)-a.min(axis=0)))
    else:
        center=Vector((10.,-6.,4.))
        size=14.
    if key in ("facade","garden"):
        # Long curb/remote garden pieces stay editable but should not dominate the initial view.
        center=Vector((10.,-6.,3.)) if key=="facade" else Vector((9.5,6.2,1.))
        size=29. if key=="facade" else 14.
    setup_view(center,size,key.startswith("shop_"))
    scene["units"]=len(items)
    note=bpy.data.texts.new("从这里开始 · 编辑说明")
    note.write(f"""{layout.names[key]} · 可编辑场景
房间单位为米。大纲中的「00 · 按件移动」按位置和用途分类。选择「整件」可一起移动，选择具体构件可单独微调。
墙、地板和柜台等集合保留游戏显隐层。选中零件后按 Shift + G 选父级，可定位整件或子组件。
原游戏分层显隐的屋顶、前墙、铺盖等在此可能默认隐藏，可在大纲点开。父节点和子件使用真实局部坐标。
同形件共享网格。同色件共用材质。只改一件时先让网格或材质成为单用户副本。材质的视图显示色对应街景原调色。
此处是编辑视图。店灯、玻璃、室内光场、昼夜和互动以引擎为准。没有执行脚本、外部依赖或自动保存回游戏。
不要删除或复制 part_id。改动通过单独的回读工具核对后才会进隔离工程。""")
    bpy.context.view_layer.update()
    bpy.context.preferences.filepaths.save_version=0
    output=folder/(key+".blend")
    if output.exists():
        raise FileExistsError(output)
    bpy.ops.wm.save_as_mainfile(filepath=str(output),compress=True,check_existing=False)
    return {"title":layout.names[key],"parts":sum(map(len,grouped.values())),
            "assemblies":len(ctrls),"units":len(items),"items":items,"layers":{k:len(v) for k,v in grouped.items()},
            "palette":len(palette),"linked_shapes":len(shapes),"size":output.stat().st_size,
            "sha256":hashlib.sha256(output.read_bytes()).hexdigest()}


def inspect_room(layout,key,folder,*,check=True,opened=False):
    if not opened:
        bpy.ops.wm.open_mainfile(filepath=str(folder/(key+".blend")),load_ui=False,use_scripts=False)
    scene=bpy.context.scene
    if scene.get("layout_id")!=layout.digest or scene.get("workshop_key")!=key:
        raise ValueError(f"not the same source scene: {key}")
    expected=set(layout.records(key))
    top={}
    changes=[]
    maximum=0.
    colors=0.
    parents={}
    handles={item.get("unit_id"):item for item in scene.objects if item.type=="EMPTY" and "unit_id" in item}
    counts=Counter()
    if scene.get("units",0)!=len(handles):
        raise ValueError("missing or duplicate handles")
    # Check actual extents separately from the saved mesh hash. Encoded bevel cubes
    # depend on the individual instance's scale. Linen and stone meshes are absolute.
    checked=set()
    geometry_error=0.
    inv={i:trans(layout.rows[i]["transform"]).inverted()@INV for i in layout.buckets[key]}
    def resolved(obj):
        # Work on local matrices so that any hidden wall can still be edited.
        if obj.parent is None:
            return obj.matrix_basis.copy()
        if obj.parent not in parents:
            parents[obj.parent]=resolved(obj.parent)
        return parents[obj.parent]@obj.matrix_parent_inverse@obj.matrix_basis
    for ob in scene.objects:
        if ob.type=="EMPTY":
            continue
        if ob.type!="MESH" or "part_id" not in ob:
            raise ValueError("unregistered part "+ob.name)
        uid=ob["part_id"]
        if uid not in expected:
            raise ValueError(f"unknown or duplicated ID {uid}")
        expected.remove(uid)
        if handles:
            handle=handles.get(ob.get("unit_id"))
            if not handle or not ob.parent or (ob.parent!=handle and ob.parent.parent!=handle):
                raise ValueError("part outside its original assembly: "+str(uid))
            counts[handle]+=1
        i=layout.at[uid]
        r=layout.rows[i]
        old=layout.record(uid)
        if ob.data not in top:
            top[ob.data]=signature(ob.data)
        if (ob.data.get("source_shape")!=r["shape"] or ob.data.get("base_topology")!=top[ob.data]
                or ob.modifiers or ob.constraints or len(ob.material_slots)!=1):
            raise ValueError(f"{ob.name}: mesh edits require a new art asset; use a separate GLB")
        sid=r["shape"]
        kind=layout.kinds.get(sid)
        scale=np.asarray(trans(old).to_scale())
        mesh_test=(ob.data,tuple(np.round(scale,7))) if kind in ("4","J1") else (ob.data,None)
        if mesh_test not in checked:
            original=layout.src["meshes"][sid]["surfaces"][0]
            positions=geo(layout,original["v"],3)
            if kind in ("4","J1"):
                radius=min(.135,min(scale)*.31)
                positions=(np.sign(positions)*(.5*scale-radius)+geo(layout,original["n"],3)*radius)/scale
            live=np.empty(len(ob.data.vertices)*3,dtype=np.float32)
            ob.data.vertices.foreach_get("co",live)
            origbox=np.asarray([positions.min(axis=0),positions.max(axis=0)])
            real=live.reshape(-1,3)@AX
            actualbox=np.asarray([real.min(axis=0),real.max(axis=0)])
            diff=float(np.max(np.abs(actualbox-origbox)*scale))
            if diff>2e-5:
                raise ValueError(f"{ob.name} incorrect visible bounds: {diff}")
            geometry_error=max(geometry_error,diff)
            checked.add(mesh_test)
        mat=ob.material_slots[0].material
        if not mat:
            raise ValueError(ob.name+": missing paint")
        rgb=[unsrgb(c) for c in mat.diffuse_color[:3]]
        shader=mat.node_tree.nodes.get("Principled BSDF") if mat.node_tree else None
        if shader:
            node_rgb=[unsrgb(c) for c in shader.inputs["Base Color"].default_value[:3]]
            if max(abs(a-b) for a,b in zip(node_rgb,old[12:15]))>1e-5:
                if max(abs(a-b) for a,b in zip(rgb,old[12:15]))>1e-5 and max(abs(a-b) for a,b in zip(node_rgb,rgb))>1e-5:
                    raise ValueError(ob.name+": viewport and material paint edits conflict")
                rgb=node_rgb
        if any(not math.isfinite(x) or x<0 or x>1.00001 for x in rgb):
            raise ValueError(ob.name+": invalid paint")
        result=inv[i]@resolved(ob)@CHANGE
        now=[float(u) for v in tuple(result)[:3] for u in v]
        if not all(map(math.isfinite,now)) or result.to_3x3().determinant()<=0:
            raise ValueError(ob.name+": invalid transform")
        err=max(abs(a-b) for a,b in zip(now,old[:12]))
        clr=max(abs(a-b) for a,b in zip(rgb,old[12:15]))
        colors=max(colors,clr)
        maximum=max(maximum,err)
        if err>3e-5 or clr>1.e-5:
            if check:
                raise ValueError(f"{ob.name} unexpected change transform={err} color={clr}")
            if r["phase"]=="native":
                raise ValueError("standalone meshes need a separate replacement")
            edited=list(old)
            if err>3e-5:edited[:12]=now
            if clr>1e-5:edited[12:15]=[min(1.,c) for c in rgb]
            changes.append({"id":uid,"path":r["path"],"slot":uid-layout.start[i],"phase":r["phase"],
                            "before":list(old),"after":edited})
    if expected:
        raise ValueError(f"{len(expected)} missing scene objects, first={min(expected)}")
    if any(counts[ctrl]!=ctrl["pieces"] for ctrl in handles.values()):
        raise ValueError("assembly member count changed")
    return {"file":key,"units":len(handles),"checked":sum(layout.rows[i]["count"] for i in layout.buckets[key]),
            "max_matrix_error":maximum,"max_color_error":colors,"max_geometry_error_m":geometry_error,"layout":layout.digest,"changes":changes}


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("action",choices=("make","check","patch","build"))
    parser.add_argument("snapshot",type=Path)
    parser.add_argument("out",type=Path)
    parser.add_argument("--only",default="")
    parser.add_argument("--part",type=int,default=0)
    parser.add_argument("--workers",type=int,default=1)
    parser.add_argument("--skip",default="")
    parser.add_argument("--patch-out",type=Path)
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    layout=Layout(args.snapshot)
    plans={}
    mapping=args.snapshot/"assemblies.json"
    if mapping.exists():
        data=json.loads(mapping.read_text(encoding="utf8"))
        if data.get("layout")!=layout.digest or set(data.get("files",{}))!=set(layout.buckets):
            raise ValueError("assembly plan does not match layout")
        plans=data["files"]
    keys=sorted(layout.buckets)
    for k in args.skip.split(","):
        if k:keys.remove(k)
    if args.only:
        keys=args.only.split(",")
    if args.action=="patch" and (len(keys)!=1 or args.patch_out is None):
        raise ValueError("export edits from one room with --patch-out")
    folder=args.out.resolve()
    folder.mkdir(exist_ok=True,parents=True)
    logs=folder.parent/"records"
    logs.mkdir(exist_ok=True)
    for key in keys[args.part::args.workers]:
        if key not in layout.buckets:raise ValueError("unknown room "+key)
        if args.action in ("make","build"):
            report=make_room(layout,key,folder,plans.get(key))
            write_json(logs/(key+".model.json"),report)
            print("BUILT",key,report["parts"],report["size"],flush=True)
        if args.action in ("check","build","patch"):
            report=inspect_room(layout,key,folder,check=args.action!="patch")
            dest=args.patch_out if args.action=="patch" else logs/(key+".check.json")
            write_json(dest,report)
            print("READBACK",key,report["checked"],report["max_matrix_error"],len(report["changes"]),flush=True)


if __name__=="__main__":
    main()
