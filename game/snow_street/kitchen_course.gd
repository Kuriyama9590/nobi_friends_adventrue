extends "res://snow_street/kitchen_hands.gd"
## 通用做法和自由配菜。每种原料占一个位置，材料用量仍由原配方决定。
const DRINKS:=["热饮","搅打"]
const BROTH:=["煮汤","热饮","搅打"]
var _keys:Array

func _restore()->void:
	_keys=recipe.items.keys()
	super._restore()

func _transfer_step()->bool:
	return course==2 or (course==1 and method=="烘烤")

func _mix()->bool:
	return course==1 and method not in ["烘烤","压模"]

func _enough()->bool:
	if _transfer_step():return placed>0
	if course==0:return bits==(1<<_keys.size())-1
	return super._enough()

func station(i:int)->Vector2:
	if course>0:return super.station(i)
	var n:=_keys.size()
	if n<=4:return Vector2(180.+(i-(n-1)*.5)*77.,68.)
	var first:=ceili(n*.5)
	var row:=i>=first
	var count:=n-first if row else first
	return Vector2(180.+((i-first if row else i)-(count-1)*.5)*76.,94. if row else 41.)

func _hit(p:Vector2)->int:
	if course>0:return super._hit(p)
	for i in _keys.size():
		var v:=(p-station(i)).abs()
		if v.x<36. and v.y<(26. if _keys.size()>4 else 42.):return i
	return -1

func _move(p:Vector2)->void:
	# 连续划过一排食材时，低帧率下也能接住两次采样之间经过的格子。
	if course==0 and _pointer!=NONE:
		var steps:=clampi(ceili(_previous.distance_to(p)/16.),1,40)
		for i in range(1,steps):
			var at:=_hit(_previous.lerp(p,float(i)/steps))
			if at>=0:bits|=1<<at
	super._move(p)

func _explain()->void:
	if not is_instance_valid(_note):return
	if course==0:
		var count:=0
		var first:=""
		for i in _keys.size():
			if bits&(1<<i):count+=1
			elif first=="":first=_keys[i]
		_note.text="准备好啦！" if first=="" else "点一下或划过食材　%s × %d　%d / %d"%[first,recipe.items[first],count,_keys.size()]
	elif course==1:
		match method:
			"烘烤":_note.text="点右边的小烤箱，把烤盘送进去。" if lifted else "把烤盘拖进右边的烤箱，也能分两次点。"
			"压模":super._explain()
			_:
				var stir:String={"拌装":"拌匀","煮汤":"搅汤","热饮":"搅热饮","搅打":"打匀"}[method]
				_note.text="沿边转一圈"+stir+"，也能点四下　%d / 4"%mini(4,int(stirred*4.))
	elif placed>0:
		_note.text="先盖好，开锅再揭晓。确认后才用料。" if hidden_dish else "摆好啦！确认后才用料。"
	elif lifted:_note.text="点右边的亮圈，放下就好。"
	else:
		var where:="倒进杯子" if method in DRINKS else ("舀到碗里" if method=="煮汤" else "装到盘里")
		_note.text="从左拖到右，"+where+"。也能先点左边再点右边。"

func _draw()->void:
	_canvas()
	_cloth()
	if course==0:_prep()
	elif _transfer_step():_transfer()
	elif method=="压模":
		_board()
		_dough_or_fruit()
	else:_blend()

func _prep()->void:
	_board()
	var small:=_keys.size()>4
	var radius:=22.5 if small else 33.
	for i in _keys.size():
		var p:=station(i)
		var name_of_item:String=_keys[i]
		var ready:bool=(bits&(1<<i))!=0
		_disc(p+Vector2(0,2),radius,CAST_SHADOW)
		_disc(p,radius,"d0e9cb" if ready else "fff3d4")
		_rim(p,radius,TEAL if ready else "d99a51",1.6)
		_ingredient(name_of_item,p-Vector2(0,3),.83 if small else 1.24,ready)
		var units:int=recipe.items[name_of_item]
		for j in units:
			var dot:=p+Vector2((j-(units-1)*.5)*5.,radius-3.5)
			_disc(dot,2.5,"fff5d8")
			_disc(dot,1.7,TEAL if ready else WOOD)
		if ready:_tick(p+Vector2(radius*.77,-radius*.56))

func _liquid()->String:
	for item in ["浓可可","茶叶","咖喱块","南瓜","草莓","红提","番茄","蜜橘","柚子","苹果","胡萝卜","牛奶","石磨豆浆","气泡水"]:
		if not recipe.items.has(item):continue
		match item:
			"浓可可":return "986044"
			"茶叶":return "e6ae74" if recipe.items.has("牛奶") else "b3b454"
			"咖喱块":return "bc7031"
			"草莓":return "ffa1ad"
			"红提":return "b96f84"
			"番茄":return "eb7246"
			"苹果","柚子":return "ffcd5b"
			"牛奶","石磨豆浆":return "fae4b1"
			"气泡水":return "aee0d7"
			_:return "f49e40"
	return "ffd783" if method=="煮汤" else "f5d195"

func _pot(p:Vector2,r:float)->void:
	var rim:="bf5041" if method in ["热饮","煮汤"] else TEAL
	_disc(p+Vector2(0,4),r+1.,CAST_SHADOW)
	for side in [-1,1]:
		var handle:=p+Vector2(side*r,0.)
		_tile(Rect2(handle-Vector2(16,12),Vector2(32,24)),rim,9)
		_tile(Rect2(handle-Vector2(10,6),Vector2(20,12)),"ffeecf",6)
	_disc(p,r,rim)
	_disc(p-Vector2(0,1),r-3.,RICE)
	_disc(p,r*.86,BROWN)
	_disc(p+Vector2(0,1),r*.83,_liquid())
	var smooth:=finish in ["细滑","打细"]
	for i in (3 if smooth else 7):
		var a:=i*2.4+spoon_angle*.77
		var c:=p+Vector2.RIGHT.rotated(a)*r*(.2+.45*fmod(i*.73,1.))
		_disc(c,2. if smooth else 3.7,CREAM if i%2==0 else "b45a3355")
	for i in 3:
		var a:=i*2.43+spoon_angle*.77
		draw_arc(p,r*(.28+i*.19),a,a+1.5,24,Color("fff4dcc0"),2.2,true)

func _blend()->void:
	_plate(Vector2(52,68),31.)
	_ingredient(_keys[mini(_keys.size()-1,int(stirred*_keys.size()))],Vector2(52,68),1.05,true)
	if method=="拌装":
		_plate(MIX_AT,58.)
		for i in maxi(4,_keys.size()):
			var angle:=i*2.4+spoon_angle*.8
			var pt:=MIX_AT+Vector2.RIGHT.rotated(angle)*(23.+(i%3)*5.)
			_ingredient(_keys[i%_keys.size()],pt,.57,true)
	else:_pot(MIX_AT,59.)
	var pos:=MIX_AT+Vector2.RIGHT.rotated(spoon_angle)*31.
	if method=="煮汤":_ladle(pos,false)
	else:
		_oval(pos,14.,9.,BROWN,-.53)
		_oval(pos-Vector2(0,1),13.1,8.6,"eda95d",-.53)
		_bar(pos+Vector2(8,-5),pos+Vector2(47,-30),WOOD,7.)
		_bar(pos+Vector2(9,-7),pos+Vector2(46,-31),"ffca87",3.)
	_mix_marks()

func _tray(p:Vector2)->void:
	_tile(Rect2(p-Vector2(56,42),Vector2(112,88)),CAST_SHADOW,14)
	_tile(Rect2(p-Vector2(56,46),Vector2(112,87)),"40595a",14)
	_tile(Rect2(p-Vector2(53,44),Vector2(106,80)),"80948e",12)
	_tile(Rect2(p-Vector2(45,36),Vector2(90,64)),"fff1ce",8)

func _door(p:Vector2)->void:
	_tile(Rect2(p-Vector2(65,53),Vector2(130,116)),"844233",14)
	_tile(Rect2(p-Vector2(65,56),Vector2(130,115)),"de6850",14)
	for x in [-37,37]:
		_disc(p+Vector2(x,-42),9.,BROWN)
		_disc(p+Vector2(x,-43),8.,CREAM)
		_bar(p+Vector2(x,-43),p+Vector2(x+3,-48),TEAL,2.3)
	_tile(Rect2(p-Vector2(16,49),Vector2(32,11)),TEAL,4)
	for x in [-7,0,7]:
		_disc(p+Vector2(x,-43),2.2,GOLD if lifted else LEAF)
	_tile(Rect2(p-Vector2(57,29),Vector2(114,80)),"fee4b1",11)
	_tile(Rect2(p-Vector2(52,23),Vector2(104,69)),"694238",9)
	_tile(Rect2(p-Vector2(47,20),Vector2(94,58)),"9c5031" if lifted else "86543e",7)
	for y in [23,31]:_bar(p+Vector2(-49,y),p+Vector2(49,y),"d5864a",2.)
	for x in [-31,-10,11,32]:
		_bar(p+Vector2(x-4,0),p+Vector2(x+4,0),"ffbc52",2.8)
	_bar(p+Vector2(-39,-23),p+Vector2(39,-23),BROWN,7.)
	_bar(p+Vector2(-39,-25),p+Vector2(39,-25),RICE,5.)

func _empty_source()->void:
	match method:
		"烘烤","压模":_tray(SOURCE)
		"煎炒":
			_bar(SOURCE-Vector2(40,0),SOURCE-Vector2(81,0),TEAL,16.)
			_bar(SOURCE-Vector2(59,0),SOURCE-Vector2(80,0),WOOD,13.)
			_disc(SOURCE,56.,TEAL)
			_disc(SOURCE,52.,"41434b")
			_rim(SOURCE,47.,"655750")
		"蒸煮":
			_disc(SOURCE,56.,WOOD)
			_disc(SOURCE,53.,"ffe6ab")
			_disc(SOURCE,48.,"ad6a38")
			for i in range(-5,6):
				var y:=i*8.
				var span:=sqrt(44.*44.-y*y)
				_bar(SOURCE+Vector2(-span,y),SOURCE+Vector2(span,y),"f6c980",5.)
		_:_plate(SOURCE,54.)

func _transfer()->void:
	var into_oven:=course==1
	var liquid:bool=method in BROTH
	if into_oven:
		_door(DEST)
		_tile(Rect2(SOURCE-Vector2(49,36),Vector2(98,72)),CAST_SHADOW,15)
	else:
		_plate(DEST,54.)
		if liquid:_pot(SOURCE,48.)
		else:_empty_source()
	var p:=cursor if lifted and cursor.is_finite() else SOURCE
	if placed>0:
		_serving(DEST,.95)
		_tick(DEST+Vector2(39,33))
		return
	if into_oven:
		_tray(p)
		var n:=_keys.size()
		for i in n:
			var cols:=mini(n,4)
			var col:=i%cols
			var row:=floori(float(i)/cols)
			var slots:=mini(cols,n-row*cols)
			var offset:=Vector2((col-(slots-1)*.5)*22.,(row-.5)*29. if n>4 else 0.)
			_ingredient(_keys[i],p+offset-Vector2(0,3),.54 if n>3 else .79,true)
	elif liquid:
		_ladle(p,lifted)
		if lifted:_disc(p,7.2,_liquid())
	else:
		var scale_factor:=.72 if method in ["烘烤","压模"] else .89
		_serving(p-Vector2(0,3),scale_factor,-.12 if lifted else 0.)
	var aim:=DEST if lifted else SOURCE
	if into_oven and lifted:
		draw_rect(Rect2(211,47,106,67),Color("ffe768"),false,3.,true)
	else:_rim(aim,60.,"d99439",2.7)
	if not lifted:
		_path([171,68,188,68],TEAL,3.)
		_path([183,62,189,68,183,74],TEAL,3.)
