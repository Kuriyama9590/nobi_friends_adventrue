extends RefCounted
## 独立手帐页。前往摊车只排入行程，不改变 F 近景和 Enter 点单。
const Market=preload("res://snow_street/weekend_market.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Paper=preload("res://snow_street/kitchen_ui_paper.gd")
const Craft=preload("res://snow_street/family_craft.gd")
const WEEK:=["日","一","二","三","四","五","六"]
var _ui
var _sim
var _m:Market
var _book_id:=-1
var _revision:=0
var _shown:Array=[]
var _feedback:=""
var _editor:=false
var _key:=""
var _panel:=""
var _sheet:=0
var price:=1
var palette:=0
var board:=0
var mate:=-1
var role:=0
var breakfast_dish:=""
var breakfast_mate:=-1
var _clock:Timer

func _text(words:String,large:=false,ink:="364d43")->void:
	var l:Label=_ui.label(_ui.content,words,(26 if large else 23) if _ui.phone else (21 if large else 17),ink)
	l.add_theme_font_override("font",Folio.Marker if large else Folio.RoundFace)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _row()->HFlowContainer:
	var line:=HFlowContainer.new()
	line.add_theme_constant_override("h_separation",6)
	line.add_theme_constant_override("v_separation",6)
	_ui.content.add_child(line)
	return line

func _dispatch(version:int,fn:Callable)->void:
	# 同一摊的下一包可能恰好也找相同的零钱。旧按钮不能替新订单确认。
	if version!=_revision or _ui.page!="周末集市":return
	if _ui.game.sim.days.market!=_m or _shown!=_state():
		_redraw()
		return
	fn.call()

func _guard(fn:Callable)->Callable:
	# 备货入口直接交给手工台或厨房，独立显示时也不依赖摊位菜单的寿命。
	return _dispatch.bind(_revision,fn) if fn.get_object()==self else fn

func _button(parent:Control,words:String,fn:Callable,primary:=false)->Button:
	var b:Button=_ui.button(parent,words,_guard(fn),primary)
	Folio.dress(b,primary,_ui.phone,17)
	b.mouse_filter=Control.MOUSE_FILTER_PASS
	return b

func _redraw(top:=true)->void:
	var scroll:=_ui.content.get_parent() as ScrollContainer
	if top and scroll:scroll.scroll_vertical=0
	_ui.rebuild()

func _pick(field:String,value:Variant)->void:
	set(field,value)
	_feedback=""
	_redraw(false)

func _link(label:String,fn:Callable,parent:Control=null)->Button:
	return Paper.link(_ui,_ui.content if parent==null else parent,label,_guard(fn))

func _fold(which:String)->void:
	_panel="" if _panel==which else which
	_feedback=""
	_redraw()

func _steps(step:int)->void:
	Paper.gap(_ui,4)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	_ui.content.add_child(row)
	for i in 3:
		var active:=i==step
		var l:Label=_ui.label(row,["01   开摊","02   摆货","03   接客"][i],24 if _ui.phone else 18,Folio.PINE if active else "8b7763")
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		l.add_theme_font_override("font",Folio.Marker if active else Folio.RoundFace)
		var style:=Folio.box("00000000",Folio.PINE if active else "e6d9bf",0,3,7)
		style.set_border_width_all(0)
		style.border_width_bottom=3 if active else 1
		l.add_theme_stylebox_override("normal",style)
	Paper.gap(_ui,7)

func _options(field:String,options:Array)->void:
	var row:=_row()
	for i in options.size():
		_button(row,options[i],_pick.bind(field,i),get(field)==i)

func _edit(enabled:bool)->void:
	_panel=""
	_sheet=0
	_key=""
	_feedback=""
	_editor=enabled
	_redraw()

func _select(item:Dictionary)->void:
	_panel=""
	_editor=true
	_key=item.key
	var quote:=Market.find_row(_m.shelf,_key)
	price=quote.get("price",item.suggested)
	_feedback=""
	_redraw()

func _travel(i:int)->void:
	var queued:bool=_sim.has_route(_sim.team(_sim.selected))
	if not _m.travel(_sim,i):
		_feedback=_sim.message
		_redraw()
		return
	_ui.show_page("")
	_sim.say(("已排在本队待办末尾。" if queued else "")+
		("到了摊前，点「周末集市」就能继续早餐铺。" if _m.breakfast.active else "到了摊前，点「周末集市」就能布摊。"))

func _look()->void:
	var here:=Market.spot(_sim)
	if here<0:return
	_ui.show_page("")
	if _ui.game.north.active=="":
		_ui.game.north.toggle(_sim,_ui.game.north.STALLS[here])
	_ui.game._update_view()

func _state()->Array:
	return [Market.date(_sim),Market.daytime(_sim),Market.spot(_sim),_sim.selected,_m.revision,_m.assisting(_sim),
		Market.Breakfast.window(_m,_sim),_m.breakfast.active,_m.breakfast.stage,_m.breakfast.turn]

func _refresh()->void:
	if not is_instance_valid(_ui) or _ui.page!="周末集市":return
	if _ui.game.sim.days.market!=_m or _shown!=_state():
		_feedback=""
		_redraw()

func _release_clock()->void:
	if not is_instance_valid(_clock):
		_clock=null
		return
	if not _clock.is_queued_for_deletion():
		_clock.stop()
		if _clock.timeout.is_connected(_refresh):_clock.timeout.disconnect(_refresh)
		_clock.queue_free()
	_clock=null

func _mount_clock(ui)->void:
	# 退出场景时触屏布局也会重建页面；内容已离树就不挂时钟，避免启动未入树的 Timer。
	if not is_instance_valid(ui.content) or not ui.content.is_inside_tree():return
	var clock:=Timer.new()
	clock.name="MarketRefreshClock"
	clock.wait_time=.4
	clock.timeout.connect(_refresh)
	ui.content.add_child(clock)
	_clock=clock
	if clock.is_inside_tree():clock.start()

func _do(action:String,arg:Variant=null)->void:
	# 读档换了生活对象后，旧按钮不再改账。
	if _ui.game.sim.days.market!=_m:
		_redraw()
		return
	var ok:=false
	match action:
		"开摊":
			ok=_m.open_stall(_sim,arg,palette,board,mate,role)
			if ok:_editor=true
		"上架":
			ok=_m.list_good(_sim,_key,price)
			if ok:
				_editor=false
				_key=""
		"撤下":ok=_m.unlist(_sim,arg)
		"招呼":ok=_m.greet(_sim)
		"打包":ok=_m.pack(_sim,arg)
		"放回":ok=_m.unpack(_sim)
		"结账":ok=_m.checkout(_sim,arg)
		"道别":ok=_m.pass_guest(_sim)
		"早餐开张":
			ok=_m.breakfast.open(_m,_sim,int(arg),breakfast_mate,breakfast_dish)
			if ok:_editor=false
		"早餐招呼":ok=_m.breakfast.greet(_m,_sim)
		"早餐摆盘":ok=_m.breakfast.plate(_m,_sim)
		"早餐结账":ok=_m.breakfast.checkout(_m,_sim,int(arg))
		"早餐拒单":ok=_m.breakfast.reject(_m,_sim)
		"早餐收摊":
			ok=_m.breakfast.close(_m,_sim)
			if ok:
				breakfast_dish=""
				breakfast_mate=-1
		"收摊":
			ok=_m.breakfast.close(_m,_sim) if _m.breakfast.active else _m.close(_sim)
			if ok:
				breakfast_dish=""
				breakfast_mate=-1
			_editor=false
			_key=""
	_panel=""
	_sheet=0
	_feedback=(_m.message if action in ["收摊","结账","道别","早餐开张","早餐招呼","早餐摆盘","早餐结账","早餐拒单","早餐收摊"] else "") if ok else _m.error
	_redraw()

func page(ui)->void:
	_revision+=1
	_release_clock()
	_ui=ui
	_sim=ui.game.sim
	_m=_sim.days.market
	if _book_id!=_m.get_instance_id():
		_book_id=_m.get_instance_id()
		_panel=""
		_sheet=0
		_key=""
		_editor=false
		mate=-1
		breakfast_dish=""
		breakfast_mate=-1
		_feedback=""
	_m.update(_sim,0.)
	_shown=_state()
	var here:=Market.spot(_sim)
	# 仅在本页挂时钟。到点收摊、队友离开、行程抵达都要刷新当前按钮。
	_mount_clock(ui)
	var day:="%d 月 %d 日   周%s"%[_sim.month,_sim.date,WEEK[Market.weekday(_sim)]]
	if _m.breakfast.active:
		if _feedback!="":_text(_feedback,false,Folio.PINE if _feedback==_m.message else Folio.RED)
		_breakfast_counter()
		Paper.gap(ui,13)
		_link("回到生活",ui.show_page.bind("生活"))
		return
	var live:=_m.cart>=0
	if not live:
		_editor=false
		_key=""
		if _m.day!=Market.date(_sim) and _panel=="管理":_panel=""
		if _panel not in ["布置","搭档","摊位","管理","熟客","早餐"] \
				or (_panel=="早餐" and (here<0 or not Market.Breakfast.window(_m,_sim))):_panel=""
	elif _m.ticket!="" or _m.turn>=Market.CAP:
		_editor=false
		_key=""
	_steps(0 if not live else (1 if _editor else 2))
	if _feedback!="":_text(_feedback,false,Folio.PINE if _feedback==_m.message else Folio.RED)
	if _panel=="管理":
		_manage(day,here)
		return
	if not live and _panel=="熟客" and not _m.regulars.is_empty():
		_regulars()
		return
	if not live:
		_prepare(here,day)
	elif _m.turn>=Market.CAP:
		Paper.new().note(ui,"摊车","今日小结","客人都逛完啦",_summary())
		_button(ui.content,"收摊    ·    余货原地保留",_do.bind("收摊"),true)
	elif _sim.selected!=_m.owner:
		_text("这摊由 "+_sim.HEROES[_m.owner]+" 照看。换回摊主就能继续。")
	elif here!=_m.cart:
		_text("离开时摊位暂停。没人会在你不在时扣钱或取货。")
		_button(ui.content,"回到 %d 号摊"%(_m.cart+1),_travel.bind(_m.cart),true)
	elif _editor:_price_list()
	else:_counter()
	Paper.gap(ui,13)
	if live:
		var row:=_row()
		_link("账本与收摊",_fold.bind("管理"),row)
		_link("回到生活",ui.show_page.bind("生活"),row)
	elif _panel=="":
		var row:=_row()
		if here>=0:_link("看原摊车近景",_look,row)
		if _m.day==Market.date(_sim):_link("今日账本",_fold.bind("管理"),row)
		_link("回到生活",ui.show_page.bind("生活"),row)

func _summary()->String:
	return "接待 %d/%d 组  卖出 %d 份  收入 %d 枚萝卜币"%[_m.turn,Market.CAP,_m.sold,_m.revenue]

func _manage(day:String,here:int)->void:
	Paper.new().note(_ui,"摊车",day,"萝卜币 %d 枚"%_sim.bag.money,_summary())
	if _m.cart>=0:
		_text("%d 号摊    %s    ·    %s"%[_m.cart+1,Market.SIGNS[_m.sign_id],Market.CLOTH[_m.cloth]],true)
		_text("收摊不扣货。未完成的订单会取消，重新开摊沿用今天的客流。")
		_button(_ui.content,"收摊    ·    余货原地保留",_do.bind("收摊"))
	if here>=0:_link("看原摊车近景",_look)
	_link("返回摊位",_fold.bind("管理"))

func _stock_tip()->void:
	var book:Craft=_sim.days.craft
	var work:=book.for_market(_sim.selected)
	if not _sim.days.purse.unlocked or (work<0 and not book.can_make()):
		_text("还没备货。可以做份家常菜，或带上收好的蔬果。")
		_link("看看家庭厨房",_ui.show_page.bind("家庭厨房"))
		return
	var caption:="去手工台画张明信片"
	if work>=0:
		_text("还没备货。作品册里有「"+book.label(work)+"」，想带它去摆摊吗？")
		caption="从作品册挑一件"
	else:
		if book.draft!=Craft.blank():caption="接着做手上的作品"
		_text("还没备货。画一笔或盖个章，完成后选「交给周末集市」就能摆摊。")
	_button(_ui.content,caption,_ui.craft_menu.prepare_for_market.bind(_ui),true)

func _prepare(here:int,day:String)->void:
	if (not _m.available(_sim) or not Market.daytime(_sim)) and here>=0 and Market.Breakfast.window(_m,_sim):
		if _panel=="早餐":
			_breakfast_setup(here,day)
			return
		Paper.new().note(_ui,"摊车",day+"   /   %d 号摊"%(here+1),"北口西段","普通集市今天的六组客人逛完了，上午档仍可一起开早餐铺。")
		_text("两只一起开早餐铺      周末 09:00 – 12:00，只卖一道现成早餐，最多两单。")
		_button(_ui.content,"两只一起开早餐铺",_fold.bind("早餐"),true)
		_regulars()
		return
	if not _m.available(_sim) or not Market.daytime(_sim):
		_panel=""
		Paper.new().note(_ui,"摊车",day,"北口西段","周六、周日   09:00 – 17:00")
		var next:=_m.next_session(_sim)
		if not _m.available(_sim):_text("今天的六组客人都逛完了。")
		elif Market.weekday(_sim) in [0,6] and _sim.minutes>=Market.HOURS[1]*60:
			_text("今天已收摊，没卖出的货还在原处。")
		if next>0:
			_text("下次摆摊  ·  %d 月 %d 日 09:00。先准备料理、蔬果或手作吧。原摊车照常点单。"%[next/100%100,next%100])
			_link("去家庭厨房备货",_ui.show_page.bind("家庭厨房"))
		_regulars()
		return
	if here<0:
		var index:=Market.suggested(_sim)
		var stock:=_m.goods(_sim)
		Paper.new().note(_ui,"摊车",day+"   /   北口西段","今天去 %d 号摊吧"%(index+1),"周末 09:00 – 17:00，四辆摊车共用六组客流。")
		if stock.is_empty():
			_stock_tip()
		else:
			var top:Dictionary=stock[0]
			var more:=" 等 %d 样可摆摊"%stock.size() if stock.size()>1 else "    ·    可以摆摊了"
			_text("%s × %d"%[top.label,top.remaining]+more,false,Folio.PINE)
		_button(_ui.content,"去 %d 号摊    ·    %s前"%[index+1,Market.Catalog.CART_NAMES[index]],_travel.bind(index),not stock.is_empty())
		_link("收起其他摊位" if _panel=="摊位" else "选其他摊位",_fold.bind("摊位"))
		if _panel=="摊位":
			for i in 4:
				if i!=index:_button(_ui.content,"去 %d 号摊    ·    %s前"%[i+1,Market.Catalog.CART_NAMES[i]],_travel.bind(i))
		else:_regulars()
		return
	if mate>=0 and (mate==_sim.selected or not _sim.nearby(_sim.selected,mate) or _sim.people[mate].busy!=""):mate=-1
	if _panel=="早餐":
		_breakfast_setup(here,day)
		return
	if _panel=="布置":
		_text("挑一块摊布",true,Folio.PINE)
		_options("palette",Market.CLOTH)
		Paper.gap(_ui)
		_text("挂哪块招牌？",true,Folio.PINE)
		_options("board",Market.SIGNS)
		Paper.gap(_ui)
		_button(_ui.content,"选好了，回摊前",_fold.bind("布置"),true)
		return
	if _panel=="搭档":
		_text("今天谁来搭把手？",true,Folio.PINE)
		var row:=_row()
		_button(row,"自己来",_pick.bind("mate",-1),mate==-1)
		for i in 5:
			if i!=_sim.selected and _sim.nearby(_sim.selected,i) and _sim.people[i].busy=="":
				_button(row,_sim.HEROES[i],_pick.bind("mate",i),mate==i)
		if mate>=0:
			Paper.gap(_ui)
			_options("role",Market.JOBS)
			_text("搭档包得漂亮，客人愿多付 1 枚萝卜币，最高不超过限价。" if role==0 else "搭档帮忙数萝卜币，核对后就能收款。")
		else:_text("在身边、有空的伙伴可以一起摆摊。")
		if Market.Breakfast.window(_m,_sim):
			Paper.gap(_ui)
			_button(_ui.content,"两只一起开早餐铺",_fold.bind("早餐"),true)
			_text("周末 09:00 – 12:00，用厨房里的一道现成早餐接两单，摊主亲自找零。")
		_button(_ui.content,"分工好了，回摊前",_fold.bind("搭档"),true)
		return
	_panel=""
	var who:String="自己来" if mate<0 else _sim.HEROES[mate]+Market.JOBS[role]
	Paper.new().note(_ui,"摊车",day+"   /   %d 号摊"%(here+1),Market.SIGNS[board],Market.CLOTH[palette]+"   ·   "+who)
	var count:=_m.goods(_sim).size()
	if count==0:
		_stock_tip()
	else:
		_text("营业到 17:00，不收摊位费。最多同时摆三样货。")
		Paper.gap(_ui)
		_button(_ui.content,"开摊    ·    有 %d 样货可挑"%count,_do.bind("开摊",here),true)
	var settings:=_row()
	_link("更换摊布与招牌",_fold.bind("布置"),settings)
	_link("选择搭档、分工或早餐铺" if Market.Breakfast.window(_m,_sim) else "选择搭档与分工",_fold.bind("搭档"),settings)
	_regulars()

func _breakfast_setup(here:int,day:String)->void:
	var book=_m.breakfast
	var mates:Array=book.partners(_m,_sim)
	if breakfast_mate not in mates:
		breakfast_mate=-1
	var dishes:Array=book.dishes(_m,_sim)
	var picked:Dictionary=Market.find_row(dishes,breakfast_dish)
	if picked.is_empty():
		breakfast_dish=""
	Paper.new().note(_ui,"摊车",day+"   /   %d 号摊"%(here+1),"两只一起开早餐铺","周末 09:00 – 12:00 · 最多两单 · 余货留在原处")
	_text("两人轮流招呼和摆盘。摊主亲自找零，错数、离开或收摊都不扣货。")
	if book.finished_today(_m,_sim):
		_text("今天的早餐铺已经接待完两位客人啦，明天上午再来吧。",false,Folio.PINE)
		_link("返回摊位准备",_fold.bind("搭档"))
		return
	Paper.gap(_ui)
	_text("今天只卖哪道早餐？",true,Folio.PINE)
	if dishes.is_empty():
		_text("厨房还没有可卖的现成菜。先做好一份再来。")
		_link("去家庭厨房备货",_ui.show_page.bind("家庭厨房"))
	else:
		var stock_row:=_row()
		for item in dishes:
			var title:String="#%d   %s   ×%d   %d枚"%[item.id+1,item.label,item.remaining,item.suggested]
			_button(stock_row,title,_pick.bind("breakfast_dish",item.key),breakfast_dish==item.key)
		if not picked.is_empty():
			_text("已选：%s，售价 %d 枚。"%[picked.label,picked.suggested],false,Folio.PINE)
	Paper.gap(_ui)
	_text("今天和谁一起守摊？",true,Folio.PINE)
	if mates.is_empty():
		_text("身边没有空闲伙伴。换一位或等伙伴回来。",false,Folio.RED)
	else:
		var mate_row:=_row()
		for who in mates:
			_button(mate_row,_sim.HEROES[who],_pick.bind("breakfast_mate",who),breakfast_mate==who)
	Paper.gap(_ui)
	var ready_now:=not picked.is_empty() and breakfast_mate in mates
	_button(_ui.content,"开张 · 两人一起卖这道",_do.bind("早餐开张",here),true).disabled=not ready_now
	_link("返回摊位准备",_fold.bind("搭档"))

func _breakfast_counter()->void:
	var book=_m.breakfast
	var dish:Dictionary=book.dish_row(_m,_sim)
	var remaining:=int(dish.get("remaining",0))
	var tag:="%d 号摊 · 第 %d/%d 单"%[book.cart+1,mini(book.turn+1,Market.Breakfast.MAX_ORDERS),Market.Breakfast.MAX_ORDERS]
	Paper.new().note(_ui,"早餐铺",tag,book.dish_label,"售价 %d 枚 · 料理台余 %d 份"%[book.dish_price,remaining])
	if book.turn>=Market.Breakfast.MAX_ORDERS:
		_text("今天的两位客人都接待完啦。",true,Folio.PINE)
		_text("卖出 %d 份，收入 %d 枚萝卜币。未卖出的早餐留在原处。"%[book.sold,book.revenue])
		_button(_ui.content,"收摊 · 余货原地保留",_do.bind("早餐收摊"),true)
		return
	var guest:Dictionary=book.customer(_m)
	var owner_name:String=_sim.HEROES[book.owner]
	var helper_name:String=_sim.HEROES[book.helper]
	if _sim.selected!=book.owner:
		_text("早餐铺由 %s 和 %s 一起照看。换回 %s 再继续。"%[owner_name,helper_name,owner_name],false,Folio.RED)
		_button(_ui.content,"提前收摊 · 余货原地保留",_do.bind("早餐收摊"),true)
		return
	if Market.spot(_sim)!=book.cart:
		_text("离开时早餐铺暂停。没人会在你不在时扣钱或取货。")
		_button(_ui.content,"回到 %d 号摊"%(book.cart+1),_travel.bind(book.cart),true)
		Paper.gap(_ui)
		_link("提前收摊 · 余货原地保留",_do.bind("早餐收摊"))
		return
	if not book.ready(_m,_sim):
		_text("搭档暂时不在摊前，先等对方回来。",false,Folio.RED)
		_button(_ui.content,"提前收摊 · 余货原地保留",_do.bind("早餐收摊"),true)
		return
	var greeter_name:String=_sim.HEROES[book.greeter()]
	var plater_name:String=_sim.HEROES[book.plater()]
	if book.stage==0:
		_text("%s 来到早餐铺前。%s 先招呼，%s 接着摆盘；下一单两人轮换。"%[guest.guest,greeter_name,plater_name],false,Folio.PINE)
		if dish.is_empty():
			_text("这道早餐已经售罄或库存变了，先收摊核对吧。",false,Folio.RED)
		_button(_ui.content,"招呼 "+guest.guest,_do.bind("早餐招呼"),true).disabled=dish.is_empty()
	elif book.stage==1:
		_text("%s 已经招呼 %s，轮到 %s 摆盘。"%[greeter_name,guest.guest,plater_name],false,Folio.PINE)
		if dish.is_empty():
			_text("这道早餐已经售罄或库存变了，先收摊核对吧。",false,Folio.RED)
		_button(_ui.content,"%s摆盘 · 装好这一份"%plater_name,_do.bind("早餐摆盘"),true).disabled=dish.is_empty()
	else:
		var due:=book.change_due()
		Paper.new().note(_ui,"找零",guest.guest+" 的早餐",book.dish_label,
			"售价 %d 枚    收到 %d 枚"%[book.dish_price,book.dish_price+due])
		_text("%s 和 %s 一起装好了盘，%s 亲自数清找零再成交。"%[owner_name,helper_name,owner_name],true,Folio.PINE)
		var amounts:Array=[due,(due+3)%10,(due+7)%10]
		amounts.sort()
		var pay_row:=_row()
		for value in amounts:
			_button(pay_row,"找 %d 枚"%value,_do.bind("早餐结账",value))
	Paper.gap(_ui)
	_link("这次不卖，送客",_do.bind("早餐拒单"))
	_link("提前收摊 · 余货原地保留",_do.bind("早餐收摊"))

func _price_list()->void:
	var stock:=_m.goods(_sim)
	var item:=Market.find_row(stock,_key)
	if not item.is_empty():
		Paper.new().note(_ui,"纸包","标价（萝卜币）  /  库存 %d"%item.remaining,item.label,"建议 %d 枚    最高 %d 枚"%[item.suggested,item.cap])
		if item.source=="g":_text("依次从摊主随身包、公共包、冰箱取用，也包括买来备餐的蔬果和茶叶。")
		if _m.greeted:_text(_m.customer().guest+" 最多愿付 %d 枚"%_m.budget(item,_sim),false,Folio.PINE)
		Paper.gap(_ui)
		var row:=_row()
		for delta in ([-5,-1,1,5] if item.cap>5 else [-1,1]):
			var next:=clampi(price+delta,1,item.cap)
			_button(row,("+" if delta>0 else "")+str(delta),_pick.bind("price",next)).disabled=price==next
		_link("建议价",_pick.bind("price",item.suggested),row)
		_button(_ui.content,"挂价签    %d 枚 / %s"%[price,"只" if item.whole else "份"],_do.bind("上架"),true)
		_link("返回挑货",_edit.bind(true))
		return
	_text("挑一样货来标价    ·    已摆 %d / 3 样"%_m.shelf.size(),true,Folio.PINE)
	_text("挂萝卜币价签不扣货，确认找零才交货。")
	for offer in _m.shelf:
		var row:=_row()
		var current:=Market.find_row(stock,offer.key)
		var title:String=offer.label if offer.label.length()<=11 else offer.label.left(10)+"…"
		if not current.is_empty():_button(row,title+" %d枚 改价"%offer.price,_select.bind(current))
		else:_text(title+" 库存变化")
		_link("撤下 "+title if current.is_empty() else "撤下",_do.bind("撤下",offer.key),row)
	var free:=stock.filter(func(g):return Market.find_row(_m.shelf,g.key).is_empty())
	if _m.shelf.size()<Market.LIMIT:
		_sheet=clampi(_sheet,0,maxi(0,ceili(free.size()/4.)-1))
		for goods in free.slice(_sheet*4,_sheet*4+4):
			var shown:String=goods.label
			if shown.length()>13:shown=shown.left(8)+"…"+shown.right(4) if goods.kind=="蛋糕" else shown.left(12)+"…"
			if goods.source!="g":shown+="  #%d"%(goods.id+1)
			var b:=_button(_ui.content,"%s    ×%d"%[shown,goods.remaining],_select.bind(goods))
			var plan:Dictionary=_sim.days.kitchen.entries[goods.id].plan if goods.source=="k" else {}
			Paper.stock_line(b,_ui.phone,goods.label if goods.source=="g" else "",plan,goods.kind=="蛋糕" and not goods.whole)
		if free.size()>4:
			var nav:=_row()
			if _sheet>0:_link("上一页",_pick.bind("_sheet",_sheet-1),nav)
			if (_sheet+1)*4<free.size():_link("下一页",_pick.bind("_sheet",_sheet+1),nav)
	if stock.is_empty():_text("暂时没有可售的货。")
	_link("回摊前接客",_edit.bind(false))

func _regulars()->void:
	if _m.regulars.is_empty():return
	Paper.gap(_ui)
	if _panel!="熟客":
		_link("熟客上次买了什么",_fold.bind("熟客"))
		return
	_link("收起熟客簿",_fold.bind("熟客"))
	_text("再买到喜欢的东西，熟客会送来自己家的食谱。",false,Folio.PINE)
	for guest in Market.GUESTS:
		if not _m.regulars.has(guest):continue
		var suffix:String="   ·   送过「"+Market.CARDS[guest][0]+"」" if _m.recipe_cards.has(guest) else ""
		_text(guest+"   "+_m.regulars[guest]+suffix)

func _counter()->void:
	var guest:=_m.customer()
	var tag:="%d 号摊 · 第 %d/%d 组 · 萝卜币结账"%[_m.cart+1,_m.turn+1,Market.CAP]
	if _m.ticket!="":
		var parcel:=Market.find_row(_m.shelf,_m.ticket)
		var due:=_m.change_due()
		Paper.new().note(_ui,"纸包",guest.guest+" 的订单",parcel.label,"售价 %d 枚    收到 %d 枚"%[parcel.price,parcel.price+due])
		_text("找给客人几枚萝卜币？选对后成交。",true,Folio.PINE)
		var row:=_row()
		if _m.assisting(_sim) and _m.job==1:
			_button(row,"请 "+_sim.HEROES[_m.helper]+" 找 %d 枚并成交"%due,_do.bind("结账",due),true)
		else:
			var amounts:=[due,(due+3)%10,(due+7)%10]
			amounts.sort()
			for value in amounts:_button(row,"找 %d 枚"%value,_do.bind("结账",value))
		_link("先放回，重新选",_do.bind("放回"))
		return
	if not _m.greeted:
		var next:=_m.customer(1)
		Paper.new().note(_ui,"摊车",tag,guest.guest+" 在等你","下一位是"+next.guest+"。" if not next.is_empty() else "这是今天最后一组客人。")
		if _m.shelf.is_empty():
			_button(_ui.content,"挑货与改价    ·    货架空了",_edit.bind(true),true)
			return
		for offer in _m.shelf:_text(offer.label+"    %d 枚"%offer.price)
		Paper.gap(_ui)
		_button(_ui.content,"招呼 "+guest.guest,_do.bind("招呼"),true)
		_link("挑货与改价",_edit.bind(true))
		return
	Paper.new().note(_ui,"顾客",tag,guest.guest,"“"+guest.wish+"”")
	if guest.favorite!="":
		_text("熟客还惦记着"+guest.favorite+"。"+("这次带来了自家的食谱。" if not _m.recipe_cards.has(guest.guest) else ""))
	Paper.gap(_ui)
	var stock:=_m.goods(_sim)
	var primary:=false
	for offer in _m.shelf:
		var item:=Market.find_row(stock,offer.key)
		if item.is_empty() or item.label!=offer.label:
			_text(offer.label+" 库存变化，请到摆货页撤下。",false,Folio.RED)
			continue
		var budget:=_m.budget(item,_sim)
		var action:String="请 "+_sim.HEROES[_m.helper]+" 打包" if _m.assisting(_sim) and _m.job==0 else "打包一份"
		_text("%s   %d 枚   ·   余 %d"%[offer.label,offer.price,item.remaining],true)
		if _m.familiar(_sim,guest.guest,item):
			_text("这是"+guest.guest+"教的「"+Market.CARDS[guest.guest][0]+"」。",false,Folio.PINE)
		if offer.price<=budget:
			_button(_ui.content,action+"    ·    最多付 %d 枚"%budget,_do.bind("打包",offer.key),not primary)
			primary=true
		else:_link("最多愿付 %d 枚    ·    去改价"%budget,_select.bind(item))
	var tools:=_row()
	_link("挑货与改价",_edit.bind(true),tools)
	_link("这次不买，送客",_do.bind("道别"),tools)
