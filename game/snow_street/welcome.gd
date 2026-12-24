extends RefCounted
## 只在第一次正式启动和玩家主动从「时光」打开时出现。读游戏档不改这里的偏好。
const CARD=preload("res://snow_street/player_card.gd")
var game
var panel
var saved_ui:=true
var first:=false
var offline:=false
var first_view:={}
var active:bool:
	get:return is_instance_valid(panel)

func setup(app,regular:bool)->void:
	game=app
	if not regular:return
	game.stats.setup(app)
	if game.stats.ask:open(true)

func open(start:=false)->void:
	if active:return
	if not game.stats.owner:game.stats.setup(game)
	panel=CARD.new()
	game.add_child(panel)
	first=start
	offline=false
	saved_ui=game.ui.visible
	game.ui.hide()
	game.clear_gesture()
	game.held.clear()
	game.pointing=false
	game.navigating=false
	game.interrupt_moment()
	if first:
		game.tale.frame(0.)
		if game.tale.guiding() and game.tale.st.key=="paper" and game.tale.st.line==0:
			var cam:Camera3D=game.camera
			first_view={"pose":cam.transform,"fov":cam.fov,"h":cam.h_offset,"v":cam.v_offset}
			panel.paper_placed.connect(_frame_card)
	var s=game.stats
	panel.present(game,s.suggested() if s.local_id.is_empty() else s.local_id,s.allowed and not s.ask,first,not s.endpoint.is_empty())
	panel.dice.pressed.connect(shuffle)
	panel.enter.pressed.connect(submit)
	panel.cancel.pressed.connect(dismiss)
	panel.edit.text_submitted.connect(typed)
	panel.edit.text_changed.connect(changed)
	panel.edit.max_length=16
	panel.edit.focus_entered.connect(select_suggestion)

# 只在新故事登记时临时挪开镜头。缩放、展开说明时均从原始构图算，避免累积偏移。
func _frame_card(bounds:Rect2)->void:
	if first_view.is_empty() or not active:return
	_restore_camera()
	game.title.card_frame(game,bounds)

func _restore_camera()->void:
	if first_view.is_empty():return
	var cam:Camera3D=game.camera
	cam.transform=first_view.pose
	cam.fov=first_view.fov
	cam.h_offset=first_view.h
	cam.v_offset=first_view.v

func select_suggestion()->void:
	if not active:return
	var value:String=panel.edit.text
	# 鼠标释放会再次移动插入点，等这一轮点击处理完再选中建议名字。
	if first and value!="":panel.edit.select_all.call_deferred()

func changed(_new_text:String)->void:
	if not active or offline:return
	panel.warning.text=""

func typed(_new_text:String)->void:
	submit()

func shuffle()->void:
	if not active:return
	var value:String=game.stats.suggested()
	while value==panel.edit.text:value=game.stats.suggested()
	panel.edit.text=value
	changed(value)

func dismiss()->void:
	if not first:close()

func submit()->void:
	if not active:return
	if offline:
		close()
		return
	var name:String=panel.edit.text.strip_edges()
	if not panel.opt.button_pressed and game.stats.allowed and not game.stats.valid_name(name):
		name=game.stats.local_id
	if not game.stats.valid_name(name):
		panel.warning.text="用 2 到 16 个字，中文、字母、数字、横线或下划线都行。"
		return
	var share:bool=panel.opt.button_pressed
	if game.stats.configure(name,share)!=OK:
		panel.warning.text=game.stats.warning if game.stats.warning!="" else "没能保存这次选择，本次先离线玩。"
		offline=true
		panel.opt.button_pressed=false
		panel.opt.disabled=true
		panel.enter.text="离线继续"
		return
	close()

func close()->void:
	if not active:return
	_restore_camera()
	first_view.clear()
	panel.hide()
	panel.queue_free()
	panel=null
	game.ui.visible=saved_ui
	if game.stats.warning!="":game.ui.notice(game.stats.warning)
	game.held.clear()
	game.clear_gesture()
	if not first and game.ui.page=="时光":game.ui.rebuild()
	var s=game.sim.days.tale
	game.stats.reach(s.ORDER.find(s.key)+1)
	game._update_view()
	game.ui.render()
