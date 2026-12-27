extends RefCounted
## 夜空画面中的雪镇，建筑和灯光面沿用旧镜头的位置。
const Gift=preload("res://snow_street/sleigh_box.gd")

static func town(parent:Node3D,mats:Dictionary)->void:
	Gift.attach(parent,"远处的雪镇",mats)
