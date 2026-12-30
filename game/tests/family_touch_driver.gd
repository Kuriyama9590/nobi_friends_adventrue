extends "res://tests/snow_daily_access.gd"
## 复用生活场景的手机点按和滑动。只通过视口实际派发事件，等待滚动停稳再落指。
var swipes:=0
var taps:=0

func canvas_rect(c:Control)->Rect2:
	return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)

func buttons()->Array:
	return ui.content.find_children("*","Button",true,false)

func find_exact(words:String)->Button:
	for b:Button in buttons():
		if is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and not b.disabled and b.text==words:
			return b
	return null

func find_prefix(prefix:String)->Button:
	for b:Button in buttons():
		if is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and not b.disabled and b.text.begins_with(prefix):
			return b
	return null


func scroll()->ScrollContainer:
	return ui.content.get_parent() as ScrollContainer

func visible_rect(target:Control)->Rect2:
	return canvas_rect(target).intersection(canvas_rect(scroll())).intersection(root.get_visible_rect())

func swipe(delta_y:float)->void:
	var area:=canvas_rect(scroll()).intersection(root.get_visible_rect())
	var extent:=area.size.y*.51
	var delta:=clampf(delta_y,-extent,extent)
	var local:=Vector2(area.position.x+area.size.x*.52,area.get_center().y-delta*.5)
	send_pointer(local,true,2)
	await settle(2)
	const STEPS:=7
	for i in STEPS:
		var drag:=InputEventScreenDrag.new()
		drag.index=2
		drag.relative=Vector2(0.,delta/STEPS)
		local+=drag.relative
		drag.position=local
		root.push_input(drag,true)
		await settle(1)
	# 停住再松手，避免上一页的惯性滚动改变下一次点击。
	await settle(8)
	send_pointer(local,false,2)
	swipes+=1
	await settle(6)

func scroll_to(target:Control,item:String)->bool:
	for i in 12:
		if not is_instance_valid(target) or not target.is_visible_in_tree():return false
		var screen:=canvas_rect(scroll()).intersection(root.get_visible_rect())
		var bounds:=canvas_rect(target)
		var visible:=visible_rect(target)
		if visible.size.y>=minf(bounds.size.y*.8,screen.size.y*.8) and visible.size.x>8.:return true
		var old:=scroll().scroll_vertical
		await swipe(screen.get_center().y-bounds.get_center().y)
		print("SCROLL ",item," ",old," -> ",scroll().scroll_vertical)
		if old==scroll().scroll_vertical:break
	return false

func press_at(target:Button,point:Vector2,item:String)->bool:
	if not check(root.get_visible_rect().has_point(point) and visible_rect(target).has_point(point),item+" 落在可见区域",point):return false
	var hit:=[false]
	target.pressed.connect(func():hit[0]=true,CONNECT_ONE_SHOT)
	send_pointer(point,true,3)
	await settle(2)
	send_pointer(point,false,3)
	taps+=1
	await settle(6)
	print("TAP ",item," page=",ui.page)
	return check(hit[0],item+" 收到点按")

func tap(target:Button,item:String)->bool:
	if not check(is_instance_valid(target) and target.is_visible_in_tree() and not target.disabled,"找到按钮 "+item,ui.page):return false
	if not check(await scroll_to(target,item),"滑到 "+item):return false
	return await press_at(target,visible_rect(target).get_center(),item)

func tap_exact(words:String)->bool:
	return await tap(find_exact(words),words)

func tap_prefix(prefix:String)->bool:
	return await tap(find_prefix(prefix),prefix)

func start_home()->bool:
	game=Life.instantiate()
	if not check(change_scene_to_node(game)==OK,"进入生活场景"):return false
	await settle(4)
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1280,800)
	game.set_process(false)
	game.tick(0.)
	game.eve.audio=false
	game.music.enabled=false
	game.chatter.enabled=false
	sim=game.sim
	ui=game.ui
	ui.motion_off=true
	sim.days.tale.key="daily"
	sim.days.purse.unlock()
	sim.choose_preset(0)
	for person in sim.people:person.auto=false
	game._update_view()
	ui.render()
	await settle(4)
	return check(touch and ui.phone,"使用正式触屏界面")

func locate(prefix:String)->Button:
	for b:Button in ui.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion() and b.text.begins_with(prefix):
			return b
	return null

func button_at(prefix:String)->bool:
	var b:=locate(prefix)
	if not check(b!=null,"找到 "+prefix,ui.page):return false
	if ui.content.is_ancestor_of(b):return await tap(b,prefix)
	return await click_control(b,prefix)

func stage_view()->void:
	for i in 6:game._update_view(.06)
	ui.render()
	await settle(3)

func walk_to(place:String,send_job:=true)->bool:
	if send_job and not check(sim.visit(place,true,"","",0.,true),"出发 "+place):return false
	var feet:=0
	var person:Dictionary=sim.actor()
	for i in 4200:
		game.tick(.07)
		sim.update(.07,Vector2.ZERO,true)
		if person.moving:feet+=1
		if person.tasks.is_empty() and not person.moving:break
	await stage_view()
	var dest:Array=sim.Plan.PLACES[place]
	print("WALK ",place," ",sim.HEROES[sim.selected]," steps=",feet," near=",game.near_name," p=",person.p," zone=",person.zone)
	return check(person.tasks.is_empty() and not person.moving and person.zone==dest[0] and person.p.distance_to(Vector2(dest[1],dest[2]))<2.6,"走到 "+place,person.p)

func end_home()->void:
	if is_instance_valid(game):game.free()
	await settle(3)
