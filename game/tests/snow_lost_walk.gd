extends "res://tests/family_touch_driver.gd"
## N08。只给隔离日常档准备非空库存、日历和同行队伍。五只从街上出生点走回家，
## 出发、分队、调查和读写进度全走触屏。无头只核对取帧时点，不产出盲审图片。
const Lost=preload("res://snow_street/family_lost.gd")
const START:="帮 Bibi 找书签"
const GIVE:="把书签交还给 Bibi"
# --lost-clip 从原第 04 帧开始，沿用 05、06 和接稳后的一秒内的真实更新。
const CLIP_FPS:=20
const CLIP_FIRST:=15 # 0.75 秒
const CLIP_LENGTH:=48 # 最后一帧 3.10 秒
var clipping:=false
var samples:=0
var clip_steps:=0
var clip_frames:=0
var clip_last:float
var clip_hands:Array[Vector3]=[]
var clip_holder:=-1
var clip_swaps:=0
var clip_screen:Rect2
var stock:Array
var walks:=0
var reloads:=0
var marks:=0
var views:=0
var exchange_view:Transform3D
var exchange_offset:float
var last_progress:=-INF
var settled_card:Vector3
var previous_card:Vector3
var borrowed:Node3D

func _track_pass()->float:
	var props=game.art.moments.props
	var cards:Array=props.used.filter(func(piece):return piece in [props.pieces.get("Souvenir0"),props.pieces.get("Souvenir2")])
	if not check(cards.size()==1,"交还全程只见一张书签",cards):return 0.
	check(cards[0]==borrowed and borrowed.is_visible_in_tree(),"始终传递同一个节点")
	for key:String in props.pieces:
		if key.begins_with("Souvenir") and props.pieces[key]!=borrowed:
			check(not props.pieces[key].visible,"道具池无第二枚残像")
	var point:Vector3=cards[0].global_position
	var holder:=0 if borrowed==props.pieces.Souvenir0 else 2
	check(_nearest(game.art.models[holder],point)<.22,"每 50 毫秒仍在持有人爪边",holder)
	var axis:Vector3=sim.at(0).direction_to(sim.at(2))
	var travel:=point.distance_to(previous_card)
	check((point-previous_card).dot(axis)>=-.001 and travel<.1,"每 50 毫秒检查不回跳、不瞬移",point)
	previous_card=point
	return travel

func _edge_gap(card:Node3D,paw:Vector3,side:int)->float:
	var local:=card.to_local(paw)
	return paw.distance_to(card.to_global(Vector3(side*.262,clampf(local.y,0.,.374),0.)))

func _clip_sample(start:float,card_step:float)->void:
	var tick:=CLIP_FIRST+samples
	var t:float=sim.time-start
	var camera:Camera3D=game.camera
	if samples==0:clip_screen=root.get_visible_rect()
	elif check(absf(t-clip_last-1./CLIP_FPS)<.000001,"连拍相邻帧实走 50 毫秒",[samples,clip_last,t]):
		clip_steps+=1
	clip_last=t
	check(absf(t-tick/float(CLIP_FPS))<.000001 and sim.days.habits.lost.step==Lost.DONE \
		and sim.days.habits.lost._shown_at==start,"连拍同一次归还、无跳帧",[samples,t])
	check(not ui.motion_off and not ui.visible and not game.art.ring.visible and AudioServer.is_bus_mute(0) \
		and not game.eve.audio and not game.music.enabled and not game.chatter.enabled,"连拍全程关字静音、正常动效",samples)
	check(root.get_visible_rect()==clip_screen and exchange_view.is_equal_approx(camera.global_transform) \
		and is_equal_approx(exchange_offset,camera.h_offset),"连拍沿用递出机位",samples)
	if not check(is_instance_valid(borrowed) and borrowed.is_visible_in_tree() \
		and camera.is_position_in_frustum(borrowed.global_position),"连拍原件在画内",samples):return
	var hands:Array[Vector3]=[]
	var travel:=0.
	for i in [0,2]:
		var model:Node3D=game.art.models[i]
		check(model.is_visible_in_tree() and camera.is_position_in_frustum(model.parts.head.global_position),"连拍双方同框 "+sim.HEROES[i],samples)
		for hand:Node3D in [model.parts.left_hand,model.parts.right_hand]:
			var p:=hand.global_position
			check(hand.is_visible_in_tree() and camera.is_position_in_frustum(p),"连拍手在画内 "+sim.HEROES[i],samples)
			if samples>0:travel=maxf(travel,p.distance_to(clip_hands[hands.size()]))
			hands.append(p)
	check(travel<.1,"四只手逐帧无瞬移",[samples,travel])
	# 递出和收回的运动段都要逐帧前进。两爪共同捏住时允许停留，但不能因换槽跳位。
	if (tick>19 and tick<=31) or (tick>35 and tick<=48):
		check(travel>.001 and card_step>.001,"移动中手和书签均未停帧",[samples,travel,card_step])
	elif samples>0:
		check(card_step<.001,"起手、交接及捧稳时书签不跳位",[samples,card_step])
	clip_hands=hands
	# Nobi 左手交右边，Bibi 右手接左边。1.55–1.75 秒两边同时接触，
	# 1.60 秒起由 Bibi 持有。按实际时钟判定，避免累计误差把边界提前一帧。
	var n_gap:=_edge_gap(borrowed,hands[0],1)
	var b_gap:=_edge_gap(borrowed,hands[3],-1)
	var pieces:Dictionary=game.art.moments.props.pieces
	var holder:=0 if pieces.get("Souvenir0")==borrowed else 2
	check(pieces.get("Souvenir"+str(holder))==borrowed and holder==(0 if t<1.6 else 2),"交接前后持有人正确",[samples,t,holder])
	if samples>0 and holder!=clip_holder:
		clip_swaps+=1
		check(clip_holder==0 and holder==2 and tick in [32,33],"仅在交接时换手",[samples,t])
	clip_holder=holder
	if tick>=31 and tick<=35:check(maxf(n_gap,b_gap)<.066,"交接前后双爪同时贴住两边",[samples,n_gap,b_gap])
	print("LOST_SAMPLE ",samples," t=",t," holder=",holder," card=",borrowed.global_position," card_step=",card_step," hand_step=",travel," gaps=",Vector2(n_gap,b_gap))
	if rendered:
		await shot("lost-clip-%03d"%samples)
		clip_frames+=1
	samples+=1

func click_control(control:Control,item:String,touch_index:=1)->bool:
	if not await super.click_control(control,item,touch_index):return false
	taps+=1
	return true

func _inventory()->Array:
	return [sim.bag.dump(),sim.days.ledger.dump(),sim.days.purse.save(),
		sim.days.furniture.save(),sim.days.placed,sim.days.kitchen.save()].duplicate(true)

func _state(step:int,tag:String)->bool:
	var lost=sim.days.habits.lost
	var lines:Array=[]
	for page in sim.days.diary.pages.values():
		for line in page.lines:
			if line.kind=="失物招领":lines.append(line)
	var unchanged:=_inventory()==stock
	print("STATE ",tag," ",lost.save()," diary=",lines.size()," inventory_equal=",unchanged)
	check(unchanged,tag+" 随身包、冰箱、收藏、钱和家具不变")
	check(lines.size()==1 and lines[0].who==[0,2] if step==Lost.DONE else lines.is_empty(),tag+" 只在交还时记一次日记",lines)
	return check(lost.step==step and lost.finder==(-1 if step==Lost.IDLE else 0) \
		and lost.witness==(-1 if step<Lost.TABLE else 1),tag+" 进度及归属",lost.save())

func _line_has(words:String)->bool:
	for line:Label in ui.content.find_children("*","Label",true,false):
		if line.is_visible_in_tree() and words in line.text:return true
	return false

func _open(page:String)->bool:
	if not check(ui.page=="" and not ui.expanded,"从场景打开 "+page,ui.page):return false
	if not await click_control(ui.compact,"菜单"):return false
	if not check(ui.expanded and ui.drawer.drawer.visible,"抽屉展开"):return false
	if not await click_control(ui.tools[ui.PAGES.find(page)],page):return false
	return check(ui.page==page and not ui.expanded,"进入 "+page,ui.page)

func _mood()->bool:
	if not await _open("生活"):return false
	if not await tap_exact("身边") or not await tap_exact("伙伴心情"):return false
	return check(ui.page=="伙伴心情","进入正式伙伴页",ui.page)

func _close()->bool:
	if not await button_at("收起"):return false
	await stage_view()
	return check(ui.page=="" and not ui.expanded and not ui.panel.visible and ui.compact.is_visible_in_tree(),"收起后回到场景")

func _walk(place:String)->bool:
	var group:Array=sim.team(sim.selected).duplicate()
	var start:=locations_snapshot()
	if not await _open("出发") or not await tap_exact("家里") or not await tap_exact(place):return false
	if not check(ui.page=="" and group.all(func(i):return not sim.people[i].tasks.is_empty()),"实点派出本队 "+place):return false
	var steps:=0
	for i in 1200:
		game.tick(.07)
		sim.update(.07,Vector2.ZERO,true)
		if sim.actor().moving:steps+=1
		if group.all(func(j):return sim.people[j].tasks.is_empty() and not sim.people[j].moving):break
	await stage_view()
	var spot:Array=sim.Plan.PLACES[place]
	var target:=Vector2(spot[1],spot[2])
	print("WALK ",place," group=",group," steps=",steps," from=",start," to=",locations_snapshot())
	for i in 5:
		var p:Dictionary=sim.people[i]
		if i in group:
			check(p.zone==1 and p.tasks.is_empty() and not p.moving and p.p.distance_to(target)<2.6,sim.HEROES[i]+" 抵达 "+place)
		else:check([p.zone,p.p]==start[i],"不拉走另一队 "+sim.HEROES[i])
	walks+=1
	return check(steps>0 and sim.actor().p.distance_to(target)<.16,"领队步行到场 "+place,sim.actor().p)

func _cleared(tag:String)->bool:
	var props=game.art.moments.props
	for key:String in props.pieces:
		if key.begins_with("Souvenir") or key.begins_with("Storybook"):
			var item:Node3D=props.pieces[key]
			if not check(not item.visible and item not in props.used,tag+" 清掉 "+key):return false
	return true

func _reload(step:int,tag:String,from_background:=false)->bool:
	var before:Dictionary=sim.days.habits.lost.save()
	var family:int=sim.days.get_instance_id()
	var teams:=team_snapshot()
	var who:int=sim.selected
	var here:=locations_snapshot()
	if from_background:
		if not check(game.autosave.has_auto() and game.autosave.error.is_empty(),"挂起保存成功",game.autosave.error):return false
		if not await click_control(ui.compact,"菜单") or not await button_at("存档与设置") or not await button_at("继续上次"):return false
	else:
		if not await _open("时光") or not await tap_exact("手动保存"):return false
		if not check(FileAccess.file_exists(game.user_save) and not game.confirming_save(),tag+" 写入独立手动档"):return false
		if not await tap_exact("读手动存档"):return false
	await stage_view()
	reloads+=1
	var expected:Array=game.autosave.auto_paths if from_background else [game.user_save]
	check(ui.page=="" and family!=sim.days.get_instance_id() and game.autosave.loaded in expected,tag+" 读回新对象",game.autosave.loaded)
	check(before==sim.days.habits.lost.save() and sim.teams==teams and sim.selected==who,tag+" 线索、分队与领队重读一致")
	for i in 5:
		check(sim.people[i].zone==here[i][0] and sim.people[i].p.distance_to(here[i][1])<.001,tag+" 重读原地 "+sim.HEROES[i])
	return _state(step,tag) and _cleared(tag)

func _drag_view(index:int,point:Vector2,delta:Vector2)->void:
	var drag:=InputEventScreenDrag.new()
	drag.index=index
	drag.position=point+delta
	drag.relative=delta
	root.push_input(drag,true)

# 普通场景单指转镜和双指拉近。避开挡在前排的伙伴，保留实际镜头碰撞和玩家控制。
func _view(yaw:float,arm:float,height:float)->bool:
	var size:=root.get_visible_rect().size
	var delta:=Vector2((game.yaw-yaw)/.007,(game.height_m-height)/.012)
	var at:=size*Vector2(.5,.33)-delta*.5
	var before:=locations_snapshot()
	send_pointer(at,true,5)
	_drag_view(5,at,delta)
	send_pointer(at+delta,false,5)
	var anchor:=size*Vector2(.36,.34)
	var gap:=Vector2(88.,0.)
	var spread:Vector2=gap*(game.distance/arm-1.)
	send_pointer(anchor,true,5)
	send_pointer(anchor+gap,true,6)
	_drag_view(6,anchor+gap,spread)
	send_pointer(anchor+gap+spread,false,6)
	send_pointer(anchor,false,5)
	await stage_view()
	print("PROBE view ",game.yaw," ",game.height_m," ",game.distance," camera=",game.camera.position)
	return check(absf(angle_difference(game.yaw,yaw))<.01 and absf(game.distance-arm)<.01 \
		and absf(game.height_m-height)<.01 and locations_snapshot()==before and sim.actor().tasks.is_empty(),"触摸转镜拉近，不派发移动")

func _nearest(model:Node3D,point:Vector3)->float:
	return minf(point.distance_to(model.parts.left_hand.global_position),point.distance_to(model.parts.right_hand.global_position))

# 从相机沿头部网格顶点投到纸面，捕捉头或垂耳盖住纸卡的反例。
# 只检验现场网格和机位，实际轮廓、材质及遮挡仍需复看关字图。
func _head_clear(tag:String,i:int,card:Node3D)->void:
	var mesh:MeshInstance3D=game.art.models[i].parts.head.get_child(0)
	var eye:=card.to_local(game.camera.get_camera_transform().origin)
	var to_card:=card.global_transform.affine_inverse()*mesh.global_transform
	var total:=0
	var blocked:=0
	for surface in mesh.mesh.get_surface_count():
		var vertices:PackedVector3Array=mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		total+=vertices.size()
		for vertex in vertices:
			var local:=to_card*vertex
			if local.z<0. or local.z>=eye.z:continue
			var at:=eye.lerp(local,eye.z/(eye.z-local.z))
			if absf(at.x)<.262 and at.y>0. and at.y<.374:blocked+=1
	print("BLOCK ",tag," ",i," verts=",blocked,"/",total)
	check(eye.z>0. and total>0 and blocked==0,tag+" 头部顶点未遮住纸面 "+sim.HEROES[i],blocked)

# 从现场 Tableware/Souvenir 的实例外接框量取，原点在底边，宽 .524、高 .374。
# 手掌中心距纸边不超过一只豆豆手的半径，不能只检查离角色根点多近。
func _grip_view(tag:String,card:Node3D)->void:
	var cam:Camera3D=game.camera
	var screen:=root.get_visible_rect()
	var left:=card.to_global(Vector3(-.262,.15,0.))
	var right:=card.to_global(Vector3(.262,.15,0.))
	var width:=cam.unproject_position(left).distance_to(cam.unproject_position(right))
	var bottom:=cam.unproject_position(card.global_position)
	var top:=cam.unproject_position(card.to_global(Vector3(0.,.374,0.)))
	print("CARD ",tag," id=",card.get_instance_id()," width=",width/screen.size.y," bottom=",bottom," top=",top)
	check(width>screen.size.y*(.073 if screen.size.aspect()<1.6 else .115),tag+" 两手间的纸面有足够宽度",width)
	for i in [0,2]:
		var model:Node3D=game.art.models[i]
		var head:Vector3=model.parts.head.global_position
		var center:=cam.unproject_position(head)
		var foot:=cam.unproject_position(model.global_position)
		var radius:=center.distance_to(cam.unproject_position(head+cam.global_basis.x*.48))
		var gap:=foot.y-bottom.y
		print("FACE ",tag," ",i," center=",center," radius=",radius," ground_gap=",gap)
		_head_clear(tag,i,card)
		check(screen.grow(-radius).has_point(center),tag+" 脸部完整留在画内 "+sim.HEROES[i],center)
		if (i==2 and tag=="递出") or (i==0 and tag=="交还"):continue
		if tag!="接住":check(gap>0.,tag+" 书签下沿高于脚底投影",gap)
		# 05 是左侧 Bibi 的右手接左边、右侧 Nobi 的左手递右边。04 和 06 各自双手捧。
		var edges:=[-1,1] if tag!="接住" else ([1] if i==0 else [-1])
		for side:int in edges:
			var hand:int=-side if tag=="接住" else side
			var paw:Vector3=model.parts.left_hand.global_position if hand<0 else model.parts.right_hand.global_position
			var local:=card.to_local(paw)
			var dist:=_edge_gap(card,paw,side)
			var px:=cam.unproject_position(paw)
			print("CONTACT ",tag," ",i," side=",side," local=",local," dist=",dist," px=",px)
			check(dist<.066 and (px.x-bottom.x)*side>0.,tag+" 手贴纸边 "+sim.HEROES[i],dist)

func _projection(tag:String,point:Vector3)->void:
	var camera:Camera3D=game.camera
	var px:=camera.unproject_position(point)
	var n:Node3D=game.art.models[0]
	var b:Node3D=game.art.models[2]
	var from:=camera.unproject_position(n.global_position)
	var to:=camera.unproject_position(b.global_position)
	var axis:=from.direction_to(to)
	var span:=from.distance_to(to)
	var progress:=(px-from).dot(axis)/span
	var gap:=INF
	for i in [1,3,4]:
		var other:Node3D=game.art.models[i]
		check(other.is_visible_in_tree(),tag+" 旁观伙伴仍在场 "+sim.HEROES[i])
		# Yesbi 的叶片和身体共用根节点，不取不存在的 head 关节。
		var top:Vector3=other.root_joint.global_position if i==4 else other.parts.head.global_position
		var center:=camera.unproject_position(top)
		var base:=camera.unproject_position(other.global_position)
		var distance:=px.distance_to(Geometry2D.get_closest_point_to_segment(px,center,base))
		gap=minf(gap,distance/span)
	print("TRACK ",tag," from=",from," to=",to," card=",px," progress=",progress," other_gap=",gap," offset=",camera.h_offset)
	check(gap>.55,tag+" 书签避开旁人头身投影",gap)
	if tag=="递出":
		exchange_view=camera.global_transform
		exchange_offset=camera.h_offset
		previous_card=point
		check(absf(progress)<.2,"递出前在寻找者身前",progress)
		var bystander:Vector3=sim.at(1)+Vector3.UP*.34*game.art.RATIO[1]
		check(not sim.days.habits.lost._clear_pass(game,bystander-camera.global_basis.x,bystander+camera.global_basis.x),"穿过 Bobo 的路径不允许递送")
	else:
		check(exchange_view.is_equal_approx(camera.global_transform) and is_equal_approx(exchange_offset,camera.h_offset),tag+" 交还三帧同机位")
		check(progress>last_progress,tag+" 单向移向失主",progress)
		if tag=="接住":check(progress>.5 and progress<.7,"已跨过两只中线",progress)
		if tag=="交还":
			settled_card=point
			check(progress>.93 and progress<1.35 and px.y>camera.unproject_position(b.parts.head.global_position).y,"落在 Bibi 身侧且低于头部",progress)
	last_progress=progress

func _frame(step:int,tag:String,elapsed:float,capture:=true)->bool:
	if not _state(step,tag):return false
	# 只推进正式场景时钟，既不摆人物或道具，也不向绘制层注入测试动作。
	var start:float=sim.days.habits.lost._shown_at
	if tag=="指认":
		if not check(start==-INF and find_exact("查看冰箱")!=null,"到冰箱才可调查，不重播餐桌动作"):return false
		start=sim.time
	elif not check(is_finite(start),tag+" 仍在实际动作内"):return false
	var here:=locations_snapshot()
	ui.motion_off=false
	for i in roundi((elapsed-(sim.time-start))/.05):
		game._process(.05)
		if tag in ["接住","交还"]:
			var card_step:=_track_pass()
			if clipping:await _clip_sample(start,card_step)
	ui.hide()
	game._update_view()
	await settle(2)
	if capture:marks+=1
	check(sim.time-start>=elapsed-.001 and sim.time-start<=elapsed+.001 and here==locations_snapshot() and sim.days.habits.lost.step==step,tag+" 取帧时位置和进度未变")
	check(not ui.visible and not game.art.ring.visible and AudioServer.is_bus_mute(0) \
		and not game.eve.audio and not game.music.enabled and not game.chatter.enabled,tag+" 关字静音")
	var participants:=[0,1] if step==Lost.TABLE else ([0,2] if step==Lost.DONE else [0])
	for i in participants:
		var model:Node3D=game.art.models[i]
		check(model.is_visible_in_tree() and game.camera.is_position_in_frustum(model.parts.head.global_position),tag+" 头部在视锥内 "+sim.HEROES[i])
	var props=game.art.moments.props
	var cards:Array=[]
	for key:String in props.pieces:
		if key.begins_with("Souvenir") and props.pieces[key].is_visible_in_tree():cards.append(key)
	if tag=="指认":
		check(game.camera.is_position_in_frustum(Lost.MAGNET) and game.camera.position.x<Lost.MAGNET.x,"指认时磁贴和冰箱正面同框")
		_reply(0,Lost.MAGNET,tag)
	elif step==Lost.FRIDGE:
		var fridge:Array=sim.Plan.PLACES["冰箱"]
		var dir:Vector2=Vector2(fridge[1],fridge[2])-sim.actor().p
		check(absf(angle_difference(game.art.models[0].rotation.y,atan2(dir.x,dir.y)))<.05,"在餐桌转向冰箱")
	var expected:Array=["Souvenir0"] if step==Lost.FOUND or tag=="递出" else (["Souvenir2"] if step==Lost.DONE else [])
	check(cards==expected,tag+" 场景临时纸卡持有人",cards)
	print("MARK " if capture else "CHECKPOINT ",marks," ",tag," t=",sim.time-start," p=",sim.actor().p," camera=",game.camera.position," cards=",cards)
	for i in participants:
		var model:Node3D=game.art.models[i]
		var front:float=model.global_basis.z.normalized().dot(game.camera.global_basis.z)
		if capture or tag in ["询问","指向","磁贴"]:check(front>.1,tag+" 正面或侧面 "+sim.HEROES[i],front)
		print("HAND ",i," front=",front," l=",model.parts.left_hand.global_position," r=",model.parts.right_hand.global_position)
	if step==Lost.TABLE:
		check(props.pieces.has("Storybook0") and props.pieces.Storybook0.is_visible_in_tree() \
			and game.camera.is_position_in_frustum(props.pieces.Storybook0.global_position),"询问时打开书，未出现书签")
		var book:Node3D=props.pieces.Storybook0
		var normal:=book.global_basis.y.normalized()
		var toward:=book.global_position.direction_to(game.camera.get_camera_transform().origin)
		print("PAGES normal=",normal.dot(toward)," at=",book.global_position," px=",game.camera.unproject_position(book.global_position))
		check(normal.dot(toward)>.45,"两页摊开朝向视线",normal.dot(toward))
		_reply(1,book.global_position,"回应")
	if not cards.is_empty():
		var card:Node3D=props.pieces[cards[0]]
		if tag=="磁贴":borrowed=card
		check(card==borrowed,tag+" 从取下到交还都复用同一枚")
		var point:=card.global_position
		check(game.camera.is_position_in_frustum(point),tag+" 书签在视锥内")
		print("PROP ",tag," at=",point," px=",game.camera.unproject_position(point))
		var n:Node3D=game.art.models[0]
		var b:Node3D=game.art.models[2]
		var n_gap:=_nearest(n,point)
		var b_gap:=_nearest(b,point)
		print("GRIP ",tag," Nobi=",n_gap," Bibi=",b_gap)
		if step==Lost.DONE:
			_grip_view(tag,card)
			_projection(tag,point)
		match tag:
			"磁贴":check(point.distance_to(Lost.MAGNET)<.02 and n_gap>.4,"先在冰箱磁贴下露出，尚未拿在手里")
			"找到":check(n_gap<.22 and point.distance_to(Lost.MAGNET)>.55,"书签从磁贴转入寻找者手中")
			"递出":check(n_gap<.22 and b_gap>.4,"交还起手时仍在寻找者手中")
			"接住":check(b_gap<.28 and n_gap<.36 and b_gap<n_gap,"双爪间接过，已靠向失主")
			"交还":check(b_gap<.22 and n_gap>.4,"失主捧住，寻找者松手")
	if clipping and tag=="递出":await _clip_sample(start,0.)
	if capture and rendered:
		await shot("lost-%02d"%marks)
		views+=1
	if tag=="接住":
		ui.motion_off=true
		game._update_view()
		var card:Node3D=props.pieces.Souvenir2
		check(card.is_visible_in_tree() and not props.pieces.Souvenir0.visible and _nearest(game.art.models[2],card.global_position)<.22 \
			and _nearest(game.art.models[0],card.global_position)>.4,"关动效直接交到失主手边，无中途悬停")
		ui.motion_off=false
		game._update_view()
		check(previous_card.is_equal_approx(card.global_position),"恢复动效不重开交还")
	if tag=="交还":
		for i in 20:
			game._process(.05)
			if clipping and samples<CLIP_LENGTH:
				await _clip_sample(start,_track_pass())
			check(props.pieces.Souvenir2==borrowed and _nearest(game.art.models[2],settled_card)<.22,"仍是递出的原件，靠在 Bibi 手边")
			check(props.pieces.Souvenir2.is_visible_in_tree() and not props.pieces.Souvenir0.visible \
				and settled_card.is_equal_approx(props.pieces.Souvenir2.global_position),"交还后再看一秒，主控空手、失主拿稳")
	# 同一动作的几个检查点之间保持原场景及动态设置。
	if tag in ["磁贴","递出","接住"]:return true
	ui.motion_off=true
	ui.show()
	game._update_view()
	await settle(2)
	if tag=="询问":
		check(props.pieces.Storybook0.is_visible_in_tree() and not props.pieces.has("Souvenir0"),"减动询问仍拿书，未取纸签")
		_reply(1,props.pieces.Storybook0.global_position,"减动回应")
	if tag=="指认":
		_reply(0,Lost.MAGNET,"减动指认")
		check(here==locations_snapshot() and sim.days.habits.lost._shown_at==-INF,"减动指认不重开动作、不挪人")
		return _cleared(tag)
	return true

func _reply(i:int,target:Vector3,tag:String)->void:
	var m:Node3D=game.art.models[i]
	var left:Vector3=m.parts.left_hand.global_position
	var right:Vector3=m.parts.right_hand.global_position
	var paw:=left if left.y>right.y else right
	var camera:Camera3D=game.camera
	var px:=camera.unproject_position(paw)
	var head:=camera.unproject_position(m.parts.head.global_position)
	var at:=camera.unproject_position(target)
	var radius:=head.distance_to(camera.unproject_position(m.parts.head.global_position+camera.global_basis.x*.43))
	print("REPLY ",tag," separation=",px.distance_to(head)/radius," left=",left," right=",right," head=",head," paw=",px," target=",at," screen=",root.get_visible_rect().size)
	check(camera.is_position_in_frustum(paw) and absf(left.y-right.y)>.1,tag+" 单爪抬起在画内")
	check(px.distance_to(head)>.85*radius,tag+" 举爪投影离开脸中央")
	check((px.x-head.x)*(at.x-px.x)>0.,tag+" 举爪在脸和目标之间")

func _switch(i:int)->bool:
	if not await click_control(ui.compact,"菜单") or not await click_control(ui.roster[i],sim.HEROES[i]):return false
	await stage_view()
	return check(sim.selected==i and not ui.expanded,"切换领队 "+sim.HEROES[i])

func _abandon()->bool:
	if not await _mood() or not await tap_exact(START) or not await tap_exact("问问 Bobo"):return false
	game._process(.05)
	await stage_view()
	if not await tap_exact("放弃寻物") or not await tap_exact("保留线索"):return false
	if not _state(Lost.TABLE,"撤销放弃"):return false
	if not await tap_exact("放弃寻物") or not await tap_exact("确认放弃"):return false
	await stage_view()
	if not _state(Lost.IDLE,"确认放弃") or not _cleared("放弃"):return false
	check(sim.days.habits.lost.save().is_empty() and find_exact(START)!=null and find_exact("继续找")==null,"放弃清干净")
	return await _close()

func _search()->bool:
	var narrow:=root.get_visible_rect().size.aspect()<1.6
	if not await _view(3.09,2.24 if narrow else 1.96,2.22):return false
	if not await _mood() or not await tap_exact(START):return false
	if not _state(Lost.ASK,"重新接下"):return false
	check(find_exact("问问 Bibi")==null and find_exact("问问 Nobi")==null,"不能问失主和自己")
	if not await tap_exact("问问 Bobo"):return false
	check(_line_has("沙发") and _line_has("餐桌"),"现场证词提供两处线索")
	if not await _frame(Lost.TABLE,"询问",1.05) or not await _close():return false
	if not await _open("编队") or not await tap_exact("各自行动") or not await _close():return false
	check(sim.teams==[[0],[1],[2],[3],[4]],"实际分队")
	for place:String in ["沙发","冰箱","餐桌"]:
		if not await _walk(place) or not await _mood() or not await tap_exact("查看"+place):return false
		if place=="餐桌":break
		check(_line_has("毯子" if place=="沙发" else "先去餐桌"),"找错有具体提示 "+place)
		await stage_view()
		if not _cleared("误查"+place):return false
		if not _state(Lost.TABLE,"误查"+place) or not await _close():return false
	check(_line_has("冰箱门") and find_exact("查看冰箱")==null,"便签指向冰箱，不能隔空查找")
	if not await _frame(Lost.FRIDGE,"指向",.75,false) or not await tap_exact("稍后再找"):return false
	check(sim.days.habits.lost.paused and find_exact("查看餐桌")==null,"暂离后暂停调查")
	if not await _close() or not await _switch(1):return false
	if not await _reload(Lost.FRIDGE,"分队暂离重进") or not await _mood():return false
	if not await tap_exact("继续找"):return false
	check(_line_has("切回 Nobi") and find_prefix("查看")==null,"其他领队不能接管线索")
	if not await _close() or not await _switch(0) or not await _walk("冰箱"):return false
	# 餐桌距真冰箱超过十一米。保留原朝向检查，走到门前再从侧面拍空手指认。
	if not await _view(-2.02,2.1,.93) or not await _mood():return false
	await stage_view()
	if not await _frame(Lost.FRIDGE,"指认",0.) or not await _close():return false
	if not check(sim.days.habits.lost.pose(game,0).is_empty(),"收起调查页不再指认"):return false
	if not await _view(-.17,2.2,1.98):return false
	if not await _mood():return false
	var old_pick:Callable=ui.habits_menu._search.bind(ui,ui.habits_menu.generation,"冰箱")
	if not await tap_exact("查看冰箱"):return false
	check(_line_has("找到雪兔书签") and find_exact("查看冰箱")==null and find_exact(GIVE)==null,"只找到一次，不能远程归还")
	if not await _frame(Lost.FOUND,"磁贴",.55,false) or not await _frame(Lost.FOUND,"找到",1.2):return false
	# 留住这一代按钮的实际业务回调。读档回到同页时，新按钮仍可用，旧代不能暂停或取第二次。
	var old_pause:Callable=ui.habits_menu._search.bind(ui,ui.habits_menu.generation,"pause")
	check(find_exact("稍后再找")!=null,"挂起前仍可暂离")
	game.notification(NOTIFICATION_APPLICATION_PAUSED)
	game.notification(NOTIFICATION_APPLICATION_RESUMED)
	await stage_view()
	if not _cleared("拾取时挂起"):return false
	if not _state(Lost.FOUND,"后台恢复") or not await _close():return false
	if not await _reload(Lost.FOUND,"找到未还",true) or not await _mood():return false
	old_pick.call()
	old_pause.call()
	await stage_view()
	if not check(not sim.days.habits.lost.paused and find_exact("稍后再找")!=null and find_exact("查看冰箱")==null,"读档回访旧查看、暂离按钮失效"):return false
	if not _cleared("旧按钮") or not _state(Lost.FOUND,"旧按钮"):return false
	if not await tap_exact("稍后再找") or not await _close() or not await _switch(1):return false
	if not await _mood() or not await tap_exact("继续找"):return false
	check(find_exact(GIVE)==null and _line_has("切回 Nobi"),"找到后换人无权交还")
	if not _state(Lost.FOUND,"拾取换人") or not _cleared("拾取换人"):return false
	return await _close() and await _switch(0)

func _return_once()->bool:
	# 在伙伴页打开前用原有触摸操作靠近。窄屏多留一点距离，保留 Bibi 的脸和外侧手。
	var narrow:=root.get_visible_rect().size.aspect()<1.6
	if not await _walk("客厅") or not await _view(-2.66 if narrow else -2.69,3.32 if narrow else 2.04,2.46 if narrow else 1.68) or not await _mood():return false
	var stale:Callable=ui.habits_menu._search.bind(ui,ui.habits_menu.generation,"return")
	if not check(find_exact(GIVE)!=null,"暂离前可以交还"):return false
	if not await tap_exact("稍后再找") or not await tap_exact("继续找"):return false
	stale.call()
	if not _state(Lost.FOUND,"恢复后旧交还按钮"):return false
	var give:=find_exact(GIVE)
	if not check(give!=null and await scroll_to(give,GIVE),"靠近 Bibi 出现归还操作"):return false
	var pos:=visible_rect(give).get_center()
	var here:=locations_snapshot()
	var manual_view:=[game.yaw,game.distance,game.height_m,game.tilt]
	if not check(visible_rect(give).has_point(pos),"归还触点在屏内"):return false
	# 同一位置两指相继松开，再补一次连点，不能重复记账。
	send_pointer(pos,true,3)
	await settle(2)
	send_pointer(pos,true,4)
	send_pointer(pos,false,3)
	await settle(2)
	send_pointer(pos,false,4)
	taps+=2
	await settle(5)
	check(_line_has(Lost.ENDING) and find_exact(GIVE)==null,"交还后说明来由并收掉操作")
	if not await _frame(Lost.DONE,"递出",.75) or not await _frame(Lost.DONE,"接住",1.75):return false
	if not await _frame(Lost.DONE,"交还",2.8):return false
	send_pointer(pos,true,3)
	send_pointer(pos,false,3)
	taps+=1
	await settle(4)
	if not _state(Lost.DONE,"原位连点"):return false
	check(here==locations_snapshot() and sim.actor().tasks.is_empty() and not sim.manual,"归还连点未穿透、队友没移动")
	check(manual_view==[game.yaw,game.distance,game.height_m,game.tilt],"归还和减动切换保留手动镜头")
	game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await stage_view()
	if not _cleared("交还后失焦") or not _state(Lost.DONE,"交还后失焦"):return false
	if not await _close() or not _cleared("退出伙伴页"):return false
	if not await _switch(1) or not _cleared("交还中换人"):return false
	if not await _switch(0) or not _cleared("切回不重演交还"):return false
	if not await _reload(Lost.DONE,"结局重进") or not await _mood():return false
	stale.call()
	await stage_view()
	if not _state(Lost.DONE,"重读后旧交还按钮"):return false
	check(find_exact(GIVE)==null and find_exact(START)==null and find_exact("放弃寻物")==null,"重进不能重领、重还或撤销")
	check(game.art.moments.props.used.is_empty(),"重进不重播临时物件")
	if not await _close():return false
	return _state(Lost.DONE,"退出")

func _journey()->bool:
	if not await start_home():return false
	if not rendered:
		Engine.max_fps=0
		# 还原正式手机的画布缩放。物理屏高小于 800 时不能把逻辑界面裁掉。
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.size=Vector2i(960,720) if "--narrow" in OS.get_cmdline_user_args() else Vector2i(1440,648)
		await settle(4)
	print("SCREEN ",root.size," canvas=",root.get_visible_rect().size," rendered=",rendered)
	sim.date=28
	sim.minutes=780.
	sim.teams=[[0,1,2,3,4]]
	game.user_save="user://lost_walk.daily.cfg"
	game.autosave.bind(game.user_save,true)
	if not check(not game.autosave.available(game.user_save),"只用空白隔离日常槽"):return false
	game.autosave.begin(game,true)
	if not check(sim.days.ledger.purchase("globe",sim.bag) and sim.bag.take_drink(0,"草莓奶昔",Diary.day(sim)),"准备收藏与随身包"):return false
	stock=_inventory()
	await stage_view()
	if not check(sim.people.all(func(p):return p.zone==0),"五只从街上出发"):return false
	if not await _walk("客厅") or not await _abandon() or not await _search():return false
	return await _return_once()

func run()->void:
	clipping="--lost-clip" in OS.get_cmdline_user_args()
	AudioServer.set_bus_mute(0,true)
	check(await _journey(),"走完全程")
	await end_home()
	check(walks==6 and reloads==3 and marks==6 and views==(6 if rendered else 0) and swipes>0,"行程、读档、取帧和滑动完整")
	if clipping:
		check(samples==CLIP_LENGTH and clip_steps==CLIP_LENGTH-1 and clip_swaps==1 \
			and clip_frames==(CLIP_LENGTH if rendered else 0),"归还连拍 48 帧、47 步、仅换手一次")
		print("LOST_CLIP fps=",CLIP_FPS," samples=",samples," steps=",clip_steps," frames=",clip_frames)
	print("LOST_WALK ",checks," checks, ",failed," failures, ",walks," walks, ",reloads," reloads, ",marks," marks, ",views," views, ",taps," taps, ",swipes," swipes")
	quit(int(failed>0))
