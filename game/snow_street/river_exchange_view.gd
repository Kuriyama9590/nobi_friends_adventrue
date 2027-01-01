extends Control
## 河畔交换盒的两只原便当盒视图。只读取当前便当与选格状态，规则结算仍由 river_exchange.gd 负责。
const Tray=preload("res://snow_street/kitchen_tray.gd")
const Icons=preload("res://snow_street/daily_icons.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Letters=preload("res://snow_street/journal_letters.gd")
const INK:="2b565c"
const SLOT_COUNT:=3

class BoxUi extends RefCounted:
	var phone:=false
	var content:Control
	var real_ui

	func label(parent:Node,text:String,pt:int=16,color:String="685745")->Label:
		return real_ui.label(parent,text,pt,color)

class BoxHost extends RefCounted:
	var _ui:BoxUi
	var _book
	var Book:Dictionary
	var Recipes

	func _caption(entry:Dictionary)->String:
		var result:Dictionary=Recipes.resolve(entry.plan)
		return result.dish if entry.get("title","")=="" else entry.title+" · "+result.dish

var player_box
var partner_box
var player_slot:=-1
var partner_slot:=-1
var gesture_player:=false
var gesture_partner:=false
var phase:="pick"

var _ui
var _partner_name:=""
var _player_label:Label
var _partner_label:Label
var _player_cue:Control
var _partner_cue:Control
var _clock:=0.
var _on_leave:=Callable()
var _left_done:=false

func mount(ui,kitchen,player:int,partner:int,own_slot:int,staff_slot:int,phase_name:String,on_leave:=Callable())->void:
	_ui=ui
	_partner_name=ui.game.sim.HEROES[partner]
	player_slot=own_slot if own_slot in range(SLOT_COUNT) else -1
	partner_slot=staff_slot if staff_slot in range(SLOT_COUNT) else -1
	phase=phase_name
	gesture_player=player_slot>=0
	gesture_partner=partner_slot>=0
	_on_leave=on_leave
	name="RiverExchangeView"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	custom_minimum_size=Vector2(0.,222. if ui.phone else 198.)
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui.content.add_child(self)
	var proxy:=BoxUi.new()
	proxy.phone=ui.phone
	proxy.content=self
	proxy.real_ui=ui
	var host:=BoxHost.new()
	host._ui=proxy
	host._book=kitchen
	host.Book={"SLOT_NAMES":kitchen.SLOT_NAMES}
	host.Recipes=Recipes
	var player_kind:=_box_kind(kitchen,ui.game.sim.selected)
	var partner_kind:=_box_kind(kitchen,partner)
	player_box=_box(host,kitchen,ui.game.sim.selected,player_kind,player_slot,"PlayerExchangeBox")
	partner_box=_box(host,kitchen,partner,partner_kind,partner_slot,"PartnerExchangeBox")
	_player_label=Letters.label(self,ui,"你的便当",15,INK,true)
	_partner_label=Letters.label(self,ui,_partner_name+" 的便当",15,INK,true)
	for label in [_player_label,_partner_label]:
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode=TextServer.AUTOWRAP_OFF
		label.clip_text=true
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_player_cue=_cue("PlayerGesture","便当",gesture_player)
	_partner_cue=_cue("PartnerGesture","伙伴",gesture_partner)
	resized.connect(_layout)
	_layout()
	set_process(true)

func _box_kind(kitchen,who:int)->String:
	var found:=""
	for parcel:Dictionary in kitchen.packs:
		if parcel.get("who",-1)!=who or parcel.get("box","") not in ["竹编盒","兔耳盒"] or parcel.has("place"):
			continue
		if found=="":found=parcel.box
		elif found!=parcel.box:return ""
	return found

func _box(host:BoxHost,kitchen,who:int,kind:String,active:int,node_name:String)->Control:
	var items:Dictionary={}
	for parcel:Dictionary in kitchen.packs:
		if parcel.get("who",-1)!=who or parcel.get("box","")!=kind or parcel.has("place"):
			continue
		if parcel.get("slot",-1) in range(SLOT_COUNT):
			items[int(parcel.slot)]=int(parcel.id)
	var box:Control=Tray.new()
	box.mount(host,kind,items,{},active,Callable(),kitchen.box_pieces(who,kind))
	box.name=node_name
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	# 原便当盒组件默认按厨房整页留出 270/244 高；交换页只给盒图一格空间。
	# 清掉组件的最小高度，否则 Godot 会拒绝下方的实际尺寸，菜名会溢出到操作文字上。
	box.custom_minimum_size=Vector2.ZERO
	box.resized.connect(_settle_box.bind(box))
	return box

func _cue(node_name:String,icon_kind:String,visible_now:bool)->Control:
	var cue:=Control.new()
	cue.name=node_name
	cue.mouse_filter=Control.MOUSE_FILTER_IGNORE
	cue.size=Vector2(42.,42.)
	cue.pivot_offset=cue.size*.5
	cue.z_index=6
	add_child(cue)
	var icon:=Icons.new()
	icon.attach(cue,icon_kind,34.,4.,.5,true)
	cue.visible=visible_now
	return cue

func _layout()->void:
	if not is_instance_valid(player_box) or not is_instance_valid(partner_box) or size.x<2.:
		return
	var gap:=8. if _ui.phone else 12.
	var width:=maxf(72.,(size.x-gap)*.5)
	var top:=27.
	var height:=maxf(128.,size.y-top-2.)
	player_box.position=Vector2(0.,top)
	player_box.size=Vector2(width,height)
	partner_box.position=Vector2(width+gap,top)
	partner_box.size=Vector2(width,height)
	player_box._place()
	partner_box._place()
	_settle_box(player_box)
	_settle_box(partner_box)
	var label_h:=24.
	_player_label.position=Vector2(0.,0.)
	_player_label.size=Vector2(width,label_h)
	_partner_label.position=Vector2(width+gap,0.)
	_partner_label.size=Vector2(width,label_h)
	_place_cue(_player_cue,player_box,player_slot)
	_place_cue(_partner_cue,partner_box,partner_slot)

func _settle_box(box:Control)->void:
	if not is_instance_valid(box):return
	var labels:Array=box.get("_labels")
	var cells:Array=box.get("_cells")
	if labels.size()!=SLOT_COUNT or cells.size()!=SLOT_COUNT or box.size.x<60.:return
	var margin:=2.
	var gap:=1.
	var base_size:=int(labels[0].get_theme_font_size("font_size"))
	var font_size:=base_size
	var widths:Array[float]=[]
	var total:=0.
	while true:
		widths.clear()
		total=0.
		for node in labels:
			var caption:=node as Label
			var font:Font=caption.get_theme_font("font")
			var natural:=font.get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
			var width:=minf(box.size.x,ceilf(natural)+4.)
			widths.append(width)
			total+=width
		if total+(labels.size()-1)*gap+margin*2.<=box.size.x or font_size<=10:break
		font_size-=1
	var available:=maxf(1.,box.size.x-margin*2.-(labels.size()-1)*gap)
	if total>available:
		var fit:=available/total
		total=0.
		for i in widths.size():
			widths[i]*=fit
			total+=widths[i]
	var order:=[1,0,2]
	order.sort_custom(func(a:int,b:int)->bool:
		var ca:Control=cells[a]
		var cb:Control=cells[b]
		return ca.position.x+ca.size.x*.5<cb.position.x+cb.size.x*.5)
	var lefts:Array[float]=[]
	lefts.resize(SLOT_COUNT)
	for pos in SLOT_COUNT:
		var slot:int=order[pos]
		var cell:Control=cells[slot]
		var wanted:=cell.position.x+cell.size.x*.5-widths[slot]*.5
		if pos==0:lefts[slot]=maxf(margin,wanted)
		else:
			var previous:int=order[pos-1]
			lefts[slot]=maxf(wanted,lefts[previous]+widths[previous]+gap)
	var last_slot:int=order[SLOT_COUNT-1]
	var right_limit:=box.size.x-margin
	if lefts[last_slot]+widths[last_slot]>right_limit:
		lefts[last_slot]=right_limit-widths[last_slot]
	for pos in range(SLOT_COUNT-2,-1,-1):
		var slot:int=order[pos]
		var following:int=order[pos+1]
		lefts[slot]=minf(lefts[slot],lefts[following]-gap-widths[slot])
	if lefts[order[0]]<margin:
		lefts[order[0]]=margin
		for pos in range(1,SLOT_COUNT):
			var slot:int=order[pos]
			var previous:int=order[pos-1]
			lefts[slot]=maxf(lefts[slot],lefts[previous]+widths[previous]+gap)
	for i in SLOT_COUNT:
		var caption:=labels[i] as Label
		caption.add_theme_font_size_override("font_size",font_size)
		caption.clip_text=true
		caption.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
		caption.position=Vector2(lefts[i],box.size.y-caption.size.y)
		caption.size=Vector2(widths[i],caption.size.y)

func _place_cue(cue:Control,box:Control,slot:int)->void:
	if not is_instance_valid(cue) or not is_instance_valid(box) or slot not in range(SLOT_COUNT):
		return
	var cells:Array=box.get("_cells")
	if slot>=cells.size():
		return
	var cell:Control=cells[slot]
	var center:Vector2=box.get_transform()*cell.get_transform()*(cell.size*.5)
	cue.position=center-cue.size*.5

func _refresh_cues()->void:
	_place_cue(_player_cue,player_box,player_slot)
	_place_cue(_partner_cue,partner_box,partner_slot)

func _process(delta:float)->void:
	if _ui==null or not is_instance_valid(_ui) or _ui.page!="河畔时光":
		_leave()
		return
	_refresh_cues()
	_clock+=delta
	if is_instance_valid(_player_cue):
		var pulse:=.5+.5*sin(_clock*3.1)
		_player_cue.scale=Vector2.ONE*(1.+.055*pulse) if _player_cue.visible else Vector2.ONE
		_player_cue.modulate.a=.9+.1*pulse if _player_cue.visible else 1.
	if is_instance_valid(_partner_cue):
		var pulse:=.5+.5*sin(_clock*3.8+PI*.5)
		_partner_cue.scale=Vector2.ONE*(1.+.055*pulse) if _partner_cue.visible else Vector2.ONE
		_partner_cue.modulate.a=.9+.1*pulse if _partner_cue.visible else 1.

func _exit_tree()->void:
	if not _left_done and _on_leave.is_valid():
		_left_done=true
		_on_leave.call()

func _leave()->void:
	if _left_done:return
	_left_done=true
	if _on_leave.is_valid():_on_leave.call()
	queue_free()
