extends SceneTree

## 隔离桌面每秒采样 30 帧。逻辑模式同样检查机位、按键和场景对象。
const Town=preload("res://mill_3d/street.gd")
const OUT:="res://builds/立体小镇/推镜逐帧/"
const STEP:=1./30.
var town:=Town.new()
var frame:=0
var fails:=0
var render:=false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool,note: String) -> void:
	if not condition:
		push_error(note)
		fails+=1


func _frames(count: int) -> void:
	for i in count:
		town._process(STEP)
		if town.location=="21":
			_check(town.stage.visible and not town.focus_move._mix.visible and not town.active.visible,"钓台全程保留原场")
			_check(town.party.modulate.a==1 and town.land.people.modulate.a==1,"人物不消失")
			if town.fishing.time>0:
				var actor:=town.friends._actors[0]
				_check(actor.head.global_position.y>110,"钓台跳跃时头顶超出透明画布")
			if town.fishing.ready():
				var rod: Node=town.focus_move.site.fishing.tackle
				for side in [-1,1]:
					var wrist:=town.party.leader.body.get_node("LeftHand" if side<0 else "RightHand")
					var palm: Vector2=wrist.to_global(Vector2(side*7,1))
					_check(palm.distance_to(rod.to_global(rod.grasp(3. if side<0 else 16.)))<.12,"手心不能脱离竿柄")
					_check(rod.z_index>town.party.leader.z_index+5 and rod.z_index<town.party.leader.z_index+wrist.get_node("Paw").z_index,"握稳后爪子在竿前")
		if render:
			await process_frame
			await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			_check(shot.save_jpg(OUT+"%04d.jpg"%frame,.97)==OK,"保存推镜帧")
		frame+=1


func _shot(id: String) -> void:
	var start:=town.plan.stop(id)
	town.party._arrive(start,[Vector2.ZERO,Vector2(-68,12),Vector2(68,12),Vector2(41,72),Vector2(-41,72)])
	town._map_time=0
	town._update_field(0)
	await _frames(15)
	_check(town.nearby==id,"焦点前的落脚点 "+id)
	var camera:=town.view.transform
	town._choose(0)
	var minute:=town.clock.minute
	await _frames(15)
	_check(town.focus_move.running() and town.view.size<town._start_span and town.stage.visible,"连续推近")
	_check(town.clock.minute==minute and not town.ui.panel.visible,"推近时不抢时钟、对白")
	if id=="19":
		await _frames(8)
		_check(town.mat._mat.visible,"餐布留在原地")
	await _frames(31)
	_check(not town.focus_move.running() and town.ui.panel.visible,"操作面板显现")
	if id=="19":
		_check(town.view.unproject_position(town.mat.target).distance_to(Town.VIEW*.5)<1,"推镜对准原餐盘")
		_check(town.stage.visible and not town.active.visible and town.focus_move.site.picnic.visible,"餐布和树荫保留")
		_check(town.ui.speech.speaker==town._pins[1],"开场是 Bobo 在说话")
		town._choose(0)
		await _frames(111)
		_check(town.active.scene.mode=="served","递给伙伴")
		_check(town.ui.speech.speaker==town._pins[0],"分饼后是 Nobi 在说话")
	else:
		await _frames(12)
	town._command("cancel")
	await _frames(32)
	_check(not town.active and not town.focus_move.running() and town.view.transform.is_equal_approx(camera),"原位拉回")


func _press(down: bool) -> void:
	var e:=InputEventKey.new()
	e.keycode=KEY_E
	e.pressed=down
	town._input(e)


func _fish() -> void:
	var site:=town.land.get_node("Place_21")
	var rod: Node=site.fishing
	var start: Vector2=site.position+Vector2(-48,6)
	town.party._arrive(start,[Vector2.ZERO,Vector2(-64,8),Vector2(-32,-63),Vector2(-148,-9),Vector2(-88,-64)])
	town._map_time=0
	town._update_field(0)
	await _frames(21)
	var camera:=town.view.transform
	var feet:=town.party.actors.map(func(a): return a.position)
	_check(town.nearby=="21","站上钓台能直接操作")
	_press(true)
	_press(false)
	await _frames(30)
	_check(town.fishing.time==0 and town.party.leader.position==feet[0] and not town.meter.visible,"先推近再跳上凳子")
	await _frames(10)
	_check(town.party.leader.position!=feet[0] and town.party.leader.position!=town.fishing.seat and town.party.leader._lift>0,"跳起离地")
	while town.focus_move.running() and frame<170:
		_check(town.active.scene.age==0 and not town.meter.visible,"跳上凳子时不消耗钓鱼时间")
		await _frames(1)
	_check(town.fishing.grasped and town.party.leader.position==town.fishing.seat,"落座拿竿")
	_check(town.active.scene.age==0 and town.meter.visible and not town.ui.panel.visible,"握稳后才计时")
	await _frames(66)
	_check(town.active.scene.mode=="bite","浮子下沉")
	_press(true)
	var water:=town.active.scene as Town.Moments.Water
	var count:=0
	while water.mode=="reel" and count<300:
		if water.force>water.target+.075 and water.holding: _press(false)
		elif water.force<water.target-.075 and not water.holding: _press(true)
		await _frames(1)
		count+=1
		if count==84 and render:
			_check(root.get_texture().get_image().save_png(OUT+"收线.png")==OK,"导出收线")
	_press(false)
	_check(water.mode=="fish" and not town.meter.visible and town.ui.panel.visible,"松紧控制成功收鱼")
	_check(rod==site.fishing and site.fishing.position==Vector2(41,6),"同一根鱼竿")
	_check(town.party.actors.map(func(a): return a.position).slice(1)==feet.slice(1),"钓鱼时四位伙伴留在原地")
	await _frames(82)
	town._command("cancel")
	await _frames(55)
	_check(town.party.leader.position==feet[0] and not town.fishing.grasped,"放下竿回到原地")
	_check(town.view.transform.is_equal_approx(camera) and not town.active and not rod.action and not town.meter.visible,"退镜后恢复倍率及钓具")
	print("Fishing frames: ",frame)


func _run() -> void:
	render=DisplayServer.get_name()!="headless"
	if render: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.add_child(town)
	town.set_process(false)
	await _fish()
	await _shot("03")
	await _shot("19")
	town.queue_free()
	await process_frame
	print("Mill focus: ",frame," frames, ",fails," failed")
	quit(int(fails>0))
