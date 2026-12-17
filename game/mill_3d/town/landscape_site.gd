extends Node2D

## 外景的交互锚点、树根和脚下障碍。野餐画布单独投到立体餐布上。
const Meals = preload("res://mill_3d/town/moments_meals.gd")
var key: String
var size: Vector2
var picnic: Meals
var fishing: Node2D
var _trunks: Array[Vector2] = []


func setup(id: String,place: Dictionary) -> void:
	key=id
	position=place.rect.get_center()
	size=place.rect.size
	match key:
		"19":
			_trunks.append_array([Vector2(-178,116),Vector2(203,133)])
			picnic=Meals.new()
			add_child(picnic)
			picnic.lay_outside()
		"21":
			fishing = preload("res://mill_3d/town/fishing_rod.gd").new()
			fishing.position = Vector2(41,6)
			fishing.scale = Vector2.ONE*1.15
			add_child(fishing)
		"Y4": _trunks.append(Vector2(-38,-12))
		"F1":
			for j in 3:
				for i in 5:
					var at := Vector2(128+i*5.85+j*0.5,120.8+j*5.5+i%2)*48
					_trunks.append(Vector2.ZERO if j==0 and i==1 else at-position)


func local_focus() -> Vector2:
	var offsets := {"13":-31,"20":-13,"14":-12,"15":-8,"16":-8,"22":-92,"F2":-40,"F3":-16,
		"F4":-15,"F5":-31,"F6":-7,"Y1":-58,"Y2":-54,"Y3":-25,"Y4":-20,"Y5":-58}
	if key=="23": return position+Vector2(27,-32)
	if key=="F1": return position+Vector2(15,-48)
	return position+Vector2(0,offsets.get(key,0))


func solid_feet(plan: RefCounted) -> void:
	for at in _trunks:
		plan.call("block",Rect2(position+at-Vector2(48,40),Vector2(96,79)))
	var extents := {"Y1":144,"Y5":144,"Y4":92,"Y2":130,"Y3":74,"F2":83,
		"F5":65,"F6":45,"20":158,"22":159,"13":108,"14":142,"15":121,"16":121}
	if extents.has(key):
		var up: float = extents[key]
		plan.call("block",Rect2(position-Vector2(size.x/2+16,up+15),Vector2(size.x+32,up+15)))
	if key=="21":
		plan.call("block",Rect2(position+Vector2(-37,-77),Vector2(142,118)))
	if key=="19":
		plan.call("block",Rect2(position+Vector2(-120,-57),Vector2(119,110)))
