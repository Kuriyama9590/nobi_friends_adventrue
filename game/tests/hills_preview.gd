extends SceneTree
## 逻辑检查可 headless。画面只用 verify_render.ps1 的隔离桌面。
var town = preload("res://mill_hills/hills.tscn").instantiate()
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok:bool,note:String) -> void:
	if not ok:
		push_error(note)
		failed+=1

func shot(title:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for j in 4:await process_frame
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	expect(pic.save_png("res://builds/verify/hills_"+title+".png")==OK,"图片写入失败")

func _walk_lane(nodes: PackedVector2Array) -> void:
	town.reset_at(nodes[0])
	for i in range(1,nodes.size()):
		var goal:Vector2=nodes[i]
		for j in 450:
			var before:Vector2=town.pos
			var target:=before.move_toward(goal,.086)
			town.pos=town.move_step(before,target-before)
			if town.pos.distance_to(target)>.01:
				expect(false,"试走遇阻 "+str(before))
				return
			town.party.sync(town,town.pos,1./50.,false,0.,.69,Vector3.ONE)
			for sole in town.party.soles:
				var p:=Vector2(sole.x,sole.z)
				if not town.walkable(p) or absf(sole.y-town.ground_y(p)-.035)>.005:
					expect(false,"队伍落脚 "+str(p))
					return
			if town.pos.distance_to(goal)<.01:break
		expect(town.pos.distance_to(goal)<.01,"未到达 "+str(goal))
		for sole in town.party.soles:
			expect(Vector2(sole.x,sole.z).distance_to(goal)<5.85,"伙伴脱队 "+str(sole))

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	if DisplayServer.get_name()=="headless":
		for road in town.layout.roads:
			var p:Vector2=road.xy[0]
			for j in range(1,road.xy.size()):
				var q:Vector2=road.xy[j]
				for n in ceili(p.distance_to(q)*8.):
					var v:=p.move_toward(q,n*.125)
					if v.x<.5 or v.y<.5 or v.x>town.width-.5 or v.y>town.depth-.5:continue
					if not town.walkable(v):
						expect(false,road.name+" 路心受阻 "+str(v))
						break
				p=q
			if road.name not in ["拱门巷","糖窗巷","花阶","环湖径"]:continue
			var nodes:PackedVector2Array=road.xy.duplicate()
			_walk_lane(nodes)
			nodes.reverse()
			_walk_lane(nodes)
	for h in town.houses:
		town.pos=h.stop
		expect(town._nearest()==h.id,"门口错选 "+h.id)
	for i in town.SPOTS.size():
		var p:Vector2=town.SPOTS[i]
		expect(town.walkable(p),"试走点不可达 "+str(i+1))
		town.reset_at(p)
		town._process(0.)
		for sole in town.party.soles:
			expect(town.walkable(Vector2(sole.x,sole.z)),"队伍落点不可站")
		await shot(str(i+1))
	_check_landmarks()
	await shot("clock_night")
	town.minutes=540.
	for strip in town.STAIRS:
		town.reset_at(Vector2(strip[0],lerpf(strip[1],strip[2],.7)))
		town._process(0.)
		expect(not town._fade_keys.has(town.get_node("StoneSteps")),"脚下的石阶被误当成遮挡物 "+str(strip[0]))
		if strip[0]==120.4:await shot("stairs")
	town.reset_at(town.SITE)
	town.interact()
	expect(town.focus=="site","认领牌触发")
	town.interact()
	for n in 4:
		town.build_site(n,town.sign_choice)
		expect(town.sign_choice==1,"工程丢失图案")
		expect(town.walkable(town.SITE),"施工堵住通道")
		town._process(.5)
		await shot("progress"+str(n))
	town.build_site(0,0)
	expect(town.sign_choice==0 and town.phase==0,"工程未重置")
	town.reset_at(town.START)
	town._process(0.)
	town.interact()
	town._process(.5)
	expect(town.focus=="05","初始位置无法近看面包房")
	expect(town.visited.size()==1 and town.destination()=="L01","首枚印章或下一站异常")
	await shot("door")
	var change:=InputEventKey.new()
	change.pressed=true
	change.keycode=KEY_T
	town._input(change)
	expect(town.house_finish.get_shader_parameter("window_light")>.8,"夜间门灯未亮")
	await shot("night")
	town._input(change)
	expect(town.house_finish.get_shader_parameter("window_light")<.01,"白天门灯未熄")
	town.interact()
	town._process(.5)
	expect(town.focus=="" and town.pos==town.START,"退镜未回原处")
	change.keycode=KEY_0
	town._input(change)
	town._process(0.)
	expect(town.pos==town.SHOP_ROW and town.walkable(town.pos),"双店定位不可用")
	await shot("shops")
	town.hud.visible=false
	await shot("shopfronts")
	town.reset_at(Vector2(131,85))
	town.look=town.xyz(Vector2(129,68))
	town.view.projection=Camera3D.PROJECTION_ORTHOGONAL
	town.view.size=46.
	town.view.position=town.look+Vector3(12,43,27)
	town.view.look_at(town.look,Vector3.UP)
	await shot("lake")
	town.overview=true
	town._process(0.)
	await shot("town")
	town.hud.visible=true
	town.overview=false
	town.map_open=true
	town._map_size()
	town._process(0.)
	await shot("map")
	_check_walk()
	if DisplayServer.get_name()!="headless":
		await _inspect_block(["L02","L01"],"block")
		await _inspect_block(["N03","N02"],"workshops")
	print("HILLS PREVIEW failures=",failed)
	quit(1 if failed else 0)

# 关掉门牌及周边遮挡，在同一比例下检查街坊的四面和屋顶。仅在截图结束前使用。
func _inspect_block(ids:Array,prefix:String) -> void:
	town.hud.visible=false
	var bounds:AABB
	for child in town.get_children():
		if not child is Node3D:continue
		if child==town.sun or child==town.view or child.name=="Valley":continue
		child.visible=String(child.name).trim_prefix("Lot_") in ids
		if not child.visible:continue
		child.set_instance_shader_parameter("window_rect",Vector4.ZERO)
		var box:AABB=child.global_transform*child.get_aabb()
		bounds=box if not bounds.has_volume() else bounds.merge(box)
	town.sky.fog_enabled=false
	town.sky.background_mode=Environment.BG_COLOR
	town.sky.background_color=Color("e5e2ce")
	town.sky.ambient_light_energy=.86
	var center:=bounds.get_center()+Vector3.UP*.47
	var sides:=["front","east","back","west","roof"]
	var yaw:=deg_to_rad(-town.sites[ids[0]].angle)
	for i in sides.size():
		var side:String=sides[i]
		var angle:=yaw+i*PI*.5
		var tilt:=1.45 if side=="roof" else .31
		var heading:=Vector3(sin(angle)*cos(tilt),sin(tilt),cos(angle)*cos(tilt))
		town.view.projection=Camera3D.PROJECTION_ORTHOGONAL
		town.view.size=maxf(bounds.size.x,bounds.size.z)*.864
		town.view.position=center+heading*46.
		town.view.look_at(center)
		town.sun.rotation=Vector3(-.95,angle-.52,0)
		await shot(prefix+"_"+side)

func _check_landmarks() -> void:
	town.reset_at(town.CLOCK_HILL)
	town._process(0.)
	var wheel=town.wheel
	var center:Vector3=wheel.rotor.global_position
	var wet:=Vector2(center.x,center.z)
	expect(absf(wheel.to_global(Vector3(6.91,0,0)).x-58.)<.001,"内轴承没有贴合磨坊东墙")
	expect(wet.is_equal_approx(Vector2(59.11,55.)),"轴心偏离河岸")
	expect(absf(center.y-wheel.RADIUS-town.ground_y(wet)+.31)<.002,"轮斗入水深度异常")
	expect(not town.walkable(wet) and wheel.PADDLES==24,"轮斗不在渠中")
	var before:float=wheel.rotor.rotation.x
	var clock_view:Vector3=town.look
	town._process(.2)
	expect(absf(angle_difference(before,wheel.rotor.rotation.x)+.2*wheel.SPEED)<.001,"水轮方向或转速异常")
	town.minutes=570.
	town._process(0.)
	expect(not town._fade_keys.has(town.get_node("Lot_02")),"站在双钟楼门前误隐藏门面")
	var local:=Basis(Vector3.UP,deg_to_rad(-town.sites["02"].angle)).inverse()
	var hour:Vector3=local*town.belfry.hour.basis.y
	var minute:Vector3=local*town.belfry.minute.basis.y
	expect(hour.is_equal_approx(Vector3.UP.rotated(Vector3.BACK,deg_to_rad(-285.))),"九点半时针偏移")
	expect(minute.is_equal_approx(Vector3.DOWN),"九点半分针偏移")
	before=wheel.rotor.rotation.x
	town.map_open=true
	for i in 3:
		town._process(.5)
		expect(town.minutes==570. and wheel.rotor.rotation.x==before,"地图打开后时钟或水轮未暂停")
		expect((local*town.belfry.minute.basis.y).is_equal_approx(minute),"暂停期间分针移动")
	town.map_open=false
	town._process(1.)
	expect(town.minutes==571. and absf(angle_difference(before,wheel.rotor.rotation.x)+wheel.SPEED)<.001,"关地图后时间或转速异常")
	expect((local*town.belfry.minute.basis.y).is_equal_approx(minute.rotated(Vector3.BACK,deg_to_rad(-6.))),"恢复后分针没有前进一格")
	town.interact()
	town._process(.5)
	expect(town.focus=="02","钟楼门前近看失效")
	town.interact()
	town._process(.55)
	expect(town.look.distance_to(clock_view)<.02,"退镜没回到钟楼全景")
	town.minutes=1200.
	town._process(0.)

func _check_walk() -> void:
	town.reset_at(town.sites["L01"].stop)
	town.interact()
	town._process(.1)
	town.interact()
	town._process(.5)
	expect(town.visited.size()==1,"中途取消近看误盖章")
	for id in ["05","L02","03","01","L01","05"]:
		var p:Vector2=town.sites[id].stop
		town.reset_at(p)
		town._process(0.)
		town.interact()
		town._process(.52)
		expect(town.focus==id and town.visited.has(id),"未能集章 "+id)
		if id=="L01":expect(town.destination()=="05" and not town.homecoming,"集齐后未引导回家")
		town.interact()
		town._process(.52)
		expect(town.pos==p and town.focus=="","集章没有回到原处 "+id)
	expect(town.visited.size()==5 and town.destination()=="" and town.homecoming,"回家收尾失败")
	town.homecoming=false
	town.visited.erase("05")
	town.interact()
	town._process(.5)
	expect(town.homecoming and town.visited.size()==5,"最后一枚在家时应直接收尾")
	town.interact()
	town._process(.5)
	# 从店前朝南看，虚拟相机置于北侧，面包房应为队伍让开视线。
	town.yaw=PI
	town._process(.1)
	var bakery=town.get_node("Lot_05")
	# 退到建筑后方或屋顶外时，单看 Z 会把屋外误判为屋内。验证真实体积和实际裁切。
	var cam:Vector3=town.view.position
	var shell:AABB=bakery.global_transform*bakery.get_aabb()
	expect(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE and not shell.has_point(cam),"转身时相机进入面包房")
	expect(-town.view.rotation.x<=.4 and town.view.is_position_in_frustum(town.party.leader+Vector3.UP),"面包房转身时俯冲或领队离屏")
	if cam.z<=town.sites["05"].door.y+.2:
		var opening:Vector4=bakery.get_instance_shader_parameter("window_rect")
		expect(town._fade_keys.has(bakery) and opening.z>=.77 and opening.w>=.77,"镜头退到屋后未让开视野")
	var swap:=InputEventKey.new()
	swap.keycode=KEY_C
	swap.pressed=true
	town._input(swap)
	town._process(0.)
	expect(town._fade_keys.has(bakery),"遮挡时未透视面包房")
	town._input(swap)
	town.overview=true
	town._process(.1)
	expect(town._fade_keys.is_empty(),"切换鸟瞰后遮挡没有复原")
	var tab:=InputEventKey.new()
	tab.keycode=KEY_TAB
	tab.pressed=true
	town._input(tab)
	town._process(0.)
	expect(not town.overview and town.map_open and town.minimap.visible,"鸟瞰切地图仅显示册页")
	town._input(tab)
	town._process(0.)
	expect(not town.map_open and not town.overview,"地图退出未回街道")
	if DisplayServer.get_name()=="headless":_walk_circuit()

# 只在测试中寻路。逐步使用游戏的碰撞接口，不传送到下一栋门口。
func _walk_circuit() -> void:
	var grid:=AStarGrid2D.new()
	grid.region=Rect2i(0,0,320,250)
	grid.cell_size=Vector2.ONE*.5
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in grid.region.size.y:
		for x in grid.region.size.x:
			var key:=Vector2i(x,y)
			grid.set_point_solid(key,not town.walkable(Vector2(key)*.5))
	town.reset_at(town.START)
	town.visited.clear()
	town.homecoming=false
	var meters:=0.
	for id in ["05","L01","L02","03","01","05"]:
		var stop:Vector2=town.sites[id].stop
		var from:=Vector2i((town.pos*2.).round())
		var to:=Vector2i((stop*2.).round())
		var route:=grid.get_point_path(from,to)
		expect(not route.is_empty(),"找不到通往 "+id+" 的路")
		for goal in route:
			var delta:Vector2=goal-town.pos
			town.pos=town.move_step(town.pos,delta)
			if town.pos.distance_to(goal)>.001:
				expect(false,"连续试走受阻 "+id+" "+str(town.pos))
				return
			meters+=delta.length()
		town.interact()
		town._process(.5)
		expect(town.focus==id,"连续试走门口无法盖章 "+id)
		town.interact()
		town._process(.5)
	expect(town.homecoming,"连续试走未完成")
	print("HILLS CIRCUIT meters=",snappedf(meters,.1)," stamps=",town.visited.size())
