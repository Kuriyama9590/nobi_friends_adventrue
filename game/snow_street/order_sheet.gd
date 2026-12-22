extends RefCounted
## 点单页只持有未结算选择。换店、换人或离开页面即清空。
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Art=preload("res://snow_street/menu_art.gd")
const Meal=preload("res://snow_street/shared_meal.gd")
var cart:={}
var owner:=[]
var group:=""
var dine_after_order:=false
var footer:=HBoxContainer.new()
var filters:=HBoxContainer.new()
var total:Button
var checkout:Button
var ink:=""

func attach(box:VBoxContainer,scroll:ScrollContainer)->void:
	box.add_child(filters)
	box.move_child(filters,scroll.get_index())
	box.add_child(footer)
	footer.custom_minimum_size.y=52
	filters.add_theme_constant_override("separation",10)
	footer.add_theme_constant_override("separation",8)

func reset()->void:
	owner.clear()
	cart.clear()
	dine_after_order=false
	group=""

func clear_children(parent:Node)->void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func key(ui)->Array:
	var a:Dictionary=ui.sim.actor()
	return [ui.sim.selected,a.zone,ui.local_counter(),ui.shop]

func current(ui)->bool:
	return ui.page=="采买" and ui.shop!="" and ui.local_counter()==ui.shop and key(ui)==owner

func choose(ui,name:String)->void:
	if not current(ui):return
	group=name
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func money()->int:
	if owner.size()<=3:return 0
	var cost:=0
	var store:String=str(owner[3])
	for item in cart:
		var price:=Catalog.price(store,str(item))
		if price<0:return 999999999
		cost+=price*int(cart[item])
	return cost

func count()->int:
	var n:=0
	for item in cart:n+=int(cart[item])
	return n

func change(ui,item:String,by:int)->void:
	if not current(ui):return
	if not Catalog.sells(ui.shop,item):return
	var price:=Catalog.price(ui.shop,item)
	if by>0:
		if not ui.sim.open(ui.shop) or count()>=24 or money()+price>ui.sim.bag.money:return
	elif by>=0:return
	var qty:=int(cart.get(item,0))+by
	if qty>0:cart[item]=qty
	else:cart.erase(item)
	if cart.is_empty():
		dine_after_order=false
		if group=="已选":group=""
	ui.rebuild()

func submit(ui)->void:
	if not can_pay(ui):return
	var sit_down:bool=dine_after_order and ui.game.art.table_zone!=ui.sim.actor().zone
	var order:=cart.duplicate()
	var store:String=ui.shop
	reset()
	for item in order:
		for index in order[item]:ui.purchase(item,store,true)
	ui.show_page("")
	if sit_down:ui.game.shop_sit()

func table(ui)->void:
	if not current(ui):return
	if cart.is_empty():
		ui.game.shop_sit()
		return
	dine_after_order=not dine_after_order
	ui.rebuild()

func can_pay(ui)->bool:
	if not current(ui):return false
	if cart.is_empty() or not ui.sim.open(ui.shop) or money()>ui.sim.bag.money:return false
	if ui.sim.actor().zone!=0 and ui.sim.actor().tasks.size()+count()+int(dine_after_order)>24:return false
	for item in cart:
		if not Catalog.sells(ui.shop,item):return false
	return true

func chip(ui,parent:Node,text:String,action:Callable,on:bool,size:=15)->Button:
	var b:Button=ui.button(parent,text,action,on,size)
	var flat:StyleBoxFlat=ui.style(ink if on else "00000000",8)
	var inactive:StyleBoxFlat=ui.style("eae2d4",8)
	b.add_theme_color_override("font_disabled_color",Color("77695b"))
	b.add_theme_stylebox_override("disabled",inactive)
	flat.border_width_bottom=0 if on else 1
	b.add_theme_stylebox_override("normal",flat)
	return b

func product(ui,item:String,price:int)->void:
	var qty:=int(cart.get(item,0))
	var line:HBoxContainer=ui.bar(ui.content)
	line.add_theme_constant_override("separation",12)
	line.custom_minimum_size.y=124 if ui.phone else 84
	var pic:=TextureRect.new()
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture=Art.image(item)
	pic.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.custom_minimum_size=Vector2(120,120) if ui.phone else Vector2(83,83)
	pic.modulate=Color("fff9ec")
	line.add_child(pic)
	var copy:=VBoxContainer.new()
	copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	copy.alignment=BoxContainer.ALIGNMENT_CENTER
	line.add_child(copy)
	var name:Label=ui.label(copy,item,29 if ui.phone else 18,"362922")
	name.add_theme_font_override("font",ui.bold)
	var owned:int=ui.sim.bag.items(ui.sim.selected).get(item,0)
	var desc:="¥ %d"%price
	if owned>0:desc+="    已有 %d"%owned
	if price+money()>ui.sim.bag.money:desc+="    余额不足"
	ui.label(copy,desc,24 if ui.phone else 16,ink)
	var actions:HBoxContainer=ui.bar(line)
	actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	actions.size_flags_horizontal=Control.SIZE_SHRINK_END
	if qty>0:
		var remove:=chip(ui,actions,"−",change.bind(ui,item,-1),false,20)
		if ui.phone:remove.custom_minimum_size=Vector2(84,84)
		remove.tooltip_text="减少一份"+item
		ui.label(actions,str(qty),17).vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var add:=chip(ui,actions,"＋",change.bind(ui,item,1),true,19)
	add.custom_minimum_size=Vector2(84,84) if ui.phone else Vector2(38,38)
	add.tooltip_text="加入购物车  "+item+"    ¥ %d"%price
	add.set_meta("product",item)
	add.set_meta("price",price)
	var valid:=current(ui)
	add.disabled=not valid or not ui.sim.open(ui.shop) or price+money()>ui.sim.bag.money or count()>=24
	var pill:=ui.style(ink,6) as StyleBoxFlat
	pill.set_corner_radius_all(42 if ui.phone else 20)
	pill.border_width_bottom=0
	add.add_theme_stylebox_override("normal",pill)

func build(ui)->void:
	clear_children(footer)
	clear_children(filters)
	var local:String=ui.local_counter()
	var sim=ui.sim
	if local=="":
		reset()
		return
	ui.shop=local
	if owner!=key(ui):
		reset()
		owner=key(ui)
	var shop:String=ui.shop
	var inside:bool=sim.actor().zone>=sim.Plan.Shops.FIRST
	var art=ui.game.art
	var seated:bool=art.diners.get(sim.selected,-1.)>=0.
	ink=Art.accent(shop)
	ui.dress_page(ink)
	ui.badge.text=shop+"  /  "+sim.HEROES[sim.selected]
	var service:String=("堂食" if seated else ("柜台取货" if inside else "外带"))
	var hours:=Catalog.hours(shop)
	var opened:bool=sim.open(shop)
	if dine_after_order:service="取餐后入座"
	var status:=service+"    /    %02d:00 — %02d:00    ·    %s    ·    余额 ¥ %d"%[hours[0],hours[1],"营业中" if opened else "已打烊",sim.bag.money]
	ui.label(ui.content,status,14,"745f51")
	var stock:=Catalog.items(shop)
	var groups:={}
	if shop in ["灯下大排档","松风茶屋","鹿角奶茶","半刻咖啡","青岚茶行","月兔堂","麦穗巷","栗香记"]:
		groups["招牌现做"]=[]
	for item in stock:
		var title:="店内精选"
		if shop in Catalog.CART_NAMES:title="夜市现做"
		elif shop==Catalog.VENDING_NAME:title="自助取饮"
		elif shop in ["灯下大排档","松风茶屋","鹿角奶茶","半刻咖啡","青岚茶行","月兔堂","麦穗巷","栗香记"]:
			title="食材饮品" if sim.Pantry.PRICES.has(item) else "招牌现做"
		elif shop in ["雪灯便利店","便利店","商店街"]:
			title="饮品" if item in ["牛奶","热可可","橘子汽水","茶叶"] else "食品杂货"
		if not groups.has(title):groups[title]=[]
		groups[title].append(item)
	chip(ui,filters,"全部",choose.bind(ui,""),group=="")
	if groups.size()>1:
		for section in groups:chip(ui,filters,section,choose.bind(ui,section),group==section)
	if inside:
		if cart.is_empty():
			chip(ui,filters,"一起起身" if art.table_zone==sim.actor().zone else "去窗边坐一坐",table.bind(ui),false)
		elif art.table_zone!=sim.actor().zone:
			chip(ui,filters,"取餐后入座" if dine_after_order else "堂食",table.bind(ui),dine_after_order)
		if sim.actor().zone==26:chip(ui,filters,"合照",func():ui.show_page("");ui.game.take_photo(),false)
	if seated and group=="":
		ui.header("送到桌边    /    %d 位已入座"%art.diners.size())
		var food:=Meal.available(sim.bag,art.diners.keys())
		if not art.ready_to_share(sim.selected):ui.header("正在享用…" if art.meal.since>=0. else "等大家坐好再开动")
		elif food.is_empty():ui.header("先点份吃的，送到后点「点单 / 分享」。" if ui.phone else "先点份吃的，送到后再按 F 就能一起分享。")
		else:
			for item in food:
				Art.card(ui.button(ui.content,"一起享用    "+item+"   × 1",ui.share.bind(item)),item,ink,84 if ui.phone else 54,true)
	elif group=="":
		ui.label(ui.content,Catalog.intro(shop),14,ink).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if group=="已选":
		ui.header("已选商品    /    点下方合计返回菜单")
		for item in cart:product(ui,item,stock[item])
	else:
		for section in groups:
			if group!="" and group!=section:continue
			if groups.size()>1:ui.header(section)
			for item in groups[section]:product(ui,item,stock[item])
	total=chip(ui,footer,"已选 %d 份    ¥ %d"%[count(),money()] if group!="已选" else "返回菜单    ¥ %d"%money(),choose.bind(ui,"" if group=="已选" else "已选"),false,17)
	total.disabled=cart.is_empty()
	total.add_theme_stylebox_override("disabled",ui.style("353732",10))
	total.add_theme_color_override("font_disabled_color",Color("fff0d4"))
	checkout=chip(ui,footer,"确认下单" if opened else "已打烊",submit.bind(ui),true,18)
	if ui.phone:
		for b in [checkout,total]:
			b.custom_minimum_size.y=86
			b.add_theme_font_size_override("font_size",28)
	checkout.disabled=not can_pay(ui)
	if opened and not cart.is_empty() and checkout.disabled:checkout.text="余额不足" if money()>sim.bag.money else "待办已满"
