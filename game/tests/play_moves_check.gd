extends "res://tests/rehearsal_check.gd"
## 遍历新增九段，逐个替换搭档。按 24 帧采样，首帧与末帧都检查。
const Stage = preload("res://nobi_study/rehearsal.tscn")
var tracks := 0
var seen := {}
var frame_total := 0

func run() -> void:
	scene = Stage.instantiate()
	root.add_child(scene)
	scene.set_process(false)
	check(scene.all_pairs.size()==20,"双人应包含所有顺序")
	check_switches()
	for category in 3:
		scene.choose(category)
		for j in range(1,4):
			key(KEY_RIGHT)
			check(scene.piece==j and not scene.paused,"方向键切换")
			seen.clear()
			var count:int = [5,20,1][category]
			for order in count:
				var pair:Vector2i = scene.all_pairs[scene.duo]
				var cast = pair if category==1 else scene.solo
				check(not seen.has(cast),"搭档重复")
				seen[cast] = true
				check(pair.x!=pair.y,"自己与自己搭档")
				scan(category,j,pair)
				var before:float = scene.clock
				key(KEY_TAB)
				check(is_equal_approx(scene.clock,before) and scene.paused,"换人重置时间")
			check(seen.size()==count,"轮换有遗漏")
		key(KEY_RIGHT)
		check(scene.piece==0 and not scene.star.visible,"返回第一段时残留道具")
	scene.choose(0)
	scene.playlist.pressed.emit()
	for j in 12:
		check(scene.clip*4+scene.piece==j,"连播顺序")
		scene._process(scene.duration+0.001)
	check(scene.clip==0 and scene.piece==0,"连播回到开头")
	print("Expanded rehearsal: ",tracks," casts / ",frame_total," frames, neck ",probes," min ",neck_depth,", paws ",checks," min ",least_overlap,", failures=",errors)
	quit(1 if errors else 0)

func check_switches() -> void:
	scene.choose(1)
	for j in 4:
		scene.pieces[j].pressed.emit()
		scene.seek(1.25)
		var limit := 3 if j==0 else 5
		for k in limit*(limit-1):
			var before:Vector2i = scene.all_pairs[scene.duo]
			for slot in 3:
				scene.swap_slots[slot].pressed.emit()
				var after:Vector2i = scene.all_pairs[scene.duo]
				check(scene.duo>=0 and after.x!=after.y and maxi(after.x,after.y)<limit,"搭档越界")
				check(scene.paused and is_equal_approx(scene.clock,1.25),"换位打断暂停")
				if slot==1: check(after==Vector2i(before.y,before.x),"换位顺序")
				elif slot==0: check(after.x!=before.x and after.y==before.y,"换左边")
				else: check(after.x==before.x and after.y!=before.y,"换右边")
				scene.duo = k
			scene.cycle_cast()
	scene.choose(2)
	scene.select_piece(3)
	for k in 3:
		scene.seek(0.8+0.8*k)
		check(scene.finder.visible and scene.countdown.visible and scene.countdown.text==str(3-k),"合影倒数")
	scene.seek(3.12)
	check(not scene.countdown.visible,"快门后倒数残留")
	scene.choose(0)
	check(not scene.finder.visible,"取景框残留")

func scan(category:int,j:int,pair:Vector2i) -> void:
	var players := []
	for actor in scene.models:
		if actor.visible: players.append(actor)
	check(players.size()==[1,2,5][category],"可见角色数量不对")
	var star:bool = category==1 and j==2
	check(scene.star.visible==star,"道具状态")
	var start := []
	var samples := ceili(scene.duration*24.0)
	var previous := Vector3.ZERO
	for f in range(samples+1):
		scene.seek(minf(f/24.0,scene.duration))
		frame_total += 1
		for actor in players:
			check_paws(actor)
			for part in ["left_foot","right_foot"]:
				var foot:Vector3 = actor.parts[part].position
				check(foot.y>=9.99,"脚低于基位")
			if f==0: start.append(snapshot(actor))
			if f==samples:
				var final := snapshot(actor)
				var initial:Array = start[players.find(actor)]
				for k in initial.size():
					check(initial[k].is_equal_approx(final[k]),"首尾姿势不一致 %d/%d %s %d"%[category,j,actor.hero,k])
		if star:
			var here:Vector3 = scene.star.global_position
			if f>0: check(previous.distance_to(here)<0.30,"传星轨迹跳变")
			previous = here
			var held := -1
			if scene.clock<1.06 or scene.clock>4.12: held=pair.x
			elif scene.clock>2.03 and scene.clock<3.15: held=pair.y
			if held>=0:
				var who:Node3D = scene.models[held]
				var center:Vector3 = (who.parts.left_hand.global_position+who.parts.right_hand.global_position)*0.5
				check(here.distance_to(center)<14.0*who.scale.x,"星星离开手心")
			else:
				check(here.y>0,"星星落到地面以下")
	tracks += 1

func snapshot(actor:Node3D) -> Array:
	var result := [actor.global_transform]
	if actor.hero=="Yesbi": result.append(actor.root_joint.transform)
	for part in actor.parts.values(): result.append(part.transform)
	return result
