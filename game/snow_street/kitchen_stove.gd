extends "res://snow_street/kitchen_hands.gd"
## 合做的第二步。只在松手时记下翻面或盖锅，离开案板可以接着做。
const PAN_AT:=Vector2(163.,70.)
const BLADE_AT:=Vector2(197.,94.)
const GRIP_AT:=Vector2(277.,111.)
const PUSH_AT:=Vector2(310.,76.)
const PUSH_DISTANCE:=28.
const LID_RADIUS:=55.
const LAND_TIME:=.28
const PUFF_TIME:=.86

var _phase:=0
var _elapsed:=PUFF_TIME
var _launch:=0.
var _lid_from:=DEST
var _food_height:=1.

func _stove_key()->String:
	return "stove_flip" if method=="煎炒" else "stove_lid"

func _saved_phase()->int:
	var value:Variant=_state.get(_stove_key(),0)
	return int(value) if value is int and value in [1,2] else 0

func _restore()->void:
	_phase=_saved_phase()
	_sealed=_phase==2
	_elapsed=PUFF_TIME
	set_process(false)
	super._restore()

func _enough()->bool:
	return _phase==2

func _explain()->void:
	if not is_instance_valid(_note):return
	var words:String
	if _enough():words="好啦，装盘吧！"
	elif method=="煎炒":
		if _pointer!=NONE and _pushed():
			words="松手翻面" if _phase==0 else "松手铲起"
		else:
			words="上推锅铲，或点锅翻面　1 / 2" if _phase==0 else "翻好啦！再推一下或点锅铲起　2 / 2"
	elif _pointer!=NONE and _lid_arrived():
		words="松手盖好" if _phase==0 else "松手揭盖"
	elif _phase==0:words="把右边的盖子拖到锅上，或点一下锅盖　1 / 2"
	else:words="冒汽啦！把盖子拖回右边，或点一下掀开　2 / 2"
	if _note.text!=words:_note.text=words

func _pan_hit(p:Vector2)->bool:
	if p.distance_to(PAN_AT)<=60. or p.distance_to(PUSH_AT)<=30.:return true
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,BLADE_AT,GRIP_AT))<=24.

func _down(id:int,p:Vector2)->bool:
	if course!=1 or _pointer!=NONE or _sealed or is_queued_for_deletion():return false
	if not Rect2(Vector2.ZERO,WORK_SIZE).has_point(p):return false
	if method=="煎炒":
		if not _pan_hit(p):return false
	elif method=="蒸煮":
		if p.distance_to(SOURCE)>LID_RADIUS and (_phase!=0 or p.distance_to(DEST)>LID_RADIUS):return false
	else:return false
	# 动画只是反馈。刚盖好就可以揭开，刚翻过就可以铲起。
	_elapsed=PUFF_TIME
	set_process(false)
	_pointer=id
	_start=p
	_previous=p
	_path_length=0.
	_explain()
	queue_redraw()
	return true

func _move(p:Vector2)->void:
	if _pointer==NONE:return
	if not Rect2(Vector2.ZERO,WORK_SIZE).has_point(p):
		_restore()
		return
	_path_length+=p.distance_to(_previous)
	_previous=p
	_explain()
	queue_redraw()

func _pushed()->bool:
	var push:=_start-_previous
	return push.y>=PUSH_DISTANCE and absf(push.x)<=push.y

func _lift_lid()->bool:
	var shift:=_previous-_start
	return _phase==1 and shift.y<=-32. and absf(shift.x)<=48.

func _lid_arrived()->bool:
	if _lift_lid():return true
	var start_at:=DEST if _phase==0 else SOURCE
	var target:=SOURCE if _phase==0 else DEST
	if _start.distance_to(start_at)>LID_RADIUS:return false
	# 抓住盖沿时保持按下的偏移，也容许手指直接对准目标。
	var center:=start_at+(_previous-_start)
	return center.distance_to(target)<=44. or _previous.distance_to(target)<=44.

func _push_ratio()->float:
	return clampf((_start.y-_previous.y)/PUSH_DISTANCE,.0,1.)

func _release(p:Vector2)->void:
	if _pointer==NONE or _sealed:return
	_move(p)
	if _pointer==NONE:return
	var tap:=_path_length<14. and _start.distance_to(p)<8.
	var valid:=tap or (_pushed() if method=="煎炒" else _lid_arrived())
	if not valid or _saved_phase()!=_phase or is_queued_for_deletion() or not _accepted.is_valid():
		_restore()
		return
	if _phase==0:
		if method=="煎炒":_launch=0. if tap else _push_ratio()*.76
		else:_lid_from=DEST if tap else _lid_position()
		_elapsed=0.
		set_process(true)
	_pointer=NONE
	_phase+=1
	_state[_stove_key()]=_phase
	_sealed=_enough()
	_explain()
	queue_redraw()
	if _sealed:_accepted.call()

func _process(delta:float)->void:
	_elapsed=minf(PUFF_TIME,_elapsed+delta)
	if _elapsed>=PUFF_TIME:set_process(false)
	queue_redraw()

func _draw()->void:
	_canvas()
	_cloth()
	if method=="煎炒":_skillet()
	elif method=="蒸煮":_steamer()

func _stove_marks(p:Vector2)->void:
	for i in 2:
		var dot:=p+Vector2(i*23.,0.)
		if i<_phase:_tick(dot)
		else:
			_disc(dot,7.6,TEAL)
			_disc(dot,5.8,CREAM)
			if i==_phase:_disc(dot,3.8,HONEY)

func _stove_arrow(at:Vector2,turn:float,active:bool)->void:
	_canvas(at,1.,turn)
	for i in 2:
		var paint:=CREAM if i==0 else (LEAF if active else TEAL)
		var width:=8. if i==0 else 4.
		_bar(Vector2(0,14),Vector2(0,-14),paint,width)
		_path([-9,-5,0,-14,9,-5],paint,width)
	_canvas()

func _ingredient_saucer()->void:
	var p:=Vector2(51.,39.)
	_plate(p,30.)
	var items:Array=recipe.items.keys()
	var count:=mini(3,items.size())
	for i in count:
		var offset:=Vector2.ZERO
		if count==2:offset=Vector2(-9.+18.*i,-4.+8.*i)
		elif count==3:offset=Vector2.UP.rotated(i*TAU/3.)*11.
		_ingredient(items[i],p+offset,.94 if count==1 else .56,true)

func _frying_pan()->void:
	# 珐琅锅外是一圈浅色包边。留深色锅底，浅色的蛋、米饭和豆腐也看得清。
	var grip:=Vector2(39.,110.)
	var neck:=PAN_AT+Vector2(-49.,15.)
	_bar(grip+Vector2(0,4),neck,BROWN,21.)
	_bar(grip,neck,"d68847",20.)
	_bar(grip+Vector2(-2,-4),neck-Vector2(8,2),"ffce84",4.)
	_disc(grip,4.,BROWN)
	_disc(grip,2.5,"f8ebd3")
	_bar(neck-Vector2(10,-3),neck+Vector2(10,-3),TEAL,22.)
	_disc(PAN_AT+Vector2(1,6),59.,CAST_SHADOW)
	_disc(PAN_AT+Vector2(0,3),59.,"873934")
	_disc(PAN_AT,59.,"c6533c")
	_disc(PAN_AT,56.5,"ffdb96")
	_disc(PAN_AT,54.,"373b41")
	_disc(PAN_AT+Vector2(0,2),50.,"535056")
	_disc(PAN_AT+Vector2(0,3),44.5,"45454a")
	draw_arc(PAN_AT,52.,-2.8,-1.,28,Color("858381"),1.7,true)
	for i in 12:
		var a:=i*TAU/12.+.14
		var p:=PAN_AT+Vector2.RIGHT.rotated(a)*(44.+float(i%3)*1.8)
		_oval(p,1.4,2.5 if i%2 else 1.7,"ffdc878a",a)
		_disc(p-Vector2(.4,.6),.8,CREAM)

func _turner(at:Vector2,angle:float)->void:
	_canvas(at,1.,angle)
	_bar(Vector2(7,2),Vector2(50,2),INK,9.)
	_bar(Vector2(7,0),Vector2(50,0),"b5cac1",7.)
	_bar(Vector2(38,2),Vector2(80,2),BROWN,15.)
	_bar(Vector2(38,0),Vector2(80,0),TEAL,14.)
	_bar(Vector2(40,-3),Vector2(75,-3),MINT,3.)
	_disc(Vector2(80,0),2.5,CREAM)
	_path([-17,-16,8,-13,20,-6,20,8,8,15,-17,18],INK,1.,true)
	_path([-17,-17,8,-14,19,-7,19,6,8,12,-17,15],"aec6c1",1.,true)
	_bar(Vector2(-16,-15),Vector2(-16,13),RICE,2.)
	for i in 3:
		var y:=-8.+7.*i
		_bar(Vector2(-9,y),Vector2(6,y),"587671",3.4)
	_canvas()

# 让同一道菜在翻到侧面时变薄。锅、锅铲和食材盘始终按父类的画布绘制。
func _canvas(at:=Vector2.ZERO,factor:=1.,turn:=0.)->void:
	if _food_height==1. or at==Vector2.ZERO:
		super._canvas(at,factor,turn)
	else:
		draw_set_transform(size*.5+(at-WORK_SIZE*.5)*_zoom(),turn,Vector2(1.,_food_height)*_zoom()*factor)

func _skillet()->void:
	_ingredient_saucer()
	_frying_pan()
	var held:=_pointer!=NONE
	var push:=_push_ratio() if held else 0.
	var t:=minf(1.,_elapsed/LAND_TIME)
	var flip:=lerpf(_launch,1.,t) if _phase>0 else push*.76
	var air:=sin(PI*flip)
	var scoop:=(.16+.84*push if held else 0.) if _phase==1 else 0.
	var lift:=air+scoop
	var at:=PAN_AT+Vector2(7.*air+11.*scoop,2.-21.*lift)
	var angle:=lerpf(-.16,.17,flip)+.26*air
	_oval(PAN_AT+Vector2(2,10),36.-8.*lift,24.-5.*lift,"241a2085")
	var blade:=BLADE_AT+Vector2(-19.*lift,-26.*lift)
	if held:blade+=Vector2(-4,-3)
	_turner(blade,.21-.33*lift)
	_food_height=maxf(.12,absf(cos(PI*flip)))
	_serving(at,.92,angle)
	_food_height=1.
	_canvas()
	if flip>.5:
		# 翻面后锅边滋滋响，按选的口感留下不同深浅的焦香。
		var sear:="a94e27" if finish=="焦边" else "e69940"
		for i in 3:
			var spot:=at+Vector2(-18.+6.*i,6.-i*4.)*_food_height
			_bar(spot,spot+Vector2(4.,3.*_food_height),sear,2.8 if finish=="焦边" else 1.7)
		for i in 5:
			var a:=-2.63+i*.52
			var v:=Vector2.RIGHT.rotated(a)
			_bar(PAN_AT+v*46.,PAN_AT+v*(49.+3.*lift),GOLD,1.9)
	if lift>.05:
		draw_arc(at,43.,-3.1,-2.34,14,Color(CREAM),2.2,true)
		draw_arc(at,47.,-2.98,-2.64,9,Color(HONEY),1.7,true)
	_stove_arrow(PUSH_AT+Vector2(0,-9.*push),0.,held and _pushed())
	_stove_marks(Vector2(294,24))

func _lid_position()->Vector2:
	if _phase==2:return DEST
	if _pointer==NONE:
		if _phase==0:return DEST
		var t:=minf(_elapsed/LAND_TIME,1.)
		return _lid_from.lerp(SOURCE,smoothstep(0.,1.,t))+Vector2(0,-10.*sin(PI*t))
	if _phase==0 and _start.distance_to(SOURCE)<=LID_RADIUS:return DEST+Vector2(-6,-3)
	var shift:=_previous-_start
	var at:=(DEST if _phase==0 else SOURCE)+shift
	# 向上揭盖也能顺势把盖子带到右手边，手指不用离开矮案板。
	if _phase==1 and absf(shift.x)<=48.:
		at.x=maxf(at.x,lerpf(SOURCE.x,DEST.x,smoothstep(5.,40.,-shift.y)))
	if _lid_arrived():at=at.lerp(SOURCE if _phase==0 else DEST,.68)
	return Vector2(clampf(at.x,54.,306.),clampf(at.y-3.,47.,93.))

func _trivet()->void:
	_disc(DEST+Vector2(0,4),55.,CAST_SHADOW)
	_disc(DEST+Vector2(0,2),55.,WOOD)
	_disc(DEST,55.,"eaae62")
	_disc(DEST,51.,"ffe1a3")
	for i in range(-3,4):
		var y:=i*12.
		var half:=sqrt(47.*47.-y*y)
		_bar(DEST+Vector2(-half,y),DEST+Vector2(half,y),"efb771",7.)
		_bar(DEST+Vector2(-half,y-2.),DEST+Vector2(half,y-2.),"fff1c6",1.4)
	for i in 18:
		var a:=TAU*i/18.
		draw_arc(DEST,51.,a,a+.21,5,Color(CREAM),1.9,true)

func _steam_pot()->void:
	_disc(SOURCE+Vector2(0,6),57.,CAST_SHADOW)
	for side in [-1,1]:
		var at:=SOURCE+Vector2(60.*side,0)
		_tile(Rect2(at-Vector2(15,16),Vector2(30,34)),"893935",9)
		_tile(Rect2(at-Vector2(15,17),Vector2(30,32)),"e3694a",9)
		_tile(Rect2(at-Vector2(9,10),Vector2(18,19)),CREAM,5)
	_disc(SOURCE+Vector2(0,3),57.,"973f35")
	_disc(SOURCE,57.,"dc5942")
	_disc(SOURCE,53.,CREAM)
	_disc(SOURCE,50.,"965731")
	_disc(SOURCE+Vector2(0,1),47.5,"f1bd73")
	for i in 24:
		var v:=Vector2.UP.rotated(i*TAU/24.)
		_disc(SOURCE+v*43.,1.85,"b06a3e")
	_disc(SOURCE,39.,CREAM)
	_serving(SOURCE,.87)

func _glass_lid(at:Vector2,fog:float)->void:
	_disc(at+Vector2(1,5),52.,"5337244a")
	_disc(at,51.,"b4e3d29c")
	_rim(at+Vector2(0,1.8),51.,TEAL,5.)
	_rim(at,50.,"91cbb7",4.)
	_rim(at,47.5,"feffef",1.6)
	draw_arc(at,41.,-2.95,-1.82,24,Color("fffef1e6"),4.2,true)
	draw_arc(at,41.,-1.58,-1.32,8,Color(CREAM),3.2,true)
	draw_arc(at,42.,.13,1.16,23,Color("68aa9cec"),2.3,true)
	if fog>0.:
		for i in 9:
			var a:=i*2.4
			var bead:=at+Vector2.RIGHT.rotated(a)*(25.+float(i%3)*6.)+Vector2(0,2.*fog)
			var r:=(1.75+float(i%3)*.68)*fog
			_disc(bead+Vector2(0,.8),r,"539b9e")
			_disc(bead,r,"a9e4df")
			_disc(bead-Vector2(.55,.6),r*.54,RICE)
	_disc(at+Vector2(0,3),16.,"3869658c")
	_disc(at,15.,BROWN)
	_disc(at-Vector2(0,2),14.,TOAST)
	_disc(at-Vector2(0,3),12.5,"ffda89")
	_face(at-Vector2(0,2),1.14)

func _steam_curls(amount:float)->void:
	var motion:=minf(_elapsed/PUFF_TIME,1.)
	for i in 3:
		var steam:=PackedVector2Array()
		var foot:=SOURCE+Vector2(-30.+i*30.,-22.-float(i%2)*5.)
		var height:=(24.+i*3.+7.*amount)*(.7+.3*motion)
		for j in 15:
			var t:=j/14.
			var bend:=sin(t*TAU-motion*TAU+float(i)+amount*2.1)
			steam.append(foot+Vector2((2.+t*2.)*bend,-height*t))
		draw_polyline(steam,Color("547b7180"),5.5,true)
		draw_polyline(steam,Color("fffef1"),3.2,true)

func _steamer()->void:
	_trivet()
	_steam_pot()
	var lid:=_lid_position()
	var held:=_pointer!=NONE
	var aim:=SOURCE if _phase==0 else DEST
	var aligned:=held and _lid_arrived()
	var cover:=clampf(1.-lid.distance_to(SOURCE)/100.,0.,1.)
	var vapour:=1. if _phase>0 else cover
	if held:_rim(aim,58.5,TEAL if aligned else HONEY,2.6)
	_glass_lid(lid,vapour)
	if vapour>.02:_steam_curls(1.-cover)
	if absf(lid.x-184.)>60.:
		_stove_arrow(Vector2(184.,63.),-PI*.5 if _phase==0 else PI*.5,aligned)
	_stove_marks(Vector2(172.,106.))
