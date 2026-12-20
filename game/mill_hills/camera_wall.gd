extends RefCounted
## 街头镜头按真实墙线判断临近程度。距离不够时延长视线，落在壳外，
## 画幅由 hills.gd 单独控制，近墙时不改变玩家的水平方向。
const WalkClearance=preload("res://mill_hills/walk_clearance.gd")
const SHELL_PAD:=WalkClearance.MARGIN
const WALL:=.2+SHELL_PAD

## build_town 之后整理一次，只收带壳且有墙线的房屋。
static func prepare(lots: Array, sites: Dictionary) -> Array[Dictionary]:
	var walls: Array[Dictionary] = []
	for lot: Dictionary in lots:
		if not lot.has("shell") or not lot.has("world_to_lot"):
			continue
		var id := String(lot.mesh.name).trim_prefix("Lot_")
		if not sites.has(id) or not (sites[id] as Dictionary).has("outline"):
			continue
		# 斜向和折角建筑的局部外壳可能伸到网格世界包围盒之外。
		var world: AABB = (lot.world_to_lot as Transform3D).affine_inverse() * (lot.shell as AABB).grow(SHELL_PAD)
		walls.append({"box": world, "shell": lot.shell, "to_lot": lot.world_to_lot,
			"outline": sites[id].outline, "mesh": lot.mesh, "id": id})
	return walls

## aim 沿水平方向 back 的净空与挡路的房屋：{"free": 0 到 reach, "wall": 墙或空字典}。
## aim 在壳体余量内时按墙线，其余按壳体；斜向房屋在局部轴上判定，转角处不会误触发。
static func clearance(walls: Array, aim: Vector3, back: Vector3, reach: float) -> Dictionary:
	var best := reach
	var wall := {}
	var origin := Vector2(aim.x, aim.z)
	var dir := Vector2(back.x, back.z)
	var end := aim + back * reach
	for item: Dictionary in walls:
		var to_lot: Transform3D = item.to_lot
		var local := to_lot * aim
		var shell: AABB = (item.shell as AABB).grow(SHELL_PAD)
		if shell.has_point(local):
			var hit := wall_hit(item.outline, origin, dir, reach)
			if is_finite(hit) and hit - WALL < best:
				best = maxf(0., hit - WALL)
				wall = item
			continue
		if (item.box as AABB).grow(SHELL_PAD).intersects_segment(aim, end) == null:
			continue
		var entry := WalkClearance._entry(shell, local, to_lot.basis * (back * reach))
		if is_finite(entry) and entry * reach < best:
			best = entry * reach
			wall = item
	return {"free": clampf(best, 0., reach), "wall": wall}

## 从墙外一点沿 dir 到墙线的最近距离，不指向房屋时为 INF。
static func wall_hit(loop: PackedVector2Array, origin: Vector2, dir: Vector2, reach: float) -> float:
	var far := origin + dir * reach
	var best := INF
	for i in loop.size():
		var at: Variant = Geometry2D.segment_intersects_segment(origin, far, loop[i - 1], loop[i])
		if at != null:
			best = minf(best, (at as Vector2).distance_to(origin))
	return best

# 沿斜向视线退到壳体的远端或屋顶外。一次只跨过包含当前机位的壳；
# 相邻屋壳重叠时重复检查。每次前进后都不会再进入刚离开的凸包。
static func outside(walls:Array,aim:Vector3,ray:Vector3,reach:float) -> float:
	var distance:=reach
	for pass_index in walls.size():
		var eye:=aim+ray*distance
		var before:=distance
		for wall:Dictionary in walls:
			if not (wall.box as AABB).grow(.4).has_point(eye):continue
			var inverse:Transform3D=wall.to_lot
			var local:=inverse*eye
			var box: AABB=(wall.shell as AABB).grow(SHELL_PAD)
			if not box.has_point(local):continue
			var dir:=inverse.basis*ray
			var exit_dist:=INF
			for axis in 3:
				if absf(dir[axis])<.00001:continue
				var edge:=box.end[axis] if dir[axis]>0. else box.position[axis]
				exit_dist=minf(exit_dist,(edge-local[axis])/dir[axis])
			distance=maxf(distance,before+exit_dist+.045)
		if before==distance:break
	return distance
