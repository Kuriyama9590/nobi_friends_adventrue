extends RefCounted
## 客厅北墙五个挂点。纪念盒只读已有的十种藏品，不另外记份数或领奖。
const Folio=preload("res://snow_street/journal_folio.gd")
const Visits=preload("res://snow_street/winter_visits.gd")
const Diary=preload("res://snow_street/family_diary.gd")
var _owner:=-1
var _unseen:=false
var _date:=0
var _before:=[]
var _after:=[]

func _bind(ui)->Visits:
	var night:Visits=ui.sim.days.night
	if night.get_instance_id()!=_owner:
		_owner=night.get_instance_id()
		_unseen=night.collected()==0
		_date=0
		ui.placement=-1
		_before=[]
		_after=[]
	if _after!=night.slots:
		_before=[]
		_after=[]
	if ui.placement not in range(Visits.CARDS.size()) or night.counts[ui.placement]==0:
		ui.placement=-1
	return night

func pick(ui,id:int)->void:
	var night:=_bind(ui)
	if id not in range(Visits.CARDS.size()) or night.counts[id]<=0:return
	_date=0
	_unseen=false
	ui.placement=id
	ui.section("布置")

func _browse(ui,unseen:bool)->void:
	ui.placement=-1
	_date=0
	_unseen=unseen
	ui.section("布置")

func _changed(ui,night:Visits,old:Array)->void:
	if night.slots!=old:
		_before=old
		_after=night.slots.duplicate()
		ui.sim.days.wave+=1
	_browse(ui,false)

func place(ui,spot:int)->void:
	var night:=_bind(ui)
	if ui.placement<0 or spot not in range(-1,5):return
	var old:=night.slots.duplicate()
	night.arrange(ui.placement,spot)
	_changed(ui,night,old)

func auto_arrange(ui)->void:
	var night:=_bind(ui)
	var old:=night.slots.duplicate()
	night.slots.fill(-1)
	for j in Visits.CARDS.size():
		if night.counts[j]>0 and night.slots.has(-1):night.arrange(j,night.slots.find(-1))
	_changed(ui,night,old)

func _undo(ui)->void:
	var night:=_bind(ui)
	if _before.is_empty():return
	for id:int in _before:
		if id>=0 and night.counts[id]<=0:return
	night.slots.assign(_before)
	_before=[]
	_after=[]
	ui.sim.days.wave+=1
	_browse(ui,false)

func _slot(ui,j:int)->void:
	var night:=_bind(ui)
	if ui.placement>=0:
		place(ui,j)
	elif night.slots[j]>=0:
		pick(ui,night.slots[j])

func _older(ui,id:int)->void:
	var dates:=_bind(ui).dates_for(ui.sim,id)
	if ui.placement!=id or dates.is_empty():return
	_date=dates[(dates.find(_date)+1)%dates.size()]
	ui.rebuild()

func _remember(ui,id:int)->void:
	if ui.page!="手帐" or ui.section_name!="布置":return
	var dates:=_bind(ui).dates_for(ui.sim,id)
	if ui.placement!=id or _date not in dates:return
	var line:=Visits.memory_on(ui.sim.days.diary.pages[_date],id)
	ui.show_page("家庭日记",_date)
	ui.family_pages.reveal(ui,line)

func _card(ui,row:HBoxContainer,id:int,spot:int=-1)->void:
	var wall:=spot>=0
	var held:bool=id>=0 and ui.sim.days.night.counts[id]>0
	var chosen:bool=id>=0 and ui.placement==id
	var title:String=Visits.CARDS[id][3] if id>=0 else "空钩"
	var text:=title
	if wall and ui.placement>=0:text="第 %d 格"%(spot+1)
	var action:Callable=_slot.bind(ui,spot) if wall else (ui.pick_charm.bind(id) if held else ui.pick_trip.bind(id))
	var b:Button=ui.button(row,text,action,chosen,16)
	b.name=("Hook%d"%spot) if wall else ("Charm%d"%id)
	b.disabled=(wall and id<0 and ui.placement<0) or (not wall and not held and ui.sim.days.night.active>=0)
	b.tooltip_text=("第 %d 格 · "%(spot+1) if wall else "")+title
	if id>=0 and not wall:b.tooltip_text+=" · "+Visits.CARDS[id][2]
	b.clip_text=true
	var art_h:=88 if ui.phone else 66
	b.custom_minimum_size.y=art_h+(42 if ui.phone else 31)
	for state:String in ["normal","hover","pressed","disabled"]:
		var face:=Folio.box("00000000","00000000",12,1,4)
		if chosen:face=Folio.box("296456","204d46",12,1,4)
		elif state=="hover":face=Folio.box("fff7dbbf","d9ac6e",12,1,4)
		if state=="pressed":face=Folio.box("a14843","803933",12,1,4)
		face.content_margin_top=art_h
		b.add_theme_stylebox_override(state,face)
	if not chosen:b.add_theme_color_override("font_color",Color("3c5d51" if held else "7e593b"))
	var icon:=Charm.new()
	icon.name="CharmInk"
	icon.id=id
	icon.hanging=wall
	icon.locked=not wall and not held
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.anchor_right=1.
	icon.offset_bottom=art_h
	b.add_child(icon)

func _rack(ui,night:Visits)->void:
	var board:=PanelContainer.new()
	board.add_theme_stylebox_override("panel",Folio.box("e4eddf","b5c9ac",16,7,5))
	ui.content.add_child(board)
	var hooks:HBoxContainer=ui.bar(board)
	hooks.add_theme_constant_override("separation",2)
	for j in 5:_card(ui,hooks,night.slots[j],j)

func _focus(ui,night:Visits)->void:
	var id:int=ui.placement
	var card:Array=Visits.CARDS[id]
	var spot:=night.slots.find(id)
	var note:Label=ui.label(ui.content,card[3]+"   ·   "+card[2],21,"244e43")
	note.add_theme_font_override("font",ui.bold)
	ui.header("%s 和 %s  ·  一起去过 %d 次"%[ui.sim.HEROES[card[0]],ui.sim.HEROES[card[1]],night.counts[id]])
	var dates:=night.dates_for(ui.sim,id)
	if not dates.is_empty():
		if _date not in dates:_date=dates.front()
		var days:HBoxContainer=ui.bar(ui.content)
		var link:Button=ui.button(days,Diary.calendar(_date)+"  ·  看日记",_remember.bind(ui,id),true)
		link.name="ReadCharmDay"
		if dates.size()>1:
			ui.button(days,"更早一天" if _date!=dates.back() else "最近一天",_older.bind(ui,id))
	var row:HBoxContainer=ui.bar(ui.content)
	if spot>=0:ui.button(row,"收进盒里",ui.place_charm.bind(-1))
	ui.button(row,"再约一次",ui.pick_trip.bind(id)).disabled=night.active>=0
	ui.button(row,"选别的",_browse.bind(ui,false))

func _tray(ui,night:Visits)->void:
	var count:=night.collected()
	if count==0:_unseen=true
	elif count==Visits.CARDS.size():_unseen=false
	if count>0 and count<Visits.CARDS.size():
		var tabs:HBoxContainer=ui.bar(ui.content)
		ui.button(tabs,"纪念盒   ·   %d"%count,_browse.bind(ui,false),not _unseen)
		ui.button(tabs,"还没收集   ·   %d"%(Visits.CARDS.size()-count),_browse.bind(ui,true),_unseen)
	if _unseen:
		ui.header("选一件，看看要和谁去哪里。" if night.active<0 else "等这次约定结束，再约两位伙伴出门。")
	else:
		ui.header("选一件看那天的日记，也能换位置。")
	var i:=0
	var row:HBoxContainer
	for id in Visits.CARDS.size():
		if (night.counts[id]==0)!=_unseen:continue
		if i%5==0:row=ui.bar(ui.content)
		_card(ui,row,id)
		i+=1
	if i%5:
		for j in range(i%5,5):
			var space:=Control.new()
			space.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			space.mouse_filter=Control.MOUSE_FILTER_IGNORE
			row.add_child(space)

func page(ui)->void:
	var night:=_bind(ui)
	if ui.placement>=0:
		ui.header("点挂钩换位置。那里有纪念品时，两件交换。" if ui.placement in night.slots else "点一个挂钩，原来那件会收回盒子。")
	elif night.collected()==0:
		ui.header("第一次赴约，带一件小纪念品回家。")
	else:
		ui.header("客厅北墙   ·   已挂 %d 件"%(5-night.slots.count(-1)))
	_rack(ui,night)
	if ui.placement>=0:
		_focus(ui,night)
		return
	_tray(ui,night)
	if night.collected()>0:
		var actions:HBoxContainer=ui.bar(ui.content)
		ui.button(actions,"按编号摆前五件",ui.reset_charms)
		if not _before.is_empty():ui.button(actions,"撤回摆放",_undo.bind(ui))
	var links:HBoxContainer=ui.bar(ui.content)
	ui.button(links,"布置房间与玩偶",ui.show_page.bind("房间布置"))
	if ui.sim.actor().zone!=1:ui.button(links,"去客厅看布置",ui.view_shelf)

# 图章画在纸上，墙上的立体挂件共用 room_details.blend，不在菜单中加载模型。
class Charm extends Control:
	const INK:=Color("674436")
	const MILK:=Color("fff7db")
	const HONEY:=Color("ffcd64")
	const BERRY:=Color("d75650")
	const LEAF:=Color("388267")
	const LAKE:=Color("77b5bb")
	var id:=-1
	var hanging:=false
	var locked:=false

	func _draw()->void:
		if hanging:
			var pin:=Vector2(size.x*.5,9.)
			draw_line(Vector2(0,11),Vector2(size.x,11),Color("98523261"),6.,true)
			draw_line(Vector2(0,8),Vector2(size.x,8),Color("c18a50"),5.,true)
			draw_line(Vector2(0,6),Vector2(size.x,6),Color("ffdb8b"),2.,true)
			draw_circle(pin+Vector2(0,2),5.,INK,true,-1,true)
			draw_circle(pin,4.,HONEY,true,-1,true)
			draw_circle(pin-Vector2(1,1),1.4,MILK,true,-1,true)
			draw_line(pin+Vector2(0,4),Vector2(pin.x,size.y*.56),Color("8d643f"),2.,true)
			if id<0:
				draw_arc(Vector2(pin.x+4,size.y*.56),4.,0.,PI,12,Color("86603e"),2.4,true)
		if id<0:return
		var factor:=minf(size.x/70.,size.y/(83. if hanging else 67.))
		draw_set_transform(Vector2(size.x*.5,size.y*(.60 if hanging else .51)),.07 if id%2 else -.07,Vector2.ONE*factor)
		var dye:=Color(Visits.COLORS[id%5])
		draw_circle(Vector2(1.6,3.),29.,Color("66412f27"),true,-1,true)
		draw_circle(Vector2.ZERO,28.8,Color("a96539"),true,-1,true)
		draw_circle(Vector2.ZERO,27.5,HONEY,true,-1,true)
		draw_circle(Vector2.ZERO,24.6,MILK,true,-1,true)
		draw_circle(Vector2.ZERO,22.6,dye.lerp(MILK,.72 if locked else .24),true,-1,true)
		if id>=5:
			for i in 14:
				draw_circle(Vector2.UP.rotated(i*TAU/14.)*24.9,1.65,MILK,true,-1,true)
		match id:
			0:_bell()
			1:_star(Vector2.ZERO,18.,HONEY)
			2:_letter()
			3:_lantern()
			4:_sweet()
			5:_cookie(dye.lerp(MILK,.72 if locked else .24))
			6:_light()
			7:_train()
			8:_photo()
			9:_snow()
		if locked:
			draw_arc(Vector2.ZERO,26.3,-2.6,-1.6,12,MILK,2.,true)
			_box(Rect2(10,11,18,15),MILK,5)
			_dot(Vector2(15,18),1.,INK,0.)
			_dot(Vector2(19,18),1.,INK,0.)
			_dot(Vector2(23,18),1.,INK,0.)

	func _dot(p:Vector2,r:float,c:Color,outline:=1.65)->void:
		draw_circle(p,r,c,true,-1,true)
		if outline>0.:draw_circle(p,r,INK,false,outline,true)

	func _box(r:Rect2,c:Color,corner:int=3)->void:
		draw_style_box(Folio.box(c.to_html(),"674436",corner,0,0),r)

	func _stroke(points:PackedVector2Array,c:Color=INK,width:=1.8)->void:
		draw_polyline(points,c,width,true)

	func _fill(points:PackedVector2Array,c:Color)->void:
		draw_colored_polygon(points,c)
		points.append(points[0])
		_stroke(points)

	func _star(at:Vector2,r:float,c:Color)->void:
		var edge:=PackedVector2Array()
		for i in 10:edge.append(at+Vector2.UP.rotated(i*PI/5.)*r*(.52 if i%2 else 1.))
		_fill(edge,c)
		draw_line(at+Vector2(-4,-3),at+Vector2(-1,-7),MILK,2.,true)

	func _bell()->void:
		_dot(Vector2(0,-13),3.7,HONEY)
		_dot(Vector2(0,11),4.,HONEY)
		_dot(Vector2(0,-2),10.,MILK)
		draw_rect(Rect2(-9.45,-2.,18.9,10.),MILK)
		for s:float in [-1.,1.]:
			_stroke([Vector2(10.*s,-2),Vector2(11.*s,5),Vector2(14.*s,8)])
		_box(Rect2(-14.5,5.5,29,6),Color("e6d8a8"))
		_dot(Vector2(-5,-5),2.1,Color.WHITE,0.)

	func _letter()->void:
		_box(Rect2(-16,-10,32,23),MILK,4)
		_stroke([Vector2(-14,-8),Vector2(0,3),Vector2(14,-8)])
		for i in 5:_dot(Vector2.UP.rotated(i*TAU/5.)*5.+Vector2(4,0),3.6,BERRY,1.)
		_dot(Vector2(4,0),2.7,HONEY,1.)

	func _lantern()->void:
		_stroke([Vector2(-3,9),Vector2(-3,18),Vector2(0,14),Vector2(3,18),Vector2(3,9)],BERRY,3.)
		_dot(Vector2.ZERO,13.,Color("ff9b3c"))
		draw_arc(Vector2(4,0),11.,2.35,4.,14,MILK,2.,true)
		_box(Rect2(-7,-13,14,4),BERRY,2)
		_fill([Vector2(0,-12),Vector2(5,-18),Vector2(13,-16),Vector2(8,-12)],LEAF)

	func _sweet()->void:
		for side:float in [-1.,1.]:
			_fill([Vector2(7*side,0),Vector2(16*side,-8),Vector2(15*side,8)],MILK)
		_dot(Vector2.ZERO,10.,BERRY)
		_stroke([Vector2(-5,6),Vector2(5,-6)],MILK,3.2)
		_dot(Vector2(-4,-4),1.7,MILK,0.)

	func _cookie(bg:Color)->void:
		_dot(Vector2(-1,1),15.,Color("d48746"))
		_dot(Vector2(-1,-1),14.,HONEY,1.)
		for p:Vector2 in [Vector2(-6,-7),Vector2(2,-9),Vector2(-9,1),Vector2(-3,6),Vector2(6,5)]:
			_dot(p,2.3,Color("85513c"),.0)
		for p:Vector2 in [Vector2(7,-12),Vector2(12,-6),Vector2(15,1)]:_dot(p,4.8,bg,0.)

	func _light()->void:
		_box(Rect2(-14,-12,28,24),LEAF,7)
		_box(Rect2(-10,-8,20,11),Color("badee0"),3)
		_dot(Vector2(-7,7),3.,HONEY)
		_dot(Vector2(7,7),3.,HONEY)
		for x:float in [-9.,9.]:_box(Rect2(x-3.,10,6,5),INK,2)

	func _train()->void:
		_box(Rect2(-14,-12,13,20),BERRY)
		_box(Rect2(-11,-9,7,8),MILK)
		_box(Rect2(5,-10,6,9),HONEY,2)
		_box(Rect2(-3,-4,17,12),LEAF,4)
		_box(Rect2(-16,5,33,5),HONEY,2)
		for x:float in [-9.,7.]:_dot(Vector2(x,10),4.5,LAKE)

	func _photo()->void:
		_fill([Vector2(-16,-9),Vector2(9,-15),Vector2(16,10),Vector2(-10,16)],MILK)
		draw_colored_polygon([Vector2(-13,-7),Vector2(7,-12),Vector2(11,4),Vector2(-9,9)],LAKE)
		_dot(Vector2(4,-6),3.,HONEY,0.)
		draw_colored_polygon([Vector2(-9,9),Vector2(-6,-4),Vector2(0,2),Vector2(5,-3),Vector2(11,4)],LEAF)

	func _snow()->void:
		for width:float in [5.,2.5]:
			var c:=Color("35746c") if width>3. else MILK
			for i in 6:
				var d:=Vector2.UP.rotated(i*PI/3.)
				draw_line(Vector2.ZERO,d*16.,c,width,true)
				for s:float in [-1.,1.]:
					draw_line(d*8.,d*8.+d.rotated(s*.78)*6.7,c,width,true)
		_dot(Vector2.ZERO,3.8,HONEY,1.)
