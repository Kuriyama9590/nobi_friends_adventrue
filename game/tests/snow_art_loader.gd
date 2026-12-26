extends SceneTree
## 无头自动化测试：验证 game/art/asset_loader.gd 与 game/art/outfit_spec.gd。

const Loader := preload("res://art/asset_loader.gd")
const Outfits := preload("res://art/outfit_spec.gd")

var checks := 0
var failures := 0

func expect(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)

func _initialize() -> void:
	var manifest := Loader.load_manifest(true)
	expect(manifest is Dictionary and not manifest.is_empty(), "manifest.json 应成功载入")

	# 1. 缺失资产安全回退
	var missing := Loader.instantiate("non_existent_prop_999")
	expect(missing == null, "缺失资产应返回 null 且不崩溃")

	# 2. 实测加载后院试点 GLB 并验证热替换与一键回退
	var holder := Node3D.new()
	root.add_child(holder)
	var old_placeholder := MeshInstance3D.new()
	old_placeholder.mesh = BoxMesh.new()
	holder.add_child(old_placeholder)
	expect(old_placeholder.visible, "占位节点初始应可见")

	var swapped := Loader.swap_at(holder, "res://art/props/yard_shovel.glb", [old_placeholder], Transform3D.IDENTITY, "YardShovel")
	expect(swapped != null, "yard_shovel.glb 应成功加载实例化")
	expect(not old_placeholder.visible, "热替换后旧占位节点应自动隐藏")
	if swapped != null:
		var box := Loader.compute_bounds(swapped)
		expect(box.size.y > 0.5 and box.size.y < 2.0, "雪铲高度包围盒应在合理米制范围内: " + str(box.size))
		Loader.revert(swapped)
		expect(old_placeholder.visible, "一键回退后旧占位节点应恢复可见")

	# 3. 校验 84 款衣橱 catalog.json 与兔系共享筛选
	var total := Outfits.count()
	expect(total == 84, "catalog.json 应包含全部 84 款衣橱，实得=%d" % total)
	var nobi_list := Outfits.for_hero("Nobi", true)
	var bibi_list := Outfits.for_hero("Bibi", true)
	var banban_list := Outfits.for_hero("Banban", true)
	var yesbi_list := Outfits.for_hero("Yesbi", true)
	expect(nobi_list.size() >= 10, "Nobi 可用服装应 >= 10，实得=%d" % nobi_list.size())
	expect(bibi_list.size() >= 2, "Bibi 可用服装应 >= 2，实得=%d" % bibi_list.size())
	expect(banban_list.size() >= 2, "Banban 可用服装应 >= 2，实得=%d" % banban_list.size())
	expect(yesbi_list.size() >= 2, "Yesbi 可用服装应 >= 2，实得=%d" % yesbi_list.size())

	# 4. 覆盖 GLM 复核提出的边界：int/String legacy_code 查询与双人款 heroes 匹配
	var by_int := Outfits.get_by_legacy(211)
	var by_str := Outfits.get_by_legacy("211")
	expect(not by_int.is_empty() and by_int.id == by_str.id, "get_by_legacy 应同时支持 int 与 String 编号")
	var by_id := Outfits.get_by_id(str(by_int.id))
	expect(not by_id.is_empty() and str(by_id.legacy_code) == "211", "get_by_id 应能反查到 211 款")
	var bobo_list := Outfits.for_hero("Bobo", true)
	var bobo_has_353 := false
	for item in bobo_list:
		if str(item.legacy_code) == "353":
			bobo_has_353 = true
			break
	expect(bobo_has_353, "Bobo 应通过 heroes 数组识别到双人款 353")

	print("SNOW_ART_LOADER checks=%d failures=%d outfits=%d nobi=%d bobo=%d bibi=%d" % [checks, failures, total, nobi_list.size(), bobo_list.size(), bibi_list.size()])
	quit(0 if failures == 0 else 1)
