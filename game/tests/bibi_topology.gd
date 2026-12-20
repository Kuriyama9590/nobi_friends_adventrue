extends SceneTree
## Bibi 连续头网格拓扑验收（无头、不渲染、不读写文件或存档）：
## 直接实例化 res://nobi_study/nobi.gd，设置 hero="Bibi" 加入场景树，只检查 parts.head。
## 契约：恰有一个 MeshInstance3D、预烘焙 ArrayMesh 单表面索引三角网格、坐标有限、
## 无退化面、共享索引单一连通块、每条无向边恰被两面反向使用、欧拉示性数 V-E+F=2。
## 14 版为两块分开网格，预期失败并逐网格输出摘要；主会话合入连续头网格后复测。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/bibi_topology.gd
const TARGET := "res://nobi_study/nobi.gd"
const HERO := "Bibi"
# 每条边记录两个方向的遍历次数：低位升序(小顶点->大顶点)，高位降序，够用约 1600 万条边。
const EDGE_BITS := 24
const EDGE_DESC := 1 << EDGE_BITS
const EDGE_MASK := EDGE_DESC - 1
const AREA_EPS_SQ := 1e-12

var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func finite_vec(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func _root(parent: Array[int], x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x

func _union(parent: Array[int], a: int, b: int) -> void:
	var ra := _root(parent, a)
	var rb := _root(parent, b)
	if ra != rb:
		parent[ra] = rb

func _add_edge(edges: Dictionary, n: int, u: int, v: int) -> void:
	var lo := u if u < v else v
	var hi := v if u < v else u
	var key := lo * n + hi
	edges[key] = int(edges.get(key, 0)) + (1 if u < v else EDGE_DESC)

## 读取单个 MeshInstance3D 的表面 0，返回规模、退化、连通性、坏边与欧拉示性数。
func analyze(mi: MeshInstance3D) -> Dictionary:
	var mesh: Mesh = mi.mesh
	var info := {
		"name": String(mi.name),
		"mesh_class": mesh.get_class() if mesh != null else "<null>",
		"readable": false, "surfaces": 0, "primitive_ok": false, "indexed": false,
		"verts": 0, "tris": 0, "trailing": 0, "finite_bad": 0, "index_bad": 0,
		"degenerate": 0, "deg_index": 0, "deg_area": 0,
		"used": 0, "unused": 0, "components": 0,
		"edges": 0, "bad_edges": 0, "boundary": 0, "nonmanifold": 0, "same_dir": 0,
		"euler": 0
	}
	if not (mesh is ArrayMesh):
		return info
	var am := mesh as ArrayMesh
	info["surfaces"] = am.get_surface_count()
	if int(info["surfaces"]) < 1:
		return info
	info["primitive_ok"] = am.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES
	var arrays: Array = am.surface_get_arrays(0)
	if arrays.is_empty():
		return info
	var verts_var: Variant = arrays[Mesh.ARRAY_VERTEX]
	if not (verts_var is PackedVector3Array):
		return info
	var verts: PackedVector3Array = verts_var
	var n := verts.size()
	info["verts"] = n
	var finite_bad := 0
	for v in verts:
		if not finite_vec(v):
			finite_bad += 1
	info["finite_bad"] = finite_bad
	var idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
	if not (idx_var is PackedInt32Array):
		return info
	var indices: PackedInt32Array = idx_var
	info["indexed"] = true
	if not bool(info["primitive_ok"]) or n == 0 or indices.is_empty():
		return info
	info["readable"] = true
	var trailing := indices.size() % 3
	var tri_count := indices.size() / 3
	info["trailing"] = trailing
	info["tris"] = tri_count
	var parent: Array[int] = []
	parent.resize(n)
	for i in n:
		parent[i] = i
	var used := PackedByteArray()
	used.resize(n)
	var edges := {}
	var index_bad := 0
	var deg_index := 0
	var deg_area := 0
	for t in tri_count:
		var a := indices[t * 3]
		var b := indices[t * 3 + 1]
		var c := indices[t * 3 + 2]
		if a < 0 or a >= n or b < 0 or b >= n or c < 0 or c >= n:
			index_bad += 1
			continue
		if a == b or b == c or a == c:
			deg_index += 1
		else:
			var ab := verts[b] - verts[a]
			var ac := verts[c] - verts[a]
			var area_sq := ab.cross(ac).length_squared()
			if not is_finite(area_sq) or area_sq <= AREA_EPS_SQ:
				deg_area += 1
		used[a] = 1
		used[b] = 1
		used[c] = 1
		_union(parent, a, b)
		_union(parent, b, c)
		_add_edge(edges, n, a, b)
		_add_edge(edges, n, b, c)
		_add_edge(edges, n, c, a)
	var used_count := 0
	var comps := 0
	for i in n:
		if used[i] != 0:
			used_count += 1
			if _root(parent, i) == i:
				comps += 1
	var bad := 0
	var boundary := 0
	var nonmanifold := 0
	var same_dir := 0
	for key in edges:
		var val: int = edges[key]
		var asc := val & EDGE_MASK
		var desc := val >> EDGE_BITS
		if asc == 1 and desc == 1:
			continue
		bad += 1
		var total := asc + desc
		if total == 1:
			boundary += 1
		elif total > 2:
			nonmanifold += 1
		else:
			same_dir += 1
	info["index_bad"] = index_bad
	info["degenerate"] = deg_index + deg_area
	info["deg_index"] = deg_index
	info["deg_area"] = deg_area
	info["used"] = used_count
	info["unused"] = n - used_count
	info["components"] = comps
	info["edges"] = edges.size()
	info["bad_edges"] = bad
	info["boundary"] = boundary
	info["nonmanifold"] = nonmanifold
	info["same_dir"] = same_dir
	info["euler"] = used_count - edges.size() + tri_count
	return info

func summary(info: Dictionary) -> String:
	if not bool(info["readable"]):
		return "%s: %s 表面=%d 顶点=%d 索引网格=%s 三角=%s（不可读）" % [
			info["name"], info["mesh_class"], info["surfaces"], info["verts"],
			"是" if bool(info["indexed"]) else "否",
			"是" if bool(info["primitive_ok"]) else "否"]
	return "%s: %s 表面=%d 顶点=%d 三角=%d 未引用=%d 非有限坐标=%d 越界索引=%d 退化面=%d(索引%d/面积%d) 连通块=%d 边=%d 坏边=%d(边界%d/非流形%d/同向%d) V-E+F=%d" % [
		info["name"], info["mesh_class"], info["surfaces"], info["verts"], info["tris"],
		info["unused"], info["finite_bad"], info["index_bad"], info["degenerate"],
		info["deg_index"], info["deg_area"], info["components"], info["edges"],
		info["bad_edges"], info["boundary"], info["nonmanifold"], info["same_dir"], info["euler"]]

func evaluate(info: Dictionary) -> void:
	check(bool(info["readable"]), "Bibi 头部网格应可读取为索引三角网格（%s）" % summary(info))
	if not bool(info["readable"]):
		return
	check(String(info["mesh_class"]) == "ArrayMesh", "Bibi 头部应为 ArrayMesh，实际 %s" % info["mesh_class"])
	check(int(info["surfaces"]) == 1, "Bibi 头部表面数应为 1，实际 %d" % info["surfaces"])
	check(bool(info["primitive_ok"]) and bool(info["indexed"]), "Bibi 头部表面应为索引三角网格")
	check(int(info["verts"]) > 0 and int(info["tris"]) > 0 and int(info["trailing"]) == 0, "Bibi 头部网格为空或索引数非 3 的倍数")
	check(int(info["finite_bad"]) == 0, "Bibi 头部顶点含非有限坐标：%d" % info["finite_bad"])
	check(int(info["index_bad"]) == 0, "Bibi 头部含越界索引三角面：%d" % info["index_bad"])
	check(int(info["degenerate"]) == 0, "Bibi 头部含退化面：%d（索引重合 %d，面积近似零 %d）" % [info["degenerate"], info["deg_index"], info["deg_area"]])
	check(int(info["components"]) == 1, "Bibi 头部按共享索引应恰有 1 个连通块，实际 %d" % info["components"])
	check(int(info["bad_edges"]) == 0, "Bibi 头部每条无向边应恰被两面反向使用，坏边 %d（边界 %d，非流形 %d，同向 %d）" % [info["bad_edges"], info["boundary"], info["nonmanifold"], info["same_dir"]])
	check(int(info["euler"]) == 2, "Bibi 头部欧拉示性数 V-E+F 应为 2，实际 %d" % info["euler"])

func run() -> void:
	if not ResourceLoader.exists(TARGET, "Script"):
		push_error("缺少 %s" % TARGET)
		quit(1)
		return
	var script := load(TARGET) as GDScript
	if script == null or not script.can_instantiate():
		push_error("%s 无法实例化" % TARGET)
		quit(1)
		return
	var model := script.new() as Node3D
	if model == null:
		push_error("%s 应 extends Node3D" % TARGET)
		quit(1)
		return
	model.set("hero", HERO)
	root.add_child(model)
	await process_frame
	var soft:="--soft" in OS.get_cmdline_user_args()
	if soft or "--bibi18" in OS.get_cmdline_user_args():
		var skull:MeshInstance3D=model.parts.head.get_child(0)
		skull.mesh=preload("res://nobi_study/bibi_round.gd").build(skull.mesh,soft)
	check(String(model.get("hero")) == HERO, "模型 hero 应为 %s，实际 %s" % [HERO, str(model.get("hero"))])
	var parts: Variant = model.get("parts")
	var head: Node3D = null
	if parts is Dictionary:
		head = (parts as Dictionary).get("head") as Node3D
	check(head != null, "Bibi 缺少 parts.head")
	var nodes: Array = head.find_children("*", "MeshInstance3D", true, false) if head != null else []
	print("Bibi topology: 直接实例化 %s，hero=%s，检查 parts.head 下 MeshInstance3D" % [TARGET, HERO])
	var names := PackedStringArray()
	var infos: Array[Dictionary] = []
	for node in nodes:
		var mi := node as MeshInstance3D
		names.append(String(mi.name))
		var info := analyze(mi)
		infos.append(info)
		print("Bibi topology: " + summary(info))
	check(nodes.size() == 1, "Bibi parts.head 下应恰有 1 个 MeshInstance3D，实际 %d 个（%s）" % [nodes.size(), ", ".join(names)])
	if nodes.size() == 1:
		evaluate(infos[0])
	else:
		print("Bibi topology: 节点数不为 1，整体契约按失败处理；上方为各网格的独立摘要")
	print("Bibi topology: %d checks，%d failed（%s）" % [checks, failed, "PASS" if failed == 0 else "FAIL"])
	model.free()
	quit(1 if failed else 0)
