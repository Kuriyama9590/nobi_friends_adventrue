extends RefCounted
## 手工台和送礼镜头共用同一套布包和针织物。Ribbon 留给解开带子的动作。
const Gifts = preload("res://snow_street/christmas_gifts.gd")


static func add_prop(art, root: Node3D, kind: String) -> void:
	Gifts.add_prop(art, root, kind)
