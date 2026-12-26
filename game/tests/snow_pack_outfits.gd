extends SceneTree
## 圣诞 Demo 出包衣橱快检（独立脚本，不依赖其它 tests 文件）。
##
## 运行（当前工程，或打包暂存 project 副本外置脚本）：
##   $env:APPDATA = (Resolve-Path "game/builds/verify").Path
##   Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy \
##     --path game --script <本脚本绝对路径> -- --free-life --isolated
## 导出时只用本次临时工程旁边独立的 appdata。
##
## 检查 life.tscn 的真实角色与 life_art.wear / Wardrobe：
##   - 编号 12 毛衫（knits.gd 22）、11 圣诞装（gala.gd 21）五只实挂、非零可见几何
##   - 脱下再穿上能恢复原几何
##   - 本轮已实现的六款 pine 设计（211/212/213/221/222/223）逐槽位实穿、非零可见几何
## 最后一行输出：PACK_WARDROBE checks=数字 errors=数字；失败退出 1。

const HEROES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const PLACE := ["", "Coat", "Hat", "Scarf", "Bottom", "HatRight"]
const SLOTS := [1, 2, 3, 4, 5]
const LOOK_KNITS := 12
const LOOK_GALA := 11
const DESIGN_KNITS := 22
const DESIGN_GALA := 21
const PINE_IDS := [211, 212, 213, 221, 222, 223]
const GALA_SLOTS := {
	0: [1, 2, 4, 5], 1: [1, 4, 5], 2: [1, 2, 4, 5], 3: [1, 2, 4, 5], 4: [1, 3, 4]
}

var checks := 0
var errors := 0


func _initialize() -> void:
	run.call_deferred()

func say(msg: String) -> void:
	print("PACK_WARDROBE ", msg)


func ck(ok: bool, label: String, detail: String = "") -> void:
	checks += 1
	if not ok:
		errors += 1
		say("FAIL " + label + (" | " + detail if detail != "" else ""))
	else:
		say("PASS " + label + (" | " + detail if detail != "" else ""))

func fail_now(label: String, detail: String) -> void:
	ck(false, label, detail)
	finish()

func finish() -> void:
	say("checks=%d errors=%d" % [checks, errors])
	quit(1 if errors > 0 else 0)

# 脚本始终外置：res:// 为被测工程，user:// 由 APPDATA 隔离到允许目录。
func guard() -> bool:
	var flags := OS.get_cmdline_user_args()
	if not flags.has("--free-life") or not flags.has("--isolated"):
		say("FAIL guard | 缺少 --free-life --isolated")
		return false
	var res := ProjectSettings.globalize_path("res://").replace("\\", "/").to_lower().trim_suffix("/")
	var user := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower().trim_suffix("/")
	var ud := OS.get_user_data_dir().replace("\\", "/").to_lower().trim_suffix("/")
	var profile := OS.get_environment("APPDATA").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
	var staged:bool = res.ends_with("/project") and profile == res.get_base_dir()+"/appdata" and ProjectSettings.get_setting("application/config/name") == "五小只过圣诞"
	var dev := (profile+"/").contains("/builds/verify/")
	if not (staged or dev) or not user.begins_with(profile+"/") or user != ud:
		say("FAIL guard | APPDATA 未指向本轮打包或测试的隔离目录")
		return false
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		say("FAIL guard | 必须 --headless --audio-driver Dummy")
		return false

	say("GUARD project=" + res + " user=" + user)
	return true

func mesh_stats(node: Node) -> Dictionary:
	var out := {"meshes": 0, "verts": 0, "tris": 0, "visible": 0, "surfaces": 0}
	if node == null or not is_instance_valid(node):
		return out
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is GeometryInstance3D and not (n as GeometryInstance3D).visible:
			continue
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mesh := mi.mesh
			if mesh != null:
				out["meshes"] += 1
				out["visible"] += 1
				var surf: int = mesh.get_surface_count()
				out["surfaces"] += surf
				for s in surf:
					var prim: int = mesh.surface_get_primitive_type(s)
					var va: Array = mesh.surface_get_arrays(s)
					var verts: PackedVector3Array = va[Mesh.ARRAY_VERTEX]
					out["verts"] += verts.size()
					var idx: PackedInt32Array = va[Mesh.ARRAY_INDEX]
					if prim == Mesh.PRIMITIVE_TRIANGLES:
						out["tris"] += idx.size() / 3 if idx.size() > 0 else verts.size() / 3
					elif prim == Mesh.PRIMITIVE_TRIANGLE_STRIP:
						out["tris"] += maxi(0, (idx.size() if idx.size() > 0 else verts.size()) - 2)
		for c in n.get_children():
			stack.append(c)
	return out

func slot_nodes(model: Node3D, slot: int) -> Array:
	var joint: Node3D = model.root_joint if model.hero == "Yesbi" else (model.parts.head if slot in [2, 5] else model.parts.body)
	if joint == null:
		return []
	var node := joint.get_node_or_null(PLACE[slot])
	return [] if node == null else [node]

func outfit_stats(model: Node3D) -> Dictionary:
	var total := {"meshes": 0, "verts": 0, "tris": 0, "visible": 0, "surfaces": 0}
	var per_slot := {}
	for slot in SLOTS:
		var s := {"meshes": 0, "verts": 0, "tris": 0, "visible": 0, "surfaces": 0}
		for node in slot_nodes(model, slot):
			var st := mesh_stats(node)
			for key in s:
				s[key] += int(st[key])
				total[key] += int(st[key])
		per_slot[slot] = s
	return {"total": total, "slots": per_slot}

func summarize(st: Dictionary) -> String:
	var t: Dictionary = st["total"]
	return "meshes=%d verts=%d tris=%d" % [int(t["meshes"]), int(t["verts"]), int(t["tris"])]

func signature(st: Dictionary) -> String:
	var parts := []
	for slot in SLOTS:
		var s: Dictionary = st["slots"][slot]
		parts.append("%d:%d,%d,%d" % [slot, int(s["meshes"]), int(s["verts"]), int(s["tris"])])
	return "|".join(parts)

func has_visible_geometry(st: Dictionary) -> bool:
	var t: Dictionary = st["total"]
	return int(t["meshes"]) > 0 and int(t["surfaces"]) > 0 and int(t["verts"]) > 0 and int(t["tris"]) > 0 and int(t["visible"]) > 0

func bare_signature() -> String:
	return "1:0,0,0|2:0,0,0|3:0,0,0|4:0,0,0|5:0,0,0"

func strip(art: Node, i: int) -> void:
	# wear(i,0) 在 clothes[i] 已是 0 时会提前返回；先置 -1 让真实换装路径清空全部槽位。
	art.clothes[i] = -1
	art.wear(i, 0)

func check_look(art: Node, i: int, look: int, design_id: int, label: String) -> Dictionary:
	strip(art, i)
	art.wear(i, look)
	ck(int(art.clothes[i]) == look, label + " wear状态", "hero=%s look=%d" % [HEROES[i], look])
	var pieces: Array = art.outfit(i, look)
	ck(pieces.all(func(p): return int(p) == design_id),
		label + " 映射 id=%d" % design_id, "hero=%s pieces=%s" % [HEROES[i], str(pieces)])
	var st := outfit_stats(art.models[i])
	ck(has_visible_geometry(st), label + " 非零可见几何", "hero=%s %s" % [HEROES[i], summarize(st)])
	ck(signature(st) != bare_signature(), label + " 与原身不同",
		"hero=%s %s" % [HEROES[i], signature(st)])
	# 脱下再穿上：先回原身，再穿回目标款，几何签名须复现；结束时仍穿着目标款。
	art.wear(i, 0)
	var off := outfit_stats(art.models[i])
	ck(signature(off) == bare_signature(), label + " 脱下恢复原身",
		"hero=%s %s" % [HEROES[i], summarize(off)])
	strip(art, i)
	art.wear(i, look)
	var again := outfit_stats(art.models[i])
	ck(has_visible_geometry(again) and signature(st) == signature(again), label + " 再穿恢复",
		"hero=%s first=%s again=%s" % [HEROES[i], summarize(st), summarize(again)])
	return st

func check_pine(art: Node, designs: GDScript, pine: GDScript, id: int) -> void:
	var who_list: Array = designs.models(id)
	ck(who_list.size() == 1, "pine id=%d 单一角色绑定" % id, "models=%s" % str(who_list))
	if who_list.size() != 1:
		return
	var i: int = int(who_list[0])
	var hero: String = HEROES[i]
	ck(pine.HERO_FOR.get(id, "") == hero, "pine id=%d 角色一致" % id, "HERO_FOR=%s" % str(pine.HERO_FOR.get(id, "")))
	var slots: Array = pine.SLOTS.get(id, [])
	ck(not slots.is_empty(), "pine id=%d 槽位表非空" % id, "slots=%s" % str(slots))
	strip(art, i)
	for slot in slots:
		# 每个槽位独立：试穿->检查->脱下须干净->再穿须复现。
		strip(art, i)
		art.wardrobe.change(art.models[i], slot, id)
		var nodes := slot_nodes(art.models[i], slot)
		ck(nodes.size() > 0 and str(nodes[0].name) == PLACE[slot],
			"pine id=%d 槽位 %d 实挂" % [id, slot], "hero=%s 节点=%s" % [hero, str(nodes)])
		var st := outfit_stats(art.models[i])
		ck(has_visible_geometry(st), "pine id=%d 槽位 %d 非零可见几何" % [id, slot],
			"hero=%s %s sig=%s" % [hero, summarize(st), signature(st)])
		var first_sig := signature(st)
		art.wardrobe.change(art.models[i], slot, 0)
		ck(signature(outfit_stats(art.models[i])) == bare_signature(),
			"pine id=%d 槽位 %d 脱下恢复" % [id, slot], "hero=%s" % hero)
		art.wardrobe.change(art.models[i], slot, id)
		var again := outfit_stats(art.models[i])
		ck(has_visible_geometry(again) and signature(again) == first_sig,
			"pine id=%d 槽位 %d 再穿恢复" % [id, slot], "hero=%s" % hero)
		art.wardrobe.change(art.models[i], slot, 0)
	strip(art, i)
	ck(signature(outfit_stats(art.models[i])) == bare_signature(),
		"pine id=%d 收尾净身" % id, "hero=%s" % hero)

func run() -> void:
	if not guard():
		quit(2)
		return
	var scene_path := "res://snow_street/life.tscn"
	if not ResourceLoader.exists(scene_path):
		fail_now("life.tscn 存在", scene_path)
		return
	var designs := load("res://nobi_study/atelier/designs.gd") as GDScript
	if designs == null:
		fail_now("designs.gd 可加载", "缺失")
		return
	var expected_modules := {DESIGN_KNITS: "knits", DESIGN_GALA: "gala"}
	for id in PINE_IDS:
		expected_modules[id] = "pine"
	for id in expected_modules:
		var m: Variant = designs.module(id)
		ck(m is GDScript and m.resource_path.get_file().get_basename() == expected_modules[id], "模块加载 id=%d" % id, "期望 %s.gd -> %s" % [expected_modules[id], str(m)])
	var pine: Variant = designs.module(PINE_IDS[0])
	var scene := load(scene_path) as PackedScene
	if scene == null:
		fail_now("life.tscn 可实例化", "缺失")
		return
	var app: Node = scene.instantiate()
	root.add_child(app)
	app.set_process(false)
	# 真实 life.tscn 的 _ready 创建 sim 与 art.models 五只真实角色；--free-life 跳过标题与自动存档。
	var art: Node = app.get("art")
	var sim: Variant = app.get("sim")
	if art == null or sim == null:
		fail_now("life.tscn 装配 art/sim", "art=%s sim=%s" % [str(art), str(sim)])
		return
	var model_count: int = art.models.size()
	ck(model_count == 5, "life_art 五只真实角色", "models=%d" % model_count)
	if model_count != 5:
		finish()
		return
	if ProjectSettings.get_setting("application/config/name")=="五小只过圣诞":
		var detail_count:=0
		for actor in art.models:
			for item in actor.find_children("*","MeshInstance3D",true,false):
				if item.mesh is ArrayMesh and item.mesh.get_surface_count()==1 and item.mesh.get("_surfaces")[0].has("lods"):
					detail_count+=1
		ck(detail_count==36, "五只角色的远景索引已在生活场景中生效", "parts=%d" % detail_count)
	for i in 5:
		ck(str(art.models[i].hero) == HEROES[i], "角色编号 %d" % i,
			"hero=%s" % str(art.models[i].hero))
		art.wear(i, 0)
		ck(signature(outfit_stats(art.models[i])) == bare_signature(),
			"原身无残留衣片 %s" % HEROES[i], "")
	# 编号 12：knits 22，五只全员毛衫。
	for i in 5:
		ck(i in designs.models(DESIGN_KNITS), "id22 覆盖 %s" % HEROES[i],
			"models=%s" % str(designs.models(DESIGN_KNITS)))
		var st := check_look(art, i, LOOK_KNITS, DESIGN_KNITS, "12毛衫")
		var s: Dictionary = st["slots"][1]
		ck(int(s["meshes"]) > 0 and int(s["tris"]) > 0,
			"12毛衫上衣槽实挂 %s" % HEROES[i], "meshes=%d tris=%d" % [int(s["meshes"]), int(s["tris"])])
		ck(slot_nodes(art.models[i], 1).size() > 0, "12毛衫 Coat 节点 %s" % HEROES[i], "")
	# 编号 11：gala 21，五只全员圣诞装。
	for i in 5:
		ck(i in designs.models(DESIGN_GALA), "id21 覆盖 %s" % HEROES[i],
			"models=%s" % str(designs.models(DESIGN_GALA)))
		var st := check_look(art, i, LOOK_GALA, DESIGN_GALA, "11圣诞装")
		for slot in GALA_SLOTS[i]:
			var s: Dictionary = st["slots"][slot]
			ck(int(s["meshes"]) > 0 and int(s["tris"]) > 0,
				"11圣诞装槽位 %s/%d" % [HEROES[i], slot], "meshes=%d tris=%d" % [int(s["meshes"]), int(s["tris"])])
	# 本轮已实现的六款 pine 设计：逐槽位用真实 Wardrobe 试穿、脱下、再穿。
	if pine != null:
		for id in PINE_IDS:
			check_pine(art, designs, pine, id)
	else:
		ck(false, "pine 模块可用于逐款试穿", "pine.gd 缺失")
	# 收尾还原五只原身，确认无遗留。
	for i in 5:
		strip(art, i)
		ck(signature(outfit_stats(art.models[i])) == bare_signature(),
			"收尾还原原身 %s" % HEROES[i], "")
	finish()
