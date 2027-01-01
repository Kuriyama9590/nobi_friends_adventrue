extends RefCounted
## 点单页只持有未结算选择。换店、换人或离开页面即清空。
## 视觉层做成逐店手绘账单/小笺：纸面纹样见 counter_paper.gd；规则与文案契约保持原样。
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Art=preload("res://snow_street/menu_art.gd")
const Meal=preload("res://snow_street/shared_meal.gd")
const PaperNote=preload("res://snow_street/counter_paper.gd")
var cart:={}
var owner:=[]
var group:=""
var menu_group:=""
var dine_after_order:=false
var footer:=HBoxContainer.new()
var filters:=HBoxContainer.new()
var total:Button
var checkout:Button
var ink:=""

var paper_art=null
var page_theme:Dictionary={}
var _row_seq:=0
var fx_item:=""
var fx_delta:=0
var fx_fresh:=false
var fx_at:=0
var filter_fx:=false
var seat_fx:=false
var _fx_once_item:=""
var _fx_once_delta:=0


func attach(box:VBoxContainer,scroll:ScrollContainer)->void:
	box.add_child(filters)
	box.move_child(filters,scroll.get_index())
	box.add_child(footer)
	footer.custom_minimum_size.y=52
	filters.add_theme_constant_override("separation",8)
	footer.add_theme_constant_override("separation",8)
	filters.mouse_filter=Control.MOUSE_FILTER_PASS
	footer.mouse_filter=Control.MOUSE_FILTER_PASS


func reset()->void:
	owner.clear()
	cart.clear()
	dine_after_order=false
	group=""
	menu_group=""
	fx_item=""
	fx_delta=0
	fx_fresh=false
	filter_fx=false
	seat_fx=false


func clear_children(parent:Node)->void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func key(ui)->Array:
	var a:Dictionary=ui.sim.actor()
	return [ui.sim.selected,a.zone,ui.local_counter(),ui.shop]


func current(ui)->bool:
	return ui.page=="采买" and ui.shop!="" and ui.local_counter()==ui.shop and key(ui)==owner


func offers_seat(ui)->bool:
	if not current(ui) or not ui.game.can_sit():return false
	if ui.shop!=ui.sim.Plan.Shops.cashier(ui.game.dining_id()):return false
	if cart.is_empty():return true
	for item in cart:
		if Catalog.can_serve(ui.shop,item):return true
	return false


func choose(ui,name:String)->void:
	if not current(ui):return
	filter_fx=group!=name and not ui.motion_off
	select_group(name)
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()


func select_group(name:String)->void:
	# 合计是当前分类的下一层。反复试做并入同一张笺，也只退回原分类。
	if name=="已选" and group!="已选":menu_group=group
	group=name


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
	if absi(by)!=1:return
	var qty:=int(cart.get(item,0))+by
	if qty>0:cart[item]=qty
	else:cart.erase(item)
	if cart.is_empty():
		dine_after_order=false
		if group=="已选":group=menu_group
	elif not offers_seat(ui):dine_after_order=false
	if ui.motion_off:
		fx_fresh=false
		fx_delta=0
	else:
		fx_item=item
		fx_delta=price*by
		fx_fresh=true
		fx_at=Time.get_ticks_msec()
	ui.rebuild()


func submit(ui)->void:
	if not can_pay(ui):return
	var sit_down:bool=dine_after_order and not ui.game.art.diners.has(ui.sim.selected)
	var order:=cart.duplicate()
	var store:String=ui.shop
	reset()
	for item in order:
		for index in order[item]:ui.purchase(item,store,true)
	ui.show_page("")
	if sit_down:ui.game.shop_sit()


func table(ui)->void:
	if not current(ui):return
	if not offers_seat(ui) and not (cart.is_empty() and ui.game.art.diners.has(ui.sim.selected)):return
	if cart.is_empty():
		ui.game.shop_sit()
		return
	dine_after_order=not dine_after_order
	seat_fx=not ui.motion_off
	ui.rebuild()


func can_pay(ui)->bool:
	return payment_issue(ui,cart)==""


## 仅显示文案：营业中与全天店为「营业中」，今日未到开门点为「未开门」，已过打烊点为「已打烊」。
func state_word(sim,shop:String)->String:
	if sim.open(shop):return "营业中"
	var h:=Catalog.hours(shop)
	return "未开门" if h.size()>=2 and sim.minutes<float(h[0])*60. else "已打烊"


func payment_issue(ui,items:Dictionary)->String:
	if not current(ui) or items.is_empty():return "请回到原柜台"
	if not ui.sim.open(ui.shop):return state_word(ui.sim,ui.shop)
	var cost:=0
	var n:=0
	for item in items:
		if not items[item] is int or items[item]<=0 or not Catalog.sells(ui.shop,item):return "商品已变动"
		if items[item]>24:return "最多 24 份"
		n+=int(items[item])
		cost+=Catalog.price(ui.shop,item)*int(items[item])
	if n>24:return "最多 24 份"
	if cost>ui.sim.bag.money:return "萝卜币不足"
	if dine_after_order and not offers_seat(ui):return "座位已变动"
	if ui.sim.actor().zone!=0 and ui.sim.actor().tasks.size()+n+int(dine_after_order)>24:return "待办已满"
	return ""


func with_bundle(bundle:Dictionary)->Dictionary:
	var next:=cart.duplicate()
	for item in bundle:
		if not bundle[item] is int or int(bundle[item])<=0 or int(bundle[item])>24:return {}
		next[item]=int(next.get(item,0))+int(bundle[item])
	return next


func add_bundle(ui,bundle:Dictionary)->bool:
	# 有同款商品的外带页也不能接收离开试做台后遗留的结果。
	if bundle.is_empty() or not workshop_ready(ui):return false
	var ws=ui.game.workshop
	if not ws.valid() or ws.round_data.bundle()!=bundle:return false
	var next:=with_bundle(bundle)
	if not payment_issue(ui,next).is_empty():return false
	var before:=money()
	cart=next
	select_group("已选")
	fx_item=bundle.keys()[-1]
	fx_delta=money()-before
	fx_fresh=not ui.motion_off
	fx_at=Time.get_ticks_msec()
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()
	return true


# ---------------- 纸面样式辅助 ----------------

func _sb(bg:Color,bc:Color,bwl:=0,bwt:=0,bwr:=0,bwb:=0,radius:=2,ml:=10.0,mr:=10.0,mt:=4.0,mb:=4.0)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=bg
	s.border_color=bc
	s.border_width_left=bwl
	s.border_width_top=bwt
	s.border_width_right=bwr
	s.border_width_bottom=bwb
	s.set_corner_radius_all(radius)
	s.content_margin_left=ml
	s.content_margin_right=mr
	s.content_margin_top=mt
	s.content_margin_bottom=mb
	s.anti_aliasing=true
	return s


func _empty_box(ml:=12.0,mr:=12.0,mt:=9.0,mb:=9.0)->StyleBoxEmpty:
	var s:=StyleBoxEmpty.new()
	s.content_margin_left=ml
	s.content_margin_right=mr
	s.content_margin_top=mt
	s.content_margin_bottom=mb
	return s


func _text(ui,parent:Node,txt:String,fs:int,col:Color,heavy:=false,kai:=false)->Label:
	var l:Label=ui.label(parent,txt,fs,col.to_html(false))
	l.add_theme_font_size_override("font_size",fs)
	l.add_theme_font_override("font",ui.bold if heavy else (ui.display_font if kai else ui.regular))
	l.add_theme_color_override("font_color",col)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l


func _anim(target:Node)->Tween:
	if target==null or not is_instance_valid(target) or not target.is_inside_tree():return null
	var tw:Tween=target.create_tween()
	if paper_art!=null and is_instance_valid(paper_art):paper_art.track_tween(tw)
	return tw


func _track(node:Node)->void:
	if paper_art!=null and is_instance_valid(paper_art):paper_art.track_target(node)


func _free_node(n:Node)->void:
	if is_instance_valid(n):n.queue_free()


func workshop_ready(ui)->bool:
	if ui==null or ui.game==null:return false
	var ws=ui.game.get("workshop")
	if ws==null or not is_instance_valid(ws):return false
	if not ws.has_method("available") or not ws.has_method("open"):return false
	var zone:int=ui.sim.actor().zone
	return current(ui) and ui.sim.Plan.Shops.interior(zone) and ui.sim.Plan.Shops.cashier(zone)==ui.shop and ui.sim.open(ui.shop) and ws.available(ui.shop)


func open_workshop(ui)->void:
	if workshop_ready(ui):ui.game.workshop.open(ui.game,ui.shop)


func street_hint(ui)->String:
	var shops=ui.sim.Plan.Shops
	var room:int=shops.nearby(ui.sim.actor().p)
	if not shops.interior(room) or shops.cashier(room)!=ui.shop:return ""
	var door:="收起后点「进店」" if ui.phone else "收起后按 Enter 进店"
	var ws=ui.game.get("workshop")
	if not is_instance_valid(ws) or not ws.available(ui.shop):return door+"，可在柜台点单。"
	var action:="点「点单」" if ui.phone else "按 F"
	return door+"，"+action+"选「亲手试试」"+ws.activity(ui.shop)+"。"


# ---------------- 控件样式 ----------------

func chip(ui,parent:Node,text:String,action:Callable,on:bool,size:=15)->Button:
	var b:Button=ui.button(parent,text,action,on,size)
	b.alignment=HORIZONTAL_ALIGNMENT_CENTER
	b.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size=Vector2(0,58 if ui.phone else 42)
	var accent:Color=page_theme.get("c_accent",Color("8a436c"))
	var ink_c:Color=page_theme.get("c_ink",Color("463630"))
	var soft:Color=page_theme.get("c_soft",Color("6f5d50"))
	var paper:Color=page_theme.get("c_paper",Color("fbf6ec"))
	var ml:=14.0 if ui.phone else 13.0
	var mr:=14.0 if ui.phone else 13.0
	b.add_theme_font_size_override("font_size",24 if ui.phone else maxi(size,18))
	b.add_theme_font_override("font",ui.bold if on else ui.regular)
	var r:=999
	var normal:=_sb(accent if on else Color(paper,0.92), accent.darkened(0.14) if on else Color(accent,0.28), 1, 1, 1, 2, r, ml, mr, 6, 6)
	normal.shadow_color=Color(0.2,0.1,0.04,0.1 if on else 0.04)
	normal.shadow_size=6 if on else 3
	normal.shadow_offset=Vector2(0,2)
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",_sb(accent.lightened(0.1) if on else Color("FFF3E0"), accent, 1, 1, 1, 2, r, ml, mr, 6, 6))
	b.add_theme_stylebox_override("pressed",_sb(accent.darkened(0.1) if on else Color("F1DFC5"), accent, 1, 1, 1, 1, r, ml, mr, 7, 5))
	b.add_theme_stylebox_override("disabled",_sb(Color("EDE6DA"), Color("D8CEBE"), 1, 1, 1, 1, r, ml, mr, 6, 6))
	b.add_theme_color_override("font_color",Color("FFF9F1") if on else ink_c)
	b.add_theme_color_override("font_hover_color",Color("FFF9F1") if on else accent.darkened(0.15))
	b.add_theme_color_override("font_pressed_color",Color("FFF9F1") if on else ink_c)
	b.add_theme_color_override("font_focus_color",ink_c)
	b.add_theme_color_override("font_disabled_color",Color("A39586"))
	return b


func _section_title(ui,text:String)->void:
	var row:HBoxContainer=ui.bar(ui.content)
	row.add_theme_constant_override("separation",8)
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mark=PaperNote.new()
	mark.mode="mark"
	mark.theme_data=page_theme
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size=Vector2(22,22) if ui.phone else Vector2(18,18)
	mark.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var fs:=22 if ui.phone else 15
	_text(ui,row,text,fs,page_theme.get("c_ink",Color("463630")),true,page_theme.get("font","")=="kai")
	var line=PaperNote.new()
	line.mode="line"
	line.theme_data=page_theme
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size=Vector2(36,12)
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(line)


func _step_button(ui,parent:Node,text:String,action:Callable,tooltip:String,dim:Vector2,is_add:bool)->Button:
	var accent:Color=page_theme.get("c_accent",Color("8a436c"))
	var ink_c:Color=page_theme.get("c_ink",Color("463630"))
	var brand:=Color("E88846")
	var b:Button=ui.button(parent,text,action,is_add,26 if ui.phone else 20)
	b.custom_minimum_size=dim
	b.size_flags_horizontal=Control.SIZE_SHRINK_END
	b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	b.pivot_offset=dim*0.5
	b.tooltip_text=tooltip
	b.add_theme_font_override("font",ui.bold)
	b.add_theme_font_size_override("font_size",26 if ui.phone else 21)
	if is_add:
		b.add_theme_stylebox_override("normal",_sb(brand,Color("C96F2E"),1,1,1,3,18,2,2,2,2))
		b.add_theme_stylebox_override("hover",_sb(Color("F39B57"),Color("B85E22"),1,1,1,3,18,2,2,2,2))
		b.add_theme_stylebox_override("pressed",_sb(Color("D57633"),Color("A85018"),1,1,1,1,18,2,2,3,1))
		b.add_theme_stylebox_override("disabled",_sb(Color("ECE3D3"),Color("D8CCB8"),1,1,1,1,18,2,2,2,2))
		for st in ["font_color","font_hover_color","font_pressed_color"]:
			b.add_theme_color_override(st,Color("3A2415"))
		b.add_theme_color_override("font_disabled_color",Color("A2927E"))
	else:
		b.add_theme_stylebox_override("normal",_sb(Color("FFF9F1"),Color(accent,0.55),1,1,1,2,18,2,2,2,2))
		b.add_theme_stylebox_override("hover",_sb(Color("FFF1D2"),accent,1,1,1,2,18,2,2,2,2))
		b.add_theme_stylebox_override("pressed",_sb(Color("E9D8BC"),accent,1,1,1,1,18,2,2,2,2))
		b.add_theme_stylebox_override("disabled",_sb(Color("F2ECE2"),Color("DDD3C3"),1,1,1,1,18,2,2,2,2))
		for state in ["font_color","font_hover_color","font_pressed_color"]:
			b.add_theme_color_override(state,ink_c)
		b.add_theme_color_override("font_disabled_color",Color("9B8E7D"))
	b.add_theme_color_override("font_focus_color",Color("3A2415") if is_add else ink_c)
	return b


func product(ui,item:String,price:int)->void:
	var qty:=int(cart.get(item,0))
	var row_mode:String=page_theme.get("row","card")
	var kind:String=page_theme.get("kind","")
	var is_poster:bool=row_mode=="poster"
	var ink_c:Color=page_theme.get("c_ink",Color("463630"))
	var soft:Color=page_theme.get("c_soft",Color("6f5d50"))
	var accent:Color=page_theme.get("c_accent",Color("8a436c"))
	var paper:Color=page_theme.get("c_paper",Color("fbf6ec"))
	var pmin:=Vector2(14,8) if ui.phone else Vector2(12,6)
	var pmax:=Vector2(12,8) if ui.phone else Vector2(10,6)
	if is_poster:
		pmin=Vector2(16,14) if ui.phone else Vector2(16,10)
		pmax=Vector2(14,14) if ui.phone else Vector2(16,10)
	var card:=PanelContainer.new()
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",_empty_box(pmin.x,pmax.x,pmin.y,pmax.y))
	ui.content.add_child(card)
	var art=PaperNote.new()
	art.mode="row"
	art.theme_data=page_theme
	art.row_kind=row_mode
	art.row_selected=qty>0
	art.row_index=_row_seq
	art.row_accent=accent
	art.row_ink=ink_c
	art.pad_min=pmin
	art.pad_max=pmax
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(art)

	var line:HBoxContainer=ui.bar(card)
	line.add_theme_constant_override("separation",12 if ui.phone else 10)
	line.size_flags_vertical=Control.SIZE_SHRINK_CENTER

	# 账页行号 / 货道号 / 车票编号（纯数字与 ASCII，字体安全）
	if row_mode in ["ledger","receipt","tag"] or kind=="ticket":
		var code:=""
		if kind=="vending":code="A%d"%(_row_seq+1)
		elif kind=="ticket":code="NO.%d"%(_row_seq+1)
		elif row_mode=="ledger":code="%02d"%(_row_seq+1)
		if code!="":
			var tag_l:=_text(ui,line,code,14 if ui.phone else 11,Color(soft,0.95),true)
			tag_l.custom_minimum_size.x=30 if ui.phone else 28
			tag_l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

	var img_dim:=104 if is_poster and ui.phone else (88 if is_poster else (80 if ui.phone else 58))
	var frame:=PanelContainer.new()
	frame.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var fbg:Color=Color("fffdf8") if kind=="photo" else Color(paper).lightened(0.25)
	var fb:=_sb(fbg,Color(accent,0.28),1,1,1,2,14,4,4,4,12 if kind=="photo" else 4)
	frame.add_theme_stylebox_override("panel",fb)
	line.add_child(frame)
	var pic:=TextureRect.new()
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture=Art.image(item)
	pic.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.custom_minimum_size=Vector2(img_dim,img_dim)
	pic.modulate=Color("fff9ec")
	pic.mouse_filter=Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)

	var copy:=VBoxContainer.new()
	copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	copy.alignment=BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation",3)
	copy.mouse_filter=Control.MOUSE_FILTER_PASS
	line.add_child(copy)
	var kai:bool=page_theme.get("font","kai")=="kai"
	var name_fs:=25 if ui.phone else (20 if kai else 19)
	if is_poster:name_fs=28 if ui.phone else 22
	var name_l:=_text(ui,copy,item,name_fs,ink_c,true,kai)
	name_l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var owned:int=ui.sim.bag.items(ui.sim.selected).get(item,0)
	var desc:="%d 枚"%price
	if owned>0:desc+="  已有 %d"%owned
	var poor:bool=price+money()>ui.sim.bag.money
	if poor:desc+="  萝卜币不足"
	var desc_fs:=22 if is_poster and ui.phone else (20 if ui.phone else (17 if is_poster else 16))
	var desc_l:=_text(ui,copy,desc,desc_fs,Color("a83428") if poor and ui.sim.open(ui.shop) else ink_c,is_poster)
	desc_l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

	var actions:HBoxContainer=ui.bar(line)
	actions.alignment=BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation",8 if ui.phone else 6)
	actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	actions.size_flags_horizontal=Control.SIZE_SHRINK_END
	var dim:=Vector2(68,68) if is_poster and ui.phone else (Vector2(62,62) if ui.phone else (Vector2(36,36) if is_poster else Vector2(32,32)))
	var qty_l:Label=null
	if qty>0:
		var remove:=_step_button(ui,actions,"−",change.bind(ui,item,-1),"减少一份"+item,dim,false)
		remove.tooltip_text="减少一份"+item
		qty_l=_text(ui,actions,str(qty),24 if ui.phone else 17,ink_c,true)
		qty_l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		qty_l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		qty_l.custom_minimum_size=Vector2(34,28) if ui.phone else Vector2(22,22)
	var add:=_step_button(ui,actions,"＋",change.bind(ui,item,1),"加入购物车  "+item+"    %d 枚"%price,dim,true)
	add.set_meta("product",item)
	add.set_meta("price",price)
	var valid:=current(ui)
	add.disabled=not valid or not ui.sim.open(ui.shop) or price+money()>ui.sim.bag.money or count()>=24

	# 加减即时反馈：数量弹跳 + 纸面淡墨晕开，不改变文本、不等待、不挡输入
	if _fx_once_item==item and paper_art!=null and is_instance_valid(paper_art):
		art.wash=1.0
		var wtw:Tween=_anim(art)
		if wtw!=null:wtw.tween_property(art,"wash",0.0,0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if qty_l!=null and is_instance_valid(qty_l):
			qty_l.pivot_offset=Vector2(qty_l.custom_minimum_size.x*0.5,13.0 if ui.phone else 10.0)
			qty_l.scale=Vector2(1.3,1.3) if _fx_once_delta>0 else Vector2(0.82,0.82)
			_track(qty_l)
			var qtw:Tween=_anim(qty_l)
			if qtw!=null:qtw.tween_property(qty_l,"scale",Vector2.ONE,0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if _fx_once_delta>0 and not add.disabled:
			add.scale=Vector2(0.9,0.9)
			_track(add)
			var atw:Tween=_anim(add)
			if atw!=null:atw.tween_property(add,"scale",Vector2.ONE,0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_row_seq+=1


# ---------------- 页面装配 ----------------

func build(ui)->void:
	clear_children(footer)
	clear_children(filters)
	_row_seq=0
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
	var seated:bool=art.table_zone==sim.actor().zone and art.diners.get(sim.selected,-1.)>=0.
	if dine_after_order and not offers_seat(ui):dine_after_order=false
	ink=Art.accent(shop)
	page_theme=PaperNote.theme(shop)
	ui.dress_page(ink)

	# 纸面底：panel 样式给出纸色与软阴影，page_art 画纸纹与业态纹样，book 默认信纸线隐藏
	var paper_c:Color=page_theme.get("c_paper",Color("fbf6ec"))
	var ink_c:Color=page_theme.get("c_ink",Color("463630"))
	var soft:Color=page_theme.get("c_soft",Color("6f5d50"))
	var accent:Color=page_theme.get("c_accent",Color("8a436c"))
	var panel_box:=_sb(paper_c,Color(ink_c,0.22),2,2,2,3,26,22,22,12,16)
	panel_box.shadow_size=10
	panel_box.shadow_offset=Vector2(0,3)
	panel_box.shadow_color=Color("2c181233")
	ui.panel.add_theme_stylebox_override("panel",panel_box)
	ui.book.visible=false
	ui.badge.text=shop+"  /  "+sim.HEROES[sim.selected]
	ui.badge.add_theme_font_override("font",ui.display_font)
	ui.badge.add_theme_font_size_override("font_size",30 if ui.phone else 24)
	ui.badge.add_theme_color_override("font_color",Color(ink))
	ui.badge.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

	if paper_art==null or not is_instance_valid(paper_art):
		paper_art=PaperNote.new()
		paper_art.mode="page"
		paper_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.panel.add_child(paper_art)
		paper_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper_art.watch_ui=ui
	ui.panel.move_child(paper_art,0)
	paper_art.theme_data=page_theme
	paper_art.label_font=ui.display_font
	paper_art.stop_fx()
	paper_art.stopped=bool(ui.motion_off)
	paper_art.queue_redraw()

	# 消费一次性反馈标记（每次点击最多播放一次，后续 sig 重建不重播）
	_fx_once_item=""
	_fx_once_delta=0
	if not ui.motion_off and fx_fresh and Time.get_ticks_msec()-fx_at<600:
		_fx_once_item=fx_item
		_fx_once_delta=fx_delta
	fx_fresh=false

	# 顶部小笺表头：营业/服务/萝卜币余额行+ 店主手书介绍 + 朱砂印章
	var hours:=Catalog.hours(shop)
	var opened:bool=sim.open(shop)
	var state_txt:=state_word(sim,shop)
	var service:String=("堂食" if seated else ("柜台取货" if inside else "外带"))
	if dine_after_order:service="取餐后入座"
	var status:=service+"  /  %02d:00 — %02d:00  ·  %s  ·  萝卜币 %d 枚"%[hours[0],hours[1],state_txt,sim.bag.money]
	var note_row:=HBoxContainer.new()
	note_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	note_row.add_theme_constant_override("separation",10)
	ui.content.add_child(note_row)
	var note_col:=VBoxContainer.new()
	note_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	note_col.alignment=BoxContainer.ALIGNMENT_CENTER
	note_col.add_theme_constant_override("separation",3)
	note_row.add_child(note_col)
	var st_l:=_text(ui,note_col,status,20 if ui.phone else 14,ink_c if opened else Color("9e382a"),true)
	st_l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if opened and sim.actor().zone==0 and group=="":
		var guide:=street_hint(ui)
		if guide!="":_text(ui,note_col,guide,20 if ui.phone else 14,ink_c).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if group=="":
		var intro_txt:String=Catalog.intro(shop)
		if intro_txt!="":
			var in_l:=_text(ui,note_col,intro_txt,21 if ui.phone else 15,soft,false,true)
			in_l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var seal=PaperNote.new()
	seal.mode="seal"
	seal.theme_data=page_theme
	seal.label_font=ui.display_font
	seal.mouse_filter=Control.MOUSE_FILTER_IGNORE
	seal.custom_minimum_size=Vector2(34,34) if ui.phone else Vector2(30,30)
	seal.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	seal.size_flags_horizontal=Control.SIZE_SHRINK_END
	note_row.add_child(seal)

	# 顶部筛选签：左侧分类，右侧堂食/入座/合照/可选「亲手试试」，尾部弹性占位防拉伸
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
	if offers_seat(ui) or seated:
		if cart.is_empty():
			var welcome:="去窗边坐一坐" if inside else "露天五席"
			chip(ui,filters,"一起起身" if art.diners.has(sim.selected) else welcome,table.bind(ui),false)
		elif not art.diners.has(sim.selected):
			chip(ui,filters,"取餐后入座" if dine_after_order else ("堂食" if inside else "露天入座"),table.bind(ui),dine_after_order)
	if sim.actor().zone==26:chip(ui,filters,"合照",func():ui.show_page("");ui.game.take_photo(),false)
	if workshop_ready(ui):
		var wb:Button=chip(ui,filters,"亲手试试",open_workshop.bind(ui),false,14 if not ui.phone else 23)
		wb.set_meta("workshop_entry",true)
		wb.tooltip_text=ui.game.workshop.activity(shop)+"，试好后可加入点单笺"
		wb.add_theme_stylebox_override("normal",_sb(Color(accent,0.10),Color(accent,0.55),1,1,1,2,999,16 if ui.phone else 14,16 if ui.phone else 14,6,6))
		wb.add_theme_stylebox_override("hover",_sb(Color(accent,0.18),accent,1,1,1,2,999,16 if ui.phone else 14,16 if ui.phone else 14,6,6))
		wb.add_theme_stylebox_override("pressed",_sb(Color(accent,0.28),accent,1,1,1,1,999,16 if ui.phone else 14,16 if ui.phone else 14,7,5))
		wb.add_theme_font_size_override("font_size",22 if ui.phone else 17)
		wb.add_theme_color_override("font_color",accent.darkened(0.25))
	var spacer:=Control.new()
	spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	filters.add_child(spacer)

	if shop=="青岚茶行" and sim.days.Tea.enabled(sim):
		ui.button(ui.content,"青岚常客    ·    和店主聊聊",ui.show_page.bind("青岚常客"))
	# 席间分享或商品小笺列表（分组、顺序、条件与原文一致）
	if seated and group=="":
		_section_title(ui,"送到桌边    /    %d 位已入座"%art.diners.size())
		var food:=Meal.available(sim.bag,art.diners.keys(),shop)
		if not art.ready_to_share(sim.selected):
			_text(ui,ui.content,"正在享用…" if art.meal.since>=0. else "等大家坐好再开动",21 if ui.phone else 15,soft)
		elif food.is_empty():
			var empty_tip:="先点份吃的，送到后点「点单 / 分享」。" if ui.phone else "先点份吃的，送到后再按 F 就能一起分享。"
			if not opened:empty_tip=state_txt+"，暂不点单；可起身歇脚或稍后再来。"
			_text(ui,ui.content,empty_tip,21 if ui.phone else 14,soft).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		else:
			for item in food:
				var sb:Button=Art.card(ui.button(ui.content,"一起享用    "+item+"   × 1",ui.share.bind(item)),item,ink,84 if ui.phone else 54,true)
				sb.add_theme_font_size_override("font_size",23 if ui.phone else 16)
	if group=="已选":
		_section_title(ui,"已选商品    /    取货后放进 "+sim.HEROES[sim.selected]+" 的背包")
		for item in cart:product(ui,item,stock[item])
	else:
		for section in groups:
			if group!="" and group!=section:continue
			if groups.size()>1:_section_title(ui,section)
			for item in groups[section]:product(ui,item,stock[item])
	_row_seq=0

	# 页脚账单合计与下单印章（文本、禁用与回调契约原样）
	total=chip(ui,footer,"已选 %d 份  %d 枚"%[count(),money()] if group!="已选" else "返回菜单  %d 枚"%money(),choose.bind(ui,menu_group if group=="已选" else "已选"),false,17)
	total.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	total.size_flags_stretch_ratio=1.12
	total.disabled=cart.is_empty()
	total.custom_minimum_size.y=86 if ui.phone else 52
	footer.custom_minimum_size.y=86 if ui.phone else 52
	total.add_theme_font_override("font",ui.bold)
	total.add_theme_font_size_override("font_size",25 if ui.phone else 16)
	total.add_theme_stylebox_override("normal",_sb(Color("F3E7D4"), Color("DEC9AE"), 1, 1, 1, 2, 20, 12, 12, 6, 6))
	total.add_theme_stylebox_override("hover",_sb(Color("EADAC0"), Color("C9A87C"), 1, 1, 1, 2, 20, 12, 12, 6, 6))
	total.add_theme_stylebox_override("pressed",_sb(Color("DFCCA9"), Color("C9A87C"), 1, 1, 1, 1, 20, 12, 12, 7, 5))
	total.add_theme_stylebox_override("disabled",_sb(Color("EFE8DC"), Color("DDD2C2"), 1, 1, 1, 1, 20, 12, 12, 6, 6))
	total.add_theme_color_override("font_color",ink_c)
	total.add_theme_color_override("font_hover_color",ink_c)
	total.add_theme_color_override("font_pressed_color",ink_c)
	total.add_theme_color_override("font_disabled_color",soft)
	total.tooltip_text="查看已选账单小计" if group!="已选" else "返回"+("全部" if menu_group=="" else menu_group)

	checkout=chip(ui,footer,"确认下单" if opened else state_txt,submit.bind(ui),true,18)
	checkout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	checkout.custom_minimum_size.y=86 if ui.phone else 52
	checkout.add_theme_font_override("font",ui.bold)
	checkout.add_theme_font_size_override("font_size",26 if ui.phone else 18)
	var brand:=Color(ink)
	checkout.add_theme_stylebox_override("normal",_sb(Color("E88846"),Color("C96F2E"),2,2,2,4,22,12,12,6,6))
	checkout.add_theme_stylebox_override("hover",_sb(Color("F39B57"),Color("B85E22"),2,2,2,4,22,12,12,6,6))
	checkout.add_theme_stylebox_override("pressed",_sb(Color("D57633"),Color("A85018"),2,2,2,1,22,12,12,7,5))
	checkout.add_theme_stylebox_override("disabled",_sb(Color("E9E0CF"), Color("D6CBB7"), 1, 1, 1, 1, 22, 12, 12, 6, 6))
	checkout.add_theme_color_override("font_color",Color("3A2415"))
	checkout.add_theme_color_override("font_hover_color",Color("3A2415"))
	checkout.add_theme_color_override("font_pressed_color",Color("3A2415"))
	checkout.add_theme_color_override("font_disabled_color",Color("85776a"))
	checkout.disabled=not can_pay(ui)
	if opened and not cart.is_empty() and checkout.disabled:checkout.text="萝卜币不足" if money()>sim.bag.money else "待办已满"

	# 金额变化：账单上浮小标签（pointer ignore，短时消散）+ 合计签暖色轻亮
	if _fx_once_delta!=0 and not ui.motion_off:
		var fl_txt:=("+%d 枚"%_fx_once_delta) if _fx_once_delta>0 else ("−%d 枚"%absi(_fx_once_delta))
		var fl:=_text(ui,total,fl_txt,20 if ui.phone else 15,accent if _fx_once_delta>0 else Color("9e3d2b"),true)
		fl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		fl.anchor_left=0.5
		fl.anchor_right=0.5
		fl.offset_left=-80.0
		fl.offset_right=80.0
		fl.offset_top=-2.0
		fl.offset_bottom=26.0
		fl.z_index=4
		var ftw:Tween=_anim(fl)
		if ftw!=null:
			ftw.set_parallel(true)
			ftw.tween_property(fl,"offset_top",-24.0,0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			ftw.tween_property(fl,"modulate:a",0.0,0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			ftw.chain().tween_callback(_free_node.bind(fl))
		total.modulate=Color(1.1,1.04,0.92)
		_track(total)
		var ttw:Tween=_anim(total)
		if ttw!=null:ttw.tween_property(total,"modulate",Color.WHITE,0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# 筛选换签反馈：仅做短透明度过渡，不动位置与命中区域
	if filter_fx and not ui.motion_off:
		ui.content.modulate.a=0.32
		var ft:Tween=_anim(ui.content)
		if ft!=null:ft.tween_property(ui.content,"modulate:a",1.0,0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	filter_fx=false
	if seat_fx and not ui.motion_off:
		checkout.modulate=Color(1.08,1.04,0.94)
		_track(checkout)
		var stw:Tween=_anim(checkout)
		if stw!=null:stw.tween_property(checkout,"modulate",Color.WHITE,0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	seat_fx=false
