extends RefCounted
## 保留瓶底中心为持握原点。玻璃反光留在原件的顶点颜色中。

static func build(p, root: Node3D) -> void:
	p.stock(root, "玻璃瓶鲜奶")
