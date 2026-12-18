extends SceneTree
## 五版外景定位、长廊和导航。仅隔离桌面输出画面。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok:bool,note:String) -> void:
	if ok:return
	push_error(note)
	failed+=1

func shot(title:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for j in 3:await process_frame
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	expect(pic.save_png("res://builds/verify/hills_scene_"+title+".png")==OK,"图片写入失败")

func _key(key:Key) -> void:
	var e:=InputEventKey.new()
	e.keycode=key
	e.pressed=true
	town._input(e)
	town._process(0.)

func _check_cover() -> void:
	var gallery:MeshInstance3D=town.get_node("LakesideGallery")
	for item in town.occluders:expect(item.mesh!=gallery,"游廊加入裁切列表")
	var faces:=gallery.mesh.get_faces()
	var roof:=PackedVector3Array()
	# 廊顶和亭顶不应该切断视线。柱子会偶尔从人身前经过，单独在隔离画面里检查。
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		if minf(a.y,minf(b.y,c.y))<9.:continue
		roof.append(a)
		roof.append(b)
		roof.append(c)
	expect(not roof.is_empty(),"游廊缺屋面")
	var samples:=0
	for p in [Vector2(113,49),Vector2(120,47.5),Vector2(127,46),Vector2(134,46.5),Vector2(141,47),Vector2(145.5,49.5),Vector2(150,52),Vector2(127,49),Vector2(127,52)]:
		town.reset_at(p)
		expect(town.pos==p,"廊下定位 "+str(p))
		for j in 12:
			town.yaw=j*TAU/12.
			town._process(0.)
			expect(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE and gallery.is_visible_in_tree() and not town._fade_keys.has(gallery),"未进入廊下机位")
			var aperture:Variant=gallery.get_instance_shader_parameter("window_rect")
			expect(aperture==null or aperture==Vector4.ZERO,"廊亭仍有裁切")
			var head:Vector3=town.xyz(p,1.18)
			for i in range(0,roof.size(),3):
				if Geometry3D.segment_intersects_triangle(head,town.view.position,roof[i],roof[i+1],roof[i+2])!=null:
					expect(false,"屋檐遮住领队 "+str(p)+" 朝向 "+str(j))
					break
			samples+=1
	town.pos=town.START
	town._process(0.)
	expect(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE,"离开长廊后街头透视失效")
	# 沿廊转向时原先会把镜头放在下一根梁柱上。
	town.reset_at(Vector2(134,46.5))
	for i in 81:
		town.yaw=PI*.5+(i-40)*.01
		town._process(0.)
		var eye:Vector3=town.view.position
		for post in town.gallery_posts:
			expect(Vector2(eye.x,eye.z).distance_to(post)>.35,"转向时贴柱 "+str(i))
	print("GALLERY views=",samples," column sweep=81")

func _check_map() -> void:
	town.reset_at(town.START)
	var map=town.minimap
	var pin:Vector2=map.size*.5
	var rose:Vector2=map.size-Vector2(map.ROSE,map.size.y-map.ROSE)
	for j in 8:
		# 原地转动，不依赖移动来刷新小地图。
		var drag:=InputEventMouseMotion.new()
		drag.relative=Vector2(-PI/.028,0.)
		if j>0:
			town.rotating=true
			town._input(drag)
			town.rotating=false
		town._process(0.)
		var yaw:float=map.view_yaw(town.view,0.)
		var offset:Vector2=pin-town.pos.rotated(yaw)*2.35
		var forward:Vector2=Vector2.UP.rotated(-j*PI/4.)
		var p:Vector2=town.pos+forward*10.
		var dot_pos:Vector2=map.to_screen(p,offset,yaw,2.35)
		expect(dot_pos.distance_to(pin+Vector2.UP*23.5)<.001,"地图与按键朝向不符 "+str(j))
		expect(map.to_map(dot_pos,offset,yaw,2.35).distance_to(p)<.001,"地图反投影错误")
		var dir:=Vector2.RIGHT.rotated(j*PI/4.)
		var marker:Vector2=map.stop_mark(pin,dir*800.,pin-Vector2.ONE*16.,rose,map.KEEP)
		expect(marker.distance_to(rose)>=map.KEEP-.01 and (marker-pin).normalized().dot(dir)>.999,"金环方向或避让错误")
		if j%2==0:await shot("yaw"+str(j))
	_key(KEY_TAB)
	expect(town.map_open and map.size.x>800.,"大地图未展开")
	_key(KEY_TAB)
	expect(not town.map_open and map.size*.5==pin,"小地图未复位")

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	_check_cover()
	await _check_map()
	for label in ["LakesideGallery","FlowerBorders","WaterLilies","RoseWalk","Square","SchoolTrack","TrainingRange","MarketBells","PlayhouseFlags","OldBoat","SluiceAndPier","OldWillow","AppleTree","Sheepfold","Picnic","KitchenGardens","Wheat"]:
		expect(town.has_node(label),"缺少外景 "+label)
	for i in town.SCENERY.size():
		_key(KEY_F3)
		expect(town.pos==town.SCENERY[i][0],"外景定位失败 "+str(i)+" "+str(town.SCENERY[i][0]))
		for sole in town.party.soles:expect(town.walkable(Vector2(sole.x,sole.z)),"伙伴站位 "+str(i))
		await shot(str(i))
	town.reset_at(Vector2(134,46.5))
	town.yaw=PI/2.
	town._process(0.)
	await shot("along")
	_key(KEY_TAB)
	await shot("map")
	_key(KEY_TAB)
	_key(KEY_V)
	await shot("overview")
	print("SCENERY failures=",failed)
	quit(1 if failed else 0)
