extends SceneTree
## 从正式客厅的五处小物进入平安夜。用 root.push_input 分别投递键鼠和触屏事件。
## 覆盖镜头、遮挡、伙伴招呼与揉摸、拖动、多指、菜单、暂停和返回。
## 使用 tools/build_snow_street.ps1 -Evening。指定 --touch-preview 可单独复测触屏。

const Invite=preload("res://snow_street/eve_invite.gd")
## 五处夹具：四处在地点（沙发/客厅/餐桌/圣诞树），零点壁炉袜只靠实物距离。
const SPOTS:=[{"id":"scarf","place":"沙发","p":Vector2(2.84,4.6)},
	{"id":"book","place":"客厅","p":Vector2(5.6,5.2)},
	{"id":"star","place":"餐桌","p":Vector2(7.6,8.15)},
	{"id":"photo","place":"圣诞树","p":Vector2(9.45,3.95)},
	{"id":"midnight","place":"","p":Vector2(9.57,6.44)}]
## 一楼地面高度，取自 life.gd direct() 的命中表。
const FLOOR_Y:=.49

var app
var sim
var ui
var eve
var invite
var flag_phone:=false
var checks:=0
var bad:=0
var missed:Array=[]
var baseline:=[]

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy 无声后台运行")
		quit(2)
		return
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower().trim_suffix("/")
	if not user.begins_with(base+"/"):
		printerr("测试请使用 game/builds/verify/ 下的隔离 APPDATA，实际为 ",OS.get_user_data_dir())
		quit(2)
		return
	flag_phone="--touch-preview" in OS.get_cmdline_user_args()
	run.call_deferred()

# ---------- 记录 ----------
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label)
	return ok

func note(label:String)->void:
	print("NOTE ",label)

func give_up(label:String)->void:
	missed.append(label)
	print("MISSED ",label)

# ---------- 真实事件投递（只经 root.push_input） ----------
func push(e:InputEvent)->void:
	root.push_input(e,true)

func key_ev(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	push(e)

func tap_key(code:Key)->void:
	key_ev(code,true)
	key_ev(code,false)

func mb(down:bool,pos:Vector2,shift:=false,button:=MOUSE_BUTTON_LEFT)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=down
	e.position=pos
	e.global_position=pos
	e.shift_pressed=shift
	if down and button==MOUSE_BUTTON_LEFT:e.button_mask=MOUSE_BUTTON_MASK_LEFT
	elif down and button==MOUSE_BUTTON_RIGHT:e.button_mask=MOUSE_BUTTON_MASK_RIGHT
	push(e)

func mm(pos:Vector2,rel:Vector2,mask:int=0)->void:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.relative=rel
	e.button_mask=mask
	push(e)

func f_dn(idx:int,pos:Vector2)->void:
	var e:=InputEventScreenTouch.new()
	e.index=idx
	e.pressed=true
	e.position=pos
	push(e)

func f_up(idx:int,pos:Vector2)->void:
	var e:=InputEventScreenTouch.new()
	e.index=idx
	e.position=pos
	push(e)

func f_drag(idx:int,pos:Vector2,rel:Vector2)->void:
	var e:=InputEventScreenDrag.new()
	e.index=idx
	e.position=pos
	e.relative=rel
	push(e)

## 一次按下松开穿过完整事件路径。
func press_at(where:Vector2,touch:bool)->void:
	if touch:
		f_dn(3,where)
		f_up(3,where)
	else:
		mb(true,where)
		mb(false,where)

## 等两帧：离场后 rebuild 的收面板补间要等一帧才真正 hide()，
## 真实玩家下一帧就已恢复，测试必须在点击前同样收敛。
func settle()->void:
	await frames(2)

# ---------- 帧驱动 ----------
func frames(n:int)->void:
	for i in n:await process_frame

func advance(sec:float)->void:
	var left:=sec
	while left>0.00001:
		var d:=minf(left,.05)
		app._process(d)
		left-=d

func refresh()->void:
	app._update_view()
	ui.render()

func ground_screen(w:Vector2)->Vector2:
	return app.camera.unproject_position(Vector3(w.x,FLOOR_Y,w.y))

## 路线落点：抓一个已知可通行的家庭落脚点，避免射线扎进餐桌等家具。
func route_end()->Vector2:
	var me:Vector2=sim.actor().p
	for c in sim.PARTY:
		var pt:=Vector2(c)
		if sim.nav.allows(1,pt) and me.distance_to(pt)>.9:return pt
	return me+Vector2(.9,0)

## 沿地面落点的拖动路径：每个停靠点都落在可行走地面上，direct 有真实目标。
func route_drag(press:Vector2,touch:bool,end:Vector2)->void:
	var from:Vector2=sim.actor().p
	var last:=press
	for k in [1,2,3,4]:
		var s:Vector2=ground_screen(from.lerp(end,float(k)/4.))
		if touch:f_drag(4,s,s-last)
		else:mm(s,s-last,MOUSE_BUTTON_MASK_LEFT)
		last=s
	if touch:f_up(4,last)
	else:mb(false,last)

# ---------- 夹具 ----------
func fixture(spot:Dictionary)->void:
	var p:Vector2=spot["p"]
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=1
		a.p=p if i==0 else sim.position_for(1,p,i)
		a.face=0.
	sim.selected=0
	sim.pace=0.
	sim.story=0.
	sim.meeting=false
	sim.days.using=""
	app.art.moments.delay=9999.
	app.held.clear()
	app.interrupt_moment()
	refresh()

## 离场前后要一致的生活与镜头状态。
func outside()->Array:
	return [sim.selected,sim.people.duplicate(true),sim.teams.duplicate(true),sim.bag.dump().duplicate(true),
		sim.time,sim.minutes,sim.pace,sim.story,sim.meeting,sim.tree_on,sim.dirt,sim.days.eve.count(),
		app.yaw,app.height_m,app.distance,app.bird,app.oblique,app.camera.transform,app.camera.projection,
		ui.page,ui.visible,ui.expanded,app.confined,app.tracked,app.tail,app.boom.length_m]

func verify(before:Array,label:String)->void:
	var after:=outside()
	for i in before.size():
		if before[i] is Transform3D:check(before[i].is_equal_approx(after[i]),label+" 状态%d 未复原"%i)
		elif before[i] is float:check(is_equal_approx(before[i],after[i]),label+" 状态%d 未复原"%i)
		else:check(before[i]==after[i],label+" 状态%d 未复原 %s vs %s"%[i,str(before[i]),str(after[i])])
	check(app.art.sim==sim and app.held.is_empty() and not app.pointing and not app.navigating,
		label+" 离场输入残留")
	check(app.contact.fingers.is_empty() and not app.contact.multiple and not app.dragged
		and not app.orbit_left,label+" 手势残留")
	for i in 5:
		check(app.art.models[i].scale.is_equal_approx(Vector3.ONE*app.Art.Cast.HOME_UNIT*app.Art.Cast.RATIO[i]),
			label+" 模型%d 尺寸被改变"%i)

## 只读复述 eve_invite.unobstructed 的拦截条件，返回首个拦截原因（""=应当显示）。
func block_reason(id:String)->String:
	var world:Vector3=Invite.OBJECT[id]
	var cam:Camera3D=app.camera
	if not cam.is_position_in_frustum(world):return "frustum"
	var at:Vector2=cam.unproject_position(world)
	var size:=Vector2(184,64) if ui.phone else Vector2(156,50)
	var screen:=Rect2((at-Vector2(size.x*.5,size.y+5.)).round(),size)
	if not Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(-8.).encloses(screen):return "offscreen"
	var arm:Vector3=cam.project_ray_origin(at)-world
	if app.boom.available(app.boom.grids.home1,world,arm)+.18<arm.length():return "boom"
	var local:=Rect2(screen.position-ui.offset,size)
	for ctrl in [ui.compact,ui.invite_button,ui.prompt,ui.speaker,ui.bottom,ui.badge,ui.notice_label]:
		if ctrl.is_visible_in_tree() and ctrl.get_global_rect().grow(6.).intersects(local):
			return "ui:"+str(ctrl.name)
	if ui.phone and ui.touch.actions.is_visible_in_tree() and ui.touch.actions.get_global_rect().grow(6.).intersects(local):return "actions"
	for p in [screen.get_center(),at]:
		if not app.contact.pick(app,p).is_empty():return "pick"
	return ""

## 纸签被藏时的只读诊断：拦截面板、boom 余量与各成员屏幕位置，供缺陷定位。
func why_hidden(id:String)->void:
	var world:Vector3=Invite.OBJECT[id]
	var cam:Camera3D=app.camera
	var at:Vector2=cam.unproject_position(world)
	var size:=Vector2(184,64) if ui.phone else Vector2(156,50)
	var rect:=Rect2((at-Vector2(size.x*.5,size.y+5.)).round(),size)
	var arm:Vector3=cam.project_ray_origin(at)-world
	var names:=[]
	for ctrl in [ui.compact,ui.invite_button,ui.prompt,ui.speaker,ui.bottom,ui.badge,ui.notice_label]:
		if ctrl.is_visible_in_tree() and ctrl.get_global_rect().grow(6.).intersects(Rect2(rect.position-ui.offset,size)):
			names.append("%s/%s%s"%[ctrl.get_class(),str(ctrl.name),str(ctrl.get_global_rect())])
	print("DIAG %s frustum=%s at=%s rect=%s boom_free=%.2f arm=%.2f ui=%s pick_center=%s pick_target=%s view=%s"%[
		id,str(cam.is_position_in_frustum(world)),str(at),str(rect),
		app.boom.available(app.boom.grids.home1,world,arm)+.18,arm.length(),str(names),
		str(app.contact.pick(app,rect.get_center()).get("id","")),
		str(app.contact.pick(app,at).get("id","")),str(root.get_visible_rect().size)])
	for i in 5:
		var m:Node3D=app.art.models[i]
		var head:Vector3=m.parts.head.global_transform*Vector3(0,-6,0) if i<4 else m.root_joint.global_transform*Vector3(0,10,0)
		print("DIAG head%d zone%d p=%s screen=%s"%[i,sim.people[i].zone,str(sim.people[i].p),str(cam.unproject_position(head))])

## 纸签/实物：入口条件、显示与遮挡一致（不变式），显示时再核几何、文案与命中。
func pin_asserts(id:String,spot:Dictionary,label:String)->void:
	var world:Vector3=Invite.OBJECT[id]
	check(eve.nearby()==id,label+" nearby=%s"%eve.nearby())
	if spot["place"]!="":
		var place:Array=sim.Plan.PLACES[spot["place"]]
		check(app.near_name==spot["place"],label+" 地点名=%s"%app.near_name)
		check(sim.actor().p.distance_to(Vector2(place[1],place[2]))<1.38,label+" 未站进地点圈")
	else:
		check(sim.actor().p.distance_to(Vector2(world.x,world.z))<2.12,label+" 站位离实物过远")
	check(invite.available(app),label+" 入口条件不成立")
	var reason:String=block_reason(id)
	if not check((invite.shown==id)==(reason==""),label+" 显示与遮挡判定不一致 shown=%s reason=%s"%[invite.shown,reason]):
		why_hidden(id)
		return
	if reason!="":
		check(not invite.pin.is_visible_in_tree(),label+" 隐藏时纸签控件仍可见")
		note(label+" 纸签按判定隐藏（%s）；几何与点击入口由纸签已显示的通道覆盖"%reason)
		return
	check(invite.pin.is_visible_in_tree(),label+" 纸签控件不可见")
	check(invite.pin.mouse_filter==Control.MOUSE_FILTER_IGNORE,label+" 纸签不得拦截输入")
	var want_size:=Vector2(184,64) if ui.phone else Vector2(156,50)
	check(invite.pin.size.is_equal_approx(want_size),label+" 纸签尺寸 %s"%str(invite.pin.size))
	var at:Vector2=app.camera.unproject_position(world)
	check(invite.target.distance_to(at)<1.,label+" 锚点偏离实物 %s vs %s"%[str(invite.target),str(at)])
	check(invite.reach>0.,label+" 命中半径未更新")
	var want:=Rect2((at-Vector2(want_size.x*.5,want_size.y+5.)).round(),want_size)
	check(invite.screen==want,label+" 热区不符 %s vs %s"%[str(invite.screen),str(want)])
	check(invite.pin.position.is_equal_approx(invite.screen.position-ui.offset),label+" 控件位置不符")
	check(Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(-8.).encloses(invite.screen),label+" 热区出画")
	check(invite.pin._caption==Invite.TEXT[id],label+" 文案不符")
	check(invite.pin._seen==(sim.days.eve.last(id)!=""),label+" 已看星标不符")
	check(invite.hit(invite.target) and invite.hit(invite.screen.get_center()),label+" 命中判定失效")
	check(sim.nav.allows(1,sim.actor().p),label+" 站位不可通行")

## 点纸签：显示时必须入段并从 ESC 归位；被判定隐藏时同位置只能落到地面。
func tap_pin(id:String,touch:bool,label:String)->void:
	await settle()
	refresh()
	if invite.shown==id:
		var before:=outside()
		press_at(invite.target,touch)
		advance(.02)
		if not check(eve.active and eve.story.scene==id,label+" 未进入 "+id):
			note("纸签点击诊断 pressed=%s pointing=%s touch_id=%d nearby=%s pick=%s controls=%s"%[
				invite.pressed,app.pointing,app.contact.touch_id,eve.nearby(),
				str(app.contact.pick(app,invite.target).get("id","")),controls_at(invite.target)])
			give_up(label+" "+id)
			if eve.active:tap_key(KEY_ESCAPE)
			else:
				sim.cancel()
				app.clear_gesture()
				refresh()
		else:
			tap_key(KEY_ESCAPE)
			check(not eve.active,label+" ESC 未离场")
			verify(before,label+" "+id)
			await settle()
	else:
		var why:=block_reason(id)
		note(label+"：纸签按判定隐藏（%s），点原位只能当作地面点击"%why)
		var tasks0:int=sim.actor().tasks.size()
		var pt:Vector2=walk_tap_point()
		if pt==Vector2.ZERO:
			note("没有干净的地面点，改点纸签原位")
			pt=invite.target
		press_at(pt,touch)
		check(not eve.active,label+" 隐藏纸签位置误入 "+id)
		if touch:
			check(sim.actor().tasks.size()==tasks0,"手机点隐藏纸签位置误走路 "+id)
		elif sim.actor().tasks.size()>tasks0:
			note("地面点击照常落令")
		ensure_hero0()
		sim.cancel()
		app.clear_gesture()
		refresh()

func tap_eve_area(item:String,touch:bool)->void:
	var table:Dictionary=eve.hud.areas
	if not check(table.has(item),"演出 HUD 缺少 "+item):return
	var at:Vector2=table[item].get_center()
	check(Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(at),"HUD %s 出画 %s"%[item,str(at)])
	press_at(at,touch)

# ---------- 桌面通道：纸签/F/暂停/返回/路线/拖镜 ----------
func desktop_pass(spot:Dictionary)->void:
	var id:String=spot["id"]
	await settle()
	fixture(spot)
	print("SPOT ",id," desktop")
	pin_asserts(id,spot,"桌面·纸签")
	# 生活处于暂停（夹具 pace=0）时点纸签仍应进入，且不动生活时钟。
	var before:=outside()
	press_at(invite.target,false)
	advance(.05)
	if not check(eve.active and eve.story.scene==id,"桌面点纸签未进入 "+id):
		give_up("桌面 "+id+" 演出内暂停/返回")
		if eve.active:tap_key(KEY_ESCAPE)
		return
	check(not eve.start(id),"重复进场未被拒绝")
	check(not app.arcade.active and not app.workshop.active and app.sim==sim and app.art.sim!=sim,
		"进场与生活没有隔离")
	check(is_equal_approx(sim.time,before[4]) and is_equal_approx(sim.minutes,before[5]),"进场改变了生活时钟")
	advance(.05)
	tap_key(KEY_SPACE)
	check(eve.paused,"SPACE 未暂停演出")
	var clock:float=eve.story.clock
	advance(.12)
	check(is_equal_approx(eve.story.clock,clock),"暂停时演出仍在前进")
	check(is_equal_approx(sim.pace,0.),"演出内 SPACE 改了生活暂停")
	tap_eve_area("pause",false)
	check(not eve.paused,"HUD 暂停钮未恢复播放")
	tap_eve_area("return",false)
	check(not eve.active,"HUD 返回钮未离场")
	verify(before,"桌面 "+id)
	# F 入口与 ESC 离场。
	before=outside()
	tap_key(KEY_F)
	advance(.02)
	check(eve.active and eve.story.scene==id,"F 未进入 "+id)
	tap_key(KEY_ESCAPE)
	check(not eve.active,"ESC 未离场")
	verify(before,"桌面F "+id)
	# Shift 画路线：起手压在纸签上也不许抢走。
	await settle()
	var tasks0:int=sim.actor().tasks.size()
	mb(true,invite.target,true)
	route_drag(invite.target,false,route_end())
	check(not eve.active,"路线拖动误入 "+id)
	check(invite.pressed=="","路线起手仍记着纸签")
	if not check(sim.actor().tasks.size()>tasks0,"Shift 路线没有落令"):
		note("路线诊断 tasks=%s pressed=%s dragged=%s pointing=%s"%[
			str(sim.actor().tasks),invite.pressed,app.dragged,app.pointing])
	sim.cancel()
	app.clear_gesture()
	refresh()
	pin_asserts(id,spot,"路线后纸签")
	# 右键拖镜转半圈：机位变了，纸签显示必须与遮挡判定一致；R 复位后恢复。
	mb(true,Vector2(300,400),false,MOUSE_BUTTON_RIGHT)
	mm(Vector2(300,400),Vector2.ZERO,MOUSE_BUTTON_MASK_RIGHT)
	mm(Vector2(750,400),Vector2(450,0),MOUSE_BUTTON_MASK_RIGHT)
	mb(false,Vector2(750,400),false,MOUSE_BUTTON_RIGHT)
	check(app.yaw<-2.5,"右键拖镜没有转镜头")
	refresh()
	var reason:String=block_reason(id)
	check((invite.shown==id)==(reason==""),"转镜后纸签判定不一致 shown=%s reason=%s"%[invite.shown,reason])
	if reason=="":note("转镜后实物仍无遮挡，纸签按判定保留")
	tap_key(KEY_R)
	refresh()
	check(is_equal_approx(app.yaw,0.),"R 未复位朝向")
	pin_asserts(id,spot,"复位后纸签")
	check(sim.actor().tasks.is_empty(),"桌面收尾仍有任务 "+id)

# ---------- 手机通道：触屏按钮/纸签/多指/环视/摸人/隐藏/菜单/拍照 ----------
func phone_pass(spot:Dictionary)->void:
	var id:String=spot["id"]
	await settle()
	fixture(spot)
	print("SPOT ",id," phone")
	pin_asserts(id,spot,"手机·纸签")
	# 触屏互动钮进段，HUD 暂停/返回都用手指。
	var btn:Button=ui.touch.first
	if not check(is_instance_valid(btn) and btn.is_visible_in_tree(),
		"手机互动钮应可见（text=%s）"%[btn.text if is_instance_valid(btn) else ""]):
		give_up("手机 "+id+" 互动钮链路")
		return
	check(btn.text==Invite.TEXT[id],"互动钮文案 %s 应为 %s"%[btn.text,Invite.TEXT[id]])
	var bc:Vector2=btn.get_global_transform_with_canvas()*(btn.size*.5)
	check(Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(bc),"互动钮出画 "+str(bc))
	var before:=outside()
	press_at(bc,true)
	if not check(eve.active and eve.story.scene==id,"触屏互动钮未进入 "+id):
		give_up("手机 "+id+" 演出内暂停/返回")
		if eve.active:
			tap_key(KEY_ESCAPE)
			verify(before,"手机收拾 "+id)
		return
	advance(.05)
	tap_eve_area("pause",true)
	check(eve.paused,"触屏暂停钮未暂停")
	tap_eve_area("pause",true)
	check(not eve.paused,"触屏暂停钮未继续")
	tap_eve_area("return",true)
	check(not eve.active,"触屏返回钮未离场")
	verify(before,"手机按钮 "+id)
	# 点纸签进段（隐藏时按地面点击核对）。
	await tap_pin(id,true,"触屏点纸签")
	# 同按多指：第二指落下即取消一切，全抬解除，单指恢复可用。
	var tasks0:int=sim.actor().tasks.size()
	var other:Vector2=ground_screen(route_end())+Vector2(-70.,30.)
	f_dn(3,invite.target)
	f_dn(7,other)
	check(app.contact.multiple and not eve.active,"双指未判多指或误入 "+id)
	f_up(3,invite.target)
	f_up(7,other)
	check(app.contact.fingers.is_empty() and not app.contact.multiple,"双指抬完未解除")
	check(not eve.active,"双指误入 "+id)
	check(sim.actor().tasks.size()==tasks0,"双指落下走路令")
	await settle()
	refresh()
	var shown_before:bool=invite.shown==id
	press_at(invite.target if shown_before else walk_tap_point(),true)
	check(eve.active==shown_before,"多指后单指恢复异常 "+id)
	if eve.active:
		tap_key(KEY_ESCAPE)
		check(not eve.active,"多指恢复后 ESC 失灵")
		await settle()
	else:
		ensure_hero0()
		sim.cancel()
		app.clear_gesture()
		refresh()
	# 恢复探索操作，拖过纸签只转镜头，不进演出或画路线。
	await settle()
	var tasks1:int=sim.actor().tasks.size()
	var turn:float=app.yaw
	var height:float=app.height_m
	sim.pace=1.
	f_dn(4,invite.target)
	route_drag(invite.target,true,route_end())
	check(not eve.active,"触屏环视误入 "+id)
	check(sim.actor().tasks.size()==tasks1,"手机拖动纸签误走路 "+id)
	check(app.yaw!=turn or app.height_m!=height,"手机拖动纸签没有转镜 "+id)
	app.yaw=turn
	app.height_m=height
	sim.pace=0.
	sim.cancel()
	app.clear_gesture()
	refresh()
	pin_asserts(id,spot,"环视后纸签")
	# 摸人：点伙伴换人、长按揉摸，这些点按不得溜进五段；伙伴若恰好压住纸签判定点，纸签让位。
	var partner:Dictionary=sim.people[1]
	partner.p=sim.position_for(1,sim.people[0].p,1)
	partner.face=0.
	refresh()
	var hs:Vector2=app.camera.unproject_position(app.art.models[1].parts.head.global_position)
	if not check(Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(hs),"伙伴头部出画 "+str(hs)):
		give_up("手机 "+id+" 摸人换人/揉摸")
	else:
		await settle()
		press_at(hs,true)
		check(not eve.active,"点伙伴误入 "+id)
		if not check(sim.selected==1,"点伙伴未换人"):
			note("换人诊断 pick=%s controls=%s"%[
				str(app.contact.pick(app,hs).get("id","")),controls_at(hs)])
			give_up("手机 "+id+" 摸人换人/揉摸")
		ensure_hero0()
		# 若伙伴挡在纸签判定点上（几何允许时），纸签必须让位。
		if not app.contact.pick(app,invite.target).is_empty():
			check(invite.shown=="" and not invite.pin.is_visible_in_tree(),"伙伴挡纸签时纸签应让位")
		refresh()
		# 揉摸要求生活时钟走动：SPACE 临时继续，结束拨回，断言零漂移。
		tap_key(KEY_SPACE)
		var t0:float=sim.time
		var m0:float=sim.minutes
		hs=app.camera.unproject_position(app.art.models[1].parts.head.global_position)
		f_dn(2,hs)
		advance(.45)
		check(app.art.moments.petting and app.contact.captured,"长按未进入揉摸")
		check(not eve.active,"揉摸误入 "+id)
		check(invite.shown=="" or app.contact.pick(app,invite.target).get("id","")==1,"揉摸中纸签未让位")
		f_up(2,hs)
		check(not app.art.moments.petting,"松手未结束揉摸")
		tap_key(KEY_SPACE)
		check(is_equal_approx(sim.pace,0.),"SPACE 未恢复暂停")
		sim.time=t0
		sim.minutes=m0
		advance(.05)
		check(is_equal_approx(sim.time,t0) and is_equal_approx(sim.minutes,m0),"生活时钟漂移未归零")
	# 伙伴归位，纸签判定恢复。
	partner.p=sim.position_for(1,sim.people[0].p,1)
	partner.face=0.
	refresh()
	pin_asserts(id,spot,"摸人后纸签")
	# 隐藏 HUD：纸签消失，F 落到普通互动而不是五段。
	tap_key(KEY_H)
	refresh()
	check(not ui.visible and invite.shown=="" and not invite.pin.is_visible_in_tree(),"H 隐藏后纸签应消失")
	tap_key(KEY_F)
	check(not eve.active,"隐藏后 F 误入 "+id)
	check(ui.page=="生活","隐藏后 F 应落到生活页（%s）"%ui.page)
	tap_key(KEY_ESCAPE)
	check(ui.visible,"ESC 未恢复 HUD")
	tap_key(KEY_ESCAPE)
	check(ui.page=="","ESC 未关闭页面")
	check(not eve.active,"隐藏分支误入 "+id)
	# 菜单展开：纸签判定消失。新版抽屉有明确「收起」钮，必须真实点过；
	# 再用遮罩露出的净空点核对打开菜单时点外部不误入五段。
	tap_key(KEY_M)
	await settle()
	refresh()
	check(ui.expanded and invite.shown=="","M 展开后纸签应消失")
	var closer:=drawer_close_tap()
	if not check(closer!=Vector2.ZERO,"抽屉应提供可见的收起钮"):
		give_up("手机 "+id+" 抽屉收起链路")
		tap_key(KEY_M)
	else:
		press_at(closer,true)
		await settle()
		refresh()
		check(not ui.expanded,"抽屉收起钮未收起")
	check(not eve.active,"菜单开着误入 "+id)
	ensure_hero0()
	sim.cancel()
	app.clear_gesture()
	check(ui.page=="","抽屉收起不应改动页面（%s）"%ui.page)
	pin_asserts(id,spot,"抽屉收起后纸签")
	tap_key(KEY_M)
	await settle()
	refresh()
	check(ui.expanded and invite.shown=="","第二次展开后纸签应消失")
	press_at(menu_outside_tap(),true)
	check(not eve.active,"菜单开着误入 "+id)
	ensure_hero0()
	sim.cancel()
	app.clear_gesture()
	if ui.expanded:
		closer=drawer_close_tap()
		if closer!=Vector2.ZERO:
			press_at(closer,true)
		else:tap_key(KEY_M)
		await settle()
		refresh()
		check(not ui.expanded,"遮罩外点未收起菜单")
	else:
		note("抽屉遮罩外点按已按生产行为收起")
		await settle()
		refresh()
		check(not ui.expanded,"抽屉应已收起")
	check(ui.page=="","菜单开合不应改动页面（%s）"%ui.page)
	pin_asserts(id,spot,"菜单收起后纸签")
	# 页面（背包）：纸签消失，F 被页面吃掉。
	tap_key(KEY_B)
	refresh()
	check(ui.page=="背包" and invite.shown=="","打开背包后纸签应消失")
	tap_key(KEY_F)
	check(not eve.active,"页面开着 F 误入 "+id)
	tap_key(KEY_ESCAPE)
	await settle()
	refresh()
	check(ui.page=="","ESC 未关背包")
	# 拍照：无头下不得出图或改动相册，纸签判定随后仍在。
	var photos0:int=sim.days.photos.size()
	tap_key(KEY_P)
	check(not eve.active and sim.days.photos.size()==photos0,"无头下 P 不得改动相册")
	check(sim.message!="","P 应给出无头提示")
	sim.flash_until=0.
	sim.message=""
	ui.notice_until=0.
	refresh()
	pin_asserts(id,spot,"拍照尝试后纸签")
	check(sim.actor().tasks.is_empty(),"手机收尾仍有任务 "+id)

## 列出会吃掉该屏点（画布坐标）的可见控件，供点按被吞时定位。
func controls_at(view_pos:Vector2)->String:
	var canvas:Vector2=view_pos-ui.offset
	var out:=[]
	for c in ui.find_children("*","Control",true,false):
		if c is Control and c.is_visible_in_tree() and c.get_global_rect().has_point(canvas):
			out.append("%s/%s@%s"%[c.get_class(),str(c.name),str(c.get_global_rect())])
	return str(out)

## 挑一个干净地面点：画面中下部、无角色挡射线，供「落到地面」类点按使用。
func walk_tap_point()->Vector2:
	var me:Vector2=sim.actor().p
	var view:=root.get_visible_rect().size
	var box:=Rect2(view.x*.2,view.y*.42,view.x*.6,view.y*.33)
	for r in [1.2,1.7,2.2]:
		for k in 8:
			var pt:Vector2=me+Vector2.RIGHT.rotated(k*TAU/8.)*r
			if not sim.nav.allows(1,pt):continue
			var s:Vector2=ground_screen(pt)
			if not box.has_point(s):continue
			if not app.contact.pick(app,s).is_empty():continue
			return s
	return Vector2.ZERO

## 新版抽屉的明确收起钮：只取可见可用按钮的真实几何中心。
func drawer_close_tap()->Vector2:
	for c in ui.drawer.drawer.find_children("*","Button",true,false):
		var b:Button=c as Button
		if b!=null and b.text=="收起" and b.is_visible_in_tree() and not b.disabled:
			var at:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
			if Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(at):return at
	return Vector2.ZERO

## 菜单展开时的遮罩净空点：抽屉外露的遮罩必须能安全收起，不得穿过页面或五段。
func menu_outside_tap()->Vector2:
	var view:=root.get_visible_rect().size
	var drawer:=Rect2()
	if is_instance_valid(ui.touch.drawer):
		drawer=ui.touch.drawer.get_global_rect()
	if drawer.size.x>0.:
		var pts:=[Vector2(drawer.end.x+20.,drawer.get_center().y),
			Vector2(drawer.position.x-20.,drawer.get_center().y),
			Vector2(view.x*.5,drawer.position.y-20.),
			Vector2(view.x*.5,drawer.end.y+20.)]
		for at:Vector2 in pts:
			if Rect2(Vector2.ZERO,view).has_point(at) and not drawer.grow(-1.).has_point(at):
				return at
	return Vector2.ZERO

## 点按可能选了别人：用数字键把领队换回来。
func ensure_hero0()->void:
	if sim.selected!=0:
		note("点按选人了，按 1 换回领队")
		tap_key(KEY_1)
		check(sim.selected==0,"数字键未换回领队")
		refresh()

func switch_phone()->void:
	# 与 life_menu._ready 的手机分支同一条安装路径；ui.phone 置位后渲染即走手机 HUD。
	ui.phone=true
	ui.touch.install(ui)
	app.touch_walk.install(app)
	refresh()

## 同一组落脚点在日常不发纸签。实际按键仍交给家具，不能仅靠藏掉提示规避。
func daily_pass()->void:
	app.tale.begin_daily()
	check(sim.days.tale.key==sim.days.tale.DAILY,"日常反例已进入厨房新档")
	for spot in SPOTS:
		var id:String=spot.id
		for touch in [false,true]:
			await settle()
			fixture(spot)
			var label:=id+(" 触屏" if touch else " 键盘")
			check(not invite.available(app) and eve.nearby()=="",label+" 日常无五幕邀请")
			check(invite.shown=="" and not invite.pin.is_visible_in_tree(),label+" 日常无纸签")
			if touch:
				var btn:Button=ui.touch.first
				if not check(btn.is_visible_in_tree() and not btn.disabled,label+" 日常互动钮可用"):
					give_up(label+" 日常互动")
					continue
				press_at(btn.get_global_transform_with_canvas()*(btn.size*.5),true)
			else:tap_key(KEY_F)
			check(not eve.active and sim.story_log.is_empty() and sim.days.eve.count()==0,label+" 主操作未触发演出或留痕")
			if eve.active:eve.leave()
			if ui.page!="":ui.show_page("")
			app.clear_gesture()

func run()->void:
	print("ENV viewport=",root.get_visible_rect().size," window=",root.size,
		" user=",OS.get_user_data_dir())
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	eve=app.eve
	invite=eve.invite
	ui.motion_off=true
	app.user_save="user://eve_spots_%d.cfg"%Time.get_ticks_usec()
	check(invite.pin!=null and ui.is_ancestor_of(invite.pin),"纸签应挂在生活 HUD 层下")
	await frames(2)
	print("STATE viewport=",root.get_visible_rect().size," phone=",ui.phone," pin=",invite.pin,
		" offset=",ui.offset)
	fixture(SPOTS[0])
	baseline=[sim.bag.money,sim.bag.dump().duplicate(true),sim.days.photos.duplicate(true),
		sim.days.wishes,sim.days.visits,sim.days.stamps]
	if flag_phone:
		note("命令带 --touch-preview：直接跑手机通道，桌面通道以默认命令复跑")
		for spot in SPOTS:await phone_pass(spot)
	else:
		for spot in SPOTS:await desktop_pass(spot)
		switch_phone()
		note("已按 _ready 的手机分支切换 HUD，覆盖 --touch-preview 同款入口")
		for spot in SPOTS:await phone_pass(spot)
	# 生活进度零改动：不写结局、不出相片、账本与全天记录原样。
	check(sim.days.eve.count()==0,"五段入口试玩不应写入结局（%d）"%sim.days.eve.count())
	for spot in SPOTS:check(sim.days.eve.last(spot["id"])=="","写入了结局 "+spot["id"])
	check(sim.days.photos.is_empty(),"不应产生照片")
	var now:=[sim.bag.money,sim.bag.dump().duplicate(true),sim.days.photos.duplicate(true),
		sim.days.wishes,sim.days.visits,sim.days.stamps]
	for i in baseline.size():check(baseline[i]==now[i],"全局进度 %d 被改动"%i)
	check(sim.story<=0. and not sim.meeting,"剧情/集合状态被改动")
	check(sim.time<6.9,"试验累计推进生活时钟过多（%.2f 秒）"%sim.time)
	sim.pace=1.
	await daily_pass()
	print("EVE SPOTS ",checks," checks, ",bad," errors, ",missed.size()," missed")
	for m in missed:print("MISSED ",m)
	app.queue_free()
	await frames(2)
	quit(1 if bad or not missed.is_empty() else 0)
