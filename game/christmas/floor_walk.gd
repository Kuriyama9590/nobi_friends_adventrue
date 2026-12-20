extends RefCounted

## 点地步行：给矩形房间算一条贴着地面的步行折线。只做平面几何，不碰场景、角色和输入。
## 坐标是全局米，以室内西北角为原点，x 向东、y 向南，对应 Vector2 的两个分量（世界的 x、z）。
## 可站位的口径与 Home._clear()、move_friend() 和 access.validate() 一致：脚心离墙 EDGE，不进外扩 PAD 的家具，
## 家具间隙大于 .48 就算能过。
##
##	var walk := FloorWalk.new()
##	var line := walk.route(points[i], walk.ground(camera, pos), BLOCKS)
##	for p in line: 每帧朝 p 走一步，进了约 .025 就换下一个，最后一步按剩余距离缩短。
##
## route(from, target, furniture, size)：size 是室内净空，默认 8×6 即圣诞小屋，家具传未外扩的 Rect2。
## 折线不含起点、含终点，原地返回空。落点在屋外或家具里时，吸到离它最近的可站位置。
## 路线分两层。先在家具外再让出 KEEP 的宽裕范围里走，拐弯抹成圆弧；宽裕范围里走不到、送不到精确落点，
## 或者要多绕很多时，改走只按可站口径的精确一层，窄缝照样能穿。真走不到（被家具隔开）返回空，unreachable 为 true。
## 起点压在家具外扩区里时（例如沙发上的站位），第一个折点是从家具里跨出的最近合法点，
## 这一步 move_friend() 自己走不出来，要由调用方插值送过去。

const EDGE := .24   # 脚底占位直径 .48，脚心离墙
const PAD := .24    # 家具外扩，与 Home._clear() 相同
const CELL := .05   # 宽裕一层的格子边长
const KEEP := .12   # 宽裕一层绕行时额外让出的余量，不小于单步上限，跟着走不会在家具角上卡住
const NEAR := .03   # 吸附出来的落点离墙和外扩边至少留的距离
const SKIN := .006  # 精确一层拉直时离外扩边的余量，窄缝里也留得住
const GAP := .005   # 判定可站的最小余量
const SOFT := .06   # 转角圆弧尽量保留的余量
const CUT := .30    # 转角圆弧最多提前多少米开始拐
const ARRIVE := .03 # 起点到落点不足这个距离视为原地
## 落点旁边多远内得有宽裕格，宽裕一层才送得到：余量 KEEP 加上格心量化最多偏出的两格。
const REACH := KEEP + CELL * 2. + .01

## 最近一次 route() 没有可达路线时为 true：终点被家具隔开，或整间没有可站的位置。
var unreachable := false

static var _grids := {}

class Grid:
	var star := AStarGrid2D.new()
	var cols := 0
	var rows := 0
	var area := Rect2()
	var grown: Array[Rect2] = []
	var free := PackedByteArray()
	var pad := KEEP  # 绕行余量
	var near := NEAR # 全程至少留的余量
	var cell := CELL # 均匀格边长；精确格为 0，改用 xs、ys 网格线
	var xs := PackedFloat64Array()
	var ys := PackedFloat64Array()


## 已知可站的脚底坐标（回程、从家具旁选出的站位）不能再按屏幕点击吸附。
## 例如原点正好在墙角时，吸附后的距离会沿两轴各多出三厘米。
func route_exact(from: Vector2, target: Vector2, furniture: Array, size: Vector2) -> PackedVector2Array:
	var corners = _layers(furniture,size)[2]
	var line := route(from,target,furniture,size)
	if corners.sound(from,line,target): return line
	line = corners.detour(from,target)
	unreachable = line.is_empty() and from.distance_to(target)>=.025
	return line


func route(from: Vector2, target: Vector2, furniture: Array, size: Vector2 = Vector2(8, 6)) -> PackedVector2Array:
	unreachable = false
	if not (_finite(from) and _finite(target)):
		return PackedVector2Array()
	var layers := _layers(furniture, size)
	var wide: Grid = layers[0]
	var exact: Grid = layers[1]
	if wide.area.size.x < .06 or wide.area.size.y < .06:
		unreachable = true
		return PackedVector2Array()
	var line := PackedVector2Array()
	var start := _clamp(from, wide.area, 0.)
	if not _roomy(start, wide, 0.):
		start = _exit(start, wide, exact)
		if start.x == INF:
			unreachable = true
			return PackedVector2Array()
		line.append(start)
	elif start.distance_to(target)>.05:
		# 键盘贴着家具停步后，先退出窄边再转向。避免沿整条沙发边擦行。
		for rect in wide.grown:
			if _depth(start,rect)>=.002: continue
			var normal := start-start.clamp(rect.position,rect.end)
			if normal.is_zero_approx(): normal = (start-rect.get_center()).normalized().snapped(Vector2.ONE)
			var step := _clamp(start+normal.normalized()*.009,wide.area,0.)
			if step.distance_to(start)>.004 and _within(step,wide) and layers[2].clear_segment(start,step):
				start = step
				line.append(step)
				break
	var goals := _goals(_clamp(target, wide.area, NEAR), wide, exact)
	if goals.is_empty():
		unreachable = true
		return line
	if start.distance_to(goals[0][0]) <= ARRIVE + 1e-6:
		return line
	var best := PackedVector2Array()
	var shortest := INF
	for goal in goals:
		var sketch := _deliver(wide, exact, start, goal)
		if sketch.is_empty():
			continue
		var length := _length(start, sketch)
		if length < shortest:
			best = sketch
			shortest = length
	if best.is_empty():
		best = layers[2].detour(start,goals[0][0])
	if best.is_empty():
		unreachable = true
		return line
	_tidy(wide, start, best)
	var smooth := _round(wide, start, best)
	if not _sound(wide, start, smooth):
		smooth = best if _sound(wide, start, best) else PackedVector2Array()
	if smooth.is_empty():
		smooth = layers[2].detour(start,goals[0][0])
	if smooth.is_empty():
		unreachable = true
		return line
	line.append_array(smooth)
	return line


## 屏幕点落到 y=0 的地面，返回 (x, z)。射线朝上或几乎水平时给一个远处的点，交给 route() 吸到墙边。
func ground(camera: Camera3D, screen: Vector2) -> Vector2:
	var o := camera.project_ray_origin(screen)
	var d := camera.project_ray_normal(screen)
	var t := 40.
	if d.y < -.0001:
		t = clampf(-o.y / d.y, 0., 40.)
	return Vector2(o.x + d.x * t, o.z + d.z * t)


func _layers(furniture: Array, size: Vector2) -> Array:
	var key := "%s|%s" % [size, furniture]
	if _grids.has(key):
		return _grids[key]
	if _grids.size() >= 12:
		_grids.clear()
	var corners := preload("res://christmas/clearance.gd").new()
	corners.prepare(furniture,size)
	_grids[key] = [_wide(furniture, size), _exact(furniture, size), corners]
	return _grids[key]


static func _grown(furniture: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b in furniture:
		out.append((b as Rect2).grow(PAD))
	return out


## 宽裕一层：均匀格，压到家具 KEEP 余量内的格子整体封死，折点都留在余量之外。
func _wide(furniture: Array, size: Vector2) -> Grid:
	var g := Grid.new()
	g.area = Rect2(EDGE, EDGE, size.x - EDGE * 2., size.y - EDGE * 2.)
	g.grown = _grown(furniture)
	g.cols = maxi(floori((g.area.size.x + 1e-6) / CELL), 0)
	g.rows = maxi(floori((g.area.size.y + 1e-6) / CELL), 0)
	if g.cols < 1 or g.rows < 1:
		g.cols = 0
		g.rows = 0
		return g
	g.free.resize(g.cols * g.rows)
	g.free.fill(1)
	g.star.region = Rect2i(0, 0, g.cols, g.rows)
	g.star.cell_size = Vector2(CELL, CELL)
	g.star.offset = g.area.position
	g.star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.star.update()
	for r in g.grown:
		var zone := r.grow(KEEP)
		var i0 := maxi(floori((zone.position.x - EDGE) / CELL), 0)
		var i1 := mini(ceili((zone.end.x - EDGE) / CELL) - 1, g.cols - 1)
		var j0 := maxi(floori((zone.position.y - EDGE) / CELL), 0)
		var j1 := mini(ceili((zone.end.y - EDGE) / CELL) - 1, g.rows - 1)
		if i1 < i0 or j1 < j0:
			continue
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				g.free[j * g.cols + i] = 0
		g.star.fill_solid_region(Rect2i(i0, j0, i1 - i0 + 1, j1 - j0 + 1))
	return g


## 精确一层：照 access.validate 的做法，拿外扩 .24 的边当网格线切格，格内通行状态一致，只按可站口径封格。
func _exact(furniture: Array, size: Vector2) -> Grid:
	var g := Grid.new()
	g.area = Rect2(EDGE, EDGE, size.x - EDGE * 2., size.y - EDGE * 2.)
	g.grown = _grown(furniture)
	g.cell = 0.
	g.pad = SKIN
	g.near = GAP
	if g.area.size.x < .06 or g.area.size.y < .06:
		return g
	var xs := PackedFloat64Array([g.area.position.x, g.area.end.x])
	var ys := PackedFloat64Array([g.area.position.y, g.area.end.y])
	for r in g.grown:
		xs.append(clampf(r.position.x, g.area.position.x, g.area.end.x))
		xs.append(clampf(r.end.x, g.area.position.x, g.area.end.x))
		ys.append(clampf(r.position.y, g.area.position.y, g.area.end.y))
		ys.append(clampf(r.end.y, g.area.position.y, g.area.end.y))
	g.xs = _unique(xs)
	g.ys = _unique(ys)
	g.cols = g.xs.size() - 1
	g.rows = g.ys.size() - 1
	g.free.resize(g.cols * g.rows)
	g.free.fill(1)
	g.star.region = Rect2i(0, 0, g.cols, g.rows)
	g.star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	g.star.update()
	for r in g.grown:
		var a := _seek(g.xs, clampf(r.position.x, g.area.position.x, g.area.end.x))
		var b := _seek(g.xs, clampf(r.end.x, g.area.position.x, g.area.end.x))
		var c := _seek(g.ys, clampf(r.position.y, g.area.position.y, g.area.end.y))
		var d := _seek(g.ys, clampf(r.end.y, g.area.position.y, g.area.end.y))
		if b <= a or d <= c:
			continue
		for j in range(c, d):
			for i in range(a, b):
				g.free[j * g.cols + i] = 0
		g.star.fill_solid_region(Rect2i(a, c, b - a, d - c))
	return g


## 排序并把相差不到 1e-6 的网格线并成一条，吃掉浮点误差。
static func _unique(values: PackedFloat64Array) -> PackedFloat64Array:
	values.sort()
	var out := PackedFloat64Array([values[0]])
	for i in range(1, values.size()):
		if values[i] > out[out.size() - 1] + 1e-6:
			out.append(values[i])
	return out


## 把一条外扩边对到网格线下标。
static func _seek(lines: PackedFloat64Array, v: float) -> int:
	var i := lines.bsearch(v)
	if i < lines.size() and lines[i] <= v + 1e-6:
		return i
	return i - 1


## 候选终点 [落点, 宽裕格, 精确格]，由近到远；没有可站位置时为空。宽裕格够不着时记 (-1, -1)，只走精确一层。
func _goals(t: Vector2, wide: Grid, exact: Grid) -> Array:
	var spots := PackedVector2Array([t])
	if not _roomy(t, wide, NEAR):
		spots = _push(t, wide, .08)
		if spots.is_empty():
			# 四边都贴墙之类的死角：退到离 t 最近的空格里面
			var near := _around(exact, t)
			if near.is_empty():
				return []
			var box := _box(exact, near[0])
			spots = PackedVector2Array([t.clamp(box.position + Vector2(NEAR, NEAR), box.end - Vector2(NEAR, NEAR))])
	var out := []
	for e in spots:
		out.append([e, _near_wide(wide, e), _cell(exact, e)])
	return out


## 离 p 最近的宽裕格；隔着 KEEP 余量够不着时为 (-1, -1)。
static func _near_wide(g: Grid, p: Vector2) -> Vector2i:
	var near := _around(g, p)
	if near.is_empty() or _center(g, near[0]).distance_to(p) > REACH:
		return Vector2i(-1, -1)
	return near[0]


## 起点压在家具里：先跨出到最近的合法点，优先选旁边就有宽裕格的；找不到返回 (INF, INF)。
static func _exit(start: Vector2, wide: Grid, exact: Grid) -> Vector2:
	var outs := _push(start, wide, INF)
	for e in outs:
		if _near_wide(wide, e).x >= 0:
			return e
	if not outs.is_empty():
		return outs[0]
	var near := _around(exact, start)
	if near.is_empty():
		return Vector2(INF, INF)
	var box := _box(exact, near[0])
	return start.clamp(box.position + Vector2(NEAR, NEAR), box.end - Vector2(NEAR, NEAR))


## 落点压在家具外扩区里或贴边时，沿四条边各给几个 NEAR 之外的点，由近到远；距离相差不超过 tie 的算并列。
static func _push(t: Vector2, g: Grid, tie: float) -> PackedVector2Array:
	var pairs := []
	for r in g.grown:
		if not r.grow(NEAR).has_point(t):
			continue
		var xs := _spread(t.x, r.position.x, r.end.x)
		var ys := _spread(t.y, r.position.y, r.end.y)
		# 每条边优先投影到点下，只有投影也被挡住才尝试两端。
		for y in [r.position.y - NEAR, r.end.y + NEAR]:
			for x in xs:
				if _offer(pairs, Vector2(x, y), t, g) and x==xs[0]: break
		for x in [r.position.x - NEAR, r.end.x + NEAR]:
			for y in ys:
				if _offer(pairs, Vector2(x, y), t, g) and y==ys[0]: break
	if pairs.is_empty():
		return PackedVector2Array()
	pairs.sort_custom(func(u, v): return u[0] < v[0])
	var out := PackedVector2Array()
	for pair in pairs:
		if pair[0] > pairs[0][0] + tie:
			break
		out.append(pair[1])
	return out


## 一条边上取三个点：落点的投影，加上两端各缩进一点的点；太短的边只取投影。
static func _spread(v: float, lo: float, hi: float) -> PackedFloat64Array:
	var out := PackedFloat64Array([clampf(v, lo, hi)])
	if hi - lo > .1:
		_add(out, lo + .04)
		_add(out, hi - .04)
	return out


static func _add(out: PackedFloat64Array, x: float) -> void:
	for y in out:
		if absf(x - y) < .02:
			return
	out.append(x)


static func _offer(pairs: Array, c: Vector2, t: Vector2, g: Grid) -> bool:
	if c.distance_to(t) > .001 and _roomy(c, g, NEAR):
		pairs.append([c.distance_to(t), c])
		return true
	return false


## 先送进宽裕一层的路线。它走不到或送不到精确落点时改走精确一层；两边都通时，精确一层明显更短才改走它。
func _deliver(wide: Grid, exact: Grid, start: Vector2, goal: Array) -> PackedVector2Array:
	var e: Vector2 = goal[0]
	var easy := PackedVector2Array()
	if goal[1].x >= 0:
		easy = _travel(wide, start, e, goal[1])
	var landed := not easy.is_empty() and easy[easy.size() - 1].distance_to(e) < 1e-4
	var gap := start.distance_to(e)
	if landed and _length(start, easy) <= gap * 1.3 + .5:
		return easy
	var thin := _travel(exact, start, e, goal[2])
	if thin.is_empty():
		return easy
	if not landed:
		return thin
	# 窄处的余量够宽就愿意抄近路，只剩一条细缝就得多省不少路才钻。
	var share := .85 if _narrowest(exact, start, thin) >= .1 else .7
	return thin if _length(start, thin) <= _length(start, easy) * share else easy


func _travel(g: Grid, start: Vector2, e: Vector2, gc: Vector2i) -> PackedVector2Array:
	if _straight(g, start, e):
		return PackedVector2Array([e])
	if gc.x < 0 or g.cols < 1:
		return PackedVector2Array()
	if g.cell == 0.:
		return _thread(g, start, e, gc)
	var here := _cell(g, start)
	var choices: Array[Vector2i] = []
	if _free(g, here):
		choices.append(here)
	else:
		choices = _around(g, start)
	for sc in choices.slice(0, 4):
		var line := _sketch(g, start, sc, e, gc)
		if not line.is_empty():
			return line
	return PackedVector2Array()


## 宽裕一层：A* 给出格心序列，从起点开始拉直，末尾换成精确落点。
func _sketch(g: Grid, start: Vector2, sc: Vector2i, e: Vector2, gc: Vector2i) -> PackedVector2Array:
	var ids: Array = g.star.get_id_path(sc, gc)
	if ids.is_empty():
		return PackedVector2Array()
	var pts := PackedVector2Array()
	for id in ids:
		pts.append(_center(g, id))
	var loose := _cell(g, start) != sc  # 起点在家具余量里，要先接到空格
	var line := _pull(g, pts[0] if loose else start, pts)
	if loose and (line.is_empty() or not _straight(g, start, line[0])):
		if not _open(g, start, pts[0], g.near, [], _hug(g, start, pts[0])):
			return PackedVector2Array()
		line.insert(0, pts[0])
	if line.is_empty():
		return PackedVector2Array([e]) if _open(g, start, e, g.near, [], _hug(g, start, e)) else PackedVector2Array()
	return _arrive(g, line, e)


## 精确一层：A* 给出格子序列，相邻两格共享边的中点连成折线，再拉直、接上精确落点。
func _thread(g: Grid, start: Vector2, e: Vector2, gc: Vector2i) -> PackedVector2Array:
	var here := _cell(g, start)
	if not _free(g, here):
		var near := _around(g, start)
		if near.is_empty():
			return PackedVector2Array()
		here = near[0]
	var ids: Array = g.star.get_id_path(here, gc)
	if ids.is_empty():
		return PackedVector2Array()
	var pts := PackedVector2Array()
	for k in range(1, ids.size()):
		var a: Vector2i = ids[k - 1]
		var b: Vector2i = ids[k]
		if a.x != b.x:
			pts.append(Vector2(g.xs[maxi(a.x, b.x)], (g.ys[a.y] + g.ys[a.y + 1]) * .5))
		else:
			pts.append(Vector2((g.xs[a.x] + g.xs[a.x + 1]) * .5, g.ys[maxi(a.y, b.y)]))
	var line := _pull(g, start, pts)
	if line.is_empty():
		return PackedVector2Array([e]) if _open(g, start, e, g.near, [], _hug(g, start, e)) else PackedVector2Array()
	return _arrive(g, line, e)


## 末尾能直接接上精确落点就换上去，接不到就经最后一格再接过去。
static func _arrive(g: Grid, line: PackedVector2Array, e: Vector2) -> PackedVector2Array:
	var last := line[line.size() - 1]
	if line.size() >= 2 and _straight(g, line[line.size() - 2], e):
		line[line.size() - 1] = e
	elif _open(g, last, e, g.near):
		line.append(e)
	return line


## 贪心拉直：每次接到沿途都留有本层余量的最远一点。
static func _pull(g: Grid, start: Vector2, pts: PackedVector2Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	var at := start
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _open(g, at, pts[j], g.pad):
			j -= 1
		line.append(pts[j])
		at = pts[j]
		i = j
	return line


## 直走的条件：全程至少留本层的 near，去掉两端各 .25 米后中段仍留本层的 pad，
## 路过时贴着家具长距离蹭过去的不算。起终点自己就在某件家具的余量里时，这件家具只要求 near；
## 贴到 near 以内的，只要求不穿进去，键盘贴着家具滑出来的站位才走得出去。
static func _straight(g: Grid, a: Vector2, b: Vector2) -> bool:
	var relax := _close(g, a, b)
	var hug := _hug(g, a, b)
	if not _open(g, a, b, g.near, relax, hug):
		return false
	var d := a.distance_to(b)
	if d < .5:
		return true
	var u := (b - a) / d
	return _open(g, a + u * .25, b - u * .25, g.pad, relax, hug)


## a 或 b 落在本层绕行余量里的家具。
static func _close(g: Grid, a: Vector2, b: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in g.grown:
		var wide := r.grow(g.pad)
		if wide.has_point(a) or wide.has_point(b):
			out.append(r)
	return out


## a 或 b 贴在本层最低余量里的家具，连同它们在这一段里至少要保持的余量：不超出两个端点自己已有的余量。
static func _hug(g: Grid, a: Vector2, b: Vector2) -> Dictionary:
	var out := {}
	for r in g.grown:
		var tight := r.grow(g.near - 1e-4)
		if tight.has_point(a) or tight.has_point(b):
			out[r] = minf(g.near, minf(_depth(a, r), _depth(b, r)))
	return out


## 收尾：终点刚在家具角后时，路线会先冲到角后的格心再折回来。相邻两段夹角超过 120° 的，
## 把中间的折点沿前一段往回挪，挪到刚够转过去的地方；挪不动的保持原样。
static func _tidy(g: Grid, start: Vector2, line: PackedVector2Array) -> void:
	for k in range(1, line.size()):
		var p := line[k - 2] if k >= 2 else start
		var v := line[k - 1]
		var q := line[k]
		var a := v - p
		var b := q - v
		if a.length() < .03 or b.length() < .03 or a.normalized().dot(b.normalized()) > -.5:
			continue
		for step in range(1, 20):
			var w := p.lerp(v, step * .05)
			if _apart(g, w) and _straight(g, w, q):
				line[k - 1] = w
				break


## 折点仍在本层的绕行余量之外。
static func _apart(g: Grid, p: Vector2) -> bool:
	for r in g.grown:
		if _depth(p, r) < g.pad - 1e-6:
			return false
	return true


## 把折点换成圆弧，偏得很小的折点直接去掉。
func _round(g: Grid, start: Vector2, line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var prev := start
	var hug := _hug(g, start, start)
	var i := 0
	while i < line.size():
		var cur := line[i]
		if cur.distance_to(prev) < .004:
			i += 1
			continue
		if i == line.size() - 1:
			out.append(cur)
			break
		var a := cur - prev
		var b := line[i + 1] - cur
		if b.length() < .004:
			i += 1
			continue
		var bow := absf(a.angle_to(b)) * a.length() * b.length() / (a.length() + b.length())
		if bow < .015 and _open(g, prev, line[i + 1], g.near, [], hug if prev == start else {}):
			i += 1
			continue
		var arc := _arc(g, prev, cur, line[i + 1])
		if arc.is_empty():
			out.append(cur)
			prev = cur
		else:
			out.append_array(arc)
			prev = arc[arc.size() - 1]
		i += 1
	return out


## 圆弧用 2～3 段弦代替，先按 SOFT 留余量，留不出就缩短弧长，再不行退到本层最低余量，仍不行保留尖角。
static func _arc(g: Grid, a0: Vector2, v: Vector2, b0: Vector2) -> PackedVector2Array:
	var a := v - a0
	var b := b0 - v
	var u := a.normalized()
	var w := b.normalized()
	var tau := absf(u.angle_to(w))
	if tau < .03 or tau > 2.4:  # 掉头一样的急转弯保持尖角，免得弧上的点挤成毫米级
		return PackedVector2Array()
	var reach := minf(CUT, minf(a.length(), b.length()) * .45)
	var bis := (w - u).normalized()
	var n := clampi(ceili(tau / (PI / 6.)), 2, 3)
	for gap in [SOFT, g.near]:
		var d := reach
		while d >= .03:
			var r := d / tan(tau * .5)
			var o := v + bis * (r / cos(tau * .5))
			var p0 := v - u * d
			var p1 := v + w * d
			var pts := PackedVector2Array([p0])
			var from := (p0 - o).angle()
			var sweep := wrapf((p1 - o).angle() - from, -PI, PI)
			for k in range(1, n):
				pts.append(o + Vector2.from_angle(from + sweep * k / n) * r)
			pts.append(p1)
			if _chain(g, pts, gap):
				return pts
			d *= .62
	return PackedVector2Array()


## 折线逐段每 .02 米核对一次：全程都能按 Home 的口径站立。起点由调用方给，顶着墙、贴着家具站也算数，
## 所以第一段对起点贴着的家具只要求不穿进去。
static func _sound(g: Grid, start: Vector2, line: PackedVector2Array) -> bool:
	if line.is_empty():
		return false
	var hug := _hug(g, start, start)
	var at := start
	for i in line.size():
		var p := line[i]
		var n := maxi(1, ceili(p.distance_to(at) / .02))
		for k in range(n + 1):
			var q := at.lerp(p, float(k) / n)
			if not _within(q, g):
				return false
			for r in g.grown:
				if _depth(q, r) < (hug[r] - 1e-6 if i == 0 and hug.has(r) else GAP - 1e-6):
					return false
		at = p
	return true


## 折线上离外扩家具最近的余量。
static func _narrowest(g: Grid, start: Vector2, line: PackedVector2Array) -> float:
	var least := INF
	var at := start
	for p in line:
		var n := maxi(1, ceili(p.distance_to(at) / .02))
		for k in range(n + 1):
			var q := at.lerp(p, float(k) / n)
			for r in g.grown:
				least = minf(least, _depth(q, r))
		at = p
	return least


static func _length(start: Vector2, line: PackedVector2Array) -> float:
	var at := start
	var total := 0.
	for p in line:
		total += at.distance_to(p)
		at = p
	return total


## 离 at 最近的空格，由近到远。先找到头一圈有空格的环，连同外面一环一起按距离排序，供并列比较。
static func _around(g: Grid, at: Vector2) -> Array[Vector2i]:
	if g.cols < 1 or g.rows < 1:
		return []
	var mid := _cell(g, at)
	var found: Array[Vector2i] = []
	var hit := -1
	for ring in maxi(g.cols, g.rows) * 2 + 2:
		var ring_cells: Array[Vector2i] = []
		for k in range(-ring, ring + 1):
			_take(ring_cells, g, mid.x + k, mid.y - ring)
			if ring > 0:
				_take(ring_cells, g, mid.x + k, mid.y + ring)
		for k in range(-ring + 1, ring):
			_take(ring_cells, g, mid.x - ring, mid.y + k)
			_take(ring_cells, g, mid.x + ring, mid.y + k)
		if ring_cells.is_empty():
			if hit >= 0:
				break
			continue
		if hit < 0:
			hit = ring
		elif ring > hit + 1:
			break
		found.append_array(ring_cells)
	found.sort_custom(func(u: Vector2i, v: Vector2i) -> bool: return _center(g, u).distance_squared_to(at) < _center(g, v).distance_squared_to(at))
	return found


static func _take(out: Array[Vector2i], g: Grid, x: int, y: int) -> void:
	if _free(g, Vector2i(x, y)):
		out.append(Vector2i(x, y))


static func _free(g: Grid, id: Vector2i) -> bool:
	return id.x >= 0 and id.y >= 0 and id.x < g.cols and id.y < g.rows and g.free[id.y * g.cols + id.x] == 1


## 点所在的格。均匀格按边长算；精确格落在网格线上取右侧（下方）一格，与 access.validate 相同。
static func _cell(g: Grid, p: Vector2) -> Vector2i:
	if g.cell > 0.:
		return Vector2i(floori((p.x - g.area.position.x) / g.cell), floori((p.y - g.area.position.y) / g.cell))
	return Vector2i(_line(g.xs, p.x), _line(g.ys, p.y))


static func _line(lines: PackedFloat64Array, v: float) -> int:
	var i := lines.bsearch(v)
	if i > 0 and (i >= lines.size() or lines[i] > v):
		i -= 1
	return clampi(i, 0, lines.size() - 2)


static func _center(g: Grid, id: Vector2i) -> Vector2:
	var box := _box(g, id)
	return (box.position + box.end) * .5


static func _box(g: Grid, id: Vector2i) -> Rect2:
	if g.cell > 0.:
		return Rect2(g.area.position + Vector2(id) * g.cell, Vector2(g.cell, g.cell))
	return Rect2(g.xs[id.x], g.ys[id.y], g.xs[id.x + 1] - g.xs[id.x], g.ys[id.y + 1] - g.ys[id.y])


static func _chain(g: Grid, pts: PackedVector2Array, gap: float) -> bool:
	for k in range(1, pts.size()):
		if not _open(g, pts[k - 1], pts[k], gap):
			return false
	return true


## 线段全程离每件外扩家具至少 gap，两端脚心在范围内。relax 里的家具只要求本层的 near，
## hug 里的只要求不比两端已有的余量更贴，并且不穿进去。
static func _open(g: Grid, a: Vector2, b: Vector2, gap: float, relax := [], hug := {}) -> bool:
	if not _within(a, g) or not _within(b, g):
		return false
	for r in g.grown:
		var e := (g.near if relax.has(r) else gap) - 1e-6
		if hug.has(r):
			e = hug[r] - 1e-6
		if maxf(a.x, b.x) + e < r.position.x or minf(a.x, b.x) - e > r.end.x \
				or maxf(a.y, b.y) + e < r.position.y or minf(a.y, b.y) - e > r.end.y:
			continue
		if _seg_rect(a, b, r) < e or (hug.has(r) and _crosses(a, b, r)):
			return false
	return true


## 点离墙和每件外扩家具都至少 gap。
static func _roomy(p: Vector2, g: Grid, gap: float) -> bool:
	if not _within(p, g):
		return false
	var e := gap - 1e-6
	if p.x < g.area.position.x + e or p.y < g.area.position.y + e or p.x > g.area.end.x - e or p.y > g.area.end.y - e:
		return false
	for r in g.grown:
		if _depth(p, r) < e:
			return false
	return true


static func _within(p: Vector2, g: Grid) -> bool:
	return p.x >= g.area.position.x - 1e-6 and p.y >= g.area.position.y - 1e-6 and p.x <= g.area.end.x + 1e-6 and p.y <= g.area.end.y + 1e-6


## 点到矩形边的距离，点在矩形里为负。
static func _depth(p: Vector2, r: Rect2) -> float:
	if r.has_point(p):
		return -minf(minf(p.x - r.position.x, r.end.x - p.x), minf(p.y - r.position.y, r.end.y - p.y))
	return p.distance_to(p.clamp(r.position, r.end))


## 线段是否穿进矩形内部。贴着边走、从边上出发向外走都不算。
static func _crosses(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var p := r.position
	var q := r.end
	return Geometry2D.segment_intersects_segment(a, b, p, Vector2(q.x, p.y)) != null \
		or Geometry2D.segment_intersects_segment(a, b, Vector2(q.x, p.y), q) != null \
		or Geometry2D.segment_intersects_segment(a, b, q, Vector2(p.x, q.y)) != null \
		or Geometry2D.segment_intersects_segment(a, b, Vector2(p.x, q.y), p) != null


## 线段到矩形的距离，穿进去或贴边时为 0。
static func _seg_rect(a: Vector2, b: Vector2, r: Rect2) -> float:
	var p := r.position
	var q := r.end
	var c := Vector2(q.x, p.y)
	var d := Vector2(p.x, q.y)
	if Geometry2D.segment_intersects_segment(a, b, p, c) != null or Geometry2D.segment_intersects_segment(a, b, c, q) != null \
			or Geometry2D.segment_intersects_segment(a, b, q, d) != null or Geometry2D.segment_intersects_segment(a, b, d, p) != null:
		return 0.
	var best := minf(a.distance_to(a.clamp(p, q)), b.distance_to(b.clamp(p, q)))
	for v in [p, c, q, d]:
		best = minf(best, v.distance_to(Geometry2D.get_closest_point_to_segment(v, a, b)))
	return best


static func _clamp(p: Vector2, area: Rect2, gap: float) -> Vector2:
	return p.clamp(area.position + Vector2(gap, gap), area.end - Vector2(gap, gap))


static func _finite(p: Vector2) -> bool:
	return is_finite(p.x) and is_finite(p.y)
