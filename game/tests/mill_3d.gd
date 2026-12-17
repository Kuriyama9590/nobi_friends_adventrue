extends SceneTree

## 无头检查院内移动、水轮启停与换景。出图只通过隔离桌面启动。
const Study = preload("res://mill_3d/study.gd")
const OUT := "res://builds/立体小镇/"
const DT := 1./60.
var stage := Study.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)


func _run() -> void:
	root.add_child(stage)
	await process_frame
	stage.clean(true)
	var render := DisplayServer.get_name()!="headless"
	if render:
		var result := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
		_expect(result==OK,"无法创建立体小镇截图目录")
		await _shot("水磨坊")
		stage.pose(57,22,7.8,Vector3(8.03,1.46,2.))
		await _shot("水轮近景")
		stage.pose(65,24,16.,Vector3(1.,2.6,1.2))
		await _shot("水磨坊侧面")
		stage.set_process(false)
		stage.pose(18,24,6.1,stage.friends.leader+Vector3.UP*.82)
		stage.friends.advance(.01,Vector2.ZERO,false,deg_to_rad(18))
		await _shot("磨坊前的五小只")
		stage.friends.blend(false)
		await _shot("五小只原色")
		stage.friends.blend(true)
		stage.sunset(true)
		await _shot("五小只斜阳")
		stage.sunset(false)
		stage.set_process(true)
	_check_controls()
	_check_wheel()
	_check_yard(true)
	_press(KEY_TAB)
	_expect(not stage.mill and stage.wheel==null,"织工家没有清理上一个场景的水轮")
	_press(KEY_2)
	_expect(stage._point.y>6.,"织工家特写未对准烟囱")
	_press(KEY_1)
	stage.clean(true)
	await process_frame
	if render:
		await _shot("织工家")
		stage.pose(38,29,6.2,Vector3(2.82,7.,-.61))
		await _shot("烟囱细节")
		stage.pose(-28,24,14.,Vector3(0,3.8,1))
		await _shot("织工家侧面")
	_check_yard(false)
	stage.show_house(true)
	stage.clean(true)
	_expect(stage.friends.leader.is_equal_approx(Vector3(.8,0.,7.3)),"返回磨坊后领队未回到院内")
	if render:
		# 锁住行走的采样时刻，仍让五个透明画布正常完成绘制。
		stage.set_process(false)
		for i in 22:
			stage.friends.advance(DT,Vector2.DOWN,false,0.)
		stage.pose(0,16,5.73,stage.friends.leader+Vector3.UP*.81)
		await _shot("五小只走路")
		if OS.get_environment("NOBI_3D_CLIP")=="1": await _film()
	print("MILL_3D ", "FAIL" if failures else "PASS")
	quit(int(failures>0))


func _press(key:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	stage._input(event)


func _check_controls() -> void:
	_press(KEY_1)
	var full:=stage.view.size
	var start:=stage.friends.leader
	_expect(stage.view.projection==Camera3D.PROJECTION_ORTHOGONAL,"相机需要正交投影")
	_press(KEY_2)
	_expect(stage.view.size<full and stage._point.x>7.25,"未切到水轮")
	_press(KEY_3)
	_expect(stage._follow,"跟随机位没有启用")
	_press(KEY_ESCAPE)
	_expect(not stage._follow and is_equal_approx(stage.view.size,full),"退镜没有回到全景")
	_press(KEY_L)
	_expect(stage._dusk and stage._sun.position.x<0.,"斜阳方向异常")
	_press(KEY_F)
	_expect(not stage.friends.lit and not stage.friends._silhouettes[0].visible,"原画对照仍投影")
	_press(KEY_L)
	_press(KEY_F)
	_expect(stage.friends.lit and not stage._dusk and stage.friends.leader==start,"试光后没有恢复")
	_press(KEY_SPACE)
	_expect(not stage.drive_on,"停轮按键失效")
	_press(KEY_SPACE)
	_expect(stage.drive_on,"开轮按键失效")


func _check_wheel() -> void:
	var full: float = stage.wheel.speed
	_expect(full>0.,"磨坊开场时水轮没有转动")
	stage.drive_on = false
	stage.wheel.advance(DT,stage.drive_on)
	_expect(stage.wheel.speed>0. and stage.wheel.speed<full,"关闸时水轮应减速")
	for i in 180:
		stage.wheel.advance(DT,stage.drive_on)
	_expect(is_zero_approx(stage.wheel.speed),"关闸三秒后水轮仍未停稳")
	stage.drive_on = true
	stage.wheel.advance(DT,stage.drive_on)
	_expect(stage.wheel.speed>0. and stage.wheel.speed<full,"开闸时水轮应逐渐起转")
	for i in 120:
		stage.wheel.advance(DT,stage.drive_on)
	_expect(is_equal_approx(stage.wheel.speed,full),"重新开闸后转速没有恢复")


func _check_yard(mill: bool) -> void:
	var title := "磨坊" if mill else "织工家"
	var start: Vector3 = stage.friends.leader
	_expect(start.is_equal_approx(Vector3(.8,0.,7.3 if mill else 6.)),title+" 开场站位不符")
	for i in 12:
		stage.friends.advance(DT,Vector2.RIGHT,false,PI*.5)
	var walk: Vector3 = stage.friends.leader-start
	_expect(walk.x>0 and is_zero_approx(walk.z),title+" 相机旋转后世界坐标移动方向出错")
	for i in 12:
		stage.friends.advance(DT,Vector2.RIGHT,true,PI*.5)
	var run: Vector3 = stage.friends.leader-start-walk
	_expect(run.x>walk.x,title+" 跑步没有加快")
	var corner := Vector3(6.6,0.,10.6) if mill else Vector3(6.,0.,9.)
	for i in 80:
		stage.friends.advance(.05,Vector2.ONE.normalized(),true,0.)
	_expect(stage.friends.leader.is_equal_approx(corner),title+" 东南院界不符")
	for i in 16:
		stage.friends.advance(.05,Vector2.ZERO,false,0.)
	_expect(stage.friends.leader.is_equal_approx(corner),title+" 停步后领队发生漂移")
	corner = Vector3(-8.,0.,6.3) if mill else Vector3(-6.,0.,4.9)
	for i in 120:
		stage.friends.advance(.05,-Vector2.ONE.normalized(),true,0.)
	_expect(stage.friends.leader.is_equal_approx(corner),title+" 西北院界不符")


func _shot(label: String) -> void:
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image==null or image.is_empty():
		_expect(false,label+" 未取得渲染结果")
		return
	_expect(image.save_png(OUT+label+".png")==OK,"截图保存失败 "+label)


# 需要重录时，只在隔离渲染脚本调用前设置 NOBI_3D_CLIP=1。相机和步态用同一采样时钟。
func _film() -> void:
	var path:=OUT+"动作/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	stage.show_house(true)
	stage.sunset(true)
	var fps:=24
	for i in range(12*fps):
		var t:=i/float(fps)
		var step:=Vector2.ZERO
		var yaw:=0.
		if t<4.:
			yaw=17.-14.*smoothstep(0.,3.85,t)
			if t>=.6 and t<1.99: step=Vector2.DOWN
			stage.pose(yaw,23.,6.25,stage.friends.leader+Vector3.UP*.75)
		elif t<7.:
			if i==4*fps:
				stage.sunset(false)
				stage.friends.build(true)
			yaw=14.+32.*smoothstep(3.78,7.2,t)
			stage.pose(yaw,28.,16.75,Vector3(1.,3.42,1.))
		elif t<9.5:
			yaw=51.+17.*smoothstep(6.7,9.85,t)
			stage.pose(yaw,23.,7.3,Vector3(8.03,1.46,2.))
		else:
			if i==int(9.5*fps): stage.show_house(false)
			yaw=-19.+46.*smoothstep(9.24,12.24,t)
			stage.pose(yaw,27.,14.1,Vector3(0,3.58,.77))
		stage.friends.advance(1./fps,step,false,deg_to_rad(yaw))
		if stage.wheel: stage.wheel.advance(1./fps,true)
		await process_frame
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		_expect(img.save_png(path+"%03d.png"%i)==OK,"写入预览帧失败")
