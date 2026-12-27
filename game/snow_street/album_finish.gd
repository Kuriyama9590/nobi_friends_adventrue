extends RefCounted
## 中缝与两侧包角随各自的折页运动。同一册在场景切换时可能再次请求装订。
const Gifts = preload("res://snow_street/christmas_gifts.gd")


static func sew(_pose, art, book: Node3D) -> void:
	if is_instance_valid(book) and not book.has_node("AlbumSewFinish"):
		Gifts.add_prop(art, book, "stitch")


static func leaf(_pose, art, page: Node3D, left: bool) -> void:
	if is_instance_valid(page) and not page.has_node("AlbumLeafFinish"):
		Gifts.add_prop(art, page, "left" if left else "right")
