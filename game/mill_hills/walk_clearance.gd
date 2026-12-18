extends RefCounted
## 镜头从 aim 沿 back 后退时的净空，只处理带 shell 和 world_to_lot 的房屋。
const MARGIN := 0.18

## 返回 0 到 reach 之间的最大后退距离：aim 在壳体内时为 0，没碰到房屋时为 reach。
static func unobstructed(occluders: Array, aim: Vector3, back: Vector3, reach: float) -> float:
	var end: Vector3 = aim + back * reach
	var best: float = reach
	for lot: Dictionary in occluders:
		if not lot.has("shell") or not lot.has("world_to_lot"):
			continue
		var world: AABB = lot.box
		if world.grow(MARGIN).intersects_segment(aim, end) == null:
			continue
		var shell: AABB = lot.shell
		var to_lot: Transform3D = lot.world_to_lot
		# 精判在房屋局部轴上进行，斜向房屋的世界包围盒在转角处不会误触发。
		var entry: float = _entry(shell.grow(MARGIN), to_lot * aim, to_lot.basis * (back * reach))
		if is_finite(entry):
			best = minf(best, entry * reach)
	return clampf(best, 0.0, reach)

## 线段 origin+span*t（t 从 0 到 1）进入盒子的参数：起点在盒内得 0，不相交得 INF。
static func _entry(box: AABB, origin: Vector3, span: Vector3) -> float:
	var enter: float = 0.0
	var leave: float = 1.0
	for axis in 3:
		var start: float = origin[axis]
		var delta: float = span[axis]
		if is_zero_approx(delta):
			if start < box.position[axis] or start > box.end[axis]:
				return INF
			continue
		var near_t: float = minf((box.position[axis] - start) / delta, (box.end[axis] - start) / delta)
		var far_t: float = maxf((box.position[axis] - start) / delta, (box.end[axis] - start) / delta)
		enter = maxf(enter, near_t)
		leave = minf(leave, far_t)
		if enter > leave:
			return INF
	return enter
