extends SceneTree

## 无窗口开发自测。使用河道实景注册的障碍与五人队伍，不推进剧情。
const Riverside = preload("res://old_boat/riverside.gd")
const Driver = preload("res://tests/old_boat_driver.gd")
const Paths = Riverside.Paths
const STEP := 1.0 / 30.0
const LANDING := Paths.LANDING
const DOOR := Paths.BOAT+Vector2(-55,28)
const LEAVE := Paths.BOAT+Vector2(-212,36)
var world := Riverside.new()
var paths := world.paths
var party := world.party
var driver := Driver.new(party)
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 12:
			push_error(message)


func _run() -> void:
	root.add_child(world)
	await process_frame
	check(party.actors.size() == 5, "五位伙伴都在场")
	_check_feet("起点")
	_check_skiff(false)
	_check_directions()
	_check_boundaries()
	_check_camera()
	# 从岸边切到完整甲板，绕过篷布，再分别从北岸、南岸和西路往返。
	_board(true)
	_check_deck()
	_walk("门前甲板", world.BOAT)
	_walk("船板缝", world.GAP)
	_board(false)
	_walk("柳树前", world.WILLOW + Vector2(0, 60))
	_walk("磨坊前", world.MILL + Vector2(160, 72))
	_walk("野餐布", world.BLANKET)
	_walk("木料箱前", world.BASKET + Vector2(0, 60))
	_board(true,false)
	_walk("门前甲板", world.BOAT, false)
	_board(false,false)
	_walk("钓鱼凳前", world.PIER + Vector2(0, 50))
	_walk("材料包前", world.KIT + Vector2(0, 56))
	_walk("路标前", world.SIGN + Vector2(0, 60))
	_check_doors()
	_check_districts()
	world.free()
	print("Old boat paths: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_feet(where: String) -> void:
	for actor in party.actors:
		var p := actor.position
		# 独立核对实际脚底所在的场景，不能把水中的小船当成河岸图的陆地。
		var valid := p.is_finite() and paths.allows(p)
		if party.indoor:
			valid = valid and party.aboard and Paths.FLOOR.has_point(p-Paths.ROOM)
		elif party.aboard:
			var local := p-Paths.BOAT
			valid = valid and (Rect2(-244,-44,424,126).has_point(local) or Rect2(176,-6,56,46).has_point(local))
		else:
			var bank := p.x <= Paths.Bank.bank_x(p.y) or p.x >= Paths.Bank.east_x(p.y)
			valid = valid and p.x < Paths.ROOM.x and (bank or Paths.NORTH.has_point(p) or Paths.SOUTH.has_point(p)) \
				and ((p-Paths.Bank.LAKE)/Paths.Bank.RADII).length_squared() >= 1
		check(valid, "%s · %s 脚底越界 %s" % [where, actor.hero, p] if not valid else "")


func _check_directions() -> void:
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT,
			Vector2(-1,-1), Vector2(-1,1), Vector2(1,-1), Vector2(1,1)]:
		var start := party.leader.position
		party.advance(direction, STEP, false)
		var offset := party.leader.position - start
		check(party.walking and offset.normalized().dot(direction.normalized()) > 0.999,
			"按键移动方向 %s" % direction)
		_check_feet("按键移动")
		party.advance(-direction, STEP, false)
		check(party.leader.position.distance_to(start) < 0.01, "反向步行返回原处")
	var origin := party.leader.position
	for i in 12: party.advance(Vector2.ZERO, STEP, true)
	check(party.leader.position == origin and not party.walking, "只按加速键不会自行前进")
	party.advance(Vector2.RIGHT, STEP, true)
	var run := origin.distance_to(party.leader.position)
	var stop := party.leader.position
	party.advance(Vector2.ZERO, STEP, false)
	check(party.leader.position == stop and not party.walking, "松开方向键立即停步")
	party.advance(Vector2.LEFT, STEP, false)
	check(party.leader.position.x > origin.x and run > 0.0, "同一时长跑步快于步行")


func _check_boundaries() -> void:
	check(not party.aboard and not paths.aboard and paths.allows(LANDING),"岸边可到达上船处")
	for water in [Vector2(1690,1062),Vector2(1756,1067),Paths.RIVER_SKIFF,LEAVE,DOOR,world.GAP]:
		check(not paths.allows(water) and not paths.clear_line(LANDING,water),"小船周围是水面 %s" % water)
		check(driver.route(LANDING,water).is_empty(),"不能从岸上直接走到 %s" % water)
	check(paths.slide(LANDING,Vector2(690,0)).x < 1680,"岸边不能一步跨水登船")
	check(not paths.allows(world.WILLOW) and not paths.allows(world.BASKET), "树根和木料箱占地")
	for i in 25:
		party.advance(Vector2.RIGHT, STEP, true)
		_check_feet("朝小船持续跑动")
	check(party.leader.position.x >= LANDING.x and party.leader.position.x < 1680 and not party.walking,
		"跑到岸边会停步，不自动上船")
	check(not party.aboard and not paths.aboard,"跑到岸边仍在河岸场景")
	check(not paths.allows(Vector2(2550,1500)), "远处水面不能落脚")
	check(paths.allows(world.BASKET+Vector2(0,47)), "能走到木料箱旁边")
	for bridge in [Paths.NORTH,Paths.SOUTH]:
		var center: Vector2 = bridge.get_center()
		check(paths.allows(center), "桥中央可以通行")
		for side in [Vector2.UP,Vector2.DOWN]:
			var edge: Vector2 = side*(bridge.size.y/2+45)
			check(not paths.allows(center+edge) and not paths.clear_line(center,center+edge),
				"桥两侧不能走到水上")
			check(driver.route(party.START,center+edge).is_empty(), "桥边的河水不是落脚点")
			check(bridge.has_point(paths.slide(center,edge)), "越过栏杆时在桥面停住")
	var lake := Paths.Bank.LAKE
	check(not paths.allows(lake) and driver.route(party.START,lake).is_empty(), "不能穿进湖心")
	for direction in [Vector2.RIGHT,Vector2.DOWN]:
		var radius: Vector2 = direction*(Paths.Bank.RADII+Vector2(68,68))
		check(not paths.clear_line(lake-radius,lake+radius), "不能横穿湖面")
		var shallows: Vector2 = direction*(Paths.Bank.RADII-Vector2(20,20))
		check(not paths.allows(lake+shallows), "湖边浅水不能落脚")
	check(not paths.clear_line(Vector2(1690,1790),Vector2(2810,2110)), "两座桥之间不能直接涉水")
	for point in [Vector2(Paths.ORIGIN.x-1,800),Vector2(Paths.Bank.END.x+1,800),
			Vector2(100,Paths.ORIGIN.y-1),Vector2(100,Paths.Bank.END.y+1)]:
		check(not paths.allows(point), "外景边界不可越过 %s" % point)


func _board(on: bool,running := true) -> void:
	var label := "上船" if on else "下船"
	_walk("岸边登船处" if on else "船尾下船处",LANDING if on else LEAVE,running)
	check(not party.indoor and party.aboard != on and paths.aboard != on,label+"前仍在原场景")
	check(driver.begin(party.START if on else DOOR),label+"前有可行走的路线")
	world.board(on)
	check(party.aboard == on and paths.aboard == on and not party.indoor,label+"后切换行走区域")
	check(not party.walking and driver.heading(false) == Vector2.ZERO,label+"后没有残留输入")
	_check_skiff(on)
	_check_feet(label)
	_check_clear(label)
	_check_spacing(label)
	check(paths.allows(LANDING) != on and paths.allows(LEAVE) == on,label+"后两处落脚点互斥")
	check(driver.route(LANDING,LEAVE).is_empty() and driver.route(LEAVE,LANDING).is_empty(),
		"河岸和甲板没有跨场景的步行路线")


func _check_skiff(full: bool) -> void:
	var hull := world.cover.transform
	check(hull.is_equal_approx(world.motion.hull),"水面涟漪避让当前大小的船身")
	if not full:
		check(hull.origin.is_equal_approx(Paths.RIVER_SKIFF) and hull.get_scale().is_equal_approx(Paths.RIVER_SCALE),
			"河岸只显示靠岸的小船")
		check(hull.x.length()<0.6 and hull.y.length()<0.6,"岸边小船比甲板近景小")
		return
	check(hull.origin.is_equal_approx(Paths.BOAT) and hull.get_scale().is_equal_approx(Vector2.ONE),
		"登船后恢复完整甲板")
	var screen := Rect2(Vector2.ZERO,world.VIEW)
	for point in [Vector2(-300,0),Vector2(300,0),Vector2(-169,-249),Vector2(0,160)]:
		check(screen.has_point(world.cover.to_global(point)),"上船第一眼能看清船首、船尾与篷顶 %s" % point)


func _check_deck() -> void:
	for p in [party.START,Paths.NORTH.get_center(),Paths.SOUTH.get_center(),world.BOAT+Vector2(-55,-32),
			world.BOAT+Vector2(-248,36),world.BOAT+Vector2(241,6),world.BOAT+Vector2(0,86)]:
		check(not paths.allows(p) and driver.route(LEAVE,p).is_empty(),"完整甲板不能走到 %s" % p)
	_walk("船尾边缘",LEAVE,false)
	for i in 12:
		party.advance(Vector2.LEFT,STEP,true)
		_check_feet("向岸边跑到船尾")
	check(not party.walking and party.aboard and paths.aboard,"跑到船尾停步，不能自动回岸")
	check(party.leader.position.x < LEAVE.x and party.leader.position.x >= world.BOAT.x-244,
		"船尾可以走近，不能踏进水面")


func _check_districts() -> void:
	# 从湖的东北侧进松林，沿西岸往南，再从东侧绕回旧河道。
	_walk("松林营地",Vector2(-1730,640),false)
	_walk("泉眼",Vector2(-2070,1590))
	_check_camera()
	_walk("观星台",Vector2(-1400,2410))
	_walk("老柳树",world.WILLOW+Vector2(0,60))
	_walk("经北桥到春饼铺",Vector2(3390,680),false,Paths.NORTH,true)
	_walk("风铃架",Vector2(4680,630),true,Rect2(),true)
	_check_camera()
	_walk("苹果园",Vector2(4680,2120))
	for actor in party.actors:
		var delta: Vector2 = actor.position-world.sites.orchard.position
		check(delta.y >= 0 or absf(delta.x) >= 225,"%s 停在苹果树后" % actor.hero)
	_walk("木刻摊",Vector2(3310,1740))
	_walk("东岸浅滩",Vector2(2810,2110))
	_walk("经南桥到水闸",Vector2(1640,2040),false,Paths.SOUTH)
	_walk("芦苇丛浅滩",Vector2(1660,2530))
	_walk("从芦苇丛跑过南桥",Vector2(2810,2110),true,Paths.SOUTH)
	_walk("从东岸跑回芦苇丛",Vector2(1660,2530),true,Paths.SOUTH)
	_walk("芦苇湾",Vector2(1725,2750))
	_walk("上游浅滩",Vector2(1690,1790))
	_walk("绕行后回到起点",party.START)


func _walk(label: String, goal: Vector2, running := true, bridge := Rect2(), check_settling := false) -> void:
	check(driver.begin(goal), "可用方向输入抵达" + label)
	var on_bridge := {}
	for tick in 1800:
		var direction := driver.heading(running)
		if direction == Vector2.ZERO: break
		party.advance(direction, driver.delta, running)
		_check_feet(label)
		if bridge.has_area():
			for actor in party.actors:
				if bridge.has_point(actor.position) and absf(actor.position.x-bridge.get_center().x) < 8:
					on_bridge[actor.hero] = true
	if bridge.has_area():
		check(on_bridge.size()==5, "%s · 五人都应经过桥中央，实际经过 %s" % [label,on_bridge.keys()])
	check(party.leader.position.distance_to(goal) < 2,
		"%s 未抵达，目标 %s，停在 %s" % [label, goal, party.leader.position])
	for i in 45:
		party.advance(Vector2.ZERO, STEP, false)
		if check_settling:
			# 沿路直行到春饼铺和风铃架，后排从排队到站定都应保持间隔。
			_check_spacing("%s 停靠第 %d 帧" % [label,i])
		_check_feet(label + " 停靠")
	check(not party.walking, "到达后停止行走 " + label)
	_check_clear(label)
	_check_spacing(label + " 停步后")
	var factor := party.CABIN_FACTOR if party.indoor else 1.0
	for i in range(1,party.actors.size()):
		var actor := party.actors[i]
		check(actor.position.distance_to(party.leader.position) <= (party.SPACE[-1] + 100) * factor,
			"%s 到达后 %s 未跟上队伍，停在 %s" % [label, actor.hero, actor.position])


func _check_spacing(label: String) -> void:
	var factor := party.CABIN_FACTOR if party.indoor else 1.0
	for i in range(1,party.actors.size()):
		var actor := party.actors[i]
		for j in range(1,i):
			var other := party.actors[j]
			check(actor.position.distance_to(other.position) >= 45 * factor,
				"%s %s 与 %s 重叠" % [label, actor.hero, other.hero])


func _check_clear(where: String) -> void:
	var factor := party.CABIN_FACTOR if party.indoor else 1.0
	for i in range(1, party.actors.size()):
		var friend := party.actors[i]
		var gap := (friend.position - party.leader.position) / factor
		check(gap.length() >= 60, "%s · %s 和 Nobi 过近 %s" % [where, friend.hero, gap])
		check(gap.y < 0 or gap.y >= 90 or absf(gap.x) >= 70,
			"%s · %s 挡住 Nobi 和提灯 %s" % [where, friend.hero, gap])


func _check_doors() -> void:
	_board(true)
	var exit_spot := world.ROOM + Vector2(283,599)
	_walk("舱门", DOOR)
	check(driver.route(DOOR, exit_spot).is_empty() and driver.route(exit_spot, DOOR).is_empty(),
		"步行不能跨越室内外")
	# 刚过门立刻往左右跑。两边都不能迎面撞上后面的伙伴。
	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		for inside in [true, false]:
			var label := ("进舱" if inside else "出舱") + ("向右" if direction.x > 0 else "向左")
			world.through_door()
			check(party.indoor == inside and party.aboard and paths.aboard and not party.walking,
				label + " 过门后仍在船上，等待方向输入")
			_check_feet(label)
			_check_clear(label)
			var start := party.leader.position
			for i in 15:
				party.advance(direction, STEP, true)
				_check_feet(label)
				_check_clear(label)
			check((party.leader.position - start).dot(direction) > 140, label + " 可以继续跑动")
			_walk("回门边", exit_spot if inside else DOOR)
	world.through_door()
	for i in 30:
		party.advance(Vector2.ZERO, STEP, false)
	_check_clear("舱内停步")
	_check_feet("舱内停步")
	var table := world.ROOM + Vector2(930,470)
	var left := world.ROOM + Vector2(708,477)
	var right := world.ROOM + Vector2(1137,480)
	check(not paths.allows(table) and not paths.clear_line(left,right), "室内不能穿桌")
	_walk("窗台前", left)
	_walk("绕过账桌看画", right, false)
	_walk("工具箱前", world.ROOM + Vector2(1324,488))
	_walk("被褥旁", world.ROOM + Vector2(1257,794))
	_walk("春饼摊前", world.KID + Vector2(57,179))
	_walk("纸船旁", world.ROOM + Vector2(371,789))
	_walk("水盆前", world.ROOM + Vector2(411,478))
	_walk("出口", exit_spot)
	world.through_door()
	_walk("出舱后去船头", world.GAP)
	_board(false)
	_walk("下船后回到起点", party.START)


func _check_camera() -> void:
	var initial := world.zoom
	for limit in [world.MIN_ZOOM, world.MAX_ZOOM]:
		world.magnify(0.001 if limit < initial else 1000.0)
		check(is_equal_approx(world.zoom_goal, limit), "缩放目标限制在允许范围")
		for i in 48:
			world.frame(STEP)
		check(absf(world.zoom - limit) < 0.001 and world.scale.is_equal_approx(Vector2.ONE * world.zoom),
			"镜头平滑到达缩放边界")
		check(Rect2(Vector2.ZERO, world.VIEW).has_point(party.leader.global_position), "缩放后领队仍在画面中")
		var corner := world.to_local(Vector2.ZERO)
		var end := world.to_local(world.VIEW)
		check(corner.x >= Paths.ORIGIN.x-0.01 and corner.y >= Paths.ORIGIN.y-0.01
			and end.x <= Paths.Bank.END.x+0.01 and end.y <= Paths.Bank.END.y+0.01, "缩放时画面不越出地图范围")
