extends RefCounted
## 露出牙印时木签不变，只切换糖衣和果肉。

static func build(p, root: Node3D) -> void:
	p.stock(root, "苹果糖")

static func bite(root: Node3D, bitten: bool) -> void:
	root.get_node("Whole").visible = not bitten
	root.get_node("Bitten").visible = bitten
