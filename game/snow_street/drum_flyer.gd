extends RefCounted
## 传单正面朝 +Z，原点在中心。颜色分层和纸面弧度保存在 fair_food.blend。

static func build(p, root: Node3D) -> void:
	p.stock(root, "双鼓传单")
