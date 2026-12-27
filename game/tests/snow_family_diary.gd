extends SceneTree
## 在临时用户目录里通过生活场景、实际日记按钮和磁盘读档走完两天。
const Life=preload("res://snow_street/life.tscn")
const Diary=preload("res://snow_street/family_diary.gd")
const FILE:="user://family_diary_test.cfg"
var checks:=0
var errors:=0
var game
var sim

func check(ok:bool,item:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL ",item)

func push(word:String)->bool:
	for b in game.ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			return true
	return false

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func invalid(before:Dictionary,key:int)->void:
	var d:=Diary.new()
	check(d.restore(before),"单独重建书页")
	for bad in [20260229,21000229,20261232,20260001,20290100,-1,"20261231",null]:
		var copy:=before.duplicate(true)
		copy.pages[bad]=copy.pages[key]
		check(not d.restore(copy) and d.save()==before,"日期损坏时不覆盖 "+str(bad))
	for bad in [{"sticker":42},{"cover":"99"},{"photos":["id"]},{"photos":["13","13"]},{"lines":[{}]},{"lines":[{"time":1440,"kind":"测试","who":[0],"detail":"…"}]}]:
		var copy:=before.duplicate(true)
		copy.pages[key].merge(bad,true)
		check(not d.restore(copy) and d.save()==before,"坏页 "+str(bad))
	check(Diary._date_ok(20280229) and Diary._date_ok(24000229),"闰日")
	check(not d.decorate(key,-1) and not d.set_cover(key,"11111111"),"拒绝非法装饰")
	var save:Dictionary=sim.days.save()
	var old:Dictionary=save.duplicate(true)
	for name in sim.days.FAMILY:old.erase(name)
	var clean=sim.Days.new()
	check(clean.restore(old) and clean.diary.pages.is_empty(),"老档不补造事件")
	for field in ["diary","duet","kitchen"]:
		var wrong:Dictionary=save.duplicate(true)
		wrong[field]=42
		check(not sim.days.restore(wrong) and sim.days.save()==save,"坏模块保留原数据 "+field)
	var empty:Dictionary=save.duplicate(true)
	empty.photos=[]
	check(not sim.days.restore(empty) and sim.days.save()==save,"相片索引不能越过相册")
	var cfg=sim.snapshot()
	cfg.set_value("life","days",empty)
	check(cfg.save(FILE)==OK and not sim.read_at(FILE) and sim.days.save()==save,"坏档完整回滚")

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	for i in 5:sim.clear(i)
	sim.date=31
	sim.month=12
	sim.year=2026
	sim.minutes=800.
	var ui=game.ui
	ui.show_page("生活")
	check(push("家庭日记") and ui.page=="家庭日记","生活进入日记")
	var d=sim.days.diary
	check(d.pages.is_empty(),"翻开新的一天不造记录")
	ui.show_page("")
	var day:=Diary.day(sim)
	d.record(sim,"试验",[],"无参与者")
	d.record(sim,"试验",[0,0],"重复")
	d.record(sim,"试验",[5],"未知")
	d.add_photo(sim,"../1")
	check(d.pages.is_empty(),"无效输入")
	sim.visit("厨房",false,"烹饪","胡萝卜浓汤",.4,true)
	for n in 1300:
		sim.update(.1,Vector2.ZERO,true)
		if sim.actor().tasks.is_empty():break
	check(d.pages.has(day),"实际做饭入册")
	if not d.pages.has(day):
		game.free()
		quit(1)
		return
	var leaf:Dictionary=d.pages[day]
	check(leaf.lines.size()==1 and leaf.lines[0].who==[sim.selected] and "胡萝卜浓汤" in leaf.lines[0].detail,"显示烹饪者和实际菜名")
	d.record(sim,leaf.lines[0].kind,leaf.lines[0].who,leaf.lines[0].detail)
	sim.visit("厨房",false,"烹饪","胡萝卜浓汤",.4,true)
	for n in 20:sim.update(.1,Vector2.ZERO,true)
	check(leaf.lines.size()==1,"同一事件及失败的烹饪不记两次")
	for id in ["100","101"]:
		sim.days.add_print(id,"一张合影",false)
		d.add_photo(sim,id)
		d.add_photo(sim,id)
	check(leaf.photos.size()==2 and leaf.cover=="100","自动封面及照片去重")
	ui.show_page("家庭日记")
	check(push("下一张") and push("设为封面") and leaf.cover=="101","缺本地图片时也可浏览对应索引")
	check(push("贴张贴纸") and push("胡萝卜") and leaf.sticker==4,"贴上胡萝卜")
	ui.show_page("")
	sim.minutes=1439.98
	sim.update(.06,Vector2.ZERO,true)
	check(Diary.day(sim)==20270101 and d.dates()==[20261231],"跨年不补空白页")
	sim.days.add_print("102","清晨",false)
	d.add_photo(sim,"102")
	check(d.pages[20270101].lines.is_empty() and d.dates()==[20270101,20261231],"只拍照也留下这一天")
	var expected:Dictionary=d.save()
	check(sim.save_at(FILE) and sim.read_at(FILE) and sim.days.diary.save()==expected,"存档读回两日记录")
	ui.show_page("家庭日记")
	check(push("前一页") and ui.family_pages.key==20261231 and ui.family_pages.photo=="101","按封面翻回昨天")
	check(push("今天") and ui.family_pages.key==20270101,"回到今天")
	check(push("翻翻相册") and ui.page=="手帐" and ui.section_name=="留影","从日记返回留影")
	ui.show_page("")
	invalid(expected,day)
	var stress:=Diary.new()
	for n in 90:
		stress.record(sim,"试验",[4],"第 %d 次"%n)
		stress.add_photo(sim,str(n))
	var busy:Dictionary=stress.pages[20270101]
	check(busy.photos.size()==Diary.DAILY_PHOTOS and busy.photos.front()=="0" and busy.photos.back()=="89","繁忙日保留封面和最新照片")
	check(busy.lines.size()==Diary.DAILY_LINES and busy.lines.front().detail=="第 0 次" and busy.lines.back().detail=="第 89 次","繁忙日保留首末事件")
	check(Diary.new().restore(stress.save()),"繁忙日读档")
	game.free()
	print("FAMILY_DIARY ",checks," checks ",errors," failures")
	quit(1 if errors else 0)
