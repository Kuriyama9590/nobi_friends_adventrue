extends SceneTree
## 无头验收：GoodsRegistry 对 shop_catalog.gd 全量营业商品的映射完备性与安全加载（待办 3.2 前置层）。
## 运行：
##   godot --headless --audio-driver Dummy --path game --script res://tests/snow_goods_registry.gd
## 校验：100% 映射无漏项、正名与货号双向一致、无未申报的重复冲突、目标高度在
## 0.08..0.60m、与 index.json 切图逐条对齐；未落盘 GLB 时 spawn_or_null 一律安全
## 返回 null 且不产生任何加载报错。

const Catalog := preload("res://snow_street/shop_catalog.gd")
const Registry := preload("res://art/goods_registry.gd")

const HEIGHT_MIN := 0.08
const HEIGHT_MAX := 0.60
const PATH_PATTERN := "^res://art/props/goods/menu_item_[0-9]{3}\\.glb$"
const INDEX_PATH := "res://builds/art-work/menu_items/index.json"

var checks := 0
var failures := 0


func expect(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)


## 汇总 shop_catalog 四类营业点（夜市小车、贩卖机、旧采买点、实体店）的全部商品名。
func _catalog_items() -> Dictionary:
	var seen := {}
	for item in Catalog.CART_ITEMS:
		seen[item] = true
	for item in Catalog.VENDING["items"]:
		seen[item] = true
	for legacy in Catalog.LEGACY_ITEMS:
		for item in Catalog.LEGACY_ITEMS[legacy]:
			seen[item] = true
	for shop in Catalog.SHOPS:
		for item in Catalog.SHOPS[shop]["items"]:
			seen[item] = true
	return seen


func _initialize() -> void:
	var names := _catalog_items()
	var regex := RegEx.new()
	expect(regex.compile(PATH_PATTERN) == OK, "路径正则应能编译")

	# 1. 全量映射：目录里每一种营业商品都必须查得到，且路径、货号、高度、id 反查全部有效。
	for item in names:
		var path: String = Registry.asset_path(item)
		expect(regex.search(path) != null, "路径格式不合法：%s -> %s" % [item, path])
		var height: float = Registry.target_height(item)
		expect(height >= HEIGHT_MIN and height <= HEIGHT_MAX,
			"目标高度超出 %.2f..%.2f m：%s = %.3f" % [HEIGHT_MIN, HEIGHT_MAX, item, height])
		var id: String = Registry.item_id(item)
		expect(id.begins_with("menu_item_") and id.length() == 13,
			"货号格式不合法：%s -> %s" % [item, id])
		if id.length() == 13:
			var tile := int(id.substr(10, 3))
			expect(tile >= 0 and tile <= 99, "货号超出切图索引范围：%s -> %s" % [item, id])
		# 双向索引一致：按货号 id 查询与按名查询同路径同高度。
		expect(Registry.asset_path(id) == path, "按 id 反查路径不一致：%s" % item)
		expect(Registry.target_height(id) == height, "按 id 反查高度不一致：%s" % item)
		# has_glb 与 ResourceLoader 检测一致，未落盘为 false。
		expect(Registry.has_glb(item) == ResourceLoader.exists(path),
			"has_glb 与磁盘状态不一致：%s" % item)

	# 2. 无重复冲突：正名 → 货号必须一一对应；映射表不得含目录之外的条目（无漏项也无多项）。
	var owner_of := {}
	for canonical in Registry.GOODS:
		var entry: Array = Registry.GOODS[canonical]
		expect(entry.size() == 3, "条目字段应为 [id, 高度, 插画名]：%s" % canonical)
		if entry.size() != 3:
			continue
		var id: String = entry[0]
		expect(not owner_of.has(id),
			"货号重复冲突：%s 同时属于 %s 与 %s" % [id, owner_of.get(id, ""), canonical])
		owner_of[id] = canonical
	expect(owner_of.size() == Registry.GOODS.size(), "正名与货号应一一对应")
	expect(names.size() == Registry.GOODS.size() + Registry.ALIASES.size(),
		"目录商品数 %d 应等于正名 %d + 别名 %d"
			% [names.size(), Registry.GOODS.size(), Registry.ALIASES.size()])
	for key in Registry.all_keys():
		expect(names.has(key), "映射表包含目录之外的条目：%s" % key)

	# 3. 别名：必须指向存在的正名、不得与正名同名、解析结果与正名完全一致。
	for alias in Registry.ALIASES:
		var canonical: String = Registry.ALIASES[alias]
		expect(Registry.GOODS.has(canonical), "别名指向不存在的正名：%s -> %s" % [alias, canonical])
		expect(not Registry.GOODS.has(alias), "别名不得同时是正名：%s" % alias)
		expect(Registry.asset_path(alias) == Registry.asset_path(canonical),
			"别名与正名解析路径不一致：%s" % alias)
		expect(Registry.target_height(alias) == Registry.target_height(canonical),
			"别名与正名目标高度不一致：%s" % alias)

	# 4. 与 index.json 切图索引逐条对齐：货号存在、插画名一致、索引总量 100。
	expect(FileAccess.file_exists(INDEX_PATH), "切图索引应存在：" + INDEX_PATH)
	if FileAccess.file_exists(INDEX_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
		expect(parsed is Dictionary, "index.json 应为 JSON 对象")
		if parsed is Dictionary:
			expect(int(parsed.get("count", 0)) == 100, "index.json 应登记 100 项切图")
			var tile_names := {}
			for entry in parsed.get("items", []):
				if entry is Dictionary:
					tile_names[str(entry.get("id", ""))] = str(entry.get("name", ""))
			expect(tile_names.size() == 100, "index.json 货号应恰有 100 个")
			for canonical in Registry.GOODS:
				var id: String = Registry.GOODS[canonical][0]
				var tile: String = Registry.GOODS[canonical][2]
				expect(tile_names.get(id, "") == tile,
					"插画名与索引不符：%s %s 期望 %s" % [canonical, tile, tile_names.get(id, "")])

	# 5. 安全加载：未落盘的商品 spawn_or_null 必须返回 null，全程不触发加载、不产生报错。
	var holder := Node3D.new()
	root.add_child(holder)
	var xform := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var missing_spawn := 0
	var live_spawn := 0
	for item in names:
		if Registry.has_glb(item):
			var node := Registry.spawn_or_null(item, holder, xform)
			expect(node != null and node.get_parent() == holder, "已落盘 GLB 应实例化成功：%s" % item)
			live_spawn += 1
		else:
			var node := Registry.spawn_or_null(item, holder, xform)
			expect(node == null, "未落盘商品应安全降级返回 null：%s" % item)
			missing_spawn += 1
	# 容器为空或参数异常时同样安全。
	expect(Registry.spawn_or_null("不存在商品", holder, xform) == null, "未知商品应返回 null")
	expect(Registry.spawn_or_null("", holder, xform) == null, "空键应返回 null")
	expect(Registry.spawn_or_null("热可可", null, xform) == null, "parent 为 null 应返回 null")
	expect(Registry.asset_path("不存在商品") == "", "未知商品路径应为空串")
	expect(Registry.asset_path("menu_item_099") == "", "非营业商品的切图编号不应解析")
	expect(Registry.target_height("不存在商品") == 0.0, "未知商品高度应为 0.0")
	expect(not Registry.has_glb("不存在商品"), "未知商品 has_glb 应为 false")

	# 6. coverage_stats：计数自洽，缺失列表恰好等于未落盘商品集合。
	var stats := Registry.coverage_stats()
	var missing: Array = stats["missing"]
	expect(int(stats["mapped"]) == Registry.GOODS.size() + Registry.ALIASES.size(),
		"mapped 应等于正名+别名总数")
	expect(int(stats["on_disk"]) + missing.size() == int(stats["mapped"]),
		"on_disk + missing 应等于 mapped")
	for item in missing:
		expect(names.has(item) and not Registry.has_glb(item),
			"缺失列表条目异常：%s" % item)

	holder.free()
	print("GoodsRegistry: 营业商品 %d 种，映射 %d 项，已落盘 %d，未落盘降级 %d，已实例化 %d；%d 项检查，%d 项失败"
		% [names.size(), int(stats["mapped"]), int(stats["on_disk"]), missing_spawn, live_spawn, checks, failures])
	quit(int(failures > 0))
