extends "res://mill_town/landscape_paint.gd"

## 院中的桌椅、路灯和花架都落在主路、各家停靠点之外。坐标为底脚中心，单位米。
const Paper = preload("res://mill_town/landscape_paint.gd")
const Trail = preload("res://old_boat/trail_props.gd")
const SETS := {
	"lamp":[8,50.7,23,50.7,37,50.7,52.6,50.7,68.5,50.7,84.6,50.7,95,50.7,125.6,50.7,
		140.9,50.7,154,50.7,170,50.7,18.7,60,31.2,60.5,45.8,60.5,67.9,60.6,86,60.6,96,60,
		127.5,60.5,143.2,60.5,158.2,60.5,175,60,21,101.8,34,110,61,109,74,109,88,109,96,109,
		127.6,108.7,135.4,108.7,151.4,108.7,166.4,108.7,53.6,18.9,64,25.5,81,18.8,
		131.3,18.5,147.2,19,165.7,18.9,19.2,44,38.5,42,5.3,42.4,94.3,77.6,165.8,88,
		129,90,140.3,90.7,157.9,90,132,98.6,145,98.6,158.7,98.6,35.6,88.7,69.1,88.4,85,88.4],
	"flowers":[20,62.3,24.2,62.1,32.4,62.7,39.1,63,45.9,63.5,59,61,69.3,63.75,84.4,63.75,
		71.9,79.5,82.2,79.5,132.1,62.9,141.2,62.9,157.5,62.9,131.1,80.9,142,81.45,
		153.5,81.4,132,103.7,137,108.5,156.8,106.9,158.4,99,133,48.3,151.1,47.5,
		56,16.8,71.1,16.9,90,16.9,56.8,27.4,76.9,27.7,91,27.9,25.4,41.8,36.5,42.1,18,80.5],
	"cafe":[71.32,81.4,82.35,81.4,58.9,72,50.7,62.3,18.6,69.7,31.1,80.4,131.1,91,156.9,90.6,
		158,102.3,146.4,43.3,145.3,88.1,24.7,90.5],
	"cask":[6.5,41,8.3,41.5,18.3,35.7,25.3,38.6,30.6,41.1,39.6,41.8,38.1,41.9,59.2,76,
		35.9,75.4,87.05,76.2,85.5,78.6,155.2,18.3,144.9,18.1,130.2,18.4,94.9,82.7,
		131,88.7,148.8,87.1,157.3,87.3,132.4,106.7,145.8,106.8,168,127.3,159,127.2],
	"fence":[25,47.2,29.5,47.2,36.8,47.2,8.2,47.2,20.5,59.5,25,59.5,
		36,59.5,46.7,59.5,58.9,59.5,70.7,59.3,83.3,59.3,132.6,59.5,149,59.5,
		170,59.5,129.9,97.9,134,97.9,150.3,97.9,155.6,97.9,23.5,109.3,28,109.3,
		36.5,109.3,40.8,109.3,65.7,109.4,85,109.4,127,116.9,132.1,116.9,137.1,116.9,
		147.3,116.9,152.3,116.9,9,116.9,9,108.8,128,19,143.8,19.1,156.7,19.1],
	"pine":[6.8,46.1,24.7,45.4,39.8,45.2,17.8,63.4,36.6,64.5,51.4,71,51.5,78.6,59.9,69.5,
		17.8,79.1,42.5,79.2,67.9,64.1,86.4,64.1,67.6,79.7,86.5,80.4,127.8,82.1,158.5,82.5,
		128.8,108,159.5,107.4,128.1,97.5,158.5,97.6,146.2,9.3,169,17,157.8,47.7]
}
const FOOT := {"lamp":Vector2(24,25),"flowers":Vector2(81,22),"cafe":Vector2(95,53),
	"cask":Vector2(33,29),"fence":Vector2(96,18),"pine":Vector2(33,26)}
var _lights := Paper.new()
var _points: Array[Vector2] = []


func setup(plan: RefCounted,lanterns: Array[Vector2],surface: Material) -> void:
	for kind in SETS:
		var points: Array = SETS[kind]
		for i in range(0,points.size(),2):
			var at := Vector2(points[i],points[i+1])*48
			var h: Vector2 = FOOT[kind]
			var base := Rect2(at-h,2*h).grow(19)
			var rise: float = {"fence":25,"lamp":102,"cask":42,"flowers":29,"cafe":13}.get(kind,0)
			base = base.grow_individual(0,rise,0,0)
			if not _free(base,plan): continue
			plan.call("block",base)
			if kind=="pine":
				var tree := Trail.new("fir")
				tree.position = at
				tree.scale = Vector2.ONE*(0.71+0.1*sin(i*1.72))
				var wind := ShaderMaterial.new()
				wind.shader = preload("res://old_boat/wind.gdshader")
				wind.set_shader_parameter("phase",i*0.81)
				tree.material = wind
				add_child(tree)
			else:
				var item := Paper.new()
				item.position = at
				item.material = surface
				item.draw.connect(_object.bind(item,kind,i))
				add_child(item)
			if kind=="lamp":
				var bulb := at-Vector2(0,92)
				lanterns.append(bulb)
				_points.append(bulb)
	var luminous := CanvasItemMaterial.new()
	y_sort_enabled = true
	_lights.z_index = 2
	luminous.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_lights.material = luminous
	_lights.draw.connect(_glow)
	add_child(_lights)


func _free(r: Rect2,plan: RefCounted) -> bool:
	for x in 3:
		for y in 3:
			if not plan.call("allows",r.position+r.size*Vector2(x,y)*0.5): return false
	for place in plan.get("places").values():
		if r.grow_individual(78,50,78,50).has_point(place.door): return false
	return true


func _object(p: Paper,kind: String,i: int) -> void:
	var h: Vector2 = FOOT[kind]
	p.halo(Vector2(11,6),Vector2(h.x*1.74,h.y*1.55),Color("472c35a0"))
	match kind:
		"lamp":
			p.timber(Vector2(0,-90),Vector2.ZERO,11,OAK)
			p.slab(-14,-17,28,26,STONE)
			p.slab(-20,-4,40,13,STONE)
			p.slab(-13,-109,26,32,GOLD)
			p.oval(0,-92,7,14,CREAM)
			p.slab(-17,-78,34,6,BLUE)
			p.poly([-21,-109,0,-129,21,-109],BLUE,3)
			p.oval(0,-128,4,5,SUN,2)
			for x in [-12,12]: p.line(Vector2(x,-78),Vector2(x,-108),DARK,3)
		"flowers":
			p.slab(-75,-26,150,32,OAK)
			p.timber(Vector2(-78,-27),Vector2(78,-27),9,HONEY)
			p.timber(Vector2(-78,2),Vector2(78,2),8,HONEY)
			for x in [-59,59]: p.tack(x,-12)
			for j in 5: p.sprig(Vector2(-58+j*29,-27),i+j)
		"cafe":
			for side in [-1,1]:
				var u: float = 73*side
				for d in [-1,1]:
					p.timber(Vector2(u+10*d,-14),Vector2(u+13*d,11),7,OAK)
				p.oval(u,-14,21,13,HONEY,2,WOOD)
				p.oval(u,-17,20,10,GOLD,2,WOOD)
			for d in [-1,1]: p.timber(Vector2(31*d,-45),Vector2(35*d,9),12,OAK)
			p.oval(0,-34,54,32,OAK,3,WOOD)
			p.oval(0,-43,54,32,CREAM,2,WOOD)
			p.oval(-9,-38,28,16,Color("ffe0a1"),2,OAK)
			p.loaf(-12,-44,0.2)
			p.oval(23,-56,13,9,JADE,2)
			p.slab(11,-68,23,15,JADE)
			p.oval(23,-68,12,7,CREAM,2)
			p.oval(23,-68,8,5,OAK)
		"cask":
			p.oval(0,-6,26,14,OAK,2)
			p.slab(-26,-54,52,49,HONEY)
			for x in range(-22,26,9): p.line(Vector2(x,-50),Vector2(x,-7),OAK,2)
			for y in [-42,-12]: p.arc_line([-26,y,-15,y+8,16,y+8,26,y],BLUE,6)
			p.oval(0,-55,27,13,SUN,2)
			p.oval(0,-55,22,9,OAK)
			if i%4: p.sprig(Vector2(0,-54),i)
		"fence":
			for y in [-32,-9]: p.timber(Vector2(-94,y),Vector2(94,y),9,HONEY)
			for x in [-86,0,86]:
				p.timber(Vector2(x,-46),Vector2(x,5),13,OAK)
				p.poly([x-10,-44,x,-53,x+10,-44],SUN,1.5)
				p.tack(x,-32)
			p.sprig(Vector2(-62 if i%4 else 62,7),i)


func _glow() -> void:
	for at in _points:
		_lights.halo(at,Vector2(82,86),Color("ffbd4b98"))
		_lights.oval(at.x,at.y,7,13,Color("ffefac"))


func glow(dark: float,t: float) -> void:
	_lights.visible = dark>0.26
	if _lights.visible: _lights.modulate.a = smoothstep(0.26,0.43,dark)*(0.93+sin(4*t)*0.05)
