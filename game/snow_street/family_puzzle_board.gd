extends GridContainer
## 保留按钮焦点与滚动位置。换两块只更新格子，不重建整张手帐。
const Print=preload("res://snow_street/family_puzzle_print.gd")
var cells:Array[Button]=[]
var cards:Array[Print]=[]
var marks:Array[Control]=[]
var order:Array=[]
var first:=-1
var advice:Array=[]
var play:Callable
var quiet:=false
var handmade:=false

class Edge extends Control:
	var state:=""
	var correct:=false
	var focused:=false
	var piece:=-1
	var across:=0
	var rows:=0
	const THREADS:=[Color("b94c55"),Color("2b806c"),Color("85619c")]

	# 画在裁口上的半枚纸扣。相邻两片的颜色与位置成对，留白再多也有线索。
	func _button(at:Vector2,tone:int)->void:
		var r:=clampf(minf(size.x,size.y)*.086,6.,10.)
		draw_circle(at,r+1.,Color("733d3344"),true,-1.,true)
		draw_circle(at,r,Color("fff5db"),true,-1.,true)
		draw_circle(at,r-1.8,THREADS[tone],true,-1.,true)
		draw_circle(at,r*.42,Color("fff5db"),false,1.,true)

	func _cuts()->void:
		var col:=piece%across
		var row:=piece/across
		var x:=size.x*lerpf(.24,.76,float(col)/(across-1))
		var y:=size.y*lerpf(.29,.71,float(row)/(rows-1))
		if col>0:_button(Vector2(0,y),col-1)
		if col<across-1:_button(Vector2(size.x,y),col)
		if row>0:_button(Vector2(x,0),row-1)
		if row<rows-1:_button(Vector2(x,size.y),row)

	func _draw()->void:
		if piece>=0:_cuts()
		if state!="" or focused:
			var color:Color={"":Color("fffbdf"),"first":Color("ffc553"),"hint":Color("aff3d3")}[state]
			var rect:=Rect2(Vector2.ZERO,size)
			draw_rect(rect.grow(-3.5),Color("56393d"),false,6.)
			draw_rect(rect.grow(-3.5),color,false,4.)
			if state=="hint":
				for x in range(10,int(size.x)-7,13):
					draw_circle(Vector2(x,9),1.55,Color("265b4e"))
		if correct:
			var p:=Vector2(size.x-14,14)
			draw_circle(p,10,Color("fffae4"),true,-1.,true)
			draw_circle(p,8.5,Color("30705c"),true,-1.,true)
			draw_polyline(PackedVector2Array([p+Vector2(-4,0),p+Vector2(-1,3),p+Vector2(5,-4)]),Color.WHITE,2.,true)

func install(parent:Control,board:Dictionary,texture:Texture2D,action:Callable,phone:bool,motion_off:bool,snow_card:Dictionary={})->void:
	name="PuzzleBoard"
	play=action
	quiet=motion_off
	order=board.pieces.duplicate()
	handmade=board.has("work")
	columns=3 if order.size()==6 else 4
	var lines:int=order.size()/columns
	custom_minimum_size=Vector2(0,364 if phone else 269)
	add_theme_constant_override("h_separation",3)
	add_theme_constant_override("v_separation",3)
	parent.add_child(self)
	for slot in order.size():
		var button:=Button.new()
		button.name="Piece"+str(slot)
		button.clip_contents=true
		button.mouse_filter=Control.MOUSE_FILTER_PASS
		button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.size_flags_vertical=Control.SIZE_EXPAND_FILL
		button.focus_mode=Control.FOCUS_ALL
		for look in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
			button.add_theme_stylebox_override(look,StyleBoxEmpty.new())
		add_child(button)
		var art:=Print.new()
		art.install(button,board.scene,texture,columns,lines,snow_card)
		art.piece=order[slot]
		var edge:=Edge.new()
		edge.name="Border"
		edge.across=columns
		edge.rows=lines
		edge.mouse_filter=Control.MOUSE_FILTER_IGNORE
		button.add_child(edge)
		edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.pressed.connect(_pick.bind(slot))
		button.focus_entered.connect(_highlight.bind(slot))
		button.focus_exited.connect(_highlight.bind(slot))
		button.mouse_entered.connect(_highlight.bind(slot))
		button.mouse_exited.connect(_highlight.bind(slot))
		cells.append(button)
		cards.append(art)
		marks.append(edge)
	for slot in order.size():
		var button:=cells[slot]
		for dir in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
			var next:int=slot+{SIDE_LEFT:-1,SIDE_RIGHT:1,SIDE_TOP:-columns,SIDE_BOTTOM:columns}[dir]
			if next>=0 and next<order.size() and (dir in [SIDE_TOP,SIDE_BOTTOM] or next/columns==slot/columns):
				button.set_focus_neighbor(dir,button.get_path_to(cells[next]))
		_highlight(slot)

func _highlight(slot:int)->void:
	var mark:Edge=marks[slot]
	var cell:=cells[slot]
	mark.state="first" if first==slot else ("hint" if slot in advice else "")
	mark.correct=order[slot]==slot
	if handmade:mark.piece=order[slot]
	mark.focused=cell.has_focus() or cell.is_hovered()
	cell.accessibility_name="第 %d 行，第 %d 列"%[1+int(slot/columns),1+slot%columns]
	if mark.correct:cell.accessibility_name+="，已归位"
	if mark.state=="first":cell.accessibility_name+="，已选中"
	if mark.state=="hint":cell.accessibility_name+="，伙伴提示"
	mark.queue_redraw()

func hint(pair:Array)->void:
	first=-1
	advice=pair
	for i in order.size():_highlight(i)

func _pick(slot:int)->void:
	if not is_inside_tree():return
	if first==-1 or first==slot:
		first=slot if first==-1 else -1
		for i in order.size():_highlight(i)
		return
	var previous:=first
	first=-1
	advice=[]
	if not play.call(previous,slot) or not is_inside_tree():return
	var item:int=order[slot]
	order[slot]=order[previous]
	order[previous]=item
	for i in order.size():
		_highlight(i)
		if i!=slot and i!=previous:continue
		cards[i].piece=order[i]
		cards[i].queue_redraw()
		if not quiet:
			cards[i].modulate=Color("fff3c1")
			cards[i].create_tween().tween_property(cards[i],"modulate",Color.WHITE,.24)
