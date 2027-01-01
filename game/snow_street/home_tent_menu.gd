extends RefCounted
const Tent = preload("res://snow_street/home_tent.gd")
var revision := -1
var owner := -1
var _ui

static func opened(game) -> bool:
	return game.ui.page=="家庭游戏" and game.ui.daily.game_tab==Tent.TAB

static func local(game) -> bool:
	var t:Tent=game.sim.days.games.tent
	return t.active() or ((t.built() or game.get("near_name")=="客厅" or t.beside(game.sim)) and t.can_open(game.sim))

static func open(ui) -> void:
	ui.show_page("家庭游戏")
	ui.daily.game_tab=Tent.TAB
	ui.rebuild()

func button(label:String,key:String,main:=false,who:=-1,parent:Control=null) -> void:
	var b:Button=_ui.button(_ui.content if parent==null else parent,label,apply.bind(key,who,owner,revision),main,17)
	b.name="Tent_"+key+str(who)

func page(menu) -> void:
	_ui=menu._ui
	# 近身入口先经过家庭游戏宽页，未完成的横移动画会把窄页拉回宽页位置。
	# 让本次布局决定实际右边界，保留开页淡入。
	if _ui.page_motion and _ui.page_motion.is_valid():
		_ui.page_motion.kill()
		_ui.page_motion=null
		if _ui.motion_off:_ui.panel.modulate.a=1.
		else:
			_ui.page_motion=_ui.panel.create_tween()
			_ui.page_motion.tween_property(_ui.panel,"modulate:a",1.,.12)
	var s=_ui.sim
	var t:Tent=s.days.games.tent
	owner=t.get_instance_id()
	revision=t.revision
	menu._line("客厅里的小帐篷",true)
	if t.active():
		if not t.guests.is_empty():
			menu._line("被窝里  %d / 5"%t.seated)
			if not _ui.game.tent_view.available():
				menu._line("暂时找不到帐篷模型。")
			elif t.phase=="rest":
				if not t.sleeping:button("翻一页  %d / 3"%(t.page+1),"turn",true)
				button("醒来看绘本" if t.sleeping else "一起小睡","read" if t.sleeping else "sleep")
				if range(5).any(func(i):return t.can_invite(s,i)):button("邀请附近空闲伙伴加入","group")
				if t.guests.size()>1:
					menu._line("单独离开")
					var bar:HBoxContainer=_ui.bar(_ui.content)
					var n:=0
					for id in t.guests:
						if id==t.lead:continue
						if n==2:bar=_ui.bar(_ui.content)
						button(s.HEROES[id],"send",false,id,bar)
						n+=1
			else:
				menu._line("离开帐篷…" if t.phase=="out" else "翻绘本…" if t.phase=="turn" else "依次入座…")
			if not t.disband:button("钻出来","leave")
			return
		menu._line("帘内  %s     帘外  %s"%[s.HEROES[t.inside],s.HEROES[t.outside]])
		if not _ui.game.tent_view.available():
			menu._line("暂时找不到帐篷模型。")
		elif t.phase=="rest":
			if t.sleeping:
				menu._line("隔布陪睡中" if t.outside==t.lead else "正在小睡")
				button("醒来看绘本","read")
			else:
				button("翻一页  %d / 3"%(t.page+1),"turn",true)
				button("隔布陪睡" if t.outside==t.lead else "小睡一会","sleep")
			if t.outside==t.lead and not t.cushion:button("把软垫推进去","push",true)
			button("看入口" if _ui.game.tent_view.close else "看帘内","view")
		else:
			menu._line({"walk":"走到帘前…","enter":"钻进帐篷…","exit":"回到帘外…","push":"递软垫…","turn":"翻绘本…"}[t.phase])
		if t.phase!="exit":button("钻出来" if t.inside==t.lead else "离开帘边","leave")
		return
	if not s.days.purse.unlocked or not s.days.tale.at_leisure():
		menu._line("圣诞午饭后开放。")
		return
	if not t.near(s):
		menu._line("一楼客厅，沙发和圣诞树之间。")
		button("去客厅","go",true)
		return
	if not t.can_open(s):
		menu._line("先停稳，等手上的事做完。")
		button("重新查看","refresh")
		return
	if t.built():
		if t.today(s)!=t.built_on:button("让帐篷留下","keep")
		button("拆掉帐篷","remove")
	if not _ui.game.tent_view.available():
		menu._line("暂时找不到帐篷模型。")
		return
	if not t.built():
		if not t.free_site(s.people):
			menu._line("灯串下方有人或已有行程，请先让出空地。")
			button("重新查看","refresh")
		elif t.preview:
			menu._line("预览中 · 帘口朝客厅，原来的餐椅留在原位。")
			button("确认搭起","build",true)
			button("取消预览","cancel")
		else:
			menu._line("窗前铺上被褥，拉起小帐篷。")
			button("搭帐篷 · 预览","preview",true)
		return
	if t.legacy:
		menu._line("请先让出帐篷两边的通道。")
		return
	if range(5).any(func(i):return i!=s.selected and t.can_invite(s,i)):
		button("邀请附近空闲伙伴围读","group",true)
	button("独自看绘本","solo")
	menu._line("选一位搭档")
	var row:HBoxContainer=_ui.bar(_ui.content)
	var count:=0
	for i in 5:
		if i==s.selected or not t.available(s,i):continue
		if count==2:row=_ui.bar(_ui.content)
		button(s.HEROES[i],"partner",i==t.partner,i,row)
		count+=1
	if count==0:
		menu._line("附近没有空闲搭档。")
		button("重新查看","refresh")
	elif t.partner!=s.selected and t.available(s,t.partner):
		button("钻进去看绘本","book",true)
		button("钻进去小睡","nap")
		button("留在帘外 · 递软垫","outside")
		button("留在帘外 · 隔布陪睡","watch")

func apply(key:String,who:int,expected:int,version:int) -> void:
	var g=_ui.game
	var s=g.sim
	var t:Tent=s.days.games.tent
	if not opened(g) or expected!=t.get_instance_id() or version!=t.revision:return
	if s.pace<=0. or g.snapping or g.eve.active or g.tale.visible() or g.confirming_save():return
	var ok:=true
	match key:
		"go":
			if not s.has_route(s.team(s.selected)) and s.visit("客厅"):
				_ui.show_page("")
				return
			ok=false
		"preview": t.preview=t.can_open(s) and not t.built() and t.free_site(s.people) and g.tent_view.available()
		"cancel": t.preview=false
		"build": ok=g.tent_view.available() and t.pitch(s)
		"remove": ok=t.take_down(s)
		"keep":
			if t.built() and t.can_open(s) and not t.active():
				t.built_on=t.today(s)
				t.revision+=1
		"partner":
			if t.available(s,who) and who!=s.selected:t.partner=who
		"solo","group":
			ok=g.tent_view.available() and t.gather(s,key=="solo")
		"send":ok=t.send_out(who)
		"book","nap","outside","watch":
			g.interrupt_moment()
			ok=g.tent_view.available() and t.start(s,t.partner,key in ["outside","watch"],key in ["nap","watch"])
		"leave": t.leave()
		"view": g.tent_view.close=not g.tent_view.close
		"refresh": pass
		_: ok=t.action(s,key)
	if not ok:_ui.notice("位置或行程有变化，请重新选择。")
	_ui.rebuild()
