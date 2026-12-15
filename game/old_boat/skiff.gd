extends "res://old_boat/ink.gd"

## 船心是各层共同的原点。前舷从跳板下方开始，不挡住左边的登船口。
const HOOK := Vector2(-158,-175)
const GAP := Vector2(136,46)
const BOARDING := Rect2(-462,0,218,104)
const OAK := Color("a55d39")
const PINE := Color("d99151")
const GRAIN := Color("814634")
const SUN := Color("ffda8b")
const ROPE := Color("f1bf73")
const JADE := Color("448e80")
const HEM := Color("8f6140")
const SAIL := Color("f9e2ab")
const THREAD := Color("fff2ca")
var part: String
var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()


func _init(layer := "base") -> void:
	part = layer


func _draw() -> void:
	if part == "ramp":
		_landing()
		return
	if part == "cover":
		_cover()
		return
	if part == "front":
		_front()
		return
	_hull()
	_deck()
	_far_rail()
	_oar()
	_shelter()


func _landing() -> void:
	# 两块长板搭在船尾。岸端稍低，系缆的旧木桩斜插在湿沙里。
	poly([-460,49,-277,14,-244,78,-444,121],Color("392b3952"),0)
	for i in 2:
		draw_set_transform(Vector2(-461+i*8,20+i*40),-0.121)
		var end := 209-i*7
		poly([0,1,end-5,0,end,35,7,40,0,29],Color("80553e"),3)
		poly([1,-4,23,-3,30,0,41,-3,end-4,-5,end,28,11,31,0,21],Color("b88658") if i else Color("cc9962"),3)
		line(Vector2(48,-1),Vector2(end-11,-2),Color("efd295"),2.5)
		arc_line([9,16,58,13,88,28,132,12,158,4,166,14,end-7,11],Color("71442e88"),2)
		oval(69+43*i,10,9,3,Color("996241"))
		for x in [16,end-18]: _peg(x,15)
	draw_set_transform(Vector2.ZERO)
	oval(-422,8,27,9,Color("3d334c52"))
	line(Vector2(-424,2),Vector2(-429,-42),WOOD,28)
	line(Vector2(-424,2),Vector2(-429,-42),OAK,22)
	line(Vector2(-429,-1),Vector2(-434,-41),Color("e4ac6c"),4)
	oval(-429,-43,14,6,Color("efc183"),2,WOOD)
	oval(-429,-43,7,3,Color("ca8950"))
	var cord := [-427,-24,-386,-11,-333,1,-282,-37]
	arc_line(cord,WOOD,8)
	arc_line(cord,ROPE,4)
	for i in 3:
		var y := -30+6*i
		arc_line([-441,y,-437,y+4,-424,y+6,-414,y+1],WOOD,7)
		arc_line([-441,y,-437,y+4,-424,y+6,-414,y+1],ROPE,4)


func _hull() -> void:
	# 龙骨搁在滩上。靠船的阴影更实，远处向右下散开。
	curve([-286,42, -298,-78,42,-111,224,-47, 296,-22,341,28,297,83,
		230,180,24,204,-139,162, -229,139,-281,102,-286,42],Color("30293d2d"),0)
	curve([-290,52, -291,-73,165,-107,277,-5, 332,43,239,144,79,164,
		-68,184,-268,152,-290,52],Color("26213a54"),0)
	curve([-297,-12, -263,-139,184,-152,299,-16, 294,39,257,91,169,127,
		51,176,-204,173,-278,101, -295,84,-299,28,-297,-12],Color("8f4934"),4)
	curve([-274,82, -157,148,103,146,224,54, 251,34,280,5,297,-14,
		282,48,232,93,170,118, 55,166,-185,169,-269,104],OAK,2.2,WOOD)
	curve([-267,93, -164,161,85,158,197,98, 253,69,282,29,297,-13,
		288,46,235,102,168,128, 51,176,-203,173,-267,106],Color("386961"),2.5,WOOD)
	arc_line([-208,125,-90,167,86,153,174,113,232,87,267,54,281,21],Color("76b29a"),2.7)
	arc_line([-99,138,-53,144,6,141,33,138],Color("cd8150"),2)
	# 两处短木片是钉在旧板外的补丁。
	for p in [Vector2(-211,114),Vector2(101,125)]:
		draw_set_transform(p,0.29 if p.x<0 else -0.23)
		poly([-27,-9,24,-10,28,-4,25,10,-28,8],PINE,2.3,WOOD)
		line(Vector2(-22,-6),Vector2(20,-7),SUN,2)
		for x in [-19,18]:
			_peg(x,1)
		arc_line([-11,3,-7,-1,3,3,9,0],OAK,1.7)
	draw_set_transform(Vector2.ZERO)


func _peg(x: float,y: float) -> void:
	oval(x,y,2.7,2.3,WOOD)
	oval(x-0.6,y-0.6,1.1,0.8,Color("f9d094"))


func _deck() -> void:
	var floor_path := Art._curve([-291,-19, -246,-158,151,-187,294,-13,
		228,92,124,125,-58,122, -159,122,-238,106,-286,77,
		-291,54,-293,2,-291,-19])
	floor_path.resize(floor_path.size()-1)
	shape(floor_path,GRAIN,2.5,WOOD)
	# 板宽随视角渐增，用船底曲线裁去两头。木纹只在重绘时按固定种子生成。
	var rng := RandomNumberGenerator.new()
	rng.seed = 5192
	var levels := [-148,-104,-79,-52,-22,11,46,82,128]
	var joins := [-78,62,-198,-21,107,-107,33,-51]
	var board := ["d68b4c","cf8649","d89454","d59456","dfa062","e6aa6c","df9d5e","e8ac6a"]
	for i in joins.size():
		var top: int = levels[i]
		var bottom: int = levels[i+1]
		var join: int = joins[i]
		for side in [-1,1]:
			var block := PackedVector2Array([Vector2(join,top+1),Vector2(side*300,top+1),
				Vector2(side*300,bottom-1),Vector2(join+3,bottom-1)])
			for plank in Geometry2D.intersect_polygons(floor_path,block):
				var tint := Color(board[i]).lightened(rng.randf_range(-0.03,0.055))
				shape(plank,tint,0)
				var bounds := Rect2(plank[0],Vector2.ZERO)
				for p in plank:
					bounds = bounds.expand(p)
				for n in int(bounds.size.x/36):
					var x := rng.randf_range(bounds.position.x+4,bounds.end.x-42)
					var y := rng.randf_range(top+6,bottom-7)
					var end := minf(x+rng.randf_range(24,80),bounds.end.x-3)
					if Geometry2D.is_point_in_polygon(Vector2(x,y),plank) and Geometry2D.is_point_in_polygon(Vector2(end,y),plank):
						arc_line([x,y,x+15,y-3,end-13,y+3,end,y],Color("85422e50"),rng.randf_range(1.0,1.8))
			for y in [top+8,bottom-8]:
				_peg(join+side*9,y)
		line(Vector2(join,top),Vector2(join+3,bottom),GRAIN,2)
		if i > 1:
			var left: int = [-90,-140,-213,-251,-278,-283,-279,-251][i]
			var right: int = [65,121,173,214,253,265,233,172][i]
			arc_line([left,top+3,left+106,top+3,right-79,top+4,right,top+3],Color("ffc77f"),1.8)
	for p in [Vector2(-220,26),Vector2(48,-5),Vector2(-33,61),Vector2(145,-37)]:
		oval(p.x,p.y,12,3.3,Color("9c523669"))
		oval(p.x+1,p.y,7,1.5,Color("efa55f"))
		arc_line([p.x-28,p.y,p.x-11,p.y-11,p.x+13,p.y-8,p.x+20,p.y-3],Color("98453460"),1.6)
	# 板缝内的木片和提灯由场景控制。
	draw_set_transform(GAP)
	poly([-51,0,-31,-3,-20,-2,-13,-6,14,-7,19,-4,37,-4,33,-1,46,0,
		19,3,22,6,-9,5,-14,3,-33,4],Color("342335"),1.8)
	line(Vector2(-30,6),Vector2(17,8),SUN,2)
	line(Vector2(20,-7),Vector2(33,-7),OAK,2)
	draw_set_transform(Vector2.ZERO)


func _far_rail() -> void:
	curve([-295,-18, -269,-151,116,-198,268,-53, 283,-39,291,-26,298,-14,
		210,-65,129,-100,-12,-99, -148,-99,-249,-84,-282,-13],OAK,3,WOOD)
	arc_line([-284,-31,-215,-146,129,-147,268,-36],GRAIN,2.6)
	for p in [Vector2(-245,-69),Vector2(86,-112),Vector2(201,-74)]:
		draw_set_transform(p,0.37 if p.x>0 else -0.44)
		poly([-8,-15,8,-15,9,12,-7,12],PINE,2)
		_peg(0,5)
	draw_set_transform(Vector2.ZERO)
	curve([-297,-12,-300,-87,-191,-136,-67,-144, 56,-152,193,-129,269,-55,
		282,-43,287,-33,299,-17, 295,-12,291,-10,285,-14,
		226,-93,94,-123,-30,-120, -154,-118,-263,-78,-282,-15,
		-287,-11,-292,-11,-297,-12],PINE,3.5,WOOD)
	arc_line([-293,-19,-288,-87,-189,-131,-67,-140,56,-149,192,-124,264,-53],SUN,2.8)
	arc_line([-275,-42,-267,-56,-250,-65,-233,-78],OAK,2)
	arc_line([-38,-130,0,-135,11,-131,25,-131],OAK,2)
	line(Vector2(12,-143),Vector2(10,-121),GRAIN,2)
	for p in [Vector2(-288,-22),Vector2(-246,-69),Vector2(-26,-132),Vector2(20,-131)]:
		_peg(p.x,p.y)


func _oar() -> void:
	# 桨横捆在远舷，桨柄朝船篷，桨叶露在船头旁。
	draw_set_transform(Vector2(80,-134),0.35)
	arc_line([0,8,38,9,151,6,188,7],Color("3c233650"),13)
	line(Vector2(0,0),Vector2(174,-1),INK,13)
	line(Vector2(0,0),Vector2(174,-1),PINE,8)
	line(Vector2(0,-2),Vector2(116,-3),SUN,2)
	line(Vector2(-2,-6),Vector2(0,6),INK,12)
	line(Vector2(-2,-6),Vector2(0,6),PINE,7)
	curve([104,-5,121,-7,129,-18,147,-18, 168,-19,189,-21,197,-12,
		202,-7,202,11,195,15, 175,19,154,18,144,17, 126,16,119,6,104,5],Color("df9d50"),3)
	curve([171,-18,181,-19,193,-18,197,-12, 202,-7,202,11,195,15,
		191,16,182,17,174,17],JADE,2.3,WOOD)
	line(Vector2(164,-15),Vector2(166,14),THREAD,3)
	arc_line([126,6,144,7,152,3,159,5],OAK,2)
	arc_line([121,-4,134,-12,148,-10,156,-11],SUN,2.7)
	for x in [25,31,37]:
		line(Vector2(x,-8),Vector2(x-3,9),WOOD,7)
		line(Vector2(x,-8),Vector2(x-3,9),ROPE,4)
	draw_set_transform(Vector2.ZERO)


func _front() -> void:
	curve([-264,86,-190,117,-48,129,85,105, 192,90,257,44,289,-14,
		292,-17,296,-19,299,-16, 277,61,157,120,62,128,
		-60,144,-194,127,-270,95, -275,90,-271,85,-264,86],OAK,3,WOOD)
	curve([-264,86,-190,117,-48,129,85,105, 192,90,257,44,289,-14,
		291,-17,294,-19,299,-16, 274,47,168,100,87,116,
		-42,140,-201,119,-270,92, -274,88,-270,85,-264,86],Color("e6a258"),2.6,WOOD)
	arc_line([-261,89,-186,120,-47,131,85,108,188,94,256,48,289,-10],SUN,2.6)
	for p in [Vector2(-232,99),Vector2(-72,121),Vector2(45,116),Vector2(159,89),Vector2(255,37)]:
		_peg(p.x,p.y)
	draw_set_transform(Vector2(-152,118),0.17)
	_lash()
	for i in 3:
		var loop := Art._oval(15+i*3,10-i*2,23-i*3,12-i*2)
		loop.append(loop[0])
		draw_polyline(loop,WOOD,7,true)
		draw_polyline(loop,ROPE,4,true)
	draw_set_transform(Vector2(205,71),-0.52)
	_lash()


func _lash() -> void:
	for x in [-6,0,6]:
		line(Vector2(x,-9),Vector2(x+1,9),WOOD,8)
		line(Vector2(x,-9),Vector2(x+1,9),ROPE,4.8)
		line(Vector2(x,-8),Vector2(x+0.5,-3),SUN,2)


func _shelter() -> void:
	# 一块旧帆搭在树杈上，左半幅垂下，剪出一个缝了粗边的小方窗。
	curve([-226,-80,-174,-110,15,-111,57,-86, 98,-74,116,-41,135,-26,
		66,-37,37,-17,-12,-16, -81,-13,-118,-44,-183,-36],Color("49304940"),0)
	curve([-200,-191,-172,-208,-112,-203,-102,-198,
		-118,-154,-96,-121,-110,-77,-144,-65,-170,-86,-211,-71,
		-209,-129,-189,-127,-200,-191],Color("c4a270"),3)
	curve([-194,-193,-131,-198,-123,-190,-107,-193,-120,-176,-154,-187,-192,-177],Color("6e47388c"),0)
	arc_line([-188,-84,-169,-90,-147,-75,-117,-81],SAIL,2.1)
	poly([-196,-172,-118,-172,-120,-96,-200,-95],SAIL,2.8,WOOD)
	poly([-189,-165,-124,-166,-127,-103,-193,-102],Color("395d63"),2,HEM)
	poly([-185,-161,-128,-162,-130,-107,-190,-106],Color("52918c"),0)
	poly([-185,-161,-128,-162,-129,-152,-186,-144],Color("264e5e69"),0)
	line(Vector2(-138,-153),Vector2(-146,-145),Color("cfedd5a3"),2.8)
	line(Vector2(-135,-147),Vector2(-139,-143),Color("cfedd5a3"),2)
	for i in 6:
		var x := -189+i*11
		line(Vector2(x,-99),Vector2(x+6,-99),HEM,1.6)
		line(Vector2(x,-169),Vector2(x+6,-169),HEM,1.6)
		var y := -161+i*10
		line(Vector2(-193-i*0.6,y),Vector2(-194-i*0.6,y+5),HEM,1.6)
		line(Vector2(-121-i*0.6,y),Vector2(-121-i*0.6,y+5),HEM,1.6)
	for b in [[-199,-59,-198,-105,-188,-162,-187,-207],
			[48,-69,59,-109,44,-158,52,-214],
			[50,-172,43,-191,36,-190,32,-208]]:
		arc_line(b,INK,12)
		arc_line(b,OAK,7.5)
		arc_line(b,PINE,3)
	arc_line([52,-141,58,-149,64,-149,67,-162],WOOD,6)
	curve([66,-159,64,-171,73,-177,87,-177,88,-165,77,-159,66,-159],Color("8fa646"),2)
	arc_line([67,-160,72,-166,77,-168,80,-170],Color("546c36"),1.6)
	arc_line([-202,-199,-132,-195,-14,-187,67,-205],INK,12)
	arc_line([-202,-199,-132,-195,-14,-187,67,-205],OAK,7.5)
	for p in [Vector2(-198,-77),Vector2(51,-82)]:
		draw_set_transform(p,1.5)
		_lash()
	draw_set_transform(Vector2(52,-190),1.16)
	_lash()
	draw_set_transform(Vector2.ZERO)
	_roof()
	_hook()


func _hook() -> void:
	var hook := [-158,-193,-159,-185,-164,-177,-158,-175,-152,-173,-149,-178,-150,-181]
	arc_line(hook,INK,6)
	arc_line(hook,Color("f0b052"),2.6)


func _cover() -> void:
	# 河岸视角下把帆布一直放到甲板。舱门中点 (-55,-28)，窗台中心 (-158,-90)。
	curve([-214,-45,-176,-54,25,-58,61,-37, 39,-22,-11,-18,-94,-23,
		-135,-24,-201,-24,-214,-45],Color("482d376c"),0)
	curve([-201,-193,-113,-217,-20,-198,50,-198, 54,-132,43,-88,57,-40,
		6,-25,-45,-34,-98,-31, -155,-37,-181,-24,-211,-43,
		-206,-86,-199,-150,-201,-193],Color("ebc581"),3.2)
	# 压暗篷檐和右侧的折边，保留原帆布屋顶与探出的嫩芽。
	curve([-198,-195,-113,-206,-9,-199,49,-192, 41,-175,31,-173,2,-175,
		-31,-182,-73,-173,-107,-178, -140,-169,-177,-177,-198,-171],Color("b37a4f"),0)
	curve([16,-176,42,-118,22,-85,42,-41, 13,-32,-34,-41,-45,-32,
		-8,-34,26,-32,55,-41, 40,-107,53,-142,48,-184],Color("ca975a"),0)
	curve([-201,-70,-178,-56,-128,-70,-102,-54, -137,-65,-165,-47,-201,-70],SAIL,0)
	curve([-198,-47,-159,-52,-146,-33,-115,-47, -141,-34,-173,-46,-198,-47],Color("cf9c5b"),0)
	arc_line([-197,-43,-157,-34,-131,-44,-99,-37],THREAD,2.4)
	arc_line([11,-42,24,-44,39,-40,51,-45],THREAD,2.2)
	arc_line([19,-172,23,-158,24,-149,29,-143],SAIL,3)
	arc_line([-120,-177,-111,-172,-112,-164,-107,-153],Color("ffda94"),2.5)
	for b in [[-207,-38,-203,-99,-204,-142,-193,-199],[54,-39,51,-108,50,-159,48,-195]]:
		arc_line(b,INK,11.5)
		arc_line(b,OAK,7.4)
		arc_line(b,PINE,3)
	for p in [Vector2(-206,-54),Vector2(51,-82)]:
		draw_set_transform(p,1.5)
		_lash()
	draw_set_transform(Vector2(52,-190),1.16)
	_lash()
	draw_set_transform(Vector2.ZERO)
	_window()
	_soft_door()
	# 右边挂着孩子剪的小鱼，尾巴上还有歪歪的缝线。
	arc_line([32,-173,33,-134,23,-129,28,-101],WOOD,2.3)
	oval(28,-108,4,4,ROPE,1.7,WOOD)
	draw_set_transform(Vector2(29,-88),0.2)
	poly([0,-7,-10,-15,7,-17],Color("e06e4c"),1.9)
	curve([-1,-10,-13,-5,-11,9,1,13, 12,7,11,-4,-1,-10],Color("de7046"),2,WOOD)
	arc_line([-7,0,-4,3,4,4,8,-1],THREAD,1.7)
	oval(-3,6,1.6,1.6,INK)
	draw_set_transform(Vector2.ZERO)
	_roof()
	_hook()


func _window() -> void:
	# 方窗内沿始终不透明，窗前的罐灯由场景单独摆放。
	poly([-197,-171,-118,-172,-117,-91,-198,-92],SAIL,2.5,WOOD)
	poly([-190,-164,-126,-165,-124,-100,-191,-100],
		Color("ffbe5e") if lit else Color("263945"),2.4,HEM)
	if lit:
		curve([-188,-150,-164,-158,-150,-157,-128,-151,
			-126,-131,-128,-116,-126,-101, -142,-100,-171,-101,-189,-101],Color("ffe791"),0)
		oval(-158,-129,22,26,Color("fffacd99"))
	else:
		poly([-188,-152,-128,-155,-127,-142,-189,-109],Color("365860"),0)
	# 两角束起的小帘子，中央给提手留出位置。
	for side in [-1,1]:
		draw_set_transform(Vector2(-158,-164),0,Vector2(side,1))
		curve([11,0,12,13,21,19,24,34, 22,44,17,49,19,59,
			24,57,29,60,32,62, 31,38,31,13,31,0],Color("d96948"),1.8,WOOD)
		arc_line([17,2,18,14,25,22,26,29],Color("ffad73"),2.5)
		arc_line([27,38,26,47,26,51,29,57],Color("ffb779"),2)
		line(Vector2(23,34),Vector2(32,33),WOOD,6)
		line(Vector2(23,34),Vector2(32,33),ROPE,3.3)
		shape(Art.star(Vector2(24,12),4,5,0.48),THREAD,0)
	draw_set_transform(Vector2.ZERO)
	for i in 6:
		var y := -162+10*i
		line(Vector2(-194,y),Vector2(-194,y+5),HEM,1.6)
		line(Vector2(-121,y),Vector2(-121,y+5),HEM,1.6)
	arc_line([-199,-93,-183,-90,-146,-92,-116,-93],WOOD,10)
	arc_line([-199,-93,-183,-90,-146,-92,-116,-93],PINE,6)
	arc_line([-197,-95,-182,-92,-146,-94,-117,-95],SUN,2.4)
	if lit:
		for r in [48,62,76]:
			oval(-158,-132,r*0.81,r,Color("ffbf4d21"))


func _soft_door() -> void:
	draw_set_transform(Vector2(-55,-28))
	# 里层暖色只从两幅旧帆布的接缝透出来，两片布的下沿都搭在门槛上。
	var arch := [-49,-1,-48,-47,-57,-132,2,-130, 54,-129,46,-71,51,-3]
	curve(arch,Color("ffe086") if lit else Color("694438"),0)
	arc_line(arch,INK,14)
	arc_line(arch,OAK,9)
	arc_line(arch,PINE,4)
	arc_line([-49,-59,-49,-95,-40,-126,-8,-128],SUN,2.4)
	arc_line([-48,-99,-53,-106,-60,-109,-59,-118],WOOD,5.4)
	arc_line([-48,-99,-53,-106,-60,-109,-59,-118],PINE,2.4)
	curve([-43,-5,-41,-49,-52,-121,0,-124, -6,-81,2,-45,-6,-5,
		-15,-7,-30,1,-43,-5],JADE,2,WOOD)
	curve([3,-123,48,-121,39,-69,45,-7, 36,-4,16,-8,4,-3,
		-3,-32,11,-60,3,-123],Color("5caa8f"),2,WOOD)
	curve([-42,-7,-41,-85,-42,-100,-18,-115, -26,-84,-34,-43,-38,-9],Color("28655f"),0)
	curve([26,-111,38,-94,38,-28,29,-11, 27,-35,33,-67,26,-111],Color("39816e"),0)
	arc_line([-29,-72,-28,-47,-24,-42,-29,-18],Color("71b79b"),2.3)
	arc_line([13,-109,15,-91,16,-89,14,-73],Color("8dceaa"),2.3)
	for i in 9:
		var y := -110+11*i
		line(Vector2(-7,y),Vector2(-8,y+5),THREAD,1.5)
		line(Vector2(12,y),Vector2(12,y+4),THREAD,1.5)
	# 木扣和绳圈。
	arc_line([-13,-55,-8,-62,9,-61,17,-56, 18,-49,-8,-50,-13,-55],WOOD,5)
	arc_line([-13,-55,-8,-62,9,-61,17,-56, 18,-49,-8,-50,-13,-55],ROPE,2.5)
	line(Vector2(-14,-61),Vector2(-11,-49),WOOD,9)
	line(Vector2(-14,-61),Vector2(-11,-49),SUN,5)
	poly([19,-38,36,-34,34,-18,16,-20],Color("da684b"),1.7)
	shape(Art.star(Vector2(26,-27),6,5,0.55),THREAD,0)
	for x in [20,26,32]:
		line(Vector2(x,-39),Vector2(x,-35),THREAD,1.4)
	arc_line([-53,0,-31,4,28,-2,53,-1],WOOD,10)
	arc_line([-53,0,-31,4,28,-2,53,-1],PINE,5.6)
	for x in [-49,49]:
		draw_set_transform(Vector2(x-55,-41),1.58,Vector2.ONE*0.79)
		_lash()
	draw_set_transform(Vector2.ZERO)


func _roof() -> void:
	curve([-209,-187,-205,-210,-187,-247,-169,-249,
		-109,-236,-63,-247,8,-233, 37,-232,53,-215,62,-197,
		30,-175,-35,-185,-70,-190, -132,-178,-164,-200,-209,-187],SAIL,3.5)
	curve([-204,-191,-192,-221,-187,-237,-169,-247,
		-160,-225,-140,-220,-126,-195, -161,-201,-174,-197,-204,-191],Color("ecc988"),0)
	curve([-159,-236,-142,-221,-120,-224,-104,-208,
		-120,-219,-147,-215,-159,-236],Color("fff3ca"),0)
	curve([-29,-204,-8,-208,5,-197,18,-192,
		0,-192,-9,-204,-29,-204],Color("e9bd72"),0)
	curve([-197,-197,-165,-208,-130,-197,-111,-196,
		-141,-193,-165,-206,-197,-197],Color("d9a965"),0)
	curve([-185,-224,-185,-213,-186,-209,-191,-200,
		-186,-205,-179,-215,-185,-224],Color("c69556"),0)
	arc_line([-167,-245,-116,-231,-72,-246,5,-229],THREAD,3)
	arc_line([-170,-246,-160,-228,-139,-217,-128,-196],HEM,2)
	arc_line([-8,-233,-7,-218,2,-201,19,-190],HEM,2)
	arc_line([-204,-193,-164,-205,-115,-185,-71,-196,-36,-191,22,-181,53,-199],Color("c69c64"),2.5)
	arc_line([-153,-238,-133,-220,-114,-222,-108,-192],Color("f6d390"),2.5)
	arc_line([-62,-204,-42,-204,-38,-211,-26,-212],THREAD,2.3)
	for i in 5:
		line(Vector2(-9+3*i,-229+7*i),Vector2(-4+3*i,-230+7*i),THREAD,1.7)
	arc_line([-94,-232,-70,-232,-52,-224,-42,-217],Color("edc786"),2)
	arc_line([-179,-235,-188,-221,-188,-214,-190,-210],THREAD,2.4)
	# 旧帆上用不同颜色的小布补洞，粗线还留在外面。
	draw_set_transform(Vector2(-80,-217),-0.14)
	poly([-22,-11,15,-13,23,9,-15,13],Color("5eaa99"),1.8,WOOD)
	for x in [-14,-6,2,10]:
		line(Vector2(x,-14),Vector2(x+2,-9),THREAD,1.8)
		line(Vector2(x+3,9),Vector2(x+5,14),THREAD,1.8)
	draw_colored_polygon(Art.star(Vector2.ZERO,8,5,0.53),THREAD)
	draw_set_transform(Vector2(22,-211),0.24)
	poly([-13,-8,9,-10,15,6,-8,10],Color("de7454"),1.8,WOOD)
	for x in [-7,0,7]:
		line(Vector2(x,-10),Vector2(x+1,-6),THREAD,1.8)
	draw_set_transform(Vector2.ZERO)
