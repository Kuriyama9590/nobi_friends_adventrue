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

func _walk_lane(nodes: Array) -> void:
	town.reset_at(nodes.front())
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
			var p:Vector2=town.point(road.xy.front())
			for j in range(1,road.xy.size()):
				var q:Vector2=town.point(road.xy[j])
				for n in ceili(p.distance_to(q)*8.):
					var v:=p.move_toward(q,n*.125)
					if v.x<.5 or v.y<.5 or v.x>town.width-.5 or v.y>town.depth-.5:continue
					if not town.walkable(v):
						expect(false,road.name+" 路心受阻 "+str(v))
						break
				p=q
			if road.name not in ["拱门巷","糖窗巷","花阶","环湖径"]:continue
			var nodes:=[ ]
			for xy in road.xy:nodes.append(town.point(xy))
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
	await shot("door")
	town.interact()
	town._process(.5)
	expect(town.focus=="" and town.pos==town.START,"退镜未回原处")
	town.reset_at(Vector2(110.,97.5))
	town._process(0.)
	await shot("shops")
	town.reset_at(Vector2(131,85))
	town.zoom=42.
	town.pitch=.88
	town.hud.visible=false
	town.look=town.xyz(Vector2(129,68))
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
	print("HILLS PREVIEW failures=",failed)
	quit(1 if failed else 0)
