extends RefCounted
## 每个按钮对应田埂边的一只暖箱。操作时重查位置和伙伴，页面不排队、不改时钟。
const Garden=preload("res://snow_street/patch_garden.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
var selected:=0
var _ui
var _sim
var _garden:Garden
var _message:=""
var _owner:=-1
var _generation:=0
var _day:=-1

class SeedTag extends Control:
	var crop:=""
	var stage:=0
	var wet:=false
	func _draw()->void:
		var zoom:=size.y/62.
		draw_set_transform(Vector2(29.*zoom,size.y*.52),0.,Vector2.ONE*zoom)
		draw_circle(Vector2.ZERO,20.,Color("ffe4ac"),true,-1.,true)
		if crop=="苹果":
			draw_line(Vector2(0,-11),Vector2(0,12),Color("865037"),4.,true)
			for p in [Vector2(-7,-2),Vector2(7,-2),Vector2(0,-9)]:draw_circle(p,8.,Color("478956"),true,-1.,true)
			if stage>=3:
				for p in [Vector2(-6,1),Vector2(6,-6)]:draw_circle(p,4.8,Color("df3b32" if stage==4 else "fff9e8"),true,-1.,true)
		elif crop=="茶叶":
			for s in [-1.,1.]:draw_line(Vector2(0,11),Vector2(s*9,3),Color("418862"),7.,true)
			for k in 5:draw_circle(Vector2(0,-5)+Vector2.UP.rotated(k*TAU/5.)*7.,5.4,Color.WHITE,true,-1.,true)
			draw_circle(Vector2(0,-5),4.,Color("f69e34"),true,-1.,true)
		elif stage==0:
			for i in 3:
				draw_circle(Vector2(i*8-8,-2+5*(i%2)),3.2,Color("a65e37"),true,-1.,true)
		elif stage==1:
			draw_colored_polygon(PackedVector2Array([Vector2(-13,6),Vector2(-5,-4),Vector2(7,-3),Vector2(14,6)]),Color("975436"))
			draw_line(Vector2(5,-1),Vector2(5,-14),Color("805736"),2.,true)
			draw_rect(Rect2(4,-14,10,7),Color("db5842"))
		else:
			var ripe:=stage==4
			if ripe and crop=="胡萝卜":
				draw_colored_polygon(PackedVector2Array([Vector2(-9,-4),Vector2(9,-4),Vector2(2,16),Vector2(-1,16)]),Color("eb702c"))
				draw_line(Vector2(-6,0),Vector2(-1,0),Color("ffba51"),2.,true)
			elif ripe:
				draw_circle(Vector2(0,3),10.,Color("cc3e45"),true,-1.,true)
				for p in [Vector2(-5,1),Vector2(4,1),Vector2(0,7)]:draw_circle(p,1.4,Color("ffdc79"))
			else:
				draw_line(Vector2(0,10),Vector2(0,-5),Color("32805a"),2.5,true)
				draw_circle(Vector2(-5,8),6.,Color("438354"))
			for s in [-1,1]:
				draw_line(Vector2(0,-4),Vector2(8*s,-11),Color("38784a"),5.,true)
				draw_circle(Vector2(8*s,-11),3.8,Color("629642"),true,-1.,true)
			if stage==3 and crop=="草莓":
				for i in 5:draw_circle(Vector2(0,-6)+Vector2.UP.rotated(i*TAU/5.)*5.,3.8,Color.WHITE)
				draw_circle(Vector2(0,-6),3.,Color("f7ae34"))
		if wet:
			draw_line(Vector2(15,6),Vector2(15,11),Color("50adcb"),4.,true)
			draw_circle(Vector2(15,12),4.,Color("50adcb"),true,-1.,true)

func _label(words:String,large:=false,color:="3d594d")->void:
	var l:Label=_ui.label(_ui.content,words,(26 if large else 23) if _ui.phone else (20 if large else 16),color)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font",Folio.Marker if large else Folio.RoundFace)

func _button(parent:Control,words:String,callback:Callable,active:=false)->Button:
	var b:Button=_ui.button(parent,words,_press.bind(_generation,callback),active)
	Folio.dress(b,active,_ui.phone,17)
	b.mouse_filter=Control.MOUSE_FILTER_PASS
	return b

# 同一帧切地块、换档或过午夜时，旧按钮不能作用到另一箱或新的一天。
func _press(generation:int,callback:Callable)->void:
	if generation!=_generation or _ui.page!=Garden.PLACE:return
	if _sim!=_ui.game.sim or _garden!=_sim.days.garden or _day!=Garden.today(_sim):
		_ui.rebuild()
		return
	callback.call()

func _select(i:int)->void:
	selected=i
	_message=""
	_ui.rebuild()

func _pickers()->void:
	for row in 3:
		var line:HBoxContainer=_ui.bar(_ui.content)
		for col in 2:
			var i:=row*2+col
			var crop:String=_garden.beds[i].get("crop","暖箱") if i<Garden.BOXES else Garden.PERENNIALS[i-Garden.BOXES]
			var title:="%d 号　%s"%[i+1,crop] if i<Garden.BOXES else Garden.site(i)
			var b:=_button(line,title+"\n"+_garden.caption(_sim,i),_select.bind(i),selected==i)
			b.custom_minimum_size.y=88. if _ui.phone else 62.
			b.alignment=HORIZONTAL_ALIGNMENT_RIGHT
			b.add_theme_constant_override("h_separation",4)
			var tag:=SeedTag.new()
			tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
			tag.crop=crop
			tag.stage=_garden.stage(_sim,i)
			tag.wet=_garden.watered(_sim,i)
			b.add_child(tag)
			tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func point_to(garden:Garden,index:int)->void:
	if index not in range(Garden.SITES):return
	_owner=garden.get_instance_id()
	selected=index
	_message=""

func page(ui)->void:
	_generation+=1
	_ui=ui
	_sim=ui.game.sim
	_garden=_sim.days.garden
	var changed:=_garden.get_instance_id()!=_owner
	if changed:
		_owner=_garden.get_instance_id()
		selected=0
	if changed or _day!=Garden.today(_sim):
		_day=Garden.today(_sim)
		_message=""
	if not _sim.days.purse.unlocked or _sim.days.tale.active():
		_label("等大家吃完圣诞午饭，再来揭开暖箱吧。")
		return
	var dish:=_dish()
	if dish!="":
		_label("回厨房继续做"+dish+"　·　配方已留好",true)
		_button(ui.content,"去厨房看看食谱",_kitchen,true)
	else:
		_label("沿田埂从 1 号走到 4 号，尽头是苹果树和茶花圃。")
	_pickers()
	if _message!="":_label(_message,false,"9e4933")
	if not Garden.near(_sim.actor()):
		_label("到后院西边的田埂上，就能播种和采摘。")
		return
	var stage:=_garden.stage(_sim,selected)
	var bed:=_garden.plot(selected)
	var perennial:=selected>=Garden.BOXES
	var friends:=Garden.nearby(_sim)
	if stage==Garden.EMPTY and not perennial:
		_label("%d 号箱　挑一袋种子"%[selected+1],true)
		var line:HBoxContainer=ui.bar(ui.content)
		for crop in Garden.CROPS:
			_button(line,"种"+crop,_act.bind("plant",crop),true)
		_label("种子随手取。浇两天水，过两夜就能收。忘了浇也没关系，多等一夜就好。")
	else:
		var title:=Garden.site(selected) if perennial else "%s 种的%s"%[_sim.HEROES[bed.owner],bed.crop]
		_label(title+"　·　"+_garden.caption(_sim,selected),true)
		if stage!=Garden.EMPTY:
			var points:=_garden.growth_points(_sim,selected)
			_label("生长 %d/6　·　过一夜长两格，浇水多长一格。"%points)
		if perennial and stage==Garden.EMPTY:
			_label("浇第一壶水，过两三夜就能摘苹果。摘完还会再结。" if selected==Garden.TREE else "浇水唤醒茶树，等白花开了采嫩叶。留着花，嫩叶还会再长。")
		if stage==Garden.READY:
			var line:HBoxContainer=ui.bar(ui.content)
			var word:String={"胡萝卜":"拔萝卜","草莓":"摘草莓","苹果":"摘苹果","茶叶":"采茶叶"}[bed.crop]
			_button(line,"自己"+word,_act.bind("harvest",[]),true)
			if not friends.is_empty():_button(line,"一起"+word,_act.bind("harvest",friends),true)
			if not friends.is_empty():
				var names:=PackedStringArray()
				for i in friends:names.append(_sim.HEROES[i])
				_label("一起收　·　"+"、".join(names))
			_label("收下 %d 份%s放进冰箱。晚些来收也不会坏。"%[Garden.yield_of(bed.crop),bed.crop])
			if bed.crop=="胡萝卜":_label("Yesbi 说，有根萝卜快赶上它高了。")
		elif _garden.watered(_sim,selected):
			_label("今天已浇水。"+("明天就能收啦！" if _garden.growth_points(_sim,selected)>=4 else "明天再来看看吧。"))
		else:
			_button(ui.content,"自己浇水",_act.bind("water",-1),true)
			if friends.is_empty():_label("把伙伴带到身边，等它闲下来，也可以请它帮忙。")
			for start in range(0,friends.size(),2):
				var line:HBoxContainer=ui.bar(ui.content)
				for k in range(start,mini(start+2,friends.size())):
					_button(line,"请 "+_sim.HEROES[friends[k]]+" 浇水",_act.bind("water",friends[k]))
	if _garden.measured and (_sim.selected==4 or 4 in friends):
		_label("哪根更高？　把镜头放低，留心 Yesbi 的脚尖。")
		var line:HBoxContainer=ui.bar(ui.content)
		_button(line,"比身高",_act.bind("portrait",false))
		_button(line,"垫本书重赛",_act.bind("portrait",true))
	var stock:=PackedStringArray()
	for item in Garden.CROPS+Garden.PERENNIALS:
		stock.append("%s %d 份"%[item,_sim.bag.quantity(_sim.bag.FRIDGE_BOX,item)])
	_label("冰箱里有"+"、".join(stock)+"。")
	if dish=="":_button(ui.content,"去厨房看看食谱",_kitchen)

func _dish()->String:
	var k=_ui.kitchen_menu
	if not k.pending or not k.has_draft(_sim.days.kitchen):return ""
	return k.stock._title(k,k.draft)

func _act(what:String,value:Variant)->void:
	if _ui.page!=Garden.PLACE or _garden!=_sim.days.garden:return
	var ok:=false
	match what:
		"plant":ok=_garden.plant(_sim,selected,value)
		"water":ok=_garden.water(_sim,selected,value)
		"harvest":ok=_garden.harvest(_sim,selected,value)
		"portrait":ok=_garden.portrait(_sim,value)
	_message=_garden.message if ok else _garden.error
	if ok and what=="harvest" and _dish()!="":
		_sim.say(_message+"\n再打开菜园，就能回厨房继续做"+_dish()+"。")
	if ok and what in ["portrait","harvest"]:
		_ui.show_page("")
		return
	_ui.rebuild()

func _kitchen()->void:
	if _ui.page!=Garden.PLACE:return
	if not _sim.visit("厨房",true):
		_message=_sim.message
		_ui.rebuild()
		return
	var dish:=_dish()
	_ui.show_page("")
	_sim.say("已把去厨房排在本队待办末尾。" if dish=="" else "到料理台旁互动，继续做"+dish+"。")
