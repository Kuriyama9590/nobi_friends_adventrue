extends RefCounted
## 在 life 的 art.paint 后调用。只给空闲模型叠动作，转身和踮脚不写回角色坐标。
const Garden=preload("res://snow_street/patch_garden.gd")
const Parts=preload("res://snow_street/patch_garden_mesh.gd")
const Snow=preload("res://snow_street/snow_friend.gdshader")
var root:Node3D
var plants:Array[MeshInstance3D]=[]
var lids:Array[MeshInstance3D]=[]
var perennials:Array[MeshInstance3D]=[]
var props:={}
var paint:=ShaderMaterial.new()
var glass:=StandardMaterial3D.new()
var parts:=Parts.new(paint,glass)
var _dusk:=-1.
var _date:=-1
var _owner:=-1
var _revision:=-1
var _playing:=false
var _time:=0.
var _previous:=-1.
var _event:={}
var _watching:Array=[]

func _mount(parent:Node3D,label:String,key:String)->MeshInstance3D:
	var m:=parts.instance(key)
	m.name=label
	parent.add_child(m)
	return m

func install(game)->void:
	if is_instance_valid(root):return
	root=Parts.frame(game.surface)
	root.name="PatchGarden"
	game.district.get_node("Garden").add_child(root)
	paint.shader=Snow
	paint.set_shader_parameter("shine",.12)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	# 让透明暖盖在主镜头的景深之后再画，避免只剩边框。
	glass.render_priority=4
	glass.albedo_color=Color("bdecee32")
	for i in Garden.BOXES:
		var width:=Parts.length_scale(i)
		var x:=Parts.center_x(i)
		var plant:=_mount(root,"Crop%d"%i,Parts.state_key(Garden.CROPS[0],Garden.SEED,false))
		plant.position=Vector3(x,.314,Garden.BOX_Z[i])
		plant.scale=Vector3(width,1.,Garden.DEPTH)
		plant.hide()
		plants.append(plant)
		var lid:=_mount(root,"Lid%d"%i,"盖框")
		lid.position=Vector3(x-1.244*width,.383,Garden.BOX_Z[i])
		lid.scale=Vector3(width,1.,Garden.DEPTH)
		_mount(lid,"Glass","玻璃")
		lids.append(lid)
	for i in [Garden.TREE,Garden.TEA]:
		var plant:=_mount(root,Garden.site(i),Parts.state_key(Garden.site(i),Garden.EMPTY,false))
		plant.position=Garden.ROOTS[i-Garden.BOXES]
		perennials.append(plant)

func _use(kind:String,p:Vector3,yaw:=0.)->MeshInstance3D:
	var slot:="采摘" if kind in ["苹果","茶叶","草莓"] else kind
	if not props.has(slot):props[slot]=_mount(root,slot,"道具_"+kind)
	var m:MeshInstance3D=props[slot]
	if m.mesh==null or m.get_meta("kind","")!=kind:
		m.mesh=parts.prop(kind)
		m.set_meta("kind",kind)
	m.transform=Transform3D(Basis(Vector3.UP,yaw),p)
	m.show()
	return m

func _clear()->void:
	for prop in props.values():prop.hide()
	for lid in lids:lid.rotation.z=0.
	_playing=false

func working(sim)->bool:
	return _playing and is_same(_event,sim.days.garden.event) and not _event.is_empty() \
		and sim.selected==_event.people[0] and Garden.near(sim.actor())

## 「量身高」沿用日常镜头。开菜单拍照时仍以举尺动作和实际入镜的物件为准。
func posing(sim)->bool:
	return working(sim) and props.has("尺子") and props["尺子"].is_visible_in_tree()

func portrait_title(sim,framed:int,camera:Camera3D)->String:
	if not posing(sim) or (framed & (1<<Garden.YESBI))==0:return ""
	for key in ["尺子","萝卜"]:
		var item:MeshInstance3D=props[key]
		if not item.is_visible_in_tree() or not camera.is_position_in_frustum(item.to_global(item.get_aabb().get_center())):
			return ""
	return "给大萝卜垫本书" if _event.book else "哪根更高？"

func _water(tip:Vector3,target:Vector3,t:float)->void:
	if not props.has("水滴"):
		# 只为动画分配独立的实例变换，22 滴水共用库中一件水滴模型。
		var spray:=MultiMeshInstance3D.new()
		spray.name="Spray"
		spray.material_override=paint
		spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var drops:=MultiMesh.new()
		drops.transform_format=MultiMesh.TRANSFORM_3D
		drops.mesh=parts.prop("水滴")
		drops.instance_count=22
		spray.multimesh=drops
		root.add_child(spray)
		props["水滴"]=spray
	var stream:MultiMeshInstance3D=props["水滴"]
	stream.show()
	var height:=minf(.45,tip.distance_to(target)*.11)
	for i in stream.multimesh.instance_count:
		var f:=fposmod(t*1.85+i*.137,1.)
		var spread:=Vector3(.085*sin(i*1.7),0,.096*cos(i*3.8))
		var p:=tip.lerp(target+spread,f)+Vector3.UP*4.*height*f*(1.-f)
		stream.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))

func _sync(game,garden:Garden)->void:
	var sim=game.sim
	var date:int=sim.year*10000+sim.month*100+sim.date
	var changed:=_date!=date and _owner==garden.get_instance_id()
	if not changed and _owner==garden.get_instance_id() and _revision==garden.revision:return
	_owner=garden.get_instance_id()
	_revision=garden.revision
	_date=date
	for i in Garden.BOXES:
		var stage:=garden.stage(sim,i)
		var plant:=plants[i]
		plant.visible=stage!=Garden.EMPTY
		if plant.visible:plant.mesh=parts.crop(garden.beds[i].crop,stage,garden.watered(sim,i))
	for i in [Garden.TREE,Garden.TEA]:
		perennials[i-Garden.BOXES].mesh=parts.perennial(i,garden.stage(sim,i),garden.watered(sim,i))
	if changed and game.ui.page==Garden.PLACE:game.ui.rebuild.call_deferred()

func update(game)->void:
	if not is_instance_valid(root):return
	var sim=game.sim
	var garden:Garden=sim.days.garden
	if _playing:_clear()
	if sim.actor().zone not in [0,3]:
		garden.event={}
		return
	if absf(_dusk-game.dusk)>.005:
		_dusk=clampf(game.dusk,0.,1.)
		paint.set_shader_parameter("dusk",_dusk)
		glass.albedo_color=Color("bdecee32").lerp(Color("91bada38"),_dusk)
	_sync(game,garden)
	if garden.event.is_empty():return
	var ev:=garden.event
	if not is_same(ev,_event):
		_event=ev
		_previous=sim.time
		_time=0.
		_watching=ev.people.duplicate()
		if ev.kind=="portrait":
			for i in Garden.nearby(sim):
				if i not in _watching:_watching.append(i)
	if sim.pace>0.:_time+=maxf(0.,sim.time-_previous)/sim.pace
	_previous=sim.time
	var portrait:bool=ev.kind=="portrait" or (ev.kind=="harvest" and ev.crop=="胡萝卜" and Garden.YESBI in ev.people)
	var allowed:bool=sim.selected==ev.people[0] and Garden.near(sim.actor()) and not sim.meeting and sim.story<=0. and sim.days.night.active<0
	if not allowed or _time>(14. if portrait else 2.5) or game.ui.page not in ["",Garden.PLACE] or not game.art.moments.current.is_empty():
		garden.event={}
		return
	for id in ev.people:
		if sim.people[id].zone!=3 or not Garden.Choices.free_to_play(sim.people[id]):
			garden.event={}
			return
	_playing=true
	var t:=_time
	if game.ui.motion_off:t=3. if portrait else 1.25
	if ev.kind!="portrait" and t<2.5:_work(game,ev,t,portrait)
	if portrait and (ev.kind=="portrait" or t>=1.8):
		_measure(game,ev,t if ev.kind=="portrait" else t-1.8)

# 寻路把后门台阶当成缓坡，合影时书本要落在真实的踏面上。只取现有 House 铺装的
# 上沿，石板之间 4 厘米的细缝由脚掌和封面跨过。世界单位为米，不改队伍和行走路线。
const RISERS:=[
	[Rect2(2.878,-2.0255,5.422,2.026),.45],
	[Rect2(4.,-2.521,4.,.521),.30],
	[Rect2(4.,-3.016,4.,.506),.15],
	[Rect2(3.8,-3.61,4.5,.60),.095],
	[Rect2(3.15,-8.7675,1.80,5.135),.088],
	[Rect2(5.15,-8.60,9.70,4.60),.075],
]

static func _top(surface:Rect2)->float:
	for step in RISERS:
		if surface.intersects(step[0]):return step[1]
	return .03

func _stand(game,i:int)->Vector3:
	var foot:Vector3=game.sim.at(i)
	var model:Node3D=game.art.models[i]
	foot.y=_top(Rect2(Vector2(foot.x,foot.z)-Vector2(.105,.08),Vector2(.21,.16)))
	var lift:=foot.y-model.position.y
	model.position.y=foot.y
	game.art.bags[i].position.y+=lift
	game.art.icons[i].position.y+=lift
	if game.sim.selected==i:game.art.ring.position.y+=lift
	return foot

# 按实际印在雪面上的范围落稳。书的厚度以及萝卜尖都从当前 Blender 原件读取。
func _rest(kind:String,at:Vector3,yaw:float,support:=-1.)->float:
	var prop:=_use(kind,at,yaw)
	var bound:=Transform3D(prop.basis,Vector3.ZERO)*prop.get_aabb()
	var patch:=Rect2(at.x+bound.position.x,at.z+bound.position.z,bound.size.x,bound.size.z)
	var floor_y:=support if support>=0. else _top(patch)
	prop.position.y=floor_y-bound.position.y
	return floor_y+bound.size.y

func _work(game,ev:Dictionary,t:float,portrait:bool)->void:
	var sim=game.sim
	var bend:=smoothstep(.05,.52,t)*(1.-smoothstep(1.7,2.45,t))
	var target:Vector3
	if ev.bed<Garden.BOXES:
		target=Vector3(Parts.center_x(ev.bed)+.66*Parts.length_scale(ev.bed),.52,Garden.BOX_Z[ev.bed])
		lids[ev.bed].rotation.z=.39*bend
	else:
		target=Garden.ROOTS[ev.bed-Garden.BOXES]+Vector3(.14,.41,.06)
		if ev.bed==Garden.TREE:target.y=.98 if ev.kind=="harvest" else .51
	var worker:int=ev.people.back() if ev.kind=="water" else ev.people[0]
	var hand:=Vector3.ZERO
	var angle:=0.
	for k in ev.people.size():
		var i:int=ev.people[k]
		if ev.kind=="water" and i!=worker:continue
		if portrait and i==Garden.YESBI and t>=1.8:continue
		var model:Node3D=game.art.models[i]
		var foot:=_stand(game,i)
		var delta:Vector3=target-foot
		var yaw:=atan2(delta.x,delta.z)
		var pull:=sin((t-.1*k)*TAU*1.25)*bend
		model.rotation.y=lerp_angle(sim.people[i].face,yaw,bend)
		model.rotation.x=.24*bend+.13*pull
		var pose:={}
		for side in [-1,1]:
			pose["left_hand" if side<0 else "right_hand"]=Transform3D(Basis.IDENTITY,Vector3(-side*18.*bend,16.*bend-12.*pull,42.*bend))
		model.animate(pose,"beam" if pull<-.1 else "smile",sim.time,false)
		if i==worker:
			angle=yaw
			hand=foot+Vector3.UP*(.48*game.art.RATIO[i]+.05*pull)+delta.normalized()*.31
	if ev.kind=="water":
		hand.y+=.16*bend
		var can:=_use("水壶",hand,angle-PI*.5)
		can.rotate_object_local(Vector3.BACK,-.53*bend)
		if t>.46 and t<1.83:
			var tip:Vector3=can.transform*Vector3(.29,.12,0)
			_water(tip,target-Vector3.UP*.16,t)
	elif ev.kind=="plant" and t<1.65:
		var f:=smoothstep(.17,1.62,t)
		_use("种子",hand.lerp(target-Vector3.UP*.19,f)+Vector3.UP*.49*sin(PI*f))
	elif ev.kind=="harvest" and t>.56 and (not portrait or t<1.8):
		var f:=smoothstep(.61,1.78,t)
		_use("萝卜" if ev.crop=="胡萝卜" else ev.crop,target.lerp(hand,f)+Vector3.UP*.33*sin(PI*f),angle)

func _measure(game,ev:Dictionary,t:float)->void:
	var sim=game.sim
	var model:Node3D=game.art.models[Garden.YESBI]
	var feet:=_stand(game,Garden.YESBI)
	var view:Vector3=game.camera.position-feet
	var yaw:=atan2(view.x,view.z)
	var right:=Basis(Vector3.UP,yaw).x
	# 让开暖箱和同行伙伴。尺子始终落在雪地上，尺上每格相距 4.7 厘米。
	var sign_x:=1.
	var best:=-INF
	for side in [-1.,1.]:
		var q:Vector3=feet+right*.48*side
		var ground:=Vector2(q.x,q.z)
		if not sim.nav.allows(3,ground):continue
		var gap:=2.
		for i in sim.people.size():
			if i!=Garden.YESBI and sim.people[i].zone==3:gap=minf(gap,q.distance_to(sim.at(i)))
		if gap>best:
			best=gap
			sign_x=side
	var base:=feet+right*.48*sign_x
	var cover:=_rest("书",base,yaw) if ev.book else -1.
	_rest("萝卜",base,yaw,cover)
	_rest("尺子",feet+right*.225*sign_x,yaw)
	# 一起拔萝卜的伙伴还在原来的位置，转过来见证这场比赛。离开便还原日常朝向。
	var attention:=1. if game.ui.motion_off else smoothstep(.07,.67,t)
	for i:int in _watching:
		if i==Garden.YESBI:continue
		# 重赛的观众不加入活动名单，走开或开始做别的事时照常离开。
		if i not in ev.people and (sim.people[i].zone!=3 or not Garden.Choices.free_to_play(sim.people[i]) or sim.people[i].p.distance_to(sim.actor().p)>2.85):continue
		var friend:Node3D=game.art.models[i]
		var at:=_stand(game,i)
		var look:=feet.lerp(base,.5)-at
		if look.x*look.x+look.z*look.z<.025:continue
		friend.rotation.y=lerp_angle(friend.rotation.y,atan2(look.x,look.z),attention)
		if attention>=1.:
			var nod:=.074*clampf(1.7-look.length(),.12,1.)
			friend.animate({"head":Transform3D(Basis(Vector3.RIGHT,nod),Vector3.ZERO)},"smile",sim.time,false)
	var toe:=0. if ev.book else smoothstep(.86,1.38,t)
	var pose:={}
	pose.head=Transform3D(Basis(Vector3.BACK,-.097*sign_x*(1.-toe)),Vector3.UP*13.*toe)
	for s in [-1,1]:
		pose["left_foot" if s<0 else "right_foot"]=Transform3D(Basis(Vector3.RIGHT,.74*toe),Vector3.UP*3.*toe)
		pose["left_hand" if s<0 else "right_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,29. if s==sign_x else 9.,17.))
	model.rotation=Vector3(0,yaw,0)
	model.animate(pose,"beam" if toe>.45 else "smile",sim.time,false)
