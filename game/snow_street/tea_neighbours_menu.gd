extends RefCounted
## 免费茶样和帮忙沏茶有自己的茶盏，绝不操作采买页的订单。
const Tea=preload("res://snow_street/tea_neighbours.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Painting=preload("res://snow_street/craft_art.gd")
var _ui
var _sim
var _tea:Tea
var _round:Tea.Round
var _context:=[]
var _reply:=""
var _serial:=0
var _step:=0

class Cup extends Control:
	var state:Dictionary
	func _draw()->void:
		var k:=minf(size.x/600.,size.y/400.)
		draw_set_transform((size-Vector2(600,400)*k)*.5,0.,Vector2.ONE*k)
		Painting.paint(self,"tea",state,0.)

func _line(words:String,big:=false)->void:
	var line:Label=_ui.label(_ui.content,words,(25 if big else 22) if _ui.phone else (21 if big else 17),"255d52" if big else "624132")
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_override("font",Folio.Marker if big else Folio.RoundFace)

func _button(parent:Control,words:String,action:String,value:=0,active:=false)->Button:
	var b:Button=_ui.button(parent,words,_act.bind(_serial,action,value),active)
	Folio.dress(b,active,_ui.phone,17)
	return b

func _key()->Array:
	return [_tea.get_instance_id(),_sim.selected,Tea.today(_sim),_sim.actor().zone,Tea.counter(_sim),_sim.open(Tea.SHOP)]

func page(ui)->void:
	_ui=ui
	_sim=ui.game.sim
	_tea=_sim.days.tea
	_serial+=1
	var key:=_key()
	if _context!=key:
		_context=key
		_round=null
		_step=0
		_reply=""
	if not Tea.enabled(_sim):
		_line("圣诞午饭后，再来青岚茶行坐坐吧。")
		return
	_tea.arrive(_sim)
	var id:int=_sim.selected
	var c:=_tea.card(id)
	var taste:=_tea.favorite(id)
	if _round:
		_brew()
		return
	_line(_sim.HEROES[id]+" 的茶笺",true)
	_line(("还没在柜台留名" if c.days==0 else "来过 %d 天"%c.days)+"　·　"+("还在挑茶" if taste=="" else "记下了"+taste))
	if _reply!="":_line(_reply)
	if _step==1:
		_line("换班也会记得，下次想喝哪款？",true)
		for i in Tea.TEAS.size():
			_button(_ui.content,Tea.TEAS[i],"choose",i,c.choice==i)
	elif _step==2:
		_line("「等收好茶具，我也能去你家喝杯茶吗？」",true)
		_button(_ui.content,"今晚 22:30","invite")
		_button(_ui.content,"明早 6:00","invite",1)
	elif _step==3:_appointment()
	elif _step==4:_home()
	if _step>0:
		_button(_ui.content,"回到茶笺","step")
		return
	if Tea.at_shop(_sim.actor()):
		if not _sim.open(Tea.SHOP):
			_round=null
			_line("茶行歇业中。早上九点开门，晚上九点收摊。")
		elif not Tea.counter(_sim):
			_line("等手头的事忙完，再坐下喝杯茶吧。")
		else:_shop(c)
	elif Tea.at_home(_sim.actor()):
		if _tea.souvenir<0:_line("帮青岚茶行沏一壶茶，就能带回一只纪念杯。")
		else:_button(_ui.content,"纪念杯　·　"+Tea.SPOTS[_tea.souvenir],"step",4)
	else:
		_line("到青岚茶行或店门前找当班店员。回到家可以摆茶杯、招待客人。")
	if not _tea.appointment.is_empty():
		var a:=_tea.appointment
		_line(_sim.HEROES[a.host]+" 的茶约　·　"+_tea.when())
		if _tea.due(_sim) and Tea.at_home(_sim.actor()) and id==a.host:
			_button(_ui.content,"迎客喝茶","host",0,true)
		_button(_ui.content,"更改茶约","step",3)

func _shop(c:Dictionary)->void:
	var day:=Tea.today(_sim)
	if _reply=="":_line(_tea.greeting(_sim))
	var row:HBoxContainer=_ui.bar(_ui.content)
	if c.chat<day:_button(row,"聊聊天","chat",0,true)
	if c.taste<day:_button(row,"尝尝新茶","taste")
	if c.help<day:_button(row,"帮忙沏茶","begin")
	if not row.get_child_count():_line("今天的茶都分好啦。明天再来，看看新茶是什么。")
	else:_line("坐坐就好。试茶、帮忙和聊天都免费。")
	if _tea.souvenir<0:_line("帮忙沏好第一壶，能带一只青岚纪念杯回家。")
	row=_ui.bar(_ui.content)
	_button(row,"告诉店员口味","step",1)
	if _tea.appointment.is_empty() and _tea.hosted<day:
		if c.friendship>=2:
			_button(row,"约来家喝茶","step",2,true)
		else:_line("聊聊天，帮忙沏一壶，熟悉后就能约店员来家里。")

func _brew()->void:
	_line("给下一桌沏一壶　·　"+_round.progress_text(),true)
	var cup:=Cup.new()
	cup.custom_minimum_size.y=232. if _ui.phone else 154.
	cup.state=_round.s.duplicate()
	cup.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_ui.content.add_child(cup)
	_line(_round.tip())
	var row:HBoxContainer=_ui.bar(_ui.content)
	_button(row,"舀出一勺","pour",-5)
	_button(row,"添一勺","pour",5)
	_button(row,"添半盏","pour",50)
	row=_ui.bar(_ui.content)
	_button(row,"先歇一会","stop")
	_button(row,"递给店员","finish",0,true).disabled=not _round.ready()

func _home()->void:
	_line("青岚纪念杯　·　"+Tea.SPOTS[_tea.souvenir],true)
	for i in 3:
		if i==_tea.souvenir:continue
		_button(_ui.content,["收好茶杯","摆在沙发圆几","摆在餐桌"][i],"place",i)

func _appointment()->void:
	var a:=_tea.appointment
	if a.is_empty():return
	_line(_sim.HEROES[a.host]+" 约了青岚的店员　·　"+_tea.when(),true)
	if Tea.today(_sim)>a.day or (Tea.today(_sim)==a.day and _sim.minutes>=a.start+90):
		_line("没赶上也没关系，捎张字条再约一天吧。")
	else:_line("到时让"+_sim.HEROES[a.host]+"在一楼客厅迎客。")
	var row:HBoxContainer=_ui.bar(_ui.content)
	_button(row,"延后一天","later")
	_button(row,"取消茶约","cancel")

func _act(serial:int,action:String,value:int)->void:
	if serial!=_serial or _ui.page!=Tea.PAGE or _sim.days.tea!=_tea:return
	if _key()!=_context:
		_ui.rebuild()
		return
	var ok:=false
	match action:
		"step":
			_step=value
			_reply=""
			_ui.rebuild()
			return
		"chat":ok=_tea.chat(_sim)
		"choose":ok=_tea.choose(_sim,value)
		"taste":ok=_tea.taste(_sim)
		"begin":
			_round=_tea.begin_help(_sim)
			ok=_round!=null
		"pour":
			if not _round or not Tea.counter(_sim):return
			_round.pour(value*.01)
			ok=true
		"stop":
			_round=null
			ok=true
		"finish":
			ok=_tea.help(_sim,_round)
			if ok:_round=null
		"place":ok=_tea.place(_sim,value)
		"invite":ok=_tea.invite(_sim,value==1)
		"host":ok=_tea.host(_sim)
		"later","cancel":ok=_tea.change(_sim,action=="later")
	if ok and action=="host":
		_reply=""
		_ui.show_page("")
		return
	if ok:_step=0
	_reply=("" if action in ["begin","pour","stop"] else _tea.message) if ok else _tea.error
	_ui.rebuild()
