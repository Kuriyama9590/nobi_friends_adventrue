extends "res://tests/family_touch_driver.gd"
## 22。两只从日常出生点出发。根视口操作，停表只为分步推进生活时钟和原景取帧。
## 无头验证行程、相机投影与动作时序。隔离渲染时另查 PNG，可加 --review-clip 连拍。
const Games=preload("res://snow_street/home_games.gd")
const SHOP:="咔嗒玩具屋"
var car:Node3D
var receipts:=[]
var walks:=0
var reloads:=0
var marks:=0
var views:=0
var initial:Dictionary
var paid:Dictionary
var platform:Array
var resting_hand:Transform3D
var driver_hand:Transform3D
var framing:Transform3D
var clipping:=false
var samples:=0
var clips:=0
var poses:Array[Dictionary]=[]

func click_control(control:Control,item:String,touch_index:=1)->bool:
	if not await super.click_control(control,item,touch_index):return false
	taps+=1
	return true

func _open(page:String)->bool:
	if not check(ui.page=="" and not ui.expanded and ui.visible,"从场景打开 "+page):return false
	if not await click_control(ui.compact,"菜单") or not await click_control(ui.tools[ui.PAGES.find(page)],page):return false
	return check(ui.page==page and not ui.expanded,"进入 "+page,ui.page)

func _close()->bool:
	if not await button_at("收起"):return false
	await stage_view()
	return check(ui.page=="" and not ui.expanded and ui.compact.is_visible_in_tree(),"收起回到场景")

func _idle()->bool:
	return sim.people.all(Games.Choices.free_to_play)

# 只加速等候已点出的行程。照常按街口信号通行，分别记录两人的过门与走梯。
func _travel(route:Array)->bool:
	var paths:=[[],[]]
	var steps:=[0,0]
	var stairs:=[false,false]
	if not check(ui.page=="" and sim.team(0)==[0,1] and not _idle(),"点按后已派出行程"):return false
	for tick in 3600:
		for i in 2:
			var a:Dictionary=sim.people[i]
			if paths[i].is_empty() or paths[i].back()!=a.zone:paths[i].append(a.zone)
			if a.moving:steps[i]+=1
			if a.stair>=0.:stairs[i]=true
		if _idle():break
		game.tick(.06)
		sim.north_light=game.north_green
		sim.update(.06,Vector2.ZERO,game.state.walk)
	await stage_view()
	print("WALK ",paths," steps=",steps," stairs=",stairs," at=",locations_snapshot()," busy=",sim.actor().busy)
	if not check(_idle() and paths[0]==route,"实际经过 "+str(route),paths):return false
	if route.size()>1:
		walks+=1
		if not check(paths[1]==route and steps.min()>0 and (2 not in route or false not in stairs),"两只同行，跨层实走楼梯"):return false
	return true

func _buy()->bool:
	if not await _open("出发") or not await tap_exact("店铺") or not await tap_exact(SHOP):return false
	if not await _travel([0,Games.TOY_SHOP]):return false
	if not check(ui.local_counter()==SHOP and ui.touch.first.text=="点单" and not ui.games_menu.shortcut.visible,"未购前柜台不被发车抢走"):return false
	if not await click_control(ui.touch.first,"点单"):return false
	if not check(ui.page=="采买" and ui.shop==SHOP and ui.orders.cart.is_empty(),"打开玩具屋空单"):return false
	var add:Button
	for b:Button in buttons():
		if b.get_meta("product","")==Games.TOY:add=b
	if not check(add!=null and add.get_meta("price")==22,"找到木质小火车与单价"):return false
	if not await tap(add,"加入木质小火车"):return false
	check(ui.orders.cart=={Games.TOY:1} and sim.bag.dump()==initial and receipts.is_empty(),"加号只入单")
	if not await click_control(ui.orders.checkout,"确认下单"):return false
	var jobs:Array=sim.actor().tasks
	if not check(jobs.size()==1 and jobs[0].kind=="购物" and jobs[0].item==Games.TOY and sim.bag.dump()==initial,"先去柜台，未到不扣钱"):return false
	if not await _travel([Games.TOY_SHOP]):return false
	check(sim.actor().p.distance_to(sim.Plan.Shops.checkout(Games.TOY_SHOP))<.16,"实际走到收银台")
	paid=initial.duplicate(true)
	paid.money-=22
	paid.boxes[0][Games.TOY]=1
	print("BUY money=",sim.bag.money," receipts=",receipts," shortcut=",ui.games_menu.shortcut.text)
	if not check(sim.bag.dump()==paid and receipts==[[0,Games.TOY]],"仅 Nobi 付款 22 并取得一辆车"):return false
	var home:Button=ui.games_menu.shortcut
	if not check("去二楼游戏室" in home.text and ui.touch.first.text=="点单","回家和继续点单分开"):return false
	if not await click_control(home,"去二楼游戏室"):return false
	return await _travel([Games.TOY_SHOP,0,1,2])

func _held()->bool:
	var props=game.art.moments.props
	return props.pieces.has("Train0") and props.pieces.Train0.is_visible_in_tree()

func _ready_at_track(tag:String)->bool:
	var button:Button=ui.games_menu.shortcut
	print("TRACK ",tag," time=",sim.time," suggest=",sim.days.night.suggest(sim)," invite=",ui.invite_button.visible," shortcut=",button.visible," first=",ui.touch.first.text," ready=",sim.days.games.ride_action(sim,true))
	check(_idle() and Games.train_driver(sim)==-1 and not _held(),tag+" 无待办或残留手持车")
	check(ui.visible and ui.page=="" and not ui.expanded and button.is_visible_in_tree() and not button.disabled \
		and ui.touch.first.is_visible_in_tree() and ui.touch.first.text=="发车" and not ui.touch.first.disabled,tag+" 恢复现场发车键")
	return check(Games.near_train(sim,sim.actor()) and Games.train_friend(sim,0)==1 and car.is_visible_in_tree() \
		and car.position.x==0.,tag+" 两只在二楼，实车停在原位",car.position)

func _drag(index:int,at:Vector2,delta:Vector2)->void:
	var motion:=InputEventScreenDrag.new()
	motion.index=index
	motion.position=at+delta
	motion.relative=delta
	root.push_input(motion,true)

# 使用普通玩家的转镜与双指缩放，保留机臂碰撞。
func _view()->bool:
	var screen:=root.get_visible_rect().size
	var delta:=Vector2((game.yaw+.04)/.007,(game.height_m-4.05)/.012)
	var at:=screen*Vector2(.5,.31)-delta*.5
	send_pointer(at,true,5)
	_drag(5,at,delta)
	send_pointer(at+delta,false,5)
	var anchor:=screen*Vector2(.36,.34)
	var gap:=Vector2(88.,0.)
	var spread:Vector2=gap*(game.distance/4.48-1.)
	send_pointer(anchor,true,5)
	send_pointer(anchor+gap,true,6)
	_drag(6,anchor+gap,spread)
	send_pointer(anchor+gap+spread,false,6)
	send_pointer(anchor,false,5)
	await stage_view()
	framing=game.camera.global_transform
	print("CAMERA ",game.camera.global_position," yaw=",game.yaw," arm=",game.distance," height=",game.height_m)
	return check(absf(angle_difference(game.yaw,-.04))<.01 and absf(game.distance-4.48)<.01 and absf(game.height_m-4.05)<.01 \
		and locations_snapshot()==platform and _idle(),"转镜拉近不移动、不误发车")

func _launch()->bool:
	if not _ready_at_track("等待发车") or not check(not sim.done.has(Games.TRAIN),"尚未结算"):return false
	ui.motion_off=false
	var point:=point_of(ui.touch.first)
	if not await click_control(ui.touch.first,"发车"):return false
	send_pointer(point,true,4)
	send_pointer(point,false,4)
	taps+=1
	await settle(3)
	check(ui.page=="" and sim.actor().tasks.size()==1,"刚按下发车，首帧前连按也只派一次",ui.page)
	for i in 20:
		if Games.train_driver(sim)==0:break
		game._process(.05)
	if not check(Games.train_driver(sim)==0 and sim.actor().tasks.size()==1,"真实触屏启动"):return false
	var left:float=sim.actor().remaining
	send_pointer(point,true,3)
	send_pointer(point,false,3)
	taps+=1
	await settle(4)
	return check(sim.actor().tasks.size()==1 and sim.actor().remaining==left and Games.train_driver(sim)==0 \
		and sim.people[1].tasks.is_empty() and ui.page=="" and ui.games_menu.shortcut.disabled and ui.touch.first.disabled,"发车原位连按不加单、不重启、不穿透",ui.page)

func _step()->void:
	game._process(.05)
	if not clipping or samples>=100:return
	samples+=1
	ui.hide()
	game._update_view()
	check(not ui.visible and not game.art.moments.bubble.is_visible_in_tree() and not game.art.ring.visible \
		and game.art.icons.all(func(n):return not n.visible) and AudioServer.is_bus_mute(0) \
		and game.camera.global_transform.is_equal_approx(framing) and locations_snapshot()==platform,"连续取景 "+str(samples))
	if rendered:
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if check(img!=null and img.get_size()==root.size and img.save_png(output.path_join("train-clip-%03d.png"%samples))==OK,"连续帧 "+str(samples)):clips+=1
	ui.show()

func _advance(seconds:float)->bool:
	if not check(Games.train_driver(sim)==0,"采样前仍由 Nobi 驾驶"):return false
	var elapsed:float=Games.TRAIN_TIME-sim.actor().remaining
	for i in roundi((seconds-elapsed)/.05):await _step()
	return check(Games.train_driver(sim)==0 and absf(Games.TRAIN_TIME-sim.actor().remaining-seconds)<.002 \
		and locations_snapshot()==platform and not sim.done.has(Games.TRAIN),"站位稳定，仍在本次行程 "+str(seconds))

# Train 的节点原点在房间原点，必须看实际车身网格。
func _bounds()->AABB:
	var box:=AABB()
	for child:GeometryInstance3D in car.find_children("*","GeometryInstance3D",true,false):
		if not child.is_visible_in_tree():continue
		# 无头的 MultiMesh 节点包围盒可能为空，按原始实例数据记录世界坐标。
		if child is MultiMeshInstance3D:
			var multi:MultiMesh=child.multimesh
			if not multi or not multi.mesh or multi.instance_count==0:continue
			var data:=multi.buffer
			var stride:=int(data.size()/multi.instance_count)
			if stride<12:continue
			var local:=multi.mesh.get_aabb()
			# town.gdshader 的圆角批次用 ±2 标记，着色后外沿为 ±0.5。
			if local==AABB(-2.*Vector3.ONE,4.*Vector3.ONE):
				local=AABB(-.5*Vector3.ONE,Vector3.ONE)
			for index in multi.instance_count:
				var j:=index*stride
				var basis:=Basis(Vector3(data[j],data[j+4],data[j+8]),Vector3(data[j+1],data[j+5],data[j+9]),Vector3(data[j+2],data[j+6],data[j+10]))
				var offset:=Vector3(data[j+3],data[j+7],data[j+11])
				var block:=child.global_transform*Transform3D(basis,offset)*local
				box=box.merge(block) if box.has_volume() else block
		else:
			var part:=child.global_transform*child.get_aabb()
			box=box.merge(part) if box.has_volume() else part
	return box

# 用画面高度归一化，窄屏和长屏共用判据。投影不能代替实拍遮挡复核。
func _projection(tag:String,box:AABB)->void:
	var camera:Camera3D=game.camera
	var screen:=root.get_visible_rect().size
	var pose:={}
	var safe:=Rect2(Vector2.ZERO,screen).grow(-screen.y*.035)
	check(box.has_volume() and box.size.x>1.,tag+" 轨道车有实体范围")
	for j in 8:
		var corner:=box.get_endpoint(j)
		check(not camera.is_position_behind(corner) and safe.has_point(camera.unproject_position(corner)),tag+" 车身离画边有余量",j)
	for i in 2:
		var model:Node3D=game.art.models[i]
		for part:String in ["head","right_hand","left_hand"]:
			var node:Node3D=model.parts[part]
			var point:=camera.unproject_position(node.global_position)
			check(node.is_visible_in_tree() and not camera.is_position_behind(node.global_position) \
				and safe.has_point(point),tag+" "+sim.HEROES[i]+" "+part+" 留在画内",point)
			pose[part+str(i)]=point/screen.y
			# 沿真实触摸射线反查最先命中的部位，另排除前景轨道车挡住动作。
			var acting:=i==0 and ((part=="right_hand" and marks>1) or (part=="left_hand" and marks==3)) \
				or i==1 and part=="right_hand" and marks==4
			if part=="head" or acting:
				# 俯角下头骨轴心的射线会穿过耳朵，取正脸前部，手则取爪心。
				var target:=node.to_global(Vector3(0.,-15.,56.)) if part=="head" else node.global_position
				var hit:Dictionary=game.contact.pick(game,camera.unproject_position(target))
				check(hit.get("id",-1)==i and hit.get("part","")==("face" if part=="head" else "paw") \
					and box.intersects_segment(camera.global_position,target)==null,tag+" 镜头直达 "+sim.HEROES[i]+" "+part,hit)
		var forward:Vector3=model.parts.head.global_basis.z.normalized()
		pose["turn"+str(i)]=forward.dot(camera.global_basis.x)
		check(forward.dot(camera.global_basis.z)>.28,tag+" 能看到脸 "+sim.HEROES[i],forward)
	print("POSE ",marks," ",pose)
	poses.append(pose)
	if marks==2:
		check(poses[0].turn1<0. and pose.turn1>.25,"Bobo 随车从左看到右")
	if marks==3:
		check(pose.turn0<-.55 and pose.turn0<poses[1].turn0-.25,"停靠时 Nobi 转头看 Bobo")
		check(pose.left_hand0.y<poses[1].left_hand0.y-.012,"停靠时 Nobi 抬空爪招呼")
		check(pose.left_hand0.x<pose.head0.x-.085 and pose.left_hand0.x>pose.head1.x+.085,"招呼的左爪在两个头部之间")
	if marks==4:
		var stop:=poses[2]
		check(pose.left_hand0.y>stop.left_hand0.y+.02 and pose.turn0<-.55,"Nobi 收爪仍看着 Bobo")
		check(pose.turn1>.55 and pose.turn1>stop.turn1+.16,"停稳后 Bobo 转向 Nobi")
		check(pose.head1.y<stop.head1.y-.02 and pose.right_hand1.y<stop.right_hand1.y-.04,"回应时头和右爪明显上移")
		check(pose.right_hand1.x>pose.head1.x+.085 and pose.right_hand1.x<pose.head0.x-.085,"回应的右爪在两个头部之间")

func _frame(tag:String,seconds:float)->bool:
	if not await _advance(seconds):return false
	if seconds>=2.:
		check("Bobo" in ui.games_menu.shortcut.text and Games.train_friend(sim,0)==1,"到站提示与回应者一致")
	ui.hide()
	game._update_view()
	await settle(2)
	marks+=1
	if clipping:check(samples==roundi(seconds*20.),tag+" 连拍与关键帧同一时刻",samples)
	check(not ui.visible and not game.art.moments.bubble.is_visible_in_tree() and not game.art.ring.visible and game.art.icons.all(func(n):return not n.visible) \
		and AudioServer.is_bus_mute(0) and not game.eve.audio and not game.music.enabled and not game.chatter.enabled,tag+" 关字静音")
	var hand:Node3D=game.art.models[1].parts.right_hand
	var right:Node3D=game.art.models[0].parts.right_hand
	var hop:float=game.art.models[1].global_position.y-sim.at(1).y
	var box:=_bounds()
	check(game.camera.global_transform.is_equal_approx(framing),tag+" 保持玩家取景")
	_projection(tag,box)
	print("MARK ",marks," ",tag," t=",seconds," x=",car.position.x," bounds=",box," camera=",game.camera.global_position,
		" hand=",hand.global_position," hop=",hop," held=",_held())
	check(car.is_visible_in_tree() and game.art.models[0].is_visible_in_tree() and game.art.models[1].is_visible_in_tree(),tag+" 两只和轨道车可见")
	match marks:
		1:
			resting_hand=hand.transform
			driver_hand=right.transform
			check(car.position.x==0. and not _held(),"起势尚未离站")
		2:check(car.position.x>0. and car.position.x<2. and right.transform!=driver_hand,"启动后车身前进，Nobi 伸手")
		3:check(car.position.x==2. and absf(hop)<.001,"车停在远端，Bobo 尚未跳起")
		4:check(car.position.x==2. and hop>.05 and hand.position.y>resting_hand.origin.y+5.,"停靠期间 Bobo 抬右爪跳起")
	if marks>1:
		if not check(_held(),"手持已购小火车"):return false
		var toy:Node3D=game.art.moments.props.pieces.Train0
		check(toy.global_position.distance_to(right.global_position)<.27 and toy.scale.x>.4,"车在 Nobi 右爪旁")
		if rendered:check(game.camera.is_position_in_frustum(toy.global_position),"手持车入镜")
	if rendered:
		check(game.camera==root.get_camera_3d() and not game.camera.is_position_behind(box.get_center()),"当前镜头朝向实车")
		check(box.has_volume() and box.size.x>1.,"可见车身网格")
		for j in 8:check(game.camera.is_position_in_frustum(box.get_endpoint(j)),tag+" 轨道车完整入镜",j)
		for i in 2:
			var model:Node3D=game.art.models[i]
			for node:Node3D in [model.parts.head,model.parts.right_hand]:
				check(game.camera.is_position_in_frustum(node.global_position),tag+" 头和右爪在镜内 "+sim.HEROES[i])
		var filename:="train-%02d"%marks
		await shot(filename)
		var saved:=Image.load_from_file(output.path_join(filename+".png"))
		if check(saved!=null and not saved.is_empty() and saved.get_size()==root.size,"实拍文件与窗口同尺寸",filename):views+=1
	ui.show()
	game._update_view()
	ui.render()
	await settle(2)
	return true

func _finished(owned:bool)->bool:
	var records:Array=sim.book.filter(func(line):return Games.TRAIN in line)
	print("FINISH owned=",owned," book=",records," receipts=",receipts," money=",sim.bag.money)
	check(sim.done.has(Games.TRAIN) and records.size()==1 and "Nobi" in records[0],"只完成一次")
	check(sim.bag.dump()==(paid if owned else initial) and receipts==[[0,Games.TOY]],"不扣第二次、不重发、不消耗")
	return check(locations_snapshot()==platform,"不改落脚点") and _ready_at_track("退出或重读")

func _ride(owned:bool)->bool:
	platform=locations_snapshot()
	if owned and not await _view():return false
	check(sim.days.night.suggest(sim),"周期邀请与轨道发车同时满足")
	if not await _launch():return false
	clipping=owned and "--review-clip" in OS.get_cmdline_user_args()
	if owned:
		if not await _frame("起步",.15) or not await _frame("行驶",1.3):return false
		if not await _frame("停靠",2.05) or not await _frame("伙伴回应",2.35):return false
	else:
		if not await _advance(2.35):return false
		check(car.position.x==2. and not _held() and sim.bag.quantity(0,Games.TOY)==0,"无玩具存档也能停靠，不凭空拿车")
	if not await _advance(3.8):return false
	check(car.position.x>0. and car.position.x<2.,"返程途中")
	if not await _advance(4.75):return false
	check(car.position.x==0. and not _held(),"归位收回道具")
	for i in 10:await _step()
	if clipping:
		check(samples==100 and clips==(100 if rendered else 0),"五秒连续取样完整")
		print("TRAIN_CLIP fps=20 samples=",samples," frames=",clips)
	if owned:check(game.camera.global_transform.is_equal_approx(framing),"结束时保持玩家镜头")
	ui.motion_off=true
	await stage_view()
	return _finished(owned)

func _resume()->bool:
	var family:int=sim.days.get_instance_id()
	var before:Array=sim.book.duplicate(true)
	game.notification(NOTIFICATION_APPLICATION_PAUSED)
	game.notification(NOTIFICATION_APPLICATION_RESUMED)
	if not check(game.autosave.has_auto() and game.autosave.error=="","挂起写入自动档",game.autosave.error):return false
	if not await click_control(ui.compact,"菜单") or not await button_at("存档与设置") or not await button_at("继续上次"):return false
	await stage_view()
	if not check(sim.days.get_instance_id()!=family and game.autosave.loaded in game.autosave.auto_paths,"续读自动档",game.autosave.loaded):return false
	reloads+=1
	for i in 12:game._process(.05)
	if not check(sim.book==before,"重读不再结算") or not _finished(true):return false
	family=sim.days.get_instance_id()
	if not await _open("时光") or not await tap_exact("读手动存档"):return false
	await stage_view()
	if not check(sim.days.get_instance_id()!=family and game.autosave.loaded==game.user_save and sim.bag.dump()==initial \
		and not sim.done.has(Games.TRAIN),"读回买车前无玩具档"):return false
	reloads+=1
	if not await _open("出发") or not await tap_exact("家里") or not await tap_exact("游戏室"):return false
	return await _travel([0,1,2]) and await _ride(false)

func _journey()->bool:
	if not await start_home():return false
	if not rendered:
		Engine.max_fps=0
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.size=Vector2i(960,720) if "--narrow" in OS.get_cmdline_user_args() else Vector2i(1440,648)
		await settle(4)
	print("SCREEN ",root.size," canvas=",root.get_visible_rect().size," rendered=",rendered)
	game.user_save="user://train_walk.daily.cfg"
	game.autosave.bind(game.user_save,true)
	if not check(not game.autosave.available(game.user_save),"只使用空白隔离档"):return false
	game.autosave.begin(game,true)
	car=game.art.rooms.get_node("Train")
	initial=sim.bag.dump().duplicate(true)
	sim.bag.purchased.connect(func(who,item):receipts.append([who,item]))
	if not check(sim.selected==0 and sim.people.all(func(p):return p.zone==0) and sim.bag.quantity(0,Games.TOY)==0,"从街上空手出发"):return false
	await stage_view()
	if not await _open("编队") or not await tap_exact("Bobo") or not await _close():return false
	if not await _travel([0]):return false
	if not await _open("时光") or not await tap_exact("手动保存") or not await _close():return false
	if not check(FileAccess.file_exists(game.user_save),"留下无玩具对照档"):return false
	return await _buy() and await _ride(true) and await _resume()

func run()->void:
	AudioServer.set_bus_mute(0,true)
	check(await _journey(),"走完全程")
	await end_home()
	check(walks==3 and reloads==2 and marks==4 and views==(4 if rendered else 0) and swipes>0,"行程、读档、取帧与滑动完整")
	print("TRAIN_WALK ",checks," checks, ",failed," failures, ",walks," walks, ",reloads," reloads, ",marks," marks, ",views," views, ",taps," taps, ",swipes," swipes")
	quit(int(failed>0))
