extends "res://snow_street/kitchen_baking.gd"
## 合做页的俯视案板。沿用食谱页的食物笔触，所有位置按同一块案板换算。
const WORK_SIZE:=Vector2(360.,140.)
const TEAL:="326d66"
const MINT:="8cc5ac"
const WOOD:="b07543"
const HONEY:="eda649"
const MIX_AT:=Vector2(171.,68.)
const SOURCE:=Vector2(98.,68.)
const DEST:=Vector2(264.,68.)
const COOKIE_POINTS:=[Vector2(-23,-18),Vector2(21,-17),Vector2(0,21)]

var method:=""
var finish:=""
var recipe:Dictionary
var course:=0
var bits:=0
var stirred:=0.
var placed:=0
var lifted:=false
var cursor:=Vector2.INF
var spoon_angle:=-PI*.5
var _skins:Dictionary={}

func _zoom()->float:
	return maxf(.001,minf(size.x/WORK_SIZE.x,size.y/WORK_SIZE.y))

func _canvas(at:=Vector2.ZERO,factor:=1.,turn:=0.)->void:
	draw_set_transform(size*.5+(at-WORK_SIZE*.5)*_zoom(),turn,Vector2.ONE*_zoom()*factor)

func _tile(rect:Rect2,fill:String,r:int)->void:
	var key:=fill+str(r)
	if not _skins.has(key):
		var bg:=StyleBoxFlat.new()
		bg.set_corner_radius_all(r)
		bg.bg_color=Color(fill)
		_skins[key]=bg
	draw_style_box(_skins[key],rect)

func _rim(pos:Vector2,r:float,color:String,width:=1.8)->void:
	draw_arc(pos,r,0.,TAU,60,Color(color),width,true)

func _cloth()->void:
	_tile(Rect2(2,3,356,134),"ead9bd",16)
	_tile(Rect2(2,1,356,133),"f7edd8",16)
	for i in 26:
		var x:=16.+13.*i
		_bar(Vector2(x,6),Vector2(x,129),"ce794322",4.)
	for i in 10:
		var y:=9.+13.*i
		_bar(Vector2(9,y),Vector2(351,y),"d6804820",4.)

func _board()->void:
	_tile(Rect2(14,14,332,117),CAST_SHADOW,18)
	_tile(Rect2(14,10,332,116),"ad6b3b",18)
	_tile(Rect2(14,7,332,115),"f1bc78",18)
	_tile(Rect2(19,11,322,107),"ffdf9f",15)
	_tile(Rect2(21,13,318,103),"f9cf92",14)
	for i in 6:
		var x:=34.+fmod(197.*i,228.)
		var y:=26.+i*16.
		_bar(Vector2(x,y),Vector2(x+25.,y),"bb774038",2.)
		_bar(Vector2(x+32.,y),Vector2(x+41.,y),"fff1cb77",2.)
	_disc(Vector2(320,30),7.,WOOD)
	_disc(Vector2(320,31),5.3,"f8edda")

func station(i:int)->Vector2:
	return Vector2(127.+i*65.,68.) if method=="煮汤" else Vector2(86.+i*94.,68.)

func _tick(at:Vector2)->void:
	_disc(at,8.8,"fff5d8")
	_disc(at,7.4,TEAL)
	_bar(at+Vector2(-3.7,0),at+Vector2(-.8,3.),RICE,2.1)
	_bar(at+Vector2(-.8,3.),at+Vector2(4.,-2.9),RICE,2.1)

func _carrot()->void:
	# 萝卜段之间的缝隙随玩家落刀才出现。
	for i in 3:
		var tilt:=(i-1)*.62
		var v:=Vector2.LEFT.rotated(tilt)
		_bar(Vector2(86,67),Vector2(65,67)+v*20.,"548147",5.)
		_oval(Vector2(66,67)+v*20.,17.,8.,LEAF if i!=1 else "81a636",tilt)
		_oval(Vector2(62,66)+v*17.,10.,3.7,"acce56",tilt)
	var x:=[78.,127.,192.,257.,311.]
	var half:=[27.,30.,23.,14.,3.]
	for i in 4:
		var cut:bool=i>0 and (bits & (1<<(i-1)))!=0
		var a:float=x[i]+(4.7 if cut else 0.)
		var b:float=x[i+1]
		var ra:float=half[i]
		var rb:float=half[i+1]
		_path([a,70.-ra,b,70.-rb,b,70.+rb,a,70.+ra],"ce5c28",0.,true)
		_path([a,67.-ra,b,67.-rb,b,67.+rb,a,67.+ra],"f8882e",0.,true)
		_path([a,68.-ra*.88,b,68.-rb*.88,b,68.-rb*.27,a,68.-ra*.27],"ffad40",0.,true)
		if i==0:_oval(Vector2(a,67),8.,ra,"f58b30")
		if i==3:_disc(Vector2(b,67),3.2,TOAST)
		if cut:
			_oval(Vector2(a+1.,67),4.4,ra,"ffc55d")
			_oval(Vector2(a+1.3,67),2.9,ra*.56,"f79632")
		_bar(Vector2(a+16.,67.-ra*.89),Vector2(a+17.,67.-ra*.49),"d6652e",2.5)
		_bar(Vector2(b-17.,67.+rb*.88),Vector2(b-18.,67.+rb*.49),"db6b28",2.5)
	for i in 3:
		var p:=station(i)
		if bits & (1<<i):
			_tick(p+Vector2(0,36))
			continue
		_disc(p-Vector2(0,40),7.5,"f9f2dc")
		_disc(p-Vector2(0,40),5.,TEAL)
		for j in 6:_bar(p+Vector2(0,j*10-28),p+Vector2(0,j*10-23),"fff9ea",2.8)
		_path([p.x-5,95,p.x,101,p.x+5,95],TEAL,2.6)

func _dough_or_fruit()->void:
	for i in 3:
		var p:=station(i)
		var done:bool=(bits & (1<<i))!=0
		_oval(p+Vector2(0,6),30,23,CAST_SHADOW)
		if method=="搅打":
			if done:
				for j in 3:
					var q:=p+Vector2(-15+j*15,-5+8*(j%2))
					_oval(q,8.5,17,RED,.24)
					_oval(q,6.,13.,"ff9e91",.24)
					_oval(q,2.,9.,"ffeac7",.24)
			else:_berry(p+Vector2(0,2),2.78)
		elif course==0:
			_oval(p+Vector2(0,3),33. if done else 27.,26.,WOOD)
			_oval(p,33. if done else 27.,25. if done else 27.,"e9a453")
			_oval(p-Vector2(2,4),30. if done else 23.,20.,"ffd280")
			for j in 5:
				_disc(p+Vector2.UP.rotated(2.4*j)*(10.+j*2.),1.5,"dc9140")
		elif done:
			_canvas(p,.75)
			_cutout(finish)
			_canvas()
		else:
			_disc(p,35.,WOOD)
			_disc(p-Vector2(0,2),34.,"ffd18e")
			_canvas(p,.65)
			_cookie_layer(finish,"d69e5a",1.)
			_cookie_layer(finish,"fff2c9",.87)
			_canvas()
		if done:_tick(p+Vector2(0,36))
		else:
			draw_arc(p,37,-2.25,1.,32,Color(TEAL),1.8,true)
			_disc(p+Vector2.UP*37.,4.,TEAL)

func _plate(p:Vector2,r:float)->void:
	_disc(p+Vector2(1.,3.),r,CAST_SHADOW)
	_disc(p+Vector2(0.,1.5),r,"c79b71")
	_disc(p,r,RICE)
	_rim(p,r*.86,MINT,1.9)
	_disc(p,r*.74,"fff1da")

func _liquid_pot(p:Vector2,r:float,twist:float)->void:
	var soup:=method=="煮汤"
	var fluid:="f89a3f" if soup else "ff9eab"
	var enamel:="c6503c" if soup else TEAL
	_disc(p+Vector2(0,4),r,CAST_SHADOW)
	for d in [-1,1]:
		var h:=p+Vector2(d*r,0)
		_tile(Rect2(h-Vector2(17,13),Vector2(34,26)),enamel,9)
		_tile(Rect2(h-Vector2(11,7),Vector2(22,14)),"f8e8c9",5)
	_disc(p+Vector2(0,2.8),r,enamel)
	_disc(p,r,"fff4d6")
	_rim(p,r-1.,enamel,3.5)
	_disc(p,r*.87,"7c4835")
	_disc(p+Vector2(0.,1.),r*.835,fluid)
	var clear:bool=finish in ["打细","细滑"]
	var count:=3 if clear else (9 if finish in ["留块","多留果粒"] else 6)
	for j in count:
		var a:=j*2.4+twist
		var pos:=p+Vector2.RIGHT.rotated(a)*r*(.25+.42*fmod(.77*j,1.))
		if soup:
			_disc(pos,5.4 if not clear else 2.7,"df7028")
			_disc(pos-Vector2(.8,.9),3.9 if not clear else 1.9,"ffc254")
		else:_oval(pos,4.6 if not clear else 2.3,3.,RED,a)
	for i in 3:
		var a:=i*TAU/3.+twist
		draw_arc(p,r*(.38+.16*i),a,a+1.52,22,Color("fff6db"),2.6,true)
	for i in range(5):
		_disc(p+Vector2.UP.rotated(.64*i+twist)*r*.62,1.7,CREAM)

func _ladle(p:Vector2,full:bool)->void:
	var end:=p+Vector2(49.,-24.)
	_bar(p+Vector2(1.,2.),end+Vector2(1.,2.),"814734",10.)
	_bar(p,end,"e6a162",9.)
	_bar(p+Vector2(7,-5),end-Vector2(1.,1.),"ffdb94",2.)
	_disc(end,2.1,BROWN)
	_oval(p+Vector2(1,2),15.,12.,BROWN,-.39)
	_oval(p,15.,12.,"eeae65",-.39)
	_oval(p,11.,8.,"e5812b" if full else "bb722f",-.39)
	if full:_bar(p+Vector2(-5,0),p+Vector2(2,-3),CREAM,2.)

func _mixing()->void:
	_plate(Vector2(53,71),31.)
	if method=="煮汤":
		# 试过伙伴的改法，搅拌时就能看到一起下锅的材料。
		_canvas(Vector2(53,71),.69)
		_greens(recipe.items,true)
		_canvas()
	else:_berry(Vector2(53,75),1.72)
	_liquid_pot(MIX_AT,59.,spoon_angle*.85)
	var pos:=MIX_AT+Vector2.RIGHT.rotated(spoon_angle)*33.
	if method=="煮汤":_ladle(pos,false)
	else:
		_bar(pos,pos+Vector2(39,-23),TEAL,8.)
		for y in [-3,0,3]:
			_oval(pos+Vector2(0,y),14.,2.,"fff5e7",-.47)
	# 弧形进度贴着锅沿走，右侧四颗小点也可依次点亮。
	_mix_marks()

func _mix_marks()->void:
	draw_arc(MIX_AT,63.,-PI*.5,-PI*.5+TAU*maxf(.001,stirred),50,Color(TEAL),3.,true)
	for i in 4:
		var at:=Vector2(287.,32.+i*24.)
		if stirred>=.25*(i+1):_tick(at)
		else:
			_disc(at,7.5,"a9774b")
			_disc(at,5.6,"fff4d2")
			if int(stirred*4.)==i:_disc(at,3.6,HONEY)

func _finish_board()->void:
	var cookie:=method=="压模"
	if cookie:
		_tile(Rect2(29,12,138,114),"4d554f",18)
		_tile(Rect2(31,12,134,108),"80978f",17)
		_tile(Rect2(39,20,118,92),"fff0d3",12)
	else:
		_liquid_pot(SOURCE,48.,0.)
	_plate(DEST,54.)
	if placed>0 and not cookie:
		_canvas(DEST)
		if method=="煮汤":_hotpot(recipe.items,"胡萝卜浓汤",finish)
		else:_drink(recipe)
		_canvas()
	if cookie:
		for i in 3:
			if lifted and i==placed:continue
			_canvas((DEST if i<placed else SOURCE)+COOKIE_POINTS[i],.45)
			_cutout(finish)
			_canvas()
	if placed==(3 if cookie else 1):_tick(DEST+Vector2(39,33))
	else:
		_path([181,68,195,68],TEAL,3.)
		_path([190,63,196,68,190,73],TEAL,3.)
		_rim(DEST if lifted else SOURCE,60.,"df9936",2.8)
		if lifted and cookie:
			_canvas(cursor,.54)
			_cutout(finish)
			_canvas()
		elif method=="煮汤":_ladle(cursor if lifted else SOURCE,lifted)
		elif lifted:
			_oval(cursor+Vector2(0,3),19.,13.,CAST_SHADOW)
			_disc(cursor,20.,RICE)
			_disc(cursor,16.,"ff9eab")
			_berry(cursor,1.18)
