extends "res://old_boat/story_trim.gd"

## 指向标记本身。只用相机投影与直线距离，不查询地形或控制队伍。
var _caption: Label
var _angle := 0.0
var _at_edge := false
var _width := 0.0
var reserved := Rect2()
var unit := "步"


func _ready() -> void:
	var plate := Control.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.theme = get_parent().theme
	add_child(plate)
	_caption = UI.label(plate,"",Rect2(0,0,156,32),17,IVORY,true,HORIZONTAL_ALIGNMENT_CENTER)
	hide()


func point(foot: Vector2,target: Vector2,title: String,steps: int,t: float) -> void:
	show()
	var text := "%s  ·  约%d%s" % [title,steps,unit]
	if _caption.text != text:
		_caption.text = text
		_width = ceilf(_caption.get_minimum_size().x)+26
		_caption.size.x = _width
	var half := _width*0.5
	# 左上留给任务，底部让开对白、互动与键位提示。
	var bounds := Rect2(half+18,164,1244-_width,445)
	var delta := target-foot
	var offset := target-Vector2(0,43)
	_at_edge = not bounds.has_point(offset)
	_angle = delta.angle()
	if _at_edge:
		var from := foot.clamp(bounds.position+Vector2.ONE,bounds.end-Vector2.ONE)
		var reach := Vector2(INF,INF)
		if delta.x != 0: reach.x = ((bounds.end.x if delta.x > 0 else bounds.position.x)-from.x)/delta.x
		if delta.y != 0: reach.y = ((bounds.end.y if delta.y > 0 else bounds.position.y)-from.y)/delta.y
		position = from+delta*minf(1,minf(reach.x,reach.y))
	else:
		position = offset+Vector2(0,3*sin(t*3))
	# 右上角的小地图占用时，将方位牌移到最近的空边，保留原本的指向。
	if reserved.has_area():
		var left := reserved.position.x-half-23
		var bottom := reserved.end.y+38
		if position.x > left and position.y < bottom:
			_at_edge = true
			if position.x-left < bottom-position.y:
				position.x = left
			else:
				position.y = bottom
			_angle = (target-position).angle()
	var canvas := get_viewport().get_screen_transform()
	position = canvas.affine_inverse()*(canvas*position).round()
	_caption.position = Vector2(-half,-16)
	queue_redraw()


func _draw() -> void:
	var half := _width*0.5
	box(Rect2(-half,-14,_width,34),SHADOW,17)
	box(Rect2(-half,-17,_width,34),Color("163e48ee"),17,1.6,GILT)
	if _at_edge:
		var d := Vector2.from_angle(_angle)
		var radius := minf(half/maxf(0.01,absf(d.x)),17/maxf(0.01,absf(d.y)))
		draw_set_transform(d*(radius+6),_angle)
		poly([9,0,-4,-7,-1,0,-4,7],GOLD,1.7,COCOA)
		draw_set_transform(Vector2.ZERO)
	else:
		sparkle(0,31,12,COCOA)
		sparkle(0,31,9,GILT)
		sparkle(0,31,5,CORAL)
