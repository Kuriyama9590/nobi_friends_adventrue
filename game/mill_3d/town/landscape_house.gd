extends Node2D

const ROOFS := ["ab4d37","42777a","456482","978259","a5754e","60885f","83576b","b75b37","53718a","457b75","bb7846","527386"]
const TILES := {"01":"af583d","02":"44638a","03":"416869","04":"729166","05":"be5033","06":"4e7595",
	"07":"488783","09":"957148","10":"7b5046","11":"ce7539","12":"638066","17":"3c7388","18":"8b8840"}
var key: String
var info: Dictionary
var floor_y: float
var _lamp_x: float
var half: float


func setup(id: String,place: Dictionary) -> void:
	key=id
	info=place
	position=place.rect.get_center()
	half=place.rect.size.x/2-31
	floor_y=place.rect.size.y/2-34
	_lamp_x=67 if half<200 else 78


func focus_point() -> Vector2:
	return position+Vector2(29,floor_y-32)


func _stall_x() -> float:
	return (half-13+_lamp_x+18)*.5


func interaction_point() -> Vector2:
	var x:=0.0
	match key:
		"04": x=-_stall_x()*.56
		"09": x=-_stall_x()*.16
		"10","11","18": x=_stall_x()*.61
	return position+Vector2(x,floor_y-55)
