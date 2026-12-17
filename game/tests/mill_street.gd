extends SceneTree

## 同一入口跑逻辑与隔离渲染，拍摄时只移动测试队伍，不给玩家增加传送或改时钟功能。
const OUT:="res://builds/磨坊镇立体试玩/"
const M:=48.
var town:=preload("res://mill_3d/street.tscn").instantiate()
var failures:=0
var checks:=0
var render:=false


func _initialize() -> void:
	_run.call_deferred()


func check(ok:bool,note:String) -> void:
	checks+=1
	if ok: return
	failures+=1
	push_error(note)


func key(code:Key,down:=true) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=down
	town._input(event)


func visit(q:Vector2,yaw:=0.,pitch:=36.,zoom:=.87) -> void:
	town.yaw=deg_to_rad(yaw)
	town.pitch=deg_to_rad(pitch)
	town.zoom=zoom
	town.goal=zoom
	var offsets:=[Vector2.ZERO,Vector2(-70,4),Vector2(70,4),Vector2(-42,60),Vector2(46,60)]
	if absf(q.x-97.3)<.1: offsets=[Vector2.ZERO,Vector2(-74,13),Vector2(-141,20),Vector2(-46,-63),Vector2(-124,-54)]
	town.party._arrive(q*M,offsets)
	town._update_field(0.)
	town._present(0.)


func shot(title:String) -> void:
	if not render:return
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame!=null and not frame.is_empty() and frame.save_png(OUT+title+".png")==OK,"未取得 "+title)
	print("实景 ",title)


func _run() -> void:
	render=DisplayServer.get_name()!="headless"
	if render: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.add_child(town)
	town.set_process(false)
	town._present(0.)
	check(town.stage.visible and town.view.current and not town.field.visible,"室外应只显示立体版")
	check(town.village.get_child_count()==28 and town.landmarks.get_child_count()==23,"地点数不符")
	await shot("01 面包房出发")
	key(KEY_V)
	check(town.overview and not town.ui.visible,"鸟瞰模式未收起界面")
	var size:=root.size
	if render: root.size=Vector2i(2560,1600)
	await shot("00 鸟瞰")
	if render: root.size=size
	key(KEY_V)
	check(not town.overview and town.ui.visible,"退出鸟瞰未恢复界面")
	town.ui.hide()
	await shot("02 街心面包房")
	town.flags.mill_on=true
	visit(Vector2(35.7,43.1),29.,32.,.74)
	await shot("03 水磨坊")
	visit(Vector2(39.4,42.),51.,29.,1.36)
	await shot("04 轮轴")
	visit(Vector2(110,55),-28.,52.,.62)
	await shot("05 北桥")
	town.clock.set_time(12,30)
	visit(Vector2(145,92),-16.,36.,.76)
	await shot("06 冰市")
	town.clock.set_time(19,20)
	visit(Vector2(77,82),13.,32.,.88)
	await shot("07 夜间")
	town.clock.set_time(9)
	visit(Vector2(77,64),0.,36.,.87)
	await shot("08 屋后")
	visit(Vector2(97.3,79.75),-27.,37.,1.16)
	await shot("09 旧船")
	town.ui.show()
	for id in ["05","19","21","14","F1","20","13","07","08","H02","boat","11"]:
		visit(town.plan.stop(id)/M)
		var start:Vector2=town.party.leader.position
		var before:Transform3D=town.view.transform
		town.open_place(id)
		check(town.location==id,id+" 未进入")
		town._pan(2.)
		town._process(.016)
		if id=="19" or id=="21" or id=="14" or id=="F1" or id=="20" or id=="13" or id=="H02":
			check(town.stage.visible,id+" 户外街景丢失")
			await shot("互动 "+id)
		if id in ["11","20","H02","19","F1"]:
			if id!="20": key(KEY_E)
			for j in 15: town._process(.05)
			if id=="11":
				key(KEY_E)
				for j in 6: town._process(.05)
			if id=="F1":
				key(KEY_E)
				for j in 24: town._process(.05)
				check(town.flags.get("apple",false),"落果没有接住")
			await shot("动作 "+id)
		if id=="08": town._return_to_town()
		else: town._close()
		if town.focus_move.running(): town._pan(2.)
		town._present(0.)
		check(town.party.leader.position.is_equal_approx(start),id+" 离场改变站位")
		check(town.stage.visible and town.view.transform.is_equal_approx(before),id+" 镜头没有还原")
	town.clock.set_time(21)
	visit(town.plan.stop("H02")/M)
	town.open_place("H02")
	town._pan(2.)
	key(KEY_E)
	for i in 25: town._process(.05)
	check(town.friends.host.visible,"收工后敲门看不到织工")
	await shot("织工应门")
	town._close()
	town._pan(2.)
	town.clock.set_time(9)
	_check_inputs()
	_check_porch()
	print("MILL_STREET ",checks," checks, ",failures," failures")
	town.free()
	quit(int(failures>0))


func _check_inputs() -> void:
	visit(Vector2(110,55),90.)
	var old:Vector2=town.party.leader.position
	key(KEY_W)
	town._process(.05)
	var point:Vector2=town.party.leader.position
	check(point.x<old.x and absf(point.y-old.y)<.1,"转镜后向上应往西")
	key(KEY_TAB)
	key(KEY_W,false)
	var when:int=town.clock.minute
	town._process(2.)
	check(town.clock.minute==when and town.party.leader.position==point,"看图时未暂停")
	town._mark("05")
	town._process(.05)
	check(town.marker=="05" and town.party.leader.position==point,"标记不传送，关图不延续按键")
	key(KEY_HOME)
	check(town.yaw==0.,"Home 未复位")
	key(KEY_ESCAPE)
	check(town.marker=="","取消标记未生效")


func _check_porch() -> void:
	for p in [Vector2(77,89.6),Vector2(69.6,94),Vector2(84.4,94),Vector2(77,99.65),Vector2(77,100.)]:
		check(town.plan.allows(p*M),"船娘家应可通行 "+str(p))
	for p in [Vector2(77,89.7),Vector2(69.7,94),Vector2(84.3,94),Vector2(67.5,99.65),Vector2(86.5,99.65),Vector2(77,100.5)]:
		check(not town.plan.allows(p*M),"船娘家应拦截 "+str(p))
	# 实际旧渠西岸在弯道上，x=68.5 直线会擦水，在靠墙一侧走上廊。
	check(not town.plan.allows(Vector2(68.5,96.77)*M),"西侧弯道应有水线")
	for x in [69.15,85.5]:
		for step in 101:
			var p:=Vector2(x,94.).lerp(Vector2(x,99.65),step/100.)
			var q:=Vector2(x,99.65).lerp(Vector2(77,99.65),step/100.)
			check(town.plan.allows(p*M) and town.plan.allows(q*M),"船娘家门廊通路 "+str(p)+" "+str(q))
