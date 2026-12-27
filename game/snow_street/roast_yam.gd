extends RefCounted
## Full 递上蜜薯，Empty 留下空纸袋。两种状态共用同一个持握点。

static func build(p, root: Node3D) -> void:
	p.stock(root, "烤蜜薯和纸袋")

static func empty(root: Node3D, gone: bool) -> void:
	root.get_node("Full").visible = not gone
	root.get_node("Empty").visible = gone
