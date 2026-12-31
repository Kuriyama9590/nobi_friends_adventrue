extends RefCounted
const Habits=preload("res://snow_street/friend_habits.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Faces=preload("res://snow_street/badges.res")
const Diary=preload("res://snow_street/family_diary.gd")
const Lost=preload("res://snow_street/family_lost.gd")
var shown_lost:Lost
var generation:=0
var confirming_drop:=false
var lost_signature:={}
var later_button:Button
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
	if ui.page=="伙伴心情" and (last_page!=ui.page or current_id!=id or current_running!=running or current_ready!=show_invite or shown_lost!=habits.lost or (shown_lost.active() and lost_signature!=_signature(sim))):
		last_page=ui.page
		current_id=id
		ui.rebuild()
	elif ui.page=="伙伴心情" and is_instance_valid(weather_label):
		if not invite.is_empty() and is_instance_valid(accept_button):
			accept_button.disabled=not habits.can_accept(sim)
			if is_instance_valid(later_button):later_button.disabled=accept_button.disabled
		_refresh_hint(sim)
		var card_id:int=sim.days.snow_card(sim.minutes)
		if weather_card!=card_id:
			weather_card=card_id
			var profile:Dictionary=habits.profile(sim,actor)
			mood_label.text=profile.mood+"　·　"+profile.status
		var text:String=Choices.WEATHER[card_id]+"　·　"+sim.clock_text()
		if weather_label.text!=text:weather_label.text=text
	elif ui.page!="伙伴心情":
		last_page=""
		confirming_drop=false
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

func _valid(ui,version:int)->bool:
	return ui.page=="伙伴心情" and version==generation and ui.sim.days.habits.lost==shown_lost

func _respond(ui,choice:String,id:int,version:int)->void:
	if not _valid(ui,version):return
	var habits=ui.sim.days.habits
	if not habits.respond(ui.sim,choice,id):
		note="等两只都有空再出发吧。"
		ui.rebuild()
		return
	note=""
	if choice=="accept":ui.show_page("")
	else:
		if choice=="decline":note="这次就不去了，大家各忙各的。"
		ui.rebuild()

func _cancel(ui,id:int,version:int)->void:
	if not _valid(ui,version):return
	if ui.sim.days.habits.cancel(ui.sim,id):
		note="已经停下来了。"
		ui.rebuild()

func _select(ui,i:int)->void:
	actor=i
	more=false
	ui.rebuild()

func _diary(ui,version:int,date:int)->void:
	if not _valid(ui,version):return
	ui.show_page("家庭日记",date)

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
	elif sim.days.bonds.holds_pair(sim):
		hint="两只正在回想以前的事。" if sim.days.bonds.action.get("accepted",false) else "伙伴有件事想聊聊，去「共同回忆」看看吧。"
	elif sim.time<habits.next_offer:
		hint="先各自玩一会儿，过 %d 分钟再看看吧。"%ceili(habits.next_offer-sim.time)
	else:
		var ready:=0
		for i in 5:
			if sim.people[i].auto and sim.team(i).size()==1:ready+=1
		hint="两位独行的伙伴都有空时，就有机会相约。" if ready>=2 else "要有两只独行的伙伴。等忙完再去编队选「各自行动」，回来点头像，分别开启自由活动。"
	if invitation_hint.text!=hint:invitation_hint.text=hint
	invitation_hint.visible=not hint.is_empty()

func _offer(ui,invite:Dictionary)->void:
	var sim=ui.sim
	var spec:=Choices.activity(invite.lead,invite.index,true)
	var body:=card(ui)
	_line(ui,sim.HEROES[invite.lead]+" 想约 "+sim.HEROES[invite.mate]+" 去"+spec[0],"a34946",20,body)
	_line(ui,spec[4],"304e46",17,body)
	if invite.index in [2,3]:
		var history:Array=sim.days.habits.memory[invite.lead]
		for n in range(history.size()-1,-1,-1):
			var entry:Dictionary=history[n]
			if Choices.interest(entry.kind,entry.detail)==spec[3]:
				_line(ui,sim.HEROES[invite.lead]+" 还记得　"+Diary.calendar(entry.day)+"　"+entry.detail,"826658",15,body)
				break
	var row:HBoxContainer=ui.bar(body)
	accept_button=ui.button(row,"一起去",_respond.bind(ui,"accept",invite.id,generation),true)
	accept_button.disabled=not sim.days.habits.can_accept(sim)
	ui.button(row,"收起选项" if more else "其他选择",_fold.bind(ui))
	invitation_hint=_line(ui,"","826658",15,body)
	_refresh_hint(sim)
	if more:
		row=ui.bar(body)
		if sim.time>=invite.start:
			later_button=ui.button(row,"稍后",_respond.bind(ui,"later",invite.id,generation))
			later_button.disabled=accept_button.disabled
		ui.button(row,"这次不了",_respond.bind(ui,"decline",invite.id,generation))

func _signature(sim)->Dictionary:
	var state:={"step":shown_lost.step,"paused":shown_lost.paused,"actor":sim.selected,"blocked":shown_lost.blocked(sim)}
	if not state.blocked.is_empty():return state
	if shown_lost.step==Lost.ASK:
		state.place=Lost.place(sim)
		state.friends=[]
		for i in 5:
			if i!=Lost.OWNER and shown_lost.nearby(sim,i):state.friends.append(i)
	elif shown_lost.step==Lost.FOUND:
		state.near=shown_lost.nearby(sim,Lost.OWNER)
		state.zone=sim.people[Lost.OWNER].zone
	else:state.place=Lost.place(sim)
	return state

func _search(ui,version:int,action:String,who:=-1)->void:
	if not _valid(ui,version):return
	if action=="confirm":confirming_drop=true
	elif action=="keep":confirming_drop=false
	else:
		if action=="abandon" and not confirming_drop:return
		confirming_drop=false
		if not shown_lost.act(ui.sim,action,who):
			note=shown_lost.blocked(ui.sim)
			if note=="":note="位置变了，走近一点再试吧。"
		elif action=="return":note=Lost.ENDING
		elif action=="abandon":note="已经放下这次寻物。想再帮忙时，从头问起就好。"
	# 接下后寻物卡移到伙伴头像前，让玩家直接看到下一条线索或交还后的答谢。
	var scroll:=ui.content.get_parent() as ScrollContainer
	if scroll:scroll.scroll_vertical=0
	ui.rebuild()

func _lost_page(ui)->void:
	var sim=ui.sim
	var lost:=shown_lost
	var body:=card(ui)
	_line(ui,"家里的失物招领　·　雪兔书签","285c52",18,body)
	_line(ui,lost.hint(sim),"304e46",17,body)
	if lost.message!="":_line(ui,lost.message,"a34946",16,body)
	if lost.step==Lost.IDLE:
		ui.button(body,"帮 Bibi 找书签",_search.bind(ui,generation,"start"))
		return
	if not lost.active():return
	lost_signature=_signature(sim)
	var row:HBoxContainer
	if confirming_drop:
		_line(ui,"放弃后要从头问起。要放弃这次寻物吗？","a34946",16,body)
		row=ui.bar(body)
		ui.button(row,"保留线索",_search.bind(ui,generation,"keep"),true)
		ui.button(row,"确认放弃",_search.bind(ui,generation,"abandon"))
		return
	if lost_signature.blocked!="":_line(ui,lost_signature.blocked,"826658",16,body)
	elif lost.step==Lost.ASK:
		if lost_signature.place!="":
			var place:String=lost_signature.place
			ui.button(body,"查看"+place,_search.bind(ui,generation,place),true)
		for i in lost_signature.friends:
			ui.button(body,"问问 "+sim.HEROES[i],_search.bind(ui,generation,"ask",i),true)
	elif lost.step==Lost.FOUND:
		if lost_signature.near:ui.button(body,"把书签交还给 Bibi",_search.bind(ui,generation,"return"),true)
		else:_line(ui,"Bibi 在"+sim.area_name(sim.people[Lost.OWNER].zone)+"，等靠近了再交还。","826658",16,body)
	elif lost_signature.place!="":
		var place:String=lost_signature.place
		ui.button(body,"查看"+place,_search.bind(ui,generation,place),true)
	else:_line(ui,"走近沙发、餐桌或冰箱，再打开伙伴心情查看。","826658",16,body)
	row=ui.bar(body)
	ui.button(row,"继续找" if lost.paused else "稍后再找",_search.bind(ui,generation,"resume" if lost.paused else "pause"))
	ui.button(row,"放弃寻物",_search.bind(ui,generation,"confirm"))

func page(ui)->void:
	var sim=ui.sim
	generation+=1
	later_button=null
	if shown_lost!=sim.days.habits.lost:
		shown_lost=sim.days.habits.lost
		actor=sim.selected
		confirming_drop=false
		note=""
		more=false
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
		ui.button(ui.content,"停下这次邀约",_cancel.bind(ui,run.id,generation))
	if note!="":_line(ui,note,"a34946")
	note=""
	if shown_lost.active():_lost_page(ui)
	if actor<0:actor=sim.selected
	var row:HBoxContainer=ui.bar(ui.content)
	for i in 5:portrait(ui,row,i,sim.HEROES[i],_select.bind(ui,i),i==actor)
	var profile:Dictionary=habits.profile(sim,actor)
	var body:=card(ui)
	weather_card=sim.days.snow_card(sim.minutes)
	mood_label=_line(ui,profile.mood+"　·　"+profile.status,"285c52",20,body)
	weather_label=_line(ui,profile.weather+"　·　"+sim.clock_text(),"826658",15,body)
	_line(ui,profile.temper,"304e46",17,body)
	var date:=0
	if profile.favorite!="":
		_line(ui,"最近常做的事　"+profile.favorite,"a34946",17,body)
		var history:Array=habits.memory[actor]
		var latest:Dictionary=history.back()
		date=latest.day
		_line(ui,Diary.calendar(latest.day)+"　"+latest.kind,"826658",15,body)
		_line(ui,latest.detail,"304e46",17,body)
	else:_line(ui,"最近还没有记下新的经历。","826658",15,body)
	var p:Dictionary=sim.people[actor]
	row=ui.bar(ui.content)
	ui.button(row,"自由活动已开 · 关闭" if p.auto else "开启自由活动",_toggle.bind(ui,actor,generation),p.auto)
	ui.button(row,"翻翻家庭日记",_diary.bind(ui,generation,date))
	if invite.is_empty() and not current_running:
		invitation_hint=_line(ui,"","826658",15)
		_refresh_hint(sim)
		if sim.team(actor).size()>1:ui.button(ui.content,"去编队看看",ui.show_page.bind("编队"))
	if shown_lost.step==Lost.IDLE:_lost_page(ui)

func _toggle(ui,i:int,version:int)->void:
	if not _valid(ui,version) or not Habits.enabled(ui.sim):return
	var p:Dictionary=ui.sim.people[i]
	p.auto=not p.auto
	ui.rebuild()
