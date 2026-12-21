extends SceneTree
## 四视图版使用独立网格。用原版 Nobi 截面核对脸宽，用侧视图核对耳尖和前伸。
const Studio = preload("res://nobi_study/friends.gd")
const Rabbit = preload("res://nobi_study/nobi.gd")
var failed := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error(message)

# 沿 y 取真实三角边截面的最外（-X）轮廓 x。
func section_x(v: PackedVector3Array, ids: PackedInt32Array, y: float) -> float:
	var edge := INF
	for k in range(0, ids.size(), 3):
		for j in 3:
			var pa := v[ids[k + j]]
			var pb := v[ids[k + (j + 1) % 3]]
			if is_equal_approx(pa.y, pb.y):
				if is_equal_approx(pa.y, y):
					edge = minf(edge, minf(pa.x, pb.x))
				continue
			if (pa.y - y) * (pb.y - y) > 0.0:
				continue
			var t := (y - pa.y) / (pb.y - pa.y)
			edge = minf(edge, lerpf(pa.x, pb.x, t))
	return edge

func _initialize() -> void:
	var mesh: ArrayMesh = Studio.TurnHead
	check(mesh.get_surface_count() == 1, "头耳必须是一张表面")
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	check(v.size() == uv.size() and v.size() == normals.size(), "顶点、法线或耳权重缺失")
	var tip := INF
	var forward := -INF
	var chin := INF
	for i in v.size():
		if not v[i].is_finite() or not normals[i].is_normalized() or not uv[i].is_finite():
			check(false, "顶点或法线异常 %d" % i)
			break
		chin = minf(chin,v[i].y)
		if uv[i].x > .8 and uv[i].y > .01:
			tip = minf(tip,v[i].y)
			forward = maxf(forward,v[i].z * Rabbit.HEAD_DEPTH)
	check(absf(chin - Rabbit.CHEEKS[0].y) < 1.5, "下巴高度偏离 Nobi")
	check(absf(tip + 9.08) < 2.0 and absf(forward - 91.9) < 2.0, "垂耳偏离四视图")
	var worst := 0.
	for ring: Vector3 in Rabbit.CHEEKS:
		if ring.y < -48: continue
		var x := section_x(v,ids,ring.y)
		worst = maxf(worst,absf(x + ring.x))
		check(absf(x + ring.x) < 2., "白耳侧脸宽异常 y=%.1f, x=%.2f" % [ring.y,x])
	print("Bibi: %d vertices / %d triangles, chin %.2f, tip %.2f, reach %.2f, max cheek difference %.2f, %d failed" % [
		v.size(), ids.size()/3, chin, tip, forward, worst, failed])
	quit(1 if failed else 0)
