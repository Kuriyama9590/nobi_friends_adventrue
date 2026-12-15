extends "res://mill_town/landscape_paint.gd"

const Paper = preload("res://mill_town/landscape_paint.gd")
var key: String
var info: Dictionary
var bounds: Rect2
var size: Vector2
var moving: Node2D
var lit := false
var _lamps := Paper.new()
var bulbs: Array[Vector2] = []


func setup(id: String,place: Dictionary,texture: Material) -> void:
	key = id
	info = place
	position = place.rect.get_center()
	size = place.rect.size
	bounds = place.rect.grow(210)
	material = texture
	add_child(_lamps)
	var light := CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_lamps.material = light
	_lamps.draw.connect(_burn)
	_prepare()


func _prepare() -> void:
	pass


func sync(_foot: Vector2,_minute: int,dark: float,t: float,flags: Dictionary) -> void:
	# 门廊、塔尖和台阶都收在建筑轮廓内。靠近背墙无需整栋变透明。
	var lamps_on: bool = flags.get(key,false) or (dark>0.26 and not key.begins_with("H"))
	_lamps.visible = lamps_on
	_lamps.modulate.a = 0.92 + 0.06*sin(t*4.0+position.x)
	lit = lamps_on


func _burn() -> void:
	for at in bulbs:
		_lamps.halo(at,Vector2(75,75))
		_lamps.oval(at.x,at.y,6,10,Color("fff9bfdd"))
