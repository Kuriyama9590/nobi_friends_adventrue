extends Node3D
## 留饭只读投影。按收件人和格位复用节点，不持有跨读档的账本引用。
const Library=preload("res://snow_street/winter_library.gd")
const Ware=preload("res://snow_street/library/tableware.res")
const Food=preload("res://snow_street/library/fair_food.res")
const Late=preload("res://snow_street/kitchen_homecoming.gd")
const Tray=preload("res://snow_street/meal_tray.gd")
const COLORS:=["b8463e","458493","306153","e59833","f47d43"]
const GAPS:=[1.895,.615,PI,-1.895,-.615]
var _colors:={}
var _portions:={}
var _plans:={}
var _table:=0
var _fridge:=0
var _opened:=0
var _counter:=0
var _door_note:Node3D
var _show_key:=-1
var _lifted:Node3D
var _rest:=Transform3D.IDENTITY
var _lid_rest:=Transform3D.IDENTITY
var _lid_closed:=false

# 只有在留饭地点打开实物页才暂时靠近。收起后仍沿用玩家原来的镜头方向和远近。
func focus(sim,place:String)->Vector3:
	if not Late.near(sim,place):return Vector3.INF
	var key:=_pick(sim,place,_show_key if is_instance_valid(_lifted) else -1)
	return _anchor(key)

# 当次点选精确到格。重开此页优先接回已开盖的一份，不能代领同格位的其他留饭。
func _pick(sim,place:String,wanted:int)->int:
	var first:=-1
	for p:Dictionary in sim.days.kitchen.packs:
		if p.get("place","")!=place or p.who!=sim.selected:continue
		var key:int=p.who*3+p.slot
		if wanted>=0 and wanted!=key:continue
		var row:Dictionary=sim.days.kitchen.homecoming._match(p)
		if not row.has("unsealed"):continue
		if wanted>=0 or row.unsealed>0:return key
		if first<0:first=key
	return first

func _anchor(key:int,empty:=false)->Vector3:
	var dish:Node3D=_portions.get(key)
	if not is_instance_valid(dish) or dish.is_visible_in_tree()==empty:return Vector3.INF
	return dish.global_position+Vector3.UP*.085*dish.scale.y

func page_focus(sim,k)->Vector3:
	_put_back()
	_show_key=-1
	var key:int=k.leave.receipt(k)
	if k.screen=="饭盒":
		if key<0:return Vector3.INF
		for p:Dictionary in sim.days.kitchen.packs:
			if not p.has("place") or p.sender!=sim.selected or p.who*3+p.slot!=key:continue
			if not sim.days.kitchen.homecoming._match(p).has("unsealed"):return Vector3.INF
			if p.place=="冰箱" and (_fridge&(1<<key))!=0 and is_instance_valid(_door_note) and _door_note.is_visible_in_tree():
				return _door_note.global_position
			if p.place=="餐桌" and (_table&(1<<key))!=0:return _anchor(key)
			return Vector3.INF
		return Vector3.INF
	if not Late.near(sim,k.screen):return Vector3.INF
	var eaten:bool=k.leave.just_ate(k)
	if eaten:
		# 只有本页刚吃完的格可以为空。开盒记录失效或换人都不应演出用餐结果。
		if key/3!=sim.selected or ((_table|_fridge)&(1<<key))!=0:return Vector3.INF
	else:
		key=_pick(sim,k.screen,key)
	var point:=_anchor(key,eaten)
	if point.is_finite() and not sim.actor().moving and sim.actor().tasks.is_empty() and Late._ready(sim.actor()) and not Late._quiet(sim):
		_show_key=key
	return point

# 原地取景。放好时看清存放处，打开和吃完时把本人及同一格同时留在侧栏外。
func shot(game,point:Vector3)->Array[Vector3]:
	var s=game.sim
	if game.ui.kitchen_menu.screen=="饭盒":
		var close:=Vector3(-1.92,.39,.38) if point.x>15. else Vector3(-.98,1.19,1.27)
		return [point,point+close]
	var face:Vector3=s.at(s.selected)+Vector3.UP*.72*game.art.RATIO[s.selected]
	var center:=point.lerp(face,.49)
	var edge:float=game.ui.panel.get_global_transform_with_canvas().origin.x
	var aspect:float=edge/maxf(1.,game.get_viewport().get_visible_rect().size.y)
	var cold:=point.x>15.
	if _show_key>=0:
		# 主动打开实物页才把这一格捧到面前，原地走过仍能看见它放在哪儿。
		var size:float=game.art.RATIO[s.selected]
		var side:=Vector3(-.48,0.,.88) if cold else Vector3(-.64,0.,.77)
		var close:Vector3=s.at(s.selected)+(Vector3.UP*.57+side*.23)*size
		var space:=clampf(1.37/maxf(.46,aspect),2.30,3.48)*size
		return [close,close+(side+Vector3.UP*.285).normalized()*space]
	var spread:=clampf((point.distance_to(face)+1.18)/(maxf(.50,aspect)*.728),4.65 if cold else 3.10,5.10)
	# 从岛台和灶台之间斜看，不能把摄像机拉到厨房横梁背后。
	var arm:=Vector3(-2.10,1.34,2.92) if cold else Vector3(-2.46,1.64,.84)
	if cold and aspect<.8:arm.x=-1.42
	return [center,center+arm.normalized()*spread]

func look_at_meal(game,point:Vector3)->void:
	var s=game.sim
	if game.ui.kitchen_menu.screen not in Late.PLACES or s.actor().moving or s.actor().busy!="":return
	var actor:Node3D=game.art.models[s.selected]
	if _show_key>=0:
		_show_portion(game,actor)
		return
	var dish:=point-actor.global_position
	if Vector2(dish.x,dish.z).length()<.1:return
	var eye:Vector3=game.camera.global_position-actor.global_position
	# 在实物页暂时侧过身。行走方向仍保存在角色状态里，关页会按正常姿势重绘。
	var front:=atan2(eye.x,eye.z)
	actor.rotation.y=front+clampf(angle_difference(front,atan2(dish.x,dish.z)),-.76,.76)

func _put_back()->void:
	if not is_instance_valid(_lifted):return
	_lifted.transform=_rest
	_lifted.get_node("Lid").transform=_lid_rest
	_lifted.get_node("Lid").visible=_lid_closed
	_lifted=null

# 只移动本格已有的餐具、盖和签，原摆位不留第二份。翻页、收起、换人即归位。
func _show_portion(game,actor:Node3D)->void:
	var s=game.sim
	var i:int=s.selected
	var eye:Vector3=game.camera.global_position-actor.global_position
	actor.rotation.y=atan2(eye.x,eye.z)-.09
	game.art.ring.hide()
	var portion:Node3D=_portions.get(_show_key)
	if not is_instance_valid(portion) or not portion.is_visible_in_tree():
		actor.animate({},"beam",s.time,false)
		return
	var size:float=game.art.RATIO[i]
	var lid:Node3D=portion.get_node("Lid")
	_lifted=portion
	_rest=portion.transform
	_lid_rest=lid.transform
	_lid_closed=lid.visible
	var pose:Dictionary={}
	game.art.supper.pour_pose(pose,.19,i==4)
	if not _lid_closed:
		# 餐食留在一侧，另一只手把盖移开。吃饭仍须再点一次。
		pose.right_hand.origin.x+=31.
		pose.right_hand.origin.y+=16.
		pose.left_hand.origin.x-=12.
	actor.animate(pose,"smile",s.time,false)
	var forward:=actor.global_basis.orthonormalized()
	var left:Vector3=actor.parts.left_hand.global_position
	var right:Vector3=actor.parts.right_hand.global_position
	var grip:=left.lerp(right,.5 if _lid_closed else .12)
	portion.global_position=grip+forward*Vector3(0.,-.065,.125)*size
	portion.global_basis=forward*Basis(Vector3.RIGHT,.135).scaled_local(Vector3.ONE*size)
	if not _lid_closed:
		lid.show()
		lid.global_position=right+forward*Vector3(.025,.033,.135)*size
		lid.global_basis=forward*Basis(Vector3.RIGHT,.93).scaled_local(_lid_rest.basis.get_scale()*size)

func clear_view()->void:
	_put_back()
	_show_key=-1
	hide()
	for node in _portions.values():node.free()
	_portions.clear()
	_plans.clear()
	_table=0
	_fridge=0
	_opened=0
	_counter=0
	if is_instance_valid(_door_note):_door_note.free()
	_door_note=null

func paint(sim,zone:int)->void:
	_put_back()
	if zone!=1:
		hide()
		return
	var kitchen=sim.days.kitchen
	var table:=0
	var fridge:=0
	var opened:=0
	var changed:=false
	for parcel:Dictionary in kitchen.packs:
		if not parcel.has("place"):continue
		var row:Dictionary=kitchen.homecoming._match(parcel)
		if not row.has("unsealed"):continue
		var key:int=parcel.who*3+parcel.slot
		var bit:=1<<key
		match parcel.place:
			"餐桌":table|=bit
			"冰箱":fridge|=bit
			_:continue
		if row.unsealed>0:opened|=bit
		# 同格换菜、读入另一份同编号的账本时，位置和开盖位都可能没变。
		# 只保留留饭格的计划副本，真正摆出新餐具时才解算菜名。
		var plan:=_plan(kitchen.entries,parcel.id)
		if _plans.get(key)!=plan:
			_plans[key]=plan.duplicate(true)
			if _portions.has(key):
				_portions[key].free()
				_portions.erase(key)
			changed=true
	# 冷藏时只在冰箱门上留便签。本人走近后，把自己的三格饭盒放上旁边的空台面。
	# 这里只决定画面，不开盖、不吃饭，也不另记一份归家状态。
	var counter:int=(fridge&(7<<(sim.selected*3))) if fridge!=0 and Late.near(sim,"冰箱") else 0
	visible=(table|fridge)!=0
	if not changed and table==_table and fridge==_fridge and opened==_opened and counter==_counter:return
	_table=table
	_fridge=fridge
	_opened=opened
	_counter=counter
	if fridge!=0 and not is_instance_valid(_door_note):
		_door_note=Library.colored(Food,"胡萝卜便签",_colors)
		add_child(_door_note)
		_door_note.name="DoorNote"
		_door_note.position=Vector3(18.533,1.635,2.922)
		_door_note.scale=Vector3.ONE*.63
		_door_note.rotation=Vector3(.22,-PI*.5,0.)
	if is_instance_valid(_door_note):_door_note.visible=fridge!=0
	for key:int in _portions:
		if ((table|counter)&(1<<key))==0:_portions[key].hide()
	_layout(table,false)
	_layout(counter,true)

func _plan(entries:Array,id:Variant)->Dictionary:
	if not id is int or id<0 or id>=entries.size():return {}
	var entry:Variant=entries[id]
	return entry.plan if entry is Dictionary and entry.get("plan") is Dictionary else {}

func _layout(mask:int,cold:bool)->void:
	if mask==0:return
	var keys:Array[int]=[]
	for key in 15:
		if mask&(1<<key):keys.append(key)
	for i in keys.size():
		var key:=keys[i]
		if not _portions.has(key):_portions[key]=_make(key)
		var portion:Node3D=_portions[key]
		portion.show()
		var open:=(_opened&(1<<key))!=0
		portion.get_node("Lid").visible=not open
		# 点心高过浅碟的盖，杯口也有配料。封着时只显示器皿，开盖才露出内容。
		var saucer:=portion.get_node_or_null("TravelSaucer")
		if saucer:
			saucer.get_node("Pastry").visible=open
			saucer.get_node("Garnish").visible=open
		var mug:=portion.get_node_or_null("TravelMug")
		if mug:
			for part in ["Drink","Pearl1","Pearl2","Pearl3"]:mug.get_node(part).visible=open
		if cold:
			# 台面高 1.577，前沿 z=1.30。避开左边的炉盘和后排罐子。
			portion.scale=Vector3.ONE*.95
			portion.position=Vector3(18.08+.39*[0,-1,1][i],1.578,1.066)
			portion.rotation.y=-.32
		else:
			# 圆桌的五个餐位之间各留一处空隙。多于五格才并排缩放。
			var angle:float=GAPS[i%5]
			if keys.size()>10:angle+=float([0,.235,-.235][floori(i/5.)])
			elif keys.size()>5:angle+=.15 if i>=5 else -.15
			var ratio:=.72 if keys.size()<=5 else (.41 if keys.size()<=10 else .31)
			portion.scale=Vector3.ONE*ratio
			portion.position=Vector3(7.72,.917,6.46)+Vector3(cos(angle),0,sin(angle))*.411
			portion.rotation.y=PI*.5-angle

func _make(key:int)->Node3D:
	var portion:=Node3D.new()
	portion.name="Portion%d"%key
	add_child(portion)
	if not _colors.has("Glaze"):
		var glaze:=StandardMaterial3D.new()
		glaze.cull_mode=BaseMaterial3D.CULL_DISABLED
		glaze.vertex_color_use_as_albedo=true
		glaze.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_colors.Glaze=glaze
	var ceramic:=Library.swatch(_colors,COLORS[floori(key/3.)])
	var plan:Dictionary=_plans[key]
	var dish:String=Late.Recipes.resolve(plan).get("dish","")
	var vessel:Node3D
	var lid_size:=.44
	var lid_y:=.132
	var paper:=Vector3(0,.085,.148)
	if dish!="" and (dish in Tray.DRINKS or plan.method in ["热饮","搅打"]):
		var color:="ee7875" if dish.contains("草莓") else ("ffdfa6" if dish.contains("奶") else "935333")
		vessel=Library.colored(Ware,"随身马克杯",_colors,{"Ceramic":ceramic,"Drink":Library.swatch(_colors,color)})
		# 杯底贴台面，杯柄不越出原盖半径，封盖离沿用的近景锚点不足 .08。
		vessel.scale=Vector3.ONE*.76
		vessel.position.y=.07904
		lid_size=.245
		lid_y=.1615
		paper=Vector3(0,.095,.088)
	elif dish=="" or dish in Tray.SOUPS or plan.method=="煮汤" or dish.contains("汤") or dish.ends_with("粥"):
		# 没有有效条目的边界格沿用旧摆位。自由蒸煮也可能做成汤面或粥。
		vessel=Library.colored(Ware,"随身小汤碗",_colors,{"Ceramic":ceramic})
		vessel.position.y=.063
	else:
		vessel=Library.colored(Ware,"随身点心碟",_colors,{"Ceramic":ceramic,
			"Snack":Library.swatch(_colors,"e59e51"),"Garnish":Library.swatch(_colors,"ed6550")})
		vessel.position.y=.022
		lid_y=.0501
		paper=Vector3(0,.05,.152)
	portion.add_child(vessel)
	var lid:=Library.colored(Ware,"珐琅锅盖",_colors,{"Glaze":_colors.Glaze})
	lid.scale=Vector3.ONE*lid_size
	lid.position.y=lid_y
	portion.add_child(lid)
	var note:=Library.colored(Food,"胡萝卜便签",_colors)
	note.scale=Vector3.ONE*.32
	# 便签原件已有前倾角，靠器皿前沿放正。
	note.position=paper
	note.rotation.x=.22 if vessel.name=="TravelBowl" else .27
	portion.add_child(note)
	return portion
