extends "res://tests/snow_tracks_walk.gd"
## 同一路线上保留全部原断言，补测实际来路和近距离回头的每一步。
var turn_steps:=0
var previous:=INF
var before_turn:=INF
var after_turn:=INF

func _advance(count:=1)->void:
	for i in count:
		super._advance()
		if trail==null or not trail.active() or not trail._path.is_empty() or marks!=3:continue
		var partner:Dictionary=sim.people[trail.friend]
		var from:Vector2=partner.p
		var to:Vector2=sim.actor().p
		var angle:=float(partner.face)
		if is_finite(previous):
			var delta:=absf(angle_difference(previous,angle))
			if delta>.01:
				turn_steps+=1
				if turn_steps==1:before_turn=previous
				after_turn=angle
				print("TURN distance=",from.distance_to(to)," moving=",sim.actor().moving," face=",angle," delta=",delta)
		previous=angle

func _verify()->bool:
	if not await super._verify():return false
	return check(turn_steps>=2 and absf(angle_difference(before_turn,after_turn))>1.5,
		"相认前有连续转身，不在一个更新步里翻向",turn_steps)


# --tracks-gate 单跑家门口侧方分队的真实开局。沿用全程的雪面、街区、角色和灯晕射线。
func run() -> void:
	if "--tracks-gate" not in OS.get_cmdline_user_args():
		await super.run()
		return
	check(await _gate_trial(), "门内首印与原镜头归还")
	await end_home()
	print("TRACKS_GATE checks=", checks, " failures=", failed)
	quit(int(failed > 0))


func _first_stamp(label: String, covered := false) -> bool:
	if not check(_impressions() and trail.prints[0] == Tracks.START and trail.followed == 1,
			"首印走到门内才落在原雪面"): return false
	_obstacles_in_view()
	var stamp := trail.snow.visible_landings()[0]
	var point := _snow_top(stamp.origin)
	if not check(point.is_equal_approx(Vector3(14.105, .07, 20.45)), "首印中心在第一只脚下", point): return false
	var axis := stamp.basis.x.normalized() * .161
	var cam: Camera3D = game.camera
	var width := cam.unproject_position(point - axis).distance_to(cam.unproject_position(point + axis))
	var rays := []
	for shift: float in [0., -.7, .7]:
		var target := point + axis * shift
		if not check(cam.is_position_in_frustum(target), "印心和前后缘都入镜"): return false
		rays.append(_clear_ray(target + Vector3.UP * .0005))
	print("GATE_STAMP ", label, " yaw=", game.yaw, " mate=", sim.people[1].p, " at=", point,
			" width=", width, " rays=", rays, " eye=", cam.get_camera_transform().origin)
	if covered:
		return check(not rays[0] and sim.people[1].p == Tracks.START, "落脚时同伴压住首印，入镜不算可见")
	return check(rays == [true, true, true] and width >= root.get_visible_rect().size.y * .018,
			"同伴迈开后印心和两端越过领队、门柱与灯晕", rays)


func _gate_trial() -> bool:
	if not await _prepare(): return false
	if "--gate-night" in OS.get_cmdline_user_args(): sim.minutes = 19. * 60.
	if not await _gate() or not await _sheet(): return false
	if not await tap_exact("看看编队") or not await tap_exact(sim.HEROES[1]) or not await button_at("收起"): return false
	_advance(2)
	var view := _view()
	print("GATE_MODE size=", root.size, " night=", game.night, " quiet=", ui.motion_off)
	if not check(game.night == ("--gate-night" in OS.get_cmdline_user_args()), "按指定昼夜到门口"): return false
	if not await _start(): return false
	var steps := 0
	while trail.prints.is_empty() and steps < 40:
		if not check(trail.active() and _hidden(), "沿门外实走，不提前铺印"): return false
		_advance()
		steps += 1
	if not check(trail.prints.size() == 1 and _view() == view, "未转镜的第一步"): return false
	if not _first_stamp("踩下", true): return false
	_advance(3)
	print("GATE_CLEAR steps=", steps + 3, " since_first=3")
	if not check(trail.prints.size() == 2 and _view() == view, "第二次落脚仍保留原视角参数"): return false
	if not _first_stamp("迈开"): return false
	_advance(12)
	if not _first_stamp("默认"): return false
	for angle: float in [-.52, -1.25, -1.45, -.85, .52, .85, 1.10, 1.25, 1.45, 1.30, 1.55, 1.70]:
		if not await _camera(angle, -196. if angle == 1.70 else 0.) or not _first_stamp("转镜"): return false
	if not await _pinch(true, 184) or not _first_stamp("拉近") or not await _pinch(false, 184): return false
	if not await _camera(0., 196.): return false
	var manual := _view()
	if not await _walk(Tracks.FORK, "过门") or not check(_view() == manual and game.camera.position.is_equal_approx(
			game.boom.origin + game.boom.last_arm), "走出门道立即归还实际机位"): return false
	if not await _sheet() or not await tap_exact("结束寻找"): return false
	_advance(3)
	return check(_hidden() and not trail.active() and game.touch_walk.enabled and _view() == manual
			and sim.teams == GROUPS and _lines().is_empty() and sim.days.photos.is_empty(), "退场可接管且不结算")
