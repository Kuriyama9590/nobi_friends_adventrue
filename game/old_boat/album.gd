extends "res://old_boat/ink.gd"

## 相册珍藏玩家的合影。羁绊卡独立演绎这次经历。
const LivingCard = preload("res://old_boat/living_card.gd")
const VELVET := Color("132842")
const JADE := Color("185055")
const BRASS := Color("975127")
const GOLD := Color("f2b859")
const LIGHT := Color("ffedab")
const SILVER := Color("c7ebe1")
const TURQUOISE := Color("25c6b2")
const GARNET := Color("f85c57")
const CREAM := Color("fff5d4")
var photo: Texture2D
var card := false
var _font := SystemFont.new()
var _title := SystemFont.new()


func _init(image: Texture2D, as_card := false) -> void:
	photo = image
	card = as_card
	_font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
	_title.font_names = PackedStringArray(["STKaiti","KaiTi","Kaiti SC","Microsoft YaHei","Noto Sans CJK SC"])
	_title.font_weight = 700


func _ready() -> void:
	if card: add_child(LivingCard.new())


func _draw() -> void:
	if card:
		box(Rect2(-154,-320,308,640),VELVET,15,3,BRASS)
		box(Rect2(-152,-317,304,634),VELVET,12,3,GOLD)
	else:
		_album()


func _caption(words: String, y: float, pixels: int, color: Color, heading := false) -> void:
	var font := _title if heading else _font
	# 同一份线稿还会输出两倍大的透明素材，字也按这个精度栅格化。
	var size := pixels*2
	var origin := Vector2(-300,(font.get_ascent(size)-font.get_descent(size))*0.5)
	draw_set_transform(Vector2(0,y),0,Vector2(0.5,0.5))
	draw_string(font,origin,words,HORIZONTAL_ALIGNMENT_CENTER,600,size,color)
	draw_set_transform(Vector2.ZERO)


func _print_photo(area: Rect2) -> void:
	box(area.grow(7),BRASS,6,1,LIGHT)
	box(area.grow(5),LIGHT,5,2,GOLD)
	box(area.grow(2),VELVET,2)
	var ratio := area.size / photo.get_size()
	var size := photo.get_size()*minf(ratio.x,ratio.y)
	draw_texture_rect(photo,Rect2(area.get_center()-size*0.5,size),false)


func _spark(x: float,y: float,r: float, c := LIGHT) -> void:
	shape(Art.star(Vector2(x,y),r,4,0.3),c,0)


func _stone(x: float,y: float,r: float, c := TURQUOISE) -> void:
	var p := Vector2(x,y)
	var a := Vector2(r,0)
	var b := Vector2(0,r*1.36)
	shape([p-b,p+a,p+b,p-a],c.darkened(0.5),r*0.48,BRASS)
	draw_colored_polygon([p-b,p+a,p-a],c.lightened(0.46))
	draw_colored_polygon([p-b,p+a,p+b],c)
	draw_colored_polygon([p,p+a,p+b],c.darkened(0.24))
	draw_polyline([p-b,p+a,p+b,p-a,p-b],LIGHT,1.3,true)
	oval(x-r*0.23,y-r*0.39,r*0.22,r*0.3,Color.WHITE)


func _wire(path: Array) -> void:
	arc_line(path,BRASS,4.4)
	arc_line(path,GOLD,3.1)
	arc_line(path,LIGHT,1.25)


func _leaf(x: float,y: float,dx: float,dy: float,c := SILVER) -> void:
	var p := Vector2(x,y)
	var tip := Vector2(dx,dy)
	var n := tip.orthogonal()*0.32
	var mid := p+tip*0.5
	var path := PackedVector2Array()
	for i in 11:
		path.append(p.bezier_interpolate(mid+n,mid+n,p+tip,i*0.1))
	for i in range(1,10):
		path.append((p+tip).bezier_interpolate(mid-n,mid-n,p,i*0.1))
	shape(path,c,1,BRASS)
	line(p,p+tip*0.77,JADE,1.1)


func _album() -> void:
	# 书壳、书口和压在里层的丝带。
	box(Rect2(-276,-198,553,408),Color("0e14269e"),19)
	box(Rect2(-278,-205,555,410),JADE,17,3,WOOD)
	box(Rect2(-270,-199,541,398),VELVET,14,2,GOLD)
	for i in 4:
		box(Rect2(-243-i,-193-i*2,507+i,388),CREAM,10,1,BRASS)
	poly([156,174,191,174,191,220,174,211,156,220],Color("a03e40"),2,WOOD)
	for x in [160,187]:
		line(Vector2(x,185),Vector2(x,214),GOLD,1.5)
	_spark(174,201,6)
	box(Rect2(-244,-197,508,387),VELVET,10,2,LIGHT)
	box(Rect2(-236,-190,493,373),JADE,8,1,GOLD)
	# 黄铜压条围住相纸外沿。四角的嵌片保持在照片以外。
	box(Rect2(-227,-167,470,302),VELVET,9,2,GOLD)
	_print_photo(Rect2(-216,-156,448,280))
	for side in [-1,1]:
		for v in [-1,1]:
			draw_set_transform(Vector2(8+side*241,-16+v*161),0,Vector2(-side,-v))
			_photo_corner()
		draw_set_transform(Vector2(8,-178),0,Vector2(side,1))
		_wire([16,5, 51,8, 76,-14, 103,-3, 131,8, 140,3, 161,1, 172,0, 174,7, 163,7])
		arc_line([53,7, 89,-6, 118,10, 146,7],SILVER,1.3)
		_leaf(43,4,13,-10)
		_leaf(65,-1,16,5,GOLD)
		_leaf(155,2,17,-8)
		_spark(191,0,7)
		_spark(204,2,3)
		_stone(122,0,5)
		draw_set_transform(Vector2(8,0),0,Vector2(side,1))
		for y in range(-125,103,8):
			line(Vector2(239,y),Vector2(239,y+3.5),SILVER,1.1)
		for y in [-87,-16,55]:
			poly([239,y-21,247,y,239,y+21,231,y],VELVET,1,GOLD)
			_stone(239,y,5)
		draw_set_transform(Vector2(8,158),0,Vector2(side,1))
		_wire([70,5, 109,11, 136,-18, 174,-5, 202,4, 216,-9, 227,-1, 235,5, 223,13, 220,4])
		arc_line([113,5, 136,-1, 147,15, 169,6, 188,0, 207,14, 215,8],SILVER,1.5)
		_leaf(129,-4,-17,-9)
		_leaf(173,6,16,8,GOLD)
		_spark(202,1,6)
		_stone(151,-2,6,GARNET)
	draw_set_transform(Vector2.ZERO)
	_binding()
	_rabbit_seal()
	curve([-112,158, -84,136, -32,144, 0,136, 32,144, 84,136, 112,158,
		84,180, 32,172, 0,180, -32,172, -84,180, -112,158],CREAM,3,GOLD)
	for x in [-94,94]:
		_stone(x,158,5)
	_caption("磨坊镇 · 旧河道",158,20,JADE,true)


func _photo_corner() -> void:
	# 以 (17,21) 为相片的角，金丝和叶脉沿两条边分别攀附。
	curve([-5,-7, 13,-9, 26,-1, 37,4, 19,8, 9,17, 5,39, 0,27, -7,17, -5,-7],VELVET,1.5,GOLD)
	_wire([2,3, 2,11, 11,17, 5,26])
	_wire([3,2, 12,3, 16,10, 25,4])
	_leaf(4,11,-5,9)
	_leaf(14,4,9,-3)
	arc_line([9,32, 14,27, 6,13, 21,12, 29,12, 35,12, 39,7],SILVER,1.2)
	_spark(12,20,3)
	_spark(27,12,3)
	_stone(4,3,6,GARNET)


func _binding() -> void:
	box(Rect2(-273,-201,34,402),Color("194345"),12,2,BRASS)
	box(Rect2(-266,-197,21,394),VELVET,8,1,LIGHT)
	for y in [-165,-75,15,105]:
		for k in 4:
			_spark(-256,y+k*15,3 if k%2 else 5,GOLD)
	for y in [-181,-91,0,91,181]:
		box(Rect2(-276,y-8,39,16),BRASS,4,1,WOOD)
		box(Rect2(-276,y-7,39,11),GOLD,3,1,LIGHT)
		for x in [-270,-244]:
			oval(x,y,2.4,2.4,LIGHT,1,BRASS)
		_stone(-257,y,5)


func _rabbit_seal() -> void:
	draw_set_transform(Vector2(8,-178))
	oval(0,0,20,20,BRASS,2,LIGHT)
	oval(0,0,17,17,Color("bc514a"),1,GOLD)
	for side in [-1,1]:
		oval(4*side,-6,3.2,7.2,CREAM)
		oval(4*side,-7,1.3,4.4,Color("edaa85"))
	oval(0,4,10,8.5,CREAM)
	for side in [-1,1]:
		oval(4*side,4,1.2,1.8,WOOD)
		oval(7*side,7,1.5,1.1,Color("f6ac8c"))
	arc_line([-2,6, -2,8, 2,8, 2,6],BRASS,1)
	draw_set_transform(Vector2.ZERO)
