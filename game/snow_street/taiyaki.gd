extends RefCounted
## 两半保留 Head 和 Tail 挂点，可以分别交给 Banban 和 Nobi。

static func build(p, root: Node3D) -> void:
	p.stock(root, "红豆鲷鱼烧")
