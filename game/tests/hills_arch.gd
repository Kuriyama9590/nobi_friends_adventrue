extends SceneTree
## 主河两座木拱桥的自测：桥面高度贴合网格、坡度与两端衔接、连续走、栏杆碰撞和桥头路口，另附航道净高。
## 只读 town 的地面、通行接口和桥网格。画面由 verify_render.ps1 的隔离桌面另拍，独立验收见 hills_riverfront。
const Arch = preload("res://mill_hills/river_arch.gd")
const Rails = preload("res://mill_hills/rail_clearance.gd")
const STEP := .095
const SLOPE := .40
const CLEAR := 2.35
const CELL := .5
const BEAM := Vector3(1.94, 2.5, 4.85) # 船宽、含水下余量的高度、船长
const KEYS := 3.5 * .05
var town = preload("res://mill_hills/hills.tscn").instantiate()
var failed := 0
var untested: Array[String] = []
var faces: Array[PackedVector3Array] = []
var cells: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	if ok: return
	push_error(what)
	failed += 1

func _at(b: Dictionary, s: float, t: float) -> Vector2:
	return b.o + b.d * s + b.n * t

func _y(p: Vector2) -> float:
	return float(town.ground_y(p))

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	town.hud.visible = false
	var spans: Array = Arch._spans(town)
	check(spans.size() == 2, "主河桥应识别两座，实际 %d" % spans.size())
	check(town.find_children("RiverArch_*", "MeshInstance3D", false, false).size() == 2, "每座桥应合批成一个网格")
	_paint(spans)
	for b in spans:
		_load(b)
		var label: String = str(b.o)
		print("ARCH | %s 桥长 %.1f 米、桥板宽 %.2f 米，拱顶高出水面 %.2f 米，拱脚 %s" % [label, float(b.length), (float(b.row1) - float(b.row0) + 1.) / float(town.res), float(b.rise), str(b.feet)])
		_height(b)
		_joint(b)
		_walking(b)
		_passage(b)
		_rail_mesh(b)
		_clearance(b)
		_sail(b)
	for note in untested: print("UNTESTED | " + note)
	print("ARCH failures=%d" % failed)
	quit(1 if failed else 0)

# 通行掩码原样，渲染副本把桥板下的水面和岸带接回两侧。
func _paint(spans: Array) -> void:
	var copy: PackedByteArray = Arch.paint(town, town._surface)
	var res: int = town.res
	var nx: int = town.width * res
	for b in spans:
		var raw := 0
		var water := 0
		for row in range(int(b.row0), int(b.row1) + 1):
			for col in range(int(b.col0), int(b.col1) + 1):
				if town._surface[row * nx + col] == 200: raw += 1
				if copy[row * nx + col] == 150: water += 1
		var all := (int(b.row1) - int(b.row0) + 1) * (int(b.col1) - int(b.col0) + 1)
		check(raw == all, "通行掩码在桥板上有改动 %s：%d/%d" % [str(b.o), raw, all])
		check(water * 4 > all, "桥下没有还原水面 %s：%d/%d" % [str(b.o), water, all])
		var lane := floori(b.o.y * res) * nx + floori((b.o.x + b.channel) * res)
		check(copy[lane] == 150, "航道中心的地面应画成水 %s，实际 %d" % [str(b.o), copy[lane]])
		check(copy[floori(b.o.y * res) * nx + int(b.col0)] == 200, "桥头一端仍应是木板 %s" % str(b.o))
		check(absf((float(b.row1) - float(b.row0) + 1.) / float(res) - float(b.half) * 2.) < .1, "桥板宽度与图纸不符 %s" % str(b.o))
	var zones = town.landscape.get_shader_parameter("zones")
	if zones is Texture2D and zones.get_image() != null:
		var image: Image = zones.get_image()
		for b in spans:
			var at := Vector2i(floori((b.o.x + b.channel) * res), floori(b.o.y * res))
			check(absf(image.get_pixelv(at).r * 255. - 150.) < 1., "地面着色图在航道中心不是水 %s" % str(b.o))
	else:
		untested.append("无头后端读不回 zones 着色图，水面着色待隔离画面确认")

func _load(b: Dictionary) -> void:
	var node: MeshInstance3D = town.get_node_or_null("RiverArch_%d" % int(b.index))
	check(node != null, "桥 %s 没有生成网格" % str(b.o))
	if node == null:
		faces.append(PackedVector3Array())
		cells.append({})
		return
	var all: PackedVector3Array = node.mesh.get_faces()
	check(all.size() > 6000, "桥 %s 的网格过小：%d 个顶点" % [str(b.o), all.size()])
	var arrays: Array = node.mesh.surface_get_arrays(0)
	var size: int = arrays[Mesh.ARRAY_VERTEX].size()
	check(arrays[Mesh.ARRAY_NORMAL].size() == size and arrays[Mesh.ARRAY_COLOR].size() == size and arrays[Mesh.ARRAY_TEX_UV].size() == size, "桥 %s 的网格属性不齐" % str(b.o))
	check(absf((node.global_transform * node.get_aabb()).size.z - float(b.reach) * 2.) < .1, "桥面板外挑宽度不对 %s" % str(b.o))
	var grid := {}
	for i in range(0, all.size(), 3):
		var a := all[i]
		var v := all[i + 1]
		var c := all[i + 2]
		for gx in range(floori(minf(a.x, minf(v.x, c.x)) / CELL), floori(maxf(a.x, maxf(v.x, c.x)) / CELL) + 1):
			for gz in range(floori(minf(a.z, minf(v.z, c.z)) / CELL), floori(maxf(a.z, maxf(v.z, c.z)) / CELL) + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key): grid[key] = PackedInt32Array()
				grid[key].append(i)
	faces.append(all)
	cells.append(grid)

# 桥面高度逐点对上网格的最高面，含栏杆立足的外挑板。板缝处顺桥错开两格再取板面。
func _height(b: Dictionary) -> void:
	var worst := 0.
	for i in 9:
		var s: float = b.length * (i + .5) / 9.
		for t: float in [0., .6, -.6, 1.6, -1.6, float(b.reach) - .02, .02 - float(b.reach)]:
			var top := -INF
			for shift: float in [-.04, 0., .04]:
				top = maxf(top, _column(b, _at(b, s + shift, t)).y)
			if top == -INF:
				check(false, "桥面没有网格 %s" % str(_at(b, s, t)))
				continue
			worst = maxf(worst, absf(top - _y(_at(b, s, t))))
	check(worst < .015, "桥面高度与网格不贴合 %s：偏差 %.3f 米" % [str(b.o), worst])
	var crest := _at(b, b.length * .5, 0.)
	check(bool(town.walkable(crest)) and _y(crest) - float(town._bed(crest)) > 2.5, "拱顶应可站且高出水面 %s" % str(b.o))

# 坡度连续，两端逐点落回原地面，只多出一层板厚。
func _joint(b: Dictionary) -> void:
	var steepest := 0.
	var jump := 0.
	var count := roundi((float(b.length) + 2.) / .02)
	for t: float in [0., float(b.half) - .2, .2 - float(b.half)]:
		var last := INF
		for i in count + 1:
			var s := -1. + i * .02
			var y := _y(_at(b, s, t))
			if is_finite(last):
				if s > .2 and s < float(b.length) - .2: steepest = maxf(steepest, absf(y - last) / .02)
				jump = maxf(jump, absf(y - last))
			last = y
	print("ARCH | %s 桥面最大坡度 %.0f%%，桥头台阶 %.0f 厘米" % [str(b.o), steepest * 100., jump * 100.])
	check(steepest <= SLOPE, "桥面过陡 %s：%.0f%%" % [str(b.o), steepest * 100.])
	check(jump <= SLOPE * .02 + Arch.LIP, "桥面高度有跳变 %s：%.3f 米" % [str(b.o), jump])
	var worst := 0.
	var where := Vector2.ZERO
	for s: float in [.01, float(b.length) - .01]:
		for i in 21:
			var t := lerpf(-float(b.reach), float(b.reach), i / 20.)
			var gap: float = absf(_y(_at(b, s, t)) - float(town._bed(_at(b, s, t))) - Arch.LIP)
			if gap > worst:
				worst = gap
				where = _at(b, s, t)
	check(worst < .005, "桥端没有落在原路面上 %s：偏差 %.3f 米，位置 %s" % [str(b.o), worst, str(where)])
	for p: Vector2 in [_at(b, -.2, 0.), _at(b, float(b.length) + .2, 0.), _at(b, float(b.length) * .5, float(b.reach) + .1), _at(b, float(b.length) * .5, -.1 - float(b.reach))]:
		check(is_equal_approx(_y(p), float(town._bed(p))), "桥外地面被垫高 %s" % str(p))

func _walking(b: Dictionary) -> void:
	for t: float in [0., float(b.half) - .7, .7 - float(b.half)]:
		for west: bool in [true, false]:
			var result := _trace(b, t, west)
			var way := "西→东" if west else "东→西"
			check(result.stuck == 0 and result.gap < 1e-4, "桥面走不通 %s 横向 %.1f %s：卡 %d 次，差 %.3f 米" % [str(b.o), t, way, result.stuck, result.gap])
			check(result.steepest <= SLOPE, "实走坡度过大 %s 横向 %.1f %s：%.0f%%" % [str(b.o), t, way, result.steepest * 100.])
	for west: bool in [true, false]:
		_keys(b, west)

func _trace(b: Dictionary, t: float, west: bool) -> Dictionary:
	var from := _at(b, 1.5 if west else float(b.length) - 1.5, t)
	var goal := _at(b, float(b.length) - 1.5 if west else 1.5, t)
	var p := from
	var dir := from.direction_to(goal)
	var stuck := 0
	var steepest := 0.
	var last := _y(p)
	while p.distance_to(goal) > 1e-6:
		var step := minf(STEP, p.distance_to(goal))
		var q: Vector2 = town.move_step(p, dir * step)
		if q.distance_to(p) < step - 1e-4 or q==p:
			stuck+=1
			break
		p = q
		var y := _y(p)
		steepest = maxf(steepest, absf(y - last) / step)
		last = y
	return {"stuck": stuck, "gap": p.distance_to(goal), "steepest": steepest}

# 从桥头外的路面上桥，用和试玩相同的按键走完整座桥，五只都要跟到对岸。
func _keys(b: Dictionary, west: bool) -> void:
	var from := _outside(b, 0. if west else float(b.length), 2.5)
	var goal := _outside(b, float(b.length) if west else 0., 2.5)
	var way := "西→东" if west else "东→西"
	Input.use_accumulated_input = false
	town.reset_at(from)
	var dir: Vector2 = from.direction_to(goal)
	town.yaw = atan2(-dir.x, -dir.y)
	var down := InputEventKey.new()
	down.keycode = KEY_W
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	for j in roundi(from.distance_to(goal) / KEYS):
		town._process(.05)
	var up := InputEventKey.new()
	up.keycode = KEY_W
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	check(town.pos.distance_to(goal) < .105, "按键过桥没走到对面 %s %s：从 %s 到 %s，停在 %s" % [str(b.o), way, str(from), str(goal), str(town.pos)])
	for foot in town.party.soles:
		var q := Vector2(foot.x, foot.z)
		check(bool(town.walkable(q)), "过桥后队伍落在不可站处 %s %s：%s" % [str(b.o), way, str(q)])

func _outside(b: Dictionary, at: float, reach: float) -> Vector2:
	var way := -1. if at == 0. else 1.
	for i in 11:
		var p := _at(b, at + way * (reach - i * .25), 0.)
		if bool(town.walkable(p)) and is_equal_approx(_y(p), float(town._bed(p))): return p
	return _at(b, at + way * reach, 0.)

# 沿 dir 连续推到走不动，返回沿 dir 走过的米数。
func _push(p: Vector2, dir: Vector2, limit: float) -> float:
	var start := p
	var left := limit
	while left > 0.:
		var q: Vector2 = town.move_step(p, dir * minf(STEP, left))
		if q.distance_to(p) < 1e-5: break
		p = q
		left -= STEP
	return (p - start).dot(dir)

# 独立检查烘焙后的实物。只测可走宽度无法发现可穿过的栏杆和隐形拦截。
func _rail_mesh(b: Dictionary) -> void:
	var raw: Array = town.layout.bridges[int(b.index)]
	for hand: float in [-1., 1.]:
		var offset: Vector2 = b.d.orthogonal() * (float(b.half) + .07) * hand
		var start: Vector2 = b.o + offset
		var spans: Array[Vector2] = []
		for lot: Dictionary in town.occluders:
			var box: AABB = lot.box
			if box.size.x < .3 or box.size.z > .6 or absf(box.get_center().z - start.y) > .02: continue
			if box.end.x < start.x or box.position.x > start.x + float(b.length): continue
			# 柱帽边长 0.217 米。按两侧柱心还原网格占据的沿桥区间。
			spans.append(Vector2(box.position.x + .1085, box.end.x - .1085) - Vector2.ONE * start.x)
		for run in Rails.spans(start, b.e + offset, raw[0], town.layout.roads):
			var target := Vector2(maxf(run.x, b.guard_0), minf(run.y, b.guard_1))
			if target.y - target.x < .3: continue
			var found := false
			for i in spans.size():
				if spans[i].distance_to(target) > .03: continue
				spans.remove_at(i)
				found = true
				break
			check(found, "缺少与碰撞对应的栏杆 %s %s，实际 %s" % [start, target, spans])
			# 端柱外让出角色半径和 15 厘米，两个桥头的四个方向都要走得出。
			for s: float in [target.x - town.RADIUS - .15, target.y + town.RADIUS + .15]:
				var walked := _push(_at(b, s, 0.), offset.normalized(), float(b.half) + .6)
				check(walked > float(b.half) + .25, "桥头出口不通 %s %.2f" % [start, s])
			for s in [target.x, target.y]:
				var p: Vector2 = start + b.d * s
				check(not town.walkable(p), "栏杆端点没有碰撞 %s" % p)
		check(spans.is_empty(), "桥头多余栏杆 %s %s" % [start, spans])
	print("ARCH | %s 栏杆起止 %.3f 至 %.3f 米，核对两侧柱帽和端点碰撞" % [b.o, b.guard_0, b.guard_1])

# 桥面够宽；桥面抬高后两侧的栏杆拦得住人，桥外也上不来；桥头路口照常进出。
func _passage(b: Dictionary) -> void:
	var narrow := INF
	for i in range(2, int(float(b.length)) - 1):
		for hand: float in [-1., 1.]:
			narrow = minf(narrow, _push(_at(b, float(i), 0.), b.n * hand, float(b.half) + .6))
	check(narrow >= float(b.half) - .42, "桥面可走宽度不足 %s：半宽只剩 %.2f 米" % [str(b.o), narrow])
	var raw: Array = town.layout.bridges[int(b.index)]
	var side: Vector2 = b.d.orthogonal() * (float(b.half) + .07)
	var guards := 0
	var runs := 0
	for hand: float in [-1., 1.]:
		var start: Vector2 = b.o + side * hand
		for run in Rails.spans(start, b.e + side * hand, raw[0], town.layout.roads):
			var low: float = maxf(run.x, float(b.guard_0) + .5)
			var high: float = minf(run.y, float(b.guard_1) - .5)
			if high - low < .5: continue
			runs += 1
			for k in 5:
				var s := lerpf(low, high, k / 4.)
				guards += 1
				var inner := _push(_at(b, s, 0.), b.n * hand, float(b.half) + .6)
				check(inner <= float(b.half) - .3, "桥上能穿栏走出 %s 沿桥 %.1f 米：走到横向 %.2f" % [str(b.o), s, inner])
				var out := _at(b, s, (float(b.half) + 1.) * hand)
				if bool(town.walkable(out)) and is_equal_approx(_y(out), float(town._bed(out))):
					var reach := _push(out, -b.n * hand, 1.4)
					check(reach <= .6, "桥外能穿过栏杆走上桥 %s 沿桥 %.1f 米：走进 %.2f 米" % [str(b.o), s, reach])
	check(runs >= 2 and guards >= 10, "栏杆碰撞覆盖不足 %s：%d 侧、%d 处" % [str(b.o), runs, guards])
	# 桥头留作路口：四个桥头各向两侧走出桥板，灯柱等实物挡住的那条换个位置再试。
	for end: float in [0., float(b.length)]:
		for hand: float in [-1., 1.]:
			var open := 0.
			for along: float in [.3, .6, .9, 1.2]:
				open = maxf(open, _push(_at(b, along if end == 0. else float(b.length) - along, 0.), b.n * hand, float(b.half) + .4))
			check(open >= float(b.half) + .25, "桥头路口被封 %s 端 %.0f 侧 %+.0f：只走到 %.2f" % [str(b.o), end, hand, open])
	var step := 0.
	for s: float in [.5, 1., 1.5, 2., float(b.length) - .5, float(b.length) - 1., float(b.length) - 1.5, float(b.length) - 2.]:
		for hand: float in [-1., 1.]:
			var inside := _at(b, s, (float(b.half) - .06) * hand)
			var outside := _at(b, s, (float(b.half) + .14) * hand)
			if not bool(town.walkable(inside)) or not bool(town.walkable(outside)): continue
			step = maxf(step, absf(_y(inside) - _y(outside)))
	check(step <= .12, "桥头两侧高差过大 %s：%.3f 米" % [str(b.o), step])
	print("ARCH | %s 可走半宽 %.2f 米，栏杆碰撞 %d 侧 %d 处，桥头两侧最大高差 %.0f 厘米" % [str(b.o), narrow, runs, guards, step * 100.])

# 四米航道内沿全宽自水面向上量到网格最低面；解析下举不能高于网格。
func _clearance(b: Dictionary) -> void:
	var least := INF
	var bound := INF
	var across := ceili(float(b.half) / .1)
	for i in 41:
		var s: float = b.channel - 2. + i * .1
		for j in range(-across, across + 1):
			var p := _at(b, s, clampf(j * .1, -float(b.half), float(b.half)))
			var column := _column(b, p)
			if column.x == INF: continue
			least = minf(least, column.x - float(town._bed(p)))
			bound = minf(bound, Arch.clearance(town, p))
	check(least >= CLEAR, "四米航道实测净高不足 %s：%.3f 米" % [str(b.o), least])
	check(bound <= least + .02, "解析净高比网格还高 %s：解析 %.3f，网格 %.3f" % [str(b.o), bound, least])
	print("ARCH | %s 四米航道净高 网格 %.2f 米、解析 %.2f 米" % [str(b.o), least, bound])

# 船包络横向扫过整个航道，南下、北上各走一遍，三角面不与桥体相交。
func _sail(b: Dictionary) -> void:
	var water := INF
	for i in 25:
		for j in range(-ceili(float(b.half) / .25), ceili(float(b.half) / .25) + 1):
			water = minf(water, float(town._bed(_at(b, b.channel - 3. + i * .25, clampf(j * .25, -float(b.half), float(b.half))))))
	var all: PackedVector3Array = faces[int(b.index)]
	for south: bool in [true, false]:
		var hits := 0
		for i in 17:
			var cx: float = b.channel - 2. + i * .25
			var box := AABB(Vector3(b.o.x + cx - BEAM.x * .5, water - (BEAM.y - 2.), b.o.y - 30.), Vector3(BEAM.x, BEAM.y, 60.))
			hits += _touch(box, all)
		check(hits == 0, "船过桥撞上桥体 %s %s：%d 个三角面" % [str(b.o), "南下" if south else "北上", hits])
		print("ARCH | %s 船包络 %s 过桥 17 个横向位置，水面 %.2f 米，相交三角面 %d" % [str(b.o), "南下" if south else "北上", water, hits])

# p 处桥网格最低面与最高面的高度；上方没有网格时为 [INF, -INF]。
func _column(b: Dictionary, p: Vector2) -> Vector2:
	var low := INF
	var high := -INF
	var all: PackedVector3Array = faces[int(b.index)]
	var near: PackedInt32Array = cells[int(b.index)].get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), PackedInt32Array())
	for i in near.size():
		var y := _plane_y(all[near[i]], all[near[i] + 1], all[near[i] + 2], p)
		if is_nan(y): continue
		low = minf(low, y)
		high = maxf(high, y)
	return Vector2(low, high)

# 竖直线落在三角形内时返回该处平面的高度。
func _plane_y(a: Vector3, v: Vector3, c: Vector3, p: Vector2) -> float:
	var ax := a.x - p.x
	var az := a.z - p.y
	var vx := v.x - p.x
	var vz := v.z - p.y
	var cx := c.x - p.x
	var cz := c.z - p.y
	var area := (vx - ax) * (cz - az) - (vz - az) * (cx - ax)
	if absf(area) < 1e-7: return NAN
	var one := (vx * cz - vz * cx) / area
	var two := (cx * az - cz * ax) / area
	if one < -1e-4 or two < -1e-4 or one + two > 1.0001: return NAN
	return one * a.y + two * v.y + (1. - one - two) * c.y

func _touch(box: AABB, all: PackedVector3Array) -> int:
	var hits := 0
	for i in range(0, all.size(), 3):
		var a := all[i]
		var v := all[i + 1]
		var c := all[i + 2]
		if maxf(a.x, maxf(v.x, c.x)) < box.position.x or minf(a.x, minf(v.x, c.x)) > box.end.x: continue
		if maxf(a.y, maxf(v.y, c.y)) < box.position.y or minf(a.y, minf(v.y, c.y)) > box.end.y: continue
		if maxf(a.z, maxf(v.z, c.z)) < box.position.z or minf(a.z, minf(v.z, c.z)) > box.end.z: continue
		if _tri_box(a, v, c, box): hits += 1
	return hits

func _tri_box(a: Vector3, v: Vector3, c: Vector3, box: AABB) -> bool:
	if box.has_point(a) or box.has_point(v) or box.has_point(c): return true
	if _seg_box(a, v, box) or _seg_box(v, c, box) or _seg_box(c, a, box): return true
	var lo := box.position
	var hi := box.end
	for e: Array in [
		[Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z)], [Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z)],
		[Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z)], [Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, hi.y, hi.z)],
		[Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, hi.y, lo.z)], [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z)],
		[Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z)], [Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z)],
		[Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z)], [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z)],
		[Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, hi.y, hi.z)], [Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z)]]:
		if Geometry3D.segment_intersects_triangle(e[0], e[1], a, v, c) != null: return true
	return false

func _seg_box(p: Vector3, q: Vector3, box: AABB) -> bool:
	var enter := 0.
	var leave := 1.
	for k in 3:
		var d := q[k] - p[k]
		if absf(d) < 1e-9:
			if p[k] < box.position[k] or p[k] > box.end[k]: return false
			continue
		var one := (box.position[k] - p[k]) / d
		var two := (box.end[k] - p[k]) / d
		enter = maxf(enter, minf(one, two))
		leave = minf(leave, maxf(one, two))
		if enter > leave: return false
	return true
