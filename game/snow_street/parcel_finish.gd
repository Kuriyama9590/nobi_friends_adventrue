extends RefCounted
## 盒盖、丝带和结都在礼盒原件上，保留每个可动部件的局部坐标。
const Gifts = preload("res://snow_street/christmas_gifts.gd")


static func attach(art, root: Node3D) -> void:
	if is_instance_valid(root) and not root.has_node("BoxBottom"):
		Gifts.add_prop(art, root, "mp_parcel_box")
