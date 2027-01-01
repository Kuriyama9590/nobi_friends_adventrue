extends "res://tests/tent_flow.gd"
## 使用真实家庭游戏页，独立手动槽和两个轮换自动槽。--dark 在入座后切夜。
func _box(n: Node3D) -> AABB:
	var bounds:=AABB()
	for mesh:MeshInstance3D in n.find_children("*","MeshInstance3D",true,false):
		if not mesh.is_visible_in_tree():continue
		var next:AABB=g.tent_view.root.global_transform.affine_inverse()*mesh.global_transform*mesh.get_aabb()
		bounds=bounds.merge(next) if bounds.has_volume() else next
	return bounds

func gathered()->bool:
	return g.tent_view.shelter.find_child("GatheredLeft",true,false)!=null

func cloth_box(n:Node3D)->AABB:
	if not gathered():return _box(n)
	# 收腰帘有旋转，量实装顶点，包含两道束绳及垂穗。
	var b:=AABB()
	var first:=true
	for m:MeshInstance3D in n.find_children("*","MeshInstance3D",true,false):
		var tr:Transform3D=g.tent_view.root.global_transform.affine_inverse()*m.global_transform
		for surf in m.mesh.get_surface_count():
			for p in tr*m.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]:
				b=AABB(p,Vector3.ZERO) if first else b.expand(p)
				first=false
	return b

func den()->bool:
	return g.tent_view.shelter.find_child("WinterQuilt",true,false)!=null

func inspect(label:String)->void:
	var v=g.tent_view
	var camera:Camera3D=g.camera
	var edge:float=g.ui.panel.get_global_transform_with_canvas().origin.x
	var screen:=Rect2(0,0,edge,root.get_visible_rect().size.y)
	var lights:=_box(v.stars)
	print("LIGHTS ",lights," BOOK ",_box(v.book)," CUSHION ",_box(v.pillow))
	if den():
		check(lights.position.x> -1.1498 and lights.end.x<1.1498 and lights.end.z<1.076 and lights.position.y>1.5,"星灯在两侧帘内、头顶上方")
	else:check(lights.position.x>-.5 and lights.end.x<.5 and lights.end.z<.81,"灯在帘后")
	for curtain in v.curtains:
		var sign_x:float=-1. if curtain.name=="CurtainLeft" else 1.
		if den():
			var rim:=cloth_box(curtain)
			check(absf(v.curtains[curtain]-sign_x*1.66)<.001 and absf(curtain.position.x-sign_x*1.78)<.001 and absf(curtain.position.z-1.112)<.001,"侧帘沿 X 打开")
			if gathered():
				check(absf((rim.position.x if sign_x>0. else -rim.end.x)-(1.18879 if sign_x>0. else 1.21209))<.001,"束帘开口")
				check(rim.position.y>=0. and rim.position.y<.005,"帘脚落地")
			else:check(absf((rim.position.x if sign_x>0. else -rim.end.x)-1.2698)<.001,"开帘净宽 2.54")
			continue
		# v4 整帘前移避开椅扶手，开帘行程仍为 .12。
		check(absf(v.curtains[curtain]-sign_x*.935)<.001 and absf(curtain.position.x-sign_x*1.055)<.001 and absf(curtain.position.z-.935)<.001,"帘子沿 X 打开")
		var hem:=_box(curtain)
		check(absf((hem.position.x if sign_x>0. else -hem.end.x)-.79)<.001,"开帘净宽 1.58")
	for i in 5:
		var m:Node3D=g.art.models[i]
		check(m.visible==t.holds(i),"两位近景 "+str(i))
		if not t.holds(i):continue
		var bounds:=_box(m)
		var points:=Rect2(camera.unproject_position(m.global_position),Vector2.ZERO)
		var low:=INF
		var top:=-INF
		for mesh:MeshInstance3D in m.find_children("*","MeshInstance3D",true,false):
			if not mesh.is_visible_in_tree():continue
			for j in mesh.mesh.get_surface_count():
				for p in mesh.mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]:
					var pos:=mesh.to_global(p)
					var y:float=pos.y-v.root.global_position.y
					top=maxf(top,y)
					low=minf(low,y)
					points=points.expand(camera.unproject_position(pos))
		print("FIT ",label," ",i," bounds=",bounds," projection=",points," screen=",screen," bottom=",low," top=",top," look=",s.people[i].look)
		if DisplayServer.get_name()!="headless":check(screen.encloses(points),"侧栏不遮挡 "+label+str(i))
		if den() and i==t.inside:
			var mat:MeshInstance3D=v.shelter.find_child("WinterQuilt",true,false)
			var tri:=TriangleMesh.new()
			check(tri.create_from_faces(v.root.global_transform.affine_inverse()*mat.global_transform*mat.mesh.get_faces()),"实际褥面")
			var at:Vector3=v.root.to_local(m.global_position)
			var hit:=tri.intersect_segment(at+Vector3.UP,at-Vector3.UP)
			check(not hit.is_empty() and absf(low-hit.position.y)<.025,"坐在褥面 "+label+str(i))
		else:check(low>-.002 and low<.052,"脚落地 "+label+str(i))
		if i==t.inside:
			if den():check(top<1.7,"低于斜顶通道")
			else:check(top<1.425,"低于入口顶")
			check(not lights.intersects(bounds),"灯不穿头")
	for n in [v.book,v.pillow]:
		if n.visible and DisplayServer.get_name()!="headless":
			var b:=_box(n)
			for j in 8:check(screen.has_point(camera.unproject_position(v.root.to_global(b.get_endpoint(j)))),"道具在画面内")

func curtain_proof()->void:
	var v=g.tent_view
	# 游戏自然全开，另两档只在隔离探针内按模型约定平移同一实装帘，拍完即归位。
	for i in 3:
		var shift:float=[.12,0.,-.12][i]
		var gap:=0.
		var depth:=INF
		for curtain in v.curtains:
			var left:bool=curtain.name=="CurtainLeft"
			var side:float=-1. if left else 1.
			if i!=0:curtain.position.x=v.curtains[curtain]+side*shift
			var b:=cloth_box(curtain)
			if den():
				var pillow:MeshInstance3D=v.shelter.find_child("SnugLeft_001" if left else "SnugRight_001",true,false)
				var bounds:AABB=v.root.global_transform.affine_inverse()*pillow.global_transform*pillow.get_aabb()
				depth=minf(depth,b.position.z-bounds.end.z)
			else:
				var chair:=_box(v.shelter.find_child("ChairLeft" if left else "ChairRight",true,false))
				depth=minf(depth,b.position.z-chair.end.z)
			gap+=-b.end.x if left else b.position.x
		print("FLAPS ",i," net=",gap," depth=",depth)
		if gathered():check(absf(gap-2.16089-2.*shift)<.001 and depth>.09,"三态束帘与软枕分离")
		elif den():check(absf(gap-2.2996-2.*shift)<.001 and depth>.25,"帘口净宽与软枕间隙")
		else:check(absf(gap-1.34-2.*shift)<.001 and depth>.053,"帘口净宽与椅前间隙")
		var state:String=["opened","neutral","inward"][i]
		await proof(state)
		if "--proof" in OS.get_cmdline_user_args():
			# 另留无面板的右扶手接缝，前一帧保留玩家实际画面。
			var old:Transform3D=g.camera.transform
			g.ui.hide()
			g.camera.position=v.root.global_position+Vector3(1.84,1.09,2.49)
			g.camera.look_at(v.root.global_position+Vector3(.76,.54,.81))
			await proof("right-"+state)
			g.camera.transform=old
			g.ui.show()
	g._update_view(0.)

func run()->void:
	setup()
	g.autosave.begin(g,false)
	if not walk():
		finish()
		return
	var bag:Dictionary=s.bag.dump(true)
	var base:Dictionary=s.days.furniture.save()
	var teams:Array=s.teams.duplicate(true)
	var hud:Button=g.ui.games_menu.shortcut
	hud.pressed.emit()
	g._process(.06)
	tap("preview-1")
	tap("build-1")
	tap("partner1")
	tap("book-1")
	wait_phase("rest")
	var v=g.tent_view
	if not check(v.curtains.size()==2 and v.root.visible,"导入帘子"):
		finish()
		return
	var mat:BaseMaterial3D=v.shelter.find_child("CanopySlopeLeft",true,false).mesh.surface_get_material(0)
	print("MATERIAL ",mat.resource_name," vertex=",mat.vertex_color_use_as_albedo," cull=",mat.cull_mode," alpha=",mat.transparency," shading=",mat.shading_mode)
	check(mat.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED and mat.vertex_color_use_as_albedo and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"按 v2 导入顶布顶点色")
	for side in ["Left","Right"]:
		if den():
			check(v.shelter.find_child("Chair"+side,true,false)==null and v.shelter.find_child("SideDrape"+side,true,false)!=null and v.shelter.find_child("BackFold"+side,true,false)!=null,"实装背挡和两翼 "+side)
			continue
		var b:=_box(v.shelter.find_child("Chair"+side,true,false))
		check(absf((b.position.x if side=="Right" else -b.end.x)-.555)<.001,"椅间 1.11 "+side)
	if "--dark" in OS.get_cmdline_user_args():
		s.minutes=21.*60.
		g.dusk=-1.
	s.people[0].look=2
	s.people[1].look=2
	for i in 10:g._process(.08)
	inspect("reading")
	await proof("reading")
	await curtain_proof()
	tap("turn-1")
	for i in 5:g._process(.08)
	await proof("leaf")
	g.save_game()
	check(FileAccess.file_exists(SLOT) and not g.confirming_save(),"手动档写盘")
	var before:Dictionary=t.save()
	wait_phase("rest")
	g.load_game(true)
	t=s.days.games.tent
	check(g.autosave.loaded==SLOT and t.save()==before and t.phase=="turn","读回手动翻页")
	g._process(.06)
	check(hud.visible and t.active(),"读档可继续")
	hud.pressed.emit()
	wait_phase("rest")
	check(t.page==1 and v.book.visible,"继续翻页")
	tap("leave-1")
	wait_phase("")
	tap("partner1")
	tap("outside-1")
	wait_phase("rest")
	tap("push-1")
	for i in 5:g._process(.08)
	inspect("push")
	await proof("push")
	before=t.save()
	check(g.autosave.flush(g) and g.autosave.has_auto(),"自动槽写盘")
	wait_phase("rest")
	g.load_game()
	t=s.days.games.tent
	print("RELOAD ",g.autosave.loaded," ",t.save())
	check(g.autosave.loaded in g.autosave.auto_paths and t.save()==before and t.phase=="push","自动档读回未完递垫")
	g._process(.06)
	hud.pressed.emit()
	wait_phase("rest")
	check(t.cushion and not t.action(s,"push"),"只递一次")
	tap("sleep-1")
	for i in 9:g._process(.08)
	inspect("watch")
	await proof("watch")
	tap("view-1")
	for i in 8:g._process(.08)
	await proof("inside")
	tap("leave-1")
	wait_phase("")
	g.ui.show_page("")
	for i in 12:g._process(.08)
	check(v._zoom==0. and not v.close and g.art.models.all(func(m):return m.visible),"退出恢复五只")
	var day:int=t.today(s)
	s.minutes=1439.99
	g._process(.06)
	hud.pressed.emit()
	g._process(.06)
	check(day<t.today(s) and t.built(),"次日保留")
	tap("keep-1")
	check(t.built_on==t.today(s),"继续留")
	tap("remove-1")
	check(not t.built() and not v.root.visible and s.nav.allows(1,Tent.CENTER),"拆除恢复")
	check(bag==s.bag.dump(true) and teams==s.teams and base==s.days.furniture.save(),"不动队伍库存家具")
	finish()
