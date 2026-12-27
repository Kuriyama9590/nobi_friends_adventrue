extends "res://snow_street/kitchen_mishaps.gd"
## 面包、甜点、饮品和压模点心。装饰过的整只蛋糕仍交给可交互的裱花画布。

func _pancakes(p:Dictionary,potato:bool)->void:
	var colors:=_toast_colors(p.finish)
	for y in [17,5,-7]:
		_oval(Vector2(0,y),35,17,colors[0])
		_oval(Vector2(0,y-4),35,18,colors[2])
		_oval(Vector2(0,y-7),33,16,colors[1])
		_oval(Vector2(0,y-8),29,14,colors[2])
	if potato:
		for i in 8:
			_oval(Vector2.UP.rotated(i*2.4)*Vector2(21,10)+Vector2(0,-8),5,1.6,CRUST,i*.61)
		_leaves(Vector2(4,-11),.86)
	else:
		_oval(Vector2.ZERO,26,11,"cc7230")
		_bar(Vector2(-12,2),Vector2(-14,15),"cc7230",6.5)
		_bar(Vector2(5,6),Vector2(6,23),"cc7230",7.)
		_oval(Vector2(-3,-3),21,9,"e38723")
		_path([-13,-9,4,-16,14,-9,13,-4,-3,3,-14,-4],"f8b434",0.,true)
		_path([-13,-10,4,-17,14,-10,-3,-2],"fff2a2",0.,true)
		if p.items.has("草莓"):_berry(Vector2(-20,-15),.84)

func _sandwich(egg:bool)->void:
	for y in [6,-9]:
		var move:=float(y)
		for layer in 4:
			var paint:String=[CRUST,GREEN,GOLD if egg else RED,TOAST][layer]
			var dy:=move-layer*3.
			_path([-35,dy+12,-30,dy+16,31,dy+16,35,dy+12,6,dy-15,0,dy-15],paint,0.,true)
			if layer==1:
				for i in 6:_oval(Vector2(-26+i*10,dy+15),6,3,GREEN)
		_path([-29,move+3,30,move+3,4,move-20],CREAM,0.,true)
		_oval(Vector2(6,move-7),4,2.5,"efd4a0",-.3)
	if egg:_egg(Vector2(4,-9),.54)
	else:_leaves(Vector2(2,-9),.79)

func _toast(p:Dictionary)->void:
	var colors:=_toast_colors(p.finish)
	for layer in 3:
		var paint:String=[colors[0],colors[1],CREAM][layer]
		var w:=28.-layer*3.
		var h:=29.-layer*3.
		draw_rect(Rect2(-w,-17,w*2.,h+17.),Color(paint))
		_bar(Vector2(-w+3,h),Vector2(w-3,h),paint,6.)
		_bar(Vector2(-w+9,-17),Vector2(w-9,-17),paint,33.-layer*3.)
	if p.items.has("鸡蛋"):_egg(Vector2.ZERO,.94)
	elif p.items.has("草莓"):_berry(Vector2.ZERO,1.55)
	else:
		_face(Vector2(0,3),2.)
		for x in [-1,1]:_oval(Vector2(x*9,-14),3,5,GOLD,-.5*x)

func _bun(p:Dictionary,puff:bool)->void:
	var colors:=_toast_colors(p.finish)
	_oval(Vector2(0,10),37,21,colors[0])
	_oval(Vector2(0,6),36,21,colors[2])
	if puff:
		for i in 6:
			_disc(Vector2(-26+i*10,9),9,RICE)
			_disc(Vector2(-27+i*10,7),7,CREAM)
	_oval(Vector2(0,-5),37,20,colors[1])
	_oval(Vector2(0,-8),35,19,colors[2])
	for x in [-15,0,15]:
		_oval(Vector2(x,-11),3,9,colors[1],.67)
		_oval(Vector2(x-2,-13),2.5,8,CREAM,.67)
	if not puff:_face(Vector2(0,4),1.3)

func _pie()->void:
	_disc(Vector2(0,3),39,CRUST)
	_disc(Vector2.ZERO,38,TOAST)
	_disc(Vector2.ZERO,32,"ca653b")
	for i in 9:
		var p:=Vector2.UP.rotated(i*2.4)*(9.+i*2.)
		_oval(p,11,4,"ffbb53",i*.81)
	for x in [-21,-7,7,21]:
		var h:=sqrt(31.*31.-x*x)
		_bar(Vector2(x,-h),Vector2(x,h),"ffda79",5.)
	for y in [-21,-7,7,21]:
		var w:=sqrt(31.*31.-y*y)
		_bar(Vector2(-w,y),Vector2(w,y),TOAST,5.)
		_bar(Vector2(-w,y-1.),Vector2(w,y-1.),"ffd378",3.)
	for k in 20:_disc(Vector2.UP.rotated(TAU*k/20.)*35.,5,"efaa4e")
	_leaves(Vector2(8,-12),.9)

func _chocolate()->void:
	for p:Vector2 in [Vector2(0,-17),Vector2(16,12),Vector2(-15,14)]:
		_disc(p+Vector2(0,2),20,BROWN)
		_disc(p,19,"c5804e")
		_disc(p-Vector2(0,2),17,"edae68")
		for i in 6:
			var q:=p+Vector2.UP.rotated(i*2.4)*(5.+i*1.7)
			_disc(q,3.3,"61302b")
			_disc(q-Vector2(1,1),1.2,"a36150")

func _swirl()->void:
	_disc(Vector2(0,3),38,"8e472d")
	_disc(Vector2.ZERO,37,"cd7444")
	_disc(Vector2.ZERO,34,"f7ab51")
	for j in 2:
		var path:=PackedVector2Array()
		for i in 100:
			var p:=Vector2.UP.rotated(.156*i)*(1.5+i*.3)
			path.append(p-Vector2(.6,2.)*j)
		draw_polyline(path,Color("ab552c" if j==0 else "ffebbd"),6. if j==0 else 3.7,true)
	_disc(Vector2.ZERO,4,CREAM)

func _cookie_layer(form:String,paint:String,s:float)->void:
	if form=="小兔":
		for x in [-1,1]:
			_bar(Vector2(x*10,-6),Vector2(x*14,-28),paint,19.*s)
		_oval(Vector2(0,11),30.*s,24.*s,paint)
	elif form=="星星":
		var pts:=PackedVector2Array()
		for i in 10:pts.append(Vector2.UP.rotated(i*PI/5.)*(44. if i%2==0 else 23.)*s)
		draw_colored_polygon(pts,Color(paint))
	else:
		for i in 6:
			var dir:=Vector2.UP.rotated(i*PI/3.)
			_bar(Vector2.ZERO,dir*35.,paint,13.*s)
			for turn in [-1,1]:
				_bar(dir*20.,dir*20.+dir.rotated(turn*.96)*14.,paint,9.*s)

func _cutout(form:String)->void:
	_cookie_layer(form,CRUST,1.)
	_cookie_layer(form,"e7a058",.88)
	if form=="小兔":
		for x in [-1,1]:_bar(Vector2(x*12,-15),Vector2(x*14,-27),CREAM,5.)
		_face(Vector2(0,11),1.96)
	elif form=="星星":
		for i in 5:_disc(Vector2.UP.rotated(i*TAU/5.)*28.,2.9,CREAM)
		_face(Vector2(0,1),1.55)
	else:
		for i in 6:
			var dir:=Vector2.UP.rotated(i*PI/3.)
			_bar(Vector2.ZERO,dir*34.,CREAM,3.)
			for turn in [-1,1]:_bar(dir*21.,dir*21.+dir.rotated(turn*.96)*12.,CREAM,2.5)
		_disc(Vector2.ZERO,7,CREAM)
		_disc(Vector2.ZERO,4,RED)

func _pudding()->void:
	_oval(Vector2(0,16),36,17,"a85430")
	_oval(Vector2(0,14),34,15,"d27c32")
	_path([-21,-14,21,-14,26,14,-26,14],"ffcf55",0.,true)
	_oval(Vector2(0,13),26,11,"ffcf55")
	_bar(Vector2(-16,-9),Vector2(-19,10),"ffe8a0",4)
	_oval(Vector2(0,-12),22,11,"ae4c29")
	_oval(Vector2(0,-15),21,10,"cf6c32")
	_bar(Vector2(8,-10),Vector2(8,-3),"ae4c29",4)
	_face(Vector2(0,10),1.4)
	_oval(Vector2(-3,-18),11,7,RICE)
	_berry(Vector2(4,-26),.89)

func _rabbit()->void:
	for k in [-20,10]:
		if in_box:_oval(Vector2(1,k+11),32,13,CAST_SHADOW,-.14)
		_oval(Vector2(0,k+8),32,13,RED,-.14)
		_oval(Vector2(0,k+4),30,12,"fff3c5",-.14)
		for i in [-1,1]:
			_oval(Vector2(-11+i*6,k-6),5,13,"d84943",-.67+i*.23)
			_oval(Vector2(-10+i*6,k-5),2,8,"fc8678",-.67+i*.23)
		_face(Vector2(3,k+4),1.05)

func _fruit(items:Dictionary)->void:
	var i:=0
	for key:String in ["苹果","蜜橘","草莓","红提","柚子","胡萝卜","番茄","白菜","玉米","南瓜","土豆","蘑菇","香菇","奶酪"]:
		if not items.has(key):continue
		for j in 3:
			var p:=Vector2.UP.rotated(i*2.4)*(15.+(i%3)*6.)
			match key:
				"草莓":_berry(p)
				"番茄":_tomato(p)
				"胡萝卜":_flower(p,.85)
				"蘑菇","香菇":_mushroom(p)
				"白菜":_leaves(p)
				"红提":
					_disc(p,9,"8e405e")
					_disc(p-Vector2(2,3),4.5,"c57483")
				_:
					_oval(p,14,8,RED if key=="苹果" else TOAST,i*.55)
					_oval(p-Vector2(1,2),13,7,CREAM if key=="苹果" else GOLD,i*.55)
			i+=1
			if i>=12:break
		if i>=12:break
	_leaves(Vector2.ZERO,.86)

func _glass(items:Dictionary,crumbs:bool)->void:
	_path([-28,-23,28,-23,20,30,14,34,-14,34,-20,30],"6b9f94",0.,true)
	_path([-25,-22,25,-22,17,29,13,31,-13,31,-17,29],"ffe5c6",0.,true)
	for j in 3:
		for i in 4:
			var p:=Vector2((i-1.5)*(12-j*1.4),-10+j*16)
			_disc(p,6.5,("c67846" if crumbs else "f27b57") if (i+j)%2==0 else "ffbf44")
			_disc(p-Vector2(1,2),2.1,"ffeda0")
	_bar(Vector2(-20,-11),Vector2(-16,18),"fff3d5",2.4)
	_oval(Vector2(0,-21),28,10,"81b6a7")
	_oval(Vector2(0,-21),25,8,RICE)
	if items.has("草莓"):_berry(Vector2(9,-27),1.07)
	_oval(Vector2(-6,-24),14,8,RED,-.64)
	_oval(Vector2(-6,-26),13,6,CREAM,-.64)
	_leaves(Vector2(0,-27),.64)

func _daifuku()->void:
	for p:Vector2 in [Vector2(12,-12),Vector2(-10,11)]:
		_oval(p,25,22,"d68b86")
		_oval(p-Vector2(0,2),24,21,"ffd9da")
		_oval(p-Vector2(3,6),19,16,"fff2ed")
		if p.x<0:
			_oval(p,18,15,"9e4852")
			_berry(p,1.23)
		else:_face(p,1.56)

func _drink(p:Dictionary)->void:
	var foods:Dictionary=p.items
	var hot:bool=p.method=="热饮"
	var tea:=foods.has("茶叶")
	var citrus:=foods.has("柚子") or foods.has("蜜橘")
	var color:="eab571" if tea else "fff0cc"
	if foods.has("草莓"):color="ee8b97"
	elif foods.has("浓可可"):color="945444"
	elif citrus or foods.has("苹果"):color="f9bd56"
	elif foods.has("胡萝卜") or foods.has("南瓜"):color="ec8347"
	elif foods.has("白菜"):color="a8cd78"
	elif foods.has("红提"):color="c981a1"
	elif foods.has("番茄"):color="ec6456"
	elif tea and not foods.has("牛奶"):color="c38842"
	if hot:
		draw_arc(Vector2(30,1),12,-2.,2.,24,Color("478878"),8.,true)
		draw_arc(Vector2(30,0),12,-2.,2.,24,Color("8ac9b2"),3.,true)
	else:
		_bar(Vector2(12,-8),Vector2(26,-41),"f46c62",6.)
		for i in 3:_bar(Vector2(20+i*2,-29-i*5),Vector2(22+i*2,-28-i*5),CREAM,1.9)
	_disc(Vector2(-2,1),37,"50927d")
	_disc(Vector2(-2,-1),36,"a6d9be")
	_disc(Vector2(-2,-1),33,RICE)
	_disc(Vector2(-2,-1),30,color)
	draw_arc(Vector2(-2,-1),26,2.6,4.1,24,Color("ffefb5"),2.25,true)
	if hot and not citrus:
		for x in [-1,1]:_oval(Vector2(-2+x*6,-2),8,15,"d6a16e" if color=="fff0cc" else RICE,.66*x)
		_disc(Vector2(0,-19),1.75,RICE)
	elif citrus:
		_disc(Vector2(-11,-6),15,CREAM)
		for i in 6:
			var dir:=Vector2.UP.rotated(TAU*i/6.)
			_oval(Vector2(-11,-6)+dir*8.,5.2,3.4,GOLD,dir.angle())
		_leaves(Vector2(10,6),.93)
	elif foods.has("草莓"):_berry(Vector2(6,-8),1.2)
	elif foods.has("苹果"):
		_oval(Vector2(0,0),16,9,RED,-.7)
		_oval(Vector2(-1,-3),14,8,"ffea9f",-.7)
		_leaves(Vector2(10,-8),.63)
	else:_leaves(Vector2.ZERO,1.1)
	var pieces:int={"细滑":0,"半留果粒":3,"多留果粒":6}.get(p.finish,0)
	for i in int(pieces):
		_disc(Vector2.UP.rotated(i*.8+1.4)*21.,3.2,"d14551" if foods.has("草莓") else "eb9131")
	if foods.has("气泡水"):
		for i in 6:
			draw_arc(Vector2.UP.rotated(i*2.4)*(9.+i*3.),2.4,.2,5.66,11,Color(RICE),1.6,true)

const FILL_INK:={"草莓":"de5563","胡萝卜":"f28e44","苹果":"e7b84b","浓可可":"7a4637","奶油":"fff7d2"}

const CakeArt=preload("res://snow_street/kitchen_cake.gd")

# 饭盒里是切好的一份。保留圆模的弧边、方模的直边和真实夹心，只从这一只蛋糕取装饰。
func _slice_top(p:Dictionary)->void:
	var topping:=""
	var marks:Array=p.get("art",{}).get("marks",[])
	for mark in marks:
		if mark.kind!="小牌" and mark.kind!="奶油花":
			topping=mark.kind
			break
	if topping=="":
		for item in p.decor:
			if item!="奶油":
				topping=item
				break
	var c:=Vector2(-12,-16)
	match topping:
		CakeArt.Recipes.SNOW_SIGN:
			var at:=Vector2(-8,-27)
			_bar(at,Vector2(-8,-2),"a46236",3.)
			_disc(at,19.,"ae693d")
			_disc(at,17.7,"fff0cd")
			_disc(at,16.2,"c3e4e3")
			var sign:Dictionary=marks[CakeArt.sign_index(p)]
			CakeArt.CraftArt._snow_stamp(self,{"points":[at],"size":0,"turn":0,"snow":sign.snow},Color("477773"),true)
		"草莓":_berry(c,1.12)
		"苹果":
			draw_arc(c-Vector2(1,6),13,.2,PI-.2,24,Color(RED),5.,true)
			draw_arc(c-Vector2(1,6),10,.2,PI-.2,24,Color("ffdf91"),5.,true)
			_leaves(c-Vector2(1,5),.61)
		"核桃仁":
			for i in 4:
				var nut:=c+Vector2(4,4).rotated(i*PI*.5)
				_disc(nut,5,"a96d45")
				_disc(nut-Vector2(1,1),3.5,"e0a869")
		"浓可可":
			_path([-23,-22,-8,-28,1,-11,-16,-6],"603425",1.,true)
			_path([-20,-21,-9,-25,-3,-13,-15,-9],"98604a",1.,true)
		_:
			for i in 7:
				var q:=c+Vector2.UP.rotated(TAU*i/7.)*6.
				_disc(q,5.2,"8c493b" if topping=="可可花" else "f1d4aa")
				_disc(q-Vector2(0,1.7),3.9,"c68158" if topping=="可可花" else RICE)
			_disc(c,5.,"f6b57c" if topping=="可可花" else CREAM)

func _cake_slice(p:Dictionary)->void:
	var square:bool=p.mold=="方形"
	var plain:bool=p.filling==""
	var tones:=_toast_colors(p.finish)
	var h:=24. if p.get("bake",{}).get("mix","")=="蛋白打发" else 21.
	var base:=[-37,-24,22,-31,38,0,-21,11] if square else [-37,-8,-36,-17,-31,-26,-22,-33,-12,-36,38,0,-21,11,-32,1]
	# 一层层向上压，前缘两条浅色海绵蛋糕之间露出馅料。
	for layer in [[h+3.,CAST_SHADOW],[h,tones[0]],[h-2.,tones[1]],[h-4.,tones[2]],[0.,tones[0] if plain else "dba577"]]:
		var shape:=PackedVector2Array()
		for n in range(0,base.size(),2):shape.append(Vector2(base[n],base[n+1]+layer[0]))
		draw_colored_polygon(shape,Color(layer[1]))
	var skin:=PackedVector2Array()
	for n in range(0,base.size(),2):skin.append(Vector2(base[n],base[n+1])*.945+Vector2(0,-1))
	draw_colored_polygon(skin,Color(tones[2] if plain else "fff8df"))
	if plain:
		for n in 10:_disc(Vector2(-27.+(n*7)%40,-22.+(n*11)%21),1.25,"e09748")
	else:
		_bar(Vector2(-19,11+h*.41),Vector2(35,1+h*.41),RICE,7.)
		for i in 5:_disc(Vector2(-15+i*11,10+h*.41-i*2.),2.8,FILL_INK[p.filling])
		_slice_top(p)
	_face(Vector2(9,-5),1.33)

func _cake_stamp(filling:String)->void:
	var color:String=FILL_INK.get(filling,"ffe3ac")
	for i in 4:
		var y:=13-i*8
		_oval(Vector2(0,y+2),33,18,CRUST)
		var tone:=color if i==1 else (RICE if i==3 else "ffcd77")
		_oval(Vector2(0,y),33,18,tone)
	for x in [-20,-10,0,10,20]:_disc(Vector2(x,1-abs(x)*.23),6,CREAM)
	if filling=="草莓":_berry(Vector2(3,-20),1.36)
	elif filling=="胡萝卜":
		_flower(Vector2(0,-16),1.07)
		_leaves(Vector2(8,-22),.85)
	else:
		_disc(Vector2(9,-17),7,color)
		_disc(Vector2(-7,-17),8,color)
		_leaves(Vector2(0,-22),.74)

func _bakery(dish:String,p:Dictionary)->void:
	match dish:
		"厚松饼","土豆饼","家常煎饼","烤松糕":_pancakes(p,dish=="土豆饼")
		"鸡蛋三明治","口袋三明治":_sandwich(p.items.has("鸡蛋"))
		"法式吐司","香脆吐司":_toast(p)
		"姜饼","手工小饼干":_cutout(p.finish)
		"牛奶面包","奶油泡芙":_bun(p,dish=="奶油泡芙")
		"苹果派":_pie()
		"巧克力曲奇":_chocolate()
		"肉桂卷":_swirl()
		"奶香布丁":_pudding()
		"草莓大福":_daifuku()
		"苹果兔子":_rabbit()
		"水果杯","蛋糕碎水果杯":_glass(p.items,dish=="蛋糕碎水果杯")
		"缤纷沙拉","暖水果拼盘":_fruit(p.items)
		_:
			if p.method in ["热饮","搅打"]:_drink(p)
			elif p.filling!="":_cake_stamp(p.filling)
			else:_bun(p,false)
