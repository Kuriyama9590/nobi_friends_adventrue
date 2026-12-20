extends RefCounted
## 主河两座木拱桥：桥面、板缝、拱肋、横梁和拱脚石合批成一个网格，桥下地面按邻行还原水面与岸带。
## 只在 terrain.ground_y 开头、_draw_ground 的渲染副本和 town.gd 的桥循环接入。通行掩码、桥位、宽度和路口沿用图纸。
const Kit = preload("res://mill_3d/kit.gd")
const LIP := .012 # 桥面板搭在石路上的厚度，避免与地形共面
const EAVE := .16 # 桥面板外挑，栏杆立在外挑板上
const SLAB := .075 # 底板厚度
const GAP := .018 # 板缝深度
const PLANK := .30 # 板条宽度
const SEAM := .014 # 板缝宽度
const RIB_TOP := .07 # 拱肋顶嵌在底板下的深度，净高从这里起算
const RIB := .30 # 拱顶处拱肋自身的高度，连同 RIB_TOP 决定航道净高
const RIB_W := .20 # 拱肋宽度
const RIB_IN := .36 # 拱肋中线到桥缘的距离
const CHORD_TOP := .06 # 侧弦顶嵌在底板下的深度
const CHORD_H := .22 # 侧弦高度
const TIE_TOP := .065 # 横梁顶嵌入底板的深度
const NEAR := 2.40 # 中心四米航道内的净高目标，船高 2.0
const FAR := 2.25 # 船体探出航道时仍留的净高
const CHANNEL := 4.
const LEAST_RISE := 2.40
const MOST_RISE := 3.50
const GUARD := .05 # 桥面高出两侧地面不足此数时不设栏杆碰撞，桥头路口保持通畅
# 平面位置、宽度和航道中心沿用图纸。flat 是两端与路面齐平的长度。
const MAIN := [
	{"a": Vector2(171, 100), "b": Vector2(203, 100), "width": 5., "channel": 188., "flat": [1.3, 1.6]},
	{"a": Vector2(166, 173), "b": Vector2(205, 173), "width": 3.8, "channel": 185., "flat": [1., 1.]}]
const DECK := [Color("b0703f"), Color("a8683a"), Color("b77a48"), Color("a2603a")]
const SOFFIT := Color("3d2518")
const UNDER := Color("7c4b2e")
const EDGE := Color("6b4128")
const CHORD := Color("8a5a39")
const RIB_INK := Color("7a462f")
const TIE := Color("5f3a27")
const BRACE := Color("985c3b")
const STONE := Color("a2947b")

# 图纸和高度场读入后才量桥。同一座镇只量一次，镇释放后重量的结果不会串用。
static func _spans(town) -> Array:
	if not town.layout.has("bridges") or town._surface.is_empty() or town._heights.is_empty(): return []
	if town.has_meta("river_spans"):return town.get_meta("river_spans")
	var spans := []
	for i in town.layout.bridges.size():
		var made := _prepare(town, i, town.layout.bridges[i])
		if not made.is_empty(): spans.append(made)
	town.set_meta("river_spans",spans)
	return spans

static func _match(town, span: Array) -> Dictionary:
	var a := Vector2(span[1][0], span[1][1])
	for b in _spans(town):
		if b.o == a: return b
	return {}

static func _hit(town, p: Vector2) -> Dictionary:
	for b in _spans(town):
		if not b.box.has_point(p): continue
		var q: Vector2 = p - b.o
		var s := q.dot(b.d)
		if s < 0. or s >= b.length or absf(q.dot(b.n)) > b.reach + .001: continue
		b["s"] = s
		b["t"] = q.dot(b.n)
		return b
	return {}

# 拱顶高度由航道净高反推：四米航道沿全宽按 NEAR，船体探出的部分按 FAR，取两者都要满足的拱。
static func _prepare(town, index: int, span: Array) -> Dictionary:
	var o := Vector2(span[1][0], span[1][1])
	var e := Vector2(span[2][0], span[2][1])
	var width := float(span[3])
	for spec in MAIN:
		if o.distance_to(spec.a) < .01 and e.distance_to(spec.b) < .01 and absf(width - spec.width) < .01:
			return _measure(town, index, spec)
	return {}

static func _measure(town, index: int, spec: Dictionary) -> Dictionary:
	var o: Vector2 = spec.a
	var run: Vector2 = spec.b - o
	var length := run.length()
	var d := run / length
	if absf(d.y) > .001: return {}
	var n := d.orthogonal()
	var res: int = town.res
	var nx: int = town.width * res
	var kind: PackedByteArray = town._surface
	var crow := floori(o.y * res)
	var ccol := floori(spec.channel * res)
	if kind[crow * nx + ccol] != 200: return {}
	var row0 := crow
	while row0 > 0 and kind[(row0 - 1) * nx + ccol] == 200: row0 -= 1
	var row1 := crow
	while row1 < town.depth * res - 1 and kind[(row1 + 1) * nx + ccol] == 200: row1 += 1
	var col0 := ccol
	while col0 > 0 and kind[crow * nx + col0 - 1] == 200: col0 -= 1
	var col1 := ccol
	while col1 < nx - 1 and kind[crow * nx + col1 + 1] == 200: col1 += 1
	if absf((row1 - row0 + 1) / float(res) - float(spec.width)) > .12 or absf((col1 - col0 + 1) / float(res) - length) > .12: return {}
	var north := _shores(kind, nx, res, row0 - 1, ccol, col0 - res, col1 + res, o.x)
	var south := _shores(kind, nx, res, row1 + 1, ccol, col0 - res, col1 + res, o.x)
	if north.is_empty() or south.is_empty(): return {}
	var half := float(spec.width) * .5
	var reach := half + EAVE
	var b := {"index": index, "o": o, "e": spec.b, "d": d, "n": n, "length": length, "half": half, "reach": reach,
		"ribs": [half - RIB_IN, RIB_IN - half], "chords": [reach - .102, .102 - reach],
		"flat": spec.flat, "channel": spec.channel - o.x, "row0": row0, "row1": row1, "col0": col0, "col1": col1,
		"north": north, "south": south, "west": (north[1] + south[1]) * .5, "east": (north[2] + south[2]) * .5,
		"rise": 0.}
	b["box"] = Rect2(Vector2(minf(o.x, spec.b.x), o.y - reach - .001), Vector2(length, reach * 2. + .002))
	var level := INF
	for i in 61:
		var s := lerpf(b.west, b.east, i / 60.)
		level = minf(level, town._bed(o + d * s))
	b["level"] = level
	# 航道内沿桥的全宽逐点量桥腹最低处：四米航道按 NEAR，船体探出的部分按 FAR。
	var need := LEAST_RISE
	var across := ceili(half / .1)
	for i in 121:
		var s:float = b.channel + (i / 120. - .5) * 6.
		var wave := _shape(b, s)
		if wave <= 0.: continue
		var aim:float = NEAR if absf(s - b.channel) <= CHANNEL * .5 + 1e-4 else FAR
		for j in range(-across, across + 1):
			var t:float = clampf(j * .1, -half, half)
			var net:float = _soffit(town, b, s, t) - town._bed(o + d * s + n * t)
			need = maxf(need, (aim - net) / wave)
	if need > MOST_RISE: push_warning("主河桥 %s 净高需要拱顶 %.2f 米" % [str(spec.a), need])
	b["rise"] = clampf(ceilf(need * 20.) / 20., LEAST_RISE, MOST_RISE)
	for side in 2:
		var low: float = b.flat[side]
		var high := length * .5
		for i in 24:
			var mid := (low + high) * .5
			var s := mid if side == 0 else length - mid
			if _shape(b, s) * b.rise < GUARD: low = mid
			else: high = mid
		b["guard_%d" % side] = low if side == 0 else length - low
	var feet := []
	for t: float in b.ribs:
		for side in 2:
			var s := length * .5
			var step := .05 * (-1. if side == 0 else 1.)
			while s > 0. and s < length and _surface(town, b, s, t) - RIB_TOP - _thickness(s / length) > town._bed(o + d * s + n * t): s += step
			feet.append(Vector2(s, t))
	b["feet"] = feet
	b["ts"] = _split(-reach, reach, o.y, .8)
	b["inner"] = _split(.03 - reach, reach - .03, o.y, .8)
	b["ss"] = _split(0., length, o.x, .4)
	return b

# 邻行上从航道中心向两岸扫到岸带外缘：岸带起点、水面起点、水面终点、岸带终点，单位为沿桥的米数。
static func _shores(kind: PackedByteArray, nx: int, res: int, row: int, mid: int, low: int, high: int, ox: float) -> PackedFloat32Array:
	var base := row * nx
	if kind[base + mid] != 150: return PackedFloat32Array()
	var col := mid
	while col > low and kind[base + col - 1] == 150: col -= 1
	var open := col
	while col > low and (kind[base + col - 1] == 150 or kind[base + col - 1] == 100): col -= 1
	if col == low: return PackedFloat32Array()
	var west := col
	col = mid
	while col < high and kind[base + col + 1] == 150: col += 1
	var shut := col + 1
	while col < high and (kind[base + col + 1] == 150 or kind[base + col + 1] == 100): col += 1
	if col == high: return PackedFloat32Array()
	return PackedFloat32Array([west / float(res) - ox, open / float(res) - ox, shut / float(res) - ox, (col + 1) / float(res) - ox])

# 区间内保留整米格线，其余等分到不超过 step。
static func _split(from: float, to: float, origin: float, step: float) -> PackedFloat32Array:
	var marks := PackedFloat32Array([from, to])
	for g in range(ceili(origin + from), floori(origin + to) + 1): marks.append(float(g) - origin)
	marks.sort()
	var out := PackedFloat32Array([from])
	for i in marks.size() - 1:
		var a := marks[i]
		var z := marks[i + 1]
		if z - a < 1e-4: continue
		var parts := maxi(1, ceili((z - a) / step))
		for j in range(1, parts + 1): out.append(a + (z - a) * j / parts)
	return out

# 两端各有一段与路面齐平，随后按余弦坡起拱，坡脚与拱顶的坡度都为零。
static func _shape(b: Dictionary, s: float) -> float:
	var edge := minf(s, b.length - s)
	var flat: float = b.flat[0 if s < b.length * .5 else 1]
	var wave := sin(clampf((edge - flat) / (b.length * .5 - flat), 0., 1.) * PI * .5)
	return wave * wave

# 拱肋在航道和船体探出的范围内保持最薄，向拱脚逐渐加厚。
static func _thickness(u: float) -> float:
	return RIB + .22 * smoothstep(.16, .42, absf(u - .5))

# 中线基准：岸上跟随原地面，水面段取整段最低的水面。
static func _level(town, b: Dictionary, s: float) -> float:
	var wet := smoothstep(b.west - .6, b.west + .6, s) * (1. - smoothstep(b.east - .6, b.east + .6, s))
	return lerpf(town._bed(b.o + b.d * s), b.level, wet)

# 桥面顶。两端逐点落在原地面上，横向剖面从西端渐变到东端。
static func _surface(town, b: Dictionary, s: float, t: float) -> float:
	var u:float = s / b.length
	var side := lerpf(town._bed(b.o + b.n * t), town._bed(b.e + b.n * t), u) - lerpf(town._bed(b.o), town._bed(b.e), u)
	return _level(town, b, s) + side + _shape(b, s) * b.rise + LIP

# 桥面高度，含栏杆立足的外挑板；不在桥上返回 NAN。
static func height(town, p: Vector2) -> float:
	var b := _hit(town, p)
	if b.is_empty(): return NAN
	return _surface(town, b, b.s, b.t)

# 该点正上方桥腹最低处离水面的高度，拱肋、侧弦和底板按网格的实际深度算；不在桥下返回 INF。
static func clearance(town, p: Vector2) -> float:
	var b := _hit(town, p)
	if b.is_empty(): return INF
	return _soffit(town, b, b.s, b.t) - town._bed(p)

# 桥腹在该处的最低高度：底板底，落位处再取拱肋底或侧弦底。
static func _soffit(town, b: Dictionary, s: float, t: float) -> float:
	var low := _surface(town, b, s, t) - SLAB
	for r: float in b.ribs:
		if absf(t - r) <= RIB_W * .5: low = minf(low, _surface(town, b, s, r) - RIB_TOP - _thickness(s / b.length))
	for c: float in b.chords:
		if absf(t - c) <= .09: low = minf(low, _surface(town, b, s, c) - CHORD_TOP - CHORD_H)
	return low

# 渲染副本：桥板下面按两侧邻行还原岸带和水面。原始通行掩码不动。
static func paint(town, surface: PackedByteArray) -> PackedByteArray:
	var spans := _spans(town)
	if spans.is_empty(): return surface
	var res: int = town.res
	var nx: int = town.width * res
	var out := surface.duplicate()
	for b in spans:
		var across := float(b.row1 + 2 - b.row0)
		for row in range(b.row0, b.row1 + 1):
			var f:float = (row + 1 - b.row0) / across
			var west := lerpf(b.north[0], b.south[0], f)
			var open := lerpf(b.north[1], b.south[1], f)
			var shut := lerpf(b.north[2], b.south[2], f)
			var east := lerpf(b.north[3], b.south[3], f)
			for col in range(b.col0, b.col1 + 1):
				var s:float = col / float(res) - b.o.x
				var kind := 200
				if s >= west: kind = 100
				if s >= open: kind = 150
				if s >= shut: kind = 100
				if s >= east: kind = 200
				out[row * nx + col] = kind
	return out

# 栏杆可建区间里，栏杆和碰撞共用高出地面的区间。桥头和路口不设。
static func guard(town, span: Array, start: Vector2, dir: Vector2, run: Vector2) -> Vector2:
	var b := _match(town, span)
	if b.is_empty(): return run
	var low := maxf(run.x, b.guard_0)
	var high := minf(run.y, b.guard_1)
	if high - low < .3: return Vector2.ZERO
	town._barrier(PackedVector2Array([start + dir * low, start + dir * high]))
	return Vector2(low, high)

static func build(town, span: Array) -> void:
	var b := _match(town, span)
	if b.is_empty(): return
	var k := Kit.new()
	_planks(k, town, b)
	_slab(k, town, b)
	for t: float in b.ribs: _band(k, town, b, t, RIB_W, .25, true)
	for t: float in b.chords: _band(k, town, b, t, .18, .5, false)
	_ties(k, town, b)
	_braces(k, town, b)
	_feet(k, town, b)
	k.bake(town).name = "RiverArch_%d" % b.index

static func _at(b: Dictionary, s: float, t: float, y: float) -> Vector3:
	var p: Vector2 = b.o + b.d * s + b.n * t
	return Vector3(p.x, y, p.y)

# 法线背离 out 时交换对角，四边形的面始终朝外。
static func _face(k, a: Vector3, v: Vector3, c: Vector3, d: Vector3, ink: Color, out: Vector3) -> void:
	if (d - a).cross(v - a).dot(out) < 0.: k.quad(a, d, c, v, ink)
	else: k.quad(a, v, c, d, ink)

# 板条顺坡铺设，相邻板条之间是闭合的 V 形缝，缝底仍由底板兜住。
static func _planks(k, town, b: Dictionary) -> void:
	var reach: float = b.reach
	for i in ceili(b.length / PLANK):
		var s0 := i * PLANK
		var s1 := minf(s0 + PLANK, b.length)
		var a := s0 + SEAM * .5
		var z := s1 - SEAM * .5
		var ink: Color = DECK[(i * 7 + b.index * 3) % DECK.size()]
		var dark := ink.darkened(.24)
		for j in b.ts.size() - 1:
			var t0: float = b.ts[j]
			var t1: float = b.ts[j + 1]
			_face(k, _at(b, a, t0, _surface(town, b, a, t0)), _at(b, a, t1, _surface(town, b, a, t1)),
				_at(b, z, t1, _surface(town, b, z, t1)), _at(b, z, t0, _surface(town, b, z, t0)), ink, Vector3.UP)
			if i > 0:
				_face(k, _at(b, s0, t0, _surface(town, b, s0, t0) - GAP), _at(b, s0, t1, _surface(town, b, s0, t1) - GAP),
					_at(b, a, t1, _surface(town, b, a, t1)), _at(b, a, t0, _surface(town, b, a, t0)), dark, Vector3(-b.d.x, .39, -b.d.y))
			if s1 < b.length:
				_face(k, _at(b, z, t0, _surface(town, b, z, t0)), _at(b, z, t1, _surface(town, b, z, t1)),
					_at(b, s1, t1, _surface(town, b, s1, t1) - GAP), _at(b, s1, t0, _surface(town, b, s1, t0) - GAP), dark, Vector3(b.d.x, .39, b.d.y))
		for hand: float in [-1., 1.]:
			var t := reach * hand
			_face(k, _at(b, a, t, _surface(town, b, a, t)), _at(b, z, t, _surface(town, b, z, t)),
				_at(b, z, t, _surface(town, b, z, t) - SLAB), _at(b, a, t, _surface(town, b, a, t) - SLAB), EDGE, Vector3(b.n.x, 0., b.n.y) * hand)
		# 桥头的端头只露出路面上一线，仍要封口。
		if i == 0 or s1 >= b.length:
			var s := a if i == 0 else z
			var out: Vector3 = Vector3(b.d.x, 0., b.d.y) * (-1. if i == 0 else 1.)
			for j in b.ts.size() - 1:
				_face(k, _at(b, s, b.ts[j], _surface(town, b, s, b.ts[j])), _at(b, s, b.ts[j + 1], _surface(town, b, s, b.ts[j + 1])),
					_at(b, s, b.ts[j + 1], _surface(town, b, s, b.ts[j + 1]) - SLAB), _at(b, s, b.ts[j], _surface(town, b, s, b.ts[j]) - SLAB), EDGE, out)

# 底板兜住板缝，底面是船上看得到的桥腹。侧面比侧弦外皮内缩，只在板缝尽头露出一线。
static func _slab(k, town, b: Dictionary) -> void:
	for i in b.ss.size() - 1:
		var s0: float = b.ss[i]
		var s1: float = b.ss[i + 1]
		for j in b.inner.size() - 1:
			var t0: float = b.inner[j]
			var t1: float = b.inner[j + 1]
			_face(k, _at(b, s0, t0, _surface(town, b, s0, t0) - GAP - .004), _at(b, s0, t1, _surface(town, b, s0, t1) - GAP - .004),
				_at(b, s1, t1, _surface(town, b, s1, t1) - GAP - .004), _at(b, s1, t0, _surface(town, b, s1, t0) - GAP - .004), SOFFIT, Vector3.UP)
			_face(k, _at(b, s0, t0, _surface(town, b, s0, t0) - SLAB), _at(b, s0, t1, _surface(town, b, s0, t1) - SLAB),
				_at(b, s1, t1, _surface(town, b, s1, t1) - SLAB), _at(b, s1, t0, _surface(town, b, s1, t0) - SLAB), UNDER, Vector3.DOWN)
		for hand: float in [-1., 1.]:
			var t:float = (b.reach - .03) * hand
			_face(k, _at(b, s0, t, _surface(town, b, s0, t) - GAP), _at(b, s1, t, _surface(town, b, s1, t) - GAP),
				_at(b, s1, t, _surface(town, b, s1, t) - SLAB), _at(b, s0, t, _surface(town, b, s0, t) - SLAB), EDGE, Vector3(b.n.x, 0., b.n.y) * hand)

# 竖立矩形截面沿桥面扫掠：拱肋贴着底板，厚度向拱脚加大；侧弦是桥侧的弧形包边。
static func _band(k, town, b: Dictionary, t: float, width: float, step: float, rib: bool) -> void:
	var marks := _split(0., b.length, b.o.x, step)
	var out := Vector3(b.n.x, 0., b.n.y)
	var parts: Array = [RIB_INK, RIB_INK.darkened(.2), RIB_INK.lightened(.07), RIB_INK.darkened(.1)] if rib else [CHORD, CHORD.darkened(.24), CHORD.lightened(.09), CHORD.darkened(.08)]
	for i in marks.size() - 1:
		var s0: float = marks[i]
		var s1: float = marks[i + 1]
		var drop0 := _thickness(s0 / b.length) if rib else CHORD_H
		var drop1 := _thickness(s1 / b.length) if rib else CHORD_H
		var top0 := _surface(town, b, s0, t) - (RIB_TOP if rib else CHORD_TOP)
		var top1 := _surface(town, b, s1, t) - (RIB_TOP if rib else CHORD_TOP)
		var west := out * width * .5
		var a := _at(b, s0, t, top0)
		var v := _at(b, s1, t, top1)
		var low0 := top0 - drop0
		var low1 := top1 - drop1
		_face(k, a - west, a + west, v + west, v - west, parts[0], Vector3.UP)
		_face(k, a - west + Vector3.UP * (low0 - top0), a + west + Vector3.UP * (low0 - top0), v + west + Vector3.UP * (low1 - top1), v - west + Vector3.UP * (low1 - top1), parts[1], Vector3.DOWN)
		_face(k, a - west, v - west, v - west + Vector3.UP * (low1 - top1), a - west + Vector3.UP * (low0 - top0), parts[2], -out)
		_face(k, a + west, v + west, v + west + Vector3.UP * (low1 - top1), a + west + Vector3.UP * (low0 - top0), parts[3], out)

# 横梁架在两道拱肋上，两端没入肋内。
static func _ties(k, town, b: Dictionary) -> void:
	var s := 1.2
	while s < b.length - 1.:
		var rib: float = b.ribs[0]
		k.beam(_at(b, s, -rib, _surface(town, b, s, -rib) - TIE_TOP - .08), _at(b, s, rib, _surface(town, b, s, rib) - TIE_TOP - .08), .14, .16, TIE)
		s += 2.

# 拱肋够厚的两端加交叉斜撑，拱顶下方保持通透。
static func _braces(k, town, b: Dictionary) -> void:
	var rib: float = b.ribs[0] - .02
	var s := 1.2
	while s + 2. < b.length - 1.:
		var middle := s + 1.
		if _thickness(middle / b.length) >= .4:
			var a := _at(b, s, -rib, _surface(town, b, s, -rib) - RIB_TOP - _thickness(s / b.length) * .5)
			var v := _at(b, s, rib, _surface(town, b, s, rib) - RIB_TOP - _thickness(s / b.length) * .5)
			var c := _at(b, s + 2., rib, _surface(town, b, s + 2., rib) - RIB_TOP - _thickness((s + 2.) / b.length) * .5)
			var d := _at(b, s + 2., -rib, _surface(town, b, s + 2., -rib) - RIB_TOP - _thickness((s + 2.) / b.length) * .5)
			k.beam(a, c, .08, .08, BRACE)
			k.beam(v, d, .08, .08, BRACE)
		s += 2.

# 拱脚石墩围住拱肋入地的一截，顶面留在桥面板之下。
static func _feet(k, town, b: Dictionary) -> void:
	for foot: Vector2 in b.feet:
		var at := _at(b, foot.x, foot.y, 0.)
		var cap := minf(town._bed(Vector2(at.x, at.z)) + .22, _surface(town, b, foot.x, foot.y) - .1)
		k.box(Vector3(at.x, cap - .3, at.z), Vector3(.46, .6, .42), STONE)
