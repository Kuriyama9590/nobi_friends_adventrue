extends SceneTree
# 独立验收（只读 town 接口）：门前可站、墙中部内外/角落向内不穿墙、拱门巷/糖窗巷双向0.15m全程扫。
# 依据：docs/磨坊镇/街巷试排/街巷.json、docs/磨坊镇/五版/量尺表.md。不改游戏文件与逻辑。
const N_HOUSES := 81; const STEP := 0.15; const EPS := 0.03
const ALLEYS := [{"name": "拱门巷", "xy": [Vector2(48.6, 103.73333333333333), Vector2(48.6, 86.8), Vector2(48.6, 83.0), Vector2(48.6, 78.11428571428571)]}, {"name": "糖窗巷", "xy": [Vector2(120.4, 101.0), Vector2(120.4, 91.0), Vector2(120.4, 89.5), Vector2(122.6, 87.3), Vector2(122.6, 82.9)]}]
var G := {"data": [], "door": [], "wall": [], "untested": [], "alley": [], "stats": []}; var ok_door := 0; var ok_wall := 0; var ok_corner := 0; var max_dy := 0.0
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	if not ResourceLoader.exists("res://mill_hills/hills.tscn"):
		G.data.append("缺少 res://mill_hills/hills.tscn"); _finish(); return
	var town = load("res://mill_hills/hills.tscn").instantiate()
	if town == null:
		G.data.append("实例化为空"); _finish(); return
	root.add_child(town); await process_frame; await process_frame
	_test_town(town); town.queue_free(); _finish()
func _finish() -> void:
	var bad: int = G.data.size() + G.door.size() + G.wall.size() + G.alley.size()
	print("=== hills_clearance | 门前可站 %d | 墙探针 %d | 角探针 %d | 巷最大高差 %.3fm ===" % [ok_door, ok_wall, ok_corner, max_dy])
	for g in [["FAIL", "接口/数据", G.data], ["FAIL", "门前不可站/停靠异常(非穿墙类，含邻屋/水边)", G.door], ["FAIL", "穿墙(墙中部内外/角落向内)", G.wall], ["UNTESTED", "墙/角起点不可站或薄壁(邻屋/水边等，不计穿墙)", G.untested], ["FAIL", "两巷双向0.15m全程扫", G.alley]]:
		_report(g[0], g[1], g[2])
	for s in G.stats: print("  " + s)
	print("RESULT: %s (fails=%d, untested=%d)" % ["FAIL" if bad > 0 else "PASS", bad, G.untested.size()]); quit(1 if bad > 0 else 0)
func _report(kind: String, title: String, items: Array) -> void:
	if items.is_empty():
		print("OK  | %s: 0" % title); return
	print("%s | %s: %d" % [kind, title, items.size()])
	var limit:=items.size() if kind=="UNTESTED" else mini(items.size(),12)
	for i in limit: print("  - " + str(items[i]))
	if items.size()>limit: print("  ... 其余 %d 项省略" % (items.size()-limit))
func _test_town(town) -> void:
	for m in ["walkable", "ground_y", "move_step"]:
		if not town.has_method(m): G.data.append("town 缺少 %s()" % m)
	if not G.data.is_empty(): return
	var houses = town.get("houses")
	if not (houses is Array):
		G.data.append("town.houses 非 Array"); return
	if houses.size() != N_HOUSES: G.data.append("town.houses=%d，期望 %d" % [houses.size(), N_HOUSES])
	for h in houses:
		if not (h is Dictionary):
			G.data.append("houses 含非 Dictionary 项"); continue
		var id := str(h.get("id", "?")); var stop = h.get("stop"); var pts := _clean(h.get("outline", PackedVector2Array()))
		var a2 := _area2(pts) if pts.size() >= 3 else 0.0
		if pts.size() < 3 or absf(a2) < 1e-6: G.data.append("%s outline 顶点不足或面积为零" % id)
		else: _test_walls(town, id, pts, 1.0 if a2 > 0.0 else -1.0)
		if typeof(stop) != TYPE_VECTOR2: G.data.append("%s stop 非 Vector2" % id)
		else: _test_stop(town, id, stop, pts if pts.size() >= 3 else PackedVector2Array())
	for al in ALLEYS: _test_alley(town, al)
func _test_stop(town, id: String, stop: Vector2, pts: PackedVector2Array) -> void:
	if not pts.is_empty() and Geometry2D.is_point_in_polygon(stop, pts):
		G.door.append("%s 停靠点在自身轮廓内(%.2f,%.2f)" % [id, stop.x, stop.y]); return
	var ok := bool(town.walkable(stop)); var gy := float(town.ground_y(stop))
	if ok and is_finite(gy): ok_door += 1
	else: G.door.append("%s (%.2f,%.2f) 可站=%s 地面高=%s（邻屋/水边/障碍等非穿墙类）" % [id, stop.x, stop.y, str(ok), str(gy)])
func _test_walls(town, id: String, pts: PackedVector2Array, orient: float) -> void:
	var n := pts.size()
	for i in n:
		var a := pts[i]; var b := pts[(i + 1) % n]; var e := b - a
		if e.length_squared() < 1e-10:
			G.untested.append("%s 墙%d 退化" % [id, i]); continue
		var nin := _in(e, orient); var mid := (a + b) * 0.5; var tag := "%s 墙%d" % [id, i]
		if _probe(town, pts, tag, mid - nin * 0.55, nin * 1.1, false) > 0: ok_wall += 1
		if _probe(town, pts, tag, mid + nin * 0.55, -nin * 1.1, true) > 0: ok_wall += 1
	for i in n:
		var v := pts[i]; var pv := pts[(i - 1 + n) % n]; var nx := pts[(i + 1) % n]
		var r1 := pv - v; var r2 := nx - v; var d := _in(v - pv, orient) + _in(nx - v, orient)
		if d.length_squared() < 1e-8 or r1.length_squared() < 1e-10 or r2.length_squared() < 1e-10:
			G.untested.append("%s 角%d 退化/共线" % [id, i]); continue
		d = d.normalized()
		var off := clampf(0.50 / maxf(sin(absf(r1.angle_to(r2)) * 0.5), 0.25), 0.7, 2.0)
		if _probe(town, pts, "%s 角%d" % [id, i], v - d * off, d * (off + 0.55), false) > 0: ok_corner += 1
func _probe(town, pts: PackedVector2Array, tag: String, p: Vector2, move: Vector2, from_in: bool) -> int:
	if Geometry2D.is_point_in_polygon(p, pts) != from_in:
		G.untested.append("%s 起点(%.2f,%.2f)不在预期侧(薄壁/贴角)" % [tag, p.x, p.y]); return 0
	if not from_in and not bool(town.walkable(p)):
		G.untested.append("%s 起点(%.2f,%.2f)不可站(邻屋/水边/窄凹角等，非穿墙)" % [tag, p.x, p.y]); return 0
	var q: Vector2 = town.move_step(p, move)
	if not (_hit(pts, p, q) or (Geometry2D.is_point_in_polygon(q, pts) != from_in)): return 1
	G.wall.append("%s %s 起(%.2f,%.2f) 止(%.2f,%.2f)" % [tag, "内→外穿墙" if from_in else "外→内穿墙", p.x, p.y, q.x, q.y]); return -1
func _test_alley(town, al: Dictionary) -> void:
	var name := str(al["name"])
	for rev in [false, true]:
		var dn := "逆行" if rev else "顺行"; var order: Array = al["xy"].duplicate()
		if rev: order.reverse()
		var steps := 0; var bad := 0; var listed := 0
		var p0: Vector2 = order[0]; var gy_prev := float(town.ground_y(p0))
		if not is_finite(gy_prev):
			G.alley.append("%s %s 起点地面高无效" % [name, dn]); bad += 1
		if not bool(town.walkable(p0)):
			G.alley.append("%s %s 起点(%.2f,%.2f)不可站" % [name, dn, p0.x, p0.y]); bad += 1
		for si in range(order.size() - 1):
			var a: Vector2 = order[si]; var b: Vector2 = order[si + 1]; var length := a.distance_to(b)
			if length < 1e-9:
				continue
			var count := maxi(1, int(ceil(length / STEP - 1e-6)))
			for k in range(1, count + 1):
				var p := a.lerp(b, minf(float(k - 1) * STEP / length, 1.0)); var target := a.lerp(b, minf(float(k) * STEP / length, 1.0))
				steps += 1; var gy := float(town.ground_y(target))
				if is_finite(gy):
					max_dy = maxf(max_dy, absf(gy - gy_prev)); gy_prev = gy
				var q: Vector2 = town.move_step(p, target - p); var wok := bool(town.walkable(target))
				if q.distance_to(target) > EPS or not wok or not is_finite(gy):
					bad += 1
					if listed < 3:
						G.alley.append("%s %s 步%d 目标(%.2f,%.2f) 到达偏差=%.3f 可站=%s 地面高=%s 实到(%.2f,%.2f)" % [name, dn, steps, target.x, target.y, q.distance_to(target), str(wok), str(gy), q.x, q.y]); listed += 1
		G.stats.append("%s %s: %d 步(≤0.15m)，异常 %d" % [name, dn, steps, bad])
func _clean(ol: PackedVector2Array) -> PackedVector2Array:
	var pts: PackedVector2Array = ol.duplicate()
	while pts.size() > 1 and pts[0].distance_to(pts[pts.size() - 1]) < 1e-5: pts.remove_at(pts.size() - 1)
	return pts
func _area2(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		var next := pts[(i + 1) % pts.size()]; s += pts[i].x * next.y - next.x * pts[i].y
	return s
func _in(e: Vector2, o: float) -> Vector2: return Vector2(-e.y, e.x).normalized() * o
func _hit(pts: PackedVector2Array, a: Vector2, b: Vector2) -> bool:
	for i in pts.size():
		if Geometry2D.segment_intersects_segment(a, b, pts[i], pts[(i + 1) % pts.size()]) != null: return true
	return false
