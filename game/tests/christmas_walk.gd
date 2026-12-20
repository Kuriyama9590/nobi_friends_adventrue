extends SceneTree

## 圣诞小屋点地步行的无窗口回归，只加载 res://christmas/floor_walk.gd，不加载 Home。
## 运行：Godot --headless --audio-driver Dummy --path game --script res://tests/christmas_walk.gd
## 站点、家具和镜头数值与 home.gd 的常量同值，每次运行只读 home.gd 原文核对，不加载脚本，不读写存档。
## 跟随折线的模拟照搬 home.gd 的 _walk 和 move_friend：每帧朝第一个折点走，进了 .025 就换下一个，
## 有一帧完全没动就算卡住。分别按 60 帧、30 帧和单步上限 .12 各走一遍。
## 独立参照只按 Home 的可站口径、不留余量，在 5 厘米格上求最短路，用来判断路线没有绕远。

const WALK := "res://christmas/floor_walk.gd"
const HOME := "res://christmas/home.gd"
const ROOM := Vector2(8, 6)
const SPEED := 2.32
const KEEP := .12
const NEAR := .03
const STATION := ["沙发","树灯","试穿","点心","合影","出门"]
const SPOTS := [Vector2(1.88,1.95),Vector2(6.30,2.01),Vector2(1.1,4.5),Vector2(6.66,4.45),Vector2(4,3.85),Vector2(4,5.73)]
const BLOCKS := [Rect2(.50,.50,2.80,1.),Rect2(6.10,.32,1.4,1.40),Rect2(0,3.45,.70,1.80),Rect2(7.2,3.1,.8,2.15)]
## 三条只有 2 厘米的夹缝：沙发北面、沙发西面、圣诞树东面。路线和脚步都不得进入。
const SLITS := [Rect2(.2,.2,3.3,.1),Rect2(.2,.2,.1,1.5),Rect2(7.7,.2,.1,1.7)]
const WIDE := Vector3(4,.57,2.35)
const WIDTH := 10.8
const TILT := .70
const CLOSE := [Vector3(1.9,.86,1.19),Vector3(6.32,1.13,1.55),Vector3(.97,.7,4.69),Vector3(6.55,.57,4.39),Vector3(4,.55,3.89)]
const ZOOM := [3.08,5.32,3.1,3.24,3.82]
const PITCH := [.30,.34,.31,.30,.245]

var checks := 0
var failed := 0
var walk
var routes := 0
var spent := 0
var slowest := 0
var cold := 0
var most := 0
var sharpest := 0.
var worst := -INF
var references := {}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not ResourceLoader.exists(WALK):
		check(false, "缺少 " + WALK)
		_finish()
		return
	walk = load(WALK).new()
	check(walk is RefCounted, "floor_walk 继承 RefCounted")
	check(walk.has_method("route") and walk.has_method("ground"), "接口齐全：route、ground")
	check(walk.KEEP == KEEP and walk.NEAR == NEAR and walk.ARRIVE <= .03, "余量常量与测试口径一致")
	var began := Time.get_ticks_usec()
	walk.route(SPOTS[5], Vector2(.5, 5.65), BLOCKS)
	cold = Time.get_ticks_usec() - began
	_sync()
	_stations()
	_edges()
	_furniture()
	_slits()
	_detours()
	_in_place()
	_exits()
	_sizes()
	_fuzz()
	await process_frame
	_ground()
	_finish()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func text(p: Vector2) -> String:
	return "(%.2f, %.2f)" % [p.x, p.y]


func trace(start: Vector2, line: PackedVector2Array) -> String:
	var words := PackedStringArray([text(start)])
	for p in line:
		words.append(text(p))
	return " ".join(words)


func length_of(start: Vector2, line: PackedVector2Array) -> float:
	var at := start
	var total := 0.
	for p in line:
		total += at.distance_to(p)
		at = p
	return total


## 照搬 home.gd 的 _clear()：外扩 .24 的家具里不能站。
func clear(p: Vector2, blocks: Array) -> bool:
	for block in blocks:
		if block.grow(.24).has_point(p):
			return false
	return true


func inside(p: Vector2, size: Vector2) -> bool:
	return p.x >= .24 - 1e-6 and p.y >= .24 - 1e-6 and p.x <= size.x - .24 + 1e-6 and p.y <= size.y - .24 + 1e-6


## 一个点离家具外扩边最小的余量，穿进去为负。墙不算。
func block_margin(p: Vector2, blocks: Array) -> float:
	var m := INF
	for block in blocks:
		var r: Rect2 = block.grow(.24)
		var dx := maxf(r.position.x - p.x, p.x - r.end.x)
		var dy := maxf(r.position.y - p.y, p.y - r.end.y)
		m = minf(m, maxf(dx, dy))
	return m


## 一个点离墙和家具外扩边最小的余量，穿进去或出界为负。
func margin(p: Vector2, blocks: Array, size: Vector2) -> float:
	return minf(minf(minf(p.x - .24, size.x - .24 - p.x), minf(p.y - .24, size.y - .24 - p.y)), block_margin(p, blocks))


## 线段每 1 厘米取一点，有一处出界、站不稳或离家具外扩边不足 2 毫米就算穿过。起点顶着墙不算。
func crosses(a: Vector2, b: Vector2, blocks: Array, size: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / .01))
	for k in range(n + 1):
		var p := a.lerp(b, float(k) / n)
		if not inside(p, size) or not clear(p, blocks):
			return true
		# 随机给定的合法起点可能已不足 2 毫米。起点必须合法，后续各采样点仍查 2 毫米余量。
		if k>0 and block_margin(p, blocks) < .002: return true
	return false


func enters(a: Vector2, b: Vector2, avoid: Array) -> bool:
	if avoid.is_empty():
		return false
	var n := maxi(1, ceili(a.distance_to(b) / .01))
	for box in avoid:
		for k in range(n + 1):
			if box.has_point(a.lerp(b, float(k) / n)):
				return true
	return false


func touches(start: Vector2, line: PackedVector2Array, box: Rect2) -> bool:
	var at := start
	for p in line:
		var n := maxi(1, ceili(at.distance_to(p) / .01))
		for k in range(n + 1):
			if box.has_point(at.lerp(p, float(k) / n)):
				return true
		at = p
	return false


## 照搬 home.gd 的 move_friend：x、y 两轴分开走，各自夹在墙内并过 _clear()。
func step(p: Vector2, motion: Vector2, blocks: Array, size: Vector2) -> Vector2:
	var q := p
	for axis in 2:
		var n := q
		n[axis] += motion[axis]
		n = n.clamp(Vector2(.24, .24), size - Vector2(.24, .24))
		if clear(n, blocks):
			q = n
	return q


## 照搬 home.gd 的 _walk：input = 剩余距离 / 步长，再 limit_length(步长)，最后一步按剩余距离缩短。
func stroll(start: Vector2, line: PackedVector2Array, blocks: Array, size: Vector2, pace: float, avoid: Array) -> Dictionary:
	var p := start
	var index := 0
	var frames := 0
	var slits := 0
	var halted := false
	while index < line.size() and frames < 9000:
		var distance: Vector2 = line[index] - p
		if distance.length() < .025:
			# 与当前 Home._walk 一致，到达折点后走完最后的不足半步，再走下一段。
			if clear(line[index], blocks) and not crosses(p,line[index],blocks,size):
				if enters(p,line[index],avoid): slits += 1
				p = line[index]
			index += 1
			continue
		var q := step(p, distance.limit_length(pace), blocks, size)
		if q.distance_to(p) < 1e-7:
			halted = true
			break
		if enters(p, q, avoid):
			slits += 1
		p = q
		frames += 1
	return {"end": p, "reached": index, "frames": frames, "slits": slits, "halted": halted}


## 走一遍并核对：折线处处可站、不进 avoid、折点不过密、三种步长都能走到、原路回得来。返回折线。
## compare 为 true 时再和独立最短参照比长度，多绕超过半米再加一成半算绕远；起点自己就在 avoid 里时不查 avoid。
func verify(label: String, from: Vector2, target: Vector2, blocks: Array, size: Vector2, avoid := [], compare := false) -> PackedVector2Array:
	for box in avoid:
		if box.has_point(from):
			avoid = []
			break
	var began := Time.get_ticks_usec()
	var line: PackedVector2Array = walk.route(from, target, blocks, size)
	var cost := Time.get_ticks_usec() - began
	spent += cost
	slowest = maxi(slowest, cost)
	routes += 1
	if walk.unreachable:
		check(false, label + "：没有可达路线")
		return line
	if line.is_empty():
		var settled: Vector2 = target.clamp(Vector2(.27, .27), size - Vector2(.27, .27))
		check(from.distance_to(settled) < .06, label + "：既不在原地也没有路线")
		return line
	var at := from
	var last := Vector2.ZERO
	var sharp := 0.
	for i in line.size():
		var p: Vector2 = line[i]
		check(inside(p, size) and clear(p, blocks), label + "：折点不可站 " + text(p))
		check(p.distance_to(at) >= .004, label + "：折点重复 " + text(p))
		check(not crosses(at, p, blocks, size), label + "：折线穿过家具或出界 %s→%s 余量 %.6f %.6f" % [at,p,block_margin(at,blocks),block_margin(p,blocks)])
		check(not enters(at, p, avoid), label + "：折线进了不该进的地方 " + text(at) + "→" + text(p))
		var heading := p - at
		if i > 0:
			sharp = maxf(sharp, absf(last.angle_to(heading)))
		last = heading
		at = p
	most = maxi(most, line.size())
	sharpest = maxf(sharpest, rad_to_deg(sharp))
	check(line.size() <= 18, label + "：折点过多（%d 个）" % line.size())
	check(sharp < 2.1, label + "：折角过尖（%.0f°）%s" % [rad_to_deg(sharp), trace(from, line)])
	if not compare:
		check(length_of(from, line) <= from.distance_to(at) + 4., label + "：绕路过长（%.2f 米）%s" % [length_of(from, line), trace(from, line)])
	for pace in [SPEED / 60., SPEED / 30., .12]:
		var trip := stroll(from, line, blocks, size, pace, avoid)
		check(trip.reached == line.size(), label + "：跟着走没到终点（步长 %.3f，剩 %d 个折点，停在 %s%s）%s" % [pace, line.size() - trip.reached, text(trip.end), "，被卡住" if trip.halted else "", trace(from, line)])
		check(trip.slits == 0, label + "：脚步进了不该进的地方 %d 次（步长 %.3f）" % [trip.slits, pace])
	var back: PackedVector2Array = walk.route_exact(at, from, blocks, size)
	check(not walk.unreachable and not back.is_empty(), label + "：回程没有路线")
	if not back.is_empty():
		var trip := stroll(at, back, blocks, size, SPEED / 60., avoid)
		check(trip.reached == back.size() and trip.end.distance_to(from) < .04, label + "：回程没走回原处 %s %s" % [trip.end,trace(at,back)])
	if compare:
		var ref := reference(from, at, blocks, size, avoid)
		if ref >= 0.:
			var excess := length_of(from, line) - ref
			if not back.is_empty():
				excess = maxf(excess, length_of(at, back) - reference(at, from, blocks, size, avoid))
			worst = maxf(worst, excess)
			check(excess <= .5 + ref * .16, label + "：比独立最短参照多绕 %.2f 米%s" % [excess, trace(from, line)])
	return line


## 独立参照：只按 Home 的可站口径、不留余量，在 5 厘米格上求最短路，夹缝同样封死。走不到返回 -1。
func reference(from: Vector2, to: Vector2, blocks: Array, size: Vector2, avoid: Array) -> float:
	var key := "%s|%s|%s" % [size, blocks, avoid]
	if not references.has(key):
		var cols := floori(size.x / .05)
		var rows := floori(size.y / .05)
		var fresh := AStarGrid2D.new()
		fresh.region = Rect2i(0, 0, cols, rows)
		fresh.cell_size = Vector2(.05, .05)
		fresh.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		fresh.update()
		for j in rows:
			for i in cols:
				var p := Vector2((i + .5) * .05, (j + .5) * .05)
				if not (inside(p, size) and clear(p, blocks)) or enters(p, p, avoid):
					fresh.set_point_solid(Vector2i(i, j))
		references[key] = fresh
	var star: AStarGrid2D = references[key]
	var a := open_cell(star, from)
	var b := open_cell(star, to)
	if a.x < 0 or b.x < 0:
		return -1.
	var ids: Array = star.get_id_path(a, b)
	if ids.is_empty():
		return -1.
	if ids.size() < 2:
		return from.distance_to(to)
	var total := from.distance_to(Vector2((a.x + .5) * .05, (a.y + .5) * .05)) + to.distance_to(Vector2((b.x + .5) * .05, (b.y + .5) * .05))
	for k in range(1, ids.size()):
		total += .05 * (1.41421356 if ids[k].x != ids[k - 1].x and ids[k].y != ids[k - 1].y else 1.)
	return total


func open_cell(star: AStarGrid2D, p: Vector2) -> Vector2i:
	var mid := Vector2i(floori(p.x / .05), floori(p.y / .05))
	for ring in 6:
		for j in range(mid.y - ring, mid.y + ring + 1):
			for i in range(mid.x - ring, mid.x + ring + 1):
				var id := Vector2i(i, j)
				if star.is_in_boundsv(id) and not star.is_point_solid(id):
					return id
	return Vector2i(-1, -1)


## 只读 home.gd 原文，核对 BLOCKS 和 SPOTS 与测试副本同值，不加载脚本。
func _sync() -> void:
	if not FileAccess.file_exists(HOME):
		print("未核对 home.gd 常量：找不到 " + HOME)
		return
	var number := RegEx.new()
	for line in FileAccess.get_file_as_string(HOME).split("\n"):
		if line.begins_with("const BLOCKS"):
			number.compile("Rect2\\(([^)]*)\\)")
			check(_literal(number, line, 4) == BLOCKS, "测试副本 BLOCKS 与 home.gd 不同步")
		elif line.begins_with("const SPOTS"):
			number.compile("Vector2\\(([^)]*)\\)")
			check(_literal(number, line, 2) == SPOTS, "测试副本 SPOTS 与 home.gd 不同步")


func _literal(number: RegEx, line: String, count: int) -> Array:
	var out := []
	for found in number.search_all(line):
		var v := found.get_string(1).split_floats(",")
		if v.size() != count:
			continue
		out.append(Rect2(v[0], v[1], v[2], v[3]) if count == 4 else Vector2(v[0], v[1]))
	return out


## 六个站点两两往返：终点就是站点本身，直线畅通的只出一个折点；再连着走一圈回来。
func _stations() -> void:
	for i in SPOTS.size():
		var still: PackedVector2Array = walk.route(SPOTS[i], SPOTS[i], BLOCKS)
		check(still.is_empty() and not walk.unreachable, STATION[i] + "：原地应返回空")
		for j in SPOTS.size():
			if i == j:
				continue
			var label := "%s→%s" % [STATION[i], STATION[j]]
			var line := verify(label, SPOTS[i], SPOTS[j], BLOCKS, ROOM, SLITS, true)
			if line.is_empty():
				continue
			check(line[line.size() - 1].distance_to(SPOTS[j]) < .001, label + "：终点应是站点本身，实际 " + text(line[line.size() - 1]))
			if margin(SPOTS[i], BLOCKS, ROOM) >= KEEP + .05 and margin(SPOTS[j], BLOCKS, ROOM) >= KEEP + .05 and straight_open(SPOTS[i], SPOTS[j]):
				check(line.size() == 1, label + "：直线畅通应直走，实际 %d 个折点" % line.size())
	var at := SPOTS[0]
	for goal in [1, 2, 3, 4, 5, 4, 3, 2, 1, 0]:
		var line: PackedVector2Array = walk.route(at, SPOTS[goal], BLOCKS)
		var label := "连走到%s" % [STATION[goal]]
		if line.is_empty():
			check(at.distance_to(SPOTS[goal]) < .06, label + "：没有路线")
			continue
		check(not walk.unreachable, label + "：没有可达路线")
		var trip := stroll(at, line, BLOCKS, ROOM, SPEED / 60., SLITS)
		check(trip.reached == line.size() and trip.slits == 0, label + "：没走到或进了夹缝")
		at = trip.end
	check(at.distance_to(SPOTS[0]) < .04, "连走一圈后回到沙发前，实际 " + text(at))


## 两点间的直线处处离家具外扩边至少 KEEP、离墙至少 NEAR，就该直走。
func straight_open(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / .01))
	for k in range(n + 1):
		var p := a.lerp(b, float(k) / n)
		if margin(p, BLOCKS, ROOM) < KEEP:
			return false
	return true


## 屋外和四边的落点：吸到墙内，墙边挨着家具的再让开家具。
func _edges() -> void:
	var table := [
		[Vector2(-2, 3), Vector2(.27, 3), .001],
		[Vector2(10, 3), Vector2(7.73, 2.83), .01],
		[Vector2(4, -3), Vector2(4, .27), .001],
		[Vector2(4, 9), Vector2(4, 5.73), .001],
		[Vector2(-1, -1), Vector2(.27, 1.77), .01],
		[Vector2(9, -1), Vector2(7.73, 1.99), .01],
		[Vector2(-1, 7), Vector2(.27, 5.73), .001],
		[Vector2(9, 7), Vector2(7.73, 5.73), .001],
		[Vector2(0, 0), Vector2(.27, 1.77), .01],
		[Vector2(8, 6), Vector2(7.73, 5.73), .001],
		[Vector2(8, 3), Vector2(7.73, 2.83), .01],
		[Vector2(4, 6), Vector2(4, 5.73), .001],
		[Vector2(.24, 3), Vector2(.27, 3), .001],
		[Vector2(7.76, 2.4), Vector2(7.73, 2.4), .001],
		[Vector2(4, .24), Vector2(4, .27), .001],
		[Vector2(4, 5.76), Vector2(4, 5.73), .001],
		[Vector2(.24, .24), Vector2(.27, 1.77), .01],
		[Vector2(7.76, 5.76), Vector2(7.73, 5.73), .001],
		[Vector2(7.76, .24), Vector2(7.73, 1.99), .01],
	]
	for row in table:
		for start in [Vector2(4, 5.73), Vector2(4, 2.9), Vector2(6.30, 2.01)]:
			var label := "边界 %s←%s" % [text(row[0]), text(start)]
			var line := verify(label, start, row[0], BLOCKS, ROOM, SLITS)
			if not line.is_empty():
				check(line[line.size() - 1].distance_to(row[1]) <= row[2], label + "：应吸到 %s，实际 %s" % [text(row[1]), text(line[line.size() - 1])])


## 离 t 最近的可站位置有多远：按四条边推到 NEAR 之外，取合法的最近一个。
func reach(t: Vector2, r: Rect2, blocks: Array, size: Vector2) -> float:
	var best := INF
	var x := clampf(t.x, r.position.x, r.end.x)
	var y := clampf(t.y, r.position.y, r.end.y)
	for c in [Vector2(x, r.position.y - NEAR), Vector2(x, r.end.y + NEAR), Vector2(r.position.x - NEAR, y), Vector2(r.end.x + NEAR, y)]:
		if inside(c, size) and margin(c, blocks, size) >= NEAR - 1e-6:
			best = minf(best, c.distance_to(t))
	return best


## 点家具的正中和四边四角：停在离点击最近的家具外侧。屋外的点击先夹回屋内再算距离。
func _furniture() -> void:
	var starts := [Vector2(4, 5.73), Vector2(4, 2.9), Vector2(1.88, 1.95), Vector2(6.30, 2.01)]
	for block in BLOCKS:
		var b: Rect2 = block
		var grown := b.grow(.24)
		var marks := [b.get_center()]
		for s in [[.5, .05], [.5, .95], [.05, .5], [.95, .5], [.05, .05], [.95, .05], [.05, .95], [.95, .95]]:
			marks.append(b.position + b.size * Vector2(s[0], s[1]))
		for raw in marks:
			var t: Vector2 = raw.clamp(Vector2(.27, .27), ROOM - Vector2(.27, .27))
			var need := reach(t, grown, BLOCKS, ROOM)
			for start in starts:
				var label := "点家具 %s←%s" % [text(t), text(start)]
				var line := verify(label, start, t, BLOCKS, ROOM, SLITS)
				if line.is_empty():
					continue
				var e: Vector2 = line[line.size() - 1]
				check(not grown.has_point(e) and inside(e, ROOM) and margin(e, BLOCKS, ROOM) >= .02, label + "：落点应停在家具外 " + text(e))
				var d := e.distance_to(t)
				check(d >= need - .001 and d <= need + .085, label + "：落点离点击 %.2f 米，应在 %.2f 到 %.2f 之间" % [d, need, need + .085])


## 2 厘米的夹缝里站不稳，落点要吸出来；衣柜和餐台南面两条真通道要能走到点击处。
func _slits() -> void:
	for t in [Vector2(2, .25), Vector2(2, .252), Vector2(3, .255), Vector2(.245, 1), Vector2(.252, .8), Vector2(7.755, 1), Vector2(7.752, 1.5)]:
		for start in [Vector2(4, 5.73), Vector2(4, .3)]:
			var label := "夹缝 %s←%s" % [text(t), text(start)]
			var line := verify(label, start, t, BLOCKS, ROOM, SLITS)
			if line.is_empty():
				continue
			var e: Vector2 = line[line.size() - 1]
			check(margin(e, BLOCKS, ROOM) >= .025, label + "：落点不该停在夹缝里 " + text(e))
			check(e.distance_to(t) > .3, label + "：落点应离开夹缝，实际只挪了 %.2f 米" % e.distance_to(t))
	for t in [Vector2(.5, 5.6), Vector2(.6, 5.65), Vector2(.3, 5.7), Vector2(7.6, 5.55), Vector2(7, 5.6), Vector2(.27, 5.73), Vector2(7.73, 5.73)]:
		for start in [Vector2(4, 5.73), Vector2(4, 2.9)]:
			var label := "角落 %s←%s" % [text(t), text(start)]
			var line := verify(label, start, t, BLOCKS, ROOM, SLITS)
			if not line.is_empty():
				check(line[line.size() - 1].distance_to(t) < .001, label + "：应走到点击处，实际 " + text(line[line.size() - 1]))


## 被家具挡住直线的几条路：要绕得过去，也不能绕远。
func _detours() -> void:
	var cases := [
		["衣柜旁南下", Vector2(.6, 2), Vector2(.6, 5.6), 4.8, 3],
		["进门去西南角", Vector2(4, 5.73), Vector2(.5, 5.65), 3.6, 1],
		["绕餐台进东南角", Vector2(4, 3), Vector2(7.5, 5.7), 5.2, 3],
		["北廊到树下", Vector2(3.8, .5), Vector2(6.8, 1.99), 4.6, 3],
		["沿树边直走", Vector2(6.3, 2.01), Vector2(7.7, 2.02), 1.6, 1],
		["斜穿沙发角", Vector2(3.5, 2), Vector2(3.6, 1), 1.6, 1],
		["横穿客厅", Vector2(.3, 2.5), Vector2(7.7, 2.4), 7.6, 1],
		["北上沙发东头", Vector2(4, 5.73), Vector2(3.7, .4), 6., 1],
		["贴墙去餐台南面", Vector2(4, 5.7), Vector2(7, 5.6), 3.1, 1],
	]
	for c in cases:
		var line := verify("绕行 " + c[0], c[1], c[2], BLOCKS, ROOM, SLITS, true)
		if line.is_empty():
			continue
		var total := length_of(c[1], line)
		check(total <= c[3], "%s：路线 %.2f 米，超过 %.2f" % [c[0], total, c[3]])
		check(line.size() >= c[4], "%s：应有拐弯，实际只有 %d 个折点" % [c[0], line.size()])
		check(line[line.size() - 1].distance_to(c[2]) < .05, c[0] + "：终点离落点超过 5 厘米")


## 原地返回空。落点先夹到离墙 NEAR 再比距离，所以贴着墙的起点旁边 2 厘米仍可能是一小步。
func _in_place() -> void:
	for p in [SPOTS[0], SPOTS[1], SPOTS[5], Vector2(7.5, 5.7), Vector2(.5, 5.6), Vector2(4, 5.76), Vector2(4.02, 5.76)]:
		var line: PackedVector2Array = walk.route(p, p, BLOCKS)
		check(line.is_empty() and not walk.unreachable, "原地 %s 应返回空" % text(p))
		var settled: Vector2 = (p + Vector2(.02, 0)).clamp(Vector2(.27, .27), ROOM - Vector2(.27, .27))
		line = walk.route(p, p + Vector2(.02, 0), BLOCKS)
		if p.distance_to(settled) < .03:
			check(line.is_empty() and not walk.unreachable, "%s 旁 2 厘米应返回空" % text(p))
		else:
			check(not line.is_empty() and not walk.unreachable and line[line.size() - 1].distance_to(settled) < .001, "%s 旁 2 厘米应是一小步到 %s" % [text(p), text(settled)])
	# 顶着墙站（脚心正好在边界上）也要能出发
	var wall := stroll(Vector2(4, 5.76), walk.route(Vector2(4, 5.76), Vector2(6, 5.76), BLOCKS), BLOCKS, ROOM, SPEED / 60., [])
	check(wall.reached == 1 and wall.end.distance_to(Vector2(6, 5.73)) < .04, "顶墙起点沿墙走应能到达")
	var odd: PackedVector2Array = walk.route(Vector2(NAN, 0), SPOTS[3], BLOCKS)
	check(odd.is_empty() and not walk.unreachable, "NaN 起点应返回空")


## 起点压在家具里：第一个折点是从家具里跨出的最近合法点，之后照常走。
func _exits() -> void:
	var cases := [
		[Vector2(1.9, 1.29), Vector2(1.9, 1.77), Vector2(4, 3)],
		[Vector2(7.6, 4.2), Vector2(6.93, 4.2), Vector2(4, 3)],
		[Vector2(6.8, 1), Vector2(5.83, 1), Vector2(4, 3)],
		[Vector2(.35, 4.35), Vector2(.97, 4.35), Vector2(4, 3)],
	]
	for c in cases:
		var line: PackedVector2Array = walk.route(c[0], c[2], BLOCKS)
		var label := "从家具里出来 " + text(c[0])
		check(not walk.unreachable and not line.is_empty(), label + "：应有路线")
		if line.is_empty():
			continue
		check(line[0].distance_to(c[1]) < .01, label + "：第一折点应是 %s，实际 %s" % [text(c[1]), text(line[0])])
		check(clear(line[0], BLOCKS) and inside(line[0], ROOM), label + "：跨出点应可站")
		var rest := line.slice(1)
		var trip := stroll(line[0], rest, BLOCKS, ROOM, SPEED / 60., SLITS)
		check(trip.reached == rest.size() and trip.end.distance_to(c[2]) < .04, label + "：跨出后应能走到")
	var outside: PackedVector2Array = walk.route(Vector2(9, 7), Vector2(4, 3), BLOCKS)
	check(not outside.is_empty() and inside(outside[0], ROOM), "屋外起点应从墙内开始走")


func sweep(size: Vector2) -> Array:
	var out := []
	var x := 0.
	while x <= size.x + .001:
		var y := 0.
		while y <= size.y + .001:
			out.append(Vector2(x, y))
			y += .5
		x += .5
	out.append_array([Vector2(-1, -1), Vector2(size.x + 1, -1), Vector2(-1, size.y + 1), Vector2(size.x + 1, size.y + 1), Vector2(size.x * .5, -2), Vector2(size.x * .5, size.y + 2)])
	return out


## 换成别的室内净空和家具：满地落点都走得到、回得来，三参调用与四参一致。
func _sizes() -> void:
	var rooms := [
		[Vector2(6, 5), [Rect2(2.2, 1.8, 1.6, .9), Rect2(0, 0, 2, .5), Rect2(4.6, 3.4, .6, .6)], Vector2(3, 4.5)],
		[Vector2(5, 4), [Rect2(1.5, 0, .4, 2.4), Rect2(3.2, 2.2, 1, .8)], Vector2(2.8, 3.6)],
		[Vector2(12, 7), [Rect2(3, 2, 2, 1.5), Rect2(7, 3.5, 2, 1.5), Rect2(0, 5.2, 3, .8)], Vector2(6, 1)],
		[Vector2(14, 10), [Rect2(3, 2, 2, 1.5), Rect2(7, 3.5, 2, 1.5), Rect2(0, 5.2, 3, .8), Rect2(10, 7, 1.4, 1.4)], Vector2(6, 1)],
		[Vector2(4, 4), [], Vector2(.5, .5)],
		[Vector2(3, 3.2), [Rect2(1.2, 0, .6, .8)], Vector2(2.5, 2.8)],
		[Vector2(10, 10), [Rect2(4.7, 4.7, .6, .6)], Vector2(.5, .5)],
		[Vector2(1.5, 1.2), [], Vector2(.3, .3)],
	]
	for room in rooms:
		var size: Vector2 = room[0]
		var blocks: Array = room[1]
		var start: Vector2 = room[2]
		var tag := "%s 房间" % text(size)
		var misses := 0
		var count := 0
		for t in sweep(size):
			count += 1
			var line := verify("%s →%s" % [tag, text(t)], start, t, blocks, size)
			if walk.unreachable:
				misses += 1
			elif not line.is_empty() and margin(t, blocks, size) >= KEEP + .15:
				check(line[line.size() - 1].distance_to(t) < .001, tag + "：宽裕处 " + text(t) + " 应精确到达，实际 " + text(line[line.size() - 1]))
		check(misses == 0, tag + "：%d/%d 个落点不可达" % [misses, count])
	for pair in [[SPOTS[0], SPOTS[5]], [SPOTS[5], SPOTS[1]], [SPOTS[2], SPOTS[3]], [Vector2(1.9, 1), Vector2(7.6, 4.2)]]:
		check(walk.route(pair[0], pair[1], BLOCKS) == walk.route(pair[0], pair[1], BLOCKS, ROOM), "三参与四参调用应一致：" + text(pair[0]) + "→" + text(pair[1]))
	_tight()
	_narrow()
	_split()


## 自由摆放后的窄缝。第一件家具离西墙 2 厘米，落点要吸出来；后两件之间 22 厘米，
## 宽裕一层会封掉，精确一层要找回来：点在缝里能走到，上下穿行钻过去而不是绕远。
func _tight() -> void:
	var narrow := [Rect2(.5, 2, 1, 1), Rect2(2, 2, 1, 1), Rect2(3.7, 2, 1, 1)]
	var avoid := [Rect2(.2, 1.8, .1, 1.4)]
	var at := Vector2(.25, 2.5)
	var line := verify("细缝 西侧 2 厘米", Vector2(4.9, .5), at, narrow, ROOM, avoid)
	if not line.is_empty():
		check(line[line.size() - 1].distance_to(at) > .7, "细缝西侧：落点应离开夹缝，实际 " + text(line[line.size() - 1]))
	at = Vector2(3.35, 2.5)
	line = verify("22 厘米 点在缝里", Vector2(4.9, .5), at, narrow, ROOM)
	if not line.is_empty():
		check(line[line.size() - 1].distance_to(at) < .001, "22 厘米：点在缝里应走到缝里，实际 " + text(line[line.size() - 1]))
	var from := Vector2(2.5, 1)
	line = verify("22 厘米 穿行", from, Vector2(2.5, 4.6), narrow, ROOM)
	if not line.is_empty():
		check(length_of(from, line) < 4.8, "22 厘米：应钻过去，实际 %.2f 米 %s" % [length_of(from, line), trace(from, line)])
		check(touches(from, line, Rect2(3.22, 2.2, .26, .6)), "22 厘米：路线没有经过缝中间")
	var wide := [Rect2(2, 2, 1, 1), Rect2(3.88, 2, 1, 1)]
	from = Vector2(2.5, 1)
	line = verify("通道 40 厘米", from, Vector2(4.5, 4.6), wide, ROOM)
	if not line.is_empty():
		check(length_of(from, line) < 6.2, "通道：应直接穿过，实际 %.2f 米" % length_of(from, line))
		check(touches(from, line, Rect2(3.36, 2.3, .12, .4)), "通道：路线没有经过通道中间")


## 家具间隙照 access.validate 的口径：大于 .48 就该能过，恰好 .48 过不去。
## 横贯房间的一排家具中间只留一道缝：上下两头穿得过去；缝里够站稳的点得到；.48 以内要明确走不到。
func _narrow() -> void:
	for gap in [.49, .5, .54, .6, .7, .9, 1.2]:
		var wall := [Rect2(0, 2.4, 3.5, .6), Rect2(3.5 + gap, 2.4, 4.5 - gap, .6)]
		var tag := "间隙 %.2f 米" % gap
		var from := Vector2(3, 1)
		var line := verify(tag + " 穿过去", from, Vector2(4, 4.6), wall, ROOM)
		if not line.is_empty():
			check(length_of(from, line) < 5., tag + "：应直接穿过，实际 %.2f 米 %s" % [length_of(from, line), trace(from, line)])
			check(touches(from, line, Rect2(3.74, 2.3, gap - .48, .6)), tag + "：路线没有经过缝里")
		var mid := Vector2(3.5 + gap * .5, 2.7)
		line = verify(tag + " 点在缝里", from, mid, wall, ROOM)
		if line.is_empty():
			continue
		var e: Vector2 = line[line.size() - 1]
		if gap >= .54:
			check(e.distance_to(mid) < .001, tag + "：点在缝里应走到缝里，实际 " + text(e))
		else:
			check(e.y < 2.16 or e.y > 3.24, tag + "：缝里站不稳，落点应让到缝口外，实际 " + text(e))
	for gap in [.48, .46, .3]:
		var wall := [Rect2(0, 2.4, 3.5, .6), Rect2(3.5 + gap, 2.4, 4.5 - gap, .6)]
		var line: PackedVector2Array = walk.route(Vector2(3, 1), Vector2(4, 4.6), wall, ROOM)
		check(line.is_empty() and walk.unreachable, "间隙 %.2f 米：应明确走不到" % gap)
		line = walk.route(Vector2(3, 1), Vector2(3, 1.5), wall, ROOM)
		check(not line.is_empty() and not walk.unreachable, "间隙 %.2f 米：这一侧照常能走" % gap)


## 一排家具把屋子隔成两半：对岸走不到要如实返回，这一侧照常；站不下人的房间同样如实返回。
func _split() -> void:
	var wall := [Rect2(0, 3, 8, .6)]
	var line: PackedVector2Array = walk.route(Vector2(4, 1), Vector2(4, 5), wall, ROOM)
	check(line.is_empty() and walk.unreachable, "被隔开的对岸：应返回空并标记 unreachable")
	line = walk.route(Vector2(4, 1), Vector2(9, 9), wall, ROOM)
	check(line.is_empty() and walk.unreachable, "被隔开的对岸屋外：应返回空")
	verify("隔墙这一侧", Vector2(4, 1), Vector2(2, 2), wall, ROOM)
	verify("隔墙这一侧贴边", Vector2(4, 1), Vector2(7.9, .1), wall, ROOM)
	line = walk.route(Vector2(4, 1), Vector2(4, 1), wall, ROOM)
	check(line.is_empty() and not walk.unreachable, "隔墙这一侧原地：返回空但不标记 unreachable")
	for tiny in [Vector2(.4, .4), Vector2(.5, 2.)]:
		line = walk.route(Vector2(.1, .1), Vector2(.3, .3), [], tiny)
		check(line.is_empty() and walk.unreachable, "%s 的房间站不下：应返回空并标记 unreachable" % text(tiny))
	line = walk.route(Vector2(.3, .3), Vector2(.4, .4), [], Vector2(.6, .6))
	check(not walk.unreachable and line.size() == 1 and inside(line[0], Vector2(.6, .6)), "0.6×0.6 的房间：对角线一步走到")


## 固定种子的随机起终点。合法起点走全程并和独立参照比长度；键盘贴着家具滑出来的站位要能出发；
## 起点出界或压在家具里时，先夹回屋内，仍不可站的才跨出来。
func _fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var rooms := [
		[BLOCKS, ROOM, SLITS],
		[[Rect2(2.2, 1.8, 1.6, .9), Rect2(4.6, 3.4, .6, .6), Rect2(3.2, .4, .5, 1.2)], Vector2(6, 5), []],
		[[Rect2(3, 2, 2, 1.5), Rect2(7, 3.5, 2, 1.5), Rect2(0, 5.2, 3, .8), Rect2(5.6, .3, .7, .7)], Vector2(12, 7), []],
		[[Rect2(0, 1.5, 3.6, .6), Rect2(4.2, 1.5, 3.8, .6), Rect2(5, 3.6, 1, 1), Rect2(.5, 3.6, .9, .9)], ROOM, []],
	]
	for room in rooms:
		var blocks: Array = room[0]
		var size: Vector2 = room[1]
		var avoid: Array = room[2]
		var tag := "随机 %s 房间" % text(size)
		var misses := 0
		var inside_furniture := 0
		var hugging := 0
		for n in 200:
			var from := Vector2(rng.randf() * size.x, rng.randf() * size.y)
			var target := Vector2(rng.randf() * (size.x + 2.) - 1., rng.randf() * (size.y + 2.) - 1.)
			var settled := from.clamp(Vector2(.24, .24), size - Vector2(.24, .24))
			if not (inside(settled, size) and clear(settled, blocks)):
				inside_furniture += 1
				var line: PackedVector2Array = walk.route(from, target, blocks, size)
				if walk.unreachable:
					misses += 1
					continue
				if line.is_empty():
					continue
				check(inside(line[0], size) and clear(line[0], blocks) and margin(line[0], blocks, size) >= .02, tag + "：家具里的起点 %s 应先跨到可站处，实际 %s" % [text(from), text(line[0])])
				verify("%s 跨出 %s→%s" % [tag, text(from), text(target)], line[0], line[line.size() - 1], blocks, size, avoid, true)
				continue
			if margin(settled, blocks, size) < NEAR:
				hugging += 1
			verify("%s %s→%s" % [tag, text(from), text(target)], settled, target, blocks, size, avoid, true)
			if walk.unreachable:
				misses += 1
		check(misses == 0, tag + "：%d 条走不到" % misses)
		check(inside_furniture >= 10, tag + "：应有起点落在家具里的样例，实际 %d 条" % inside_furniture)
		check(hugging >= 5, tag + "：应有贴着家具或墙的起点样例，实际 %d 条" % hugging)


## 宽镜头和五个近景镜头下，屏幕点落到地面再投回去要回到原处；朝上的射线给远点并吸回屋内。
func _ground() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = WIDTH
	camera.rotation.x = -TILT
	camera.position = WIDE + camera.basis.z * 10.
	var misses := 0
	for x in range(-2, 11):
		for y in range(-2, 9):
			var p := Vector2(x, y)
			var q: Vector2 = walk.ground(camera, camera.unproject_position(Vector3(p.x, 0, p.y)))
			if q.distance_to(p) > .002:
				misses += 1
	check(misses == 0, "宽镜头 ground 投影有 %d 处偏差超过 2 毫米" % misses)
	for i in 5:
		camera.size = ZOOM[i]
		camera.rotation.x = -PITCH[i]
		camera.position = CLOSE[i] + camera.basis.z * 10.
		var miss := false
		for p in [SPOTS[i], Vector2(.24, .24), Vector2(7.76, 5.76), Vector2(4, 3.85)]:
			var q: Vector2 = walk.ground(camera, camera.unproject_position(Vector3(p.x, 0, p.y)))
			miss = miss or q.distance_to(p) > .002
		check(not miss, "近景 %s ground 投影偏差超过 2 毫米" % STATION[i])
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 55
	camera.rotation = Vector3.ZERO
	camera.position = Vector3(4, 1.6, 3)
	var far: Vector2 = walk.ground(camera, Vector2(640, 0))
	check(is_finite(far.x) and is_finite(far.y), "朝上的射线应给出有限点")
	var tilted: Vector2 = walk.ground(camera, camera.unproject_position(Vector3(5, 0, 1)))
	check(tilted.distance_to(Vector2(5, 1)) < .002, "水平透视镜头 ground 投影偏差超过 2 毫米")
	var line: PackedVector2Array = walk.route(Vector2(4, 3.85), far, BLOCKS)
	check(not walk.unreachable and not line.is_empty() and inside(line[line.size() - 1], ROOM), "朝上的射线应吸回屋内")
	camera.queue_free()


func show(label: String, from: Vector2, target: Vector2, blocks := BLOCKS, size := ROOM) -> void:
	var line: PackedVector2Array = walk.route(from, target, blocks, size)
	print("  %s %s→%s：%d 折点 %.2f 米  %s" % [label, text(from), text(target), line.size(), length_of(from, line), trace(from, line)])


func _finish() -> void:
	if routes > 0:
		check(spent / 1000. / routes < 40., "寻路平均过慢：%.1f 毫秒" % (spent / 1000. / routes))
		check(cold < 1500000, "首次建格过慢：%d 毫秒" % (cold / 1000))
	print("Christmas walk: %d checks, %d failed" % [checks, failed])
	if routes > 0:
		print("  路线 %d 条；首次建格并寻路 %d 毫秒，其余平均 %.2f、最慢 %.2f 毫秒；单条最多 %d 个折点，最大折角 %.0f°；比独立最短参照最多多绕 %.2f 米" % [routes, cold / 1000, spent / 1000. / routes, slowest / 1000., most, sharpest, worst])
		show("门口去西南角", Vector2(4, 5.73), Vector2(.5, 5.65))
		show("北廊到树下", Vector2(3.8, .5), Vector2(6.8, 1.99))
		show("点沙发中间", Vector2(4, 5.73), Vector2(1.9, 1))
		show("衣柜旁南下", Vector2(.6, 2), Vector2(.6, 5.6))
		show("绕餐台进东南角", Vector2(4, 3), Vector2(7.5, 5.7))
		show("树边直走", Vector2(6.3, 2.01), Vector2(7.7, 2.02))
		var slim := [Rect2(2, 2, 1, 1), Rect2(3.7, 2, 1, 1)]
		show("钻 22 厘米缝", Vector2(2.5, 1), Vector2(2.5, 4.6), slim)
		var slit := [Rect2(0, 2.4, 3.5, .6), Rect2(3.99, 2.4, 4.01, .6)]
		show("穿 49 厘米间隙", Vector2(3, 1), Vector2(4, 4.6), slit)
	quit(1 if failed else 0)
