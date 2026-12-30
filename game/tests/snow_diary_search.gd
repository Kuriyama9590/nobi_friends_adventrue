extends SceneTree
## 隔离的生活档。只用已冲印的样本编号和给定入镜位，不验证渲染、快门或 PNG。
const Life = preload("res://snow_street/life.tscn")
const Diary = preload("res://snow_street/family_diary.gd")
const Search = preload("res://snow_street/family_diary_search.gd")
const FILE := "user://diary_search.cfg"
const FIRST := 20261225
var checks := 0
var failed := 0
var game
var sim
var ui

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var folder := OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower()+"/"
	var user := OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not folder.begins_with(base) or not user.begins_with(folder):
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, item: String) -> void:
	checks += 1
	if not ok: failed += 1
	print("OK " if ok else "FAIL ", item)

func press(title: String) -> bool:
	for button in ui.content.find_children("*","Button",true,false):
		if button.visible and not button.disabled and button.text==title:
			button.pressed.emit()
			return true
	return false

func picture(id: String, bits: int) -> void:
	sim.days.add_print(id,"Nobi 和大家",false)
	sim.days.diary.add_photo(sim,id,bits)

func query(category: String, people: int, date := 0) -> Dictionary:
	var search := Search.new()
	search.category = category
	search.people = people
	return search.find(sim,date)

func memories() -> void:
	var before: ConfigFile = sim.snapshot()
	for choice in ["decline","cancel","accept"]:
		check(sim.read_config(before),"回到未邀请时 "+choice)
		var diary = sim.days.diary
		var bonds = sim.days.bonds
		bonds.meal(sim,[0,1],"胡萝卜浓汤")
		sim.minutes += 8
		bonds.meal(sim,[1,0],"胡萝卜浓汤")
		check(diary.pages[FIRST].lines.size()==1 and diary.pages[FIRST].lines[0].time==760 and bonds.events.size()==1,"同桌重试，保留首次顺序和时间 "+choice)
		sim.date=26
		for n in 13: sim.update(.12,Vector2.ZERO,true)
		check(not bonds.invite.is_empty(),"次日真实邀请 "+choice)
		if bonds.invite.is_empty():continue
		var id: int = bonds.invite.event
		check(bonds.respond(sim,"decline" if choice=="decline" else "accept",id) and not bonds.respond(sim,"accept",id),"拒绝重复按钮 "+choice)
		if choice=="cancel":
			bonds.cancel(sim)
			bonds.cancel(sim)
		check(sim.save_at(FILE) and sim.read_at(FILE),"回复后重读 "+choice)
		for n in 70: sim.update(.12,Vector2.ZERO,true)
		var match_days := query("共同回忆",3)
		check(sim.days.bonds.replies.size()==1 and sim.days.bonds.replies[0].answer==choice,"只回复一次 "+choice)
		if choice=="accept":
			check(match_days.keys()==[FIRST+1] and match_days[FIRST+1].lines.size()==1 and query("共同回忆",4).is_empty(),"重读后只完成一次，旁观者查不到")
		else:
			check(match_days.is_empty() and query("共同回忆",0).is_empty(),"不造回忆 "+choice)
	check(sim.read_config(before),"回到原档")

func samples() -> void:
	var d = sim.days.diary
	d.add_photo(sim,"999",3)
	d.record(sim,"围桌",[1,1],"重名")
	d.record(sim,"围桌",[0],"  ")
	check(d.pages.is_empty(),"未冲印、错误名单、空白不造页")
	d.record(sim,"厨房",[0,1],"一起做汤")
	d.record(sim,"厨房",[1,0],"一起做汤")
	d.record(sim,"散步",[4],"旁观者在别处散步")
	check(query("全部",3)[FIRST].lines.size()==2 and query("全部",17).is_empty(),"主厨有别，分开活动不拼名单")
	var craft = sim.days.craft
	check(craft.finish(sim)==-1,"空稿没有作品")
	for i in 2:
		check(craft.stamp(1,Vector2i(101,120),1) and craft.finish(sim)==i,"真实同名作品 "+str(i))
	check(not craft.gift(sim,0,0) and craft.gift(sim,0,1) and not craft.gift(sim,0,1),"失败、转赠和重试")
	check(query("作品",3)[FIRST].works=={0:1} and query("作品",1)[FIRST].works.size()==2 and query("作品",4).is_empty(),"按同一件的历史筛，重名分号，拒绝不留痕")
	picture("100",0)
	picture("101",4)
	picture("102",5)
	check(sim.days.bonds.photo(sim,"102",5) and not sim.days.bonds.photo(sim,"102",5),"实际合影只记一次")
	picture("103",9)
	d.add_photo(sim,"103",31)
	sim.days.add_print("104","旧合影",false)
	d.add_photo(sim,"104")
	check(sim.days.bonds.photo(sim,"104",6),"无入镜字段的旧合影")
	sim.days.add_print("105","全家合影",false)
	d.add_photo(sim,"105")
	check(query("有照片",0)[FIRST].photos==["100","101","102","103","104","105"],"空镜、单人、合影及旧照按原顺序")
	check(query("合影",0)[FIRST].photos==["102","103","104"] and query("合影",3).is_empty(),"不凭标题、同日人物、单人或空镜猜合影")
	check(query("有照片",4)[FIRST].photos==["101","102","104"] and query("五只一起",0).is_empty(),"旧合影只按原编号补名单，重试不覆盖")
	sim.date=26
	d.add_photo(sim,"103",31)
	check(not d.pages.has(FIRST+1),"跨日重试不复制原片")
	picture("106",31)
	check(query("五只一起",0).keys()==[FIRST+1] and query("合影",31,FIRST).is_empty(),"仅五只合影也能按日期找到")
	var expected: Dictionary = d.save()
	check(sim.save_at(FILE) and sim.read_at(FILE) and sim.days.diary.save()==expected,"磁盘往返保留入镜位和旧照")
	check(query("合影",5,FIRST)[FIRST].photos==["102"] and query("作品",3,FIRST)[FIRST].works=={0:1},"读后按原日期、合影与作品查找")
	var old := expected.duplicate(true)
	for page in old.pages.values(): page.erase("framed")
	var duplicate: Dictionary = old.pages[FIRST].lines.front().duplicate(true)
	duplicate.time += 1
	old.pages[FIRST].lines.append(duplicate)
	var loaded := Diary.new()
	check(loaded.restore(old) and Diary.visible_lines(loaded.pages[FIRST]).size()==old.pages[FIRST].lines.size()-1 and loaded.save()==old,"旧日记展示去重，保留原存档")
	check(sim.days.diary.restore(old) and query("合影",0,FIRST)[FIRST].photos==["102","104"] and query("合影",31).is_empty(),"老档无入镜表只取有凭据的合影")
	check(sim.days.diary.restore(expected),"恢复新档")
	var mismatched := expected.duplicate(true)
	mismatched.pages[FIRST].photos.erase("104")
	mismatched.pages[FIRST+1].photos.append("104")
	check(sim.days.diary.restore(mismatched) and query("合影",6,FIRST+1)[FIRST+1].photos==["106"],"同编号异日不借名单")
	check(sim.days.diary.restore(expected),"恢复原片日期")
	for bad in [null,[],{"103":32},{"103":-1},{"103":true},{"999":3}]:
		var broken: Dictionary = sim.days.save()
		broken.diary.pages[FIRST].framed=bad
		check(not sim.days.restore(broken) and sim.days.diary.save()==expected,"坏入镜表原子拒绝 "+str(bad))

func controls() -> void:
	var d = sim.days.diary
	var before: Dictionary = d.save()
	ui.show_page("家庭日记")
	var pages = ui.family_pages
	check(press("找一天") and press("合影") and press(sim.HEROES[0]) and press(sim.HEROES[2]),"真实按钮选择两位")
	check(press("2026.12.25") and pages.photo=="102" and pages.key==FIRST and not press("下一张 ›"),"排除当天其他照片和未命中封面")
	check(press("返回查找") and pages.search.people==5 and press("回到原来那页") and pages.key==FIRST+1 and pages.photo=="106","返回保留条件和原页")
	check(press("找一天") and press("合影") and press(sim.HEROES[2]) and press("2026.12.25") and press("下一张 ›") and pages.photo=="104","只在命中照片间切换")
	check(press("翻翻相册") and ui.page=="手帐" and ui.section_name=="留影" and sim.days.photos[ui.photo_ix].id=="104","相册按编号定位，非最新张")
	ui.show_page("")
	ui.show_page("家庭日记")
	check(press("找一天") and press("作品") and press(sim.HEROES[1]) and press("2026.12.25"),"按收件人翻到真实作品")
	check(press(sim.days.craft.label(0,true)) and ui.page=="手工台" and ui.craft_menu._selected==0 and ui.craft_menu._note==1,"次日原作背面精确到该次赠送")
	check(d.save()==before,"查找、回看、读留言不写日记")
	ui.show_page("")

func limits() -> void:
	var d = sim.days.diary
	sim.date=25
	for i in 40:
		d.record(sim,"散步",[4],"第%d次散步"%i)
		picture(str(200+i),3)
	var page: Dictionary = d.pages[FIRST]
	check(page.photos.size()==Diary.DAILY_PHOTOS and page.framed.size()==Diary.DAILY_PHOTOS and page.cover=="100" and not page.framed.has("102"),"容量淘汰同步名单，保留封面")
	check(Diary.new().restore(d.save()) and query("合影",5,FIRST).is_empty(),"已淘汰合影不串到其他编号")
	check(not page.lines.any(func(line):return line.kind=="手工") and query("作品",3)[FIRST].works=={0:1},"原作历史独立于日记行上限")
	for day in range(18,25):
		sim.date=day
		d.record(sim,"散步",[4],"这天散步")
	ui.show_page("家庭日记")
	check(press("找一天") and press(sim.HEROES[4]) and press("更早") and press("2026.12.18") and ui.family_pages.key==20261218,"按伙伴跨页找具体日期")
	check(press("返回查找") and ui.family_pages.shelf==1 and press("更新") and ui.family_pages.shelf==0,"查找翻页往返")
	ui.show_page("")

func run() -> void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	ui=game.ui
	ui.motion_off=true
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=25
	sim.minutes=760.
	for i in 5:
		var actor: Dictionary = sim.people[i]
		actor.zone=1
		actor.p=Vector2(5.4+i*.91,4.64)
		actor.auto=true
		actor.next_idle=500.
	sim.select(0)
	memories()
	samples()
	controls()
	limits()
	game.free()
	print("DIARY_SEARCH checks=",checks," failures=",failed)
	quit(1 if failed else 0)
