extends RefCounted
## 由 life_menu 的专页持有一个实例。翻页、配料和演练都不扣料，最后一次确认才结算。
const Recipes = preload("res://snow_street/kitchen_recipes.gd")
const Finds = preload("res://snow_street/kitchen_finds.gd")
const Ideas = preload("res://snow_street/kitchen_find_pages.gd")
const Bento = preload("res://snow_street/kitchen_bento.gd")
const Book = preload("res://snow_street/kitchen_book.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Picture = preload("res://snow_street/kitchen_print.gd")
const Cake = preload("res://snow_street/kitchen_cake.gd")
const Hands = preload("res://snow_street/kitchen_hands.gd")
const Relay = preload("res://snow_street/kitchen_relay.gd")
const Course = preload("res://snow_street/kitchen_course.gd")
const Stove = preload("res://snow_street/kitchen_stove.gd")
const Oven = preload("res://snow_street/kitchen_oven.gd")
const Paper = preload("res://snow_street/kitchen_ui_paper.gd")
const Icons = preload("res://snow_street/daily_icons.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Thanks = preload("res://snow_street/kitchen_thanks.gd")
const Market = preload("res://snow_street/weekend_market.gd")
const Garden = preload("res://snow_street/patch_garden.gd")
const Stock = preload("res://snow_street/kitchen_stock_page.gd")
const Leave = preload("res://snow_street/kitchen_leave_page.gd")
const Breakfast = preload("res://snow_street/breakfast.gd")
const DELIVERY := "已送到冰箱。"
const PIN_OK := "冰箱贴    ·    "
const GROUPS := {"蔬菜":Recipes.VEGETABLES,"水果":Recipes.FRUIT,"谷物":Recipes.DRY,
	"蛋奶":Recipes.DAIRY,"其他":Recipes.EXTRAS}
var screen := "首页"
var drawer := ""
var recipe_page := 0
var market_guest := ""
var ingredient := ""
var origin := "首页"
var pending := false
var group := 1
var shelf := "蔬菜"
var draft := Recipes.recipe("胡萝卜浓汤")
var selected := -1
var _chosen_slice:=-1
var baked := -1
var helper := -1
var hints := true
var stage := 0
var _handwork:Dictionary = {}
var message := ""
var bento:=Bento.new()
var just_packed:=false
var _focus_box:=Vector2i(-1,-1)
var box := "竹编盒"
var slot := 0
var recipient := 0
var history_page := 0
var finds_page := 0
var finds_mode := "灵感"
var clue := ""
var _reply:Dictionary = {}
var _kept_only := false
var brush := "奶油花"
var sign_text := "生日快乐"
var undo_steps:Array = []
var _owner := 0
var _ui
var _sim
var _book:Book
var _paper_day:=-1
var _pantry_revision:=0
var _milk_status:Array=[]
var stock:=Stock.new()
var leave:=Leave.new()

func _bind(ui) -> void:
	_ui=ui
	_sim=ui.game.sim
	_book=_sim.days.kitchen
	if _owner!=_book.get_instance_id():
		_owner=_book.get_instance_id()
		stock=Stock.new()
		leave=Leave.new()
		screen="首页"
		market_guest=""
		recipient=_sim.selected
		box="竹编盒"
		bento=Bento.new()
		just_packed=false
		_focus_box=Vector2i(-1,-1)
		drawer=""
		ingredient=""
		origin="首页"
		pending=false
		_handwork={}
		selected=-1
		_chosen_slice=-1
		baked=-1
		helper=-1
		message=""
		history_page=0
		finds_page=0
		finds_mode="灵感"
		clue=""
		_reply={}
		_kept_only=false
		undo_steps.clear()
		brush="奶油花"
		sign_text="生日快乐"
		draft=Recipes.recipe("胡萝卜浓汤")

func _flow() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation",6)
	row.add_theme_constant_override("v_separation",6)
	_ui.content.add_child(row)
	return row

func _label(words:String,color:="364d43",large:=false) -> Label:
	var label:Label = _ui.label(_ui.content,words,(27 if large else 23) if _ui.phone else (21 if large else 17),color)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font",Folio.Marker if large else Folio.RoundFace)
	return label

func _button(row:Control,words:String,action:Callable,active:=false) -> Button:
	var b:Button = _ui.button(row,words,action,active)
	Folio.dress(b,active,_ui.phone,17)
	b.mouse_filter=Control.MOUSE_FILTER_PASS
	return b

func _picture(plan:Dictionary,cut:bool,on_plate:=-1) -> void:
	if Recipes.cake_body(plan):
		var cake:=Cake.new()
		cake.setup(plan,cut,_ui.phone)
		if cut and on_plate>=0:
			var offer:=_offer_slice.bind(_book,selected,_book.entries[selected]) if _book.at_counter(_sim) else Callable()
			var pick:=_pick_piece.bind(_book,selected,_book.entries[selected]) if offer.is_valid() else Callable()
			cake.present(on_plate,offer,_book.plate_pieces(selected),pick,_chosen_slice if drawer=="递蛋糕" else -1)
		_ui.content.add_child(cake)
		return
	var picture := Picture.new()
	picture.setup(plan,cut,_ui.phone)
	_ui.content.add_child(picture)

func _refresh(top:=false) -> void:
	if top:
		var scroll := _ui.content.get_parent() as ScrollContainer
		if scroll:scroll.scroll_vertical=0
	_ui.rebuild()

func _go(where:String,words:="",show_box:=false,piece:=-1) -> void:
	if where not in ["菜谱","食谱"]:stock.choose_from=""
	var continuing:=stock.resume==where
	if continuing:stock.resume=""
	# 从装盒页或回执点「去看饭盒」时，先看到刚才那只。背包和普通入口仍按原顺序。
	if where=="饭盒" and (just_packed or screen=="装盒"):
		_focus_box=Vector2i(recipient,Book.BOXES.find(box))
	elif where!="饭盒" or screen!="饭盒":
		_focus_box=Vector2i(-1,-1)
	screen=where
	just_packed=show_box
	_chosen_slice=-1
	if where=="装盒" and not continuing:bento.begin(self,piece)
	drawer=""
	ingredient=""
	message=words
	_refresh(true)

func _fold(key:String) -> void:
	drawer="" if drawer==key else key
	_refresh()

# 返回只切换纸页，不重新开锅、重开装盒或确认交易。收起仍保留当前操作。
func parent_screen()->String:
	if drawer!="" or (screen=="配料" and ingredient!=""):return screen
	match screen:
		"首页":return ""
		"配料","合做","装饰":return "料理台"
		"裱花台":return "装饰"
		"菜谱":return stock.choose_from if stock.choose_from!="" else "食谱"
		"家常菜","集市食谱":return "食谱"
		"食谱":return stock.choose_from if stock.choose_from!="" else "首页"
		"料理台":
			if origin in ["菜谱","家常菜","集市食谱"]:return origin
			if origin=="出锅" and selected>=0:return "出锅"
			if origin=="家庭日记":return ""
		"取名","装盒","成品画":
			if selected>=0:return "出锅"
		"拿手菜","怪味画册":return "手记"
		"回礼":return "饭盒"
	return "首页"

func return_one()->void:
	if drawer!="":
		_chosen_slice=-1
		_fold(drawer)
		return
	var parent:=parent_screen()
	if parent!="":_go(parent)

func _link(words:String,action:Callable,parent:Control=null) -> Button:
	return Paper.link(_ui,_ui.content if parent==null else parent,words,action)

func _more(key:String,caption:String) -> bool:
	_link(("收起  " if drawer==key else "展开  ")+caption,_fold.bind(key))
	return drawer==key

func _pick(key:String,value:Variant) -> void:
	if key=="stage" and value!=stage:_handwork={}
	set(key,value)
	message=""
	_refresh()

func _open_plan(plan:Dictionary,base_id:=-1) -> void:
	if screen in ["首页","菜谱","出锅","家常菜","集市食谱"]:origin=screen
	Breakfast.select(_sim,plan)
	# 同一锅汤从首页或菜谱再点一次，也沿用手上的步骤。
	if pending and draft==plan and baked==base_id and plan==Recipes.recipe(Breakfast.SOUP) and _sim.days.daily_home():
		_go(_soup_step())
		return
	_prepare(plan,base_id)
	_go("料理台")

func _prepare(plan:Dictionary,base_id:int) -> void:
	stock.resume=""
	pending=true
	_handwork={}
	brush="奶油花"
	undo_steps.clear()
	draft=plan.duplicate(true)
	baked=base_id
	helper=-1
	stage=0

func has_draft(book:Book)->bool:
	return _owner==book.get_instance_id() and (pending or screen=="装盒")

func from_diary(ui,day:int,id:int,replace:=false)->void:
	if ui.page!="家庭日记":return
	_bind(ui)
	if id not in _book.cooked_on(day) or (has_draft(_book) and not replace):return
	if _sim.days.tale.active() and not _sim.days.tale.away:return
	_prepare(_book.entries[id].plan,-1)
	origin="家庭日记"
	screen="料理台"
	just_packed=false
	drawer=""
	ingredient=""
	message=""
	_ui.show_page("家庭厨房")

func _open_entry(id:int,words:="") -> void:
	if baked>=0 or stock.resume=="装盒":stock.resume=""
	selected=id
	if baked>=0:pending=false
	if origin=="出锅":origin="首页"
	baked=-1
	undo_steps.clear()
	recipient=_sim.selected
	history_page=0
	_go("出锅",words)

func _amounts(needs:Dictionary) -> String:
	var text := PackedStringArray()
	for item in needs:text.append("%s ×%d" % [item,needs[item]])
	return "  ".join(text)

func _short(needs:Dictionary) -> Dictionary:
	return _sim.bag.kitchen_shortfall(_sim.selected,needs)

func _soup_step()->String:
	return "合做" if screen=="合做" or stock.resume=="合做" or stage>0 or not _handwork.is_empty() else "料理台"

func next_morning()->bool:
	if screen=="冰箱" and drawer=="" and not _milk_status.is_empty() and stock.milk_status(self)!=_milk_status:
		for button:Button in _ui.content.find_children("*","Button",true,false):
			if button.is_pressed():return false
		return true
	# 日期变了再看收成。保留正在确认的旧单、换纸条的选择和操作到一半的案板。
	return _paper_day>=0 and drawer=="" and (screen in ["首页","冰箱"] or (screen=="配料" and ingredient=="")) \
		and _paper_day!=Diary.day(_sim)

func open_fridge(ui)->void:
	_bind(ui)
	stock.open(self,"冰箱")

func open_breakfast(ui)->void:
	_bind(ui)
	var soup:=Recipes.recipe(Breakfast.SOUP)
	if pending and draft==soup and _book.at_counter(_sim) and _short(Recipes.needs(soup)).is_empty():
		# 生活页接回时，直接打开原案板。缺料或离开灶台时仍先核对库存。
		screen=_soup_step()
		stock.resume=""
		stock.choose_from=""
		drawer=""
		ingredient=""
		message=""
		ui.show_page("家庭厨房")
		return
	# 只看目标时不冲掉半成品或待装盒的那一份。
	if pending or baked>=0 or screen in ["合做","装盒","裱花台","装饰"] or stock.resume!="":
		stock.open(self,"冰箱")
		if draft!=soup:stock.pick(self,soup)
		return
	draft=soup
	stock.open(self,"冰箱")

func open_table(ui)->void:
	_bind(ui)
	stock.open(self,"餐桌")

func page(ui) -> void:
	_bind(ui)
	_pantry_revision+=1
	_paper_day=Diary.day(_sim)
	_milk_status=stock.milk_status(self) if screen=="冰箱" else []
	if selected>=_book.entries.size() or baked>=_book.entries.size():
		screen="手记"
		selected=-1
		baked=-1
	if screen=="裱花台":
		_studio()
		return
	if screen not in ["回礼","冰箱","餐桌"] and not _book.at_counter(_sim):
		_button(_ui.content,"去厨房    ·    路上能看手记、吃便当",_ui.travel.bind("厨房"),true)
	if message!="":
		var positive:=(screen=="出锅" and message!=_book.error) or message.begins_with(DELIVERY) or message.begins_with(PIN_OK) \
			or message.begins_with("已转入") or leave.just_ate(self) or (screen=="餐桌" and "吃了" in message) \
			or (leave.receipt(self)>=0 and not leave._returned.is_empty())
		_label(message,Folio.PINE if positive else Folio.RED)
	if screen in ["冰箱","配料"] and drawer=="交接":
		stock.confirmation(self)
		return
	if screen=="冰箱" and drawer=="换菜":
		stock.replace_prompt(self)
		return
	if screen=="冰箱" and drawer=="托人买奶":
		stock.milk_options(self)
		return
	match screen:
		"冰箱":
			leave.nearby(self,screen)
			stock.fridge(self)
		"餐桌":
			leave.nearby(self,screen)
			stock.table(self)
		"首页":_home()
		"食谱":_categories()
		"菜谱":_recipes()
		"集市食谱":_market_cards()
		"家常菜":Ideas.page(self)
		"料理台":_worktop()
		"配料":_pantry()
		"手记":_history()
		"怪味画册":_curios()
		"拿手菜":bento.notes(self)
		"出锅":_finished()
		"饭盒":_parcels(false)
		"回礼":_reply_page()
		"装盒":
			if not leave.packing(self):bento.page(self)
		"合做":_together()
		"装饰":_icing()
		"成品画":_album()
		"取名":_name()
	if screen in ["手记","饭盒","出锅","食谱","料理台"]:
		Paper.gap(ui)
		var nav:=_flow()
		_link("返回厨房首页",_go.bind("首页"),nav)
		if screen=="出锅":
			_link("手记",_go.bind("手记"),nav)
			if Recipes.resolve(_book.entries[selected].plan).dish==Recipes.DARK:
				_link("怪味画册",_go.bind("怪味画册"),nav)
		if screen=="饭盒":_link("手记",_go.bind("手记"),nav)
		if screen=="手记":_link("饭盒",_go.bind("饭盒"),nav)

func _recommend(card:Dictionary={}) -> String:
	card.clear()
	var goal:=Breakfast.status(_sim)
	if goal in ["active","folded"] and Breakfast.focus(_sim).step=="冰箱":
		return Breakfast.SOUP
	# 第一次进日常时，封面说的那锅汤应当就在手边。用掉材料后仍按实际库存挑菜。
	if _sim.days.tale.key==_sim.days.tale.DAILY and not _sim.done.has(Breakfast.KEY) and _book.entries.is_empty():
		if _short(Recipes.needs(Recipes.recipe("胡萝卜浓汤"))).is_empty():return "胡萝卜浓汤"
	# 同一天反复打开不抽签。口味、收成、试味主意和普通食谱轮流出现。
	var day:int=Time.get_unix_time_from_datetime_dict({"year":_sim.year,"month":_sim.month,"day":_sim.date})/86400
	if day%4==0:
		card.merge(Book.Practice.favorite(_sim,_book,day/4))
	elif day%4==2 and hints:
		card.merge(Book.Practice.next_try(_sim,_book,day/4))
	if not card.is_empty():
		var dish:String=Recipes.resolve(card.plan).dish
		if goal!="later" or dish!=Breakfast.SOUP:return dish
		card.clear()
	var choices:=[]
	var fresh:=[]
	var fewest:=99
	for dish in Recipes.MENU:
		if goal=="later" and dish==Breakfast.SOUP:continue
		var needs:=Recipes.needs(Recipes.recipe(dish))
		var missing:=_short(needs)
		if day%4!=3 and missing.is_empty():
			var picked:Dictionary=_sim.bag.preview_harvest(_sim.selected,needs)
			if not picked.is_empty():
				fresh.append({"dish":dish,"tag":"用上河里钓的鱼" if picked.has("鲜鱼") else "用上后院的收成"})
		var n:=0
		for qty in missing.values():n+=int(qty)
		if n<fewest:
			fewest=n
			choices.clear()
		if n==fewest:choices.append(dish)
	if not fresh.is_empty():
		var choice:Dictionary=fresh[day%fresh.size()]
		card.tag=choice.tag
		return choice.dish
	return choices[(_sim.year+_sim.month*31+_sim.date)%choices.size()]

# 一次只在原来的推荐位放一张纸。夹在冰箱上的只是做法，隔天不替玩家下单或用料。
func _pinned_title(clip:Dictionary)->String:
	return "开锅再揭晓" if clip.secret else Recipes.resolve(clip.plan).dish

func _same_draft(clip:Dictionary)->bool:
	return not clip.is_empty() and clip.plan==draft and _book.fridge_base()==baked

func _check_pin(clip:Dictionary,who:int,at:String)->bool:
	return screen==at and _ui.page=="家庭厨房" and who==_sim.selected \
		and is_same(_book,_ui.game.sim.days.kitchen) and is_same(_book.fridge,clip)

func _resume_pin(clip:Dictionary,who:int,confirm:=false)->void:
	if not _check_pin(clip,who,"首页") or clip.is_empty():return
	if pending and not _same_draft(clip):
		if not confirm:
			_fold("接着做")
			return
		if drawer!="接着做":return
	hints=not clip.secret
	_open_plan(clip.plan,_book.fridge_base())

func _switch_pin(clip:Dictionary,who:int,plan:Dictionary,base:int,secret:bool,confirm:=false)->void:
	if not _check_pin(clip,who,"料理台") or plan!=draft or base!=baked or secret==hints:return
	if not clip.is_empty():
		if not confirm:
			_fold("换冰箱贴")
			return
		if drawer!="换冰箱贴":return
		if _same_draft(clip) and clip.secret==secret:
			if _book.unpin(_sim,clip):_go("料理台",PIN_OK+"取下来啦，配方还在料理台上。")
			else:_go("料理台",_book.error)
			return
	if _book.pin_plan(_sim,draft,baked,secret,clip):
		_go("料理台",PIN_OK+"贴好了。下次可以接着做，食材还没动。")
	else:_go("料理台",_book.error)

func _check_reply(clip:Dictionary,reply:Dictionary,viewer:int,at:String)->bool:
	return _check_pin(clip,viewer,"首页") and drawer==at and not reply.is_empty() \
		and reply==_book.fridge_reply(_sim)

func _turn_reply(clip:Dictionary,reply:Dictionary,viewer:int,at:String)->void:
	if not _check_reply(clip,reply,viewer,at):return
	drawer="" if at in ["冰箱回信","确认回信"] else "冰箱回信"
	_refresh(true)

func _try_reply(clip:Dictionary,reply:Dictionary,viewer:int,old:Dictionary,base:int,at:String)->void:
	if not _check_reply(clip,reply,viewer,at) or old!=draft or base!=baked:return
	if pending:
		if draft==reply.plan and baked<0:
			_go("料理台")
			return
		if at!="确认回信":
			_fold("确认回信")
			return
	hints=true
	_open_plan(reply.plan)

func _see_reply(clip:Dictionary,reply:Dictionary,viewer:int)->void:
	if not _check_reply(clip,reply,viewer,"冰箱回信"):return
	if reply.made<0 or _book.left(reply.made)<=0 or (pending and baked>=0):return
	_open_entry(reply.made)

func _fridge_letter(clip:Dictionary,reply:Dictionary)->void:
	var who:String=_sim.HEROES[reply.who]
	var title:String=Recipes.resolve(reply.plan).dish
	var words:String=reply.answer if reply.tasted else reply.words
	var detail:String="「"+words+"」\n"+reply.change
	var shortfall:=_short(Recipes.needs(reply.plan))
	if not reply.tasted and reply.made>=0 and _book.left(reply.made)>0:
		detail+="\n已经做好了，留一份给 "+who+" 尝尝吧。"
	elif not shortfall.is_empty():
		detail+="\n还缺  "+_amounts(shortfall)
	var back:=_turn_reply.bind(clip,reply,_sim.selected,drawer)
	Paper.new().note(_ui,"成品",who+" 的回信",title,detail,reply.plan,"原配方",back)
	Paper.gap(_ui,5)
	var start:=_try_reply.bind(clip,reply,_sim.selected,draft.duplicate(true),baked,drawer)
	if drawer=="确认回信":
		_label("换掉料理台的草稿吗？冰箱上的原配方会留着。")
		_button(_ui.content,"换成回信里的做法",start,true)
		_link("继续原来的草稿",_go.bind("料理台"))
		return
	var made:bool=reply.made>=0 and _book.left(reply.made)>0 and not (pending and baked>=0)
	if made:
		_button(_ui.content,"看做好的这一份",_see_reply.bind(clip,reply,_sim.selected),true)
		_link("照回信再做一份",start)
	else:
		_button(_ui.content,"照回信再做一份" if reply.tasted else "试试 "+who+" 的做法",start,true)
	_label("原配方还贴在冰箱上。确认下厨才用食材。")
	_link("返回厨房首页",back)

func _fridge_home(clip:Dictionary)->void:
	var reply:=_book.fridge_reply(_sim)
	if drawer in ["冰箱回信","确认回信"]:
		if not reply.is_empty():
			_fridge_letter(clip,reply)
			return
		drawer=""
	var status:=_book.fridge_status(_sim)
	var detail:="材料齐啦，随时可以做。"
	if not status.missing.is_empty():
		detail="还缺  "+_amounts(status.missing)
		if status.crop!="":detail+="\n后院可以摘"+status.crop+"了。"
	if clip.base>=0:
		detail=("蛋糕胚已出炉。\n" if status.base>=0 else "那只胚已经用过，重新烤一只吧。\n")+detail
	var title:=_pinned_title(clip)
	var tag:String="%s 贴的  ·  %d 月 %d 日"%[_sim.HEROES[clip.who],clip.date/100%100,clip.date%100]
	Paper.new().note(_ui,"汤锅",tag,title,detail,{} if clip.secret else clip.plan,"今日推荐",_fold.bind("今日推荐"))
	Paper.gap(_ui,5)
	if drawer=="接着做" and pending and not _same_draft(clip):
		_label("料理台上还有另一份草稿，要换成冰箱上的做法吗？")
		_button(_ui.content,"换成冰箱上的配方",_resume_pin.bind(clip,_sim.selected,true),true)
		_link("继续原来的草稿",_go.bind("料理台"))
		return
	if reply.is_empty():
		_button(_ui.content,"从冰箱贴接着做",_resume_pin.bind(clip,_sim.selected),true)
		return
	var actions:=HBoxContainer.new()
	actions.add_theme_constant_override("separation",10)
	_ui.content.add_child(actions)
	_button(actions,"从冰箱贴接着做",_resume_pin.bind(clip,_sim.selected),true)
	var read:Button=_button(actions,_sim.HEROES[reply.who]+" 的回信",_turn_reply.bind(clip,reply,_sim.selected,drawer))
	read.size_flags_stretch_ratio=.72

func _home() -> void:
	if drawer=="日常":
		_label("厨房里的小事",Folio.PINE,true)
		Paper.gap(_ui)
		if pending:_button(_ui.content,"继续上次配方    ·    "+draft.method,_go.bind("料理台"),true)
		_button(_ui.content,"手记    ·    成品、画片和复做",_go.bind("手记"))
		_button(_ui.content,"饭盒    ·    便当与留饭",_go.bind("饭盒"))
		_link("返回厨房首页",_fold.bind("日常"))
		return
	Paper.gap(_ui,6)
	if not _book.fridge.is_empty() and drawer!="今日推荐":
		_fridge_home(_book.fridge)
		if drawer in ["接着做","冰箱回信","确认回信"]:return
	else:
		var card:={}
		var name:=_recommend(card)
		var plan:Dictionary=card.plan if card.has("plan") else Recipes.recipe(name)
		var needs:=Recipes.needs(plan)
		var missing:=_short(needs)
		var note:="备齐了   ·   "+_amounts(needs) if missing.is_empty() else "还缺   "+_amounts(missing)
		Paper.new().note(_ui,"成品",card.get("tag","今日推荐    /    "+plan.method),name,note,plan,"冰箱贴" if not _book.fridge.is_empty() else "",_fold.bind("今日推荐"))
		Paper.gap(_ui,5)
		_button(_ui.content,"看看做法    ·    "+name,_open_plan.bind(plan),true)
	Paper.gap(_ui,12)
	var tools:=HBoxContainer.new()
	tools.add_theme_constant_override("separation",12)
	_ui.content.add_child(tools)
	Paper.new().tile(_ui,tools,"汤锅","自由搭配",_open_plan.bind(Recipes.plan("煮汤",{})))
	Paper.new().tile(_ui,tools,"蛋糕","手作蛋糕",_open_plan.bind(Recipes.recipe(Recipes.BASE_NAME)))
	Paper.gap(_ui,6)
	_box_link("绘本","食谱    ·    按分类找菜    /    %d 道"%Recipes.MENU.size(),_go.bind("食谱"),false,true)
	Paper.gap(_ui)
	var count:=0
	var saved:=false
	for parcel in _book.packs:
		if parcel.who==_sim.selected:
			count+=1
			if parcel.box=="留饭":saved=true
	var row:=_flow()
	var alert:="    ·    有留饭" if saved else ("  ×%d"%count if count else "")
	var hint:=_book.home_hint(_sim)
	if hint!="":alert="  ·  "+hint
	_link(("继续配方、" if pending else "")+"手记与饭盒"+alert,_fold.bind("日常"),row)
	_link("回到生活",_ui.show_page.bind("生活"),row)

func _category(i:int) -> void:
	group=i
	recipe_page=0
	_go("菜谱")

func _categories() -> void:
	_label("想做哪一类？",Folio.PINE,true)
	_button(_ui.content,"只看能做的    ·    从现有食材挑选",_category.bind(-1),true)
	var amount:=Finds.discoveries(_book).size()
	_recipe_line("家常菜灵感","绘本",_go.bind("家常菜"),"发现 %d / %d"%[amount,Finds.CLUES.size()])
	var cards:Dictionary=_sim.days.market.recipe_cards
	if not cards.is_empty():
		_recipe_line("集市食谱","买菜",_card.bind(""),"熟客送的 %d 张"%cards.size())
	Paper.gap(_ui)
	for i in range(0,Recipes.GROUPS.size(),2):
		var row:=_flow()
		for j in [i,i+1]:
			_link(Recipes.GROUPS[j]+"   ·   6",_category.bind(j),row)

func _card(guest:String)->void:
	market_guest=guest
	_go("集市食谱")

func _market_cards()->void:
	var market:Market=_sim.days.market
	var cards:=market.recipe_cards
	if not cards.has(market_guest):
		var nav:=_flow()
		_button(nav,"返回分类",_go.bind("食谱"))
		_label("熟客送来的食谱",Folio.PINE,true)
		var guests:=cards.keys()
		guests.reverse()
		for guest in guests:
			var recipe:=market.card_plan(guest)
			var have:="备齐了" if _short(Recipes.needs(recipe)).is_empty() else "看配料"
			_recipe_line(Market.CARDS[guest][0],"",_card.bind(guest),guest+"  ·  "+have,recipe)
		return
	var plan:=market.card_plan(market_guest)
	var slip:Array=Market.CARDS[market_guest]
	var needs:=Recipes.needs(plan)
	var miss:=_short(needs)
	var date:String=Diary.calendar(cards[market_guest])
	Paper.new().note(_ui,"成品",market_guest+"   /   "+date,slip[0],"「"+slip[4]+"」",plan)
	_label(plan.method+"   ·   "+plan.finish+"   ·   "+Recipes.resolve(plan).dish,Folio.PINE,true)
	_label(_amounts(needs))
	if not miss.is_empty():_label("还缺   "+_amounts(miss),Folio.RED)
	if pending and draft!=plan:
		if _more("改用手抄方","换掉厨房里的草稿"):
			_button(_ui.content,"收起原草稿，按这张做",_open_plan.bind(plan),true)
	else:
		_button(_ui.content,"照这张食谱做",_open_plan.bind(plan),true)
	_link("翻翻其他集市食谱",_card.bind(""))

func _finds(tab:String,number:int)->void:
	finds_mode=tab
	finds_page=maxi(0,number)
	clue=""
	_refresh(true)

func _clue(name:String)->void:
	clue=name
	_refresh(true)

# 盘子里还有配料和表情。食谱单独放大图标，在原来的整行热区里留出上下间距。
func _recipe_line(caption:String,symbol:String,action:Callable,detail:String,plan:Dictionary={})->Button:
	var stamp:Picture=null
	if not plan.is_empty():
		stamp=Picture.new()
		stamp.setup(plan,false,_ui.phone,true)
	var diameter:=79. if _ui.phone else 65.
	return _ui.daily._line(caption,symbol,action,detail,false,null,stamp,diameter)

func _recipes() -> void:
	if stock.choose_from!="":
		_link("返回"+stock.choose_from+"    ·    保留当前配方",_go.bind(stock.choose_from))
		if drawer=="换菜":
			stock.replace_prompt(self)
			return
	var names:=Recipes.MENU.keys()
	var dishes:=[]
	for i in names.size():
		if group>=0 and (i<group*6 or i>=group*6+6):continue
		var plan:=Recipes.recipe(names[i])
		var missing:=_short(Recipes.needs(plan))
		if group==-1 and not missing.is_empty():continue
		dishes.append([names[i],plan,missing.size()])
	recipe_page=mini(recipe_page,maxi(0,ceili(dishes.size()/6.)-1))
	# 标题和翻页共用一行，六道菜和返回入口在触控横屏下都能直接点到。
	var nav:=_flow()
	var caption:String="现有食材能做的" if group<0 else Recipes.GROUPS[group]
	var heading:Label=_ui.label(nav,caption,27 if _ui.phone else 21,Folio.PINE)
	heading.add_theme_font_override("font",Folio.Marker)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if recipe_page>0:_link("上一页",_pick.bind("recipe_page",recipe_page-1),nav).size_flags_horizontal=Control.SIZE_SHRINK_END
	if (recipe_page+1)*6<dishes.size():_link("下一页",_pick.bind("recipe_page",recipe_page+1),nav).size_flags_horizontal=Control.SIZE_SHRINK_END
	_link("返回分类",_go.bind("食谱"),nav).size_flags_horizontal=Control.SIZE_SHRINK_END
	for i in range(recipe_page*6,mini(recipe_page*6+6,dishes.size())):
		var dish:Array=dishes[i]
		var detail:="可以做" if dish[2]==0 else "缺 %d 种原料"%dish[2]
		var action:=_open_plan.bind(dish[1]) if stock.choose_from=="" else stock.pick.bind(self,dish[1])
		_recipe_line(dish[0],"",action,detail,dish[1])
	if dishes.is_empty():_label("冰箱里还差点东西。选个分类，挑好菜再看去哪儿买。")

func _change_method(method:String) -> void:
	if draft.method==method:return
	undo_steps.clear()
	draft=Recipes.plan(method,draft.items)
	_refresh()

func _finish(key:String,value:String) -> void:
	if key=="mold" and draft.mold!=value and draft.has("art"):
		# 缩放越过新模具边界的点，保留整幅装饰。
		for mark in draft.art.marks:
			if Recipes.inside(value,mark.x,mark.y):continue
			var p:=Vector2(mark.x,mark.y)
			var ratio:float=774./maxf(absf(p.x),absf(p.y)) if value=="方形" else 929./p.length()
			mark.x=roundi(p.x*ratio)
			mark.y=roundi(p.y*ratio)
		undo_steps.clear()
	draft[key]=value
	if key=="filling" and value=="":
		draft.decor=[]
		draft.erase("art")
		undo_steps.clear()
	_refresh()

func _choose(key:String,list:Array) -> void:
	var row := _flow()
	for option in list:_button(row,"不夹心" if option=="" else option,_finish.bind(key,option),draft[key]==option)

func _work_note(cake:bool,title:String,detail:String,show_preview:bool)->bool:
	var clip:=_book.fridge
	var remove:bool=_same_draft(clip) and clip.secret==(not hints)
	var valid:=Recipes.valid(draft)
	var text:="取下来" if remove else ("贴冰箱" if clip.is_empty() else "换一张")
	var press:=_switch_pin.bind(clip,_sim.selected,draft.duplicate(true),baked,not hints)
	Paper.new().note(_ui,"蛋糕" if cake else "汤锅",draft.method+"   /   "+draft.finish,title,detail,
		draft if show_preview else {},text if valid else "",press)
	if drawer!="换冰箱贴" or clip.is_empty() or not valid:return false
	if remove:_label("把冰箱上的纸条取下来吗？料理台上的配方会留下。")
	else:_label("冰箱上贴着"+_sim.HEROES[clip.who]+"的「"+_pinned_title(clip)+"」。换成这一份吗？")
	_button(_ui.content,"取下冰箱贴" if remove else "换成这份配方",_switch_pin.bind(clip,_sim.selected,draft.duplicate(true),baked,not hints,true),true)
	_link("先不动",_fold.bind("换冰箱贴"))
	return true

func _worktop() -> void:
	var result:=Recipes.resolve(draft)
	var cake:=Recipes.is_base(draft)
	var title:="挑几样原料吧" if result.is_empty() else ("开锅再揭晓" if not hints else str(result.dish))
	var needs:=Recipes.needs(draft,baked>=0)
	var missing:=_short(needs)
	var ready:=not result.is_empty() and missing.is_empty() and not needs.is_empty() and _book.at_counter(_sim)
	var detail:=_amounts(needs) if not needs.is_empty() else "先挑食材，也可以先换个做法。"
	var show_preview:bool=hints and not result.is_empty()
	if _work_note(cake,title,detail,show_preview):return
	var fresh:Dictionary=_sim.bag.preview_harvest(_sim.selected,needs)
	if not fresh.is_empty():_label("这次会用上　"+Book.Pantry.harvest_note(fresh),Folio.PINE)
	if not missing.is_empty():_label("还缺  "+_amounts(missing),Folio.RED)
	if hints and not result.is_empty() and result.dish==Recipes.DARK:_label(result.flavor,Folio.RED)
	if cake:
		if draft.has("bake"):_label(draft.bake.mix+"   ·   "+draft.bake.heat)
		if Recipes.failed_bake(draft) and not draft.bake.rescued:_label("这次容易塌。只扣胚料，出炉后可加苹果救成杯装甜点。",Folio.RED)
		if baked>=0 and draft.filling=="":_label("先选夹心，再摆装饰。")
	Paper.gap(_ui)
	_label("确认做好或出炉时，才从随身包、公共包和冰箱取料。")
	if baked>=0:
		_button(_ui.content,"抹好奶油，完成装饰",_confirm_cook(),ready).disabled=not ready
	elif cake:
		_button(_ui.content,"亲手烤胚    ·    打发、炉温和分工",_start,ready)
	elif ready:
		var row:=_flow()
		_button(row,"直接做好    ·    确认用料",_confirm_cook(),true)
		_button(row,"一起动手",_start)
	_button(_ui.content,"配料与采买",_go.bind("配料"),not ready)
	if cake:_button(_ui.content,"模具、夹心与装饰  ·  "+draft.mold+" "+draft.filling,_go.bind("装饰"))
	if baked<0:
		if cake or not ready:_link("直接做好    ·    确认用料",_confirm_cook()).disabled=not ready
		if _more("做法","切换做法与口感    ·    "+draft.method):
			for i in [0,4]:
				var line:=_flow()
				for method in Recipes.METHODS.keys().slice(i,i+4):_button(line,method,_change_method.bind(method),method==draft.method)
			_choose("finish",Recipes.METHODS[draft.method])
		var nav:=_flow()
		_link("隐藏提示" if hints else "看看提示",_pick.bind("hints",not hints),nav)
		_link("清空配料",_open_plan.bind(Recipes.plan(draft.method,{})),nav)
		if origin=="菜谱":_link("返回菜谱",_go.bind("菜谱"),nav)
		elif origin=="家常菜":_link("回到灵感",_go.bind("家常菜"),nav)
		elif origin=="集市食谱":_link("回到集市食谱",_go.bind("集市食谱"),nav)
		elif origin=="家庭日记":_link("回到那天",_ui.show_page.bind("家庭日记"),nav)
		elif origin=="出锅" and selected>=0:_link("返回成品",_open_entry.bind(selected),nav)
	else:_link("放回蛋糕胚",_open_entry.bind(baked))

func _start() -> void:
	stage=0
	_handwork={}
	if Recipes.is_base(draft):
		if not draft.has("bake"):draft.bake={"mix":Recipes.MIX[0],"heat":Recipes.HEAT[0],"job":Recipes.ROLES[0],"rescued":false}
		draft.bake.rescued=false
	_go("合做")

func _move_on() -> void:
	if screen!="合做" or stage>=2:return
	_handwork={}
	stage+=1
	_refresh(true)

func _handled(board:Hands,step:int,owner:int) -> void:
	if screen!="合做" or _owner!=owner or stage!=step:return
	if not is_instance_valid(board) or board.get_parent()!=_ui.content or _ui.page!="家庭厨房":return
	# 切配、搅拌都在松手后才换步骤。试味和摆盘只改变手边的预览。
	if stage<2:_move_on()
	else:
		_handwork.done=true
		_refresh()

func _pair(revision:int,chef:int,who:int)->void:
	if not stock.current(self,revision) or screen!="合做" or stage!=2 or chef!=_sim.selected:return
	if who!=-1 and not Relay.available(_sim,chef,who):
		_go("合做","等伙伴忙完再接力，或自己做完这一勺吧。")
		return
	helper=who
	drawer="接力"
	message=""
	_refresh(true)

func _relay()->void:
	if not Relay.available(_sim,_sim.selected,helper):
		_label("选一位在厨房的搭档。洒了能擦干，确认出锅才用料。",Folio.PINE)
		var options:=_flow()
		for i in 5:
			if Relay.available(_sim,_sim.selected,i):
				_button(options,"和 "+_sim.HEROES[i]+" 接力",_pair.bind(_pantry_revision,_sim.selected,i),true)
		if options.get_child_count()==0:_label("身边还没有空闲的伙伴。稍后再来，或自己舀汤。")
	else:
		_label(_sim.HEROES[_sim.selected]+" 和 "+_sim.HEROES[helper]+"　·　厨房接力",Folio.PINE,true)
		Relay.new().setup(self)
		_link("再选一位搭档",_pair.bind(_pantry_revision,_sim.selected,-1))
	_link("回到舀汤",_go.bind("合做"))

func _together() -> void:
	if stage==2 and drawer=="接力" and Recipes.resolve(draft).get("dish","")=="胡萝卜浓汤":
		_relay()
		return
	var caption:String="自己来" if helper<0 else _sim.HEROES[helper]
	_label("主厨  "+_sim.HEROES[_sim.selected]+"    ·    "+caption,Folio.PINE,true)
	if _more("搭档","更换搭档与分工"):
		var row:=_flow()
		_button(row,"自己来",_pick.bind("helper",-1),helper==-1)
		for i in 5:
			if i!=_sim.selected and _sim.nearby(i,_sim.selected):
				_button(row,_sim.HEROES[i],_pick.bind("helper",i),helper==i)
		if helper>=0 and Recipes.is_base(draft):
			_label("请 "+_sim.HEROES[helper]+" 帮忙做哪一步？")
			_bake_options("job",Recipes.ROLES)
		_link("分工好了",_fold.bind("搭档"))
		return
	if Recipes.is_base(draft):
		_baking()
		return
	var actions:Array = {"煮汤":["切好配菜","沿锅边搅拌","舀一勺尝味"],"煎炒":["切配","翻面","起锅"],
		"烘烤":["拌匀","放进烤箱","戴手套出炉"],"压模":["揉面团","压出"+draft.finish,"烤到酥香"],
		"搅打":["准备材料","打匀","倒进杯子"],"热饮":["备杯","慢慢加热","倒入杯中"],
		"蒸煮":["备料","盖好锅盖","揭盖"],"拌装":["切配","拌匀","装盘"]}[draft.method]
	var partner:String = _sim.HEROES[helper] if helper>=0 else "主厨"
	var recipe:=Recipes.resolve(draft)
	var tip:=_label("",Folio.PINE)
	tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var board:Hands
	if Hands.available(recipe.get("dish","")):board=Hands.new()
	elif stage==1 and draft.method in ["煎炒","蒸煮"]:board=Stove.new()
	else:board=Course.new()
	board.hidden_dish=not hints
	board.setup(draft,stage,_handwork,_ui.phone,tip,_handled.bind(board,stage,_owner))
	_ui.content.add_child(board)
	var caption_text:String="和"+partner+"一起" if helper>=0 and stage==1 else ""
	_label("%d / 3    "%[stage+1]+caption_text+actions[stage],Folio.PINE,true)
	_choose("finish",Recipes.METHODS[draft.method])
	if stage==2 and hints:_label(recipe.flavor)
	var label:String=actions[stage]
	if stage==2:
		label="确认做好，取用食材" if _handwork.get("done",false) else label+"  ·  确认用料"
		if recipe.get("dish","")=="胡萝卜浓汤":
			_button(_ui.content,"和伙伴接力",_pair.bind(_pantry_revision,_sim.selected,helper))
	_button(_ui.content,label,_confirm_cook() if stage==2 else _move_on,true)
	if helper>=0:_button(_ui.content,"交给"+partner+"收尾  ·  确认用料",_confirm_cook())
	_button(_ui.content,"回料理台调整",_go.bind("料理台"))

func _bake_value(key:String,value:String) -> void:
	if key=="mix" and draft.bake.mix!=value:_handwork={}
	draft.bake[key]=value
	_refresh()

func _bake_options(key:String,options:Array) -> void:
	var row:=_flow()
	for option in options:_button(row,option,_bake_value.bind(key,option),draft.bake[key]==option)

func _turn(board:Oven,step:int,owner:int)->void:
	if screen!="合做" or stage!=1 or step!=stage or _owner!=owner:return
	if not is_instance_valid(board) or board.get_parent()!=_ui.content or _ui.page!="家庭厨房":return
	if not Recipes.is_base(draft) or not draft.has("bake"):return
	_bake_value("heat",board.heat_key())

func _baking() -> void:
	var role:String=["打发","看烤箱","挑水果"][stage]
	var cook:String=_sim.HEROES[helper if helper>=0 and draft.bake.job==role else _sim.selected]
	var task:=cook+" 来"+role
	if stage==2:
		task="用竹签试试蛋糕"
		if helper>=0 and draft.bake.job==role:task+="  ·  "+cook+" 去挑水果"
	_label("%d / 3    %s"%[stage+1,task],Folio.PINE,true)
	var tip:=_label("",Folio.PINE)
	tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var board:=Oven.new()
	board.setup(draft,stage,_handwork,_ui.phone,tip,_turn.bind(board,stage,_owner))
	board.name="KitchenOven"
	_ui.content.add_child(board)
	if stage==0:
		_label("打发蛋白会更蓬松，快速搅打容易消泡。")
		_bake_options("mix",Recipes.MIX)
		_choose("mold",Recipes.MOLDS)
		_button(_ui.content,"倒入"+draft.mold+"模具",_pick.bind("stage",1),true)
	elif stage==1:
		_bake_options("heat",Recipes.HEAT)
		_label("高温遇上消泡的面糊，蛋糕容易塌。离开会暂停。")
		_button(_ui.content,"放进烤箱",_pick.bind("stage",2),true)
	else:
		_label(draft.bake.mix+"   ·   "+draft.bake.heat)
		if Recipes.failed_bake(draft):_label("中间凹下去了！夹心先留着，可以加苹果丁做杯装甜点。",Folio.RED)
		else:_label("蛋糕鼓起来了，出炉后再切开藏夹心吧。")
		_button(_ui.content,"戴手套出炉  ·  确认用料",_confirm_cook(),true)
	if helper>=0:_button(_ui.content,"交给"+_sim.HEROES[helper]+"收尾  ·  确认用料",_confirm_cook())
	_button(_ui.content,"回料理台调整",_go.bind("料理台"))

func _confirm_cook()->Callable:
	var revision:=_pantry_revision
	var chef:int=_sim.selected
	var mate:=helper
	var plan:=draft.duplicate(true)
	return func():
		if stock.current(self,revision) and chef==_sim.selected and helper==mate and plan==draft:_make()

func _make(relay:Dictionary={}) -> void:
	if screen not in ["料理台","合做"]:return
	if drawer=="接力" and relay.is_empty():return
	if not relay.is_empty() and (drawer!="接力" or screen!="合做" or stage!=2 or baked>=0):return
	var id := baked
	if id>=0:
		if not _book.decorate(_sim,id,draft):
			_go("料理台",_book.error)
			return
	else:
		id=_book.cook(_sim,draft,helper,relay)
		if id<0:
			_go("料理台",_book.error)
			return
	baked=-1
	helper=-1
	pending=false
	stock.resume=""
	stock.receipt=""
	_open_entry(id,"这只胚还能救。" if Recipes.failed_bake(draft) and not draft.bake.rescued else "做好了！")

func _portion(item:String,step:int) -> void:
	var amount:int = int(draft.items.get(item,0))+step
	if amount<=0:draft.items.erase(item)
	elif amount<=6 and (draft.items.has(item) or draft.items.size()<8):draft.items[item]=amount
	else:
		_go("配料","每种最多六份，一次最多八种。")
		return
	if not Recipes.is_base(draft):
		draft.mold="圆形"
		draft.filling=""
		draft.decor=[]
		draft.erase("art")
		draft.erase("bake")
		undo_steps.clear()
	message=""
	_refresh()

func _order(item:String,who:int,revision:int,shown:Dictionary) -> void:
	if _ui.page!="家庭厨房" or screen!="配料" or revision!=_pantry_revision:return
	if not is_same(_book,_ui.game.sim.days.kitchen) or who!=_sim.selected:return
	if not stock.order_allowed(self,shown,item):
		_go("配料","家里已经有了，先看看能不能转交。")
		return
	if not _book.fill_ticket(_sim,draft,baked,shown,item):
		_go("配料",_book.error)
		return
	message=DELIVERY+item+" ×1"
	_refresh()

func _unit_order(item:String,row:Control,slip:Dictionary) -> void:
	var price:int=Catalog.KITCHEN_ORDER[item]
	var amount:int=stock.uncovered(self,slip.items).get(item,0)
	var label:="订 %d 枚"%price if row!=null else "缺 %s ×%d   ·   订一份 %d 枚"%[item,amount,price]
	var press:=_order.bind(item,_sim.selected,_pantry_revision,slip)
	var lack:int=price-_sim.bag.money
	var full:bool=_sim.bag.quantity(Book.Pantry.FRIDGE_BOX,item)>=Book.Pantry.MAX_AMOUNT
	if row==null:
		if lack>0:label+="    差 %d 枚"%lack
		elif full:label+="    冰箱已满"
	var button:=_button(row,label,press) if row!=null else _link(label,press)
	button.disabled=lack>0 or full or not _book.at_counter(_sim)
	if row!=null and (lack>0 or full):
		_label("还差 %d 枚。"%lack if lack>0 else "冰箱已经放不下了。",Folio.RED)

func _shelf(key:String) -> void:
	shelf=key
	ingredient=""
	drawer=""
	_refresh(true)

func _field(need:Dictionary) -> void:
	var garden:Garden=_sim.days.garden
	var sites:=garden.ready_for(_sim,need)
	if sites.is_empty():return
	var list:=PackedStringArray()
	for i in sites:
		var crop:String=garden.plot(i).crop
		list.append("%s  %s ×%d"%[Garden.site(i),crop,Garden.yield_of(crop)])
	_label("后院熟了    "+"、".join(list),Folio.PINE)
	_link("去菜园看看    ·    保留配方",_gather.bind(_pantry_revision,_sim.selected,sites.front(),garden.plot(sites.front()).crop))

func _gather(revision:int,who:int,index:int,crop:String)->void:
	if screen not in ["冰箱","配料"] or not stock.current(self,revision):return
	var garden:Garden=_sim.days.garden
	var missing:=stock.uncovered(self,_short(Recipes.needs(draft,baked>=0)))
	if who!=_sim.selected or index not in garden.ready_for(_sim,missing) or garden.plot(index).crop!=crop:
		_go(screen,"收成或配料变了，先看看现在还缺什么。")
		return
	if not stock.can_leave(self):return
	_ui.garden_menu.point_to(garden,index)
	_ui.travel(Garden.PLACE)

func _deliver(revision:int,shown:Dictionary,only:="")->void:
	if not stock.current(self,revision) or screen!="配料" or drawer!="订货单":return
	if not stock.order_allowed(self,shown,only):
		_go("配料","家里有些食材可以转交，重新核对一下。")
		return
	if not _book.fill_ticket(_sim,draft,baked,shown,only):
		_go("配料",_book.error)
		return
	var rest:=_short(Recipes.needs(draft,baked>=0))
	var words:=DELIVERY+("这次的料都齐了！" if rest.is_empty() else "还缺  "+_amounts(rest))
	_go("料理台" if rest.is_empty() else "配料",words)

func _open_bill()->void:
	drawer="订货单"
	message=""
	_refresh(true)

func _bill(slip:Dictionary)->void:
	if not stock.order_allowed(self,slip):
		_label("这份配方暂时没有要订的食材。")
		_link("回到配料",_go.bind("配料"))
		return
	var total:int=slip.cost
	_label("送到冰箱    ·    %d 份    %d 枚"%[slip.count,total],Folio.PINE,true)
	_label(_amounts(slip.items))
	if not slip.elsewhere.is_empty():_label("另外准备    "+_amounts(slip.elsewhere))
	var enough:bool=_sim.bag.money>=total
	if not enough:_label("整单还差 %d 枚。"%[total-_sim.bag.money],Folio.RED)
	var can_order:=_book.at_counter(_sim)
	_button(_ui.content,"确认订货    ·    %d 枚"%total,_deliver.bind(_pantry_revision,slip),enough and can_order).disabled=not enough or not can_order
	_link("先不订，回到配料",_go.bind("配料"))
	Paper.gap(_ui)
	_label("想少买一点？可以单订。")
	for item in slip.items:
		var price:int=Catalog.KITCHEN_ORDER[item]
		var line:=_link("%s    ·    单订一份 %d 枚"%[item,price],_deliver.bind(_pantry_revision,slip,item))
		Paper.stock_line(line,_ui.phone,item)
		line.disabled=not can_order or price>_sim.bag.money

func _pantry() -> void:
	_label("配料    ·    萝卜币 %d 枚"%_sim.bag.money,Folio.PINE,true)
	var slip:=_book.ticket(_sim,draft,baked)
	if drawer=="订货单":
		_bill(slip)
		return
	var needed:=Recipes.needs(draft,baked>=0)
	_label("已选  "+_amounts(needed) if not needed.is_empty() else "点食材选择份量。加减不扣料，订货会立即付款。")
	_button(_ui.content,"回料理台    ·    确认配比",_go.bind("料理台"),true)
	var missing:=_short(needed)
	var rest:=stock.uncovered(self,missing)
	if not missing.is_empty():
		stock.partners(self,missing)
	if not rest.is_empty():
		_field(rest)
		_label("缺料  ·  订货直接送进冰箱，到店另买。",Folio.RED)
	var grouped:bool=slip.get("count",0)>1 and stock.order_allowed(self,slip)
	if grouped:
		_link("看订货单    ·    %d 份   %d 枚"%[slip.count,slip.cost],_open_bill)
	for item in rest:
		if Catalog.KITCHEN_ORDER.has(item) and not grouped and not slip.is_empty():_unit_order(item,null,slip)
	stock.shops(self,rest)
	if not missing.is_empty():stock.alternatives(self)
	if baked>=0:return
	Paper.gap(_ui)
	if _more("分类","切换食材    ·    "+shelf):
		var row:=_flow()
		for key in GROUPS:_button(row,key,_shelf.bind(key),shelf==key)
		return
	if ingredient!="":
		var n:int=draft.items.get(ingredient,0)
		var available:int=_sim.bag.kitchen_stock(_sim.selected,ingredient)
		_label("%s   ·   已选 %d   /   库存 %d"%[ingredient,n,available],Folio.PINE,true)
		var row:=_flow()
		_button(row,"减一份",_portion.bind(ingredient,-1)).disabled=n==0
		_button(row,"加一份",_portion.bind(ingredient,1)).disabled=n>=6
		if Catalog.KITCHEN_ORDER.has(ingredient) and rest.has(ingredient) and not slip.is_empty():
			_unit_order(ingredient,row,slip)
		_link("继续挑食材",_pick.bind("ingredient",""))
		return
	_label("食材   ·   已选 / 库存")
	var list:Array=GROUPS[shelf]
	for j in range(0,list.size(),2):
		var line:=HBoxContainer.new()
		line.add_theme_constant_override("separation",6)
		_ui.content.add_child(line)
		for item in list.slice(j,j+2):
			var have:int=_sim.bag.kitchen_stock(_sim.selected,item)
			var n:int=draft.items.get(item,0)
			var pick:=_link("%s  ×%d / %d"%[item,n,have],_pick.bind("ingredient",item),line)
			Paper.stock_line(pick,_ui.phone,item,{},false,true,n>0)

func _icing() -> void:
	_label("第二层，藏一点惊喜",Folio.PINE,true)
	_picture(draft,false)
	if Recipes.failed_bake(draft):
		_label("先到「亲手烤胚」调整面糊或炉温，胚长高了才能装饰。")
		_button(_ui.content,"调整烤法",_start,true)
		_link("返回料理台",_go.bind("料理台"))
		return
	if draft.filling=="":
		_label("选一层夹心，就能抹奶油、自由裱花或摆上祝福小牌。")
		if baked<0:_choose("mold",Recipes.MOLDS)
		_choose("filling",Recipes.FILLINGS)
	elif _more("夹心","更换夹心    ·    "+draft.filling+"  /  "+draft.mold):
		if baked<0:_choose("mold",Recipes.MOLDS)
		_choose("filling",[""]+Recipes.FILLINGS if baked<0 else Recipes.FILLINGS)
	if draft.filling!="":
		_button(_ui.content,"自由裱花    ·    摆水果、插小牌",_go.bind("裱花台"),true)
		if _more("固定","六格装饰与花环"):
			_label("每份可切六小块，奶油花取自抹面。")
			var row := _flow()
			for top in Recipes.TOPPINGS:
				_button(row,"＋"+top,_top.bind(top)).disabled=draft.decor.size()>=6
			row=_flow()
			_button(row,"撤销",_top.bind("撤销")).disabled=draft.decor.is_empty()
			_button(row,"转一格",_top.bind("转一格")).disabled=draft.decor.size()<2
			_button(row,"莓果花环",_top.bind("花环"))
	_button(_ui.content,"就这样，回料理台",_go.bind("料理台"),draft.filling=="")

func _top(top:String) -> void:
	undo_steps.clear()
	match top:
		"撤销":draft.decor.pop_back()
		"转一格":draft.decor.push_front(draft.decor.pop_back())
		"花环":draft.decor=["草莓","奶油","草莓","奶油","草莓","奶油"]
		_:
			if draft.decor.size()<6:draft.decor.append(top)
	_refresh()

func _caption(entry:Dictionary) -> String:
	var result := Recipes.resolve(entry.plan)
	return result.dish if entry.title=="" else entry.title+" · "+result.dish

func _curios() -> void:
	var entries:=Finds.curios(_book)
	_label("怪味画册    ·    %d / %d"%[entries.size(),Finds.RESPONSES.size()],Folio.PINE,true)
	_label("每种怪味留最近的一锅。收藏过画片，就用那一张。")
	for kind:String in entries:
		var id:int=entries[kind]
		var entry:Dictionary=_book.entries[id]
		var title:String=entry.title if not entry.title.is_empty() else kind
		var caption:String=kind if title!=kind else _sim.HEROES[entry.chef]+" 做的"
		if title.length()>10:title=title.left(9)+"…"
		if not entry.prints.is_empty():caption+=" · 画片"
		_recipe_line(title,"家庭厨房",_open_curio.bind(_book,entry,id),caption,entry.plan)
	_link("回到家庭手记",_go.bind("手记"))

func _open_curio(book,entry:Dictionary,id:int)->void:
	if screen!="怪味画册" or not is_same(book,_ui.game.sim.days.kitchen) or not is_same(_book,book):return
	if id<0 or id>=book.entries.size() or not is_same(entry,book.entries[id]):return
	_open_entry(id)

func _history() -> void:
	_label("家庭手记    ·    %s 下厨 %d 次"%[_sim.HEROES[_sim.selected],_book.practice(_sim.selected)],Folio.PINE,true)
	var indices:=_flow()
	_link("我的拿手菜",_go.bind("拿手菜"),indices)
	var odd:=Finds.curios(_book)
	if not odd.is_empty():
		_link("怪味画册  %d / %d"%[odd.size(),Finds.RESPONSES.size()],_go.bind("怪味画册"),indices)
	if _book.entries.is_empty():
		_label("第一次开锅后，配比和尝过的伙伴都会记在这里。")
		return
	if not _book.favorites.is_empty() and _more("偏爱","他们喜欢的味道"):
		var favorites := _flow()
		for who in _book.favorites:
			_button(favorites,_sim.HEROES[who],_open_entry.bind(_book.favorites[who]))
	var start := _book.entries.size()-history_page*5-1
	for id in range(start,maxi(-1,start-5),-1):
		var e:Dictionary = _book.entries[id]
		var left := _book.left(id)
		var words := "台上 ×%d"%left if left>0 else "已分完"
		var name := _caption(e)
		var result:=Recipes.resolve(e.plan)
		if result.dish==Recipes.DARK:
			if e.title=="":name=result.mishap+" · 黑暗料理"
			if left==0:words="已收起"
		if name.length()>14:name=name.left(13)+"…"
		_button(_ui.content,name+"   ·   "+words,_open_entry.bind(id))
	var row := _flow()
	if history_page>0:_button(row,"上一页",_pick.bind("history_page",history_page-1))
	if start>=5:_button(row,"下一页",_pick.bind("history_page",history_page+1))

func _names(ids:Array) -> String:
	var names := PackedStringArray()
	for i in ids:names.append(_sim.HEROES[i])
	return "、".join(names)

func _opinion(e:Dictionary,who:int)->void:
	if who not in e.tasted:return
	var idea:=Book.Practice.variation(e.plan,who)
	if idea.is_empty():return
	var name:String=_sim.HEROES[who]
	_label(name+"　"+idea.words)
	var missing:=_short(Recipes.needs(idea.plan))
	var detail:="看配方" if missing.is_empty() else "缺 %d 种原料"%missing.size()
	_recipe_line(idea.change,"汤锅",_open_plan.bind(idea.plan),detail,idea.plan if hints else {})

func _on_plate(book,id:int)->bool:
	return screen=="出锅" and id==selected and is_same(_book,book) and is_same(_ui.game.sim.days.kitchen,book) \
		and _book.at_counter(_sim) and _book.left(id)>0

func _offer_slice(book,id:int,entry:Dictionary) -> void:
	if not _on_plate(book,id) or not is_same(_book.entries[id],entry):return
	var available:=_book.plate_pieces(id)
	if available.is_empty():return
	_chosen_slice=available[0] if drawer!="递蛋糕" else -1
	_fold("递蛋糕")

func _pick_piece(piece:int,book,id:int,entry:Dictionary)->void:
	if not _on_plate(book,id) or not is_same(_book.entries[id],entry) or piece not in book.plate_pieces(id):return
	_chosen_slice=piece
	drawer="递蛋糕"
	_refresh(true)

func _give_piece(who:int,book,id:int,entry:Dictionary,piece:int)->void:
	if not _on_plate(book,id) or drawer!="递蛋糕" or piece!=_chosen_slice or not is_same(entry,book.entries[id]):return
	if piece not in book.plate_pieces(id):
		_go("出锅","这块已经不在盘里了，再选一块吧。")
		return
	if who<0:
		_go("装盒","",false,piece)
		return
	_after(_book.share(_sim,id,[who],piece),_sim.message)

func _slice_picker(left:int) -> void:
	var entry:Dictionary=_book.entries[selected]
	var question:="第一块想给谁？" if left==Cake.PIECES else "这一块想给谁？"
	if Cake.snow_serving(entry.plan)==_chosen_slice:question="这块插着小雪人，想给谁？"
	_label(question,Folio.PINE,true)
	var row:=_flow()
	for i in 5:
		if _sim.nearby(_sim.selected,i) and _sim.people[i].busy!="睡觉":
			_button(row,"我来吃" if i==_sim.selected else "给 "+_sim.HEROES[i],
				_give_piece.bind(i,_book,selected,entry,_chosen_slice))
	var nav:=_flow()
	_link("把这块装进便当",_give_piece.bind(-1,_book,selected,entry,_chosen_slice),nav)
	_link("先放回盘里",_fold.bind("递蛋糕"),nav)

func _finished() -> void:
	var e:Dictionary = _book.entries[selected]
	var result := Recipes.resolve(e.plan)
	var dark:bool = result.dish==Recipes.DARK
	var left := _book.left(selected)
	if just_packed and bento.show_packed(self):return
	var chefs:String = _sim.HEROES[e.chef]
	if e.helper>=0:chefs+=" 和 "+_sim.HEROES[e.helper]
	var variant:String = "家传做法" if Recipes.recipe(result.dish)==e.plan else "自家新做法"
	var method:String=e.plan.method+" / "+e.plan.finish
	if dark or Recipes.is_base(e.plan):
		var caption:=_caption(e)
		if dark and e.title=="":caption+="    ·    "+str(result.mishap)
		_label(caption,Folio.RED if dark else Folio.PINE,true)
		if drawer=="递蛋糕" and _chosen_slice not in _book.plate_pieces(selected):
			drawer=""
			_chosen_slice=-1
		_picture(e.plan,e.cut,left)
		if e.cut and left>0 and drawer=="递蛋糕" and _book.at_counter(_sim):
			_slice_picker(left)
			return
		_label(chefs+"   ·   "+variant+"   ·   "+method)
	else:
		var flavor:String=result.flavor.trim_prefix(e.plan.finish+" · ")
		Paper.new().note(_ui,"成品",chefs+"  ·  "+variant,_caption(e),method+"\n"+flavor,e.plan)
	if e.has("harvest"):_label("用了"+Book.Pantry.harvest_note(e.harvest),Folio.PINE)
	if e.has("relay"):
		var who:int=e.relay.ladle
		var other:int=e.helper if who==e.chef else e.chef
		_label("厨房接力　·　%s 舀汤，%s 接碗%s。"%[_sim.HEROES[who],_sim.HEROES[other],"，一起托稳" if e.relay.helped else ""],Folio.PINE)
	if e.plan.has("bake"):
		var note:String=e.plan.bake.mix+"   ·   "+e.plan.bake.heat
		if e.helper>=0:note+="   ·   "+_sim.HEROES[e.helper]+"帮忙"+e.plan.bake.job
		_label(note)
	if e.cut and e.plan.filling!="":_label("切开啦！里面藏着"+e.plan.filling+"。",Folio.RED)
	elif dark or Recipes.is_base(e.plan):_label(result.flavor)
	if left>0 and not _book.at_counter(_sim):
		_label("回厨房再分这一份吧。")
	elif result.dish==Recipes.SUNKEN:
		_label("把塌下来的胚掰碎，拌进苹果丁，装进玻璃杯。")
		var apples:int=_sim.bag.kitchen_stock(_sim.selected,"苹果")
		_button(_ui.content,"救成杯装甜点    ·    苹果 ×1",_act.bind("补救"),true).disabled=apples<1
		if apples<1:_button(_ui.content,"去红果篮买苹果",_ui.visit_shop.bind(_sim.AREAS.find("红果篮")))
	elif left>0:
		if result.portions>1 and not e.cut:
			_button(_ui.content,"切成五块",_act.bind("切开"),true)
			if e.plan.filling=="":_button(_ui.content,"加夹心，摆装饰",_decorate)
		else:
			_label(("还剩 %d 块    ·    点一块分给伙伴"%left if e.cut else "还剩一份") + ("    ·    可以尝一小口" if dark else ""),Folio.PINE,true)
			var nearby:Array = []
			for i in 5:
				if _sim.nearby(_sim.selected,i) and _sim.people[i].busy!="睡觉":nearby.append(i)
			if not dark:
				var companions:=_label("在身边  ·  "+_names(nearby))
				companions.custom_minimum_size.y=48 if _ui.phone else 32
				companions.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
				var row := _flow()
				if nearby.size()>1:
					_button(row,"一起吃",_share.bind(nearby,_pantry_revision,selected,_sim.selected),true).disabled=e.cut and left<nearby.size()
				_button(row,"我来吃",_share.bind([_sim.selected],_pantry_revision,selected,_sim.selected),nearby.size()==1 or (e.cut and left<nearby.size()))
				_button(row,"便当与留饭",_go.bind("装盒"))
				if _more("分餐","上桌、送给伙伴或试味"):
					row=_flow()
					_button(row,"上餐桌",_serve.bind(_pantry_revision,selected,_sim.selected))
					for i in nearby:
						if i!=_sim.selected:_button(row,"给 "+_sim.HEROES[i],_share.bind([i],_pantry_revision,selected,_sim.selected))
			else:_button(_ui.content,"保留记录，收起这锅",_act.bind("收起"))
			if drawer=="分餐" or dark:
				var tasters := _flow()
				for i in nearby:
					if i not in e.tasted:_button(tasters,_sim.HEROES[i]+" 尝尝",_taste.bind(i))
	else:_label("料理台上已分完，复做要重新备料。")
	if not e.tasted.is_empty():
		if drawer!="偏爱":_label("尝过  ·  "+_names(e.tasted))
		if not dark and _more("偏爱","记录最喜欢的做法与改良建议"):
			_label("点名字记下最喜欢的做法，再点取消。")
			var loved := _flow()
			for i in e.tasted:
				_button(loved,_sim.HEROES[i],_prefer.bind(i),_book.favorites.get(i,-1)==selected)
			# 先回答刚尝过的那一只，其余意见仍可以翻回。
			for i in range(e.tasted.size()-1,-1,-1):_opinion(e,e.tasted[i])
	if result.dish!=Recipes.SUNKEN and left>0 and _book.at_counter(_sim) and e.cut not in e.prints:
		_link("收藏画片"+("    ·    切面" if e.cut else ""),_act.bind("留影"))
	if dark and _more("下锅","下一锅试什么"):
		var ideas:=Finds.suggest(_sim,e.plan)
		_label("这锅可以留下当纪念。再做一锅要重新备料。")
		for idea:Dictionary in ideas:
			_ui.daily._line(idea.name,"家庭厨房",_open_plan.bind(idea.plan),idea.plan.method)
		if ideas.is_empty():_link("换几样主料试试",_go.bind("食谱"))
	if not _more("作品","取名、画片与复做"):return
	var actions:=_flow()
	if not e.prints.is_empty():_button(actions,"翻画片",_go.bind("成品画"))
	_button(actions,"取名",_go.bind("取名"))
	_button(actions,"复做或改良",_open_plan.bind(e.plan))
	if result.portions==1 or e.cut:_label(_amounts(Recipes.needs(e.plan)))
	if _book.at_counter(_sim) and _short(Recipes.needs(e.plan)).is_empty() and (result.portions==1 or e.cut):
		_button(_ui.content,"照原配比再做一份",_repeat.bind(selected))

func _prefer(who:int) -> void:
	if _book.prefer(selected,who):_refresh()
	else:_go("出锅",_book.error)

func _repeat(id:int) -> void:
	if selected!=id or screen!="出锅":return
	var made:=_book.cook(_sim,_book.entries[id].plan)
	if made<0:_go("出锅",_book.error)
	else:_open_entry(made,"又做好一份啦。")

func _album() -> void:
	var entry:Dictionary = _book.entries[selected]
	_label(_caption(entry),Folio.PINE,true)
	for sliced in entry.prints:
		if sliced is String:
			var base:Dictionary=entry.plan.duplicate(true)
			base.filling=""
			base.decor=[]
			_picture(base,false)
			_label("刚烤出的蛋糕胚")
			continue
		_picture(entry.plan,sliced)
		_label("藏在里面的"+entry.plan.filling if sliced and entry.plan.filling!="" else ("切面" if sliced else "刚做好时"))
	_button(_ui.content,"回到这一页",_open_entry.bind(selected))

func _name() -> void:
	var edit := LineEdit.new()
	edit.placeholder_text="给这次的做法取个名"
	edit.max_length=16
	edit.text=_book.entries[selected].title
	edit.add_theme_font_override("font",Folio.RoundFace)
	edit.add_theme_font_size_override("font_size",25 if _ui.phone else 19)
	edit.custom_minimum_size.y=66 if _ui.phone else 44
	_ui.content.add_child(edit)
	_button(_ui.content,"记在配方上",func():_after(_book.rename(selected,edit.text),"取好名字了。"),true)
	_button(_ui.content,"先不改",_open_entry.bind(selected))

func _decorate() -> void:
	pending=true
	undo_steps.clear()
	baked=selected
	draft=_book.entries[baked].plan.duplicate(true)
	draft.filling="草莓"
	_go("装饰")

func _after(success:bool,words:String) -> void:
	_go("出锅",words if success else _book.error)

func _act(key:String) -> void:
	match key:
		"补救":_after(_book.rescue(_sim,selected),"苹果丁和蛋糕碎，一口能吃到两种口感。")
		"切开":_after(_book.cut(selected),"第一块给谁呢？")
		"收起":_after(_book.discard(_sim,selected),"手帐留好了，下次换种搭配。")
		"留影":_after(_book.photograph(selected),"画片夹进手帐啦。")

func _serve(revision:int,id:int,who:int)->void:
	if not stock.current(self,revision) or screen!="出锅" or id!=selected or who!=_sim.selected:return
	var served:=_book.serve(_sim,selected)
	if served:stock.receipt=""
	_after(served,_sim.message)

func _share(people:Array,revision:int,id:int,who:int) -> void:
	if not stock.current(self,revision) or screen!="出锅" or id!=selected or who!=_sim.selected:return
	var shared:=_book.share(_sim,selected,people)
	if shared:stock.remember_meal(self)
	_after(shared,_sim.message)

func _taste(who:int) -> void:
	var words := _book.taste(_sim,selected,who)
	if words=="":
		_after(false,words)
		return
	var entry:Dictionary=_book.entries[selected]
	if who not in entry.tasted or Book.Practice.variation(entry.plan,who).is_empty():
		_after(true,words)
		return
	message=words
	drawer="偏爱"
	just_packed=false
	_refresh(true)

func _pack() -> void:
	if screen=="装盒":bento.commit(self)

# 生活页只在玩家点饭盒提示时进入。保留正在准备的配方。
func open_boxes(ui) -> void:
	_bind(ui)
	_reply={}
	_kept_only=false
	_focus_box=Vector2i(-1,-1)
	screen="饭盒"
	drawer=""
	ingredient=""
	message=""
	if ui.page=="家庭厨房":_refresh(true)
	else:ui.show_page("家庭厨房")

# 背包页也能调用。便当跟人走，留饭只能到家后吃。
func packed_page(ui,who:=-1) -> void:
	_bind(ui)
	_parcels(true,who if who>=0 else _sim.selected)

func _parcels(portable:bool,who:=-1) -> void:
	var replies:=not portable and _box_notes()
	var boxes:={}
	for parcel:Dictionary in _book.packs:
		if portable and (parcel.who!=who or (parcel.box=="留饭" and who!=_sim.selected)):continue
		var key:=Vector2i(parcel.who,Book.BOXES.find(parcel.box))
		if not boxes.has(key):boxes[key]=[]
		boxes[key].append(parcel)
	if boxes.is_empty():
		if not portable and not replies:_label("还没装盒。到「手记」选一道做好的菜吧。")
		return
	# 一只饭盒只画一次。同一格的食用与取回仍绑定原记录，不会因挪动格子而吃错菜。
	var order:=boxes.keys()
	if not portable and order.has(_focus_box):
		order.erase(_focus_box)
		order.push_front(_focus_box)
	for key:Vector2i in order:
		var kind:String=Book.BOXES[key.y]
		var slots:={}
		for item:Dictionary in boxes[key]:slots[item.slot]=item.id
		Paper.gap(_ui,5)
		var heading:String="%s 的%s"%[_sim.HEROES[key.x],kind]
		if portable and kind=="留饭":heading="留在家里　·　"+_sim.HEROES[key.x]
		_label(heading,Folio.PINE,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		Bento.Tray.new().mount(self,kind,slots,{},-1,Callable(),_book.box_pieces(key.x,kind))
		# 看朋友带走的饭盒时，菜名已写在格子下面。只补自取名和接下来能做的事。
		if kind!="留饭" and key.x!=_sim.selected:
			for parcel:Dictionary in boxes[key]:
				var nickname:String=_book.entries[parcel.id].title
				if nickname!="":_label(Book.SLOT_NAMES[parcel.slot]+"　"+nickname)
			_label("切换到 %s 就能吃这份便当。"%_sim.HEROES[key.x]).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			continue
		for parcel:Dictionary in boxes[key]:_portion_row(parcel,portable)

func _portion_row(parcel:Dictionary,portable:bool)->void:
	if leave.portion(self,parcel,portable):return
	var entry:Dictionary=_book.entries[parcel.id]
	var name:String=entry.title if entry.title!="" else _caption(entry)
	var title:String=Book.SLOT_NAMES[parcel.slot]+"　"+name
	var mine:bool=_sim.selected==parcel.who
	var separate:=not portable and mine and name.length()>10
	if separate:_label(title)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",9 if _ui.phone else 6)
	row.mouse_filter=Control.MOUSE_FILTER_PASS
	_ui.content.add_child(row)
	if separate:
		row.alignment=BoxContainer.ALIGNMENT_END
	else:
		var label:Label=_ui.label(row,title,23 if _ui.phone else 17,"364d43")
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_override("font",Folio.RoundFace)
	if mine:
		var eat:=_button(row,"吃这一份",_parcel.bind(parcel,false,portable),true)
		eat.size_flags_horizontal=Control.SIZE_SHRINK_END
		eat.disabled=parcel.box=="留饭" and _sim.actor().zone!=1
		if eat.disabled:eat.tooltip_text="回到家里一楼再吃。"
	if not portable and (mine or (parcel.box=="留饭" and parcel.sender==_sim.selected)):
		var back:=_link("放回料理台",_parcel.bind(parcel,true,false),row)
		back.size_flags_horizontal=Control.SIZE_SHRINK_END
	var thanks:=_book.homecoming.thanks(_sim,_book,parcel)
	if thanks!="":
		_label(thanks,Folio.PINE)
		if mine:
			_label("想吃时再到一楼，饭会留在这里。" if _sim.actor().zone!=1 else "想现在吃就点「吃这一份」，也可以晚点再来。")
		else:
			_label("切换到 %s，在家里一楼就能吃。"%_sim.HEROES[parcel.who])

func _parcel(parcel:Dictionary,take_back:bool,portable:bool) -> void:
	var index := -1
	for i in _book.packs.size():
		if is_same(_book.packs[i],parcel):index=i
	var ok := _book.reclaim(_sim,index) if take_back else _book.eat_pack(_sim,index)
	var words:String = ("放回料理台了。" if take_back else _sim.message) if ok else _book.error
	if portable:
		_sim.say(words)
		_ui.rebuild()
	else:_go("饭盒",words)

func _box_link(symbol:String,words:String,action:Callable,primary:bool,large:=false) -> void:
	var b:=_button(_ui.content,words,action,primary)
	var diameter:=46. if _ui.phone else 32.
	if large:diameter=72. if _ui.phone else 55.
	b.custom_minimum_size.y=diameter+18.
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal","hover","pressed","disabled"]:
		var style:=b.get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_left=diameter+24.
		b.add_theme_stylebox_override(state,style)
	Icons.new().attach(b,symbol,diameter,11.)

# 新回礼只显示一只盒子。翻旧页和切换收藏不会替玩家拆开其他回礼。
func _box_notes() -> bool:
	var unread:Dictionary={}
	var read:Dictionary={}
	var count:=0
	var tomorrow:=_book.homecoming.tomorrow(_sim)
	for item in _book.homecoming.visible_cards(_sim):
		if item.opened:
			if read.is_empty():read=item
			count+=1
		elif unread.is_empty():unread=item
	if not unread.is_empty():
		_label("%s 吃了你留的%s，给你留了回礼。"%[
			_sim.HEROES[unread.who],_caption(_book.entries[unread.id])],Folio.PINE)
		_box_link("便当","打开饭盒    ·    来自 "+_sim.HEROES[unread.who],_read_reply.bind(unread),true)
	elif _book.homecoming.awaiting_open(_sim):
		_label("家里有给你的回礼，回去打开饭盒看看吧。",Folio.PINE)
	elif tomorrow!="":
		_label(tomorrow,Folio.PINE)
	elif read.is_empty():return false
	if count>0:
		if unread.is_empty():_box_link("日记","饭盒里的回礼    ·    %d 张"%count,_read_reply.bind(read),false)
		else:_link("翻看以前的回礼    ·    %d 张"%count,_read_reply.bind(read))
	Paper.gap(_ui)
	return true

func _read_reply(item:Dictionary,kept_only:=false) -> void:
	if not is_same(_ui.game.sim.days.kitchen,_book) or not _book.homecoming.open(_sim,item):
		_go("饭盒")
		return
	_reply=item
	_kept_only=kept_only
	_go("回礼")

func _keep_reply(item:Dictionary) -> void:
	if not is_same(_ui.game.sim.days.kitchen,_book) or not is_same(item,_reply):return
	if _sim.selected!=item.sender:return
	if not _book.homecoming.keep(_sim,item):
		_go("回礼","收藏夹满了，先取消一张收藏吧。")
		return
	if not item.kept:_kept_only=false
	message=""
	_refresh()

func _reply_page() -> void:
	var pages:Array=[]
	var index:=-1
	var favorite:Dictionary={}
	for item in _book.homecoming.visible_cards(_sim):
		if not item.opened:continue
		if item.kept and favorite.is_empty():favorite=item
		if _kept_only and not item.kept:continue
		if is_same(item,_reply):index=pages.size()
		pages.append(item)
	if index<0:
		_link("返回饭盒",_go.bind("饭盒"))
		return
	var entry:Dictionary=_book.entries[_reply.id]
	var note:=Thanks.page_text(_sim,entry,_reply)
	_label(note.heading,Folio.PINE,true)
	_label("%s   写给   %s    ·    %s"%[note.author,note.sender,Diary.calendar(_reply.day)])
	Paper.gap(_ui,6)
	_label("%s    ·    %s"%[Book.SLOT_NAMES[_reply.slot],note.food],Folio.PINE)
	if _reply.has("place"):
		_label("%s 在%s给 %s 留的这一份。"%[note.sender,_reply.place,note.author])
	var cooks:String=_sim.HEROES[entry.chef]
	if entry.helper>=0:cooks+=" 和 "+_sim.HEROES[entry.helper]
	if entry.chef!=_reply.sender or entry.helper>=0:
		_label(cooks+" 下厨。" if _reply.has("place") else cooks+" 下厨，"+note.sender+" 留的那份。")
	if _reply.left!=_reply.day:
		_label("%s 留饭，%s 吃了这一份。"%[Diary.calendar(_reply.left),Diary.calendar(_reply.day)])
	if note.drawn:_picture(entry.plan,entry.cut)
	var body:=_label(note.body,"634430",true)
	body.add_theme_constant_override("line_spacing",6)
	Paper.gap(_ui)
	if _sim.selected==_reply.sender:
		_button(_ui.content,"取消收藏" if _reply.kept else "收藏这张",_keep_reply.bind(_reply),not _reply.kept)
	if pages.size()>1:
		var row:=_flow()
		if index>0:_link("上一张",_read_reply.bind(pages[index-1],_kept_only),row)
		if index+1<pages.size():
			_link("%d / %d   下一张"%[index+1,pages.size()],_read_reply.bind(pages[index+1],_kept_only),row)
	var nav:=_flow()
	_link("返回饭盒",_go.bind("饭盒"),nav)
	if _kept_only:_link("全部回礼",_read_reply.bind(_reply),nav)
	elif not favorite.is_empty():_link("只看收藏",_read_reply.bind(favorite,true),nav)

# 裱花台。每次按下到松手合为一笔，画布自绘期间不重建父滚动框。
func _snapshot() -> void:
	if undo_steps.size()>=32:undo_steps.pop_front()
	undo_steps.append({"decor":draft.decor.duplicate(),"art":draft.get("art",{"turn":0,"marks":[]}).duplicate(true)})

func _studio_action(action:String) -> void:
	if action=="摘下雪人牌":
		var index:=Cake.sign_index(draft)
		if index<0:return
		_snapshot()
		draft.art.marks.remove_at(index)
	elif action=="撤销":
		if undo_steps.is_empty():return
		var prior:Dictionary=undo_steps.pop_back()
		draft.decor=prior.decor
		draft.art=prior.art
	else:
		_snapshot()
		if not draft.has("art"):draft.art={"turn":0,"marks":[]}
		match action:
			"清空":
				draft.decor=[]
				draft.art.marks=[]
			"转动":draft.art.turn=(draft.art.turn+1)%24
			"花冠","爱心","星空":
				draft.decor=[]
				draft.art={"turn":0,"marks":[]}
				var total:int={"花冠":24,"爱心":36,"星空":12}[action]
				for i in total:
					var angle:=TAU*i/total
					var p:=Vector2.UP.rotated(angle)*728.
					var kind:="草莓" if i%4==0 else "奶油花"
					if action=="爱心":
						p=Vector2(16.*pow(sin(angle),3.),-13.*cos(angle)+5.*cos(2.*angle)+2.*cos(3.*angle)+cos(4.*angle)-2.)*42.
						kind="可可花" if i%3==0 else "奶油花"
					elif action=="星空":
						p*=.49 if i%2 else .97
						kind="奶油花" if i%2 else "浓可可"
					draft.art.marks.append({"kind":kind,"x":roundi(p.x),"y":roundi(p.y),"text":""})
	_refresh()

func _studio_status(label:Label,remove_sign:Button=null) -> void:
	var count:int=draft.get("art",{}).get("marks",[]).size()
	var extra:=Recipes.needs(draft,true)
	var allow_move:=brush==Recipes.SNOW_SIGN and Cake.sign_index(draft)>=0
	if is_instance_valid(remove_sign):remove_sign.visible=allow_move
	label.text=("已满，先撤销一笔。" if count>=Recipes.MARK_LIMIT and not allow_move else "%d / %d   "%[count,Recipes.MARK_LIMIT])+"夹心和装饰  "+_amounts(extra)

func _write_sign(value:String,canvas:Cake) -> void:
	var clean:=value.strip_edges().replace("\t","").left(6)
	sign_text=clean if clean!="" else "给你"
	canvas.sign_text=sign_text

func _studio() -> void:
	var inset:=MarginContainer.new()
	inset.add_theme_constant_override("margin_top",8)
	_ui.content.add_child(inset)
	var row:=HFlowContainer.new()
	row.add_theme_constant_override("h_separation",6)
	inset.add_child(row)
	_button(row,"完成裱花",_go.bind("装饰"),true)
	for action in ["转动","撤销"]:_button(row,action,_studio_action.bind(action))
	var canvas:=Cake.new()
	canvas.name="CakeStudio"
	canvas.setup(draft,false,_ui.phone,true)
	var index:=Cake.sign_index(draft)
	# 复做旧蛋糕时挪动原牌，摘下后才能换成院子里今天这一只。
	canvas.snow_look=draft.art.marks[index].snow.duplicate() if index>=0 else Recipes.Wishes.current(_sim)
	if canvas.snow_look.is_empty() and brush==Recipes.SNOW_SIGN:brush="奶油花"
	canvas.tool=brush
	canvas.sign_text=sign_text
	_ui.content.add_child(canvas)
	canvas.before_stroke.connect(_snapshot)
	# 把常用动作留在盘沿，不把「完成」在纸尾再排一遍。
	var strip:=_flow()
	_strip_link(strip,"工具","换工具  ·  "+brush)
	_strip_link(strip,"模板","套用模板")
	var remove_sign:Button
	if brush==Recipes.SNOW_SIGN:
		remove_sign=_link("摘下雪人牌",_studio_action.bind("摘下雪人牌"),strip)
	if drawer=="工具":
		var tools:=GridContainer.new()
		tools.columns=4
		tools.add_theme_constant_override("h_separation",6)
		tools.add_theme_constant_override("v_separation",6)
		_ui.content.add_child(tools)
		for tool in Recipes.TOOLS:
			if tool==Recipes.SNOW_SIGN and canvas.snow_look.is_empty():continue
			var choice:=_button(tools,tool,_change_tool.bind(tool),brush==tool)
			choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			Cake.decorate_button(choice,canvas.snow_look,_ui.phone)
	elif drawer=="模板":
		_label("模板会替换当前装饰，可以撤销。")
		row=_flow()
		for template in ["花冠","爱心","星空"]:_button(row,template+"模板",_studio_action.bind(template))
		_link("清空",_studio_action.bind("清空"),row)
	elif brush=="小牌":
		var edit:=LineEdit.new()
		edit.max_length=6
		edit.text=sign_text
		edit.placeholder_text="写六个字以内的祝福"
		edit.add_theme_font_override("font",Folio.RoundFace)
		edit.add_theme_font_size_override("font_size",25 if _ui.phone else 18)
		edit.custom_minimum_size.y=60 if _ui.phone else 40
		edit.text_changed.connect(_write_sign.bind(canvas))
		_ui.content.add_child(edit)
		if _more("祝福","常用祝福"):
			row=_flow()
			for words in Recipes.SIGN_TEXT:_button(row,words,_pick.bind("sign_text",words),words==sign_text)
	if drawer=="":
		_label("按住看位置，松手把雪人插上。再点别处就能挪动。" if brush==Recipes.SNOW_SIGN else
			"拖动挤花，松手放水果或小牌。沿盘子外侧滑动翻页。")
	var status:=_label("",Folio.PINE)
	canvas.edited.connect(_studio_status.bind(status,remove_sign))
	_studio_status(status,remove_sign)

func _strip_link(row:Control,key:String,caption:String)->void:
	_link(("收起  " if drawer==key else "展开  ")+caption,_fold.bind(key),row)

func _change_tool(tool:String) -> void:
	brush=tool
	drawer=""
	_refresh(true)
