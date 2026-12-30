extends RefCounted
const Bonds=preload("res://snow_street/family_bonds.gd")
const Gestures=preload("res://snow_street/family_bonds_gestures.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Portraits=preload("res://snow_street/friend_habits_menu.gd")
const PAIRS:=[[0,1],[0,2],[0,3],[0,4],[1,2],[1,3],[1,4],[2,3],[2,4],[3,4]]
var selected:=-1
var index:=-1
var shortcut:Button
var status:=""
var current:=""
var actor:=-1
var more:=false
var offer_id:=-1
var shown_serial:=-1
var shown:Bonds
var generation:=0
var wait_hint:Label

func _line(ui,text:String,color:="304e46",size:=17,parent:Node=null)->Label:
	var label:Label=ui.label(parent if parent!=null else ui.content,text,size,color)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

func _open(ui)->void:
	if ui.page!="" or not Bonds.enabled(ui.sim):return
	var invite:Dictionary=ui.sim.days.bonds.invite
	if invite.is_empty():return
	_select_pair(invite.lead,invite.mate)
	ui.show_page("共同回忆")

func hud(ui)->void:
	var sim=ui.sim
	if not Bonds.enabled(sim):
		if is_instance_valid(shortcut):shortcut.hide()
		return
	var bonds=sim.days.bonds
	var invite:Dictionary=bonds.invite
	var visible:bool=not invite.is_empty() and sim.time>=invite.ready and bonds.can_accept(sim)
	var active:bool=bonds.action.get("accepted",false)
	var signature:=str([bonds.get_instance_id(),invite.get("event",-1),active,visible,bonds.serial,sim.time>=invite.get("ready",0.)])
	if ui.page=="共同回忆" and signature!=current:
		current=signature
		ui.rebuild()
	if ui.page=="共同回忆" and is_instance_valid(wait_hint):_refresh_wait(sim)
	if not is_instance_valid(shortcut):
		shortcut=ui.button(ui,"",_open.bind(ui),false,16)
		shortcut.name="FamilyBonds"
		shortcut.hide()
		if ui.phone:
			shortcut.add_theme_font_size_override("font_size",24)
			shortcut.custom_minimum_size.y=72.
	var game=ui.game
	shortcut.visible=visible and ui.visible and ui.page=="" and not ui.expanded and not ui.invite_button.visible and not game.snapping and not game.confirming_save() and not game.arcade.active and not game.yard.active and not game.eve.active and not game.workshop.active and not game.fitting.active and not game.outing.active and not game.art.moments.blocked(game)
	if not shortcut.visible:return
	var text:String=sim.HEROES[invite.lead]+(" · 收起回忆" if active else " 想起一件事")
	if text!=shortcut.text:
		shortcut.text=text
		shortcut.reset_size()
	shortcut.position=ui.compact.position+Vector2(0.,ui.compact.size.y+9.)

func _select_pair(a:int,b:int)->void:
	actor=a
	selected=PAIRS.find([mini(a,b),maxi(a,b)])
	index=-1

func _pick_actor(ui,i:int)->void:
	_select_pair(i,1 if i==0 else 0)
	var events:Array=ui.sim.days.bonds.events
	for n in range(events.size()-1,-1,-1):
		var record:Dictionary=events[n]
		if i in record.who:
			_select_pair(i,record.who[1] if record.who[0]==i else record.who[0])
			break
	ui.rebuild()

func _pick(ui,mate:int)->void:
	_select_pair(actor,mate)
	ui.rebuild()

func _fold(ui)->void:
	more=not more
	ui.rebuild()

func _turn(ui,where:int)->void:
	index=where
	ui.rebuild()

func _diary(ui,date:int,photo:String)->void:
	if date not in ui.sim.days.diary.pages:return
	ui.show_page("家庭日记")
	ui.family_pages.key=date
	ui.family_pages.photo=photo
	ui.rebuild()

func _answer(ui,id:int,choice:String,version:int)->void:
	if ui.page!="共同回忆" or version!=generation or shown!=ui.sim.days.bonds:return
	var bonds=ui.sim.days.bonds
	if choice=="stop":
		if bonds.action.get("event",-1)==id:bonds.cancel(ui.sim)
	elif choice=="swap":
		if not bonds.swap(ui.sim,id):status="等两只都有空再来吧。"
	elif not bonds.respond(ui.sim,choice,id):
		status="等两只都有空再来吧。"
	elif choice=="accept":
		ui.show_page("")
		return
	ui.rebuild()

func _refresh_wait(sim)->void:
	var invite:Dictionary=sim.days.bonds.invite
	if invite.is_empty():return
	if sim.time<invite.ready:
		wait_hint.text="约好稍后再聊，还有 %d 分钟。"%ceili(invite.ready-sim.time)
	elif sim.pace<=0.:
		wait_hint.text="时间暂停了，继续后再一起回想吧。"
	else:
		wait_hint.text="等两只都开启自由活动，在家里走近、停下来，就能一起回想。"

static func opening(source:Dictionary,lead:int,mate:int)->String:
	match source.kind:
		"生活邀约":return Choices.recall(source.who[0],source.detail)
		"送礼":return "我送你的那份礼物，你还记得吗？" if source.who[0]==lead else "那天你送我的礼物，我还记得呢。"
		"击掌":return "那天咱们的手碰在一起，啪的一声！还记得吗？"
		"失物招领":return "雪兔书签又夹回书里啦。谢谢你帮我找回来！" if lead==2 else "谁会想到，书签躲在冰箱门的食谱下面呢？"
	return Gestures.line(source,lead,mate)

func _offer(ui,invite:Dictionary)->void:
	var sim=ui.sim
	var bonds=sim.days.bonds
	var source:Dictionary=bonds.event(invite.event)
	if source.is_empty():return
	var body:=Portraits.card(ui)
	_line(ui,sim.HEROES[invite.lead]+" 想和 "+sim.HEROES[invite.mate]+" 一起回想"+source.kind,"a34946",20,body)
	_line(ui,Diary.calendar(source.date)+"　"+source.detail,"826658",15,body)
	_line(ui,opening(source,invite.lead,invite.mate),"304e46",17,body)
	var ready:bool=bonds.can_accept(sim)
	if not ready and not bonds.action.get("accepted",false):
		wait_hint=_line(ui,"","826658",15,body)
		_refresh_wait(sim)
	var row:HBoxContainer=ui.bar(body)
	if bonds.action.get("accepted",false):
		ui.button(row,"停下这次回忆",_answer.bind(ui,invite.event,"stop",generation))
		return
	ui.button(row,"一起回想",_answer.bind(ui,invite.event,"accept",generation),true).disabled=not ready
	ui.button(row,"收起选项" if more else "其他选择",_fold.bind(ui))
	if not more:return
	row=ui.bar(body)
	ui.button(row,"换人先来",_answer.bind(ui,invite.event,"swap",generation)).disabled=not ready
	if sim.time>=invite.ready:ui.button(row,"稍后",_answer.bind(ui,invite.event,"later",generation))
	ui.button(row,"这次不了",_answer.bind(ui,invite.event,"decline",generation))

func _entry(ui,record:Dictionary)->void:
	var sim=ui.sim
	var names:=PackedStringArray()
	for i in record.who:names.append(sim.HEROES[i])
	var body:=Portraits.card(ui)
	_line(ui,Diary.calendar(record.date)+"　%02d:%02d"%[record.time/60,record.time%60]+"　"+record.kind,"285c52",19,body)
	_line(ui,"、".join(names),"826658",15,body)
	_line(ui,record.detail,"304e46",17,body)
	var source:Dictionary=sim.days.bonds.source_for(record)
	if not source.is_empty() and source.date in sim.days.diary.pages:
		var leaf:Dictionary=sim.days.diary.pages[source.date]
		if source.photo!="" and source.photo in leaf.photos:
			ui.button(body,"看看原来的合影",_diary.bind(ui,source.date,source.photo))
		elif leaf.lines.any(func(line):return line.kind==source.kind and line.who==source.who and line.detail==source.detail):
			ui.button(body,"翻到最初那天",_diary.bind(ui,source.date,""))
	for reply in sim.days.bonds.replies:
		if reply.event!=record.id:continue
		if reply.lead not in PAIRS[selected] or reply.mate not in PAIRS[selected]:continue
		var text:String={"accept":"一起回想了这件事。","decline":"这次先不聊了。","cancel":"中途停下了。"}[reply.answer]
		_line(ui,Diary.calendar(reply.date)+"　"+sim.HEROES[reply.lead]+" 先开口，"+text,"826658",15,body)
	if record.date in sim.days.diary.pages:
		var label:="翻到这天的日记"
		if record.photo!="" and record.photo in sim.days.diary.pages[record.date].photos:label="看看那天的合影"
		ui.button(ui.content,label,_diary.bind(ui,record.date,record.photo),true)
	if record.kind=="合奏" and 3 in record.who and 4 in record.who and sim.days.duet.state!="":
		ui.button(ui.content,"看看合奏的约定",ui.open_mail.bind("约好了"))

func page(ui)->void:
	var sim=ui.sim
	generation+=1
	wait_hint=null
	ui.dress_page("285c52")
	ui.badge.text="共同回忆"
	var bonds=sim.days.bonds
	if shown!=bonds:
		shown=bonds
		selected=-1
		more=false
		status=""
	var invite:Dictionary=bonds.invite
	if offer_id!=invite.get("event",-1):
		offer_id=invite.get("event",-1)
		more=false
	if not invite.is_empty():_offer(ui,invite)
	if status!="":_line(ui,status,"a34946")
	status=""
	if selected<0 or shown_serial!=bonds.serial:
		shown_serial=bonds.serial
		if not invite.is_empty():_select_pair(invite.lead,invite.mate)
		elif not bonds.events.is_empty():
			var who:Array=bonds.events.back().who
			_select_pair(who[0],who[1])
		else:_select_pair(sim.selected,1 if sim.selected==0 else 0)
	_line(ui,"先选一只，看与四位的故事","826658",15)
	var row:HBoxContainer=ui.bar(ui.content)
	for i in 5:
		Portraits.portrait(ui,row,i,sim.HEROES[i],_pick_actor.bind(ui,i),actor==i)
	var chosen:Array=PAIRS[selected]
	_line(ui,sim.HEROES[actor]+" 和谁一起？","285c52",18)
	row=ui.bar(ui.content)
	for i in 5:
		if i==actor:continue
		Portraits.portrait(ui,row,i,"和 "+sim.HEROES[i],_pick.bind(ui,i),i in chosen)
	var records:Array=bonds.history(chosen[0],chosen[1])
	if records.is_empty():
		_line(ui,"这两只还没有一起记下的事。")
		return
	if index<0 or index>=records.size():index=records.size()-1
	_line(ui,"最近的回忆" if index==records.size()-1 else "第 %d 件回忆"%[index+1],"a34946",17)
	_entry(ui,records[index])
	if records.size()>1:
		row=ui.bar(ui.content)
		ui.button(row,"上一件",_turn.bind(ui,index-1)).disabled=index==0
		ui.button(row,"下一件",_turn.bind(ui,index+1)).disabled=index==records.size()-1
