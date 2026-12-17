extends Node2D

## 记录握竿时的骨架位置，竿与线由立体场景绘制。
const GRIP:=Vector2(-36,-41)
var action: Node
var detail:=0.0
var t:=0.0
var handle:=GRIP
var angle:=0.
var raised:=0.


func set_grip(lift: float) -> void:
	raised=lift
	handle=GRIP+Vector2(13*lift,-1.7*lift-1.1*sin(lift*PI))
	var tension: float=action.force if action and action.mode=="reel" else 0.
	var bite:=smoothstep(0,.14,action.age) if action and action.mode=="bite" else 0.
	var pull:=_pull()
	angle=detail*(.086*lift+lift*(.022*bite-.13*tension-.19*pull+.009*tension*sin(t*13)))


func _pull() -> float:
	if not action or action.mode not in ["fish","weed"]: return 0.
	return smoothstep(0,.62,action.age)*(1.-smoothstep(1.46,2.24,action.age))


func grasp(distance: float) -> Vector2:
	return handle+Vector2(distance,-distance*.54).rotated(angle)
