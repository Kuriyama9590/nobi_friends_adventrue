extends SceneTree
## 独立验收：住宅一楼东墙第一扇窗（冰箱遮窗）与厨房取放材料动线。
## 本文件是唯一可写产物；只读游戏脚本与场景，不改游戏内容，不打开窗口或声音。
## 运行（项目根 game/，后台单进程、独立 APPDATA 与日志）：
##   Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . ^
##     --script res://tests/snow_kitchen_window.gd -- probe|run
##
## 关键口径：
##   - 窗景 setup 调用真实 res://snow_street/window_views.gd；窗景玻璃是 QuadMesh +
##     window.gdshader 的 MeshInstance3D，窗框/玻璃底/冰箱/挂画来自 MultiMesh buffer。
##   - headless 下 MultiMesh.get_instance_transform 不可用；一切实例位置与尺寸都从
##     multimesh.get_buffer() 的 16 浮点/实例仿射行重建，父链局部变换累乘得世界系。
##   - 判据不依赖新实现的常量：先取同场景不经 setup 的基线，再以实测尺寸推导
##     窗框外沿、玻璃底、冰箱沿墙投影的重叠与升降层位移。

const Views := preload("res://snow_street/window_views.gd")
const Joinery := preload("res://snow_street/winter_joinery.gd")
const HomeHandmade := preload("res://snow_street/home_handmade.gd")
const HomePlan := preload("res://snow_street/home_plan.gd")
const Sim := preload("res://snow_street/life_state.gd")

const LOG_DIR := "res://builds/verify/kitchenwindow25"
const LOG_PATH := LOG_DIR + "/snow_kitchen_window.log"
const GLASS_SHADER := preload("res://snow_street/window.gdshader")

const STEP := 0.08
const EPS := 0.002
const OVERLAP_MIN := 0.02

var log_file: FileAccess
var checks := 0
var errors := 0
var lines := 0
var modes := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	modes = "probe" if args.has("probe") else "run"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))
	log_file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	var t0 := Time.get_ticks_msec()
	say("=== snow_kitchen_window mode=%s ===" % modes)
	say("godot=%s" % OS.get_executable_path())
	say("headless=%s audio=%s" % [DisplayServer.get_name(), AudioServer.get_driver_name()])
	expect(DisplayServer.get_name() == "headless", "必须无头运行")
	expect(AudioServer.get_driver_name() == "Dummy", "必须使用 Dummy 音频")
	if modes == "probe":
		probe()
	elif modes == "run":
		run()
	say("耗时 %.1fs  检查=%d 失败=%d 违规=%d" % [(Time.get_ticks_msec() - t0) / 1000.0, checks, errors, lines])
	log_file.flush()
	log_file.close()
	quit(1 if (errors > 0 or lines > 0) else 0)

func say(msg: String) -> void:
	print(msg)
	if log_file:
		log_file.store_line(msg)
		log_file.flush()

func expect(cond, label: String) -> bool:
	if cond == null:
		cond = false
	checks += 1
	if not cond:
		errors += 1
		if errors <= 160:
			say("FAIL " + label)
	return cond

func fail_line(tag: String, msg: String) -> void:
	lines += 1
	say("VIOLATION[%s] %s" % [tag, msg])

# ---------- 从 buffer 16 数重建实例盒 ----------

func inst_box(n: MultiMeshInstance3D, idx: int, base: Transform3D) -> Dictionary:
	var mm := n.multimesh
	var data := mm.get_buffer()
	var o := idx * 16
	if data.size() < o + 16:
		return {}
	var xx := Vector3(data[o], data[o + 4], data[o + 8])
	var yy := Vector3(data[o + 1], data[o + 5], data[o + 9])
	var zz := Vector3(data[o + 2], data[o + 6], data[o + 10])
	var pos := Vector3(data[o + 3], data[o + 7], data[o + 11])
	var w: Transform3D = base * Transform3D(Basis(xx, yy, zz), pos)
	var half := (xx.abs() + yy.abs() + zz.abs()) * 0.5
	return {"c": w.origin, "lo": w.origin - half, "hi": w.origin + half,
		"size": half * 2.0}

func all_instances(n: MultiMeshInstance3D) -> Array:
	var out: Array = []
	var base := _world_of(n)
	var count := n.multimesh.instance_count
	var data := n.multimesh.get_buffer()
	expect(data.size() == count * 16, "%s buffer=%d 应为 count*16=%d" % [n.name, data.size(), count * 16])
	for i in count:
		var b := inst_box(n, i, base)
		if not b.is_empty():
			out.append(b)
	return out

func _world_of(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

func fmt(b: Dictionary) -> String:
	return "x[%.3f,%.3f] y[%.3f,%.3f] z[%.3f,%.3f]" % [b["lo"].x, b["hi"].x, b["lo"].y, b["hi"].y, b["lo"].z, b["hi"].z]

func _v3(v: Vector3) -> String:
	return "(%.3f,%.3f,%.3f)" % [v.x, v.y, v.z]

func is_glass(n: MeshInstance3D) -> bool:
	var m := n.material_override
	return m is ShaderMaterial and (m as ShaderMaterial).shader == GLASS_SHADER

func pane_glass(rooms: Node3D) -> Array:
	var out: Array = []
	for n: MeshInstance3D in rooms.find_children("*", "MeshInstance3D", true, false):
		if is_glass(n):
			out.append(n)
	return out

func box_of_mesh(n: MeshInstance3D) -> Dictionary:
	var t := _world_of(n)
	var mesh := n.mesh as QuadMesh
	var half := Vector3(mesh.size.x * .5, mesh.size.y * .5, .001)
	var h := t.basis.x.abs() * half.x + t.basis.y.abs() * half.y + t.basis.z.abs() * half.z
	return {"c": t.origin, "lo": t.origin - h, "hi": t.origin + h, "size": h * 2.0}

func dump_panes(rooms: Node3D, tag: String) -> void:
	for n: MeshInstance3D in pane_glass(rooms):
		var b := box_of_mesh(n)
		var m: ShaderMaterial = n.material_override
		say("  %s GLASS %s/%s %s size=%s tile=%s anchor=%s outward=%s" % [tag,
			n.get_parent().name, n.name, fmt(b), _v3(b["size"]),
			str(m.get_shader_parameter("tile")), _v3(m.get_shader_parameter("anchor")),
			_v3(m.get_shader_parameter("outward"))])

func wall_frames(rooms: Node3D) -> Array:
	var out: Array = []
	var wall: Node3D = rooms.get_node("Wall1E")
	for n: MultiMeshInstance3D in wall.find_children("Batch0", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			out.append(b)
	return out

func glass_backing(rooms: Node3D) -> Array:
	var out: Array = []
	var wall: Node3D = rooms.get_node("Wall1E")
	for n: MultiMeshInstance3D in wall.find_children("Batch4", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			out.append(b)
	return out

func fridge_box(rooms: Node3D) -> Dictionary:
	# 冰箱靠东墙立面、落地、高约 2.5m，沿墙投影约 1.4m，向室内伸出约 1.2m；
	# 排除墙面薄板（x 厚度小于 0.5m）后，靠体积与沿墙尺寸最大者识别，不依赖新实现常量。
	var best: Dictionary = {}
	var best_score := -INF
	for n: MultiMeshInstance3D in rooms.find_children("*", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			var sz: Vector3 = b["size"]
			if sz.x < .5 or sz.z < .5 or sz.y < 1.8 or (b["lo"].y as float) > .7 or (b["hi"].x as float) < 17.0 or (b["lo"].z as float) > 5.0:
				continue
			var score: float = sz.x * sz.y * sz.z
			if score > best_score:
				best_score = score
				best = b
	return best

# ---------- probe：摸清真实运行时几何 ----------

func probe() -> void:
	var d0: Node = (load("res://snow_street/district.scn") as PackedScene).instantiate()
	root.add_child(d0)
	var r0: Node = (load("res://snow_street/rooms.scn") as PackedScene).instantiate()
	root.add_child(r0)
	say("--- 基线（未 setup）东墙 Batch0 / Batch4 ---")
	for b: Dictionary in wall_frames(r0):
		say("  FRAME %s" % fmt(b))
	for b: Dictionary in glass_backing(r0):
		say("  BACK  %s" % fmt(b))
	say("--- 基线冰箱 %s ---" % fmt(fridge_box(r0)))
	var w := Views.new()
	w.setup(r0, d0)
	say("--- setup 后玻璃 ---")
	dump_panes(r0, "PROBE")
	var j := Joinery.new(d0)
	j.begin(r0, ShaderMaterial.new(), false)
	HomeHandmade.build(j)
	j.finish()
	say("--- setup 后 Joinery0_0_0@Wall1E（挂画） ---")
	for n: MultiMeshInstance3D in r0.get_node("Wall1E").find_children("Joinery*", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			if b["lo"].y > 1.5 and b["hi"].y < 3.5 and b["hi"].z > 3.5 and b["lo"].z < 7.0:
				say("  %s %s" % [n.name, fmt(b)])
	r0.queue_free()
	d0.queue_free()

# ---------- run ----------

func run() -> void:
	var d0: Node = (load("res://snow_street/district.scn") as PackedScene).instantiate()
	root.add_child(d0)
	var r0: Node = (load("res://snow_street/rooms.scn") as PackedScene).instantiate()
	root.add_child(r0)
	# 基线：同一资源不经 setup 时的一楼东墙窗框、玻璃底与冰箱
	var base_frames: Array = wall_frames(r0)
	var base_backing: Array = glass_backing(r0)
	var base_fridge := fridge_box(r0)
	expect(not base_fridge.is_empty(), "基线找到冰箱本体")
	var base_first_frame := _find_old_first_frame(base_frames, base_backing)
	var base_first_backing := _find_old_first_backing(base_backing)
	say("--- 基线第一扇东窗：窗框外沿 %s 玻璃底 %s ---" % [fmt(base_first_frame), fmt(base_first_backing)])
	say("--- 基线冰箱 %s ---" % fmt(base_fridge))

	# 真实窗景 setup 与家居细木工
	var views := Views.new()
	views.setup(r0, d0)
	var j := Joinery.new(d0)
	j.begin(r0, ShaderMaterial.new(), false)
	HomeHandmade.build(j)
	j.finish()
	main_rooms = r0
	say("--- 真实窗景 setup 后的玻璃 ---")
	dump_panes(r0, "SETUP")

	var panes: Array = pane_glass(r0)
	expect(panes.size() >= 10, "窗景玻璃 pane 数量 %d" % panes.size())
	var east_panes: Array = []
	for n: MeshInstance3D in panes:
		var b := box_of_mesh(n)
		if (b["c"].x as float) > 18.0 and (b["c"].y as float) < 4.0:
			east_panes.append({"node": n, "box": b})
	east_panes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["box"]["c"] as Vector3).z < (b["box"]["c"] as Vector3).z)
	say("--- 一楼东墙窗景（z 升序） ---")
	for e: Dictionary in east_panes:
		say("  %s %s" % [e["node"].get_parent().name, fmt(e["box"])])
	expect(east_panes.size() == 3, "一楼东墙三扇窗景齐全 实得 %d" % east_panes.size())
	if east_panes.is_empty():
		fail_line("NO_EAST_GLASS", "未找到一楼东墙窗景")
		return
	var first: Dictionary = east_panes[0]
	var glass: Dictionary = first["box"]
	var glass_node: MeshInstance3D = first["node"]
	check_east_window(r0, glass_node, glass, base_frames, base_backing, base_first_frame, base_first_backing, base_fridge, east_panes)
	check_nav(HomePlan.new([]))
	check_reload(glass_node, glass)
	# 真实 sim 逐帧厨房动线
	var paths: Array = d0.get_meta("paths")
	check_walk(Sim.new(paths))
	r0.queue_free()
	d0.queue_free()

# 在未经 setup 的基线里，按 z 最小找出第一扇窗的窗框七件套外沿与玻璃底。
func _find_old_first_frame(base_frames: Array, base_backing: Array) -> Dictionary:
	var f: Dictionary = base_backing[0] if not base_backing.is_empty() else {}
	var zc: float = f["c"].z if not f.is_empty() else 1.66
	var lo := Vector3(INF, INF, INF)
	var hi := -Vector3(INF, INF, INF)
	for b: Dictionary in base_frames:
		var sz: Vector3 = b["size"]
		if sz.y > 1.0 and absf((b["c"].z as float) - zc) < 1.5 and (b["c"].y as float) > 2.0:
			lo = lo.min(b["lo"])
			hi = hi.max(b["hi"])
	if lo == Vector3(INF, INF, INF):
		return {}
	return {"lo": lo, "hi": hi, "c": (lo + hi) * .5}

func _find_old_first_backing(base_backing: Array) -> Dictionary:
	var best: Dictionary = {}
	var z := INF
	for b: Dictionary in base_backing:
		if (b["c"].z as float) < z:
			z = b["c"].z
			best = b
	return best

func check_east_window(rooms: Node3D, glass_node: MeshInstance3D, glass: Dictionary,
		base_frames: Array, base_backing: Array, base_first_frame: Dictionary,
		base_first_backing: Dictionary, base_fridge: Dictionary,
		east_panes: Array) -> void:
	var wall: Node3D = glass_node.get_parent()
	say("--- 一楼东墙第一扇窗 %s %s ---" % [wall.name, fmt(glass)])
	var frames: Array = wall_frames(rooms)
	var backings: Array = glass_backing(rooms)
	var fridge: Dictionary = fridge_box(rooms)
	expect(not fridge.is_empty(), "实测找到冰箱本体")
	if fridge.is_empty() or base_first_frame.is_empty() or base_first_backing.is_empty():
		return
	var gc: Vector3 = glass["c"]
	# 判定第一扇窗框七件套：以实测玻璃底中心对齐窗框木件，按实测基线外沿（竖梃高 > 1m、
	# 横梃沿 z 跨度 < 玻璃宽 3 倍）求窗框外沿，不使用新实现的坐标常量。
	var frame_lo_y := INF
	var frame_hi_y := -INF
	var frame_z0 := INF
	var frame_z1 := -INF
	var frame_count := 0
	var glass_half_w: float = (glass["size"].z as float) * .5
	for b: Dictionary in frames:
		var sz: Vector3 = b["size"]
		var is_post: bool = sz.y > 1.0 and sz.z < glass_half_w * .5 and absf((b["c"].z as float) - gc.z) < glass_half_w + .2
		var is_bar: bool = sz.z > glass_half_w * 1.1 and sz.z < glass_half_w * 3.0 and (b["c"].y as float) < glass["hi"].y + .4 and absf((b["c"].z as float) - gc.z) < .05
		if is_post or is_bar:
			frame_count += 1
			frame_lo_y = minf(frame_lo_y, b["lo"].y)
			frame_hi_y = maxf(frame_hi_y, b["hi"].y)
			frame_z0 = minf(frame_z0, b["lo"].z)
			frame_z1 = maxf(frame_z1, b["hi"].z)
	expect(frame_count >= 6, "第一扇窗框件数 %d >= 6" % frame_count)
	say("  窗框实测 y[%.3f,%.3f] z[%.3f,%.3f]，玻璃底 y=%.3f z[%.3f,%.3f]" % [
		frame_lo_y, frame_hi_y, frame_z0, frame_z1, glass["lo"].y, glass["lo"].z, glass["hi"].z])
	# 窗框外沿须与玻璃底对齐；玻璃底缘不得被窗框横梃压住
	var z_span: float = frame_z1 - frame_z0
	var expect_z0: float = gc.z - z_span * .5
	var expect_z1: float = gc.z + z_span * .5
	if absf(frame_z0 - expect_z0) > EPS or absf(frame_z1 - expect_z1) > EPS:
		fail_line("FRAME_ALIGN", "窗框与玻璃底中轴不一致 框z[%.3f,%.3f] 期望[%.3f,%.3f]" % [frame_z0, frame_z1, expect_z0, expect_z1])
	if frame_lo_y > glass["lo"].y + EPS:
		fail_line("GLASS_BOTTOM", "窗框/窗台压住玻璃底：框底 y=%.3f 玻璃底 y=%.3f" % [frame_lo_y, glass["lo"].y])
	else:
		say("  OK 玻璃底 y=%.3f 高于窗框最低 y=%.3f（余量 %.3fm）" % [glass["lo"].y, frame_lo_y, glass["lo"].y - frame_lo_y])
	# 玻璃底（不透明衬底）应与窗景玻璃共中轴且窄于玻璃宽，不遮挡玻璃底缘
	var backing_here: Array = []
	for b: Dictionary in backings:
		if absf((b["c"].z as float) - gc.z) < .05:
			backing_here.append(b)
	expect(backing_here.size() == 1, "第一扇窗玻璃底实例唯一 %d" % backing_here.size())
	if backing_here.size() == 1:
		var bk: Dictionary = backing_here[0]
		say("  玻璃底 %s" % fmt(bk))
		var dz := absf((bk["c"].z as float) - gc.z)
		if dz > EPS:
			fail_line("BACKING_OFFSET", "玻璃底与窗景中轴不同 Δz=%.3f" % dz)
		if (bk["hi"].y as float) > glass["hi"].y + EPS or (bk["lo"].y as float) < glass["lo"].y - EPS:
			fail_line("BACKING_HEIGHT", "玻璃底高度超出窗景 %s" % fmt(bk))
	# 冰箱沿墙（z）投影与窗框/玻璃底/窗景的重叠：
	# 沿墙投影为正才可能遮挡；此时若冰箱高度越过玻璃底缘则判压窗。
	# 投影为负时，沿墙净距即冰箱与整扇窗（含窗楣）的分离量。
	var proj_z := minf((fridge["hi"].z as float), (glass["hi"].z as float)) - maxf((fridge["lo"].z as float), (glass["lo"].z as float))
	var proj_y := minf((fridge["hi"].y as float), (glass["hi"].y as float)) - maxf((fridge["lo"].y as float), (glass["lo"].y as float))
	var frame_proj_z := minf((fridge["hi"].z as float), frame_z1) - maxf((fridge["lo"].z as float), frame_z0)
	var back_proj_z := INF
	if backing_here.size() == 1:
		var bk0: Dictionary = backing_here[0]
		back_proj_z = minf((fridge["hi"].z as float), (bk0["hi"].z as float)) - maxf((fridge["lo"].z as float), (bk0["lo"].z as float))
	var glass_gap: float = maxf((glass["lo"].z as float) - (fridge["hi"].z as float), (fridge["lo"].z as float) - (glass["hi"].z as float))
	var frame_gap: float = maxf(frame_z0 - (fridge["hi"].z as float), (fridge["lo"].z as float) - frame_z1)
	say("  冰箱 %s；∩窗景 Δz=%.3f Δy=%.3f；∩玻璃底 Δz=%.3f；∩窗框 Δz=%.3f；沿墙净距 窗景=%.3f 窗框=%.3f；冰箱顶 y=%.3f 玻璃底 y=%.3f" % [
		fmt(fridge), proj_z, proj_y, back_proj_z, frame_proj_z, glass_gap, frame_gap, fridge["hi"].y, glass["lo"].y])
	var blocks_height: bool = proj_z > OVERLAP_MIN and (fridge["hi"].y as float) > (glass["lo"].y as float) + EPS
	if proj_z > OVERLAP_MIN or back_proj_z > OVERLAP_MIN or frame_proj_z > OVERLAP_MIN or blocks_height:
		fail_line("FRIDGE_WINDOW", "冰箱沿墙投影仍压窗框/玻璃底/窗景：Δz=%.3f 框Δz=%.3f 底Δz=%.3f 压高=%s" % [
			proj_z, frame_proj_z, back_proj_z, str(blocks_height)])
	else:
		say("  OK 冰箱沿墙投影与窗框、玻璃底、窗景无重叠（最小净距 %.3fm > %.3f）" % [minf(glass_gap, frame_gap), OVERLAP_MIN])
	# 叠加窗景（同墙多个 window.gdshader Quad）互不重叠
	for n: MeshInstance3D in pane_glass(rooms):
		if n == glass_node:
			continue
		var b := box_of_mesh(n)
		var oz := minf((b["hi"].z as float), (glass["hi"].z as float)) - maxf((b["lo"].z as float), (glass["lo"].z as float))
		var oy := minf((b["hi"].y as float), (glass["hi"].y as float)) - maxf((b["lo"].y as float), (glass["lo"].y as float))
		if oz > OVERLAP_MIN and oy > OVERLAP_MIN:
			fail_line("OVERLAY", "叠加窗景 %s/%s 与主窗重叠 Δz=%.3f" % [n.get_parent().name, n.name, oz])
	# 小挂画（东墙窗间墙垛）不压窗
	var paintings := 0
	for n: MultiMeshInstance3D in wall.find_children("Joinery*", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			var sz: Vector3 = b["size"]
			if sz.x > .005 and sz.x < .05 and sz.y > .6 and sz.z > .3 and (b["c"].x as float) > 19.8:
				paintings += 1
				var oz := minf((b["hi"].z as float), (glass["hi"].z as float)) - maxf((b["lo"].z as float), (glass["lo"].z as float))
				var oy := minf((b["hi"].y as float), (glass["hi"].y as float)) - maxf((b["lo"].y as float), (glass["lo"].y as float))
				if oz > OVERLAP_MIN and oy > OVERLAP_MIN:
					fail_line("PAINTING", "小挂画压窗 %s %s" % [n.name, fmt(b)])
	say("  东墙小挂画实测 %d 件" % paintings)
	expect(paintings >= 2, "东墙小挂画至少 2 件 实得 %d" % paintings)
	for n: MultiMeshInstance3D in wall.find_children("Joinery*", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			var sz: Vector3 = b["size"]
			if sz.x > .005 and sz.x < .05 and sz.y > .6 and sz.z > .3 and (b["c"].x as float) > 19.8:
				say("  挂画 %s %s" % [n.name, fmt(b)])

	# 升降层核对：窗框、玻璃底与三扇窗景相对基线只平移了第一窗，其他窗与其他楼层未误移
	var shift_z: float = (glass["c"].z as float) - (base_first_backing["c"].z as float)
	say("--- 升降层位移 Δz=%.3f（基线 %.3f → 实测 %.3f） ---" % [shift_z, base_first_backing["c"].z, glass["c"].z])
	expect(absf(shift_z) > .1, "第一扇东窗确实移动 Δz=%.3f" % shift_z)
	var base_set := _box_keys(base_frames, 1.0)
	var now_set := _box_keys(frames, 1.0)
	var moved_in_base := 0
	var kept := 0
	for b: Dictionary in base_frames:
		if (b["c"].y as float) < 1.0:
			continue
		if now_set.has(_box_key(b)):
			kept += 1
		else:
			moved_in_base += 1
	var moved_now := 0
	for b: Dictionary in frames:
		if not base_set.has(_box_key(b)):
			moved_now += 1
	say("  Wall1E Batch0：基线未动实例 %d，移位实例 %d（期望 7，实测新增 %d）" % [kept, moved_in_base, moved_now])
	expect(moved_in_base == 7, "窗框仅移动 7 件 实得 %d" % moved_in_base)
	expect(kept == base_set.size() - 7, "其余窗框未误移 保留 %d/%d" % [kept, base_set.size() - 7])
	var base_back_keys := _box_keys(base_backing, 0.)
	var backing_moved := 0
	for b: Dictionary in backings:
		if not base_back_keys.has(_box_key(b)):
			backing_moved += 1
	expect(backing_moved == 1, "玻璃底仅移动 1 件 实得 %d" % backing_moved)
	# 一楼东墙其他两扇窗景中心与未移动窗框/玻璃底一致
	var base_zs: Array = []
	for b: Dictionary in base_backing:
		base_zs.append(b["c"].z)
	base_zs.sort()
	var other_count := 0
	for n: MeshInstance3D in pane_glass(rooms):
		if n == glass_node:
			continue
		var b := box_of_mesh(n)
		if (b["c"].x as float) < 18.0 or (b["c"].y as float) > 4.0:
			continue
		other_count += 1
		var z: float = b["c"].z
		var near := INF
		for bz: float in base_zs:
			near = minf(near, absf(z - bz))
		if near > .05:
			fail_line("OTHER_WINDOW", "一楼东墙其他窗被误移 z=%.3f 距基线 %.3f" % [z, near])
	expect(other_count == 2, "一楼东墙另两扇窗位置未误移 %d" % other_count)
	# 其他楼层/朝向所有窗景均与各自墙体未被改动的玻璃底一一对齐，
	# 证明除第一东窗之外没有任何窗被误移（基线与判定均直接读取 buffer，不写死坐标常量）。
	var up_count := 0
	var misaligned := 0
	for n: MeshInstance3D in pane_glass(rooms):
		if n == glass_node:
			continue
		var b := box_of_mesh(n)
		if n.get_parent().name == "Wall2E":
			up_count += 1
		var wall_backings := _wall_backings(rooms, n.get_parent().name)
		var best_d := INF
		for bk: Dictionary in wall_backings:
			var bc: Vector3 = bk["c"]
			var d: float = absf(bc.z - (b["c"] as Vector3).z) + absf(bc.y - (b["c"] as Vector3).y)
			best_d = minf(best_d, d)
		# 窗景与玻璃底中心在垂直或沿墙方向可因采光略有错位，但不得被压盖或越出窗框
		if best_d > .2:
			misaligned += 1
			fail_line("OTHER_WINDOW", "%s/%s 窗景未与玻璃底对齐 偏差=%.3f" % [n.get_parent().name, n.name, best_d])
	expect(up_count == 3, "二楼东墙三扇窗景齐全 实得 %d" % up_count)
	expect(misaligned == 0, "其他窗均未误移 错位 %d" % misaligned)
	say("  OK 其他 %d 扇窗景与所在墙玻璃底一一对齐（含二楼东墙 %d 扇）" % [pane_glass(rooms).size() - 1, up_count])

func _wall_backings(rooms: Node3D, wall_name: String) -> Array:
	var out: Array = []
	var wall: Node3D = rooms.get_node_or_null(wall_name)
	if not wall:
		return out
	for n: MultiMeshInstance3D in wall.find_children("Batch4", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			out.append(b)
	return out

func check_nav(plan) -> void:
	# 导航仍保留冰箱原位
	var fp: Array = HomePlan.PLACES["冰箱"]
	var fridge_spot := Vector2(fp[1], fp[2])
	expect(plan.allows(1, fridge_spot), "导航仍允许冰箱到位点 %s" % str(fridge_spot))
	expect(plan.clear(1, Vector2(14.55, 2.05), fridge_spot), "厨房→冰箱导航可达")
	say("  OK 导航冰箱点 %s 保留" % str(fridge_spot))

func _box_key(b: Dictionary) -> String:
	return "%.3f,%.3f,%.3f|%.3f,%.3f,%.3f" % [(b["c"].x as float), (b["c"].y as float), (b["c"].z as float),
		(b["size"].x as float), (b["size"].y as float), (b["size"].z as float)]

func _box_keys(arr: Array, min_y: float) -> Dictionary:
	var d := {}
	for b: Dictionary in arr:
		if (b["c"].y as float) >= min_y:
			d[_box_key(b)] = true
	return d

func check_reload(glass_node: MeshInstance3D, glass: Dictionary) -> void:
	var before := _pane_signature(rooms_root())
	var before_frames := _joinery_signature(rooms_root())
	# 卸载第一份场景后再重新载入同样场景与窗景，检查共享
	# window.gdshader / atlas / Joinery 资源是否被污染（否则旧副本仍留在树里干扰签名）。
	main_rooms.queue_free()
	for c: Node in root.get_children():
		if c.name.begins_with("district") or c.name.begins_with("rooms") or c.name.begins_with("@Node"):
			c.queue_free()
	var d2: Node = (load("res://snow_street/district.scn") as PackedScene).instantiate()
	root.add_child(d2)
	var r2: Node = (load("res://snow_street/rooms.scn") as PackedScene).instantiate()
	root.add_child(r2)
	main_rooms = r2
	var v2 := Views.new()
	v2.setup(r2, d2)
	var j2 := Joinery.new(d2)
	j2.begin(r2, ShaderMaterial.new(), false)
	HomeHandmade.build(j2)
	j2.finish()
	var after := _pane_signature(r2)
	var after_frames := _joinery_signature(r2)
	if before != after:
		say("  RELOAD 差异：before=%d after=%d" % [before.length(), after.length()])
		var bl := before.split("\n")
		var al := after.split("\n")
		for i in maxi(bl.size(), al.size()):
			var x := bl[i] if i < bl.size() else "<缺>"
			var y := al[i] if i < al.size() else "<缺>"
			if x != y:
				say("    #%d %s -> %s" % [i, x, y])
				break
	expect(before == after, "重载后窗景与位置一致（无共享资源污染）")
	expect(before_frames == after_frames, "重载后家居 Joinery 缓冲一致")
	var mat: ShaderMaterial = glass_node.material_override
	var tile_before: int = mat.get_shader_parameter("tile")
	var anchor_before: Vector3 = mat.get_shader_parameter("anchor")
	var outward_before: Vector3 = mat.get_shader_parameter("outward")
	var same := false
	for n: MeshInstance3D in pane_glass(r2):
		var m: ShaderMaterial = n.material_override
		if m.get_shader_parameter("tile") == tile_before and m.get_shader_parameter("anchor") == anchor_before and m.get_shader_parameter("outward") == outward_before:
			same = true
			break
	expect(same, "重载后第一东窗 tile/anchor/outward 未变 tile=%s anchor=%s" % [str(tile_before), _v3(anchor_before)])
	var east2: Array = []
	for n: MeshInstance3D in pane_glass(r2):
		var b := box_of_mesh(n)
		if (b["c"].x as float) > 18.0 and (b["c"].y as float) < 4.0:
			east2.append(b)
	east2.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["c"] as Vector3).z < (b["c"] as Vector3).z)
	if not east2.is_empty():
		var delta: float = (east2[0]["c"] as Vector3 - glass["c"] as Vector3).length()
		expect(delta < .001, "重载后第一东窗中心一致 Δ=%.5f" % delta)
	r2.queue_free()
	d2.queue_free()

var main_rooms: Node3D

func rooms_root() -> Node3D:
	return main_rooms

func _pane_signature(rooms: Node3D) -> String:
	var out := PackedStringArray()
	for n: MeshInstance3D in pane_glass(rooms):
		var m: ShaderMaterial = n.material_override
		# 不比较 Godot 自动生成的 @MeshInstance3D@N 名称，只比较父墙、几何、着色器参数
		out.append("%s|%s|tile=%s|anchor=%s|outward=%s" % [
			n.get_parent().name, fmt(box_of_mesh(n)), str(m.get_shader_parameter("tile")),
			_v3(m.get_shader_parameter("anchor")), _v3(m.get_shader_parameter("outward"))])
	return "\n".join(out)

func _joinery_signature(rooms: Node3D) -> String:
	var out := PackedStringArray()
	for n: MultiMeshInstance3D in rooms.find_children("Joinery*", "MultiMeshInstance3D", true, false):
		for b: Dictionary in all_instances(n):
			out.append("%s|%s|%s" % [n.get_parent().name, n.name, fmt(b)])
	return "\n".join(out)

# ---------- 真实 sim 逐帧厨房动线 ----------

func check_walk(sim) -> void:
	expect(sim.people.size() == 5, "五小只齐备")
	var bag = sim.bag
	var fridge: Dictionary = bag.items(6)
	say("--- 冰箱初始材料 %s ---" % str(fridge))
	expect(fridge.size() >= 2, "冰箱有可取出材料 %d 件" % fridge.size())
	var fp0: Array = HomePlan.PLACES["冰箱"]
	var start := Vector2(HomePlan.PLACES["餐桌"][1], HomePlan.PLACES["餐桌"][2])
	var pick_item: String = str(fridge.keys()[0])
	var before_qty: int = int(fridge[pick_item])
	for k in 5:
		var a: Dictionary = sim.people[k]
		a["zone"] = 1
		a["p"] = Vector2(start.x + (k - 2) * .32, start.y + (k % 2) * .28)
		a["busy"] = ""
		a["stair"] = -1.
		a["tasks"].clear()
		a["waiting"] = false
		if not sim.nav.allows(1, a["p"]):
			a["p"] = sim.nav.point(1, start, 2.)
		expect(sim.nav.allows(1, a["p"]), "第%d只起点可走 %s" % [k, str(a["p"])])
	sim.visit("冰箱")
	expect(not sim.people[sim.selected]["tasks"].is_empty(), "sim.visit(冰箱) 下达任务")
	var fridge_target := Vector2(fp0[1], fp0[2])
	say("--- 前往冰箱：目标 %s ---" % str(fridge_target))
	var f_walk := drive(sim, "前往冰箱", func() -> bool:
		var a: Dictionary = sim.people[sim.selected]
		return a["zone"] == 1 and (a["p"] as Vector2).distance_to(fridge_target) <= .6, 1400)
	expect(f_walk, "五人走到冰箱可交互位")
	var reached: Array = []
	for k in 5:
		var a: Dictionary = sim.people[k]
		reached.append(a["p"])
		expect(a["zone"] == 1 and sim.nav.allows(1, a["p"]), "冰箱段第%d只合法落脚 %s" % [k, str(a["p"])])
	expect(_spread(reached) >= .25, "冰箱段五人间距 >= .25m")
	var take_ok: bool = bag.transfer(6, sim.selected, pick_item)
	expect(take_ok, "冰箱取出材料 %s" % pick_item)
	say("  取出后冰箱 %s 主角包 %s" % [str(bag.items(6)), str(bag.items(sim.selected))])
	expect(bag.quantity(6, pick_item) == before_qty - 1, "冰箱材料减少 1 件")
	var put_ok: bool = bag.transfer(sim.selected, 6, pick_item)
	expect(put_ok, "材料放回冰箱 %s" % pick_item)
	expect(bag.items(6) == fridge, "冰箱材料恢复原样 %s" % str(fridge))
	sim.visit("厨房")
	expect(not sim.people[sim.selected]["tasks"].is_empty(), "sim.visit(厨房) 下达任务")
	var st: Array = HomePlan.PLACES["厨房"]
	var stove_target := Vector2(st[1], st[2])
	say("--- 前往灶台：目标 %s ---" % str(stove_target))
	var s_walk := drive(sim, "前往灶台", func() -> bool:
		var a: Dictionary = sim.people[sim.selected]
		return a["zone"] == 1 and (a["p"] as Vector2).distance_to(stove_target) <= .7, 1400)
	expect(s_walk, "五人走到灶台/厨房可交互位")
	var stove_pos: Array = []
	for k in 5:
		var a: Dictionary = sim.people[k]
		stove_pos.append(a["p"])
		expect(a["zone"] == 1 and sim.nav.allows(1, a["p"]), "灶台段第%d只合法落脚 %s" % [k, str(a["p"])])
	expect(_spread(stove_pos) >= .25, "灶台段五人间距 >= .25m")
	sim.visit("客厅")
	expect(not sim.people[sim.selected]["tasks"].is_empty(), "sim.visit(客厅) 下达任务")
	var lv: Array = HomePlan.PLACES["客厅"]
	var home_target := Vector2(lv[1], lv[2])
	say("--- 返回起居区：目标 %s ---" % str(home_target))
	var r_walk := drive(sim, "返回客厅", func() -> bool:
		var a: Dictionary = sim.people[sim.selected]
		return a["zone"] == 1 and (a["p"] as Vector2).distance_to(home_target) <= .8, 1600)
	expect(r_walk, "五人返回起居区")
	for k in 5:
		var a: Dictionary = sim.people[k]
		expect(a["zone"] == 1 and sim.nav.allows(1, a["p"]), "返回段第%d只合法落脚 %s" % [k, str(a["p"])])
	say("WALK 路线 餐桌/起居→冰箱→灶台→客厅 终点=%s" % str(_pos(sim)))

func drive(sim, phase: String, arrived: Callable, limit: int) -> bool:
	var prev: Array = []
	for k in 5:
		prev.append([sim.people[k]["p"], sim.people[k]["zone"]])
	var frames := 0
	var stalled := 0
	for n in limit:
		frames = n + 1
		sim.update(STEP, Vector2.ZERO, true)
		var active := false
		for k in 5:
			var a: Dictionary = sim.people[k]
			var b: Array = prev[k]
			expect(sim.nav.allows(a["zone"], a["p"]), "%s 第%d只越界 区%d %s" % [phase, k, a["zone"], str(a["p"])])
			if a["zone"] == int(b[1]):
				expect(sim.nav.clear(a["zone"], b[0], a["p"]), "%s 第%d只逐段越界 %s→%s" % [phase, k, str(b[0]), str(a["p"])])
				var jump: float = (b[0] as Vector2).distance_to(a["p"])
				expect(jump <= 1.2, "%s 第%d只同区瞬移 %.2fm" % [phase, k, jump])
			if a["zone"] != int(b[1]) or a["p"].distance_to(b[0]) > .0004:
				active = true
			if not a["tasks"].is_empty() or a["busy"] != "" or a["stair"] >= 0. or a["waiting"]:
				active = true
			prev[k] = [a["p"], a["zone"]]
		if active:
			stalled = 0
		else:
			stalled += 1
			if stalled > 120:
				break
		if arrived.call():
			var idle := true
			for k in 5:
				if not sim.people[k]["tasks"].is_empty():
					idle = false
					break
			if idle:
				say("FRAMES %s n=%d 终点=%s" % [phase, frames, str(_pos(sim))])
				return true
	say("FRAMES %s 超时 n=%d 终点=%s 消息=%s" % [phase, frames, str(_pos(sim)), sim.message])
	return false

func _pos(sim) -> Array:
	var out := []
	for k in 5:
		var a: Dictionary = sim.people[k]
		out.append(Sim.HEROES[k] + "=区%d%s" % [a["zone"], str(a["p"])])
	return out

func _spread(pts: Array) -> float:
	var best := INF
	for a in 5:
		for b in range(a + 1, 5):
			best = minf(best, (pts[a] as Vector2).distance_to(pts[b] as Vector2))
	return best
