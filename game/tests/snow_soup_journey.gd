extends "res://tests/snow_kitchen_relay.gd"
## 同一锅汤从灶台接力、实际分队外出，到归家、亲手开饭、过夜、读信。
const Late=preload("res://snow_street/kitchen_homecoming.gd")
const GUEST:=3
const CACHE:="user://journey-reload.cfg"
var views:=0
var paths:=0
var written:=0

func _view()->void:
	for i in 9:game._update_view(.06)
	ui.render()
	await settle(4)

func _shot(key:String)->void:
	if not rendered:return
	await _view()
	await shot(key)
	views+=1

func _without_hud(key:String)->void:
	if not rendered:return
	await _view()
	ui.hide()
	await settle(2)
	await shot(key)
	views+=1
	ui.show()

func _travel(place:String)->bool:
	if not check(sim.visit(place,true,"","",0.,true),"按原分队追加出发 "+place):return false
	var walking:=0
	for i in 3000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.actor().moving:walking+=1
		if sim.actor().tasks.is_empty() and not sim.actor().moving:break
	paths+=1
	await _view()
	print("TRAVEL ",place," by ",sim.HEROES[sim.selected]," steps=",walking," final=",sim.actor().p," zone=",sim.actor().zone," near=",game.near_name)
	return check(walking>0 and sim.actor().tasks.is_empty() and game.near_name==place,"真实寻路抵达 "+place)

func _reload(tag:String)->bool:
	var data:Dictionary=sim.days.kitchen.save()
	var roster:Array=sim.teams.duplicate(true)
	var before:int=sim.days.get_instance_id()
	if not check(sim.save_at(CACHE) and sim.read_at(CACHE) and sim.days.get_instance_id()!=before,"整档重读 "+tag):return false
	game.resume_loaded()
	await _view()
	written+=1
	return check(data==sim.days.kitchen.save() and roster==sim.teams,"归属与分队重读一致 "+tag)

func _reserve(place:String)->bool:
	for choice in ["换一位伙伴",sim.HEROES[GUEST],"换饭盒或留饭","留饭"]:
		if not await tap_exact(choice):return false
	if not await tap_prefix("给晚归的你"):return false
	if not await tap_exact("放在"+place):return false
	if not await tap_exact(Late.PAPERS[2]):return false
	var book=sim.days.kitchen
	check(book.left(0)==1 and book.packs.is_empty(),"预览未扣份")
	await _shot("note-"+place)
	if not await tap_exact("把饭留在"+place):return false
	if not check(book.left(0)==0 and book.packs.size()==1 and book.entries.size()==1,"装盒后只预留一份"):return false
	var parcel:Dictionary=book.packs[0]
	check(parcel.id==0 and parcel.who==GUEST and parcel.sender==0 and parcel.place==place,"同一锅、收件人和位置")
	check(book.homecoming.waiting.size()==1 and book.homecoming.cards.is_empty(),"等待本人主动开盒")
	check("等 Banban 回来" in km.Breakfast.focus(sim).detail,"留饭时伙伴尚未回来")
	check(find_prefix("亲手打开")==null and find_prefix("取回这份饭")!=null,"送者只能取回")
	await _view()
	check(game.art.left_meals.is_visible_in_tree(),"一楼的留饭实物可见")
	var meals=game.art.left_meals
	var anchor:Vector3=meals.page_focus(sim,km)
	check(anchor.is_finite() and game.camera.fov==40. and not game.camera.is_position_behind(anchor),"送者在成功页看见存放处",[anchor,km.screen,km._pantry_revision])
	if place=="冰箱":
		check(meals._door_note.is_visible_in_tree() and meals._counter==0,"收件人未到时冰箱门上只留便签")
	await _without_hud("stored-"+place)
	ui.show_page("")
	await _view()
	check(km.leave.receipt(km)==-1 and game.camera.fov!=40.,"退出放置页恢复玩家镜头")
	return true

func _arrive_home(place:String)->bool:
	sim.select(GUEST)
	await _view()
	check(not game.art.left_meals.is_visible_in_tree(),"前院不显示室内留饭")
	check(not sim.days.kitchen.open_leave(sim,sim.days.kitchen.packs[0]),"在外不能远程开盒")
	if not await _travel("玄关"):return false
	check(sim.days.kitchen.homecoming.cards.is_empty() and sim.days.kitchen.homecoming.waiting[0].unsealed==0,"到家不会自动吃掉")
	check(km.Breakfast.focus(sim).detail=="去"+place+"旁打开饭盒","收件者到家改为指明开盒处")
	await _without_hud("arrive-"+place)
	if not await _travel(place):return false
	check(Late.near(sim,place),"走到留饭处")
	if place=="冰箱":
		var meals=game.art.left_meals
		var mine:Node3D=meals._portions[GUEST*3]
		check(meals._door_note.is_visible_in_tree() and mine.is_visible_in_tree() and mine.get_node("Lid").visible,"到冰箱旁才取出本人带盖饭盒")
		check(absf(mine.position.y-1.578)<.002 and mine.position.z<1.3,"饭盒在实测柜台上")
	var original:=[game.yaw,game.distance,game.height_m,game.tilt,game.oblique]
	await _without_hud("near-"+place)
	var same_bowl:Node3D=game.art.left_meals._portions[GUEST*3]
	var on_counter:=same_bowl.global_transform
	if not await click_control(ui.touch.first,"走近后点实物 "+place):return false
	if not check(ui.page=="家庭厨房" and km.screen==place,"从本地动作进入 "+place,[ui.page,km.screen]):return false
	await _view()
	_framing(place,same_bowl,false)
	await _without_hud("closed-"+place)
	if not await tap_exact("亲手打开饭盒"):return false
	var waiting:Dictionary=sim.days.kitchen.homecoming.waiting[0]
	check(waiting.unsealed==Diary.day(sim) and sim.days.kitchen.homecoming.cards.is_empty(),"只开盖尚无回信")
	check(km.Breakfast.focus(sim).detail=="去"+place+"旁吃这份汤","开盖后不再提示等自己回家")
	check(not ui.content.find_children("*","Button",true,false).any(func(n):return "等 Banban 回来" in n.text),"冰箱不重复推荐已经打开的饭盒")
	check(ui.content.find_children("*","Label",true,false).filter(func(n):return Late.PAPERS[2] in n.text).size()==1,"便条只出现一次")
	await _view()
	await _shot("opened-note-"+place)
	_framing(place,same_bowl,true)
	await _without_hud("open-"+place)
	ui.show_page("")
	await _view()
	var portion=game.art.left_meals._portions[GUEST*3]
	check(portion==same_bowl and same_bowl.global_transform.is_equal_approx(on_counter) and game.art.left_meals._lifted==null,"收起后同一格原位放回")
	check(portion.is_visible_in_tree() and not portion.get_node("Lid").visible,"已开盖未吃，碗还在")
	check(original==[game.yaw,game.distance,game.height_m,game.tilt,game.oblique] and game.camera.fov!=40.,"关页还原取景")
	if not await _reload("开盒"):return false
	if not await click_control(ui.touch.first,"重读后点实物 "+place):return false
	if not check(find_prefix("亲手打开")==null,"已打开不再开一次"):return false
	await _view()
	_framing(place,game.art.left_meals._portions[GUEST*3],true)
	if not await tap_exact("吃这一份"):return false
	var book=sim.days.kitchen
	if not check(book.left(0)==0 and book.entries[0].used==1 and book.packs.is_empty(),"吃掉的正是这一份"):return false
	check(book.homecoming.cards.size()==1 and book.homecoming.waiting.is_empty(),"吃完才有一份谢意")
	check(find_prefix("吃这一份")==null,"不能重复吃")
	await _view()
	check(not game.art.left_meals.visible,"吃完不留下空碗模型")
	check(game.art.left_meals._lifted==null and game.art.models[GUEST].ink.cel=="beam","吃完双手松开、本人回应")
	if place=="冰箱":check(not game.art.left_meals._door_note.visible,"吃完撤掉门签")
	check(game.art.left_meals.page_focus(sim,km).is_finite() and game.camera.fov==40.,"吃完能看见同一位置空出来")
	if place=="冰箱":
		check(km.leave.just_ate(km) and find_prefix("展开  再做一道菜")!=null and find_prefix("牛奶 ×")==null,
				"浓汤已吃完，先留回执而不催补奶")
	await _without_hud("eaten-"+place)
	ui.show_page("")
	await _view()
	check(game.camera.fov!=40. and original==[game.yaw,game.distance,game.height_m,game.tilt,game.oblique],"吃完收起还原取景")
	return true

func _framing(place:String,portion:Node3D,opened:bool)->void:
	var subject:Vector3=game.art.left_meals.focus(sim,place)
	var camera:Camera3D=game.camera
	if not check(subject.is_finite() and camera.fov==40. and not camera.is_position_behind(subject),"近景对准这一份"):return
	var pos:=camera.unproject_position(subject)
	var left:float=ui.panel.get_global_transform_with_canvas().origin.x
	var height:=root.get_visible_rect().size.y
	var model:Node3D=game.art.models[sim.selected]
	check(game.art.left_meals._lifted==portion and portion.is_visible_in_tree(),"只捧自己领取的原碗")
	var lid:Node3D=portion.get_node("Lid")
	var radius:float=game.art.RATIO[sim.selected]
	var spread:=lid.global_position.distance_to(subject)/radius
	check(lid.is_visible_in_tree() and (spread>.23 if opened else spread<.08),"开盖前后盖和碗分开",[spread,opened])
	check(camera.is_position_in_frustum(lid.global_position) and lid.global_position.distance_to(model.parts.right_hand.global_position)<.34*radius,"盖留在手边")
	check(subject.distance_to(model.parts.left_hand.global_position)<.33*radius,"端着同一份，没移到远处")
	var look:=model.global_basis.z
	var eye:=camera.global_position-model.global_position
	var facing:=Vector2(look.x,look.z).normalized().dot(Vector2(eye.x,eye.z).normalized())
	check(facing>.65,"开盒时能看到本人的脸",[place,facing,sim.actor().face])
	var head:=camera.unproject_position(model.parts.head.global_position)
	var middle:=(head+pos)*.5
	print("MEAL_VIEW ",place," dish=",pos," actor=",head," limits=",Vector2(left,height)," eye=",camera.position)
	check(left>0 and absf(middle.x-left*.5)<left*.08 and absf(middle.y-height*.5)<height*.1,"本人和这份饭一起居中",[pos,head,left,height])
	var safe:=Rect2(Vector2.ZERO,Vector2(left,height))
	check(safe.grow(-32.).has_point(pos) and safe.grow(-64.).has_point(head) and not camera.is_position_behind(model.parts.head.global_position),"碗和本人都在侧栏外",[pos,head,left,height])
	for part:Node3D in [model.parts.left_hand,model.parts.right_hand]:
		check(safe.grow(-16.).has_point(camera.unproject_position(part.global_position)),"手在可见区内",camera.unproject_position(part.global_position))

func _morning(place:String)->bool:
	sim.select(0)
	await _view()
	var day:int=Diary.day(sim)
	var next:int=sim.Overnight.tomorrow(sim)
	check(sim.days.kitchen.homecoming.visible_cards(sim).is_empty(),"吃完当天看不到隔天回信")
	ui.show_page("时光")
	await settle(4)
	if not await tap_prefix("睡到明早"):return false
	await settle(3)
	var accept:Button
	for button:Button in game.routes._panel.find_children("*","Button",true,false):
		if button.text.begins_with("确认睡到明早"):accept=button
	if not await click_control(accept,"核对行程，确认过夜"):return false
	if not check(sim.is_bedtime() and Diary.day(sim)==day,"只是约好，还未过夜"):return false
	for n in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if not sim.is_bedtime():break
	if not check(Diary.day(sim)==next and sim.minutes==540.,"只换一天，醒在次日九点",[Diary.day(sim),sim.minutes]):return false
	if not await _reload("早上"):return false
	km.open_boxes(ui)
	await settle(5)
	if not await tap_prefix("打开饭盒"):return false
	var book=sim.days.kitchen
	if not check(km.screen=="回礼" and book.homecoming.cards.size()==1,"打开唯一回信"):return false
	var card:Dictionary=book.homecoming.cards[0]
	check(card.id==0 and card.sender==0 and card.who==GUEST and card.place==place and card.paper==2 and card.opened,"回信对应同一份留饭")
	await _shot("thanks-"+place)
	if not await tap_exact("收藏这张"):return false
	ui.show_page("")
	if not await _reload("收藏之后"):return false
	book=sim.days.kitchen
	check(book.homecoming.cards.size()==1 and book.homecoming.cards[0].kept and book.homecoming.cards[0].opened,"收藏重读不重复结算")
	return true

func _journey()->bool:
	sim.detach(GUEST)
	sim.select(GUEST)
	ui.show_page("")
	if not await _travel("前院雪人"):return false
	sim.select(0)
	await _view()
	if not await click_control(ui.touch.first,"主厨打开灶台"):return false
	if not await _start_relay():return false
	var stock:Dictionary=sim.bag.dump()
	if not await _success(stock):return false
	var base:="user://relay-cooked.cfg"
	if not check(sim.save_at(base),"保留同锅分支母档"):return false
	for place:String in Late.PLACES:
		if place!=Late.PLACES.front():
			if not check(sim.read_at(base),"回到同一锅重新验证另一处留饭"):return false
			game.resume_loaded()
			await _view()
			if not await click_control(ui.touch.first,"重新进入灶台"):return false
			if not await tap_prefix("手记与饭盒") or not await tap_prefix("手记    ·"):return false
			if not await tap_prefix("胡萝卜浓汤"):return false
			if not check(km.screen=="出锅" and km.selected==0,"从手记找回同一锅"):return false
			if not await tap_exact("便当与留饭"):return false
		if not await _reserve(place):return false
		if not await _reload("尚未归家"):return false
		if not await _arrive_home(place):return false
		if not await _morning(place):return false
	return true

func run()->void:
	if await prepare():check(await _journey(),"两处都走到次日回信")
	if is_instance_valid(game):game.free()
	await settle(3)
	check(paths==5 and written==8 and taps>30,"实走、重读和触点覆盖完整",[paths,written,taps])
	print("SOUP_JOURNEY ",checks," checks, ",failed," failures, ",paths," walks, ",written," reloads, ",views," views")
	quit(int(failed>0))
