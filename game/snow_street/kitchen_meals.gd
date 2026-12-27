extends "res://snow_street/kitchen_garnish.gd"
## 食谱页的家常饭菜。菜的手法、食材和火候都来自已解析的那份配方。

func _rice(p:Vector2,s:float,roasted:bool,sea:bool)->void:
	var skin:="cc743a" if roasted else "d9b985"
	var fill:="f8be5e" if roasted else RICE
	for t in 2:
		var c:=skin if t==0 else fill
		var r:float=(15. if t==0 else 12.5)*s
		for j in 9:
			var y:=j*4.
			_bar(p+Vector2(-j*2.8,-20+y)*s,p+Vector2(j*2.8,-20+y)*s,c,r*2.)
	for i in 4:
		_oval(p+Vector2(-12+i*7,-9-(i%2)*6)*s,3*s,1.4*s,"d6853d" if roasted else "eae6d5",-.7+i*.36)
	if sea:
		draw_rect(Rect2(p+Vector2(-10,8)*s,Vector2(20,20)*s),Color("284739"))
		for x in [-6,2]:_bar(p+Vector2(x,10)*s,p+Vector2(x,25)*s,"456548",1.6*s)
	_face(p+Vector2(0,-1)*s,1.2*s)

func _rolls()->void:
	for p:Vector2 in [Vector2(0,-19),Vector2(-17,12),Vector2(17,16)]:
		if in_box:_disc(p+Vector2(1,7),17,CAST_SHADOW)
		_oval(p+Vector2(0,4),17,17,"244337")
		_disc(p,16,"41604b")
		_disc(p,13.5,RICE)
		_disc(p,8.4,"73a05b")
		_bar(p+Vector2(-4,-3),p+Vector2(4,-3),GOLD,7)
		_disc(p+Vector2(-2,3),4,"ef793d")
	_leaves(Vector2(26,-7),.73)

func _fried_rice(items:Dictionary,curry:bool)->void:
	if curry:
		_disc(Vector2.ZERO,39,"ad602f")
		_disc(Vector2(0,-1),36,"d88437")
		for p:Vector2 in [Vector2(21,-16),Vector2(25,6),Vector2(11,22)]:
			draw_rect(Rect2(p-Vector2(6,6),Vector2(12,12)),Color("fcd076"))
	_oval(Vector2(-13,0) if curry else Vector2.ZERO,22 if curry else 39,33,"ca9953")
	_oval(Vector2(-13,-2) if curry else Vector2(0,-3),21 if curry else 38,32,RICE if curry else "f8d071")
	for i in 40:
		var dir:=Vector2.UP.rotated(i*2.4)
		var p:=dir*sqrt(i/40.)*30.-Vector2(0,4)
		if curry:p.x=p.x*.52-13.
		var color:="e7dabb" if curry else (CREAM if i%4 else TOAST)
		_oval(p,3.6,1.8,color,dir.angle())
		if curry:continue
		if items.has("胡萝卜") and i%5==0:_disc(p,3.8,"ec7636")
		if items.has("玉米") and i%4==1:_disc(p,3.4,"ffea49")
		if i%5==2:_oval(p,3.8,2.5,LEAF,1.)
	if items.has("鸡蛋"):_egg(Vector2(-3,0),.76)
	else:_leaves(Vector2(0,-6),.9)

func _fish(butter:bool,roasted:bool,colors:Array)->void:
	_leaves(Vector2(-17,23),1.2)
	_disc(Vector2(11,23),12,"d5982e")
	_disc(Vector2(11,23),10,"fff5ab")
	for j in 6:_bar(Vector2(11,23),Vector2(11,23)+Vector2.UP.rotated(j*PI/3.)*8.6,"ffca4b",2.)
	for s in [-1,1]:
		_oval(Vector2(-34,s*7),6,12,colors[0],-.48*s)
		_oval(Vector2(-34,s*7),4,10,colors[1],-.48*s)
	_oval(Vector2(5,0),33,19,colors[0])
	_oval(Vector2(5,-2),32,17,colors[1])
	_oval(Vector2(4,5),27,8,colors[2],.05)
	_oval(Vector2(26,-4),4.7,5,CREAM)
	_disc(Vector2(27,-4),3,INK)
	_disc(Vector2(28,-5),1,"ffffff")
	draw_arc(Vector2(9,-3),9,-1.,1.,12,Color(CRUST),2.,true)
	for x in [-17,-7,3]:
		_bar(Vector2(x,-10),Vector2(x+7,4),BROWN if roasted else CRUST,3.2)
		_bar(Vector2(x+3,-10),Vector2(x+8,-1),CREAM,1.55)
	if butter:
		draw_rect(Rect2(-12,-16,15,13),Color("db8f38"))
		draw_rect(Rect2(-12,-18,15,12),Color("fff3a4"))
	else:_leaves(Vector2(4,-11),.73)

func _dumplings()->void:
	for i in 5:
		var a:=TAU*i/5.+.3
		var p:=Vector2.UP.rotated(a)*26.
		_oval(p,16,11,"c39161",a)
		_oval(p-Vector2(0,1.6),15,10,CREAM,a)
		for k in range(-2,3):
			var fold:=Vector2(k*4.7,abs(k)*1.2-8.).rotated(a)
			_oval(p+fold,2.7,4.5,"e9c180",a+k*.27)
			_oval(p+fold-Vector2(.8,1),2.1,4.,RICE,a+k*.27)
	_disc(Vector2.ZERO,11,"aa7750")
	_disc(Vector2.ZERO,9,BROWN)
	_leaves(Vector2.ZERO,.52)

func _skewer()->void:
	for x in [-15,15]:
		if in_box:_bar(Vector2(x+1,-19),Vector2(x+1,22),CAST_SHADOW,19.)
		_bar(Vector2(x,-35),Vector2(x,38),"c58448",4)
		_tomato(Vector2(x,-23),1.)
		_oval(Vector2(x,-8),11,4,LEAF,.18)
		_bar(Vector2(x-6,0),Vector2(x+6,0),TOAST,15)
		for y in [-4,2]:
			for i in [-8,-3,2,7]:_disc(Vector2(x+i,y),2.75,"ffdf54")
		_mushroom(Vector2(x,17),1.1)

func _pizza()->void:
	_disc(Vector2(0,2),41,CRUST)
	_disc(Vector2.ZERO,40,TOAST)
	_disc(Vector2.ZERO,35,RED)
	_disc(Vector2.ZERO,32,"ffe183")
	for i in 6:
		var a:=TAU*i/6.+.1
		var dir:=Vector2.UP.rotated(a)
		_bar(Vector2.ZERO,dir*39.,CRUST,1.8)
		_tomato(dir.rotated(.47)*22.,.74)
		_oval(dir.rotated(.55)*10.,4.3,2.5,LEAF,-a)
		_disc(dir.rotated(.22)*28.,2,CREAM)
	_disc(Vector2.ZERO,3,TOAST)

func _pasta(items:Dictionary,broth:bool)->void:
	var red:=items.has("番茄")
	_disc(Vector2.ZERO,39,"c66b3a" if red else "ddaf72")
	_disc(Vector2.ZERO,36,("f4bd66" if broth else CREAM))
	for i in 9:
		var a:=TAU*i/9.
		var p:=Vector2.UP.rotated(a)*15.
		for j in range(2):
			draw_arc(p,16,a-1.1,a+PI*1.37,28,Color("c37b34" if j==0 else "ffdc75"),6. if j==0 else 3.4,true)
	if red:
		_oval(Vector2.ZERO,23,16,"dc5131",-.26)
		_tomato(Vector2(-12,6),.82)
		_tomato(Vector2(13,-5),.78)
	elif items.has("鲜鱼"):_fish(false,false,_toast_colors(""))
	elif items.has("鸡蛋"):_egg(Vector2.ZERO,.72)
	if items.has("蘑菇") or items.has("香菇"):
		_mushroom(Vector2(13,-11),1.1)
		_mushroom(Vector2(-14,10),1.)
	_leaves(Vector2(0,3),.81)

func _eggs(items:Dictionary,whole:bool,rolled:bool)->void:
	if whole:
		_disc(Vector2.ZERO,37,CRUST)
		_disc(Vector2(0,-2),35,"ffc043")
		_disc(Vector2(0,-3),30,"ffde7f")
	else:
		for i in 8:
			var dir:=Vector2.UP.rotated(i*2.4)
			var p:=dir*(12.+i*2.)
			_oval(p,11,9,"d38035",dir.angle())
			_oval(p-Vector2(0,2),10,8,"ffcf58",dir.angle())
	if rolled:
		for y in [-18,0,18]:
			_bar(Vector2(-19,y+2),Vector2(17,y+2),"c77937",20.)
			_bar(Vector2(-19,y),Vector2(17,y),GOLD,18.)
			_bar(Vector2(-19,y-4),Vector2(16,y-4),CREAM,2.)
			_disc(Vector2(17,y),9,"f8e68b")
			_disc(Vector2(17,y),6,"ee9a3c")
			_disc(Vector2(17,y),3,"ffdf60")
	if items.has("番茄"):
		for i in 4:_tomato(Vector2.UP.rotated(i*PI*.5+.2)*24.,.77)
	if items.has("香菇") or items.has("蘑菇"):_mushroom(Vector2(-12,10))
	_leaves(Vector2(6,-2),.84)

func _greens(items:Dictionary,soup:=false)->void:
	if items.has("白菜") or not soup:
		for j in 5:
			var a:=TAU*j/5.
			var p:=Vector2.UP.rotated(a)*24.
			_oval(p,11,14,"82b758" if j%2 else GREEN,a)
			_bar(p*.49,p*1.12,"deed91",3.)
	if items.has("番茄"):
		_tomato(Vector2(-17,-13))
		_tomato(Vector2(21,8),.85)
	if items.has("土豆") or items.has("南瓜"):
		for p:Vector2 in [Vector2(11,15),Vector2(-12,-13),Vector2(10,-14)]:
			_oval(p,11,8,"f29a39" if items.has("南瓜") else "ecd584",-.55)
	if items.has("玉米"):
		for j in 8:
			var p:=Vector2.UP.rotated(j*2.4)*(12.+j*2.3)
			_disc(p,4,"ffd84c")
			_disc(p-Vector2(1,1),1.5,"fff7b0")
	if items.has("胡萝卜"):
		_flower(Vector2(12,-10),.86)
		_flower(Vector2(-20,9),.71)
	if items.has("蘑菇") or items.has("香菇"):
		_mushroom(Vector2(-7,-16))
		_mushroom(Vector2(8,11),.9)
	if items.has("鸡蛋"):_egg(Vector2(10,1),.68)
	if items.has("嫩豆腐"):
		for p:Vector2 in [Vector2(-12,12),Vector2(8,16),Vector2(14,-7)]:
			draw_rect(Rect2(p-Vector2(8,6),Vector2(16,16)),Color("cfa560"))
			draw_rect(Rect2(p-Vector2(8,9),Vector2(16,15)),Color(CREAM))

func _tofu(fried:bool)->void:
	_oval(Vector2(0,0),38,29,"d59550" if fried else "d1e6c7")
	for y in [-18,0,18]:
		for x in [-13,13]:
			draw_rect(Rect2(x-11,y-7,22,19),Color(CRUST if fried else "dbbf85"))
			draw_rect(Rect2(x-11,y-8,22,16),Color("eaa554" if fried else CREAM))
			_bar(Vector2(x-6,y-4),Vector2(x+6,y-4),"ffe89c" if fried else RICE,2.)
			for k in [-1,1]:_oval(Vector2(x+k*3,y+k),3,1.6,LEAF,k*.66)
	_leaves(Vector2(-18,26),.77)

func _hotpot(items:Dictionary,dish:String,finish:String)->void:
	var beige:=items.has("牛奶") or items.has("鲜鱼") or items.has("燕麦")
	var color:="efcd96" if beige else "efb553"
	if items.has("番茄"):color="df7243"
	elif items.has("南瓜") or items.has("胡萝卜"):color="f5953f"
	elif items.has("蘑菇") or items.has("香菇"):color="c89a70"
	elif items.has("白菜") and not beige:color="bcd680"
	elif items.has("嫩豆腐"):color="f0d9a0"
	elif items.has("草莓"):color="ea9589"
	_disc(Vector2.ZERO,42,CRUST)
	_disc(Vector2.ZERO,40,"fff6d5")
	_disc(Vector2.ZERO,37,color)
	draw_arc(Vector2.ZERO,33,PI*.9,PI*1.45,22,Color("ffedb7"),2.4,true)
	if finish=="打细" or dish in ["胡萝卜浓汤","蘑菇浓汤","南瓜汤"]:
		for k in 3:
			draw_arc(Vector2(0,1),9+k*7,.43+k*.73,4.63+k*.73,26,Color(CREAM),2.7,true)
	if finish!="打细":
		if dish in ["蛋花汤","暖锅杂烩粥","燕麦粥","苹果燕麦粥","蒸蛋羹","玉米羹"]:
			for i in 21:
				var p:=Vector2.UP.rotated(i*2.4)*(9.+i*1.04)
				_oval(p,3.6,2.1,CREAM if i%3 else "ffda58",i*.53)
		else:_greens(items,true)
		if items.has("鲜鱼"):
			for x in [-12,12]:
				_oval(Vector2(x,9),10,8,RICE,-.33)
				_oval(Vector2(x,12),10,3,"778071",-.33)
		if items.has("苹果"):
			for x in [-11,7]:
				_oval(Vector2(x,-9),10,6,RED,-.7)
				_oval(Vector2(x-1,-11),9,5,CREAM,-.7)
		if items.has("草莓"):_berry(Vector2(2,-15),.74)
		if dish=="玉米羹":
			for x in [-15,0,15]:_disc(Vector2(x,9),5,"ffda28")
	if dish in ["燕麦粥","苹果燕麦粥","水果甜汤"]:return
	_leaves(Vector2(3,1),.76)
	for p:Vector2 in [Vector2(18,10),Vector2(-11,-14),Vector2(-10,19)]:
		_oval(p,2.7,1.6,LEAF,-.57)

func _savory(dish:String,p:Dictionary)->bool:
	var foods:Dictionary=p.items
	var tone:=_toast_colors(p.finish)
	match dish:
		"煎蛋":
			_leaves(Vector2(17,-11),1.1)
			_egg(Vector2(-4,2),1.41)
			_face(Vector2(-5,2),1.16)
		"厚蛋烧","蔬菜烘蛋","番茄炒蛋","家常炒蛋","香烤蛋盅":
			_eggs(foods,p.method=="烘烤",p.finish=="卷起")
		"蛋包饭":_omelet()
		"咖喱饭","蔬菜炒饭","家常炒饭":_fried_rice(foods,dish=="咖喱饭")
		"三角饭团","烤饭团","一口饭团":_rice(Vector2(0,3),1.,p.method=="烘烤",foods.has("海苔"))
		"海苔卷":_rolls()
		"黄油煎鱼","香煎鲜鱼","烤鲜鱼":_fish(foods.has("黄油"),p.method=="烘烤",tone)
		"番茄意面","蘑菇奶油面","家常汤面":_pasta(foods,dish=="家常汤面")
		"手工饺子":_dumplings()
		"烤蔬菜串":_skewer()
		"小披萨":_pizza()
		"胡萝卜花":
			_leaves(Vector2(19,9))
			_leaves(Vector2(-15,-3))
			_flower(Vector2(1,-19),1.35,in_box)
			_flower(Vector2(-17,12),1.25,in_box)
			_flower(Vector2(15,19),1.32,in_box)
		"清蒸豆腐","香煎豆腐","烤豆腐":_tofu(p.method!="蒸煮")
		"清蒸时蔬","清炒时蔬","田园烤盘","土豆沙拉":_greens(foods)
		"燕麦粥","苹果燕麦粥","蒸蛋羹":_hotpot(foods,dish,p.finish)
		_:
			if p.method=="煮汤":_hotpot(foods,dish,p.finish)
			else:return false
	return true
