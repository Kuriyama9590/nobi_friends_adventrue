extends SceneTree
# 独立验收（只读 town 接口，不改游戏）：复刻 hills_clearance.gd 的墙/角探针枚举取全部 untested 项，逐个打印编号、原点、实际侧与真实阻挡（类别或邻栋 id）。
# 再从附近可站处用 town.move_step 连续实走向原点（每步≤0.095m，单次调用即原子步），逐步检查不穿自身墙、不翻越阻挡。
# 结论三类：原方向可验证（站到原点后跑原方向）/ 起点受阻仅能实走到边界（原点没站到，不算原点通过）/ 仍未验证。无效点不作起点。
const N_HOUSES := 81; const SUB := 0.095; const R := 0.4
const K_ORI := "原方向可验证"; const K_EDGE := "起点受阻仅能实走到边界"; const K_NONE := "仍未验证"
var U: Array[Dictionary] = []; var bad: Array[String] = []; var kind: Dictionary = {K_ORI: [], K_EDGE: [], K_NONE: []}
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var town: Node = load("res://mill_hills/hills.tscn").instantiate()
	if town == null: bad.append("hills.tscn 实例化为空"); _finish(); return
	root.add_child(town); await process_frame; await process_frame
	for m in ["walkable", "ground_y", "move_step"]:
		if not town.has_method(m): bad.append("town 缺少 %s()" % m)
	if bad.is_empty(): _collect(town)
	var by: Dictionary = {}
	for u in U: by[u["why"]] = int(by.get(u["why"], 0)) + 1
	print("=== hills_edges | 复刻旧测试 untested=%d | 构成 %s ===" % [U.size(), str(by)])
	for i in U.size(): _one(town, i)
	_finish()
func _finish() -> void:
	if U.size()!=19:bad.append("旧起点基线应为 19，实际 %d，需检查清单变化" % U.size())
	if not kind[K_NONE].is_empty():bad.append("仍有未到达的边界")
	print("SUMMARY | %s %d | %s %d | %s %d | 合计 %d" % [K_ORI, kind[K_ORI].size(), K_EDGE, kind[K_EDGE].size(), K_NONE, kind[K_NONE].size(), U.size()])
	for g in [["FAIL", "实走穿墙/越障或接口", bad], ["UNTESTED", K_NONE, kind[K_NONE]]]: _report(g[0], g[1], g[2])
	print("RESULT: %s (fails=%d, 原方向已验证 %d/%d；PASS 仅指实走未发现穿墙越障)" % ["FAIL" if bad.size() > 0 else "PASS", bad.size(), kind[K_ORI].size(), U.size()]); quit(1 if bad.size() > 0 else 0)
func _report(k: String, title: String, items: Array) -> void:
	if items.is_empty(): print("OK   | %s: 0" % title); return
	print("%s | %s: %d" % [k, title, items.size()])
	for i in items.size(): print("  - " + str(items[i]))
func _collect(town: Node) -> void:
	var houses: Variant = town.get("houses")
	if not (houses is Array): bad.append("town.houses 非 Array"); return
	if houses.size() != N_HOUSES: bad.append("town.houses=%d，期望 %d" % [houses.size(), N_HOUSES])
	for h in houses:
		if not (h is Dictionary): bad.append("houses 含非 Dictionary 项"); continue
		var id := str(h.get("id", "?")); var pts := _clean(h.get("outline", PackedVector2Array())); var a2: float = _area2(pts)
		if pts.size() < 3 or abs(a2) < 1e-6: continue
		var o := 1.0 if a2 > 0.0 else -1.0; var n := pts.size()
		for i in n:
			var a := pts[i]; var b := pts[(i + 1) % n]; var e := b - a
			if e.length_squared() < 1e-10: _add("%s 墙%d" % [id, i], "墙退化(零长边)", a, Vector2.ZERO, pts, id, false); continue
			var nin := _in(e, o); var mid := (a + b) * 0.5
			_probe(town, pts, "%s 墙%d" % [id, i], mid - nin * 0.55, nin * 1.1, false, id)
			_probe(town, pts, "%s 墙%d" % [id, i], mid + nin * 0.55, -nin * 1.1, true, id)
		for i in n:
			var v := pts[i]; var pv := pts[(i - 1 + n) % n]; var nx := pts[(i + 1) % n]
			var r1 := pv - v; var r2 := nx - v; var d := _in(v - pv, o) + _in(nx - v, o)
			if d.length_squared() < 1e-8 or r1.length_squared() < 1e-10 or r2.length_squared() < 1e-10:
				_add("%s 角%d" % [id, i], "角退化/共线", v, Vector2.ZERO, pts, id, false); continue
			d = d.normalized()
			var off: float = clamp(0.50 / max(sin(abs(r1.angle_to(r2)) * 0.5), 0.25), 0.7, 2.0)
			_probe(town, pts, "%s 角%d" % [id, i], v - d * off, d * (off + 0.55), false, id)
func _probe(town: Node, pts: PackedVector2Array, tag: String, p: Vector2, mv: Vector2, from_in: bool, id: String) -> void:
	if Geometry2D.is_point_in_polygon(p, pts) != from_in: _add(tag, "起点不在预期侧(期望%s)" % ("内" if from_in else "外"), p, mv, pts, id, from_in); return
	if not from_in and not bool(town.call("walkable", p)): _add(tag, "起点不可站", p, mv, pts, id, from_in)
func _add(tag: String, why: String, p: Vector2, mv: Vector2, pts: PackedVector2Array, id: String, fin: bool) -> void:
	U.append({"tag": tag, "why": why, "p": p, "mv": mv, "pts": pts, "id": id, "fin": fin})
func _one(town: Node, i: int) -> void:
	var u: Dictionary = U[i]; var p: Vector2 = u["p"]; var pts: PackedVector2Array = u["pts"]; var mv: Vector2 = u["mv"]; var tag: String = u["tag"]
	var inside := Geometry2D.is_point_in_polygon(p, pts)
	# 保留毫米位，避免 N02 墙7 的 71.325 在日志与厘米表中向相反方向舍入。
	var head := "#%02d %s | %s | 原点(%.3f,%.3f) 实际侧=%s | 阻挡: %s" % [i + 1, tag, u["why"], p.x, p.y, "内" if inside else "外", _block(town, str(u["id"]), pts, p)]
	var best: Dictionary = {}; var hit: Dictionary = {}
	for s in _starts(town, p, mv):
		var w := _walk(town, pts, tag, s, p)
		if not bool(w["clean"]): continue
		if float(w["gap"]) <= 1e-4 and mv != Vector2.ZERO and _stand(town, p): hit = w; break
		if best.is_empty() or float(w["ming"]) < float(best["ming"]): best = w
	if not hit.is_empty():
		var hs: Vector2 = hit["s"]
		var q: Vector2 = town.call("move_step", p, mv); var q2: Vector2 = town.call("move_step", p, -mv)
		var pierce := _hit(pts, p, q) or Geometry2D.is_point_in_polygon(q, pts) != inside; var enter := _hit(pts, p, q2) or Geometry2D.is_point_in_polygon(q2, pts)
		if pierce or enter: bad.append("%s 原点(%.2f,%.2f) 原方向%s 反向%s 止(%.2f,%.2f)/(%.2f,%.2f)" % [tag, p.x, p.y, "穿墙" if pierce else "ok", "进入" if enter else "ok", q.x, q.y, q2.x, q2.y])
		kind[K_ORI].append(tag)
		print("%s\n     %s: 从(%.2f,%.2f)实走%d次站到原点；原方向止(%.2f,%.2f)%s；反向(向墙)止(%.2f,%.2f)%s" % [head, K_ORI, hs.x, hs.y, hit["steps"], q.x, q.y, " 穿墙FAIL" if pierce else " 未穿墙", q2.x, q2.y, " 进入FAIL" if enter else " 未进入"])
	elif not best.is_empty():
		var hs: Vector2 = best["s"]; var hc: Vector2 = best["cur"]
		kind[K_EDGE].append(tag)
		print("%s\n     %s: 从(%.2f,%.2f)调用move_step %d次、位移%.2fm%s，最近距原点%.2fm，停在(%.2f,%.2f)，逐步未穿墙未越障；原点%s，原方向未验证" % [head, K_EDGE, hs.x, hs.y, best["steps"], float(best["moved"]), "(达120次上限)" if bool(best["cap"]) else "", float(best["ming"]), hc.x, hc.y, "不可站" if not _stand(town, p) else "可站但实走无法到达"])
	else:
		kind[K_NONE].append(tag); print("%s\n     %s: 6m 内无可站起点，或实走中穿墙越障(见FAIL)" % [head, K_NONE])
func _walk(town: Node, pts: PackedVector2Array, tag: String, s: Vector2, p: Vector2) -> Dictionary:
	var side := Geometry2D.is_point_in_polygon(s, pts); var cur := s; var steps := 0; var stale := 0; var ming: float = s.distance_to(p)
	while cur.distance_to(p) > 1e-4 and steps < 120 and stale < 3:
		var prev := cur; cur = town.call("move_step", cur, (p - cur).limit_length(SUB)); steps += 1
		stale = stale + 1 if cur.distance_to(prev) < 1e-5 else 0; ming = min(ming, cur.distance_to(p))
		if _hit(pts, prev, cur) or Geometry2D.is_point_in_polygon(cur, pts) != side or not _stand(town, cur):
			bad.append("%s 实走穿墙/越障 (%.2f,%.2f)→(%.2f,%.2f) 目标原点(%.2f,%.2f)" % [tag, prev.x, prev.y, cur.x, cur.y, p.x, p.y]); return {"clean": false, "s": s, "cur": cur, "steps": steps, "gap": 9.0, "ming": 9.0}
	return {"clean": true, "s": s, "cur": cur, "steps": steps, "gap": cur.distance_to(p), "ming": ming, "moved": s.distance_to(cur), "cap": steps >= 120}
func _starts(town: Node, p: Vector2, mv: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []; var back: Vector2 = -mv.normalized() if mv != Vector2.ZERO else Vector2.ZERO
	for r in range(1, 41):
		for k in 16:
			var dir: Vector2 = back if (k == 0 and back != Vector2.ZERO) else Vector2.RIGHT.rotated(TAU * k / 16.0); var q := p + dir * (r * 0.15)
			if not _stand(town, q): continue
			var apart := true
			for c in out:
				if c.distance_to(q) < 0.3: apart = false
			if apart: out.append(q)
			if out.size() >= 3: return out
	return out
func _stand(town: Node, p: Vector2) -> bool: return bool(town.call("walkable", p)) and is_finite(float(town.call("ground_y", p)))
func _block(town: Node, own: String, pts: PackedVector2Array, p: Vector2) -> String:
	if Geometry2D.is_point_in_polygon(p, pts): return "自身轮廓内"
	if _touch(p, pts): return "自身0.4m缓冲"
	var w := int(town.get("width")); var d := int(town.get("depth")); var res := int(town.get("res")); var surf: Variant = town.get("_surface")
	if p.x < R or p.y < R or p.x >= w - R or p.y >= d - R: return "地图边界"
	if surf is PackedByteArray and not surf.is_empty():
		var i := floori(p.y * res) * w * res + floori(p.x * res); var dy := 2 * w * res
		if surf[i] == 150 or surf[i - 2] == 150 or surf[i + 2] == 150 or surf[i - dy] == 150 or surf[i + dy] == 150: return "水面"
	for h in town.get("houses"):
		var id := str(h.get("id", "?"))
		if id != own and _touch(p, h.get("outline", PackedVector2Array())): return "邻栋%s %s" % [id, "轮廓内" if Geometry2D.is_point_in_polygon(p, h["outline"]) else "0.4m缓冲"]
	var fx: Variant = town.get("outlines")
	if fx is Dictionary:
		for k in fx:
			if _touch(p, fx[k]): return "固定物%s %s" % [str(k), "轮廓内" if Geometry2D.is_point_in_polygon(p, fx[k]) else "0.4m缓冲"]
	var lay: Variant = town.get("layout")
	if lay is Dictionary:
		for t in lay.get("trees", []):
			var tp := Vector2(t[0], t[1])
			if _touch(p, PackedVector2Array([tp + Vector2(.16, .16), tp + Vector2(-.16, .16), tp - Vector2(.16, .16), tp + Vector2(.16, -.16)])): return "树(%.2f,%.2f)" % [tp.x, tp.y]
	return "无(可站)" if bool(town.call("walkable", p)) else "未知(walkable=false)"
func _touch(p: Vector2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(p, poly): return true
	for j in poly.size():
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, poly[j - 1], poly[j])) < .15999: return true
	return false
func _hit(pts: PackedVector2Array, a: Vector2, b: Vector2) -> bool:
	for i in pts.size():
		if Geometry2D.segment_intersects_segment(a, b, pts[i], pts[(i + 1) % pts.size()]) != null: return true
	return false
func _clean(ol: PackedVector2Array) -> PackedVector2Array:
	var pts: PackedVector2Array = ol.duplicate()
	while pts.size() > 1 and pts[0].distance_to(pts[pts.size() - 1]) < 1e-5: pts.remove_at(pts.size() - 1)
	return pts
func _area2(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		var nx := pts[(i + 1) % pts.size()]; s += pts[i].x * nx.y - nx.x * pts[i].y
	return s
func _in(e: Vector2, o: float) -> Vector2: return Vector2(-e.y, e.x).normalized() * o
