extends RefCounted
## 一楼东墙厨房侧窗（Wall1E 第一扇）整扇从 z=2.66 移到 z=4.70 实墙段。
## 只移动既有 MultiMesh 实例缓冲与 window_views 窗景共用的坐标参数，不增删家具、不改 rooms.scn。
## 按基准位置和尺寸识别（模型重新分批时顺序可能改变）；
## 七根木件与玻璃底全部匹配才原子替换复制后的 MultiMesh，防止只动一半或新旧残影。

const OLD_Z: float = 2.66
const NEW_Z: float = 4.7
const NEW_W: float = 1.45
const LINTEL_LEN: float = 1.78 # 新中轴 4.70 下窗楣 z 跨 3.81~5.59，严格落在 3.80~5.63 内，远离 5.725 起的第二扇窗楣
const HBAR_LEN: float = 1.58 # 保留原 2.13 相对 2.0 窗宽的 0.065m 端头挑出（1.45+0.13）
const BACKING_LEN: float = 1.448 # 原玻璃底 1.998 比 2.0 窄 2mm，沿用同样内收
const EPS: float = 0.006

# Batch0 七件基准 [origin:Vector3, size:Vector3]：竖梃 3 根、横梃 3 根、窗楣 1 根。
const BASE_WOOD: Array = [
	[Vector3(20.0, 2.371, 1.66), Vector3(0.338, 1.709, 0.084)],
	[Vector3(20.0, 2.371, 2.66), Vector3(0.338, 1.709, 0.084)],
	[Vector3(20.0, 2.371, 3.66), Vector3(0.338, 1.709, 0.084)],
	[Vector3(20.0, 1.567, OLD_Z), Vector3(0.345, 0.083, 2.13)],
	[Vector3(20.0, 2.371, OLD_Z), Vector3(0.345, 0.083, 2.13)],
	[Vector3(20.0, 3.175, OLD_Z), Vector3(0.345, 0.083, 2.13)],
	[Vector3(20.0, 3.374, OLD_Z), Vector3(0.69, 0.141, 2.55)],
]
const BASE_GLASS_ORIGIN := Vector3(20.0, 2.371, OLD_Z)
const BASE_GLASS_SIZE := Vector3(0.235, 1.562, 1.998)


static func _matches(b: PackedFloat32Array, idx: int, origin: Vector3, size: Vector3) -> bool:
	var o: int = idx * 16
	if absf(b[o + 3] - origin.x) > EPS or absf(b[o + 7] - origin.y) > EPS or absf(b[o + 11] - origin.z) > EPS:
		return false
	if absf(absf(b[o]) - size.x) > EPS or absf(absf(b[o + 5]) - size.y) > EPS or absf(absf(b[o + 10]) - size.z) > EPS:
		return false
	# 只处理无旋转的正交缩放实例。
	for k in [1, 2, 4, 6, 8, 9]:
		if absf(b[o + k]) > 0.001:
			return false
	return true


# 识别木梃和玻璃时，不能只看中心点。十字交叉处的横竖两件共用同一中心。
static func _find(buf: PackedFloat32Array, parts: Array) -> Array[int]:
	var indices: Array[int] = []
	for part in parts:
		var found := -1
		for offset in range(0, buf.size(), 16):
			var idx := offset >> 4
			if not _matches(buf, idx, part[0], part[1]): continue
			if found >= 0: return []
			found = idx
		if found < 0: return []
		indices.append(found)
	return indices

static func _move(buf: PackedFloat32Array, indices: Array[int], parts: Array) -> void:
	for k in indices.size():
		var o := indices[k] * 16
		buf[o + 11] = parts[k][0].z
		buf[o + 10] = signf(buf[o + 10]) * parts[k][1].z

static func apply(rooms: Node3D) -> bool:
	if not is_instance_valid(rooms): return false
	var frame := rooms.get_node_or_null("Wall1E/Batch0") as MultiMeshInstance3D
	var glass := rooms.get_node_or_null("Wall1E/Batch4") as MultiMeshInstance3D
	if not frame or not glass: return false
	for source in [frame.multimesh, glass.multimesh]:
		if not source or source.transform_format != MultiMesh.TRANSFORM_3D: return false
	var wood := frame.multimesh.get_buffer()
	var pane := glass.multimesh.get_buffer()
	if wood.size() != frame.multimesh.instance_count * 16 or pane.size() != glass.multimesh.instance_count * 16:
		return false

	var fitted := BASE_WOOD.duplicate(true)
	for i in fitted.size():
		var center: Vector3 = fitted[i][0]
		center.z = NEW_Z + (center.z - OLD_Z) * NEW_W * 0.5
		fitted[i][0] = center
		if i >= 3:
			fitted[i][1].z = LINTEL_LEN if i == 6 else HBAR_LEN
	var backing := [[Vector3(20., 2.371, NEW_Z), Vector3(0.235, 1.562, BACKING_LEN)]]
	var bars := _find(wood, BASE_WOOD)
	var panes := _find(pane, [[BASE_GLASS_ORIGIN, BASE_GLASS_SIZE]])
	if bars.is_empty() or panes.is_empty():
		return not _find(wood, fitted).is_empty() and not _find(pane, backing).is_empty()

	# 仅替换这一间屋子的缓冲区。材质、颜色、相邻窗户和下一次进屋的原件都保留。
	var wood_copy := frame.multimesh.duplicate() as MultiMesh
	var pane_copy := glass.multimesh.duplicate() as MultiMesh
	if not wood_copy or not pane_copy: return false
	_move(wood, bars, fitted)
	_move(pane, panes, backing)
	wood_copy.set_buffer(wood)
	pane_copy.set_buffer(pane)
	frame.multimesh = wood_copy
	glass.multimesh = pane_copy
	return true
