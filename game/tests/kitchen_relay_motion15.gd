extends "res://tests/snow_kitchen_relay.gd"
## 正式灶台与菜单，两次接碗共 5 秒。只固定接力计时，不推进生活时钟。
var wipe_track:=PackedVector3Array()
var swing:=PackedVector3Array()
func inspect(view,frame:int)->void:
	var edge:float=ui.panel.get_global_transform_with_canvas().origin.x
	var available:=Rect2(0,0,edge,root.get_visible_rect().size.y)
	var give:Node3D=game.art.models[1].parts.left_hand
	var take:Node3D=game.art.models[0].parts.right_hand
	var other:Node3D=game.art.models[0].parts.left_hand
	var points:=[give.global_position,take.global_position,other.global_position]
	for n in [view.pot,view.bowl,view.cloth if view.cloth.visible else view.spoon,game.art.models[0].parts.head,game.art.models[1].parts.head]:
		for m:MeshInstance3D in n.find_children("*","MeshInstance3D",true,false):
			if not m.is_visible_in_tree():continue
			var bounds:=m.get_aabb()
			for j in 8:points.append(m.to_global(bounds.get_endpoint(j)))
	var limits:=Rect2(game.camera.unproject_position(points[0]),Vector2.ZERO)
	for p in points:limits=limits.expand(game.camera.unproject_position(p))
	if frame in [0,12,50,78]:print("SAFE ",frame," bounds=",limits," viewport=",available)
	check(available.encloses(limits),"双脸和餐具在侧栏之外",[frame,limits,available])
	if view.cloth.visible:
		var middle:Vector3=view.cloth.to_global(Vector3(.51,0,.036))
		for paw in [give,take]:
			var local:Vector3=view.cloth.to_local(paw.global_position)
			check(local.x>.1 and local.x<.92 and absf(local.z)<.16 and absf(paw.global_position.y-middle.y-.062)<.002,"茶巾上双爪同擦")
		wipe_track.append(middle)
	else:
		var p:Vector3=view.spoon.to_local(give.global_position)
		check(absf(p.x)<.001 and absf(p.y)<.001 and p.z>=-.04 and p.z<.45,"爪贴勺柄",p)
		var tip:Vector3=view.spoon.to_global(Vector3(0,0,.54))
		if frame<=12:swing.append(tip)
		if frame==12:check(Vector2(tip.x,tip.z).distance_to(Vector2(view.bowl.global_position.x,view.bowl.global_position.z))<.01,"勺尖在碗上")
		for paw in [take,other]:
			var at:Vector3=view.bowl.to_local(paw.global_position)
			check(absf(at.length()-.2)<.01 and absf(at.y)<.03,"双爪包碗")
	if frame==44:check(view.drops.all(func(n):return n.visible),"洒出有迹")
	if frame==60:check(view.drops.all(func(n):return not n.visible),"擦完无残留")

func run()->void:
	AudioServer.set_bus_mute(0,true)
	if await prepare() and await _start_relay() and await tap_exact("换我接碗"):
		ui.motion_off="--low" in OS.get_cmdline_user_args()
		await settle(5)
		var stock:Dictionary=sim.bag.dump()
		var stamp:float=sim.minutes
		var view=game.art.left_meals._relay
		for frame in 101:
			if frame in [0,47,60,76]:
				var target:=_at(board._target())
				check(visible_rect(board).has_point(target),"接力板可点",frame)
				send_pointer(target,true,4)
				_release_bowl(target,Vector2.ZERO)
			elif frame>0:board._process(.05)
			board.set_process(false)
			game._update_view(.05)
			if not check(is_instance_valid(view.props) and view.props.is_visible_in_tree(),"三维接力取景"):break
			inspect(view,frame)
			if frame in [0,6,12,44,51,54,80]:
				print("RELAY ",frame," p=",sim.at(0),sim.at(1)," state=",board.step," wipe=",board.wipe," camera=",game.camera.position," spoon=",view.spoon.global_position," bowl=",view.bowl.global_position," cloth=",view.cloth.global_position)
				for i in [0,1]:
					var m:Node3D=game.art.models[i]
					print("ACTOR ",i," pos=",m.global_position," paws=",m.parts.left_hand.global_position,m.parts.right_hand.global_position," scale=",m.scale)
			if frame==44:check(board.step==Relay.Step.SPILLED,"迟接洒出")
			if frame==51:check(view.cloth.visible and board.wipe>0.,"擦拭进行中")
			if frame==80:check(board.step==Relay.Step.HELD and view.bowl.get_node("Liquid").visible,"重接成功")
			check(sim.minutes==stamp and sim.bag.dump()==stock and sim.days.kitchen.entries.is_empty(),"未确认不结算")
			if rendered and frame%2==0:
				if frame in [0,6,12,44,52,80]:await shot("layout" if frame==0 else "layout-%03d"%frame)
				for n in ui.get_children():
					if n is CanvasItem:n.modulate.a=0.
				await RenderingServer.frame_post_draw
				var edge:float=ui.panel.get_global_transform_with_canvas().origin.x
				var crop:=_board_image(Rect2(0,0,edge,root.get_visible_rect().size.y))
				if crop:check(crop.save_png(output.path_join("r%03d.png"%frame))==OK,"关字原画")
				for n in ui.get_children():
					if n is CanvasItem:n.modulate.a=1.
		check(swing.size()==13 and swing[0].distance_to(swing[12])>.7,"移勺从锅到碗")
		check(wipe_track.size()>=10 and wipe_track[0].distance_to(wipe_track[5])>.14 and wipe_track[5].distance_to(wipe_track[10])>.14,"双爪来回擦拭")
		board.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(board.step==Relay.Step.READY and not board._confirm.visible,"后台取消确认")
		ui.show_page("")
		game._update_view(.06)
		check(not view.props.is_visible_in_tree(),"离开归还道具")
	if is_instance_valid(game):game.free()
	await settle(2)
	print("RELAY_MOTION ",checks," failures=",failed)
	quit(int(failed>0))
