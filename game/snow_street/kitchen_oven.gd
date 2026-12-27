extends "res://snow_street/kitchen_hands.gd"
## 亲手烤胚。转旋钮只选火候，竹签只看结果。出炉和补救由原来的厨房账本结算。
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const TEMPERATURES:=[1,0,2]
const KNOB:=Vector2(266.,78.)
const CENTER:=Vector2(156.,66.)
const PICK:=Vector2(257.,78.)
var _heat:=1

func _restore()->void:
	_heat=TEMPERATURES.find(Recipes.HEAT.find(recipe.bake.heat))
	super._restore()

func heat_key()->String:
	return Recipes.HEAT[TEMPERATURES[_heat]]

func _mix()->bool:
	return course==0

func _enough()->bool:
	return (course==0 and stirred>=.999) or (course==2 and placed>0)

func _explain()->void:
	if not is_instance_valid(_note):return
	if course==0:
		if not _enough():
			_note.text="沿碗边转一圈，或轻点四下　%d / 4"%int(stirred*4.)
		elif recipe.bake.mix==Recipes.MIX[2]:_note.text="大泡泡破掉了，放低一点炉温吧。"
		else:_note.text="打好了！挑个模具把面糊倒进去吧。"
	elif course==1:
		_note.text="转动旋钮选火候　·　"+heat_key()
	elif placed>0:
		_note.text="签子上沾了碎屑，留着做水果杯吧。" if Recipes.failed_bake(recipe) else "竹签干干净净，可以出炉啦！"
	else:_note.text="点一下蛋糕中心，或把竹签拖过来。"

func _dial(p:Vector2)->void:
	var delta:=p-KNOB
	if delta.length()<13.:return
	var angle:=Vector2.UP.angle_to(delta)
	_heat=0 if angle<-.55 else (2 if angle>.55 else 1)

func _down(id:int,p:Vector2)->bool:
	if course==0:return super._down(id,p)
	if _pointer!=NONE or _enough():return false
	if course==1:
		if p.distance_to(KNOB)>61.:return false
		_dial(p)
	else:
		if p.distance_to(CENTER)>54. and p.distance_to(PICK)>46.:return false
		cursor=p
	_pointer=id
	_start=p
	_previous=p
	_path_length=0.
	_explain()
	queue_redraw()
	return true

func _move(p:Vector2)->void:
	if course==0:
		super._move(p)
		return
	_path_length+=p.distance_to(_previous)
	_previous=p
	if course==1:_dial(p)
	else:cursor=p
	_explain()
	queue_redraw()

func _release(p:Vector2)->void:
	if course==0:
		super._release(p)
		return
	if not Rect2(Vector2.ZERO,WORK_SIZE).has_point(p):
		_restore()
		return
	_move(p)
	_pointer=NONE
	if course==1:
		if p.distance_to(KNOB)>64.:
			_restore()
			return
		if _path_length<7. and p.distance_to(KNOB)<13.:_heat=(_heat+1)%3
		if heat_key()!=recipe.bake.heat:
			_accepted.call()
			return
	elif p.distance_to(CENTER)<=40.:
		placed=1
		_state.placed=1
	cursor=Vector2.INF
	_explain()
	queue_redraw()

func _draw()->void:
	_canvas()
	_cloth()
	match course:
		0:_whip()
		1:_oven()
		2:_skewer()

func _whip()->void:
	# 先让人看见自己挑的模具。蛋白打发时细泡增多，快速搅打时大泡会散。
	var round_tin:bool=recipe.mold==Recipes.MOLDS[0]
	if round_tin:
		_disc(Vector2(51,73),34.,CAST_SHADOW)
		_disc(Vector2(51,70),34.,"647d78")
		_disc(Vector2(51,68),32.,"b9d3c9")
		_disc(Vector2(51,68),27.,"59756e")
		_disc(Vector2(51,71),25.,"8eafa6")
	else:
		for pair in [[62,11,"647d78"],[58,9,"b9d3c9"],[51,6,"59756e"],[46,5,"8eafa6"]]:
			var edge:=Vector2.ONE*float(pair[0])
			_tile(Rect2(Vector2(51,68)-edge*.5,edge),pair[2],pair[1])
	var white:bool=recipe.bake.mix==Recipes.MIX[1]
	var quick:bool=recipe.bake.mix==Recipes.MIX[2]
	_plate(MIX_AT,59.)
	_disc(MIX_AT,50.,"cd8c40")
	_disc(MIX_AT+Vector2(0,1),48.5,"ffedbf" if white else "ffda83")
	var count:=roundi(18.-16.*stirred) if quick else roundi(4.+stirred*(28. if white else 13.))
	for j in count:
		var r:=2.+fmod(float(j)*.69,3.)
		var point:=MIX_AT+Vector2.RIGHT.rotated(spoon_angle*.5+j*2.43)*(14.+fmod(17.*j,27.))
		_disc(point,r,"e9b555")
		_disc(point-Vector2(.55,.7),r*.87,"fffdf3")
	for j in 3:
		var a:=spoon_angle*.6+j*TAU/3.
		draw_arc(MIX_AT,21.+7.*j,a,a+1.7,20,Color("fffaf0"),3.2,true)
	var at:=MIX_AT+Vector2.RIGHT.rotated(spoon_angle)*27.
	_canvas(at,1.,-.63)
	for shift in [-6.,0.,6.]:
		_oval(Vector2(0,shift),18.,3.9,"6f6653")
		_oval(Vector2(0,shift),16.,2.3,"ffefc2")
	_bar(Vector2(14,0),Vector2(26,0),BROWN,8.)
	_bar(Vector2(23,0),Vector2(62,0),TEAL,13.)
	_bar(Vector2(23,-2),Vector2(55,-2),MINT,3.)
	_disc(Vector2(62,0),2.,CREAM)
	_canvas()
	_mix_marks()

func _oven()->void:
	# 从左到右是低、中、高，食谱数组仍沿用存档中的顺序。
	for x in [46,290]:
		_tile(Rect2(x,116,24,14),INK,5)
	_tile(Rect2(23,9,314,115),"2f5852",20)
	_tile(Rect2(23,6,314,113),TEAL,20)
	_tile(Rect2(26,7,308,106),"8fc2ac",18)
	_tile(Rect2(32,13,173,95),"e9f1da",13)
	_tile(Rect2(37,19,163,84),"4f463f",11)
	_tile(Rect2(42,27,153,70),["896242","a55a32","ba4629"][_heat],9)
	for i in 3:
		var x:=60.+42.*i
		_bar(Vector2(x,35),Vector2(x+31,35),"ffdf83" if i<=_heat else "623f35",4.)
	_bar(Vector2(49,88),Vector2(187,88),"f6cca0",3.6)
	_tile(Rect2(66,63,104,23),"564948",6)
	_tile(Rect2(67,63,102,19),"7e938d",6)
	_bar(Vector2(77,73),Vector2(158,73),"a9b9ac",2.)
	if recipe.mold==Recipes.MOLDS[0]:_oval(Vector2(118,61),51.,14.,"ed9d42")
	else:_tile(Rect2(67,48,103,18),"ed9d42",6)
	_bar(Vector2(81,57),Vector2(142,57),"ffda79",6.)
	_bar(Vector2(63,65),Vector2(173,65),CREAM,3.5)
	_path([65,31,84,31,66,82,47,82],"fffbe323",1.,true)
	_path([89,31,95,31,77,82,71,82],"fffbe32f",1.,true)
	_bar(Vector2(53,22),Vector2(184,22),BROWN,10.)
	_bar(Vector2(53,20),Vector2(184,20),"ffd9a4",8.)
	_bar(Vector2(58,18),Vector2(179,18),"fff6de",2.)
	for i in 3:
		var arm:=Vector2.UP.rotated((i-1)*1.07)
		var dot:=KNOB+arm*46.
		_disc(dot,10.,TEAL)
		_disc(dot,8.2,["b5e0f1","ffd071","ef7860"][i])
		for j in range(i+1):
			var x:=dot.x+(float(j)-i*.5)*3.9
			_bar(Vector2(x,dot.y-2),Vector2(x,dot.y+2),INK,1.65)
		if i==_heat:_rim(dot,11.,CREAM,2.5)
	_disc(KNOB+Vector2(0,2),29.,TEAL)
	_disc(KNOB,28.,"f5ce92")
	_disc(KNOB-Vector2(0,1),25.,CREAM)
	var arrow:=Vector2.UP.rotated((_heat-1)*1.07)
	_bar(KNOB,KNOB+arrow*21.,RED,6.)
	_disc(KNOB,10.,"b86a38")
	_disc(KNOB,7.5,HONEY)

func _skewer()->void:
	_board()
	var failed:=Recipes.failed_bake(recipe)
	_plate(CENTER,54.)
	var edge:=41. if recipe.bake.mix==Recipes.MIX[1] else 38.
	var gold:String=["efb555","e49d45","cb7439"][_heat]
	if recipe.mold==Recipes.MOLDS[0]:
		_disc(CENTER+Vector2(0,4),edge,CRUST)
		_disc(CENTER,edge,gold)
		_rim(CENTER,edge-3.,"ffdd8c",1.7)
	else:
		var d:=Vector2.ONE*(edge-.8)
		_tile(Rect2(CENTER-d+Vector2(0,4),d*2.),CRUST,9)
		_tile(Rect2(CENTER-d,d*2.),gold,9)
		_tile(Rect2(CENTER-d*.89,d*1.78),"ffdd8c",8)
		_tile(Rect2(CENTER-d*.85,d*1.7),gold,7)
	for j in 17:
		var p:=CENTER+Vector2.RIGHT.rotated(j*2.4)*(15.+fmod(j*13.,18.))
		_disc(p,1.+fmod(j*.5,1.),"a3533099" if j%2==0 else "fff6cc99")
	if failed:
		_disc(CENTER,25.,"aa582e")
		_disc(CENTER+Vector2(0,3),22.,"cc7238")
		_path([139,73,149,66,154,71,162,59,170,64],"863d25",2.)
	else:
		draw_arc(CENTER,28.,-2.9,-1.62,20,Color("ffebad"),4.,true)
	if placed>0:
		_disc(CENTER,2.,BROWN)
		_tick(CENTER+Vector2(37,31))
	else:_rim(CENTER,12.,CREAM,2.5)
	var tip:=cursor if cursor!=Vector2.INF else PICK-Vector2(22,-19)
	var end:=tip+Vector2(46,-54)
	_bar(tip+Vector2(1,2),end+Vector2(1,2),CAST_SHADOW,5.)
	_bar(tip,end,WOOD,4.)
	_bar(tip+Vector2(2,-3),end,"ffe4ac",2.)
	_oval(end,8.,11.,TEAL,.65)
	_disc(end-Vector2(0,2),4.,MINT)
	if placed>0 and failed:
		for k in [2,5,9]:_disc(tip+Vector2(k,-k),2.3,HONEY)
