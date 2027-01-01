extends "res://tests/snow_film_walk.gd"
## 保留 115 次点按、三段实走和所有原有断言。补测靠枕轮廓、原座与散场信号。
var closes:=0
var opened:=0
var nap_pose:Transform3D
var pillow_views:=0

func _prepare()->bool:
	if not await super._prepare():return false
	film.closed.connect(func():closes+=1)
	return true

func _open(spot:String)->bool:
	if not await super._open(spot):return false
	if spot==Film.PAGE:
		opened+=1
		check(closes==opened-1,"上一场只关闭一次")
	return true

func _cleared(tag:String)->bool:
	if not super._cleared(tag):return false
	var expected:=opened-int(film.step!=Film.Step.CLOSED)
	return check(game.lounge.film_menu.pillow==null and game.get_node_or_null("Rooms/Lounge/FilmPillow")==null
		and closes==expected,tag+" 靠枕撤走，电视仍打开时不归还，离场只归还一次",[opened,closes])

func _care(stage:int,capture:=false,tucked:=false)->bool:
	if not await super._care(stage,capture,tucked):return false
	var menu=game.lounge.film_menu
	var pillow:Node3D=menu.pillow
	var mate:Node3D=game.art.models[film.viewers[1]]
	var lead:Node3D=game.art.models[film.viewers[0]]
	var side:=signf(mate.position.x-lead.position.x)
	var cam:Camera3D=game.camera
	var area:=root.get_visible_rect()
	area.end.x=canvas_rect(ui.panel).position.x
	if not check(is_instance_valid(pillow) and pillow.is_visible_in_tree() and pillow.get_child_count()==11,
			"完整软枕在场"):return false
	var bounds:=Rect2(cam.unproject_position(pillow.global_position),Vector2.ZERO)
	var face:MeshInstance3D=pillow.get_node("Part03")
	for part:MeshInstance3D in pillow.get_children():
		for vertex in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			bounds=bounds.expand(cam.unproject_position(part.to_global(vertex)))
	var origin:=face.to_global(Vector3(0,0,.5))
	var hit:Dictionary=game.contact.pick(game,cam.unproject_position(origin))
	var arm:=cam.project_ray_origin(cam.unproject_position(origin))-origin
	var ink:Color=face.material_override.albedo_color
	print("PILLOW state=",stage," tucked=",tucked," pos=",pillow.global_position," bounds=",bounds," hit=",hit," ink=",ink)
	if not check(area.grow(-4.).encloses(bounds) and bounds.size.y>area.size.y*.10 and bounds.size.x>area.size.y*.15
			and bounds.size.y>bounds.size.x*.5 and ink.r>.9 and ink.g>.9 and ink.b>.85,"白枕边缘、厚度及留白",bounds):return false
	if not check((pillow.global_position.x-mate.global_position.x)*side>.2 and hit.get("depth",INF)>=arm.length()
			and game.boom.available(game.boom.grids.home1,origin,arm)>=arm.length()-.01,"外侧枕面无遮挡",hit):return false
	if stage==Film.Step.NAP:nap_pose=pillow.global_transform
	else:check(nap_pose.is_equal_approx(pillow.global_transform),"盖腿和醒来时软枕保持原位")
	pillow_views+=1
	return true

func _exercise()->bool:
	if not await super._exercise():return false
	print("FILM_OWNERSHIP opened=",opened," closed=",closes," pillow_views=",pillow_views)
	return check(opened==closes and pillow_views>=3,"所有入口各自归还，覆盖三态")


# --film-rest 在独立用户目录复跑两种座序、动效开关和半途离座。
# 原电影全程仍走父类的入口，保留原镜头、实走和触点计数。
func run() -> void:
	if "--film-rest" not in OS.get_cmdline_user_args():
		await super.run()
		return
	var complete := await _rest_matrix()
	check(complete and opened == 8 and closes == 8, "双向借座各四场且每场只释放一次")
	await end_home()
	print("FILM_REST checks=", checks, " failures=", failed, " opened=", opened, " closed=", closes)
	quit(int(failed > 0))


func settle(count := 3) -> void:
	await super.settle(count)
	if "--film-rest" in OS.get_cmdline_user_args() and is_instance_valid(ui) and ui.page_motion and ui.page_motion.is_running():
		await ui.page_motion.finished


func _rest_matrix() -> bool:
	if not await _prepare() or not await _walk(Vector2(3.76, 11.47), Film.PAGE): return false
	for slot in [0, 1]:
		for quiet in [false, true]:
			for interrupt in [false, true]:
				if not await _rest_trial(slot, quiet, interrupt): return false
	return true


func _rest_trial(slot: int, quiet: bool, interrupt: bool) -> bool:
	var room = sim.days.furniture
	ui.motion_off = quiet
	var bag: Dictionary = sim.bag.dump()
	var diary := _lines().duplicate(true)
	# 两人先用普通家居任务实走入座，再从电视借座。中断时只撤伙伴的那一份。
	room._queue(sim, 0, 1 - slot)
	room._queue(sim, 1, slot)
	for tick in 240:
		_advance()
		if room.seated(sim, 1) == slot and room.seated(sim, 0) == 1 - slot: break
	_advance(12)
	if not check(room.seated(sim, 1) == slot and room.seated(sim, 0) == 1 - slot, "实走到指定原座"): return false
	var seat_view := _view()
	var original: Dictionary = sim.people[0].tasks[0]
	var partner: Dictionary = sim.people[1].tasks[0]
	if not await _open(Film.PAGE) or not await tap_prefix("选片") or not await tap_prefix(sim.HEROES[1]): return false
	if not await tap_exact("一起入座"): return false
	_advance(14)
	await settle(4)
	if not check(film.step == Film.Step.PICK and is_same(sim.people[0].tasks[0], original)
			and is_same(sim.people[1].tasks[0], partner), "保留两份借座任务"): return false
	if not await tap_prefix("先不吃") or not await tap_exact("看看锅里"): return false
	var model: Node3D = game.art.models[1]
	var outer: Node3D = model.parts.left_hand if slot == 0 else model.parts.right_hand
	var inner: Node3D = model.parts.right_hand if slot == 0 else model.parts.left_hand
	# 逐帧复核实际关节，内爪保留普通坐姿呼吸，外爪安放后只等醒来。
	var fixed := Vector3.INF
	var low := INF
	var high := -INF
	for tick in 20:
		_advance()
		var ordinary: float = model.BASE.left_hand.y + 8. + (0. if quiet else sin(1.7 * sim.time + 1.))
		if not check(is_equal_approx(inner.position.y, ordinary) and model.ink.cel == "sleep", "内爪保留同帧坐姿"): return false
		low = minf(low, inner.position.y)
		high = maxf(high, inner.position.y)
		var expected := lerpf(ordinary, model.BASE.left_hand.y + 8., smoothstep(0., .35, (tick + 1) * .05))
		if not check(is_equal_approx(outer.position.y, expected), "外爪从当前呼吸平滑落稳"): return false
		if tick == 7: fixed = outer.global_position
		if tick >= 7 and not check(outer.global_position.is_equal_approx(fixed), "打盹外爪已靠稳"): return false
	if not check(is_equal_approx(high, low) if quiet else high - low > .2, "动效开关只影响自由呼吸"): return false
	if interrupt:
		sim.clear(1)
	else:
		if not await _care(Film.Step.NAP) or not check(nap_hand.is_equal_approx(fixed), "同侧外爪保持落点"): return false
		if not await tap_exact("把毯子盖在伙伴腿上"): return false
		if not await _care(Film.Step.END, false, true): return false
		for tick in 20:
			_advance()
			if not check(outer.global_position.is_equal_approx(fixed) and model.ink.cel == "sleep",
					"盖腿至醒前外爪不漂移"): return false
		_advance(2)
		if not await _care(Film.Step.END): return false
		var awake: float = model.BASE.left_hand.y + 8. + (0. if quiet else sin(1.7 * sim.time + 1.))
		if not check(inner.position.y > model.BASE.left_hand.y + 12. and is_equal_approx(outer.position.y, awake),
				"醒来内爪搭上被角，外爪回到呼吸相位"): return false
		# 切走电视页，中止场次，不写散场记录。
		ui.show_page("")
	_advance()
	await settle(3)
	# 抽屉关闭后由下一帧刷新摇杆，机位还原另留完整的 .23 秒缓动。
	_advance()
	if not check(game.touch_walk.enabled, "抽屉退完下一帧即可走动"): return false
	_advance(6)
	if not _cleared("借座结束") or not check(game._page_clear() and game.touch_walk.enabled and _view() == seat_view
			and not game.skiing.visible and is_same(sim.people[0].tasks[0], original)
			and (sim.people[1].tasks.is_empty() if interrupt else is_same(sim.people[1].tasks[0], partner))
			and model.ink.cel == "smile" and _lines() == diary and sim.bag.dump() == bag,
			"退出恢复机位、摇杆、表情和原任务，不补账", [_view(), seat_view]): return false
	if not interrupt:
		var ordinary: float = model.BASE.left_hand.y + 8. + (0. if quiet else sin(1.7 * sim.time + 1.))
		if not check(is_equal_approx(outer.position.y, ordinary) and is_equal_approx(inner.position.y, ordinary),
				"恢复普通双爪当前相位"): return false
	print("REST_CASE slot=", slot, " quiet=", quiet, " interrupt=", interrupt, " span=", high - low)
	sim.clear(0)
	sim.clear(1)
	_advance(3)
	return true
