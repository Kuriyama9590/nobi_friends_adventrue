extends SceneTree
## 保留 343 项资源与骨名预检。实际穿戴、轮换与走路见 verify_snow_wardrobe.ps1。

const OutfitSpec := preload("res://art/outfit_spec.gd")
const AssetLoader := preload("res://art/asset_loader.gd")

const HERO_RIGS := {
	"rabbit": "res://art/characters/nobi/nobi_rig.glb",
	"cat": "res://art/characters/banban/banban_rig.glb",
	"carrot": "res://art/characters/yesbi/yesbi_rig.glb",
}

func _find_skel(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var s := _find_skel(c)
		if s != null:
			return s
	return null

func _find_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_find_meshes(c, out)

func _init() -> void:
	var checks := 0
	var failures := 0

	# 1. 收集 3 套标准角色骨架的合法骨骼名集合
	var rig_bones := {}
	for fam in HERO_RIGS:
		var inst := AssetLoader.instantiate(HERO_RIGS[fam])
		checks += 1
		if inst == null:
			push_error("无法加载标准骨架: " + fam)
			failures += 1
			continue
		var sk := _find_skel(inst)
		checks += 1
		if sk == null or sk.get_bone_count() < 12:
			push_error("骨架缺失或骨骼数不足: " + fam)
			failures += 1
		else:
			var bset := {}
			for i in sk.get_bone_count():
				bset[sk.get_bone_name(i)] = true
			rig_bones[fam] = bset
		inst.free()

	# 2. 逐款验证全部 84 款服装 GLB
	var items := OutfitSpec.load_catalog(true)
	checks += 1
	if items.size() != 84:
		push_error("衣橱目录数量不等于 84: %d" % items.size())
		failures += 1

	var ok_count := 0
	for item in items:
		var oid: String = str(item.get("id", ""))
		var gpath: String = str(item.get("glb_path", ""))
		var raw: Dictionary = item.get("raw", {})
		var fam: String = str(raw.get("body_family", "rabbit"))
		if not rig_bones.has(fam):
			fam = "rabbit"

		checks += 1
		if not ResourceLoader.exists(gpath):
			push_error("缺少服装 GLB: " + gpath)
			failures += 1
			continue

		var inst := AssetLoader.instantiate(gpath)
		checks += 1
		if inst == null:
			push_error("服装 GLB 实例化失败: " + oid)
			failures += 1
			continue

		var sk := _find_skel(inst)
		var meshes := []
		_find_meshes(inst, meshes)
		checks += 1
		if sk == null or meshes.is_empty():
			push_error("服装缺少 Skeleton3D 或 Mesh: " + oid)
			failures += 1
		else:
			# 同名不代表索引、逆绑定矩阵、关节权重或实际画面正确。
			var target_bones: Dictionary = rig_bones[fam]
			var bad_bone := ""
			for i in sk.get_bone_count():
				var bn := sk.get_bone_name(i)
				if not target_bones.has(bn):
					bad_bone = bn
					break
			checks += 1
			if not bad_bone.is_empty():
				push_error("服装 %s 存在不匹配骨骼 %s (family=%s)" % [oid, bad_bone, fam])
				failures += 1
			else:
				ok_count += 1
		inst.free()

	print("WARDROBE_84_GLB ok=%d/84 checks=%d failures=%d" % [ok_count, checks, failures])
	quit(0 if failures == 0 else 1)
