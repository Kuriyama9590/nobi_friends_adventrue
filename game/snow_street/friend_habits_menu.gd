extends RefCounted
const Habits=preload("res://snow_street/friend_habits.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Faces=preload("res://snow_street/badges.res")
const Diary=preload("res://snow_street/family_diary.gd")
var shortcut:Button
var last_page:=""
var current_id:=-1
var current_running:=false
var current_ready:=false
var actor:=-1
var note:=""
var more:=false
var offer_id:=-1
var accept_button:Button
var weather_label:Label
var mood_label:Label
var invitation_hint:Label
var weather_card:=-1

# 复用手帐头像图集。姓名和肖像在同一个触控区域，滑动仍交给原滚动框。
static func portrait(ui,row:HBoxContainer,i:int,title:String,fn:Callable,active:bool)->void:
	var button:Button=ui.button(row,title,fn,active,15)
	var image:=AtlasTexture.new()
	image.atlas=Faces
	image.region=Rect2(i*192,0,192,192)
	image.filter_clip=true
	button.icon=image
	button.expand_icon=true
	button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
	button.add_theme_constant_override("icon_max_width",60 if ui.phone else 44)
	button.custom_minimum_size.y=118 if ui.phone else 88
	for state in ["normal","hover","pressed"]:
		var tile:StyleBoxFlat=button.get_theme_stylebox(state).duplicate()
		tile.set_corner_radius_all(10)
		tile.content_margin_left=3
		tile.content_margin_right=3
		tile.content_margin_top=6
		tile.content_margin_bottom=6
		if state=="normal" and not active:tile.bg_color=Color("f3eadb")
		button.add_theme_stylebox_override(state,tile)

static func card(ui)->VBoxContainer:
	var panel:=PanelContainer.new()
	var paper:StyleBoxFlat=ui.style("f4ebdb",16)
	paper.set_corner_radius_all(12)
	paper.content_margin_top=14
	paper.content_margin_bottom=14
	panel.add_theme_stylebox_override("panel",paper)
	ui.content.add_child(panel)
	var body:=VBoxContainer.new()
	body.add_theme_constant_override("separation",8)
	panel.add_child(body)
	return body

func _fold(ui)->void:
	more=not more
	ui.rebuild()

func _show(ui)->void:
	if ui.page=="" and Habits.enabled(ui.sim):ui.show_page("伙伴心情")

# 平时只在菜单下沿留一个入口。邀请或行动结束后自动收起，不弹窗，不暂停。
func hud(ui)->void:
	var sim=ui.sim
	if not Habits.enabled(sim):
		if is_instance_valid(shortcut):shortcut.hide()
		return
	var habits=sim.days.habits
	var invite:Dictionary=habits.invite
	var id:int=invite.get("id",-1)
	var show_invite:bool=not invite.is_empty() and sim.time>=invite.start
	var running:bool=habits._pair_running()
	if ui.page=="伙伴心情" and (last_page!=ui.page or current_id!=id or current_running!=running or current_ready!=show_invite):
		last_page=ui.page
		current_id=id
		ui.rebuild()
	elif ui.page=="伙伴心情" and is_instance_valid(weather_label):
		if not invite.is_empty() and is_instance_valid(accept_button):
			accept_button.disabled=not habits.can_accept(sim)
		_refresh_hint(sim)
		var card_id:int=sim.days.snow_card(sim.minutes)
		if weather_card!=card_id:
			weather_card=card_id
			var profile:Dictionary=habits.profile(sim,actor)
			mood_label.text=profile.mood+"　·　"+profile.status
		var text:String=Choices.WEATHER[card_id]+"　·　"+sim.clock_text()
		if weather_label.text!=text:weather_label.text=text
	elif ui.page!="伙伴心情":last_page=""
	if not is_instance_valid(shortcut):
		shortcut=ui.button(ui,"",_show.bind(ui),true,16)
		shortcut.name="FriendHabits"
		shortcut.hide()
		if ui.phone:
			shortcut.add_theme_font_size_override("font_size",24)
			shortcut.custom_minimum_size.y=72.
	var game=ui.game
	var visible:bool=ui.visible and ui.page=="" and not ui.expanded and not ui.invite_button.visible and not game.snapping and not game.confirming_save() and not game.arcade.active and not game.yard.active and not game.eve.active and not game.workshop.active and not game.fitting.active and not game.outing.active and sim.days.duet.action=="" and sim.days.night.active<0 and sim.story<=0. and not sim.meeting
	shortcut.visible=visible and (show_invite or running)
	if not shortcut.visible:return
	var text:String=sim.HEROES[invite.lead]+" 有个邀请" if show_invite else "伙伴心情 · 正在一起玩"
	if text!=shortcut.text:
		shortcut.text=text
		shortcut.reset_size()
	shortcut.position=ui.compact.position+Vector2(0.,ui.compact.size.y+9.)

func _respond(ui,choice:String,id:int)->void:
	if ui.page!="伙伴心情":return
	var habits=ui.sim.days.habits
	if not habits.respond(ui.sim,choice,id):
		note="等两只都有空再出发吧。"
		ui.rebuild()
		return
	note=""
	if choice=="accept":ui.show_page("")
	else:ui.rebuild()

func _cancel(ui,id:int)->void:
	if ui.page!="伙伴心情":return
	if ui.sim.days.habits.cancel(ui.sim,id):
		note="已经停下来了。"
		ui.rebuild()

func _select(ui,i:int)->void:
	actor=i
	more=false
	ui.rebuild()

func _line(ui,text:String,color:="304e46",size:=17,parent:Node=null)->Label:
	var label:Label=ui.label(parent if parent!=null else ui.content,text,size,color)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

func _refresh_hint(sim)->void:
	if not is_instance_valid(invitation_hint):return
	var habits=sim.days.habits
	var invite:Dictionary=habits.invite
	var hint:=""
	if not invite.is_empty():
		if sim.time<invite.start:
			hint="约好稍后再问，还有 %d 分钟。"%ceili(invite.start-sim.time)
		elif sim.pace<=0.:
			hint="时间暂停了，继续后就能答应。"
		elif sim.manual:
			hint="等放下手里的事，再一起出发吧。"
	elif habits.count>=Habits.MAX_OFFERS:
		hint="今晚就随自己高兴玩吧，明天再相约。"
	elif sim.minutes<Habits.OFFER_FROM[habits.count]:
		hint=["等天亮了，看看谁想一起玩。","午饭前后，再看看谁有空。","傍晚有空，留意伙伴的邀请吧。"][habits.count]
	else:
		hint="两位伙伴都能自由活动时，就有机会相约。"
	if invitation_hint.text!=hint:invitation_hint.text=hint
	invitation_hint.visible=not hint.is_empty()

func _offer(ui,invite:Dictionary)->void:
	var sim=ui.sim
	var spec:=Choices.activity(invite.lead,invite.index,true)
	var body:=card(ui)
	_line(ui,sim.HEROES[invite.lead]+" 想约 "+sim.HEROES[invite.mate]+" 去"+spec[0],"a34946",20,body)
	_line(ui,spec[4],"304e46",17,body)
	var row:HBoxContainer=ui.bar(body)
	accept_button=ui.button(row,"一起去",_respond.bind(ui,"accept",invite.id),true)
	accept_button.disabled=not sim.days.habits.can_accept(sim)
	ui.button(row,"收起选项" if more else "其他选择",_fold.bind(ui))
	invitation_hint=_line(ui,"","826658",15,body)
	_refresh_hint(sim)
	if more:
		row=ui.bar(body)
		if sim.time>=invite.start:ui.button(row,"稍后",_respond.bind(ui,"later",invite.id))
		ui.button(row,"这次不了",_respond.bind(ui,"decline",invite.id))

func page(ui)->void:
	var sim=ui.sim
	ui.dress_page("285c52")
	ui.badge.text="伙伴心情"
	if not Habits.enabled(sim):
		_line(ui,"午饭后再来看看大家想做什么吧。")
		return
	var habits=sim.days.habits
	var invite:Dictionary=habits.invite
	current_id=invite.get("id",-1)
	if offer_id!=current_id:
		offer_id=current_id
		more=false
	current_running=habits._pair_running()
	current_ready=not invite.is_empty() and sim.time>=invite.start
	last_page=ui.page
	invitation_hint=null
	if not invite.is_empty():_offer(ui,invite)
	for run in habits.runs.values():
		if run.mate<0:continue
		var action:=Choices.activity(run.lead,run.index,true)
		var team:String=sim.HEROES[run.lead]+" 和 "+sim.HEROES[run.mate]
		_line(ui,team+(" 正在"+action[0]+"一起玩" if run.elapsed>0. else " 正往"+action[0]+"走"),"a34946")
		ui.button(ui.content,"停下这次邀约",_cancel.bind(ui,run.id))
	if note!="":_line(ui,note,"a34946")
	note=""
	if actor<0:actor=sim.selected
	var row:HBoxContainer=ui.bar(ui.content)
	for i in 5:portrait(ui,row,i,sim.HEROES[i],_select.bind(ui,i),i==actor)
	var profile:Dictionary=habits.profile(sim,actor)
	var body:=card(ui)
	weather_card=sim.days.snow_card(sim.minutes)
	mood_label=_line(ui,profile.mood+"　·　"+profile.status,"285c52",20,body)
	weather_label=_line(ui,profile.weather+"　·　"+sim.clock_text(),"826658",15,body)
	_line(ui,profile.temper,"304e46",17,body)
	if profile.favorite!="":
		_line(ui,"最近常做的事　"+profile.favorite,"a34946",17,body)
		var history:Array=habits.memory[actor]
		var latest:Dictionary=history.back()
		_line(ui,Diary.calendar(latest.day)+"　"+latest.kind,"826658",15,body)
		_line(ui,latest.detail,"304e46",17,body)
	else:_line(ui,"最近还没有记下新的经历。","826658",15,body)
	var p:Dictionary=sim.people[actor]
	row=ui.bar(ui.content)
	ui.button(row,"自由活动已开 · 关闭" if p.auto else "开启自由活动",_toggle.bind(ui,actor),p.auto)
	ui.button(row,"翻翻家庭日记",ui.show_page.bind("家庭日记"))
	if invite.is_empty() and not current_running:
		invitation_hint=_line(ui,"","826658",15)
		_refresh_hint(sim)

func _toggle(ui,i:int)->void:
	if ui.page!="伙伴心情" or not Habits.enabled(ui.sim):return
	var p:Dictionary=ui.sim.people[i]
	p.auto=not p.auto
	ui.rebuild()
