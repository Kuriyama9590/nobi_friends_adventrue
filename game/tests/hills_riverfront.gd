extends SceneTree
## 五版外景的比例、碰撞、无字标志与取景。画面只在 verify_render.ps1 的隔离桌面生成。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,what:String) -> void:
	if not ok:
		push_error(what)
		failed+=1

func shot(tag:String,target:Vector3,eye:Vector3,angle:=39.) -> void:
	if DisplayServer.get_name()=="headless":return
	town.view.projection=Camera3D.PROJECTION_PERSPECTIVE
	town.view.fov=angle
	town.view.position=eye
	town.view.look_at(target)
	await save(tag)

func save(tag:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://builds/verify/river_"+tag+".png")==OK,tag)

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	_quay()
	# N08 西北墙角背靠高坡，实走后八向转身曾将镜头压入地表。
	town.reset_at(Vector2(150.7195,82.90417))
	for i in 16:
		town.yaw=-2.53073255+i*PI*.25
		town._process(.08)
		var eye:Vector3=town.view.position
		check(eye.y>=town.ground_y(Vector2(eye.x,eye.z)),"茶叶铺背坡 "+str(eye))
		check(-town.view.rotation.x<=.4,"茶叶铺强制俯视")
	var boat:AABB=town.get_node("OldBoat").get_aabb()
	print("BOAT ",boat)
	_passage(boat)
	check(boat.size.x<5.4 and boat.size.z<2.1 and boat.end.y<2.,"旧船尺寸")
	for phase in 3:
		town.build_site(3,phase)
		check(town.find_children("*","Label3D",true,false).is_empty(),"不应出现姓名或功能字牌")
	check(town.houses.size()==81,"楼位总数")
	var count:=0
	for id in town.Fair.IDS:
		var pads=town.Fair.pads(id,town.outlines[id])
		for i in pads.size():
			var pad:Rect2=pads[i]
			check(town.has_node("Fair_%s_%d"%[id,i]),"摊位缺失")
			check(not town.walkable(pad.get_center()),"摊位没有碰撞")
			check(pad.size.x<=2.5 and pad.size.y<1.1,"摊位体量")
			for v in town.Fair.corners(pad):
				check(Geometry2D.is_point_in_polygon(v,town.outlines[id]),"摊位越界")
			count+=1
			# 到每个柜台正面停下。货架朝北，前排面朝南。
			var face:=pad.get_center()+Vector2.UP*(pad.size.y*.5+.63)*(1. if i==2 else -1.)
			check(town.walkable(face),"摊位前无法站立 "+str(face))
		var mid:Vector2=pads[0].get_center()
		var path:=Vector2(mid.x,(pads[0].position.y+pads[2].end.y)*.5)
		check(town.walkable(path),"原有大台内部未释放 "+id)
		check(town.walkable(mid+Vector2.DOWN*1.23),"摊前通道 "+id)
	check(count==9,"九个摊位")
	_walk(Vector2(211,132.45),Vector2(237,132.45))
	_walk(Vector2(237,132.45),Vector2(211,132.45))
	_walk(Vector2(220,134),Vector2(220,123))
	_walk(Vector2(228.1,124),Vector2(228.1,134))
	var p:=Vector2(173,111)
	for i in 45:
		p=town.move_step(p,Vector2(.1,0))
		check(town.walkable(p),"钓台走入")
	check(p.x>177.4 and not town.walkable(Vector2(178.5,111)),"钓台边缘 "+str(p))
	for i in 45:p=town.move_step(p,Vector2(-.1,0))
	check(p.distance_to(Vector2(173,111))<.01,"钓台返回")
	print("FAIR pads=",count," HOUSES=",town.houses.size()," shop signs=",town.Marks.SIGNS.size())
	if DisplayServer.get_name()!="headless":
		town.hud.hide()
		town.reset_at(Vector2(119,36))
		town._process(0.)
		await shot("boat",Vector3(179.25,2.47,138.5),Vector3(185.78,4.47,141.5),31.)
		await shot("bow",Vector3(179.25,2.44,138.5),Vector3(184.4,4.6,134.6),31.)
		await shot("quay",Vector3(174.7,2.56,134),Vector3(194,11,141),35.)
		var before:float=town.minutes
		town.minutes=1200.
		town._process(0.)
		await shot("night",Vector3(175.3,2.76,136.9),Vector3(186.9,6.34,144.25),37.)
		town.minutes=before
		town._process(0.)
		await shot("freight",Vector3(175.8,2.97,129.93),Vector3(183.9,6.07,124.7),36.)
		await shot("ramp",Vector3(174,2.84,136),Vector3(164,5.87,138.4),38.)
		await shot("pier",Vector3(176.52,2.15,111),Vector3(170.85,6.15,115.33),37.)
		await shot("fair",Vector3(224,2.95,128),Vector3(218.7,7.41,143),43.)
		await shot("ice",Vector3(214.17,2.84,128.6),Vector3(216.22,3.91,134.21),36.)
		await shot("north",Vector3(215,2.65,126),Vector3(210,4.63,120),35.)
		await shot("aisle",Vector3(220,2.88,129.5),Vector3(210,4.44,133.6),39.)
		await shot("post",Vector3(188,3.5,100),Vector3(181,5.3,122),38.)
		await shot("south",Vector3(185,3.23,173),Vector3(192,4.1,151),39.)
		# 仅为净空取景，把同一客船网格放到桥孔中，再移除测试副本。
		var ferry:MeshInstance3D=town.get_node("OldBoat").duplicate()
		town.add_child(ferry)
		for point:Vector2 in [Vector2(188.,100.),Vector2(185.,173.)]:
			var center:=Vector3(point.x,town._bed(point),point.y)
			var side:=1. if point.y<120. else -1.
			ferry.position=center+Vector3.BACK*2.375
			await shot("pass_"+str(int(point.y)),center+Vector3.UP*1.56,center+Vector3(-6,2.56,13.7*side),33.)
		ferry.free()
		for id in ["H07","05","N13","L01"]:
			var h:Dictionary=town.sites[id]
			var at:Vector3=town.xyz(h.door,2.24)
			var r:=Basis(Vector3.UP,-deg_to_rad(h.angle))
			await shot(id,at,at+r*Vector3(4.55,.43,6.05),42.)
		for i in [8,9]:
			town._scenery_index=i-1
			town._visit_scenery()
			town._process(0.)
			await save("F3_"+str(i+1))
		town.hud.show()
		var tab:=InputEventKey.new()
		tab.keycode=KEY_TAB
		tab.pressed=true
		town._input(tab)
		town._process(0.)
		await save("map")
		town._input(tab)
		town.hud.hide()
		town.reset_at(Vector2(119,29.52))
		town.yaw=PI
		town._process(0.)
		await save("wall")
	print("RIVERFRONT failures=",failed)
	quit(1 if failed else 0)


# 用原图柳堤的中心线与宽度抽样，不以新平台自己的碰撞证明路宽。
func _quay() -> void:
	var quay:MeshInstance3D=town.get_node("WillowQuay")
	var edge:float=(quay.global_transform*quay.get_aabb()).end.x
	var road_samples:=0
	var width:=INF
	var river_clear:=INF
	var hull_limit:=edge
	for id in ["CargoBoat","OldBoat"]:
		var ship:MeshInstance3D=town.get_node(id)
		var box:AABB=ship.global_transform*ship.get_aabb()
		check(box.position.x>edge and box.size.x<2. and box.size.z<5.,"泊位 "+id)
		hull_limit=maxf(hull_limit,box.end.x)
	for i in 161:
		var z:=126.+i*.1
		var center:=166.+(z-126.)/21.
		for j in range(-20,21):
			var at:=Vector2(center+j*.1,z)
			check(town.walkable(at),"柳堤被占 "+str(at))
			check(is_equal_approx(town.ground_y(at),town._bed(at)),"主路被垫高 "+str(at))
			check(town._surface[town._surface_index(at)]!=200,"主路上残留旧船板")
			road_samples+=1
		# 从水面多边形求交，而非从桥、船板覆盖后的着色掩码推测岸线。
		var west:float=-INF
		var east:float=INF
		for poly:PackedVector2Array in town.layout.water:
			for j in poly.size():
				var a:=poly[j-1]
				var b:=poly[j]
				if (a.y>z)==(b.y>z):continue
				var x:=lerpf(a.x,b.x,(z-a.y)/(b.y-a.y))
				if x<185.:west=maxf(west,x)
				else:east=minf(east,x)
		check(is_finite(west) and is_finite(east),"未找到主河岸线")
		width=minf(width,east-west)
		river_clear=minf(river_clear,east-hull_limit)
	check(river_clear>=10.,"含船横向余宽 "+str(river_clear))
	print("QUAY samples=",road_samples," river=",width," hull east=",hull_limit," spare=",river_clear)
	# 用实际输入双向过路。连走后转入两个泊位，检查中央线与棚内通行。
	Input.use_accumulated_input=false
	_walk(Vector2(166,126),Vector2(166.77,142))
	_walk(Vector2(166.77,142),Vector2(166,126))
	var step:=0.
	var rise:=0.
	for z:float in [127.5,132.,137.]:
		var origin:=Vector2(168.8,z)
		var y:float=town.ground_y(origin)
		rise=maxf(rise,town.Quay.LEVEL-y)
		for i in range(1,68):
			var new_y:float=town.ground_y(origin+Vector2.RIGHT*i*.05)
			step=maxf(step,absf(new_y-y))
			y=new_y
	print("QUAY max rise=",rise," step=",step)
	check(step<.12,"连接处台阶过高")
	for z:float in [127.5,137.]:
		for i in 76:
			for j in range(-11,12):
				var foot:=Vector2(168.87+.1*i,z+j*.1)
				check(town.walkable(foot),"通道内有障碍 "+str(foot))
		_walk(Vector2(166.6,z),Vector2(177.06,z))
		_walk(Vector2(177.06,z),Vector2(166.6,z))
	_walk(Vector2(167.,132),Vector2(174.1,132))
	_walk(Vector2(174.1,132),Vector2(167.,132))
	_walk(Vector2(174.8,133.3),Vector2(174.8,139.1))
	check(not town.walkable(Vector2(178.1,137.)),"平台外应止于水边")

func _walk(start:Vector2,end:Vector2) -> void:
	town.reset_at(start)
	var dir:=start.direction_to(end)
	town.yaw=atan2(-dir.x,-dir.y)
	var event:=InputEventKey.new()
	event.keycode=KEY_W
	event.pressed=true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for j in roundi(start.distance_to(end)/.175):
		town._process(.05)
	event=InputEventKey.new()
	event.keycode=KEY_W
	event.pressed=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	check(town.pos.distance_to(end)<.105,"连续走 "+str(start)+" → "+str(end)+" 停在 "+str(town.pos))
	for foot in town.party.soles:check(town.walkable(Vector2(foot.x,foot.z)),"队尾受阻 "+str(foot))

# 独立检查烘焙后的实际桥底，包括外弦、拱肋和横梁。每 5 厘米从水面向上量一次。
func _passage(boat:AABB) -> void:
	var arches:=town.find_children("RiverArch_*","MeshInstance3D",false,false)
	check(arches.size()==2,"主河两座拱桥")
	for mesh:MeshInstance3D in arches:
		var bridge:=TriangleMesh.new()
		check(bridge.create_from_faces(mesh.mesh.get_faces()),"缺桥面网格")
		var box:=mesh.global_transform*mesh.get_aabb()
		var z:=roundf(box.get_center().z)
		var center:=188. if z==100. else 185.
		var shortest:=INF
		var samples:=0
		var middle:=0
		for i in range(-40,41):
			var x:=center+i*.05
			for j in range(-60,61):
				var p:=Vector2(x,z+j*.05)
				var start:=Vector3(p.x,town._bed(p),p.y)
				var hit:=bridge.intersect_segment(mesh.to_local(start),mesh.to_local(start+Vector3.UP*8.))
				if hit.is_empty():continue
				if j==0:middle+=1
				samples+=1
				shortest=minf(shortest,mesh.to_global(hit.position).y-start.y)
		print("ARCH z=",z," rays=",samples," center=",middle," clear=",shortest," boat spare=",shortest-boat.end.y)
		check(middle==81 and samples>5500,"航道未完全覆盖桥底")
		check(shortest>=2.35 and shortest>boat.end.y+.4,"净高不足 "+str(z))
