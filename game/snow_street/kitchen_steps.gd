extends RefCounted
## 厨房三张烘焙踏脚凳的收纳与展开：
## 平时三张凳子全部收起，让出厨房走道（不再挡路或与角色重叠）；
## 只有真实厨房熬汤/烹饪演出（booster 在厨房位置可见）时展开第一张凳子，
## 第二、三张保持隐藏。booster 自带支脚站在第一张凳面上，高度由 booster 自身缩放调节。
## 只按基准位置和尺寸拆出这三张凳子的 MultiMesh 实例到独立节点，保留原 mesh、材质与自定义数据，
## 不修改共享的 MultiMesh 资源、rooms.scn、碰撞或通行。全部 33 个部件匹配成功才原子替换。

const META_KEY: StringName = &"kitchen_steps_controller"
const EPS: float = 0.004

# booster 在厨房灶前的位置（supper_motion.gd 与 tale_feast.gd 的 BOOSTER_POS）。
const KITCHEN_POS := Vector3(14.18, 1.433, 4.19)
const XZ_TOLERANCE: float = 0.35
const Y_TOLERANCE: float = 0.35

# 三张凳子：(x, z, dir)。dir 是踏板伸出的方向（z 轴正负）。
const STOOLS: Array = [
	[14.21, 4.089, -1.0],
	[15.96, 4.089, -1.0],
	[14.555, 1.68, 1.0],
]


class StepSync extends Node3D:
	## 以较大的 process_priority 在当帧其它脚本改动 booster 之后同步，避免显隐晚一帧或闪烁。
	var stool1: Node3D
	var booster: Node3D
	var lounge: Node3D

	func _ready() -> void:
		process_priority = 1000
		_sync()

	func _process(_delta: float) -> void:
		_sync()

	func _sync() -> void:
		if not is_instance_valid(stool1):
			return
		var show_first := false
		if is_instance_valid(booster) and is_instance_valid(lounge) and booster.is_visible_in_tree():
			var local_p: Vector3 = lounge.global_transform.affine_inverse() * booster.global_position
			show_first = absf(local_p.x - KITCHEN_POS.x) <= XZ_TOLERANCE and absf(local_p.z - KITCHEN_POS.z) <= XZ_TOLERANCE and absf(local_p.y - KITCHEN_POS.y) <= Y_TOLERANCE
		if stool1.visible != show_first:
			stool1.visible = show_first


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


# 每张凳子返回 [Batch4 七件下标, Batch0 四件下标]。任一找不到或不唯一则该组为空。
static func _stool_indices(buf4: PackedFloat32Array, buf0: PackedFloat32Array, stool: Array) -> Array:
	var x: float = stool[0]
	var z: float = stool[1]
	var dir: float = stool[2]
	var parts4: Array = []
	var parts0: Array = []
	for ax in [-1.0, 1.0]:
		for az in [-1.0, 1.0]:
			parts4.append([Vector3(x + ax * 0.348, 0.934, z + az * 0.242), Vector3(0.077, 0.964, 0.082)])
	parts4.append([Vector3(x, 1.387, z), Vector3(0.863, 0.093, 0.659)])
	for j in 2:
		var step_y: float = 1.11 - j * 0.315
		var step_z: float = z + dir * (0.421 + 0.213 * j)
		parts4.append([Vector3(x, step_y, step_z), Vector3(0.821, 0.082, 0.257)])
		parts0.append([Vector3(x - 0.348, (step_y + 0.45) * 0.5, step_z), Vector3(0.07, step_y - 0.45, 0.073)])
		parts0.append([Vector3(x + 0.348, (step_y + 0.45) * 0.5, step_z), Vector3(0.07, step_y - 0.45, 0.073)])

	var i4 := _find_unique(buf4, parts4)
	var i0 := _find_unique(buf0, parts0)
	if i4.is_empty() or i0.is_empty():
		return []
	return [i4, i0]


static func _find_unique(buf: PackedFloat32Array, parts: Array) -> Array[int]:
	var indices: Array[int] = []
	for part in parts:
		var found := -1
		for offset in range(0, buf.size(), 16):
			var idx := offset >> 4
			if not _matches(buf, idx, part[0], part[1]):
				continue
			if found >= 0:
				return []
			found = idx
		if found < 0:
			return []
		if indices.has(found):
			return []
		indices.append(found)
	return indices


static func _rows_except(buf: PackedFloat32Array, removed: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize((buf.size() / 16 - removed.size()) * 16)
	var w := 0
	for offset in range(0, buf.size(), 16):
		if removed.has(offset >> 4):
			continue
		for k in 16:
			out[w] = buf[offset + k]
			w += 1
	return out


static func _rows_of(buf: PackedFloat32Array, indices: Array[int]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(indices.size() * 16)
	var w := 0
	for idx in indices:
		for k in 16:
			out[w] = buf[idx * 16 + k]
			w += 1
	return out


static func _compact(mm: MultiMesh) -> MultiMesh:
	var copy := mm.duplicate() as MultiMesh
	copy.instance_count = copy.get_buffer().size() / 16
	return copy


static func _make_batch(src_mmi: MultiMeshInstance3D, buf: PackedFloat32Array, node_name: String) -> MultiMeshInstance3D:
	var copy := src_mmi.multimesh.duplicate() as MultiMesh
	copy.instance_count = buf.size() / 16
	copy.visible_instance_count = -1
	copy.set_buffer(buf)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = copy
	mmi.material_override = src_mmi.material_override
	mmi.material_overlay = src_mmi.material_overlay
	mmi.cast_shadow = src_mmi.cast_shadow
	mmi.extra_cull_margin = src_mmi.extra_cull_margin
	if src_mmi.custom_aabb.size != Vector3.ZERO:
		mmi.custom_aabb = src_mmi.custom_aabb
	return mmi


static func install(rooms: Node3D, booster: Node3D) -> void:
	if not is_instance_valid(rooms) or not is_instance_valid(booster):
		return
	if rooms.has_meta(META_KEY):
		var old_ctrl = rooms.get_meta(META_KEY)
		if is_instance_valid(old_ctrl):
			return

	var mmi0 := rooms.get_node_or_null("Lounge/Batch0") as MultiMeshInstance3D
	var mmi4 := rooms.get_node_or_null("Lounge/Batch4") as MultiMeshInstance3D
	if not mmi0 or not mmi4 or mmi0.get_parent() != mmi4.get_parent():
		return
	for src in [mmi0.multimesh, mmi4.multimesh]:
		if src == null or src.transform_format != MultiMesh.TRANSFORM_3D:
			return
	var mm0 := mmi0.multimesh
	var mm4 := mmi4.multimesh
	var buf0 := mm0.get_buffer()
	var buf4 := mm4.get_buffer()
	if buf0.size() != mm0.instance_count * 16 or buf4.size() != mm4.instance_count * 16:
		return

	var found4: Array[int] = []
	var found0: Array[int] = []
	var per_stool: Array = []
	for stool in STOOLS:
		var pair := _stool_indices(buf4, buf0, stool)
		if pair.is_empty():
			push_warning("kitchen_steps: 踏脚凳部件未唯一匹配，保持原样不修改。")
			return
		var i4: Array[int] = pair[0]
		var i0: Array[int] = pair[1]
		for i in i4:
			if found4.has(i):
				return
			found4.append(i)
		for i in i0:
			if found0.has(i):
				return
			found0.append(i)
		per_stool.append([i4, i0])

	# 先准备好全部替换缓冲与独立凳子节点，再一次性替换源 MultiMesh。
	var keep0 := _rows_except(buf0, _to_set(found0))
	var keep4 := _rows_except(buf4, _to_set(found4))
	var lounge := mmi4.get_parent() as Node3D
	var stools_parent: Array = []
	for s in 3:
		var group := Node3D.new()
		group.name = "KitchenStool%d" % (s + 1)
		var i4: Array[int] = per_stool[s][0]
		var i0: Array[int] = per_stool[s][1]
		group.add_child(_make_batch(mmi4, _rows_of(buf4, i4), "TreadsAndLegs"))
		group.add_child(_make_batch(mmi0, _rows_of(buf0, i0), "StepSupports"))
		group.visible = (s == 0)
		stools_parent.append(group)

	var copy0 := mm0.duplicate() as MultiMesh
	var copy4 := mm4.duplicate() as MultiMesh
	copy0.instance_count = keep0.size() / 16
	copy4.instance_count = keep4.size() / 16
	copy0.visible_instance_count = -1
	copy4.visible_instance_count = -1
	copy0.set_buffer(keep0)
	copy4.set_buffer(keep4)
	mmi0.multimesh = copy0
	mmi4.multimesh = copy4
	for s in 3:
		lounge.add_child(stools_parent[s])

	var sync := StepSync.new()
	sync.name = "KitchenStepSync"
	sync.stool1 = stools_parent[0] as Node3D
	sync.booster = booster
	sync.lounge = lounge
	sync.process_priority = 1000
	rooms.set_meta(META_KEY, sync)
	rooms.add_child(sync)
	sync._sync()


static func _to_set(values: Array[int]) -> Dictionary:
	var d := {}
	for v in values:
		d[v] = true
	return d
