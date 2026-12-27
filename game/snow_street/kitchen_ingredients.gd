extends "res://snow_street/kitchen_mat.gd"
## 寄在料理画板上的食材图例。原料、切好的料、出锅的盘面都按正在做的配方取样。
const Formula=preload("res://snow_street/kitchen_recipes.gd")
const GRAIN:={"米饭":"fffdf5","燕麦":"e1b573","糯米粉":"f8f7ed","面粉":"ffe8b0","浓可可":"8f5541"}
const DAIRY_INK:={"牛奶":"fdfcf1","奶油":"fff0c3","气泡水":"9bdcde","石磨豆浆":"f1cf95"}
const CUBES:={"黄油":"fadb67","奶酪":"ffba4f","嫩豆腐":"fff5d5","咖喱块":"a7582e"}
const MELON:={"南瓜":"f18e32","土豆":"e4b26a","蜜橘":"ffa640","柚子":"efe16b","苹果":"e4534e"}
var hidden_dish:=false
var icon_item:=""

func _draw()->void:
	if icon_item!="" and size.x>0. and size.y>0.:
		_ingredient(icon_item,WORK_SIZE*.5,minf(size.x,size.y)/(_zoom()*48.))

func _serving(center:Vector2,scale_factor:float=1.,turn:float=0.)->void:
	_canvas(center,scale_factor,turn)
	if hidden_dish:
		# 保留开锅时的惊喜。盖子不会因为试口味或读写临时步骤掀开。
		_oval(Vector2(0,23),45.,11.,TEAL)
		_oval(Vector2(0,20),45.,10.,"a2dac6")
		_disc(Vector2(0,-29),7.,WOOD)
		_disc(Vector2(0,-31),6.,HONEY)
		_oval(Vector2(0,5),38.,31.,TEAL)
		_oval(Vector2(-3,4),35.,29.,"7abbab")
		_path([-37,1,36,1,41,20,-41,20],"7abbab",1.,true)
		_bar(Vector2(-40,21),Vector2(40,21),TEAL,6.)
		_bar(Vector2(-38,19),Vector2(38,19),"b6e5d4",3.)
		draw_arc(Vector2.ZERO,21.,PI+.26,PI*1.39,13,Color("e7fce6"),5.,true)
		_face(Vector2(6,5),1.6)
	else:
		var result:=Formula.resolve(recipe)
		var dish:String=result.get("dish","")
		if dish==Formula.DARK:_dark(result.mishap,recipe)
		elif not _savory(dish,recipe):_bakery(dish,recipe)
	_canvas()

func _wedge(color:String,inside:String,ready:bool)->void:
	for i in (3 if ready else 1):
		var p:=Vector2(9.*(i-1),5.*(i%2)-2.) if ready else Vector2.ZERO
		var r:=11. if ready else 18.
		_disc(p,r,color)
		_disc(p-Vector2(0,1),r*.8,inside)
		if ready:_oval(p,2.,4.,CREAM,.4)

func _bowl(color:String,liquid:bool,ready:bool)->void:
	_oval(Vector2(0,3),20.,17.,TEAL)
	_oval(Vector2(0,-1),20.,16.,RICE)
	_oval(Vector2(0,-1),17.,13.,"c29570")
	_oval(Vector2.ZERO,16.5,12.,color)
	if liquid:
		draw_arc(Vector2(0,1),10.,3.3,4.6,16,Color("ffffff"),2.8,true)
		if ready:
			for p:Vector2 in [Vector2(7,-4),Vector2(11,1),Vector2(5,5)]:
				_disc(p,2.2,"86bbb2")
				_disc(p,1.2,RICE)
	else:
		for i in 14:
			var p:=Vector2.RIGHT.rotated(i*2.38)*(3.+.93*i)
			p.y*=.62
			_oval(p,2.3,1.2,"bc854e99" if i%3==0 else "ffffffbb",i*1.46)
		if ready:_bar(Vector2(-5,2),Vector2(17,-16),WOOD,4.)

func _ingredient(item:String,p:Vector2,s:float=1.,ready:bool=false)->void:
	_canvas(p,s)
	_oval(Vector2(1,15),17.,5.,CAST_SHADOW)
	if GRAIN.has(item):_bowl(GRAIN[item],false,ready)
	elif DAIRY_INK.has(item):_bowl(DAIRY_INK[item],true,ready)
	elif MELON.has(item):
		if ready:
			var inside:="fff2bf" if item in ["土豆","苹果"] else "ffcf57"
			_wedge(MELON[item],inside,true)
		else:
			_oval(Vector2.ZERO,18.,17.,MELON[item],-.14)
			if item=="南瓜":
				_oval(Vector2.ZERO,12.,17.,"ffba41")
				_oval(Vector2.ZERO,8.,17.,"f59829")
			if item=="土豆":
				for v:Vector2 in [Vector2(-9,4),Vector2(6,-5),Vector2(8,8)]:_disc(v,1.8,WOOD)
			else:
				_bar(Vector2(0,-12),Vector2(-3,-21),BROWN,3.4)
				_oval(Vector2(7,-17),8.,3.8,LEAF,-.42)
			_oval(Vector2(-9,-7),4.3,2.4,"fff4ca99",-.72)
	elif CUBES.has(item):
		for i in (3 if ready else 1):
			var point:=Vector2(-17+i*11.,-10.+(i%2)*8.) if ready else Vector2(-16,-13)
			var d:=Vector2(14.,15.) if ready else Vector2(32.,26.)
			_tile(Rect2(point+Vector2(0,3),d),"be774a",4)
			_tile(Rect2(point,d),CUBES[item],4)
			_bar(point+Vector2(3,4),point+Vector2(d.x-4,4),"fff5c2bb",2.)
			if item=="奶酪":_disc(point+d*.61,d.y*.14,HONEY)
	else:_fresh(item,ready)
	_canvas()

func _fresh(item:String,ready:bool)->void:
	match item:
		"胡萝卜":
			if ready:_flower(Vector2.ZERO,1.53)
			else:
				_path([-17,-6,-11,-13,3,-13,15,16,10,19,-15,3],"d36325",1.,true)
				_path([-15,-7,-6,-14,1,-12,13,16,-14,1],"ff9842",1.,true)
				_bar(Vector2(-10,3),Vector2(-5,0),"f57532",2.)
				_bar(Vector2(3,6),Vector2(7,4),"ffcc7a",2.)
				_leaves(Vector2(-8,-11),.95)
		"玉米":
			if not ready:_oval(Vector2.ZERO,13.,20.,HONEY)
			for i in (7 if ready else 15):
				var p:=Vector2(float(i%3)*9.-9.,floori(i/3.)*7.-14.)
				if ready:p=Vector2.UP.rotated(i*2.4)*(3.+i*2.7)
				_oval(p,4.2,3.4,"ffe679" if i%2==0 else "ffc22b")
			if not ready:_leaves(Vector2(1,19),1.3)
		"香菇","蘑菇":
			if ready:
				for i in 3:_mushroom(Vector2(i*11.-11.,(i%2)*12.-6.),.93)
			else:_mushroom(Vector2(0,-3),1.78)
		"白菜","茶叶":
			for i in 5:
				var angle:=(i-2)*.52
				var direction:=Vector2.UP.rotated(angle)
				var base:=Vector2(0,14) if not ready else -direction*5.
				var end:=base+direction*(17. if ready else 25.)
				_oval(end,(6. if ready else 8.),11.,LEAF if i%2==0 else GREEN,angle)
				_bar(base,end,CREAM if item=="白菜" else "b9dc83",4. if item=="白菜" else 2.)
		"番茄":
			if ready:
				_tomato(Vector2(-8,2),1.28)
				_tomato(Vector2(9,-4),1.25)
			else:
				_disc(Vector2(0,1),18.,RED)
				_leaves(Vector2(0,-9))
				_oval(Vector2(-9,-3),5.,3.,"ffaf91",-.7)
		"草莓":
			if ready:
				_berry(Vector2(-9,0),1.1)
				_berry(Vector2(9,4),1.23)
			else:_berry(Vector2(0,4),1.6)
		"红提":
			for i in 6:
				var p:Vector2=[Vector2(0,12),Vector2(-7,2),Vector2(7,2),Vector2(-12,-8),Vector2(0,-8),Vector2(12,-8)][i]
				_disc(p,7.3,"864959")
				_disc(p,5.8,"ffc3a4" if ready else "b96478")
				_disc(p-Vector2(2,2),1.8,"ffdabd")
			if not ready:_leaves(Vector2(2,-11))
		"意面":
			for i in 8:
				var c:="e8a33b" if i%2==0 else "ffe38b"
				if ready:draw_arc(Vector2(-2+i%4,0),6.+1.65*i,.72*i,.72*i+5.3,26,Color(c),2.4,true)
				else:_bar(Vector2(-17+i*3.,-18),Vector2(-6+i*3.,17),c,3.1)
			if not ready:_bar(Vector2(-13,3),Vector2(11,-3),RED,5.5)
		"麦穗吐司":
			for i in (2 if ready else 1):
				var q:=Vector2(-17+i*19.,-14.+i*4.)
				var d:=Vector2(16. if ready else 34.,29.)
				_tile(Rect2(q,d),CRUST,6)
				_tile(Rect2(q+Vector2(3,2),d-Vector2(6,6)),CREAM,4)
				_oval(q+Vector2(d.x*.5,1),d.x*.46,6.4,TOAST)
		"海苔":
			var strips:=4 if ready else 1
			var w:=36./strips
			for i in strips:
				var p:=Vector2(-18+i*w,-14+(i%2)*3)
				_tile(Rect2(p,Vector2(w-1.,28.)),"2d453b",2)
				_bar(p+Vector2(3,3),p+Vector2(3,23),"59755b",1.8)
		"鸡蛋":
			if ready:_egg(Vector2.ZERO,.78)
			else:
				_oval(Vector2(1,0),14.,19.,"c78852",.3)
				_oval(Vector2(-1,-2),13.,18.,"ffdcad",.3)
				_oval(Vector2(-6,-9),5.,2.6,"fff0cd",-.78)
		"鲜鱼":
			if ready:_wedge("7c959b","ffb186",true)
			else:
				_path([9,0,21,-11,21,10],"578e94",1.,true)
				_oval(Vector2(-3,0),17.,11.,"62959a")
				_oval(Vector2(-4,5),12.,5.3,"cde8de")
				_disc(Vector2(-12,-2),3.,RICE)
				_disc(Vector2(-12,-2),1.9,INK)
				_oval(Vector2(3,-1),5.,3.,TEAL,.51)
		"肉桂":
			if ready:_bowl("cb8151",false,false)
			else:
				for i in 2:
					var p:=Vector2(-17.+12*i,-13)
					_bar(p,p+Vector2(20,26),BROWN,9.)
					_bar(p+Vector2(0,-2),p+Vector2(20,24),"c37749",5.)
					_disc(p,2.3,CRUST)
		"松子","核桃仁":
			for i in (9 if ready else 5):
				var c:=Vector2.RIGHT.rotated(i*2.4)*sqrt(float(i))*6.
				_oval(c,8.,5.2,BROWN,i*.89)
				_oval(c-Vector2(0,1),7.2,4.6,"f7d991" if item=="松子" else "d59159",i*.89)
				if item=="核桃仁":_oval(c,3.4,1.3,CRUST,i*.89)
