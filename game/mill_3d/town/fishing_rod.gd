extends Node2D

## 记录握竿时的骨架位置，竿与线由立体场景绘制。
var tackle:=preload("res://mill_3d/town/fishing_tackle.gd").new()
var action: Node
var detail:=0.0
var t:=0.0


func _init() -> void:
	add_child(tackle)


func interact_local(state: Node,amount: float,time: float) -> void:
	action=state if amount>0 else null
	detail=amount
	t=time
	tackle.action=action
	tackle.t=t
	tackle.detail=detail
