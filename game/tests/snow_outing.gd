extends SceneTree
## 只在隔离档用真实手帐、按键和按钮走《最后一节给谁坐》。纯数据边界另见 snow_outing_note。
const Note=preload("res://snow_street/outing_note.gd")
var g
var sim
var d
var bad:=0
var count:=0
var heard:=0

func _initialize()->void:
	var verify:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var dir:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not dir.begins_with(verify) or "--free-life" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,why:String)->void:
	count+=1
	if not ok:
		bad+=1
		print("FAIL ",why)

func push(what:String)->bool:
	for b in g.ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and what in b.text:
			b.pressed.emit()
			return true
	print("找不到按钮 ",what," ",g.ui.section_name)
	return false

func key(k:Key)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	g._input(e)
	if d.active:
		for i in 5:g._process(.066)

# 先读完半句，再翻页。保留真实按键与按钮分发，防止补全字幕时把选择一起做掉。
func read_line(k:=KEY_F,by_button:=false)->void:
	if d.active and d._subtitle.is_revealing():
		var was:=[d.scene,d.line,d.choosing()]
		if by_button:d.buttons[0].pressed.emit()
		else:key(k)
		check(d.active and [d.scene,d.line,d.choosing()]==was and not d._subtitle.is_revealing(),"先看完整句")
	if d.active and d.age<g.tale.TURN_GUARD:d.frame(.31)
	if by_button:d.buttons[0].pressed.emit()
	else:key(k)

func anchor()->Array:
	var a:=[sim.teams.duplicate(true),sim.bag.money,sim.minutes,sim.selected,g.art.table_zone,sim.days.purse.quest]
	for p in sim.people:a.append([p.zone,p.p,p.look,p.tasks.duplicate(true)])
	return a

func restore()->void:
	check(sim.save_at(g.user_save),"保存")
	g.load_game()
	g.ui.show_page("手帐")
	check(g.ui.section_name=="约好了" and not d.active,"读档翻到约好了")

func run()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://verify_outing_%d.cfg"%Time.get_ticks_usec()
	sim=g.sim
	d=g.outing
	g.chatter.spoken.connect(func(_who,_mood,_text):heard+=1)
	g.tale.begin()
	d.enter(0)
	check(not d.active,"主线不提前出现")
	g.tale.reset()
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=751.
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=g.tale.Routes.foot(sim,"walk",i)
	sim.teams=[[4],[0,2],[1],[3]]
	g.tale.complete()
	g._update_view()
	g.ui.render()
	await process_frame
	for first in 2:
		sim.done.erase(Note.KEY)
		g.after.reset()
		var p=sim.days.purse
		if p.quest<0:check(p.accept(1),"先约好气垫球")
		var coins:int=p.coins
		var start:String="跟 Nobi" if first==0 else "跟 Bobo"
		if g.ui.page!="手帐":g.ui.show_page("手帐")
		g.ui.section("约好了")
		var before:=anchor()
		check(push("下午一起") and push(start),"两家店都能先去")
		check(d.active and d.scene==first and not g.ui.visible,"进入分组")
		if not d.active:break
		for i in 3:read_line()
		check(d.line==3,"按键翻页")
		key(KEY_ESCAPE)
		check(not d.active and g.ui.visible and before==anchor() and p.coins==coins,"中途回手帐不动生活")
		restore()
		p=sim.days.purse
		before=anchor()
		check(push("接着逛") and push("接着看") and d.line==3 and d.scene==first,"选择之前读档回到原句")
		var old_speed=sim.pace
		sim.pace=0.
		check(g.music.room(g)==(g.music.HOME if first==0 else g.music.MARKET),"暂停生活时演出仍有音乐")
		sim.pace=old_speed
		read_line()
		read_line()
		check(d.choosing() and d.buttons.size()==2 and d.line==4,"下一句不能代选")
		key(KEY_1+first)
		check(d.line==5 and not d.choosing() and d.note.first==first,"数字键选择")
		key(KEY_ESCAPE)
		check(anchor()==before and g.art.clothes.size()==5,"服装试用不落档")
		restore()
		p=sim.days.purse
		before=anchor()
		check(push("接着逛") and push("接着看") and d.scene==first and d.line==5,"选过之后读档保留这一家剩余对白")
		d.skip_to_choice()
		read_line()
		check(d.scene==1-first and d.line==0,"看完后再换一家")
		if not d.active:break
		d.skip.pressed.emit()
		check(d.line==0 and not d.choosing(),"无按下记录的释放不能跨句跳读")
		d.skip_to_choice()
		check(d.choosing(),"跳到选择就停")
		d.buttons[1-first].pressed.emit()
		d.skip_to_choice()
		read_line(KEY_F,true)
		check(d.scene==2 and d.note.car==1 and d.note.outfit==0,"合流后选择没丢")
		for i in 5:read_line()
		key(KEY_ESCAPE)
		check(p.coins==coins and anchor()==before,"贴便条前无奖励")
		restore()
		p=sim.days.purse
		before=anchor()
		check(push("接着逛") and push("接着看") and d.scene==2 and d.line==5,"存档接车尾原句")
		for i in 3:read_line()
		check(not sim.done.has(d.BOOKMARK),"贴好便条后撤书签")
		check(not d.active and p.coins==coins+8 and Note.load_note(sim).kept and p.quest==1,"第一次八枚，旧约仍在")
		before[1]+=8
		check(before==anchor(),"合流后只多 8 枚萝卜币，队伍、衣服、桌子和地点不变")
		restore()
		p=sim.days.purse
		before=anchor()
		var old:=Note.load_note(sim)
		check(push("再逛一次") and push(start) and d.replay,"重看")
		for i in 2:
			d.skip_to_choice()
			key(KEY_2 if d.scene==0 else KEY_1)
			d.skip_to_choice()
			read_line()
		check(d.scene==2 and d.note.car==0 and d.note.outfit==1,"重看可换选项")
		d.skip_to_choice()
		read_line(KEY_ENTER)
		check(not d.active and Note.load_note(sim)==old and p.coins==coins+8 and anchor()==before,"重看不覆盖不重领")
		await process_frame
		check(g.find_children("BorrowedTrain","",true,false).is_empty(),"借用的火车已撤下")
	check(heard>15,"实际对白触发")
	print("OUTING ",count," checks ",bad," failures voices ",heard)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.user_save))
	g.queue_free()
	await process_frame
	quit(1 if bad else 0)
