extends SceneTree
## GLM 独立复核：雪杉点位、两级网格、旧树差分、灯点和生产接线。
const Life := preload("res://snow_street/life.tscn")
const RiverPark := preload("res://snow_street/river_park.gd")
const LEGACY_FAR_PAIRS: Array = [
	["ridgeFir24#93", "ridgeFir24#232"], ["ridgeFir24#133", "ridgeFir24#140"],
	["ridgeFir24#165", "ridgeFir24#172"], ["ridgeFir24#227", "ridgeFir24#233"],
	["ridgeFir24#152", "ridgeFir24#197"], ["ridgeFir24#134", "ridgeFir24#239"],
	["ridgeFir24#140", "ridgeFir24#202"], ["ridgeFir24#111", "ridgeFir24#230"],
	["ridgeFir24#127", "ridgeFir24#161"], ["ridgeFir24#133", "ridgeFir24#202"],
	["ridgeFir24#89", "ridgeFir24#158"], ["snowCedar#15", "ridgeFir24#158"],
	["ridgeFir24#227", "ridgeFir24#255"], ["ridgeFir24#148", "ridgeFir24#195"],
	["ridgeFir24#136", "ridgeFir24#201"], ["ridgeFir24#95", "ridgeFir24#104"],
]

var checks := 0
var failures := 0


func _check(ok: bool, label: String, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL\t%s%s" % [label, "" if detail.is_empty() else "\t" + detail])


func _initialize() -> void:
	var user_data := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not user_data.contains("/builds/verify/glm-trees"):
		printerr("拒绝非隔离后台运行")
		quit(2)
		return
	var flags := OS.get_cmdline_user_args()
	if "--compare-candidate" in flags:
		var at := flags.find("--compare-candidate") + 1
		if at >= flags.size():
			printerr("缺少候选资源目录")
			quit(2)
			return
		_compare_candidate.call_deferred(flags[at])
		return
	_run.call_deferred()


func _site_root(row: Array) -> Vector3:
	return row[0]


func _mesh_signature(mesh: Mesh) -> Array:
	if mesh == null:
		return []
	var surfaces: Array = []
	for i in mesh.get_surface_count():
		surfaces.append([mesh.surface_get_primitive_type(i), mesh.surface_get_format(i),
				mesh.surface_get_arrays(i)])
	return [mesh.get_class(), mesh.get_surface_count(), surfaces]


func _texture_signature(texture: Texture2D) -> Array:
	if texture == null:
		return []
	var image := texture.get_image()
	if image == null:
		return ["missing-image"]
	return [texture.get_size(), image.get_format(), image.has_mipmaps(), image.get_data()]


func _multimesh_signature(mm: MultiMesh) -> Array:
	if mm == null:
		return []
	return [mm.transform_format, mm.use_colors, mm.use_custom_data, mm.instance_count,
			mm.visible_instance_count, mm.buffer, mm.custom_aabb, _mesh_signature(mm.mesh)]


func _compare_candidate(candidate_dir: String) -> void:
	var normalized := candidate_dir.replace("\\", "/")
	if not normalized.contains("/.asset-local/winter-grove-") or not DirAccess.dir_exists_absolute(normalized):
		printerr("候选目录不在独立 winter-grove 工作区")
		quit(2)
		return
	var production_trees: Resource = load("res://snow_street/library/spruces.res")
	var production_patch: Resource = load("res://snow_street/library/tree_patch.res")
	var candidate_trees: Resource = ResourceLoader.load(normalized.path_join("library/spruces.res"),
			"", ResourceLoader.CACHE_MODE_IGNORE)
	var candidate_patch: Resource = ResourceLoader.load(normalized.path_join("library/tree_patch.res"),
			"", ResourceLoader.CACHE_MODE_IGNORE)
	_check(production_trees != null and production_patch != null, "生产资源可读")
	_check(candidate_trees != null and candidate_patch != null, "候选资源可读")
	if production_trees == null or production_patch == null or candidate_trees == null or candidate_patch == null:
		quit(1)
		return
	_check(candidate_trees.get_meta("version", 0) == production_trees.get_meta("version", -1), "库版本")
	_check(candidate_trees.get_meta("sites", {}) == production_trees.get_meta("sites", {}), "393点位")
	var candidate_rows: Array = candidate_trees.get_meta("batches", [])
	var production_rows: Array = production_trees.get_meta("batches", [])
	var candidate_batch_signatures: Array = []
	var production_batch_signatures: Array = []
	for row: Array in candidate_rows:
		candidate_batch_signatures.append([row[0], row[1], row[2], row[3],
				_multimesh_signature(row[4]), row[5]])
	for row: Array in production_rows:
		production_batch_signatures.append([row[0], row[1], row[2], row[3],
				_multimesh_signature(row[4]), row[5]])
	_check(candidate_batch_signatures == production_batch_signatures, "雪杉批次与缓冲")
	_check(candidate_trees.get_meta("occluders", PackedVector3Array())
			== production_trees.get_meta("occluders", PackedVector3Array()), "树芯遮挡")
	_check(_texture_signature(candidate_trees.get_meta("contact", null))
			== _texture_signature(production_trees.get_meta("contact", null)), "根部遮光贴图")
	var candidate_textures: Array = candidate_trees.get_meta("textures", [])
	var production_textures: Array = production_trees.get_meta("textures", [])
	_check(candidate_textures.size() == production_textures.size(), "针叶贴图数量",
			"%d/%d" % [candidate_textures.size(), production_textures.size()])
	for i in mini(candidate_textures.size(), production_textures.size()):
		_check(_texture_signature(candidate_textures[i]) == _texture_signature(production_textures[i]),
				"针叶贴图内容 " + str(i))
	var candidate_foundation: Array = candidate_trees.get_meta("foundation", [])
	var production_foundation: Array = production_trees.get_meta("foundation", [])
	_check(candidate_foundation.size() == production_foundation.size(), "石基批次数",
			"%d/%d" % [candidate_foundation.size(), production_foundation.size()])
	for i in mini(candidate_foundation.size(), production_foundation.size()):
		_check(_multimesh_signature(candidate_foundation[i]) == _multimesh_signature(production_foundation[i]),
				"石基批次内容 " + str(i))

	_check(candidate_patch.get_meta("format", -1) == production_patch.get_meta("format", -2), "旧树差分格式")
	var candidate_patch_rows: Array = candidate_patch.get_meta("batches", [])
	var production_patch_rows: Array = production_patch.get_meta("batches", [])
	var candidate_patch_signatures: Array = []
	var production_patch_signatures: Array = []
	for row: Array in candidate_patch_rows:
		candidate_patch_signatures.append([row[0], row[1], String(row[2]), row[3], row[4], row[5]])
	for row: Array in production_patch_rows:
		production_patch_signatures.append([row[0], row[1], String(row[2]), row[3], row[4], row[5]])
	_check(candidate_patch_signatures == production_patch_signatures, "旧树差分批次")
	var candidate_scene: Dictionary = candidate_patch.get_meta("scene_data", {})
	var production_scene: Dictionary = production_patch.get_meta("scene_data", {})
	_check(candidate_scene.get("counts", Vector3i.ZERO) == production_scene.get("counts", Vector3i.ONE), "差分计数")
	_check(candidate_scene.get("before", []) == production_scene.get("before", []), "差分前摘要")
	_check(candidate_scene.get("street", PackedVector3Array())
			== production_scene.get("street", PackedVector3Array()), "差分遮挡")
	_check(candidate_scene.get("bulbs", PackedVector4Array())
			== production_scene.get("bulbs", PackedVector4Array()), "灯球位置与强度")
	_check(candidate_patch.get_meta("lamps_sha256", "") == production_patch.get_meta("lamps_sha256", ""),
			"灯球清单摘要")
	print("CANDIDATE_COMPARE dir=%s trees_batches=%d patch_batches=%d checks=%d failed=%d" %
			[normalized.get_file(), candidate_rows.size(), candidate_patch_rows.size(), checks, failures])
	quit(0 if failures == 0 else 1)


func _check_window_planters(sites: Dictionary) -> void:
	# 电玩城正面盆器：源件 shape=24，中心 y=.281/z=-51.815，尺寸 .922×.543×.922。
	# 下层窗玻璃面取打包场景 LowerFront 的 z=-51.063；z 越小越靠室内。
	var specs := {
		"snowCedar#87": [Vector2(-59.51, -51.82), .64],
		"snowCedar#88": [Vector2(-58.18, -51.82), .48],
		"snowCedar#89": [Vector2(-40.148, -51.82), .56],
	}
	var planter_half := Vector3(.922, .543, .922) * .5
	var planter_top := .281 + planter_half.y
	var glass_z := -51.063
	for id: String in specs:
		_check(sites.has(id), "窗内盆栽存在 " + id)
		if not sites.has(id):
			continue
		var row: Array = sites[id]
		var root := _site_root(row)
		var expected: Array = specs[id]
		var center: Vector2 = expected[0]
		var planter_center := Vector3(center.x, .281, -51.815)
		var radius: float = expected[1]
		_check(is_equal_approx(root.y, .49), "盆内根点高程 " + id,
				"y=%.4f rim=%.4f" % [root.y, planter_top])
		_check(root.y >= .43 and root.y <= planter_top + .01, "盆顶支撑范围 " + id,
				"root=%.4f bottom=%.4f top=%.4f" % [root.y, planter_center.y - planter_half.y, planter_top])
		_check(absf(root.x - center.x) <= .02 and absf(root.z - center.y) <= .02,
				"盆内水平落点 " + id, "root=%s expected=%s" % [root, center])
		_check(absf(root.x - planter_center.x) <= planter_half.x - .025
				and absf(root.z - planter_center.z) <= planter_half.z - .025,
				"盆器足印内 " + id,
				"dx=%.3f dz=%.3f half=%.3f" % [root.x - planter_center.x,
				root.z - planter_center.z, planter_half.x])
		var outward_gap := glass_z - (root.z + radius)
		_check(outward_gap >= .05, "树冠不穿出窗面 " + id,
				"crown_z=%.3f glass_z=%.3f gap=%.3f" % [root.z + radius, glass_z, outward_gap])
		print("SPRUCE_PLANTER id=", id, " root=", root, " radius=", radius,
				" planter_top=", snappedf(planter_top, .0001),
				" crown_to_glass=", snappedf(outward_gap, .0001))


func _check_b_context(sites: Dictionary) -> void:
	var ground_ids := ["snowCedar#90", "snowCedar#91", "snowCedar#92", "snowCedar#93"]
	var roots: Array = []
	for id: String in ground_ids:
		_check(sites.has(id), "电玩城外景树存在 " + id)
		if not sites.has(id):
			continue
		var row: Array = sites[id]
		var root := _site_root(row)
		_check(is_equal_approx(root.y, 0.0), "广场外景树地面高程 " + id, str(root))
		_check(row[3] == "Square", "广场外景树层 " + id, str(row[3]))
		roots.append([id, root, row[1]])
	for i in roots.size():
		for j in range(i + 1, roots.size()):
			var a: Vector3 = roots[i][1]
			var b: Vector3 = roots[j][1]
			var gap: float = Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
			_check(gap > .8, "电玩城近景树间距 " + str(roots[i][0]) + "/" + str(roots[j][0]),
					"distance=%.3f" % gap)
			print("SPRUCE_B_GAP ", roots[i][0], "/", roots[j][0], " distance=", snappedf(gap, .001))


func _instance_aabb(mesh_aabb: AABB, xf: Transform3D) -> AABB:
	var result := AABB(xf * mesh_aabb.get_endpoint(0), Vector3.ZERO)
	for i in range(1, 8):
		result = result.expand(xf * mesh_aabb.get_endpoint(i))
	return result


func _check_bed954(game: Node) -> void:
	# 另一组报告的花坛包围盒：x 52.320..53.300，y .021..100，z -52.300..-47.200。
	var bed := AABB(Vector3(52.320, .021, -52.300), Vector3(.980, .079, 5.100))
	var probe := bed.grow(.02)
	var bed_parts := 0
	var support: AABB = AABB()
	var support_found := false
	var north := game.get_node("District/North")
	for node: Node in north.find_children("*", "MultiMeshInstance3D", true, false):
		var batch := node as MultiMeshInstance3D
		if batch == null or batch.multimesh == null or batch.multimesh.mesh == null:
			continue
		var mesh_aabb: AABB = batch.multimesh.mesh.get_aabb()
		for i in batch.multimesh.instance_count:
			var values: PackedFloat32Array = batch.multimesh.buffer.slice(i * 16, i * 16 + 12)
			if values.size() != 12:
				continue
			var basis := Basis(Vector3(values[0], values[4], values[8]),
					Vector3(values[1], values[5], values[9]),
					Vector3(values[2], values[6], values[10]))
			var xf := Transform3D(basis, Vector3(values[3], values[7], values[11]))
			# North 及其合批父节点当前都是单位位姿；这里仍走全局变换，避免后续结构变化误判。
			var world_xf := batch.global_transform * xf
			var box := _instance_aabb(mesh_aabb, world_xf)
			if not box.intersects(probe):
				continue
			if is_equal_approx(box.position.y, bed.position.y) and box.position.y < bed.end.y:
				bed_parts += 1
			var covers_x := box.position.x <= bed.position.x + .005 and box.end.x >= bed.end.x - .005
			var covers_z := box.position.z <= bed.position.z + .005 and box.end.z >= bed.end.z - .005
			var top_touches := absf(box.end.y - bed.position.y) <= .005
			var below := box.position.y < bed.position.y
			if covers_x and covers_z and top_touches and below:
				if not support_found or box.position.y > support.position.y:
					support = box
					support_found = true
				print("SPRUCE_BED954_SUPPORT node=", batch.name, " box=", box,
						" top=", snappedf(box.end.y, .0001),
						" bed_bottom=", snappedf(bed.position.y, .0001))
	_check(bed_parts > 0, "#954 花坛本体存在于 North 层", "parts=%d" % bed_parts)
	_check(support_found, "#954 有完整街道硬铺支撑",
			"top=%s box=%s" % [snappedf(support.end.y, .0001) if support_found else "none",
			str(support) if support_found else "none"])
	print("SPRUCE_BED954 bed=", bed, " parts=", bed_parts,
			" support=", support if support_found else AABB(),
			" top_gap=", snappedf(absf(support.end.y - bed.position.y), .0001) if support_found else -1.0)


func _scan_window_blockers(district: Node3D, sites: Dictionary) -> void:
	# 只做诊断，不新增失败阈值。保守盒按根点冠幅和全高生成；路径采样用于找相机到街面之间可能遮挡的静态件。
	var specs := {
		"snowCedar#87": Vector3(-59.51, .95, -52.85),
		"snowCedar#88": Vector3(-58.18, .85, -52.85),
	}
	var targets := {}
	for id: String in specs:
		if not sites.has(id):
			continue
		var row: Array = sites[id]
		var root: Vector3 = _site_root(row)
		var radius: float = row[1]
		targets[id] = [AABB(Vector3(root.x - radius, root.y - .02, root.z - radius),
				Vector3(radius * 2.0, maxf(row[2], .1), radius * 2.0)), specs[id]]
	if targets.is_empty():
		return
	var counts := {}
	var shown := {}
	for node: Node in district.find_children("*", "VisualInstance3D", true, false):
		var visual := node as VisualInstance3D
		var multi := node as MultiMeshInstance3D
		var geometry := node as GeometryInstance3D
		if visual == null or geometry == null or not geometry.is_visible_in_tree():
			continue
		var material := geometry.material_override as ShaderMaterial
		if material != null and material.shader != null \
				and material.shader.resource_path == "res://snow_street/spruce.gdshader":
			continue
		var layer := visual.name
		var owner_node := visual.get_parent()
		while owner_node != null and owner_node.get_parent() != district and owner_node != district:
			owner_node = owner_node.get_parent()
		if owner_node != null:
			layer = owner_node.name
		if multi != null:
			var mesh_aabb: AABB = multi.multimesh.mesh.get_aabb()
			for i in multi.multimesh.instance_count:
				var values: PackedFloat32Array = multi.multimesh.buffer.slice(i * 16, i * 16 + 12)
				if values.size() != 12:
					continue
				var basis := Basis(Vector3(values[0], values[4], values[8]),
						Vector3(values[1], values[5], values[9]),
						Vector3(values[2], values[6], values[10]))
				var box := _instance_aabb(mesh_aabb,
						multi.global_transform * Transform3D(basis,
						Vector3(values[3], values[7], values[11])))
				for id: String in targets:
					var crown: AABB = targets[id][0]
					if not box.intersects(crown):
						continue
					var key := [id, "crown", layer]
					counts[key] = int(counts.get(key, 0)) + 1
					if int(shown.get(key, 0)) < 12:
						shown[key] = int(shown.get(key, 0)) + 1
						print("SPRUCE_WINDOW_BLOCK target=", id, " kind=crown layer=", layer,
								" node=", visual.name, " instance=", i, " box=", box,
								" overlap=", box.intersection(crown))
					var eye: Vector3 = targets[id][1]
					var focus: Vector3 = crown.get_center()
					var outside := Vector3(focus.x, focus.y, -50.60)
					for path_name: String in ["inside", "outward"]:
						var p0 := eye if path_name == "inside" else focus
						var p1 := focus if path_name == "inside" else outside
						var grown := box.grow(.012)
						for k in 24:
							var point := p0.lerp(p1, float(k) / 23.0)
							if not grown.has_point(point):
								continue
							var path_key := [id, "path-" + path_name, layer]
							counts[path_key] = int(counts.get(path_key, 0)) + 1
							if int(shown.get(path_key, 0)) < 12:
								shown[path_key] = int(shown.get(path_key, 0)) + 1
								print("SPRUCE_WINDOW_BLOCK target=", id,
										" kind=path-", path_name, " layer=", layer,
										" node=", visual.name, " instance=", i,
										" t=", snappedf(float(k) / 23.0, .000),
										" point=", point, " box=", box)
								break
		else:
			var mesh_node := node as MeshInstance3D
			if mesh_node == null or mesh_node.mesh == null:
				continue
			var simple := mesh_node.global_transform * mesh_node.mesh.get_aabb()
			for id: String in targets:
				var crown: AABB = targets[id][0]
				if not simple.intersects(crown):
					continue
				var key := [id, "crown", layer]
				counts[key] = int(counts.get(key, 0)) + 1
				if int(shown.get(key, 0)) < 12:
					shown[key] = int(shown.get(key, 0)) + 1
					print("SPRUCE_WINDOW_BLOCK target=", id, " kind=crown layer=", layer,
							" node=", visual.name, " box=", simple,
							" overlap=", simple.intersection(crown))
	var ordered := counts.keys()
	ordered.sort()
	for key: Array in ordered:
		print("SPRUCE_WINDOW_SUMMARY target=", key[0], " kind=", key[1],
				" layer=", key[2], " count=", counts[key])


func _check_far_roots(sites: Dictionary) -> void:
	var points: Array = []
	for id: Variant in sites:
		var row: Array = sites[id]
		points.append([id, _site_root(row), row[1], row[2], row[5], row[3], row[4]])
	points.sort_custom(func(a, b): return a[0] < b[0])
	var under_half := 0
	var half_to_one := 0
	var pairs: Array = []
	for i in points.size():
		for j in range(i + 1, points.size()):
			var a: Array = points[i]
			var b: Array = points[j]
			var gap: float = Vector2(a[1].x, a[1].z).distance_to(Vector2(b[1].x, b[1].z))
			if gap > 1.0:
				continue
			var radial_gap: float = gap - float(a[2]) - float(b[2])
			pairs.append([gap, a, b, radial_gap])
			if gap < .5:
				under_half += 1
			else:
				half_to_one += 1
			print("SPRUCE_FAR_PAIR ", a[0], "/", b[0], " gap=", snappedf(gap, .000),
					" radial_gap=", snappedf(radial_gap, .000),
					" radius=", snappedf(a[2], .000), "/", snappedf(b[2], .000),
					" height=", snappedf(a[3], .000), "/", snappedf(b[3], .000),
					" species=", a[4], "/", b[4],
					" layer=", a[5], "/", b[5],
					" type=", a[6], "/", b[6],
					" a=", a[1], " b=", b[1])
	_check(under_half == 0 and half_to_one == 0,
			"当前393株1米内根距分布", "under=.5 %d/.5-1 %d" % [under_half, half_to_one])
	pairs.sort_custom(func(a, b): return a[0] < b[0])
	print("SPRUCE_FAR_SUMMARY under_half=", under_half, " half_to_one=", half_to_one)

	# 另一组旧报告的 16 对作为回归点固定输出。新版全部应已拉开；当前新增的
	# #140/#178 是唯一 1 米内对，由上方动态统计单独呈现。
	var legacy_present := 0
	var legacy_open := 0
	for pair: Array in LEGACY_FAR_PAIRS:
		var left: String = pair[0]
		var right: String = pair[1]
		_check(sites.has(left), "旧报告远山点存在 " + left)
		_check(sites.has(right), "旧报告远山点存在 " + right)
		if not sites.has(left) or not sites.has(right):
			continue
		legacy_present += 1
		var left_row: Array = sites[left]
		var right_row: Array = sites[right]
		var left_root := _site_root(left_row)
		var right_root := _site_root(right_row)
		var gap := Vector2(left_root.x, left_root.z).distance_to(Vector2(right_root.x, right_root.z))
		var radial_gap := gap - float(left_row[1]) - float(right_row[1])
		if gap > 1.0:
			legacy_open += 1
		print("SPRUCE_FAR_LEGACY ", left, "/", right, " gap=", snappedf(gap, .000),
				" radial_gap=", snappedf(radial_gap, .000),
				" radius=", snappedf(left_row[1], .000), "/", snappedf(right_row[1], .000),
				" height=", snappedf(left_row[2], .000), "/", snappedf(right_row[2], .000),
				" species=", left_row[5], "/", right_row[5],
				" type=", left_row[4], "/", right_row[4], " roots=", left_root, "/", right_root)
	_check(legacy_present == LEGACY_FAR_PAIRS.size(), "旧报告16对远山完整",
			"%d/%d" % [legacy_present, LEGACY_FAR_PAIRS.size()])
	_check(legacy_open == LEGACY_FAR_PAIRS.size(), "旧报告16对根距全部大于1米",
			"%d/%d" % [legacy_open, LEGACY_FAR_PAIRS.size()])


func _point_box_gap_xz(point: Vector3, box: AABB) -> float:
	var dx := 0.0
	var dz := 0.0
	if point.x < box.position.x:
		dx = box.position.x - point.x
	elif point.x > box.end.x:
		dx = point.x - box.end.x
	if point.z < box.position.z:
		dz = box.position.z - point.z
	elif point.z > box.end.z:
		dz = point.z - box.end.z
	return Vector2(dx, dz).length()


func _ground_top_at(game: Node, point: Vector3) -> float:
	# Ground 分支在运行时仍是按源件矩阵展开的 MultiMesh；用它复核远宅树根
	# 是否落在硬地面条带内，而不是只看自然地形函数。
	var branch: Node = game.district.get_node_or_null("Ground")
	if branch == null:
		return -999.0
	var best := -999.0
	for node: Node in branch.find_children("*", "MultiMeshInstance3D", true, false):
		var batch := node as MultiMeshInstance3D
		if batch == null or batch.multimesh == null or batch.multimesh.mesh == null:
			continue
		var mesh_aabb: AABB = batch.multimesh.mesh.get_aabb()
		for i in batch.multimesh.instance_count:
			var values: PackedFloat32Array = batch.multimesh.buffer.slice(i * 16, i * 16 + 12)
			if values.size() != 12:
				continue
			var basis := Basis(Vector3(values[0], values[4], values[8]),
					Vector3(values[1], values[5], values[9]),
					Vector3(values[2], values[6], values[10]))
			var box := _instance_aabb(mesh_aabb, batch.global_transform * Transform3D(basis,
					Vector3(values[3], values[7], values[11])))
			if point.x < box.position.x - .001 or point.x > box.end.x + .001:
				continue
			if point.z < box.position.z - .001 or point.z > box.end.z + .001:
				continue
			var top := box.end.y
			if top <= point.y + .06 and top > best:
				best = top
	return best


func _check_old_houses(game: Node, sites: Dictionary) -> void:
	# 四栋远景老房是 23:54 资源回归重点。这里检查运行时 Horizon 中的主体和
	# 两片檐板确实存在，再用母模冠幅与完整檐口水平投影复核不相交。
	var specs := [
		{
			"name": "H1", "center": Vector2(42.753902, 100.0),
			"parts": {
				"body": AABB(Vector3(37.303902, -.1200005, 95.635), Vector3(10.9, 5.503173, 8.73)),
				"roof_south": AABB(Vector3(36.8639, 5.057268, 95.2817), Vector3(11.78, 1.735809, 4.7966)),
				"roof_north": AABB(Vector3(36.8639, 5.057268, 99.9217), Vector3(11.78, 1.735809, 4.7966)),
			},
			"roof_footprint": AABB(Vector3(36.8639, 0.0, 95.2817), Vector3(11.78, 1.0, 9.4366)),
		},
		{
			"name": "H2", "center": Vector2(55.08887, 100.0),
			"parts": {
				"body": AABB(Vector3(49.63887, -.12, 95.635), Vector3(10.9, 5.171637, 8.73)),
				"roof_south": AABB(Vector3(49.19887, 4.725732, 95.2817), Vector3(11.78, 1.735809, 4.7966)),
				"roof_north": AABB(Vector3(49.19887, 4.725732, 99.9217), Vector3(11.78, 1.735809, 4.7966)),
			},
			"roof_footprint": AABB(Vector3(49.19887, 0.0, 95.2817), Vector3(11.78, 1.0, 9.4366)),
		},
		{
			"name": "H3", "center": Vector2(41.8545, 112.0),
			"parts": {
				"body": AABB(Vector3(36.4045, -.12, 107.635), Vector3(10.9, 5.217603, 8.73)),
				"roof_south": AABB(Vector3(35.9645, 4.771698, 107.2817), Vector3(11.78, 1.735809, 4.7966)),
				"roof_north": AABB(Vector3(35.9645, 4.771698, 111.9217), Vector3(11.78, 1.735809, 4.7966)),
			},
			"roof_footprint": AABB(Vector3(35.9645, 0.0, 107.2817), Vector3(11.78, 1.0, 9.4366)),
		},
		{
			"name": "H4", "center": Vector2(55.160928, 112.0),
			"parts": {
				"body": AABB(Vector3(49.710928, -.12, 107.635), Vector3(10.9, 6.278118, 8.73)),
				"roof_south": AABB(Vector3(49.27093, 5.832213, 107.2817), Vector3(11.78, 1.735809, 4.7966)),
				"roof_north": AABB(Vector3(49.27093, 5.832213, 111.9217), Vector3(11.78, 1.735809, 4.7966)),
			},
			"roof_footprint": AABB(Vector3(49.27093, 0.0, 107.2817), Vector3(11.78, 1.0, 9.4366)),
		},
	]
	var horizon: Node = game.district.get_node_or_null("Horizon")
	_check(horizon != null, "Horizon 层可读")
	var found := {}
	var roof_diagnosed := {}
	var branch_boxes := []
	if horizon != null:
		var region := AABB(Vector3(35.0, -1.0, 94.0), Vector3(27.0, 9.0, 24.0))
		for node: Node in horizon.find_children("*", "MultiMeshInstance3D", true, false):
			var batch := node as MultiMeshInstance3D
			if batch == null or batch.multimesh == null or batch.multimesh.mesh == null:
				continue
			var mesh_aabb: AABB = batch.multimesh.mesh.get_aabb()
			for i in batch.multimesh.instance_count:
				var values: PackedFloat32Array = batch.multimesh.buffer.slice(i * 16, i * 16 + 12)
				if values.size() != 12:
					continue
				var basis := Basis(Vector3(values[0], values[4], values[8]),
						Vector3(values[1], values[5], values[9]),
						Vector3(values[2], values[6], values[10]))
				var box := _instance_aabb(mesh_aabb, batch.global_transform * Transform3D(basis,
						Vector3(values[3], values[7], values[11])))
				if not box.intersects(region):
					continue
				for house: Dictionary in specs:
					for key: String in house["parts"]:
						var expected: AABB = house["parts"][key]
						if box.position.distance_to(expected.position) <= .025 \
								and box.size.distance_to(expected.size) <= .025:
							found[house["name"] + "-" + key] = true
					var footprint: AABB = house["roof_footprint"]
					var house_name: String = house["name"]
					if box.intersects(footprint.grow(.3)) and int(roof_diagnosed.get(house_name, 0)) < 24:
						roof_diagnosed[house_name] = int(roof_diagnosed.get(house_name, 0)) + 1
						print("SPRUCE_OLDHOUSE_BOX house=", house_name,
								" box=", box, " intersects=", box.intersects(footprint))
	for branch_name: String in ["Horizon", "Neighbors", "House", "Ground", "Market", "North"]:
		var branch: Node = game.district.get_node_or_null(branch_name)
		if branch == null:
			continue
		for node: Node in branch.find_children("*", "MultiMeshInstance3D", true, false):
			var batch := node as MultiMeshInstance3D
			if batch == null or batch.multimesh == null or batch.multimesh.mesh == null:
				continue
			var mesh_aabb: AABB = batch.multimesh.mesh.get_aabb()
			for i in batch.multimesh.instance_count:
				var values: PackedFloat32Array = batch.multimesh.buffer.slice(i * 16, i * 16 + 12)
				if values.size() != 12:
					continue
				var basis := Basis(Vector3(values[0], values[4], values[8]),
						Vector3(values[1], values[5], values[9]),
						Vector3(values[2], values[6], values[10]))
				var box := _instance_aabb(mesh_aabb, batch.global_transform * Transform3D(basis,
						Vector3(values[3], values[7], values[11])))
				if box.intersects(AABB(Vector3(35.0, -1.0, 94.0), Vector3(27.0, 9.0, 24.0))):
					branch_boxes.append([box, branch.name, node.name, i])
	for house: Dictionary in specs:
		for key: String in house["parts"]:
			var expected: AABB = house["parts"][key]
			var best_score := 1e12
			var best := []
			for item: Array in branch_boxes:
				var box: AABB = item[0]
				if not box.intersects(expected.grow(.5)):
					continue
				var score := box.position.distance_to(expected.position) + box.size.distance_to(expected.size)
				if score < best_score:
					best_score = score
					best = item
			print("SPRUCE_OLDHOUSE_NEAREST house=", house["name"], " part=", key,
					" expected=", expected, " best=", best, " score=", snappedf(best_score, .4))
	for house: Dictionary in specs:
		for key: String in house["parts"]:
			var marker: String = house["name"] + "-" + key
			_check(found.has(marker), "老房静态件存在 " + marker)
	var near_count := 0
	for id: Variant in sites:
		var row: Array = sites[id]
		if row[4] != "ridge_far":
			continue
		var root := _site_root(row)
		for house: Dictionary in specs:
			var footprint: AABB = house["roof_footprint"]
			var roof_gap := _point_box_gap_xz(root, footprint)
			var clearance := roof_gap - float(row[1])
			if clearance > 1.0:
				continue
			near_count += 1
			print("SPRUCE_OLDHOUSE_NEAR house=", house["name"], " id=", id,
					" root=", root, " radius=", snappedf(row[1], .000),
					" height=", snappedf(row[2], .000),
					" roof_gap=", snappedf(roof_gap, .000),
					" crown_clearance=", snappedf(clearance, .000))
			_check(clearance > 0.0, "老房屋冠幅不相交 " + house["name"] + "/" + id,
					"roof_gap=%.3f radius=%.3f clearance=%.3f" % [roof_gap, row[1], clearance])
			var ground := _ground_top_at(game, root)
			_check(ground > -900.0 and absf(root.y - ground) <= .06,
					"老房附近树根有地面支撑 " + id,
					"root_y=%.4f ground_top=%.4f delta=%.4f" % [root.y, ground, root.y - ground])
			print("SPRUCE_OLDHOUSE_ROOT house=", house["name"], " id=", id,
					" root_y=", snappedf(root.y, .000), " ground_top=", snappedf(ground, .000),
					" root_minus_ground=", snappedf(root.y - ground, .000))
	_check(near_count > 0, "老房附近存在复核样本", str(near_count))
	print("SPRUCE_OLDHOUSE_SUMMARY houses=4 parts=", found.size(), " near_trees=", near_count)


func _run() -> void:
	var trees: Resource = load("res://snow_street/library/spruces.res")
	var patch: Resource = load("res://snow_street/library/tree_patch.res")
	_check(trees != null and patch != null, "资源可读")
	if trees == null or patch == null:
		quit(1)
		return
	_check(trees.get_meta("version", 0) == 2, "雪杉库版本", str(trees.get_meta("version", 0)))
	var contact: Texture2D = trees.get_meta("contact", null)
	_check(contact != null and contact.get_size() == Vector2(480.0, 1216.0),
			"根部遮光资源", str(contact.get_size() if contact else Vector2.ZERO))
	var sites: Dictionary = trees.get_meta("sites", {})
	_check(sites.size() == 393, "雪杉总点位", str(sites.size()))
	var layer_counts := {}
	var type_counts := {}
	var near := 0
	var far := 0
	var ids := {}
	for id: Variant in sites:
		_check(not ids.has(id), "点位 ID 唯一 " + str(id))
		ids[id] = true
		var row: Array = sites[id]
		var point: Vector3 = _site_root(row)
		layer_counts[row[3]] = int(layer_counts.get(row[3], 0)) + 1
		type_counts[row[4]] = int(type_counts.get(row[4], 0)) + 1
		if row[4] == "ridge_far":
			far += 1
		else:
			near += 1
		_check(point.is_finite() and row[1] > 0.0 and row[2] > 0.0, "点位参数 " + str(id))
		_check(row[5] is int and row[5] >= 0 and row[5] <= 4, "树种编号 " + str(id))
	_check(type_counts.get("park", 0) == 20, "河滨雪杉", str(type_counts))
	_check(type_counts.get("park_edge", 0) == 1, "河坡边缘树", str(type_counts))
	print("SPRUCE layers=", layer_counts, " types=", type_counts, " near=", near, " far=", far)

	var groups := {}
	var signatures := {}
	var expected_rows := {}
	var cell_batches := {}
	var batches: Array = trees.get_meta("batches", [])
	for id: Variant in sites:
		var row: Array = sites[id]
		var far_site: bool = row[4] == "ridge_far"
		var species: int = row[5]
		var cell_size := 58.0 if far_site else 22.0
		var parts := ["trunk", "needles", "support"] if species == 3 else (
				["trunk", "branches", "needles"] if species in [2, 4] else ["trunk", "branches", "needles", "snow"])
		var lod_values := [1] if far_site else [0, 1]
		cell_batches[[row[3], far_site, floori(row[0].x / cell_size), floori(row[0].z / cell_size), species]] = parts.size() * lod_values.size()
		for lod: int in lod_values:
			var slot := species * 2 + lod
			for part: String in parts:
				var key := [row[3], far_site, lod, part]
				groups[key] = int(groups.get(key, 0)) + 1
				var row_key := [row[3], far_site, lod, part, slot]
				expected_rows[row_key] = int(expected_rows.get(row_key, 0)) + 1
				var signature := [roundi(row[0].y * 100000.0), roundi(1.0 / row[2] * 100000.0),
						1 if row[4] == "cedar_lit" else 0]
				var signature_key := [row[3], far_site, lod, signature]
				signatures[signature_key] = int(signatures.get(signature_key, 0)) + 1
	var instance_count := 0
	var actual_signatures := {}
	var actual_groups := {}
	var actual_rows := {}
	var expected_batch_count := 0
	for count: int in cell_batches.values():
		expected_batch_count += count
	_check(batches.size() == expected_batch_count, "空间分组批次数",
			"%d/%d" % [batches.size(), expected_batch_count])
	for row: Array in batches:
		var layer: String = row[0]
		var distant: bool = row[1]
		var lod: int = row[2]
		var part: String = row[3]
		var mm: MultiMesh = row[4]
		var slot: int = row[5]
		_check(part in ["trunk", "branches", "needles", "snow", "support"], "部件名 " + str(row))
		_check(lod == 0 or lod == 1, "LOD 名称 " + str(row))
		_check(slot is int and slot >= 0 and slot <= 9, "批次槽位 " + str(row))
		_check(slot % 2 == lod, "树种×LOD槽位 " + str(row))
		_check(mm != null and mm.transform_format == MultiMesh.TRANSFORM_3D and mm.use_custom_data,
				"批次头部 " + str(row))
		_check(mm.instance_count > 0 and mm.visible_instance_count == -1, "批次实例数 " + str(row))
		_check(mm.buffer.size() == mm.instance_count * 16, "批次缓冲长度 " + str(row))
		instance_count += mm.instance_count
		var finite := true
		for i in mm.instance_count:
			for value: float in mm.buffer.slice(i * 16, i * 16 + 16):
				finite = finite and is_finite(value)
			var signature := [roundi(mm.buffer[i * 16 + 13] * 100000.0),
					roundi(mm.buffer[i * 16 + 14] * 100000.0), int(round(mm.buffer[i * 16 + 15]))]
			var signature_key := [layer, distant, lod, signature]
			actual_signatures[signature_key] = int(actual_signatures.get(signature_key, 0)) + 1
		_check(finite, "批次实例矩阵有限 " + str(row))
		_check(not distant or lod == 1, "远山标记 " + str(row))
		var group_key := [layer, distant, lod, part]
		actual_groups[group_key] = int(actual_groups.get(group_key, 0)) + mm.instance_count
		var row_key := [layer, distant, lod, part, slot]
		actual_rows[row_key] = int(actual_rows.get(row_key, 0)) + mm.instance_count
	var expected_instances := 0
	for id: Variant in sites:
		var row: Array = sites[id]
		var species: int = row[5]
		var part_count := 3 if species >= 2 else 4
		var lod_count := 1 if row[4] == "ridge_far" else 2
		expected_instances += part_count * lod_count
	_check(instance_count == expected_instances, "两级实例总数",
			"%d/%d" % [instance_count, expected_instances])
	for key: Array in groups:
		var found := 0
		for row: Array in batches:
			if row[0] == key[0] and bool(key[1]) == row[1] and row[2] == key[2] and row[3] == key[3]:
				found += 1
		_check(found > 0, "LOD 覆盖 " + str(key))
	_check(actual_signatures == signatures, "全局点位签名覆盖")
	var missing_groups := groups.keys().filter(func(key): return actual_groups.get(key, 0) != groups[key])
	var extra_groups := actual_groups.keys().filter(func(key): return groups.get(key, 0) != actual_groups[key])
	_check(actual_groups == groups, "全局层级实例覆盖",
			"missing=" + str(missing_groups) + " extra=" + str(extra_groups))
	var missing_rows := expected_rows.keys().filter(func(key): return actual_rows.get(key, 0) != expected_rows[key])
	var extra_rows := actual_rows.keys().filter(func(key): return expected_rows.get(key, 0) != actual_rows[key])
	_check(actual_rows == expected_rows, "树种×LOD实例覆盖",
			"missing=" + str(missing_rows) + " extra=" + str(extra_rows))

	var shapes: PackedVector3Array = trees.get_meta("occluders", PackedVector3Array())
	_check(shapes.size() == near * 6, "近景树芯遮挡", "%d/%d" % [shapes.size(), near * 6])
	var patch_batches: Array = patch.get_meta("batches", [])
	var original := 0
	var retained := 0
	for row: Array in patch_batches:
		original += int(row[1])
		retained += int(row[5].size()) / 16
	var removed := original - retained
	_check(patch_batches.size() == 878, "旧树批次数", str(patch_batches.size()))
	_check(removed == 28845, "旧树部件移除", str(removed))
	_check(retained == original - 28845, "旧树保留件", "%d/%d" % [retained, original - 28845])
	_check(patch.has_meta("lamps_sha256"), "灯点清单摘要存在")
	var patch_meta: Dictionary = patch.get_meta("scene_data", {})
	var cut: Resource = load("res://snow_street/river_cut.res")
	var old_bulbs: PackedVector4Array = cut.get_meta("scene_data", {})["bulbs"]
	var new_bulbs: PackedVector4Array = patch_meta.get("bulbs", PackedVector4Array())
	var moved := 0
	var bulb_finite := true
	for i in mini(old_bulbs.size(), new_bulbs.size()):
		if old_bulbs[i] != new_bulbs[i]:
			moved += 1
		_check(is_equal_approx(old_bulbs[i].w, new_bulbs[i].w), "灯点强度 " + str(i))
		bulb_finite = bulb_finite and new_bulbs[i].is_finite() and new_bulbs[i].w > 0.0
	_check(old_bulbs.size() == new_bulbs.size(), "旧灯点数量", "%d/%d" % [old_bulbs.size(), new_bulbs.size()])
	_check(original - retained == 29419 - 574, "旧树灯球挂点差分", str(original - retained))
	_check(moved == 532, "跟随旧树移动灯点", str(moved))
	_check(bulb_finite, "灯点数值有限")

	var overlap_pairs := 0
	var all_overlap_pairs := 0
	var nearest_pair := ""
	var nearest_gap := 1e12
	var near_points: Array = []
	var target_ids := ["snowCedar#69", "snowCedar#70", "snowCedar#71", "snowCedar#72",
			"snowCedar#73", "snowCedar#74", "snowCedar#75", "snowCedar#76",
			"snowCedar#77", "snowCedar#78", "snowCedar#87", "snowCedar#88",
			"snowCedar#89", "snowCedar#90", "snowCedar#91", "snowCedar#92", "snowCedar#93"]
	for id: Variant in sites:
		var row: Array = sites[id]
		if row[4] != "ridge_far":
			near_points.append([id, _site_root(row), row[1]])
		if id in target_ids:
			print("SPRUCE_TARGET id=", id, " root=", _site_root(row), " radius=", row[1],
					" height=", row[2], " layer=", row[3], " type=", row[4], " species=", row[5])
	for i in near_points.size():
		for j in range(i + 1, near_points.size()):
			var a: Vector3 = near_points[i][1]
			var b: Vector3 = near_points[j][1]
			var same_row: bool = is_equal_approx(a.x, b.x) or is_equal_approx(a.z, b.z)
			var gap: float = Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) - float(near_points[i][2]) - float(near_points[j][2])
			if gap < nearest_gap:
				nearest_gap = gap
				nearest_pair = "%s/%s" % [near_points[i][0], near_points[j][0]]
			if gap < 0.0:
				all_overlap_pairs += 1
				print("SPRUCE_OVERLAP_ALL ", near_points[i][0], "/", near_points[j][0],
						" same-row=", same_row, " gap=", snappedf(gap, .001),
						" a=", near_points[i][1], " r=", near_points[i][2],
						" b=", near_points[j][1], " r=", near_points[j][2])
				if same_row:
					overlap_pairs += 1
					print("SPRUCE_OVERLAP ", near_points[i][0], "/", near_points[j][0], " gap=", snappedf(gap, .001),
						" a=", near_points[i][1], " r=", near_points[i][2],
							" b=", near_points[j][1], " r=", near_points[j][2])
	_check(overlap_pairs == 0, "近景同排树冠投影不重叠",
			"same-row=%d all-overlap=%d nearest=%s gap=%.3f" % [overlap_pairs, all_overlap_pairs, nearest_pair, nearest_gap])
	_check_window_planters(sites)
	_check_b_context(sites)
	_check_far_roots(sites)

	var game := Life.instantiate()
	var started := Time.get_ticks_usec()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	var district: Node3D = game.district
	var actual_bulbs: PackedVector4Array = district.get_meta("bulbs", PackedVector4Array())
	var actual_colors: PackedColorArray = district.get_meta("bulb_colors", PackedColorArray())
	var park: Resource = load("res://snow_street/library/park.res")
	var park_bulbs: int = park.get_meta("park", {}).get("bulbs", PackedVector4Array()).size()
	_check(actual_bulbs.size() == new_bulbs.size() + park_bulbs, "生产灯点总数",
			"%d/%d" % [actual_bulbs.size(), new_bulbs.size() + park_bulbs])
	_check(actual_bulbs.size() == actual_colors.size(), "灯色数量")
	var installed := district.find_children("*", "MultiMeshInstance3D", true, false)
	var spruce_batches := 0
	var seen_mm := {}
	for node: MultiMeshInstance3D in installed:
		var material := node.material_override as ShaderMaterial
		if material == null or material.shader == null or material.shader.resource_path != "res://snow_street/spruce.gdshader":
			continue
		spruce_batches += 1
		seen_mm[node.multimesh] = true
		var is_near_lod0: bool = node.visibility_range_end > 0.0 and node.visibility_range_begin <= 0.0
		var is_near_lod1: bool = node.visibility_range_begin > 0.0 and node.visibility_range_end <= 0.0
		var is_far: bool = node.visibility_range_begin <= 0.0 and node.visibility_range_end <= 0.0
		_check(is_near_lod0 or is_near_lod1 or is_far, "安装节点距离档", node.name)
	_check(spruce_batches == batches.size(), "生产雪杉批次数", str(spruce_batches))
	_check(seen_mm.size() == batches.size(), "生产批次实例唯一", str(seen_mm.size()))
	var grove = game.winter_sun.grove
	_check(grove.surfaces.size() == 12, "日照材质数量", str(grove.surfaces.size()))
	for material: ShaderMaterial in grove.surfaces.values():
		_check(material.get_shader_parameter("radiance_grid")
				== game.surface.get_shader_parameter("radiance_grid"), "光照网格接线")
	for key: Vector2i in grove.surfaces:
		var material: ShaderMaterial = grove.surfaces[key]
		if key.y == 1:
			_check(material.get_shader_parameter("needles") == trees.get_meta("textures")[key.x],
					"针叶贴图槽位 " + str(key))
			_check(material.get_shader_parameter("family") == key.x >> 1, "针叶树种家族 " + str(key))

	var bank := district.get_node_or_null("RiverTerrain/Ground") as MultiMeshInstance3D
	_check(bank != null and bank.material_override is ShaderMaterial, "河坡地面材质")
	if bank != null and bank.material_override is ShaderMaterial:
		_check(bank.material_override.get_shader_parameter("planting_contact") == trees.get_meta("contact"),
				"河坡根部遮光接线")
	var base := district.find_child("TeaPlanterBase", true, false) as Node3D
	_check(base != null and base.get_parent() == district.get_node("North"), "茶屋石基挂点")
	if base != null:
		var stones := base.find_children("*", "MultiMeshInstance3D", true, false)
		var foundation: Array = trees.get_meta("foundation")
		_check(stones.size() == foundation.size(), "茶屋石基批次数",
				"%d/%d" % [stones.size(), foundation.size()])
		var stone_parts := 0
		for node: MultiMeshInstance3D in stones:
			_check(node.material_override == game.surface, "茶屋石基街面材质", node.name)
			_check(node.multimesh != null and node.multimesh.instance_count > 0, "茶屋石基实例", node.name)
			stone_parts += node.multimesh.instance_count
		print("SPRUCE_FOUNDATION batches=", stones.size(), " parts=", stone_parts)

	var river_count := 0
	var output := []
	for id: Variant in sites:
		var row: Array = sites[id]
		var p: Vector3 = _site_root(row)
		if row[3] == "RiverPark":
			river_count += 1
			var ground := RiverPark.height_at(Vector2(p.x, p.z))
			_check(absf(p.y - ground) <= .04, "河坡树根贴合地形 " + str(id),
					"root=%s ground=%.3f delta=%.3f" % [p, ground, p.y - ground])
		if p.x >= 55.0 and p.x <= 69.0 and p.z >= -54.0 and p.z <= -35.0:
			var ground := RiverPark.height_at(Vector2(p.x, p.z)) if p.x >= 53.0 and p.x <= 83.0 and p.z >= -55.0 and p.z <= 21.0 else p.y
			output.append([id, row[3], row[4], p, row[1], row[2], snappedf(p.y - ground, .001)])
	output.sort_custom(func(a, b): return a[0] < b[0])
	for row: Array in output:
		print("SPRUCE_REGION id=", row[0], " layer=", row[1], " type=", row[2], " root=", row[3],
				" radius=", row[4], " height=", row[5], " root_minus_ground=", row[6])
	_check(river_count == 21, "河坡层树数", str(river_count))
	_check(ids.has("ridgeFir24#74"), "R74 已移入河坡")
	if ids.has("ridgeFir24#74"):
		var r74: Array = sites["ridgeFir24#74"]
		_check(r74[3] == "RiverPark" and r74[4] == "park_edge", "R74 类型", str(r74.slice(3, 6)))
	for front_id: String in ["snowCedar#85", "snowCedar#86"]:
		if ids.has(front_id):
			var front: Array = sites[front_id]
			var front_root: Vector3 = _site_root(front)
			_check(is_equal_approx(front_root.y, 0.15), "前庭灯树根点土面 " + front_id,
					"y=%.6f layer=%s type=%s species=%d" % [front_root.y, front[3], front[4], front[5]])
			print("SPRUCE_FRONT id=", front_id, " root=", front_root, " radius=", front[1],
					" height=", front[2], " layer=", front[3], " type=", front[4], " species=", front[5])
	_check(ids.has("snowCedar#102") and ids.has("snowCedar#103"), "茶屋庭松存在")
	_check(not output.is_empty(), "指定区域有树", str(output.size()))
	_check_bed954(game)
	_scan_window_blockers(game.district, sites)
	_check_old_houses(game, sites)

	game.free()
	await process_frame
	var elapsed := (Time.get_ticks_usec() - started) / 1000000.0
	print("SPRUCE_CHECK checks=", checks, " failed=", failures, " region=", output.size(),
			" overlaps=", overlap_pairs, " nearest=", snappedf(nearest_gap, .001),
			" seconds=", snappedf(elapsed, .001))
	quit(0 if failures == 0 else 1)
