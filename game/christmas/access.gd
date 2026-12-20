extends RefCounted

## 家园摆设确认前的通行检查。坐标沿用客厅：西北内墙角为原点，X 向东、Y 向南，单位米。
## 判定与客厅 move_friend 的 grow(.24) 一致：玩家中心要离开每件家具和四面墙 0.24 米，
## 间隙恰好 0.48 视为过不去，贴墙摆放不算问题。斜角也按方形膨胀处理，不走圆弧缝隙。
## 做法：家具外扩 0.24 后的边当网格线，格内通行状态一致，再从入口泛洪。
## 40 件家具最多 83×83 格，点击确认时调用在几毫秒以内。

const RADIUS := .24
const EPS := 1e-4
const MAX_SOLID := 40
const MIN_SIZE := Vector2(8., 6.)
const MAX_SIZE := Vector2(14., 10.)
const DOOR_SHARE := .15

## 返回空串表示可用，否则给出一条简短原因。
func validate(size: Vector2, solids: Array, goals: Array, entrance: Vector2) -> String:
	if size.x < MIN_SIZE.x - EPS or size.x > MAX_SIZE.x + EPS:
		return "房间宽应在8到14米"
	if size.y < MIN_SIZE.y - EPS or size.y > MAX_SIZE.y + EPS:
		return "房间深应在6到10米"
	if solids.size() > MAX_SOLID:
		return "家具最多%d件" % MAX_SOLID
	var r := RADIUS
	var left := r
	var right := size.x - r
	var top := r
	var bottom := size.y - r
	if entrance.x < left - EPS or entrance.x > right + EPS \
			or entrance.y < top - EPS or entrance.y > bottom + EPS:
		return "入口不在屋内"
	var n := solids.size()
	var rects: Array[Rect2] = []
	rects.resize(n)
	var xs := PackedFloat64Array([left, right])
	var ys := PackedFloat64Array([top, bottom])
	for k in n:
		if not solids[k] is Rect2:
			return "第%d件家具数据无效" % [k + 1]
		var s: Rect2 = solids[k].abs()
		rects[k] = s
		if _outside(entrance, s) <= r + EPS:
			return "入口被第%d件家具挡住" % [k + 1]
		xs.append(clampf(s.position.x - r, left, right))
		xs.append(clampf(s.end.x + r, left, right))
		ys.append(clampf(s.position.y - r, top, bottom))
		ys.append(clampf(s.end.y + r, top, bottom))
	var m := goals.size()
	for k in m:
		if not goals[k] is Vector2:
			return "第%d个落脚点数据无效" % [k + 1]
		var g: Vector2 = goals[k]
		if g.x < left - EPS or g.x > right + EPS or g.y < top - EPS or g.y > bottom + EPS:
			return "第%d个落脚点不在屋内" % [k + 1]
		for s in rects:
			if _outside(g, s) <= r + EPS:
				return "第%d个落脚点被家具挡住" % [k + 1]
	xs = _unique(xs)
	ys = _unique(ys)
	var nx := xs.size() - 1
	var ny := ys.size() - 1
	var lo := PackedInt32Array()
	lo.resize(4 * n)
	var blocked := PackedByteArray()
	blocked.resize(nx * ny)
	for k in n:
		var s := rects[k]
		var a := _snap(xs, clampf(s.position.x - r, left, right))
		var b := _snap(xs, clampf(s.end.x + r, left, right))
		var c := _snap(ys, clampf(s.position.y - r, top, bottom))
		var d := _snap(ys, clampf(s.end.y + r, top, bottom))
		lo[4 * k] = a
		lo[4 * k + 1] = b
		lo[4 * k + 2] = c
		lo[4 * k + 3] = d
		for i in range(a, b):
			var base := i * ny
			for j in range(c, d):
				blocked[base + j] = 1
	var reach := PackedByteArray()
	reach.resize(nx * ny)
	var start := _cell(xs, entrance.x) * ny + _cell(ys, entrance.y)
	if blocked[start]:
		return "入口被挡住了"
	reach[start] = 1
	var stack := PackedInt32Array([start])
	while stack.size() > 0:
		var p := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		@warning_ignore("integer_division")
		var i := p / ny
		var j := p - i * ny
		if i > 0 and blocked[p - ny] == 0 and reach[p - ny] == 0:
			reach[p - ny] = 1
			stack.push_back(p - ny)
		if i + 1 < nx and blocked[p + ny] == 0 and reach[p + ny] == 0:
			reach[p + ny] = 1
			stack.push_back(p + ny)
		if j > 0 and blocked[p - 1] == 0 and reach[p - 1] == 0:
			reach[p - 1] = 1
			stack.push_back(p - 1)
		if j + 1 < ny and blocked[p + 1] == 0 and reach[p + 1] == 0:
			reach[p + 1] = 1
			stack.push_back(p + 1)
	var reason := ""
	for k in n:
		if not _approachable(reach, xs, ys, nx, ny, lo, k, rects[k]):
			reason = "第%d件家具走不近" % [k + 1]
			break
	if reason == "":
		for k in m:
			var g: Vector2 = goals[k]
			if reach[_cell(xs, g.x) * ny + _cell(ys, g.y)] == 0:
				reason = "第%d个落脚点走不到" % [k + 1]
				break
	# 能走到的面积很小，说明是门口被围住，而不是某一件家具的问题。
	if reason != "" and _area(reach, xs, ys, nx, ny) < DOOR_SHARE * (right - left) * (bottom - top):
		reason = "入口被围住了"
	return reason

## 点到矩形的方形距离：中心离矩形至少这么远才不碰。
func _outside(p: Vector2, s: Rect2) -> float:
	var dx := maxf(maxf(s.position.x - p.x, p.x - s.end.x), 0.)
	var dy := maxf(maxf(s.position.y - p.y, p.y - s.end.y), 0.)
	return maxf(dx, dy)

## 排序并把相差不到 EPS 的网格线并成一条，吃掉浮点误差。
func _unique(values: PackedFloat64Array) -> PackedFloat64Array:
	values.sort()
	var out := PackedFloat64Array([values[0]])
	for i in range(1, values.size()):
		if values[i] > out[out.size() - 1] + EPS:
			out.append(values[i])
	return out

## 把一条外扩边对到网格线下标。
func _snap(arr: PackedFloat64Array, v: float) -> int:
	var i := arr.bsearch(v)
	if i < arr.size() and arr[i] <= v + EPS:
		return i
	return i - 1

## 点所在格的下标，落在网格线上取右侧（下方）一格。
func _cell(arr: PackedFloat64Array, v: float) -> int:
	var i := arr.bsearch(v)
	if i > 0 and (i >= arr.size() or arr[i] > v):
		i -= 1
	return clampi(i, 0, arr.size() - 2)

## 家具至少一面外 0.24 处有能走到的落脚格。
func _approachable(reach: PackedByteArray, xs: PackedFloat64Array, ys: PackedFloat64Array,
		nx: int, ny: int, lo: PackedInt32Array, k: int, s: Rect2) -> bool:
	var a := lo[4 * k]
	var b := lo[4 * k + 1]
	var c := lo[4 * k + 2]
	var d := lo[4 * k + 3]
	var y0 := s.position.y + EPS
	var y1 := s.end.y - EPS
	if b < nx:
		var base := b * ny
		for j in range(c, d):
			if reach[base + j] == 1 and ys[j + 1] > y0 and ys[j] < y1:
				return true
	if a > 0:
		var base := (a - 1) * ny
		for j in range(c, d):
			if reach[base + j] == 1 and ys[j + 1] > y0 and ys[j] < y1:
				return true
	var x0 := s.position.x + EPS
	var x1 := s.end.x - EPS
	if d < ny:
		for i in range(a, b):
			if reach[i * ny + d] == 1 and xs[i + 1] > x0 and xs[i] < x1:
				return true
	if c > 0:
		for i in range(a, b):
			if reach[i * ny + c - 1] == 1 and xs[i + 1] > x0 and xs[i] < x1:
				return true
	return false

func _area(reach: PackedByteArray, xs: PackedFloat64Array, ys: PackedFloat64Array, nx: int, ny: int) -> float:
	var total := 0.
	for i in nx:
		var w := xs[i + 1] - xs[i]
		var base := i * ny
		for j in ny:
			if reach[base + j] == 1:
				total += w * (ys[j + 1] - ys[j])
	return total
