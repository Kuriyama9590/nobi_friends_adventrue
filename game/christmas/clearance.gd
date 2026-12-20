extends RefCounted

## 只在平滑路线走不到玩家点选的空地时启用。沿家具四角建立可见图，
## 每次仅接入两个临时点。换房或确认布置后清空，空房不会预先建图。
const RADIUS := .24
var graph: AStar2D
var barriers: Array[Rect2] = []
var size := Vector2.ZERO

func prepare(blocks: Array, span: Vector2) -> void:
	graph = null
	size = span
	barriers.clear()
	for r in blocks: barriers.append(r.grow(RADIUS))

func clear_segment(a: Vector2, b: Vector2, buffer:=0.) -> bool:
	var d := b-a
	for barrier in barriers:
		var r := barrier
		if buffer>0.:
			if maxf(a.x,b.x)+buffer<r.position.x or minf(a.x,b.x)-buffer>r.end.x: continue
			if maxf(a.y,b.y)+buffer<r.position.y or minf(a.y,b.y)-buffer>r.end.y: continue
			# 路线给手柄贴边的起点保留原余量，普通转角多让出几毫米。
			var margin: float = buffer
			for p in [a,b]:
				var dist: Vector2 = (p-p.clamp(r.position,r.end)).abs()
				margin = minf(margin,maxf(dist.x,dist.y)*.98)
			r = barrier.grow(margin)
		var enter := 0.
		var exit := 1.
		for i in 2:
			var low := r.position[i]
			var high := r.end[i]
			if maxf(a[i],b[i])<low or minf(a[i],b[i])>=high:
				enter = 2.
				break
			if absf(d[i])<.0000001: continue
			var u := (low-a[i])/d[i]
			var v := (high-a[i])/d[i]
			enter = maxf(enter,minf(u,v))
			exit = minf(exit,maxf(u,v))
		if enter<=exit: return false
	return true

func sound(start: Vector2, line: PackedVector2Array, goal: Vector2) -> bool:
	if not line or line[-1].distance_to(goal)>.024: return false
	for p in line:
		if not clear_segment(start,p): return false
		start = p
	return true

func add_vertex(p: Vector2) -> int:
	var id := graph.get_point_count()
	graph.add_point(id,p)
	for j in id:
		if clear_segment(p,graph.get_point_position(j),.004): graph.connect_points(id,j)
	return id

func build() -> void:
	graph = AStar2D.new()
	var edge := Vector2.ONE*RADIUS
	for r in barriers:
		for i in 4:
			var corner := r.position+Vector2(r.size.x if i&1 else 0.,r.size.y if i&2 else 0.)
			var side := Vector2(1. if i&1 else -1.,1. if i&2 else -1.)
			for offset in [.046,.004,.0002]:
				var p: Vector2 = corner+side*offset
				if p!=p.clamp(edge,size-edge) or not clear_segment(p,p): continue
				add_vertex(p)
				break

func detour(start: Vector2, goal: Vector2) -> PackedVector2Array:
	if start.distance_to(goal)<.025: return PackedVector2Array()
	if clear_segment(start,goal,.004): return PackedVector2Array([goal])
	if not graph: build()
	var a := add_vertex(start)
	var b := add_vertex(goal)
	var points := graph.get_point_path(a,b)
	graph.remove_point(b)
	graph.remove_point(a)
	return points.slice(1)
