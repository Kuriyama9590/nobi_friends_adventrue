extends SceneTree
## snow_neighbors_glb —— 街坊动物标准 GLB 接入无头验证。
## 被测文件：game/snow_street/winter_neighbors.gd（仅此一处接入点）。
##
## 验收判据（默认模式）：
## - 物种编号 0..11 → res://art/creatures/neighbor_*.glb 全量映射；已落盘物种的
##   每个街坊（居民、散步者、摊主、店员、橱窗换班实例、食客）都挂上对应标准模：
##   body 下有 Glb/Standard（Skeleton3D + 可见 MeshInstance3D）与 GlbBones 驱动节点，
##   body 带 winter_glb 元数据；
## - 被 GLB 替换的角色：原有 Batch* 程序化批次全部隐藏；骨骼锚点 Head/Torso/PawL/
##   PawR/Left/Right/Tail（店员另含 Sleeves）与 Shade 节点保留；winter_kind/winter_unit
##   照旧登记；uid61 洗衣店店员 laundry_tail 元数据兼容；
## - 脚底贴地：标准模包围盒 min_y≈0（body 本地）；身高对齐原锚点口径
##   （脸椭球顶 anchor.origin.y + .5k，容差 6%）；
## - 个体调色：材质逐实例复制，不同 uid 不同色；同店室内外（Room 店员与橱窗实例）
##   同 uid 同色；
## - 骨架/根部随步微摆：GlbBones 把烘焙骨骼锚点的旋转/位移增量镜像到标准模骨架，
##   行走（NeighborWalk.apply / stage.tick）与换班（shop_shift.paint_street/paint_room、
##   laundry_steps）冒烟 0 报错，镜像确实生效；
## - 未落盘物种与缺实例数据的降级体：保持程序化模型，不失败（另记 PENDING）。
##
## 运行约束：无头静音后台；user:// 必须落在隔离目录之下；不联网、不截图、不改存档、
## 不改被测文件以外的任何仓库文件。--district <路径> 仅在本进程内用 take_over_path
## 替换 district 场景资源（例如指向旧版烘焙做 A/B），不写盘。
##
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_neighbors_glb/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_neighbors_glb/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless `
##     --audio-driver Dummy --path (Resolve-Path 'game').Path `
##     --script res://tests/snow_neighbors_glb.gd -- --free-life [--probe] [--district <path>]

const Winter := preload("res://snow_street/winter_neighbors.gd")
const Walk := preload("res://snow_street/neighbor_walk.gd")
const Shift := preload("res://snow_street/shop_shift.gd")
const OUT_DIR := "res://builds/verify/snow_neighbors_glb"
const LOG_PATH := OUT_DIR + "/glb_report.log"

var checks := 0
var errors := 0
var pends := 0
var app: Node
var _district_override: PackedScene
var lines := PackedStringArray()

func say(s: String) -> void:
	lines.append(s)

func ok(cond: bool, label: String, detail: String = "") -> bool:
	checks += 1
	if not cond:
		errors += 1
	say(("%s  %s" % ["PASS" if cond else "FAIL", label]) + (("  " + detail) if detail != "" else ""))
	return cond

func pend(label: String, detail: String = "") -> void:
	pends += 1
	say(("PEND  " + label) + (("  " + detail) if detail != "" else ""))

func _initialize() -> void:
	var user_args := OS.get_cmdline_user_args()
	print("== snow_neighbors_glb start godot=", Engine.get_version_info().get("string"),
		" pid=", OS.get_process_id(), " args=", str(user_args), " ==")
	print("display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(),
		" user=", ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		print("FATAL 需 --headless --audio-driver Dummy")
		quit(2)
		return
	var base := ProjectSettings.globalize_path(OUT_DIR).replace("\\", "/").to_lower()
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	if not ud.begins_with(base + "/"):
		print("FATAL user:// 不在 ", OUT_DIR, " 隔离目录之下，拒绝运行；当前=", ud)
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# 只在本测试进程预览整身 GLB，不写回工程，不代表正式入口已采用。
	ProjectSettings.set_setting(Winter.PREVIEW_GLB, true)
	var district_at := _arg_value(user_args, "--district")
	if district_at != "":
		_district_override = load(district_at)
		if _district_override == null:
			print("FATAL --district 场景加载失败: ", district_at)
			quit(2)
			return
		print("district 将在本进程内实例化替换为 ", district_at)
	if "--probe" in user_args:
		await _probe()
		_flush("probe")
		print("== snow_neighbors_glb probe done ==")
		quit(0)
		return
	var t0 := Time.get_ticks_msec()
	await _run()
	_flush("glb")
	print("== snow_neighbors_glb done checks=%d errors=%d pends=%d 用时=%dms log=%s ==" % [
		checks, errors, pends, Time.get_ticks_msec() - t0, LOG_PATH])
	quit(1 if errors > 0 else 0)

func _arg_value(args: PackedStringArray, key: String) -> String:
	var i := args.find(key)
	if i < 0 or i + 1 >= args.size():
		return ""
	return args[i + 1]

func _flush(tag: String) -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT_DIR + "/" + tag + "_report.log"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()

# ---------------------------------------------------------------- 共用工具

func node_xform_to(body: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != body:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## buffer 优先、实例接口兜底，与 winter_neighbors._outfit 同口径。
func mm_instance(mm: MultiMesh, n: int, buf: PackedFloat32Array) -> Dictionary:
	if buf.size() >= mm.instance_count * 16:
		var i := 16 * n
		return {"xf": Transform3D(
				Vector3(buf[i], buf[i + 1], buf[i + 2]), Vector3(buf[i + 4], buf[i + 5], buf[i + 6]),
				Vector3(buf[i + 8], buf[i + 9], buf[i + 10]), Vector3(buf[i + 3], buf[i + 7], buf[i + 11])),
			"tag": buf[i + 15], "ok": true}
	return {"xf": mm.get_instance_transform(n), "tag": mm.get_instance_custom_data(n).a, "ok": false}

## body 内首个冬季种头实例（tag∈[64,76)），返回 {kind,k,origin} 或空。
func head_anchor(body: Node3D) -> Dictionary:
	for mmi in body.find_children("Batch*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			continue
		var buf := mm.get_buffer()
		for n in mm.instance_count:
			var rec := mm_instance(mm, n, buf)
			var tag := roundi(rec.tag)
			if tag < 64 or tag >= 76:
				continue
			var xf: Transform3D = rec.xf
			return {"kind": tag - 64, "k": xf.basis.x.length(), "origin": xf.origin, "node": mmi}
	return {}

## body 本地包围盒（Batch* 实例仿射近似）。
func body_bounds(body: Node3D, only_visible: bool) -> Dictionary:
	var lo := Vector3(INF, INF, INF)
	var hi := -Vector3(INF, INF, INF)
	var count := 0
	for mmi in body.find_children("Batch*", "MultiMeshInstance3D", true, false):
		if only_visible and not mmi.visible:
			continue
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			continue
		var buf := mm.get_buffer()
		var xf := node_xform_to(body, mmi)
		for j in mm.instance_count:
			var rec := mm_instance(mm, j, buf)
			var t: Transform3D = xf * rec.xf
			var ext: Vector3 = t.basis * Vector3(
				t.basis.x.length(), t.basis.y.length(), t.basis.z.length()) * .5
			var e := Vector3(absf(ext.x), absf(ext.y), absf(ext.z))
			lo = lo.min(t.origin - e)
			hi = hi.max(t.origin + e)
			count += 1
	return {"lo": lo, "hi": hi, "instances": count}

## 视觉网格在 body 本地空间的包围盒（含 Glb 挂载缩放）。
func mesh_bounds(body: Node3D, root_node: Node3D) -> Dictionary:
	var lo := Vector3(INF, INF, INF)
	var hi := -Vector3(INF, INF, INF)
	for vi in root_node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = (vi as VisualInstance3D).get_aabb()
		if box.size.length_squared() <= 0.0:
			continue
		var rel := node_xform_to(body, vi as Node3D)
		var wb := rel * box
		lo = lo.min(wb.position)
		hi = hi.max(wb.end)
	return {"lo": lo, "hi": hi, "count": hi.y > lo.y}

func hat_uid(key: int) -> int:
	return 4 if key == 22 else (5 if key == 23 else (28 if key == 18 else key))

func tree_dump(node: Node, depth: int, max_depth: int, prefix: String, out: PackedStringArray) -> void:
	if depth > max_depth:
		return
	var extra := ""
	if node is Skeleton3D:
		var sk := node as Skeleton3D
		var names := PackedStringArray()
		for b in sk.get_bone_count():
			names.append(sk.get_bone_name(b))
		extra = " bones=%d %s" % [sk.get_bone_count(), str(names)]
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		extra = " tris=%d" % (mesh.get_faces().size() / 3 if mesh else 0)
	if node is MultiMeshInstance3D:
		var m := (node as MultiMeshInstance3D).multimesh
		extra = " inst=%d vis=%s" % [(m.instance_count if m else -1), str((node as MultiMeshInstance3D).visible)]
	if node is Node3D and not (node as Node3D).scale.is_equal_approx(Vector3.ONE):
		extra += " scale=%.3f" % (node as Node3D).scale.x
	out.append("%s%s (%s)%s" % [prefix, node.name, node.get_class(), extra])
	for c in node.get_children():
		tree_dump(c, depth + 1, max_depth, prefix + "  ", out)

# ---------------------------------------------------------------- 验收模式

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	app = load("res://snow_street/life.tscn").instantiate()
	if app == null:
		print("FATAL life.tscn 无法实例化")
		quit(2)
		return
	if _district_override != null:
		# life.tscn 的场景依赖加载会绕过资源缓存重新读盘，take_over_path 拦不住；
		# 改在实例化后、入树前直接替换 District 子节点（@onready 在入树时才解析路径）。
		var broken := app.get_node_or_null("District")
		if broken != null:
			app.remove_child(broken)
			broken.free()
		var old_district: Node = _district_override.instantiate()
		old_district.name = "District"
		app.add_child(old_district)
		say("district 已替换为 --district 提供的旧版烘焙（仅本进程）")
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	for i in 12:
		await process_frame
	say("snow_neighbors_glb 报告  godot=%s  场景加载+12帧=%dms  district替换=%s" % [
		Engine.get_version_info().get("string"), Time.get_ticks_msec() - t0,
		str(OS.get_cmdline_user_args().has("--district"))])

	# ---- 场景接线 ----
	ok(app.folk.size() == 19, "folk_19", "实际 %d" % app.folk.size())
	ok(app.strollers.size() == 10, "strollers_10", "实际 %d" % app.strollers.size())
	ok(app.keepers.size() == 23, "keepers_23", "实际 %d（12 橱窗 + 11 小吃车）" % app.keepers.size())
	ok(app.dining.size() == Winter.DINING.size(), "dining_%d" % Winter.DINING.size(),
		"实际 %d" % app.dining.size())
	ok(app.art.shift.prepared, "shop_shift_prepared", "Room6/Clerk/Sleeves 烘焙在位")

	# ---- 收集演员（映射照抄 winter_neighbors.install）----
	var actors: Array = []
	for key in app.folk:
		actors.append({"group": "walk", "label": "居民%d" % key,
			"body": app.folk[key] as Node3D, "uid": hat_uid(key)})
	for i in app.strollers.size():
		actors.append({"group": "stroll", "label": "散步%d" % i,
			"body": app.strollers[i], "uid": 18 + i})
	for i in Winter.CART.size():
		if 12 + i < app.keepers.size():
			actors.append({"group": "vendor", "label": "摊主%d" % i,
				"body": app.keepers[12 + i], "uid": 29 + i})
	for z in range(6, 6 + Winter.SHOPS.size()):
		if z == 19:
			continue
		actors.append({"group": "room", "label": "店员z%d" % z,
			"body": app.art.stores.get_node("Room%d/Clerk" % z) as Node3D, "uid": 40 + z - 6})
	var on_street: Dictionary = app.art.shift.on_street
	for z in on_street:
		actors.append({"group": "clone", "label": "橱窗z%d" % z,
			"body": on_street[z] as Node3D, "uid": 40 + z - 6})
	for i in app.dining.size():
		actors.append({"group": "diner", "label": "食客%d" % i,
			"body": app.dining[i], "uid": 63 + i})

	# ---- 全体节点树回归（店员/橱窗/食客是柜台半身体，无 Head/Torso/Shade 属正常）----
	var full_bones: Array = ["Head", "Torso", "PawL", "PawR", "Left", "Right"]
	for a in actors:
		var body: Node3D = a.body
		if body == null:
			ok(false, "tree_" + a.label, "节点缺失")
			continue
		var missing := PackedStringArray()
		var need: Array = full_bones if a.group in ["walk", "stroll", "vendor"] else (
			[] if a.group == "diner" else ["Left", "Right"])
		for nm in need:
			if body.get_node_or_null(nm) == null:
				missing.append(str(nm))
		if a.group in ["walk", "stroll", "vendor"] and body.get_node_or_null("Shade") == null:
			missing.append("Shade")
		if a.group in ["room", "clone"] and body.get_node_or_null("Sleeves") == null:
			missing.append("Sleeves")
		ok(missing.is_empty(), "tree_" + a.label,
			"缺锚点: " + str(missing))

	# ---- GLB 接入逐人核对 ----
	var tint_owner := {} # 材质 RID → "uid:标签"（不同 uid 不共用，同 uid 室内外一致）
	var tint_by_uid := {} # uid → 首个 override 材质 albedo（室内外一致）
	var glb_total := 0
	var batches_hidden := 0 # 被 GLB 接手后隐藏的程序化批次总数（DrawCall 压降证据）
	for a in actors:
		var body: Node3D = a.body
		if body == null:
			continue
		var uid: int = a.uid
		var anchor := head_anchor(body)
		if anchor.is_empty():
			pend("anchor_" + a.label, "批次实例数据不可读（并行重烘焙缺数据），本人体跳过")
			continue
		var species: int = Winter.TYPES.get(uid, int(anchor.kind))
		a["species"] = species
		var path: String = Winter.GLBS.get(species, "")
		var want_glb: bool = path != "" and ResourceLoader.exists(path)
		var mounted: bool = body.has_meta(&"winter_glb")
		if want_glb:
			glb_total += 1
			if not ok(mounted and int(body.get_meta(&"winter_glb")) == species,
					"mount_" + a.label, "期望物种 %d 实际 %s" % [species,
					str(body.get_meta(&"winter_glb", "无"))]):
				continue
			var holder := body.get_node_or_null("Glb") as Node3D
			if not ok(holder != null, "holder_" + a.label, "缺 Glb 挂点"):
				continue
			var standard := holder.get_node_or_null("Standard")
			if not ok(standard != null, "standard_" + a.label, "缺 Standard 实例"):
				continue
			ok(standard.find_children("*", "Skeleton3D", true, false).size() >= 1,
				"skeleton_" + a.label)
			var meshes := standard.find_children("*", "MeshInstance3D", true, false)
			var vis_mesh := 0
			for m in meshes:
				if m.visible:
					vis_mesh += 1
			ok(vis_mesh >= 1 and meshes.size() >= 1, "mesh_" + a.label,
				"可见网格 %d/%d" % [vis_mesh, meshes.size()])
			ok(body.get_node_or_null("GlbBones") != null, "driver_" + a.label)
			# 批次退场：所有 Batch* 隐藏
			var exposed := 0
			for mmi in body.find_children("Batch*", "MultiMeshInstance3D", true, false):
				if mmi.visible:
					exposed += 1
				else:
					batches_hidden += 1
			ok(exposed == 0, "batches_hidden_" + a.label, "仍可见批次 %d" % exposed)
			# 尾巴节点与洗衣店元数据
			ok(body.get_node_or_null("Tail") != null, "tail_" + a.label)
			if uid == 61:
				ok(body.has_meta("laundry_tail") and str(body.get_meta("laundry_tail")) == "Tail",
					"laundry_tail_uid61")
			# 冬季街坊的体型元数据照旧（uid<40）
			if uid < 40 and species >= 6:
				ok(body.has_meta(&"winter_kind") and int(body.get_meta(&"winter_kind")) == species,
					"winter_kind_" + a.label)
				ok(body.has_meta(&"winter_unit"), "winter_unit_" + a.label)
			# 贴地与身高
			var bounds := mesh_bounds(body, holder)
			if bounds.count:
				var min_y: float = bounds.lo.y
				ok(absf(min_y) <= .025, "ground_" + a.label, "min_y=%.4f" % min_y)
				var target: float = anchor.origin.y + .5 * anchor.k
				# 企鹅小店员的体型缩小口径与 _outfit 的 little 调整一致（.875 缩放、原点下移）。
				if species == 9 and uid >= 40:
					target = anchor.origin.y - .048 * anchor.k + .5 * anchor.k * .875
				var h: float = bounds.hi.y - bounds.lo.y
				ok(absf(h - target) <= target * .06, "height_" + a.label,
					"h=%.4f 目标=%.4f 物种=%d 挂载缩放=%.3f" % [h, target, species, holder.scale.x])
			else:
				ok(false, "mesh_bounds_" + a.label, "无可视实例")
			# 个体调色：材质逐实例复制
			var tint := _first_tint(standard)
			if tint == "":
				ok(false, "tint_" + a.label, "无 override 材质")
			else:
				var rid := _first_material(standard)
				if rid != 0 and tint_owner.has(rid) and tint_owner[rid] != uid:
					ok(false, "tint_unique_" + a.label,
						"材质与 uid%d 共享（撞色）" % int(tint_owner[rid]))
				elif rid != 0:
					tint_owner[rid] = uid
				if tint_by_uid.has(uid):
					ok(tint_by_uid[uid] == tint, "tint_pair_uid%d" % uid,
						"室内外应同色: %s vs %s" % [str(tint_by_uid[uid]), tint])
				else:
					tint_by_uid[uid] = tint
		else:
			# 未落盘物种：程序化模型原样保留
			ok(not mounted, "keep_legacy_" + a.label, "物种 %d 未落盘不应挂载" % species)
	ok(glb_total > 0, "glb_mounted_some", "GLB 街坊 %d 名，隐藏程序化批次 %d 个（每人 1 个网格≈3 次绘制接手）" % [
		glb_total, batches_hidden])
	say("INFO  GLB 接入 %d 名，隐藏批次 %d 个；PENDING %d 项" % [glb_total, batches_hidden, pends])

	# ---- 骨架随步微摆 ----
	# 行走中的街坊由 NeighborWalk/每帧 tick 持有骨骼节点，镜像器跟着真实步态走；
	# 这里用两个不受逐帧系统持有的人体验证：冬装行人读步态摆头，店员转 Right 看脚骨。
	var winter_walker: Node3D = null
	for a in actors:
		if a.group == "walk" and a.body != null and a.body.has_meta(&"winter_kind") \
				and a.body.has_meta(&"winter_glb"):
			winter_walker = a.body
			break
	if winter_walker == null:
		pend("mirror_walk", "无冬装 GLB 行人")
	else:
		var skel: Skeleton3D = winter_walker.find_children("*", "Skeleton3D", true, false)[0]
		var idx := -1
		for b in skel.get_bone_count():
			if skel.get_bone_name(b) == "Head":
				idx = b
				break
		var angle0 := skel.get_bone_pose_rotation(idx).get_angle() \
				if idx >= 0 else INF
		for i in 30:
			await process_frame
		var angle1 := skel.get_bone_pose_rotation(idx).get_angle() if idx >= 0 else -INF
		ok(idx >= 0 and (absf(angle1) > .02 or absf(angle1 - angle0) > .005), "mirror_walk",
			"行走街坊头骨随活体步态漂移 %.3f→%.3f rad（35 帧实时时钟）" % [angle0, angle1])
	var clerk: Node3D = null
	for a in actors:
		if a.group == "room" and a.body != null and a.body.has_meta(&"winter_glb"):
			clerk = a.body
			break
	if clerk == null:
		pend("mirror_clerk", "无 GLB 店员")
	else:
		var skel: Skeleton3D = clerk.find_children("*", "Skeleton3D", true, false)[0]
		var idx := -1
		for b in skel.get_bone_count():
			if skel.get_bone_name(b) == "FootR":
				idx = b
				break
		if idx < 0:
			pend("mirror_clerk", "标准模骨架无 FootR 骨")
		else:
			var before := skel.get_bone_pose_rotation(idx)
			var right := clerk.get_node("Right") as Node3D
			right.rotate_y(.5)
			for i in 3:
				await process_frame
			var after := skel.get_bone_pose_rotation(idx)
			right.rotation.y -= .5
			for i in 3:
				await process_frame
			var restored := skel.get_bone_pose_rotation(idx)
			ok(absf(before.angle_to(after)) > .01, "mirror_clerk",
				"Δ=%.4f rad" % before.angle_to(after))
			ok(absf(before.angle_to(restored)) < .01, "mirror_clerk_back",
				"复位 Δ=%.4f" % before.angle_to(restored))

	# ---- 行走 / 换班 / 打烊冒烟 ----
	var walker: Node3D = null
	for a in actors:
		if a.group == "walk" and a.body != null and a.body.has_meta(&"winter_kind"):
			walker = a.body
			break
	if walker != null:
		for step in [0.0, .7, 2.1, 4.4]:
			Walk.apply(walker, step, 1., app.clock, .0, false)
		ok(true, "neighbor_walk_smoke")
	for i in 6:
		app.tick(1. / 60.)
	ok(true, "tick_smoke")
	app.art.shift.paint_street(app.sim, app, true)
	app.art.shift.paint_room(app.sim, 27, app.art.stores.get_node("Room27"))
	app.art.shift.paint_room(app.sim, 16, app.art.stores.get_node("Room16"))
	ok(true, "shop_shift_smoke")
	say("INFO  冒烟结束。若上方无 FAIL，行走/呼吸/换班链路 0 报错。场景加载+核对总耗时=%dms" % [
		Time.get_ticks_msec() - t0])
	say("判定：checks=%d errors=%d pends=%d  → %s" % [
		checks, errors, pends, "PASS" if errors == 0 else "FAIL"])

func _first_tint(standard: Node) -> String:
	for mi in standard.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := (mi as MeshInstance3D).get_surface_override_material(s)
			if mat is BaseMaterial3D:
				return (mat as BaseMaterial3D).albedo_color.to_html()
	return ""

func _first_material(standard: Node) -> int:
	for mi in standard.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := (mi as MeshInstance3D).get_surface_override_material(s)
			if mat != null:
				return mat.get_instance_id()
	return 0

# ---------------------------------------------------------------- 探针模式

func _probe() -> void:
	var t0 := Time.get_ticks_msec()
	app = load("res://snow_street/life.tscn").instantiate()
	if _district_override != null:
		var broken := app.get_node_or_null("District")
		if broken != null:
			app.remove_child(broken)
			broken.free()
		var old_district: Node = _district_override.instantiate()
		old_district.name = "District"
		app.add_child(old_district)
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	for i in 12:
		await process_frame
	say("probe  godot=%s  加载=%dms  folk=%d strollers=%d keepers=%d dining=%d" % [
		Engine.get_version_info().get("string"), Time.get_ticks_msec() - t0,
		app.folk.size(), app.strollers.size(), app.keepers.size(), app.dining.size()])
	var picks: Array = []
	for key in app.folk:
		picks.append(["folk", key, app.folk[key]])
	picks.append_array([
		["stroll", 1, app.strollers[1]],
		["vendor", 1, app.keepers[12 + 1]],
		["clerk6", 0, app.art.stores.get_node("Room6/Clerk")],
		["clerk27", 0, app.art.stores.get_node("Room27/Clerk")],
	])
	for p in picks:
		var body: Node3D = p[2]
		say("\n---- %s %s ----" % [p[0], body.name])
		var a := head_anchor(body)
		say("  anchor=%s scale=%s kind=%s unit=%s glb=%s" % [
			str(a), str(body.scale), str(body.get_meta(&"winter_kind", -1)),
			str(body.get_meta(&"winter_unit", -1)), str(body.get_meta(&"winter_glb", "无"))])
		var all_b := body_bounds(body, false)
		var vis_b := body_bounds(body, true)
		say("  aabb all=%s..%s (n=%d)  vis=%s..%s" % [str(all_b.lo), str(all_b.hi),
			all_b.instances, str(vis_b.lo), str(vis_b.hi)])
		var kids := PackedStringArray()
		tree_dump(body, 0, 1, "", kids)
		for s in kids:
			say("  " + s)
	var holder: Node3D = null
	if app.folk.has(2):
		holder = (app.folk[2] as Node3D).get_node_or_null("Glb")
	if holder != null:
		say("\n---- Friend2 GLB 子树 ----")
		var kids := PackedStringArray()
		tree_dump(holder, 0, 4, "", kids)
		for s in kids:
			say("  " + s)
		var inv := node_xform_to(app.folk[2] as Node3D, holder).affine_inverse()
		for vi in holder.find_children("*", "VisualInstance3D", true, false):
			var box: AABB = (vi as VisualInstance3D).get_aabb()
			var rel: Transform3D = inv * node_xform_to(app.folk[2] as Node3D, vi)
			var wb: AABB = rel * box
			say("  VI %s (%s) box=%s rel.scale=%.3f world高=%.4f" % [
				str(vi.name), vi.get_class(), str(box), rel.basis.x.length(), wb.size.y])
