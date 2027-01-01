extends RefCounted
const Records=preload("res://snow_street/river_days.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Letters=preload("res://snow_street/journal_letters.gd")
const ExchangeView=preload("res://snow_street/river_exchange_view.gd")
const PAGE:="河畔时光"
const INK:="2b565c"
var tab:=0
var chosen:={}
var _ui
var _owner:=0
var _actor:=-1
var _sim
var _log:Records
var _exchange_open:=false
var _exchange_partner:=-1
var _exchange_own_slot:=-1
var _exchange_view:Control
var _exchange_reveal_id:=0

func _reset_exchange(clear_receipt:=false)->void:
	_exchange_reveal_id+=1
	_exchange_open=false
	_exchange_partner=-1
	_exchange_own_slot=-1
	_exchange_view=null
	if _log==null:return
	if clear_receipt:_log.exchange.reset_transient()
	else:_log.exchange.cancel()

func _tab(n:int)->void:
	tab=n
	chosen={}
	_reset_exchange(true)
	_ui.content.get_parent().scroll_vertical=0
	_ui.rebuild()

func open(ui,which:int)->void:
	tab=which
	chosen={}
	_exchange_open=false
	_exchange_partner=-1
	_exchange_own_slot=-1
	_exchange_view=null
	ui.game.sim.days.river.exchange.reset_transient()
	if ui.page!=PAGE:ui.show_page(PAGE)
	else:ui.rebuild()

func local(ui)->bool:
	var sim=ui.game.sim
	var river:Records=sim.days.river
	if not river.active(sim):return false
	if river.fisher>=0:
		if river.reel(sim):open(ui,0)
		else:ui.notice(river.error)
		return true
	if Records.on_bank(sim.actor()):
		open(ui,0)
		return true
	if Records.at_shelter(sim.actor()):
		open(ui,2)
		return true
	return false

func _text(words:String,heavy:=false)->Label:
	return Letters.label(_ui.content,_ui,words,17 if heavy else 16,INK if heavy else "685745",heavy)

func _canvas_rect(control:Control)->Rect2:
	return control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)

func _queue_exchange_reveal(first:Control,last:Control)->void:
	if _ui==null or not is_instance_valid(first) or not is_instance_valid(last):return
	_exchange_reveal_id+=1
	_reveal_exchange.call_deferred(_exchange_reveal_id,first,last)

# 菜单每次操作都会重建 VBox；等布局落定后只滚到本次交换的上下文，不改变镜头或滚动其他页面。
func _reveal_exchange(ticket:int,first:Control,last:Control)->void:
	if _ui==null or not is_instance_valid(_ui):return
	await _ui.get_tree().process_frame
	if ticket!=_exchange_reveal_id or _ui.page!=PAGE or tab!=2 \
			or not is_instance_valid(first) or not is_instance_valid(last):return
	var sc:=_ui.content.get_parent() as ScrollContainer
	if sc==null:return
	var first_canvas:=_canvas_rect(first)
	var visible_canvas:=_canvas_rect(sc).intersection(_canvas_rect(_ui.panel)).intersection(Rect2(Vector2.ZERO,_ui.get_viewport().get_visible_rect().size))
	if visible_canvas.size.y<=1.:return
	var content:Control=_ui.content
	var visible_local:Rect2=content.get_global_transform_with_canvas().affine_inverse()*visible_canvas
	var focus:=Rect2(first.position,first.size).merge(Rect2(last.position,last.size))
	var margin:=6.
	var desired_top:=visible_local.position.y+margin
	var move:=focus.position.y-desired_top
	var max_scroll:=maxf(0.,content.size.y-sc.size.y)
	var next:=clampf(float(sc.scroll_vertical)+move,0.,max_scroll)
	sc.scroll_vertical=roundi(next)
	# first_canvas 只用于确认本轮布局已可测；不据此改控件尺寸。
	if first_canvas.size.y<=0.:return

func _finish(ok:bool,shut:=false)->void:
	if not ok:_ui.notice(_log.error)
	if shut and ok:_ui.show_page("")
	else:_ui.rebuild()

func _cast(which:int)->void:
	_finish(_log.cast(_sim,which),true)

func _keep(yes:bool,fish:Dictionary)->void:
	if not is_same(fish,_log.caught):
		_ui.notice("鱼获变了，再看一眼吧。")
		_ui.rebuild()
		return
	_finish(_log.decide(_sim,yes))

func _stop()->void:
	if _log.fisher==_sim.selected:
		_log.stop(_sim)
		_ui.notice("收好鱼竿了。")
	_ui.rebuild()

# 点击时重查全队，不能让后来收到的委托被覆盖。
func travel(ui,spot:String)->void:
	var sim=ui.game.sim
	var river:Records=sim.days.river
	if not river.active(sim) or ui.game.routes.visible:return
	var group:Array=sim.team(sim.selected)
	var append:bool=ui.append or sim.has_route(group)
	if not sim.visit(spot,append):
		ui.notice(sim.message)
		return
	if river.fisher in group:river.stop(sim)
	if river.host in group or sim.selected in river.party:river.clear_mat(sim)
	if not ui.append:ui.show_page("")
	if append:ui.notice(spot+" 已排在本队待办末尾。")
	elif spot=="浅水湾":sim.say("去浅水湾玩水，往草坡走就能上岸。")
	else:sim.say("前往 "+spot)

func _route(title:String,spot:String,primary:=false)->void:
	if _ui.append or _sim.has_route(_sim.team(_sim.selected)):title+="　·　排到最后"
	_ui.button(_ui.content,title,travel.bind(_ui,spot),primary)

func _lunch(cloth:int,plate:int)->void:
	_reset_exchange(true)
	_finish(_log.set_out(_sim,cloth,plate))

func _pack_up()->void:
	_log.clear_mat(_sim)
	chosen={}
	_reset_exchange(true)
	_ui.show_page("")
	_sim.say("收好野餐布了，没吃完的便当各自带着。")

func _invite()->void:
	if not _log.active(_sim) or not Records.at_shelter(_sim.actor()):
		_ui.notice("到河畔野餐亭再叫大家吧。")
		return
	var regroup:bool=_sim.teams.size()>1 or _sim.has_route(range(5))
	_ui.game.routes.ask("等大家一起野餐？",range(5),_gather,regroup)

func _gather()->void:
	_log.clear_mat(_sim)
	chosen={}
	_reset_exchange(true)
	_sim.gather()
	_ui.show_page("")
	_sim.say("等大家到齐了，一起打开便当盒吧。")

func _serve(parcel:Dictionary,guest:int)->void:
	if _ui.page!=PAGE or tab!=2 or not is_same(chosen,parcel):return
	_reset_exchange(true)
	var ok:=_log.eat(_sim,parcel,guest)
	chosen={}
	_finish(ok,ok)

func _pic()->void:
	_reset_exchange(true)
	_ui.show_page("")
	_ui.game.take_photo()

func _select(packet:Dictionary)->void:
	_reset_exchange(true)
	chosen=packet
	_ui.rebuild()

func _dish_name(entry:Dictionary)->String:
	var dish:String=Recipes.resolve(entry.plan).get("dish","")
	var title:String=entry.get("title","")
	return dish if title=="" or title==dish else title+"（"+dish+"）"

func _exchange_start()->void:
	_reset_exchange(true)
	chosen={}
	_exchange_open=true
	_ui.rebuild()

func _exchange_pick_partner(partner:int)->void:
	if not _exchange_open or _ui.page!=PAGE or tab!=2:return
	if partner not in _log.exchange_partners(_sim):
		_reset_exchange(false)
		_ui.notice("这位伙伴现在不能交换便当。")
		_ui.rebuild()
		return
	_exchange_partner=partner
	chosen={}
	_log.exchange.cancel()
	var own_slots=_log.exchange.slots(_sim.days.kitchen.packs,_sim.selected)
	if not own_slots.any(func(parcel):return parcel.slot==_exchange_own_slot):_exchange_own_slot=-1
	if _exchange_own_slot>=0 and not _log.exchange_preview(_sim,partner,_exchange_own_slot):
		_ui.notice(_log.error)
		_exchange_own_slot=-1
	_ui.rebuild()

func _exchange_pick_slot(slot:int)->void:
	if not _exchange_open or _exchange_partner<0 or _ui.page!=PAGE or tab!=2:return
	if _log.exchange_preview(_sim,_exchange_partner,slot):
		_exchange_own_slot=slot
	else:
		_ui.notice(_log.error)
		_exchange_own_slot=-1
	_ui.rebuild()

func _exchange_cancel()->void:
	_reset_exchange(false)
	_ui.rebuild()

func _exchange_dismiss()->void:
	_reset_exchange(true)
	_ui.rebuild()

func _exchange_menu_live()->bool:
	return _ui.page==PAGE and tab==2 and _exchange_open and _exchange_partner>=0 \
		and _exchange_own_slot>=0 and is_same(_log,_sim.days.river)

func _exchange_view_left()->void:
	if _ui==null or _log==null or _ui.page==PAGE or not is_same(_log,_sim.days.river):return
	_exchange_open=false
	_exchange_partner=-1
	_exchange_own_slot=-1
	_exchange_view=null
	_log.exchange.reset_transient()

func _exchange_source(kitchen,id:int)->Dictionary:
	var entry:Dictionary=kitchen.entries[id]
	return {"id":id,"dish":Recipes.resolve(entry.plan).get("dish",""),"plan":entry.plan}

func _mount_exchange_view(kitchen,player:int,partner:int,own_slot:int,staff_slot:int,phase:String)->void:
	if is_instance_valid(_exchange_view) and not _exchange_view.is_queued_for_deletion():
		_exchange_view.queue_free()
	_exchange_view=ExchangeView.new()
	_exchange_view.mount(_ui,kitchen,player,partner,own_slot,staff_slot,phase,_exchange_view_left)

func _confirm_exchange(token:int)->void:
	var guard:=Callable(self,"_exchange_menu_live")
	if not guard.call():
		_ui.notice("交换菜单已经变了，请重新打开。")
		_reset_exchange(false)
		_ui.rebuild()
		return
	var ok:=_log.exchange_confirm(_sim,token,guard)
	if not ok:_ui.notice(_log.error)
	_reset_exchange(false)
	_ui.rebuild()

func _exchange_receipt(data:Dictionary)->void:
	var partner:int=data.partner
	var heading:=_text("交换好了",true)
	_mount_exchange_view(_sim.days.kitchen,data.player,partner,int(data.in.to_slot),int(data.out.to_slot),"done")
	_text("你换给 %s：%s · %s　%s → %s 的 %s · %s"%[
		_sim.HEROES[partner],data.out.from_box,_sim.days.kitchen.SLOT_NAMES[data.out.from_slot],data.out.dish,
		_sim.HEROES[partner],data.out.to_box,_sim.days.kitchen.SLOT_NAMES[data.out.to_slot]])
	_text("%s 换给你：%s · %s　%s → 你的 %s · %s"%[
		_sim.HEROES[partner],data.in.from_box,_sim.days.kitchen.SLOT_NAMES[data.in.from_slot],data.in.dish,
		data.in.to_box,_sim.days.kitchen.SLOT_NAMES[data.in.to_slot]])
	var reply:=_text("%s：「%s」"%[_sim.HEROES[partner],data.line],true)
	_text("这道菜已经留在家庭厨房手记里，回家点开它，选「复做或改良」就能照着已有食谱再做。")
	var row=_ui.bar(_ui.content)
	_ui.button(row,"再换一格",_exchange_start)
	_ui.button(row,"收好交换盒",_exchange_dismiss,true)
	_queue_exchange_reveal(heading,reply)

func _exchange_section()->void:
	var exchange=_log.exchange
	if not exchange.receipt.is_empty():
		_exchange_receipt(exchange.receipt)
		return
	var partners:Array=_log.exchange_partners(_sim)
	if partners.is_empty():return
	_text("河畔交换盒",true)
	if not _exchange_open:
		_text("两位都在席、都带随身便当时，可以各挑一格互换；留饭不参与。")
		_ui.button(_ui.content,"打开交换盒",_exchange_start)
		return
	if _exchange_partner not in partners:
		_exchange_partner=-1
		_exchange_own_slot=-1
		exchange.cancel()
	_text("先选伙伴",true)
	var people:=HFlowContainer.new()
	_ui.content.add_child(people)
	for i in partners:
		_ui.button(people,"和 %s 换"%_sim.HEROES[i],_exchange_pick_partner.bind(i),_exchange_partner==i)
	if _exchange_partner<0:return
	var kitchen=_sim.days.kitchen
	var packs:Array=kitchen.packs
	var theirs:Dictionary=exchange.partner_choice(packs,_exchange_partner)
	if theirs.is_empty():return
	var partner_name:String=_sim.HEROES[_exchange_partner]
	_mount_exchange_view(kitchen,_sim.selected,_exchange_partner,
		_exchange_own_slot if not exchange.session.is_empty() else -1,theirs.slot,
		"preview" if not exchange.session.is_empty() else "pick")
	_text("%s 挑了 %s · %s　%s"%[partner_name,theirs.box,kitchen.SLOT_NAMES[theirs.slot],
		_dish_name(kitchen.entries[theirs.id])],true)
	var last:Dictionary=exchange.last(_sim.selected,_exchange_partner)
	if not last.is_empty():
		_text("上次交换：你换给 %s %s，%s 换给你 %s。"%[
			partner_name,last.given.dish,partner_name,last.received.dish])
	var earlier:Array=exchange.recognized(_sim.selected,_exchange_partner,_exchange_source(kitchen,theirs.id))
	var prompt:=_text("你拿哪一格来换？",true)
	var own_row:=HFlowContainer.new()
	_ui.content.add_child(own_row)
	var own_slots:Array=exchange.slots(packs,_sim.selected)
	for parcel in own_slots:
		_ui.button(own_row,"用 %s · %s 换"%[kitchen.SLOT_NAMES[parcel.slot],
			_dish_name(kitchen.entries[parcel.id])],_exchange_pick_slot.bind(parcel.slot),
			parcel.slot==_exchange_own_slot)
	if not exchange.session.is_empty() and _exchange_own_slot>=0:
		var left:Dictionary=exchange.session.left
		var right:Dictionary=exchange.session.right
		_text("双方预览",true)
		_text("你换给 %s：%s · %s　%s → %s 的 %s · %s"%[
			partner_name,left.packet.box,kitchen.SLOT_NAMES[left.packet.slot],_dish_name(kitchen.entries[left.id]),
			partner_name,right.packet.box,kitchen.SLOT_NAMES[right.packet.slot]])
		_text("%s 换给你：%s · %s　%s → 你的 %s · %s"%[
			partner_name,right.packet.box,kitchen.SLOT_NAMES[right.packet.slot],_dish_name(kitchen.entries[right.id]),
			left.packet.box,kitchen.SLOT_NAMES[left.packet.slot]])
		for item in [left,right]:
			for dish in exchange.recognized(_sim.selected,_exchange_partner,_exchange_source(kitchen,item.id)):
				if dish not in earlier:earlier.append(dish)
		if not earlier.is_empty():
			_text("认出上次换过的菜："+"、".join(earlier)+"。")
		_text("确认前可以换伙伴或自己的格；取消不会动便当。")
		var action=_ui.bar(_ui.content)
		_ui.button(action,"确认交换这两格",_confirm_exchange.bind(exchange.session.token),true)
		_ui.button(action,"取消交换",_exchange_cancel)
	else:
		if not earlier.is_empty():
			_text("认出上次换过的菜："+"、".join(earlier)+"。")
		_ui.button(_ui.content,"取消交换",_exchange_cancel)
	_queue_exchange_reveal(_exchange_view,prompt)

func _angler()->void:
	if not _log.caught.is_empty():
		var fish:=_log.caught
		var kind:Array=Records.FISH[fish.species]
		_card(fish.species)
		_text("%s 钓到了 %s　·　%d 厘米"%[_sim.HEROES[fish.who],kind[0],fish.cm],true)
		_text(kind[3])
		_text("两种选择都会记进鱼册。带回家的鲜鱼可以煎一煎，也可以煮奶香鱼汤。")
		var pick=_ui.bar(_ui.content)
		_ui.button(pick,"放回河里",_keep.bind(false,fish),true)
		_ui.button(pick,"带回厨房",_keep.bind(true,fish))
		_ui.button(_ui.content,"稍后再决定",_ui.show_page.bind(""))
		return
	if _log.fisher>=0:
		_text("留意红白浮漂。等它被拉下去，再提竿。")
		_ui.button(_ui.content,"回到水边",_ui.show_page.bind(""),true)
		_ui.button(_ui.content,"收起鱼竿",_stop)
		return
	_text("河湾北岸",true)
	if not Records.on_bank(_sim.actor()):
		_text("从草坡下来，走到砂岸北边。站在水线前就可以抛竿。")
		_route("去河边钓鱼","河边钓鱼",true)
	else:
		_text("挑一份鱼饵抛竿。浮漂先轻轻晃，等它往下沉，再"+("点「提竿」。" if _ui.phone else "按 F 提竿。"))
		for i in Records.BAIT.size():
			_ui.button(_ui.content,Records.BAIT[i]+"　·　抛竿",_cast.bind(i),i==0)
			_text(Records.NOTE[i])
	_text("南边的浅水湾可以游泳、泼水。朝草坡走就能上岸。")
	if _sim.Swim.wet(_sim.actor()):_route("游回岸上","河畔草地")
	else:_route("去浅水湾","浅水湾")

func _card(k:int)->void:
	var art:=FishCard.new()
	art.fish=k
	art.custom_minimum_size.y=155. if _ui.phone else 126.
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_ui.content.add_child(art)

func _album()->void:
	_text("河里的邻居　%d / %d"%[_log.book.size(),Records.FISH.size()],true)
	for i in Records.FISH.size():
		if not _log.book.has(i):
			_text("还没遇见　·　"+(["试试小麦粒","试试米香团","在浅湾北边守一会儿","换上叶片钩","天黑再来","每半小时的后十五分钟，或是天黑以后"][i]))
			continue
		var record:Dictionary=_log.book[i]
		var tag:String=Records.FISH[i][0]
		_card(i)
		_text("%s　最长 %d 厘米"%[tag,record.max],true)
		_text("%s 初次遇见　·　%s\n放生 %d 条　带回 %d 条"%[_sim.HEROES[record.who],_sim.days.Diary.calendar(record.first),record.released,record.kept])

func _picnic()->void:
	var kitchen=_sim.days.kitchen
	var portable:Array=kitchen.packs.filter(func(packet):return packet.box!="留饭" and packet.who==_sim.selected)
	if not portable.any(func(packet):return is_same(packet,chosen)):chosen={}
	var owner:String=_sim.HEROES[_sim.selected]
	_text("%s 随身带了 %d 格便当。"%[owner,portable.size()] if not portable.is_empty() else owner+" 没带便当，也可以坐下看河。")
	if kitchen.packs.any(func(packet):return packet.box=="留饭" and packet.who==_sim.selected):
		_text("还有给 "+owner+" 的留饭，回家才能吃。")
	if not Records.at_shelter(_sim.actor()):
		_text("河畔野餐亭",true)
		_text("厨房里做好饭，挑几样装进便当。木亭里铺上野餐布，和身边的伙伴分着吃。")
		_route("去河畔野餐亭","河畔野餐亭",true)
		_ui.button(_ui.content,"翻开家庭厨房",_ui.show_page.bind("家庭厨房"))
		return
	if _log.host<0:
		_text("今天把哪块布带出来了？",true)
		for i in Records.MATS.size():
			_ui.button(_ui.content,"铺开"+Records.MATS[i],_lunch.bind(i,_log.dishes),i==_log.mat)
		_ui.button(_ui.content,"等大家一起",_invite)
		return
	var names:=PackedStringArray()
	for i in _log.party:
		if _log.seated(_sim,i):names.append(_sim.HEROES[i])
	_text("已入席　"+"、".join(names),true)
	var mats=_ui.bar(_ui.content)
	var plates=_ui.bar(_ui.content)
	for i in Records.MATS.size():
		_ui.button(mats,Records.MATS[i],_lunch.bind(i,_log.dishes),i==_log.mat)
		_ui.button(plates,Records.DISHES[i],_lunch.bind(_log.mat,i),i==_log.dishes)
	if _log.party.size()<5:
		_ui.button(_ui.content,"等大家一起",_invite)
		_text("伙伴到亭里后，再点一次野餐布就能一起坐。")
	if not portable.is_empty() and _log.seated(_sim,_sim.selected):
		for item in portable:
			var e:Dictionary=kitchen.entries[item.id]
			var dish:String=Recipes.resolve(e.plan).dish if e.title=="" else e.title
			_ui.button(_ui.content,item.box+" · "+kitchen.SLOT_NAMES[item.slot]+"　"+dish,_select.bind(item),is_same(chosen,item))
		if not chosen.is_empty():
			_text("这一格给谁？")
			var people=HFlowContainer.new()
			_ui.content.add_child(people)
			for i in _log.party:
				if not _log.seated(_sim,i):continue
				_ui.button(people,"自己吃" if _sim.selected==i else "给 "+_sim.HEROES[i],_serve.bind(chosen,i),i==_sim.selected)
			_ui.button(people,"先不分",_select.bind({}))
	_exchange_section()
	var row=_ui.bar(_ui.content)
	_ui.button(row,"合影",_pic,true)
	_ui.button(row,"坐一会儿",_ui.show_page.bind(""))
	_ui.button(row,"收起野餐布",_pack_up)

func page(ui)->void:
	_ui=ui
	_sim=ui.game.sim
	_log=_sim.days.river
	if _owner!=_log.get_instance_id() or _actor!=_sim.selected:
		_owner=_log.get_instance_id()
		_actor=_sim.selected
		chosen={}
		_reset_exchange(true)
	ui.dress_page(INK)
	ui.badge.text="河畔时光    ·    "+_sim.HEROES[_sim.selected]
	var row=ui.bar(ui.content)
	for i in 3:
		ui.button(row,["岸边钓鱼","鱼册","野餐"][i],_tab.bind(i),i==tab)
	match tab:
		0:_angler()
		1:_album()
		2:_picnic()
	if Records.on_bank(_sim.actor()) or Records.at_shelter(_sim.actor()) or _sim.Swim.near_bay(_sim.actor()):
		_route("本队回家","客厅")

class FishCard extends Control:
	var fish:=0
	func _draw()->void:
		var c:=size*.5
		var s:=minf(size.x/300.,size.y/110.)
		draw_set_transform(c,0.,Vector2.ONE*s)
		var teal:=Color("386e76")
		var palette:=[Color("95b6b4"),Color("bac3b4"),Color("e89848"),Color("619fa0"),Color("697da3"),Color("e1b1a4")]
		var base:Color=palette[fish]
		var thick:float=[.64,1.,.95,.84,.77,.97][fish]
		draw_circle(Vector2(0.,0.),51.,Color("d9eee6"))
		for i in 3:
			draw_arc(Vector2(0.,0.),39.+i*6.,.15+i*.46,2.5+i*.25,28,Color("ffffff"),1.4,true)
			draw_circle(Vector2(62.+10.*i,-i*9.),5.-i,Color("8cbcaf"),false,1.4,true)
		var tail:=PackedVector2Array([Vector2(-22,0),Vector2(-69,-23),Vector2(-61,0),Vector2(-73,19)])
		draw_colored_polygon(tail,base.darkened(.16))
		draw_colored_polygon(PackedVector2Array([Vector2(-26,-9),Vector2(-16,-31),Vector2(8,-18)]),teal)
		draw_set_transform(c,0.,Vector2(1.,.54*thick)*s)
		draw_circle(Vector2.ZERO,45.,base.darkened(.29))
		draw_circle(Vector2.UP*1.6,43.,base)
		draw_set_transform(c,0.,Vector2.ONE*s)
		draw_arc(Vector2(36,0),19.*thick,2.26,3.96,18,base.darkened(.27),1.7,true)
		draw_circle(Vector2(29.,-4.),4.8,Color("fff9e6"))
		draw_circle(Vector2(30.,-4.),3.,Color("243941"))
		draw_circle(Vector2(31.,-5.),.9,Color.WHITE)
		for i in 4:
			for j in 2:draw_arc(Vector2(8.-i*10.,-6.+11.*j),5.5,-.84,.85,10,base.lightened(.44),1.6,true)
		if fish==4:
			for sign_y in [-1,1]:draw_line(Vector2(40.,4.),Vector2(64.,sign_y*14.),teal,1.5,true)
