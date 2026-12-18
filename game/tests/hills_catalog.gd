extends SceneTree
## 逐栋走到门口，核对交互、四面几何。只在 verify_render 的隔离桌面输出五视图。
const Design=preload("res://mill_hills/designs.gd")
const DIR:="res://builds/verify/catalog/"
const SIDES:=["front","right","back","left","roof"]
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
var graphic:=false

func _initialize() -> void:
	_run.call_deferred()

func expect(ok:bool,what:String) -> void:
	if ok:return
	push_error(what)
	failed+=1

func _inspect_mesh(h:Dictionary,lot:MeshInstance3D) -> void:
	# 从门位和图纸宽深得到基准墙面，不用最外的挂件反推主体。
	var basis:=Basis(Vector3.UP,deg_to_rad(-h.angle))
	var door:Vector3=town.xyz(h.door)
	var inv:=Transform3D(basis,door).affine_inverse()*lot.global_transform
	var depths:=[0,0,0,0]
	var top:=0.
	var intrudes:=false
	var w:float=h.size.x*.5
	var d:float=h.size.y
	var vertices:PackedVector3Array=lot.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vertices:
		var p:Vector3=inv*v
		top=maxf(top,p.y)
		if p.y<.45 or p.y>2.93:continue
		if absf(p.x)<.48 and p.z>.6 and p.y<1.55:intrudes=true
		if absf(p.x)<w-.38:
			if p.z>.113:depths[0]+=1
			if p.z< -d-.113:depths[2]+=1
		if p.z<-.38 and p.z> -d+.38:
			if p.x>w+.113:depths[1]+=1
			if p.x< -w-.113:depths[3]+=1
	for i in 4:expect(depths[i]>=18,h.id+" 缺外露细节 "+SIDES[i])
	expect(top>float(h.floors)*2.72+1.25,h.id+" 屋顶缺失")
	expect(not intrudes,h.id+" 装饰侵入门前通道")

func _key(key:Key) -> void:
	var event:=InputEventKey.new()
	event.pressed=true
	event.keycode=key
	town._input(event)
	town._process(0.)

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	graphic=DisplayServer.get_name()!="headless"
	if graphic:DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var entries:=[]
	var seen:={}
	var counts:={"门":0,"近":0,"入":0}
	for id in Design.RECORDS:
		var h:Dictionary=town.sites[id]
		var style:=Design.new(h)
		var features:={}
		for piece in style.items:features[piece]=true
		expect(features.size()==4,id+" 四面配置重复")
		var signature:=style.form+" "+style.cap+" "+" ".join(style.items)
		expect(not seen.has(signature),id+" 重复造型")
		seen[signature]=id
		counts[h.kind]+=1
		var lot:=town.get_node("Lot_"+id) as MeshInstance3D
		_inspect_mesh(h,lot)
		_key(KEY_PAGEDOWN)
		expect(town.pos==h.stop and town._nearest()==id,id+" 巡览落点错误")
		for sole in town.party.soles:expect(town.walkable(Vector2(sole.x,sole.z)),id+" 伙伴站位")
		if graphic and id in ["H01","H02","H04","H07","H09","H12","N23","N42","N09","C01","N15","L06"]:
			await _save(id+"_street")
		town.interact()
		town._process(.5)
		expect(town.focus==id,id+" 近看错误")
		town.interact()
		town._process(.53)
		expect(town.focus=="" and town.pos==h.stop,id+" 退出丢失站位")
		entries.append({"id":id,"name":h.name,"kind":h.kind,"form":style.form,"items":style.items,"size":str(h.size.x)+" × "+str(h.size.y)})
	_key(KEY_PAGEDOWN)
	expect(town.pos==town.sites.H01.stop,"末栋未回首栋")
	_key(KEY_PAGEUP)
	expect(town.pos==town.sites.L10.stop,"首栋未回末栋")
	expect(counts=={"门":26,"近":31,"入":20},"分批数量不符")
	if graphic:await _render(entries)
	print("CATALOG ",counts," faces=",seen.size()*4," failures=",failed)
	quit(1 if failed else 0)

func _save(label:String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	expect(pic.save_jpg(DIR+label+".jpg",.93)==OK,"无法保存 "+label)

func _render(entries:Array) -> void:
	town.hud.visible=false
	for child in town.get_children():
		if child is Node3D and child!=town.sun and child!=town.view:child.visible=false
	town.sky.fog_enabled=false
	town.sky.background_mode=Environment.BG_COLOR
	town.sky.background_color=Color("f3ebd8")
	town.sky.ambient_light_energy=.81
	var plane:=MeshInstance3D.new()
	plane.mesh=PlaneMesh.new()
	plane.mesh.size=Vector2(180.,180.)
	var paper:=StandardMaterial3D.new()
	paper.albedo_color=Color("eee5cc")
	plane.material_override=paper
	town.add_child(plane)
	var extra:=[town.wheel,town.belfry.hour,town.belfry.minute]
	for entry in entries:
		var h:Dictionary=town.sites[entry.id]
		var lot:=town.get_node("Lot_"+h.id) as MeshInstance3D
		var yaw:=deg_to_rad(-h.angle)
		var front:Vector3=town.xyz(h.door)
		var at:Vector3=front-Basis(Vector3.UP,yaw).z*h.size.y*.5
		var high:=lot.get_aabb().end.y-front.y
		plane.position=at-Vector3.UP*.065
		lot.visible=true
		lot.set_instance_shader_parameter("window_rect",Vector4.ZERO)
		for part in extra:part.visible=h.id==("01" if part==town.wheel else "02")
		for i in SIDES.size():
			var angle:=yaw+PI*.5*i+(.245 if i<4 else 0.)
			var tilt:=1.442 if i==4 else .29
			var center:=at+Vector3.UP*high*.453
			var ray:=Vector3(sin(angle)*cos(tilt),sin(tilt),cos(angle)*cos(tilt))
			var span:float=maxf(h.size.x,h.size.y)
			town.view.projection=Camera3D.PROJECTION_ORTHOGONAL
			town.view.size=maxf(span*.963,high*1.097+span*.359) if i!=4 else span*1.26
			town.view.position=center+ray*54.
			town.view.look_at(center)
			town.sun.rotation=Vector3(-.935,angle-.54,0)
			await _save(h.id+"_"+SIDES[i])
		lot.visible=false
	var html:=FileAccess.get_file_as_string("res://tests/hills_catalog.html")
	var page:=FileAccess.open(DIR+"index.html",FileAccess.WRITE)
	page.store_string(html.replace("/*HOUSES*/[]",JSON.stringify(entries)))
	page.close()
