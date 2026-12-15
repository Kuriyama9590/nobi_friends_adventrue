extends SceneTree

## 无窗口开发自测。使用河道实景注册的障碍与五人队伍，不推进剧情。
const Riverside = preload("res://old_boat/riverside.gd")
const STEP := 1.0 / 30.0
var world := Riverside.new()
var paths := world.paths
var party := world.party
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
	_check_directions()
	_check_boundaries()
	_check_camera()
	# 先从跳板中段上船绕过篷布，再分别从北岸、南岸和西路往返。
	_walk("门前甲板", world.BOAT)
	_walk("船板缝", world.GAP)
	_walk("柳树前", world.WILLOW + Vector2(0, 60))
	_walk("磨坊前", world.MILL + Vector2(160, 72))
	_walk("野餐布", world.BLANKET)
	_walk("木料箱前", world.BASKET + Vector2(0, 60))
	_walk("门前甲板", world.BOAT, false)
	_walk("钓鱼凳前", world.PIER + Vector2(0, 50))
	_walk("材料包前", world.KIT + Vector2(0, 56))
	_walk("路标前", world.SIGN + Vector2(0, 60))
	_walk("船板缝", world.GAP)
	_walk("起点", party.START)
	_check_doors()
	world.free()
	print("Old boat paths: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_feet(where: String) -> void:
	for actor in party.actors:
		var p := actor.position
		# 水面中段唯一能走的地方是跳板，另行核对，避免完全依赖导航自身的判定。
		var on_water := p.x > 1680 and p.x < 1870 and p.y > 940 and p.y < 1190
		var valid := p.is_finite() and paths.allows(p) and (not on_water or paths.PLANK.has_point(p))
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
	party.walk_to(world.BOAT)
	check(not party.route.is_empty(), "从起点可点地上船")
	party.advance(Vector2.RIGHT, STEP, true)
	var run := origin.distance_to(party.leader.position)
	check(party.route.is_empty(), "方向键接管点地路线")
	party.advance(Vector2.LEFT, STEP, false)
	check(party.leader.position.x > origin.x and run > 0.0, "同一时长跑步快于步行")


func _check_boundaries() -> void:
	var middle := paths.PLANK.get_center()
	check(paths.allows(middle), "跳板中间可以走")
	for side in [Vector2.UP, Vector2.DOWN]:
		var water: Vector2 = middle + side * 70
		check(not paths.allows(water), "跳板外侧是水面")
		check(not paths.clear_line(middle, water), "不能从跳板直接走到水上")
		var bank := Vector2(1590, water.y)
		check(paths.allows(bank) and paths.slide(bank, Vector2(400,0)).x < 1680,
			"岸边不能一步跨水登船")
	check(not paths.allows(world.BOAT + Vector2(-55,-32)), "不能从甲板穿进布墙")
	check(not paths.allows(world.WILLOW) and not paths.allows(world.BASKET), "树根和木料箱占地")
	for i in 25:
		party.advance(Vector2.RIGHT, STEP, true)
		_check_feet("跑上跳板")
	check(absf(party.leader.position.x - middle.x) < 35, "按键跑到跳板中段")
	for side in [Vector2.UP, Vector2.DOWN]:
		for i in 12:
			party.advance(side, STEP, true)
			_check_feet("尝试从跳板侧面下水")
		check(paths.PLANK.has_point(party.leader.position) and not party.walking, "跳板边缘停步")
	party.walk_to(Vector2(2550,1500))
	check(party.route.is_empty(), "远处水面没有可走路线")


func _walk(label: String, goal: Vector2, running := true) -> void:
	var from := party.leader.position
	party.walk_to(goal)
	check(paths.allows(goal) and not party.route.is_empty(), "能规划路线到" + label)
	var crossed := false
	for tick in 600:
		if party.route.is_empty():
			break
		party.advance(Vector2.ZERO, STEP, running)
		_check_feet(label)
		if absf(party.leader.position.x - paths.PLANK.get_center().x) < 7:
			crossed = true
	if (from.x < 1680 and goal.x >= 1870) or (from.x >= 1870 and goal.x < 1680):
		check(crossed, "经跳板往返" + label)
	check(party.route.is_empty() and party.leader.position.distance_to(goal) < 2,
		"%s 未抵达，目标 %s，停在 %s" % [label, goal, party.leader.position])
	for i in 45:
		party.advance(Vector2.ZERO, STEP, false)
		_check_feet(label + " 停靠")
	check(not party.walking, "到达后停止行走 " + label)
	_check_clear(label)
	var factor := party.CABIN_FACTOR if party.indoor else 1.0
	for i in range(1,party.actors.size()):
		var actor := party.actors[i]
		check(actor.position.distance_to(party.leader.position) <= (party.SPACE[-1] + 100) * factor,
			"%s 到达后 %s 未跟上队伍，停在 %s" % [label, actor.hero, actor.position])
		for j in range(1,i):
			var other := party.actors[j]
			check(actor.position.distance_to(other.position) >= 45 * factor,
				"%s 停步后 %s 与 %s 重叠" % [label, actor.hero, other.hero])


func _check_clear(where: String) -> void:
	var factor := party.CABIN_FACTOR if party.indoor else 1.0
	for i in range(1, party.actors.size()):
		var friend := party.actors[i]
		var gap := (friend.position - party.leader.position) / factor
		check(gap.length() >= 60, "%s · %s 和 Nobi 过近 %s" % [where, friend.hero, gap])
		check(gap.y < 0 or gap.y >= 90 or absf(gap.x) >= 70,
			"%s · %s 挡住 Nobi 和提灯 %s" % [where, friend.hero, gap])


func _check_doors() -> void:
	var door := world.BOAT + Vector2(-55,28)
	var exit_spot := world.ROOM + Vector2(283,599)
	_walk("舱门", door)
	check(paths.route(door, exit_spot).is_empty() and paths.route(exit_spot, door).is_empty(),
		"点地不能跨越室内外")
	# 刚过门立刻往左右跑。两边都不能迎面撞上后面的伙伴。
	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		for inside in [true, false]:
			var label := ("进舱" if inside else "出舱") + ("向右" if direction.x > 0 else "向左")
			world.through_door()
			check(party.indoor == inside and party.route.is_empty(), label + " 过门清除旧路线")
			_check_feet(label)
			_check_clear(label)
			var start := party.leader.position
			for i in 15:
				party.advance(direction, STEP, true)
				_check_feet(label)
				_check_clear(label)
			check((party.leader.position - start).dot(direction) > 140, label + " 可以继续跑动")
			_walk("回门边", exit_spot if inside else door)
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
	_walk("下船", party.START)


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
		check(corner.x >= -0.01 and corner.y >= -0.01 and end.x <= paths.SIZE.x + 0.01
			and end.y <= paths.SIZE.y + 0.01, "缩放时画面不越出地图范围")
