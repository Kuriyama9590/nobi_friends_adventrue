extends "res://mill_3d/town/landscape_paint.gd"

const Paper = preload("res://mill_3d/town/landscape_paint.gd")

## 爪子由独立的小圆片构成，提篮、抱布、扛工具都沿用同样的握点。
const CLOTH := ["a95032","58849f","b14c47","426588","63885c","307575","80553d","925578","7b994b","b45c42","d29539","3d596f"]
const HAIR := ["734935","673f31","5e3632","ad9d88","704334","493332","4f3931","c8b6a0","ab5f35","6e4432","85422e","633734"]
const SKIN := ["ffc89a","f5b587","f4c29d","f6ca9e","ffd2a8","e7a370","d89062","ffd1a6","f2af87","f0b38c","ecaa78","e8a36b"]
var index := 0
var _back := false
var _body := Paper.new()
var _shoes: Array[Paper] = []
var _hands: Array[Paper] = []


func _init() -> void:
	for side in 2:
		var foot := Paper.new()
		add_child(foot)
		foot.draw.connect(func(): foot.oval(0,0,9,5,DARK,1.8,INK))
		_shoes.append(foot)
	add_child(_body)
	_body.draw.connect(_coat)
	for side in 2:
		var paw := Paper.new()
		_body.add_child(paw)
		paw.draw.connect(func(): paw.oval(0,0,6.6,6,Color(SKIN[index]),1.9,DARK))
		_hands.append(paw)


func pose(t: float,walking: bool,axis: Vector2) -> void:
	var phase := t*(8.5+index%4*0.45)+index
	var turn := walking and axis.y < -absf(axis.x)
	if _back!=turn:
		_back = turn
		_body.queue_redraw()
	scale.x = absf(scale.x)*(-1 if axis.x < -0.5 else 1)
	var beat := sin(phase) if walking else 0.0
	_body.position.y = -absf(beat)*3.1 if walking else sin(t*2.3+index)*0.9
	_body.rotation = 0.047*beat
	for j in 2:
		var side := 2*j-1
		_shoes[j].position = Vector2((8+6*beat)*side,-5-minf(0,beat*side)*-5)
		_hands[j].position = Vector2(side*(18 if _back else 13),-29+sin(t*3+index)*1.4+side*beat*4)


func _draw() -> void:
	oval(3,-3,25,7,Color("38254142"))


func _coat() -> void:
	var p := _body
	var c := Color(CLOTH[index])
	var skin := Color(SKIN[index])
	var hair := Color(HAIR[index])
	var trim := GOLD if index%3 else SEA
	p.curve([-19,-10,-24,-26,-20,-47,-2,-48,17,-48,21,-27,19,-10,5,-6,-10,-6,-19,-10],c,2.4,DARK)
	p.arc_line([-17,-14,-6,-11,8,-11,17,-14],c.lightened(0.34),3)
	p.slab(-17,-27,34,5,OAK,DARK,1.6)
	if index in [0,1,6,8,9,10] and not _back:
		p.poly([-12,-42,10,-42,15,-13,-15,-13],CREAM,1.5,DARK)
		p.slab(-8,-24,16,8,SUN,OAK,1.2)
	p.arc_line([-13,-44,-6,-36,9,-35,15,-43],trim,7)
	p.oval(-19,-58,6,7,skin,1.8,DARK)
	p.oval(20,-58,6,7,skin,1.8,DARK)
	p.oval(0,-61,22,21,hair if _back else skin,2.4,DARK)
	if index in [1,3,7,8]:
		p.oval(-13,-78,12,11,hair,2,DARK)
		p.oval(-13,-85,8,3,hair.lightened(0.26))
	if not _back:
		p.curve([-21,-60,-29,-84,9,-93,21,-71,22,-61,10,-67,6,-72,3,-65,-11,-61,-21,-60],hair,1.8,DARK)
		for x in [-8,11]:
			p.oval(x,-57,2.6,3.5,INK)
			p.oval(x*1.45,-51,4.5,2.6,Color("de766780"))
			if index in [3,7]: p.oval(x,-57,8,7,Color("e4f3e936"),1.6,DARK)
		p.arc_line([-1,-50,0,-48,4,-48,5,-50],Color("a54937"),1.8)
	if index in [0,2,4,5,6,9,10,11]:
		var cap := CREAM if index==0 else GOLD if index==10 else c
		p.curve([-22,-72,-24,-94,20,-99,22,-71,13,-67,-17,-67,-22,-72],cap,2,DARK)
		p.oval(1,-70,31 if index==10 else 23,5,trim,2,DARK)
		if index==2: p.shape(Art.star(Vector2(2,-78),6,5,0.5),SUN,1)
	if _back: return
	match index:
		0,4:
			p.draw_set_transform(Vector2(0,-21),0,Vector2.ONE*0.48)
			p.oval(0,-18,28,24,Color("efd49d"),4,DARK)
			p.slab(-12,-41,25,7,HONEY)
			p.slab(-7,-24,14,14,RUST)
		1:
			for i in 3: p.box(Rect2(-13,-35+i*5,26,7),[RUST,JADE,CREAM][i],3,1,DARK)
		2,7:
			p.slab(-12,-37,24,16,CREAM,DARK,1.8)
			p.poly([-12,-36,0,-28,12,-36],SUN,1.5,OAK)
			p.oval(0,-28,3,3,RUST)
		3,5,6,11:
			p.draw_line(Vector2(-13,-19),Vector2(13,-41),DARK,6,true)
			p.draw_line(Vector2(-13,-19),Vector2(13,-41),HONEY,3,true)
			p.oval(12,-41,9,6,GOLD if index==3 else Color("86a7a9"),2,DARK)
		8,9,10:
			for j in 3: p.oval(-8+j*8,-34-(j%2)*4,6,6,BLOSSOMS[(j+index)%4],1.5,WOOD)
			p.poly([-14,-32,14,-32,10,-20,-10,-20],HONEY,2)
			p.draw_line(Vector2(-13,-29),Vector2(13,-29),SUN,2)
