extends RefCounted
## 整顶帐篷由 Blender 提供。灯、软垫、翻页书都使用原资产和原动作，不改餐椅或共享材质。
const Tent = preload("res://snow_street/home_tent.gd")
const Menu = preload("res://snow_street/home_tent_menu.gd")
const Library = preload("res://snow_street/winter_library.gd")
const Props = preload("res://snow_street/library/eve_props.res")
const Details = preload("res://snow_street/library/room_details.res")
const Book = preload("res://snow_street/bear_book.gd")
const FLOOR := Vector3(Tent.CENTER.x,.52,Tent.CENTER.y)
var root: Node3D
var shelter: Node3D
var pillow: Node3D
var book: Book
var stars: Node3D
var parts: Array[GeometryInstance3D] = []
var curtains := {}
var close := false
var _opening := false
var _zoom := 0.
var _circle_camera:=false
var _solo:=0.
var _detail := 0.
var _fade := 0.
var _owner := 0
var _resume := false

func available() -> bool:
	return is_instance_valid(root) or ResourceLoader.exists(Tent.SCENE,"PackedScene")

func _install(game) -> bool:
	if is_instance_valid(root):return true
	if not available():return false
	var scene:=load(Tent.SCENE) as PackedScene
	if scene==null:return false
	root=Node3D.new()
	root.name="HomeTent"
	game.get_node("Rooms").add_child(root)
	root.position=FLOOR
	shelter=scene.instantiate()
	root.add_child(shelter)
	for id in ["CurtainLeft","CurtainRight"]:
		var cloth:=shelter.find_child(id,true,false) as Node3D
		if cloth!=null:curtains[cloth]=cloth.position.x
	var colors:={}
	stars=Library.colored(Details,"客厅星星灯串",colors)
	root.add_child(stars)
	# 整串等比悬在两片斜顶内沿，保留两端原吊点。
	stars.scale=Vector3.ONE*.268
	stars.position=Vector3(0.,1.836,.24)-Vector3(5.88,3.30,1.18)*stars.scale
	pillow=Library.colored(Props,"零点软枕",colors)
	root.add_child(pillow)
	pillow.rotation.x=-PI*.5
	pillow.scale=Vector3.ONE*.58
	book=Book.new()
	book.bind(root)
	for child in root.find_children("*","GeometryInstance3D",true,false):parts.append(child)
	return true

func _camera(game,dt:float,t:Tent,show:bool) -> void:
	var cam:Camera3D=game.camera
	if game.sim.actor().zone!=1 or game.eve.active or game.snapping or game.tale.visible() or game.sim.story>0.:
		_zoom=0.
		return
	if not show:close=false
	if show:
		_circle_camera=not t.guests.is_empty()
		if _circle_camera:close=false
	var speed:=1. if game.ui.motion_off else dt*2.65 if game.sim.pace>0. else 0.
	_zoom=move_toward(_zoom,1. if show else 0.,speed)
	_detail=move_toward(_detail,1. if close else 0.,speed)
	if _zoom<=0.:return
	# 每帧从正常相机取基线，退镜不写回玩家的转角、缩放、投影和高度设置。
	var normal:=cam.transform
	var old_shift:=cam.h_offset
	var blend:=smoothstep(0.,1.,_zoom)
	var screen:=cam.get_viewport().get_visible_rect().size
	var panel:Control=game.ui.panel
	var rect:Rect2=panel.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,panel.size)
	var edge:=clampf(rect.position.x-10.,screen.x*.24,screen.x)
	var focus:=FLOOR+Vector3(-.67*(1.-_detail),.675-.15*_detail,.94-.43*_detail)
	var span:=lerpf(3.32,1.72,_detail)
	if _circle_camera:
		focus=FLOOR+Vector3(-.22,1.00,.25)
		span=5.4
	var vertical:=maxf(2.51-.91*_detail,span*screen.y/edge)
	var wide:=smoothstep(.62,1.21,edge/screen.y)
	var fov:=lerpf(63.-15.*wide,49.,_detail)
	var tangent:=tan(deg_to_rad(fov*.5))
	var angle:=atan((screen.x-edge)*tangent/screen.y)
	# 从帘口正面看向两只，绕镜头自身转向侧栏，避免横移到椅背后。
	var distance:=maxf(lerpf(3.78,2.35,_detail),vertical*cos(angle)*cos(angle)/(2.*tangent)+.47)
	cam.position=focus+Vector3(.05,.339+.026*_detail,1.).normalized()*distance
	if _circle_camera:
		# 窄横屏优先把五人和双翼一同放进侧栏左侧，限制机位高度在一楼天花下。
		var width:=4.32
		var range_m:=5.85
		focus=FLOOR+Vector3(0.,1.045,.38)
		cam.position=focus+Vector3(0.,.302,1.).normalized()*range_m
		tangent=width*screen.y/edge/(2.*(range_m-.89))
		fov=rad_to_deg(2.*atan(tangent))
	cam.look_at(focus)
	cam.fov=lerpf(cam.fov,fov,blend)
	if cam.projection==Camera3D.PROJECTION_ORTHOGONAL:
		cam.size=lerpf(cam.size,vertical,blend)
		cam.h_offset=lerpf(old_shift,(screen.x-edge)*vertical/(2.*screen.y),blend)
	else:
		if _circle_camera:
			cam.set_frustum(2.*cam.near*tan(deg_to_rad(cam.fov*.5)),Vector2(cam.near*tangent*(screen.x-edge)/screen.y*blend,0.),cam.near,cam.far)
		else:cam.rotate_y(-angle*1.04)
		cam.h_offset=lerpf(old_shift,0.,blend)
	cam.transform=normal.interpolate_with(cam.transform,blend)

func frame(game,dt:float) -> void:
	var t:Tent=game.sim.days.games.tent
	if _owner!=t.get_instance_id():
		_owner=t.get_instance_id()
		_resume=t.active()
		_solo=0.
		_fade=0.
		_opening=false
		_zoom=0.
		_detail=0.
		close=false
	var opened:=Menu.opened(game)
	if not opened:
		t.preview=false
		if _opening:t.leave()
	_opening=opened
	var visible:bool=game.sim.actor().zone==1 and (t.built() or t.preview)
	if visible:visible=_install(game)
	if is_instance_valid(root):root.visible=visible
	if _resume and not t.active():_resume=false
	if _resume and visible and opened:
		_resume=false
		if t.phase not in ["walk","exit"]:
			_zoom=1.
			_solo=float(t.guests.size()==1 and not t.disband)
	_camera(game,dt,t,visible and opened and t.active() and t.phase not in ["walk","exit"])
	if not visible:return
	var alone:=t.guests.size()==1 and t.lead in t.guests and not t.disband
	if t.guests.is_empty():_solo=0.
	elif not t.disband:_solo=move_toward(_solo,1. if alone else 0.,dt*2.6)
	# 预览只让开菜单，不推镜，也不改变玩家的朝向。
	if t.preview and not game.snapping and not game.tale.visible() and not game.eve.active:
		game.camera.h_offset=game._sidebar_shift(FLOOR+Vector3(0,.68,.42),game.camera.h_offset)
	# 普通跟随相机从背面穿过帐篷时只淡出本实例，不改楼层材质。
	var eye:Vector3=game.camera.position
	var target:Vector3=game.sim.at(game.sim.selected)+Vector3.UP*.55
	var obscures:=not t.active() and AABB(FLOOR+Vector3(-1.9,0.,-1.12),Vector3(3.8,2.04,2.36)).intersects_segment(eye,target)!=null
	var amount:=.42 if t.preview else .82 if obscures else 0.
	_fade=amount if game.ui.motion_off or dt==0. else move_toward(_fade,amount,dt*5.)
	for mesh in parts:mesh.transparency=_fade
	for cloth in curtains:
		var sign_x:float=-1. if cloth.name=="CurtainLeft" else 1.
		cloth.position.x=curtains[cloth]+sign_x*.12*t.blend()

func _avoid_title(game) -> void:
	if not is_instance_valid(game) or not Menu.opened(game):return
	# 提示仍由菜单按原时限刷新，读回时让出抽屉标题。
	var notice:Label=game.ui.notice_label
	if _opening and notice.is_visible_in_tree() and notice.get_global_rect().intersects(game.ui.panel.get_global_rect()):
		var left:float=game.ui.panel.get_global_rect().position.x
		if notice.get_global_rect().size.x+16.<left:
			notice.global_position.x=(left-notice.get_global_rect().size.x)*.5

func paint(game) -> void:
	if not is_instance_valid(root) or not root.visible:return
	var t:Tent=game.sim.days.games.tent
	var circle:=not t.guests.is_empty()
	if _opening and game.ui.notice_until>game.sim.time:_avoid_title.call_deferred(game)
	var blend:=t.blend()
	var progress:=smoothstep(0.,Tent.PASS,t.elapsed)
	var push:=progress if t.phase=="push" else 1. if t.cushion else 0.
	pillow.visible=not circle and (t.cushion or t.phase=="push")
	pillow.position=Vector3(-.695,.073,1.56).lerp(Vector3(-.012,.073,.872),push)
	pillow.position.z+=.205*sin(PI*push)
	pillow.position.y+=.111*push
	book.visible=blend>.75 and not t.sleeping
	if circle:book.visible=t.phase in ["rest","turn"] and not t.sleeping
	if blend<=0.:return
	# art.paint 每帧先还原五只。近景只收起非搭档的演出模型，不碰行程或家具。
	if _zoom>0.:
		for id in 5:
			if t.holds(id):continue
			for n in [game.art.models[id],game.art.bags[id],game.art.icons[id],game.art.shadows[id]]:n.hide()
	var beat:float=0. if game.ui.motion_off else sin(game.sim.time*2.4)
	for id in (t.guests if circle else [t.inside,t.outside]):
		if circle:
			blend=t.seat_blend(id)
			if blend==0.:continue
		var model:Node3D=game.art.models[id]
		var original:Vector3=game.sim.at(id)
		var inner:bool=circle or id==t.inside
		var nap:bool=inner and t.sleeping
		var ratio:float=game.art.RATIO[id]
		var reach:=sin(PI*progress) if t.phase=="push" else 0.
		var settle:=smoothstep(.48,1.,blend)
		var pose:={}
		var point:=FLOOR+Vector3(0.,-.01 if nap else .0,.315) if inner else FLOOR+Vector3(-1.04+.035*reach,.015*reach+.01*float(t.sleeping),1.53-.14*reach)
		if inner:point.y+=.097
		var yaw:=-.03 if inner else .62+.11*reach
		if circle:
			point=FLOOR+seat(id).lerp(Vector3(0.,.098,.29),_solo)
			if id==2:point.y+=lerpf(-.01,.011,float(nap))*(1.-_solo)
			yaw=lerpf([-.106,.605,-.62,.689,-.8][id],-.03,_solo)
			if t.phase in ["in","out"] and id>=3 and blend>=1.:
				# 后排进出时前排侧身让出正在使用的通道。
				var mover:int=t.guests[t.seated] if t.phase=="in" else t.leaving
				var pass_by:=sin(PI*t.seat_blend(mover))
				if mover==0:point.x+=(-.37 if id==3 else .34)*pass_by
				elif mover==1 and id==3:point.x+=.415*pass_by
				elif mover==2 and id==4:point.x-=.34*pass_by
		model.position=original.lerp(point,blend)
		if inner and not circle:
			# 双人沿旧档偏左的门前脚点进退，先侧步对正帘口再钻入。
			var stride:=clampf(t.elapsed/Tent.ENTER,0.,1.) if t.phase=="enter" else 1.-clampf(t.elapsed/Tent.ENTER,0.,1.) if t.phase=="exit" else 1.
			model.position.x=lerpf(original.x,point.x,smoothstep(0.,.16,stride))
		if circle:
			model.position.y+=.114*sin(PI*blend)
			# 翼侧软枕之前转入，一只通过时两侧仍有空余。
			if id in [1,2]:model.position.x+=(.235 if id==1 else -.235)*sin(PI*blend)
		var pitch:=.19*sin(PI*blend)+(.018*beat if not nap else .0)
		if nap:pitch-=.13*settle
		elif not inner:pitch+=.13*reach+.095*float(t.sleeping)
		# 高鹿角先转正，再低头经过前檐。脚点和退回轨迹不变。
		var facing:=smoothstep(0.,.34,blend) if inner else blend
		model.rotation=Vector3(pitch,lerp_angle(game.sim.people[id].face,yaw,facing),0.)
		var turn:=sin(PI*progress) if t.phase=="turn" and inner else 0.
		for side in ["left","right"]:
			pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.6*settle),Vector3(0,6.,21.)*settle)
			var hand:=Vector3(0,7.+beat,13.)
			if inner and not nap:hand=Vector3(5.,14.,24.) if side=="left" else Vector3(-5.-8.*turn,14.+11.*turn,24.)
			elif not inner:hand+=Vector3(0.,-5.,18.)*reach
			pose[side+"_hand"]=Transform3D(Basis.IDENTITY,hand*settle)
		var bow:=.29 if nap else .14+.02*beat
		if circle and not nap:bow+=[.15,.145,.09,.145,.08][id]
		var duck:=sin(PI*blend) if inner else 0.
		pose.head=Transform3D(Basis(Vector3.BACK,.096*settle if nap else 0.)*Basis(Vector3.RIGHT,bow*settle+.11*duck),Vector3.DOWN*(settle+7.*duck))
		model.animate(pose,"sleep" if nap and settle>.5 else "smile",game.sim.time,false)
		game.art.bags[id].hide()
		game.art.icons[id].hide()
		game.art.shadows[id].position=Vector3(model.position.x,FLOOR.y+.016,model.position.z)
		if circle and book.visible and _solo<.99:
			if id!=t.inside:continue
			book.scale=Vector3.ONE*1.06
			book.position=Vector3(.03,.146,.856)
			book.rotation.x=.29
			book.display(t.page,(t.page+1)%3 if t.phase=="turn" else -1,progress if t.phase=="turn" else 0.)
		elif inner and book.visible:
			book.scale=Vector3.ONE*ratio
			book.global_position=model.position+Vector3(0.,.177-.021*turn,.506)*ratio
			if pillow.visible:book.position.y=maxf(book.position.y,.212)
			book.rotation.x=.24
			book.display(t.page,(t.page+1)%3 if t.phase=="turn" else -1,progress if t.phase=="turn" else 0.)
			model.parts.left_hand.global_position=book.to_global(Vector3(-.192,.045,.0))
			model.parts.right_hand.global_position=book.to_global(book.thumb if turn>.0 else Vector3(.192,.045,.0))
		elif not inner and reach>0.:
			for side in ["left","right"]:
				var hand:Node3D=model.parts[side+"_hand"]
				var grip:=pillow.global_position+Vector3(-.192,.052,-.066 if side=="left" else .066)
				hand.global_position=hand.global_position.lerp(grip,reach)
	game.art.ring.hide()

func seat(id:int)->Vector3:
	return [Vector3(.049,.262,-.46),Vector3(-1.081,.247,-.22),Vector3(1.136,.253,-.193),
		Vector3(-.595,.099,.67),Vector3(.542,.096,.575)][id]
