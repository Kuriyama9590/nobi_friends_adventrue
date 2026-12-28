extends "res://snow_street/kitchen_meals.gd"
## 自由下厨的七张手帐小画。案板、成品、收藏画片与旧手记使用同一组笔触。
## 盘心在原点，边缘留给直径 96 的小碟。颜色和点缀按配料取，翻页时不换样。
const JAM:="b94663"
const BERRY_INK:="643855"
const FOAM:="a8e0d8"

func _bubble(at:Vector2,r:float,tint:String)->void:
	_disc(at,r,"553954")
	_disc(at,r*.84,tint)
	_disc(at-Vector2(.25,.28)*r,r*.27,"fffcea")
	_disc(at+Vector2(.37,.36)*r,r*.12,"fffcf5")

func _blink(at:Vector2,round_mouth:bool,light:=false)->void:
	var ink:=CREAM if light else BERRY_INK
	for side in [-1,1]:
		var x:float=side*9.
		_oval(at+Vector2(x*1.55,4.),3.1,1.8,"ff908d")
		if round_mouth:
			_oval(at+Vector2(x,0),2.,3.5,ink)
			_disc(at+Vector2(x-.3,-1.1),.68,"ffffff" if not light else GOLD)
		else:
			_bar(at+Vector2(x*1.33,-2.6),at+Vector2(x*.72,.4),ink,2.5)
			_bar(at+Vector2(x*.72,.4),at+Vector2(x*1.32,2.8),ink,2.5)
	if round_mouth:
		_oval(at+Vector2(0,5),2.3,3.2,ink)
	else:
		draw_arc(at+Vector2(0,7),3.7,PI+.24,TAU-.24,12,Color(ink),2.,true)

func _fish_foam(foods:Dictionary,lean:float)->void:
	# 尾巴从杯沿冒出来，只把确实下过锅的甜料挂在另一边。
	_oval(Vector2(1,29),26,8,CAST_SHADOW)
	_path([-31,-9,30,-9,22,23,16,30,-16,30,-22,23],BERRY_INK,1.,true)
	_path([-28,-7,27,-7,19,22,14,27,-14,27,-19,22],"ae7cbd",1.,true)
	_oval(Vector2(0,-9),32,11,BERRY_INK)
	_oval(Vector2(0,-10),29.5,8.6,"f6b0d2")
	_path([-20,2,-16,20,-13,23],"d5afdf",2.2)
	for side in [-1,1]:
		var tip:=Vector2(-12,-23)+Vector2(side*8.,-6.+lean*side)
		_oval(tip,7.4,13.1,"2b6970",side*.76)
		_oval(tip,5.6,11.2,"68cfc7",side*.76)
		_bar(tip,Vector2(-12,-19),"c1eddd",1.6)
	_path([-14,-23,-6,-22,-7,-10,-18,-9],"307b80",1.,true)
	_bar(Vector2(-11,-20),Vector2(-12,-11),"61bdb5",4.1)
	for n in 4:_disc(Vector2(-21+n*7,-8-(n%2)*2),4.5,"fff1e3")
	if foods.has("草莓"):_berry(Vector2(16,-18),1.05)
	elif foods.has("浓可可"):
		_path([6,-23,21,-29,27,-15,12,-10],"764032",1.,true)
		_path([10,-22,19,-25,22,-17,14,-14],"aa6042",1.,true)
	else:
		var orange:=foods.has("蜜橘") or foods.has("柚子")
		_disc(Vector2(16,-19),9,GOLD if orange else ("985281" if foods.has("红提") else RED))
		_leaves(Vector2(16,-25),.64)
		_disc(Vector2(12,-20),1.8,CREAM)
	_bubble(Vector2(0,-20),4.3,FOAM)
	_bubble(Vector2(3,-33+lean),6.1,"ef8bc2")
	_bubble(Vector2(-34,3),4.5,"73d6c8")
	_blink(Vector2(1,10),true,true)

func _tug(foods:Dictionary)->void:
	var amber:=foods.has("咖喱块") or foods.has("肉桂")
	var left:="df748f" if not foods.has("浓可可") else "895272"
	var right:="ed984e" if amber else "548878"
	_oval(Vector2(0,20),35,10,CAST_SHADOW)
	for side in [-1,1]:
		var x:float=side*21.
		var color:=left if side<0 else right
		_oval(Vector2(x,2),19,22,BERRY_INK,-side*.32)
		_oval(Vector2(x,1),17,20,color,-side*.32)
		for i in 3:
			_disc(Vector2(x-7+i*7,-15-(i%2)*4),6.,color)
		_oval(Vector2(x+10*side,-8),3.,5.4,"f7d5a4",side*.45)
		_oval(Vector2(x+10*side,7),4.3,2.5,"ffad9d")
		for t in [-1,1]:
			_bar(Vector2(x+side*3,t*3),Vector2(x-side*2,0),CREAM,2.3)
		_disc(Vector2(x-side*6,6),2.9,BERRY_INK)
		_oval(Vector2(x-side*9,12),5.,3.6,CREAM,.35*side)
		_bar(Vector2(x+side*3,20),Vector2(x+side*7,24),BERRY_INK,4.5)
	_bar(Vector2(-14,6),Vector2(14,6),"f9c955",3.6)
	_path([-1,6,-5,15,0,12,5,16,3,6],RED,1.,true)
	_disc(Vector2(1,6),3.8,"fe775e")
	_path([-7,-13,1,-22,-1,-13,7,-18,0,-6,-1,-10],GOLD,1.,true)
	_bar(Vector2(-10,-25),Vector2(-14,-31),JAM,2.7)
	_bar(Vector2(10,-25),Vector2(14,-31),JAM,2.7)

func _sticky(lean:float)->void:
	_oval(Vector2(-3,28),27,7,CAST_SHADOW)
	_oval(Vector2(25,7),15,13,"534463")
	_oval(Vector2(25,7),12.5,10.4,"e79663")
	_oval(Vector2(25,7),7.8,6.,"fffaec")
	_oval(Vector2(-5,16),22,15,"534463")
	_path([-32,-2,23,-2,17,21,-26,21],"534463",1.,true)
	_oval(Vector2(-5,15),20,13.3,"f1b666")
	_path([-29,-2,20,-2,14,20,-24,20],"f1b666",1.,true)
	_oval(Vector2(-5,-2),28,9.8,"534463")
	_oval(Vector2(-5,-3),25.9,7.6,"88bca7")
	# 汤匙已经提了起来，杯里仍牵着三股拉丝。
	_bar(Vector2(0,-19),Vector2(28,-30+lean),"60445b",7.8)
	_bar(Vector2(0,-20),Vector2(28,-31+lean),"dec3a9",4.1)
	for i in 3:
		var x:float=-16.+i*8.
		_bar(Vector2(x+2,-19),Vector2(x-2,-4),"75b79e",5.+i)
		_bar(Vector2(x+1,-19),Vector2(x-2,-4),"c5ecd3",1.6)
	_oval(Vector2(-7,-20),17,8,"534463",-.23)
	_oval(Vector2(-7,-22),15.3,6.8,"91cdb6",-.23)
	_oval(Vector2(-12,-23),5.2,2.4,"d7f1ce",-.35)
	_bar(Vector2(-24,-4),Vector2(-22,7),"74b79d",5.7)
	_bubble(Vector2(-29,-17),4.2,FOAM)
	_bubble(Vector2(-24,-31),5.5,"a9d6bb")
	_blink(Vector2(-5,13),false)

func _cocoa_peak(foods:Dictionary,lean:float)->void:
	_oval(Vector2(0,24),34,10,CAST_SHADOW)
	_oval(Vector2(0,19),36,12,BERRY_INK)
	_oval(Vector2(0,17),34,11,"a86643")
	_path([-33,18,-14,-18,13,-18,33,18,17,24,-16,24],"8b4b39",1.,true)
	_path([-28,16,-13,-17,9,-17,23,17,0,25,-19,22],"b86846",1.,true)
	for i in range(7):
		var x:float=i*5.-15.
		_bar(Vector2(x,-15),Vector2(x*1.26,-10+(i%3)*5),"693643",7.5)
		_disc(Vector2(x,-14),3.1,"884031")
	_oval(Vector2(0,-17),17.7,6.6,BERRY_INK)
	_oval(Vector2(0,-18),14.6,4.5,"ffc46a")
	_oval(Vector2(-2,-19),10.,2.5,"f67b56")
	var dust:="8abc71" if foods.has("白菜") or foods.has("海苔") else "feac63"
	for j in 5:
		var p:=Vector2((j-2)*10,-25-4*(j%2)-9*int(j==2)+lean*.63)
		_bubble(p,3.2+float((j+1)%3)*1.12,dust if j%2 else "ee8771")
	_bar(Vector2(-25,-8),Vector2(-32,-13),GOLD,2.7)
	_bar(Vector2(25,-8),Vector2(32,-13),GOLD,2.7)
	_blink(Vector2(0,10),false,true)

func _crumbs(shape:String)->void:
	_oval(Vector2(0,23),32,8,CAST_SHADOW)
	if shape=="小兔":
		for side in [-1,1]:
			var p:=Vector2(14.*side,-20.)
			_oval(p,8.,17.,BROWN,side*.37)
			_oval(p,6.,15.,"ffbf68",side*.37)
			_oval(p,3.,11.,"eb905b",side*.37)
	elif shape=="星星":
		_path([-17,-14,-9,-34,-1,-17],CRUST,1.,true)
		_path([-15,-15,-9,-30,-3,-15],GOLD,1.,true)
		_path([9,-12,20,-31,27,-11],CRUST,1.,true)
		_path([12,-12,19,-26,25,-12],GOLD,1.,true)
	else:
		for side in [-1,1]:
			_bar(Vector2(side*12,-14),Vector2(side*16,-30),TOAST,11.)
			_bar(Vector2(side*12,-15),Vector2(side*16,-30),CREAM,6.)
			_bar(Vector2(side*8,-24),Vector2(side*22,-26),CREAM,4.)
	# 两块饼干沿同一条裂纹分开，一边各留一只眼睛。
	_path([-3,-22,-21,-18,-32,-6,-31,11,-21,23,-5,24,-12,11,-2,2,-13,-6],BROWN,1.,true)
	_path([-7,-19,-20,-15,-29,-4,-28,9,-19,19,-10,20,-16,10,-6,2,-17,-6],TOAST,1.,true)
	_path([6,-20,20,-19,32,-8,34,8,27,20,7,25,0,12,10,3,0,-5],BROWN,1.,true)
	_path([8,-17,19,-16,29,-6,31,6,24,16,8,21,4,12,14,3,4,-5],"ffbe70",1.,true)
	for side in [-1,1]:
		_oval(Vector2(side*19,1),2.4,4.,BERRY_INK,-.16*side)
		_disc(Vector2(side*19-1,-1),.8,CREAM)
		_oval(Vector2(side*23,7),3.,1.5,JAM)
		_bar(Vector2(side*22,-10),Vector2(side*16,-7),BROWN,2.)
	for p:Vector2 in [Vector2(0,1),Vector2(-6,14),Vector2(0,25),Vector2(-14,32),Vector2(16,30),Vector2(6,37)]:
		_disc(p,2.8,CRUST)
		_disc(p-Vector2(0,1),2.2,GOLD)

func _cold_pan(lean:float)->void:
	_oval(Vector2(0,27),28,8,CAST_SHADOW)
	for side in [-1,1]:
		var x:float=side*33
		_oval(Vector2(x,2),8,7,"284766")
		_oval(Vector2(x,2),5.5,4.2,"7bc8cb")
	_oval(Vector2(0,11),29,20,"284766")
	_path([-31,-3,31,-3,28,17,-28,17],"284766",1.,true)
	_oval(Vector2(0,10),26,18,"79c3cd")
	_path([-28,-3,28,-3,25,16,-25,16],"79c3cd",1.,true)
	_bar(Vector2(-21,7),Vector2(-19,15),"c1ebeb",3.)
	_oval(Vector2(.8,0),32,6,"284766",-.06)
	_oval(Vector2(.8,-2),30,5,"d9effc",-.06)
	_oval(Vector2(7,-11),23,8.7,"38557d",.23)
	_oval(Vector2(7,-13),22,7.5,"8bd2d8",.23)
	_bar(Vector2(-14,-15),Vector2(27,-5),"284766",3.)
	_bar(Vector2(6,-22),Vector2(13,-20),"284766",5.)
	draw_arc(Vector2(-12,-27+lean),6.,PI+.35,TAU+1.1,18,Color(BERRY_INK),3.9,true)
	_bar(Vector2(-9,-22+lean),Vector2(-12,-19+lean),BERRY_INK,3.6)
	_disc(Vector2(-13,-14+lean),2.1,JAM)
	for i in 3:
		var delta:=Vector2(0,6.6).rotated(i*PI/3.)
		_bar(Vector2(-29,-16)-delta,Vector2(-29,-16)+delta,FOAM,2.2)
	_blink(Vector2(1,13),true)

func _odd_swirl(lean:float)->void:
	_oval(Vector2(0,23),21,8,CAST_SHADOW)
	for i in range(4):
		var point:=Vector2(sin(i*2.+lean)*3.,20.-i*10.)
		var width:=12.+i*6.
		_oval(point+Vector2(0,2),width+1.7,10.4,BERRY_INK,-.18)
		_oval(point,width,9.5,"8660a4" if i%2 else "a579b7",-.18)
	_oval(Vector2(1,-16),32,12,BERRY_INK,-.15)
	_oval(Vector2(.5,-17),29,9.3,"ca96ca",-.15)
	_oval(Vector2(1,-18),21,5.7,"86589c",-.15)
	_oval(Vector2(2,-18),13,3.1,"fbd7cd",-.15)
	_oval(Vector2(3,-18),6,1.4,BERRY_INK,-.15)
	_bubble(Vector2(-22,-29),5.2,FOAM)
	_bubble(Vector2(-7,-35+lean),5.9,"b8d282")
	_bubble(Vector2(10,-31),3.3,FOAM)
	_bubble(Vector2(31,8),5.8,"e98baf")
	_bubble(Vector2(-25,20),4.,GOLD)
	_blink(Vector2(-2,3),false,true)

func _dark(kind:String,recipe_plan:Dictionary)->void:
	# 同类的泡泡和勺柄随份量轻轻错开。字典中食材的录入先后不影响画片。
	var total:=0
	for amount:int in recipe_plan.items.values():total+=amount
	var lean:=float((total+2)%5-2)
	match kind:
		"鱼尾泡泡":_fish_foam(recipe_plan.items,lean)
		"味道拔河":_tug(recipe_plan.items)
		"粘勺子":_sticky(lean)
		"可可火山":_cocoa_peak(recipe_plan.items,lean)
		"碎碎饼":_crumbs(recipe_plan.finish)
		"冷锅问号":_cold_pan(lean)
		"迷路漩涡":_odd_swirl(lean)
