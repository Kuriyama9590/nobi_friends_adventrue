extends Control

## 只操作草稿。通过“住进来”才进存档，离开、返回键均可放弃本轮改动。
const H = preload("res://christmas/hearth.gd")
var game: Node3D
var house: H
var draft: Dictionary
var original: Dictionary
var history := []
var future := []
var prior := {}
var index := -1
var page := 0
var dragging := false
var offset := Vector2.ZERO
var status := Label.new()
var palette := VBoxContainer.new()
var actions := HBoxContainer.new()
var modes := HBoxContainer.new()
var hint := ""
var invalid := ""
const Bundles = preload("res://christmas/bundles.gd")
var kits := Bundles.new()
var resize_menu := false
var new_room := false

func _ready() -> void:
	size = Vector2(1280,800)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(status)
	status.add_theme_font_size_override("font_size",20)
	status.add_theme_color_override("font_color",Color("fff4d4"))
	status.add_theme_stylebox_override("normal",game._panel("163c3ff8",15,17))
	status.position = Vector2(18,17)
	status.mouse_filter = MOUSE_FILTER_IGNORE
	for box in [palette,actions,modes]:
		add_child(box)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation",9)
		box.mouse_filter = MOUSE_FILTER_IGNORE
	modes.position = Vector2(540,14)
	modes.size = Vector2(724,53)
	actions.position = Vector2(0,722)
	actions.size = Vector2(1280,58)
	palette.position = Vector2(1090,98)
	palette.size = Vector2(172,543)
	hide()

func begin(fresh: bool) -> void:
	house = game.memory.home
	original = house.area()
	draft = original.duplicate(true)
	new_room = fresh
	page = [0,2,1,4,3,5][house.current]
	resize_menu = false
	index = -1
	history.clear()
	future.clear()
	show()
	game.mode = "decorate"
	game._refresh()
	game.cast.hide()
	game._rebuild(draft)
	display()
	update_ui()

func display() -> void:
	var span := house.bounds(draft)
	var camera: Camera3D = game.camera
	camera.rotation = Vector3(-1.02,0,0)
	camera.size = maxf(span.x*1.27,(span.y*.85+1.55)*2.07)
	camera.position = Vector3(span.x*.5+camera.size*.079,.65,span.y*.5)+camera.basis.z*15.
	camera.size *= game.width_ratio()
	queue_redraw()

func _draw() -> void:
	var size_m := house.bounds(draft)
	for axis in 2:
		for i in int(size_m[axis]*2.)+1:
			var a := Vector2.ZERO
			a[axis] = i*.5
			var b := a
			b[1-axis] = size_m[1-axis]
			draw_line(_project(a),_project(b),Color(1,.96,.82,.34 if i%2==0 else .17),1.4,true)
	if index<0: return
	var box := house.footprint(draft.items[index])
	var frame := PackedVector2Array([_project(box.position),_project(Vector2(box.end.x,box.position.y)),_project(box.end),_project(Vector2(box.position.x,box.end.y)),_project(box.position)])
	var color := Color("ff5264") if invalid else Color("69ffdc")
	draw_colored_polygon(frame,Color(color,.19))
	draw_polyline(frame,Color("12363b"),6.,true)
	draw_polyline(frame,color,3.5,true)
	for pt in frame:
		draw_circle(pt,6,Color("15403e"))
		draw_circle(pt,4,color)

func _project(p: Vector2) -> Vector2:
	return game.camera.unproject_position(Vector3(p.x,.033,p.y))-game.hud.offset

func button(bar: Container, label: String, action: Callable, chosen:=false) -> void:
	var widget: Button = game._button(bar,label,action,chosen)
	widget.custom_minimum_size.y = 54

func update_ui() -> void:
	for bar in [modes,actions,palette]:
		for child in bar.get_children():
			bar.remove_child(child)
			child.queue_free()
	if index<0 and resize_menu:
		for i in H.SIZES.size():
			var extent: Vector2 = H.SIZES[i]
			button(actions,"%d × %d 米" % [extent.x,extent.y],resize_to.bind(i),draft.size==i)
		button(actions,"返回",toggle_sizes)
		button(modes,"完成",toggle_sizes,true)
	elif index<0:
		button(modes,"房间大小",toggle_sizes)
		button(modes,"墙纸",finish.bind("wall"))
		button(modes,"挂件",finish.bind("trim"))
		button(modes,"地板",finish.bind("floor"))
		button(modes,"住进来",save,true)
		button(modes,"放弃",cancel)
		for i in H.CATEGORIES.size(): button(actions,H.CATEGORIES[i],catalog.bind(i),page==i)
		if history: button(actions,"撤销",undo.bind(false))
		if future: button(actions,"重做",undo.bind(true))
		button(palette,"添一套",bundle,true)
		for kind in H.GROUPS[page]:
			button(palette,"＋ "+H.CATALOG[kind][0],add_piece.bind(kind))
	else:
		button(modes,"放好",settle,true)
		button(modes,"取消",restore)
		button(actions,"旋转  R",rotate_piece)
		var shades: Array = ["雪花","松树","星光","甜心"] if draft.items[index].kind==4 else H.TINTS
		button(actions,"配色 · "+shades[draft.items[index].tone],repaint)
		if draft.items[index].kind>=5:
			button(actions,"复制",duplicate_piece)
			button(actions,"收起",remove_piece)
		for pair in [["上移",Vector2.UP],["左移",Vector2.LEFT],["右移",Vector2.RIGHT],["下移",Vector2.DOWN]]:
			button(palette,pair[0],nudge.bind(pair[1]))
	update_status()

func update_status() -> void:
	var span := house.bounds(draft)
	var heading := "%s  %d × %d 米" % [H.NAMES[house.current],span.x,span.y]
	if index>=0:
		var item: Dictionary = draft.items[index]
		invalid = house.error(draft,index)
		if not invalid: invalid = game.layout_problem(draft)
		heading = H.CATALOG[item.kind][0]+"   ·   "+(invalid if invalid else "点地摆放，也能拖动")
	else:
		invalid = ""
		heading += "   ·   点家具挪动，右侧添新物"
	status.text = hint if hint else heading
	status.reset_size()
	queue_redraw()

func catalog(value: int) -> void:
	hint = ""
	page = value
	update_ui()

func remember(state: Dictionary) -> void:
	history.append(state)
	if history.size()>30: history.pop_front()
	future.clear()

func undo(redo: bool) -> void:
	var source := future if redo else history
	if not source: return
	if redo: history.append(draft)
	else: future.append(draft)
	draft = source.pop_back()
	hint = ""
	refresh()

func refresh() -> void:
	index = -1
	dragging = false
	game._rebuild(draft)
	display()
	update_ui()

func finish(key: String) -> void:
	remember(draft.duplicate(true))
	draft[key] = (draft[key]+1)%4
	hint = {"trim":H.TRIMS,"floor":H.FLOORS,"wall":H.WALLS}[key][draft[key]]+"   ·   点「住进来」保存"
	refresh()

func bundle() -> void:
	var before := draft.duplicate(true)
	var total := kits.fill(house,draft,game.layout_problem)
	if total>0:
		remember(before)
		hint = Bundles.TITLES[house.current]+"  ·  新增 %d 件，可撤销" % total
	else:
		hint = "这套已经配齐或空间不足，可手动添置"
	refresh()

func toggle_sizes() -> void:
	resize_menu = not resize_menu
	hint = "选好尺寸后点完成，已有家具会随墙移动" if resize_menu else ""
	update_ui()

func resize_next() -> void:
	resize_to((draft.size+1)%4)

func resize_to(which: int) -> void:
	if which==draft.size: return
	var copy := house.expand(draft,which)
	if not house.valid(copy,house.current):
		hint = "家具放不下，先挪动或收起几件吧"
		update_status()
		return
	hint = ""
	remember(draft)
	draft = copy
	refresh()

func pick(i: int) -> void:
	if i<0: return
	prior = draft.duplicate(true)
	index = i
	hint = ""
	update_ui()

func add_piece(kind: int, tone:=0, turn:=0) -> void:
	if draft.items.size()>=H.LIMIT:
		hint = "这间屋已放满，先收起一件吧"
		update_status()
		return
	prior = draft.duplicate(true)
	index = draft.items.size()
	var span := house.bounds(draft)
	var item := house.piece(kind,span/2,tone)
	item.turn = turn
	draft.items.append(item)
	# 由内向外找空地，新添的小件尽量落在视野中间。
	var best := INF
	for y in range(2,int(span.y*4)):
		for x in range(2,int(span.x*4)):
			var pt := Vector2(x,y)*.25
			var distance := pt.distance_squared_to(span*.5)
			if distance>=best: continue
			var at: Vector2 = item.at
			item.at = pt
			if house.error(draft,index): item.at = at
			else: best = distance
	hint = ""
	game.room.refresh(index)
	update_ui()

func rotate_piece() -> void:
	var item: Dictionary = draft.items[index]
	item.turn = (item.turn+1)%4
	move(item.at)

func repaint() -> void:
	var item: Dictionary = draft.items[index]
	item.tone = (item.tone+1)%4
	game.room.refresh(index)
	update_ui()

func nudge(direction: Vector2) -> void:
	move(draft.items[index].at+direction*.1)

func move(point: Vector2) -> void:
	hint = ""
	var item: Dictionary = draft.items[index]
	var margin := house.footprint(item).size*.5
	item.at = point.snapped(Vector2(.05,.05)).clamp(margin,house.bounds(draft)-margin)
	game.room.place(index)
	update_status()

func restore() -> void:
	draft = prior
	hint = ""
	refresh()

func remove_piece() -> void:
	if draft.items[index].kind<5: return
	draft.items.remove_at(index)
	remember(prior)
	hint = ""
	refresh()

func duplicate_piece() -> void:
	var item: Dictionary = draft.items[index]
	if settle(): add_piece(item.kind,item.tone,item.turn)

func settle() -> bool:
	if invalid: return false
	remember(prior)
	index = -1
	dragging = false
	hint = ""
	update_ui()
	return true

func save() -> void:
	if index>=0: return
	hint = game.layout_problem(draft)
	if hint:
		update_status()
		return
	house.rooms[house.current] = draft
	var previous: int = house.stamps.get("build",0)
	game.mark("build")
	if not game.memory.save_to(game.save_path):
		house.rooms[house.current] = original
		if previous: house.stamps["build"] = previous
		else: house.stamps.erase("build")
		game.room.hang_charms()
		hint = "没有写入存档，布置还在，请检查空间"
		update_status()
		return
	exit_editor()

func cancel() -> void:
	if resize_menu:
		toggle_sizes()
		return
	if index>=0:
		restore()
		return
	if new_room:
		house.rooms.erase(house.current)
		house.current = game.previous_room
	exit_editor()

func exit_editor() -> void:
	hide()
	game.cast.show()
	game._enter_room()

func pointer(event: InputEvent) -> void:
	if resize_menu: return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		dragging = event.pressed
		if not dragging: return
		var p: Vector2 = game.ground(event.position)
		if index<0:
			pick(game.pick(event.position))
			if index>=0: offset = draft.items[index].at-p
		else:
			offset = Vector2.ZERO
			move(p)
	elif event is InputEventMouseMotion and dragging and index>=0:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT: dragging = false
		else: move(game.ground(event.position)+offset)

func keyboard(key: int) -> void:
	if key==KEY_ESCAPE: cancel()
	elif index<0:
		if key==KEY_ENTER: save()
		elif key==KEY_Z: undo(false)
	elif key==KEY_R: rotate_piece()
	elif key==KEY_ENTER: settle()
	elif key==KEY_DELETE: remove_piece()
	elif key in [KEY_UP,KEY_LEFT,KEY_RIGHT,KEY_DOWN]:
		nudge({KEY_UP:Vector2.UP,KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_DOWN:Vector2.DOWN}[key])
