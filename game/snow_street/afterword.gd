extends RefCounted
## 饭后手帐只翻开一张便条。翻页不接单，赴约不合并分队，约好的事记在存档中。
const Spoon=preload("res://snow_street/kitchen_echo.gd")
const DuetHome=preload("res://snow_street/duet_home.gd")
const Duet=preload("res://snow_street/duet_memory.gd")
const Letters=preload("res://snow_street/journal_letters.gd")
const TITLE:=["书里跑出来的小熊","别往窗外看","把最后一拍留给我","一把勺子不够用"]
const INVITE:=[
	["Yesbi　玻璃后面那只熊，脚底也有一小块蓝的。咱们再去看一眼好不好？","Bibi　书带上。万一真是它，正好带它回家睡觉。"],
	["Nobi　去年那一局再来一次吧。这回我保证，你守门的时候我不喊你看窗外了。","Bobo　你上回说外头有只穿毛衣的鸽子。我回家路上还找了半天。"],
	["Banban　我往前数四下你再接。你想站哪边？","Yesbi　右边。你别替我打最后一下，这回我自己来。"],
	["Bobo　你上回敲得那么响，我在楼上洗手都听见了。","Nobi　那你听听，这回我敲的是哪个？"]]
const END:=[
	["Yesbi　你看，真有一小块蓝的。它穿着书里那双拖鞋出来的！","Bibi　那得给它挑个地方，早上我一伸手就能够着。"],
	["Bobo　你刚才怎么突然停下来了？","Nobi　窗外真有只鸽子。你等着，我找 Banban 借相机去！"],
	["Banban　听见啦。这一下你在家练了几天？","Yesbi　你回头看看。Nobi 连碗都拿来了。"]]
const HINT:=["抓一只蜂蜜熊，已经有了也算。","用 Nobi 和 Bobo 打完一局气垫球，输赢都算。","Banban 和 Yesbi 在双鼓舞台合奏一首，赢得奖券。","看亮起来的餐具，照着敲完三小段，每回能得 4 枚萝卜币。"]
const GO:=["去找蜂蜜熊","去打气垫球","去合奏一首","回家玩木勺"]
const SPOT:=["抓娃娃","气垫球","双鼓舞台","厨房"]
const PARTY:=[[4,2],[0,1],[3,4],[4,0,1]]
const HOME:=3
var g
var sim
var purse:
	get:return sim.days.purse
var duet:Duet:
	get:return sim.days.duet
var echo:=Spoon.new()
var page:=HOME
var walking:=-1
var note:=""
var destinations:={}

func setup(app)->void:
	g=app
	sim=g.sim
	echo.setup(g)
	g.arcade.round_finished.connect(finished)
	bind_duet()

func bind_duet()->void:
	duet.available=DuetHome.available.bind(g)
	duet.recover_stub(sim)

func reset()->void:
	bind_duet()
	g.outing.reset()
	if echo.active:echo.leave()
	walking=-1
	destinations.clear()
	page=purse.quest if purse.quest>=0 else HOME
	note=""
	g.ui.section_name="约好了" if purse.unlocked else "心愿"

func first()->String:
	if purse.unlocked:return "约好了"
	if sim.days.tale.active():return "接着过圣诞"
	return "心愿"

func turn(delta:int)->void:
	page=posmod(page+delta,TITLE.size())
	note=""
	if g.ui.page=="手帐":
		g.ui.section("约好了")
	else:
		g.ui.section_name="约好了"
		g.ui.show_page("手帐")

func line(ui,s:String,ink:="533f34",pt:=18)->Label:
	var l:Label=ui.label(ui.content,s,pt,ink)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing",2)
	return l

func build(ui)->void:
	if not purse.unlocked:return
	if g.outing.opened:
		g.outing.invitation(ui)
		return
	if purse.quest==0:purse.check_bear(g.display_home.owned(sim.arcade,1)>0)
	var id:int=page
	var kept:bool=id!=HOME and purse.cleared&(1<<id)!=0
	var reply:bool=kept or purse.ready
	# 页眉零钱与翻页签
	var row:HBoxContainer=ui.bar(ui.content)
	row.add_theme_constant_override("separation",6)
	Letters.icon(row,0,Vector2(24,24))
	var label:Label=ui.label(row,"萝卜币   %d"%purse.coins,20,"205448")
	label.add_theme_font_override("font",ui.bold)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if purse.quest<0:
		var prev:Button=ui.button(row,"上一张",turn.bind(-1),false,16)
		prev.size_flags_horizontal=Control.SIZE_SHRINK_END
		var nxt:Button=ui.button(row,"下一张",turn.bind(1),false,16)
		nxt.size_flags_horizontal=Control.SIZE_SHRINK_END
	elif not purse.ready:
		var back:Button=ui.button(row,"先放回去",postpone,false)
		back.size_flags_horizontal=Control.SIZE_SHRINK_END
	duet_note(ui)
	# 手帐来信 / 回信便签：纸纹、阴影、和纸胶带、头像圆贴与内容邮票
	var margins:=Vector4(15,17,14,12) if not ui.phone else Vector4(16,16,15,10)
	var card:PanelContainer=Letters.paper_card(
		ui.content,
		"fdf2ed" if reply else "fff9ec",
		"e5c2b8" if reply else "e0cca6",
		margins,
		1 if reply else 0)
	Letters.add_tape(card,1 if reply else 0)
	var body_col:=VBoxContainer.new()
	body_col.add_theme_constant_override("separation",5)
	card.add_child(body_col)
	var trow:=HBoxContainer.new()
	trow.add_theme_constant_override("separation",7)
	body_col.add_child(trow)
	Letters.ribbon(trow,Color("b54148"),reply)
	var title:Label=Letters.label(trow,ui,TITLE[id],21,"9f403b",true)
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var body:=HBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	body_col.add_child(body)
	var left:=VBoxContainer.new()
	left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	left.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	left.add_theme_constant_override("separation",5 if not ui.phone else 4)
	body.add_child(left)
	for text in (END[id] if reply else INVITE[id]):
		var srow:=HBoxContainer.new()
		srow.add_theme_constant_override("separation",8)
		left.add_child(srow)
		var sticker:Control=Letters.face(srow,Letters.speaker_of(text),40.0 if ui.phone else 34.0)
		sticker.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
		Letters.label(srow,ui,text,16,"4c3a30")
	var stamp_dim:=Vector2(86,89) if ui.phone else Vector2(78,88)
	var stamp:Control=Letters.stamp(body,id,stamp_dim,-0.045+float(id)*0.02)
	stamp.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	if note!="":
		var nrow:HBoxContainer=ui.bar(ui.content)
		nrow.add_theme_constant_override("separation",6)
		Letters.icon(nrow,3,Vector2(20,20))
		Letters.label(nrow,ui,note,16,"a0433d",true)
	if purse.ready:
		ui.button(ui.content,"把便条贴进手帐    + 8 枚",collect.bind(id),true,19)
	else:
		row=ui.bar(ui.content)
		row.add_theme_constant_override("separation",8)
		if kept and id==0:ui.button(row,"给小熊挑个位置",put_bear,true)
		ui.button(row,GO[id] if id==HOME or kept or purse.quest==id else "约好啦，"+GO[id],take.bind(id),true,18)
		var hrow:HBoxContainer=ui.bar(ui.content)
		hrow.add_theme_constant_override("separation",6)
		Letters.icon(hrow,1,Vector2(22,22))
		if not kept:Letters.label(hrow,ui,HINT[id]+("  赴约可领 8 枚。" if id!=HOME else ""),15,"38695d")
		else:Letters.label(hrow,ui,["再抓到玩偶有 2 枚。","再赢一局有 4 枚。","合奏赢得奖券有 4 枚。"][id],15,"38695d")
	if id!=HOME:ui.button(ui.content,GO[HOME]+"    ·    每回 4 枚",go.bind(HOME))
	g.outing.invitation(ui)
	ui.button(ui.content,"去前院"+g.yard.label()+"    ·    帮朋友完成心愿",g.yard.visit)
	if g.keepsake.installed():ui.button(ui.content,"翻翻 Banban 的小相册",g.keepsake.open)
	row=ui.bar(ui.content)
	row.add_theme_constant_override("separation",6)
	ui.button(row,"口袋裁缝铺",g.fitting.visit.bind(0))
	ui.button(row,"卧室试衣间",g.fitting.visit.bind(1))
	ui.button(row,"晚饭计划",ui.section.bind("心愿"))
	line(ui,"每套专属冬装 12 枚。帮街坊办完一封来信也能拿 3 枚。","38695d",14)

func duet_note(ui)->void:
	if duet.state=="":return
	var song:Dictionary=duet.invitation_song()
	var date:=Duet.stamp(song.date)
	var names:String=sim.HEROES[song.who]+" 和 "+sim.HEROES[song.mate]
	var start:=date+"　"+names+"一起敲完了《"+duet.invitation_title()+"》。"
	match duet.state:
		"waiting":
			line(ui,start+"改天回家，在「编队」里给两只都开启自由活动，看看它们一起闲下来会做什么。","38695d",15)
		"invited":
			var ask:String=sim.HEROES[duet.lead]+"　咚、咚……"+sim.HEROES[Duet.partner(duet.lead)]+"，最后这一下你来！"
			line(ui,start+"\n"+ask,"a0433d",17)
			var row:HBoxContainer=ui.bar(ui.content)
			ui.button(row,"接上最后一拍",answer_duet.bind("answered"),true)
			ui.button(row,"明天再约",answer_duet.bind("later"))
			ui.button(row,"这次算啦",answer_duet.bind("declined"))
		"later":line(ui,start+"约好改天再接最后一拍。","38695d",15)
		"declined":line(ui,start+"这次先歇歇。","38695d",15)
		"answered":
			var who:String=sim.HEROES[duet.lead]
			var mate:String=sim.HEROES[Duet.partner(duet.lead)]
			line(ui,start+"\n"+Duet.stamp(duet.day)+"　"+who+"敲了两下，"+mate+"接上了最后一拍。","38695d",16)
			if not purse.ready and purse.quest in [-1,2]:
				ui.button(ui.content,"和老搭档再去双鼓舞台",replay_duet)

func answer_duet(choice:String)->void:
	if duet.state!="invited":return
	if choice=="answered" and sim.pace<=0.:
		g.ui.notice("先让时间继续走，再来接拍吧。")
		return
	if choice=="answered" and (g.art.table_zone>=0 or not duet.at_home(sim) or not DuetHome.in_view(g)):
		g.ui.notice("给两只都开启自由活动，等它们在家里一起入镜、闲下来再接拍吧。")
		return
	if not duet.respond(sim,choice):return
	if choice=="answered":g.ui.show_page("")
	else:g.ui.section("约好了")

func replay_duet()->void:
	if duet.state!="answered" or purse.ready or purse.quest not in [-1,2]:return
	if walking>=0 or g.art.table_zone>=0 or sim.meeting or sim.story>0. or sim.days.night.active>=0:
		g.ui.notice("等手头这件事忙完再去吧。")
		return
	for i in sim.people.size():
		var a:Dictionary=sim.people[i]
		if (i in Duet.PARTY and not Duet.Choices.free_to_play(a)) or a.tasks.any(func(job):return job.label in GO):
			g.ui.notice("等"+sim.HEROES[i]+"忙完再去吧。")
			return
	take(2)

func put_bear()->void:
	g.ui.show_page("房间布置")
	g.display_home.choose(g.ui,2)

func take(id:int)->void:
	if not purse.unlocked or id<0 or id>HOME:return
	var chosen:int=id
	page=chosen
	if chosen!=HOME and not purse.cleared&(1<<chosen):
		if purse.quest!=chosen:
			if purse.quest>=0 and purse.ready:return
			drop_travel(purse.quest)
			purse.cancel()
			drop_all_travel()
			walking=-1
			destinations.clear()
			if not purse.accept(chosen):return
		if chosen==0:purse.check_bear(g.display_home.owned(sim.arcade,1)>0)
		sim.days.wave+=1
		if purse.ready:
			g.ui.rebuild()
			return
	go(chosen)

## 只撤这一约的出发待办和步行，不动其他任务、分队或已到地方的伙伴。
func drop_tasks(i:int,names:Array)->void:
	if i<0 or i>=sim.people.size():return
	var a:Dictionary=sim.people[i]
	var keep:Array=[]
	var dropped:=false
	for job in a.tasks:
		if job.get("kind","")=="" and job.get("item","")=="" and job.get("label","") in names:
			dropped=true
		else:keep.append(job)
	if not dropped:return
	a.tasks=keep
	a.path=PackedVector2Array()
	a.waiting=false
	a.remaining=0.
	a.busy=""
	a.intent=""
	a.stair=-1.
	a.moving=false
	a.trail=false
	a.bath_wait=false
	a.next_idle=sim.time+14.

func drop_travel(id:int)->void:
	if id<0 or id>=PARTY.size():return
	for i in PARTY[id]:drop_tasks(i,[GO[id]])

func drop_all_travel()->void:
	for i in sim.people.size():drop_tasks(i,GO)

func travel_wanted(id:int)->bool:
	if id==HOME:return true
	if id<0 or id>HOME:return false
	if purse.cleared&(1<<id)!=0:return true
	return purse.quest==id and not purse.ready

func postpone()->void:
	if purse.ready or purse.quest<0:return
	var id:int=purse.quest
	page=id
	drop_travel(id)
	walking=-1
	destinations.clear()
	purse.cancel()
	sim.days.wave+=1
	turn(1)

func collect(id:int)->void:
	if purse.quest!=id or not purse.ready:return
	var added:int=purse.claim()
	if purse.error!="":return
	page=id
	note="这张收好啦，零钱包里多了 %d 枚萝卜币。"%added if added else "这张收好啦，零钱包已经装满了。"
	sim.days.wave+=1
	g.tale.sound("page")
	g.ui.section("约好了")

func go(id:int)->void:
	if not purse.unlocked or id<0 or id>HOME or echo.active or g.arcade.active:return
	var party:Array=PARTY[id]
	if sim.meeting or sim.story>0. or sim.days.night.active>=0:
		g.ui.notice("先等大家忙完这一件吧。")
		return
	var loc:Array=sim.Plan.PLACES[SPOT[id]]
	var point:=Vector2(-60.52,-64.168) if id==0 else Vector2(loc[1],loc[2])
	var targets:={}
	for i in party:
		var a:Dictionary=sim.people[i]
		if not a.tasks.is_empty() or a.busy!="" or a.stair>=0.:
			g.ui.notice(sim.HEROES[i]+" 还在忙，等忙完再约吧。")
			return
		var p:Vector2=sim.position_for(loc[0],point,party.find(i))
		if not sim.nav.allows(loc[0],p):
			g.ui.notice("换个地方站稳了再走吧。")
			return
		targets[i]=p
	if g.art.table_zone>=0:g.art.leave_table()
	g.ui.show_page("")
	sim.select(party[0])
	if sim.pace==0.:sim.pace=1.
	drop_all_travel()
	walking=id
	destinations=targets
	note=""
	for i in party:
		var a:Dictionary=sim.people[i]
		if a.zone==loc[0] and a.p.distance_to(targets[i])<.18:continue
		sim.queue(i,loc[0],targets[i],GO[id])
	sim.say("这就"+GO[id]+"，等大家都到了就开始。")

func step()->void:
	if g.arcade.active or g.eve.active or g.fitting.active or g.ui.page!="" or g.confirming_save() or g.snapping:return
	if duet.action!="":DuetHome.paint(g,duet)
	if walking<0:
		# 切人、改事或手帐先收起步行后，若账本随后取消/达成，也清掉残留的赴约待办。
		if not g.eve.active and not g.fitting.active and g.ui.page=="" and not g.confirming_save() and not g.snapping:
			for id in PARTY.size():
				if not travel_wanted(id):drop_travel(id)
		return
	var id:=walking
	if id<0 or id>HOME:
		walking=-1
		destinations.clear()
		return
	if not purse.unlocked or not travel_wanted(id):
		drop_travel(id)
		walking=-1
		destinations.clear()
		return
	var party:Array=PARTY[id]
	var zone:int=sim.Plan.PLACES[SPOT[id]][0]
	if sim.selected!=party[0]:
		walking=-1
		destinations.clear()
		return
	for i in party:
		var a:Dictionary=sim.people[i]
		if not a.tasks.is_empty():
			if a.tasks[0].label!=GO[id]:
				drop_travel(id)
				walking=-1
				destinations.clear()
			return
		if not destinations.has(i) or a.zone!=zone or a.p.distance_to(destinations[i])>.45:
			walking=-1
			destinations.clear()
			return
	walking=-1
	destinations.clear()
	if id==HOME:
		echo.enter()
	else:
		g.arcade.enter(SPOT[id])
		if id==0 and g.arcade.active and g.arcade.station==SPOT[id]:
			sim.days.bonds.bear_party(sim,party)
		pair(id)

func pair(id:int)->void:
	if not g.arcade.active or id not in [1,2] or g.arcade.station!=SPOT[id] or sim.selected not in PARTY[id]:return
	var mate:int=PARTY[id][1] if sim.selected==PARTY[id][0] else PARTY[id][0]
	var k:int=g.arcade.cast.find(mate)
	if k<1:return
	g.arcade.partner=k
	g.arcade.mode=1
	if id==1:g.arcade.hockey_opp=mate

func finished(_place:String,_won:int,_prize:int)->void:
	if not purse.unlocked:return
	sim.days.wave+=1
	if purse.ready:
		g.ui.section_name="约好了"
		sim.say("朋友写了回信，去手帐里看看吧。" if g.ui.phone else "朋友在便条下面写了回信。按 J 翻翻手帐吧。")
