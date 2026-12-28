extends SceneTree
## 从真实手帐按钮进入五幕，走完两种或三种分支。仅使用独立 APPDATA、无头和 Dummy。
const Eve=preload("res://snow_street/eve_story.gd")
const CLUE=preload("res://snow_street/journal_page.gd").CLUE
const OPTIONS=preload("res://snow_street/eve_memory.gd").OPTIONS
const DIR:="res://builds/verify/"
const PICK:={"shared":["wait","tassel"],"wrist":["wait","bobo"],"big":["choose","nobi"],
	"push":["choose","bobo"],"turn":["listen","bibi"],"peek":["listen","leaf"],
	"center":["pick","gap"],"catch":["pick","yesbi"],"sit":["pick","banban"],
	"hug":["ready","bobo"],"run":["ready","nobi"],"cheek":["ready","cheek"]}
var app
var ui
var earned:=[]
var failed:=0
var checks:=0

func _initialize()->void:
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path(DIR).replace("\\","/").to_lower().trim_suffix("/")+"/"
	if not user.begins_with(base) or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("仅允许隔离 user:// 于 ",DIR," 下并使用 --headless --audio-driver Dummy")
		quit(2)
		return
	create_timer(45.).timeout.connect(func():printerr("手帐测试超时");quit(2))
	run.call_deferred()

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",msg)

func button(text:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text.contains(text):return b
	return null

func tap(text:String)->bool:
	var b:=button(text)
	check(b!=null and not b.disabled,"没有可按的 "+text)
	if not b or b.disabled:return false
	b.pressed.emit()
	return true

func open_book()->void:
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.pressed=down
		key.keycode=KEY_J
		root.push_input(key,true)
	check(ui.page=="手帐","J 打开手帐")
	ui.section("平安夜")

func inspect_page(insert:bool)->void:
	var copy:=""
	for node in ui.content.find_children("*","Control",true,false):
		if node.is_visible_in_tree() and (node is Label or node is Button):copy+=node.text+"\n"
	check(ui.page=="手帐" and ui.section_name=="平安夜","仍在平安夜")
	check((button("回到故事")!=null)==insert,"夹页状态")
	if not insert and not earned.is_empty():
		var entry:=button("小纸条")
		check(entry!=null and entry.text.contains("%d/12"%earned.size()),"封面显示已看数量")
	for scene in Eve.ORDER:
		var title:=button(Eve.TITLES[scene])
		check(title!=null and not title.disabled,"重玩标题 "+scene)
		if not insert and not app.sim.days.eve.last(scene):
			check(copy.contains(Eve.HINTS[scene]),"未看过的提示 "+scene)
		if not insert and title:
			var icons:=title.find_children("*","TextureRect",true,false)
			check(not icons.is_empty() and icons[0].texture!=null,"图标 "+scene)
		var row:=""
		if title:
			for note in title.find_children("*","Label",true,false):
				if note.is_visible_in_tree():row+=note.text+"\n"
		for result in OPTIONS[scene]:
			check(row.count(CLUE[result])==int(insert and result not in earned),"夹页提示 "+result)
			var expected:bool=result in earned if insert else app.sim.days.eve.last(scene)==result
			check(copy.count(Eve.NOTES[result])==int(expected) and row.count(Eve.NOTES[result])==int(expected),"结尾遗漏、重复或剧透 "+result)

func play(scene:String,result:String)->void:
	if not tap(Eve.TITLES[scene]):return
	var stage=app.eve
	check(stage.active and stage.story.scene==scene,"启动 "+scene)
	for tick in 350:
		if not stage.active:break
		if PICK.has(result) and stage.story.phase==PICK[result][0]:
			if stage.story.waiting_for_choice():
				while stage.story.u()<1.:stage.step(.05)
				check(stage.story.waiting_for_choice() and stage.story.result=="",
					"手动满窗不默认收尾 "+scene+"/"+result)
			check(stage.story.choose(PICK[result][1]),"选择 "+result)
		stage.step(.1)
	check(not stage.active and app.sim.days.eve.last(scene)==result,"看完 "+result)
	if stage.active:stage.leave()
	if result not in earned:earned.append(result)
	print(scene,"/",result," 已得 ",earned.size())
	await process_frame

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	app.user_save="user://keepsakes_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(app)
	app.set_process(false)
	app.eve.audio=false
	ui=app.ui
	ui.motion_off=true
	open_book()
	await process_frame
	inspect_page(false)
	check(not button("小纸条"),"初始没有小纸条")
	await play("scarf","wrist")
	inspect_page(false)
	if tap("小纸条"):
		inspect_page(true)
		if tap(Eve.TITLES.book):
			check(app.eve.active,"从夹页重玩读书")
			app.eve.leave()
			await process_frame
			check(not app.sim.days.eve.last("book"),"中途离开不解锁")
			inspect_page(true)
		await play("scarf","wrist")
		inspect_page(true)
		for scene in Eve.ORDER:
			for result in OPTIONS[scene]:
				if result in earned:continue
				await play(scene,result)
				inspect_page(true)
		check(earned.size()==12,"收齐 12 条")
		var history:Dictionary=app.sim.days.eve.save()
		for scene in Eve.ORDER:check(history.seen.get(scene,[]).size()==OPTIONS[scene].size(),"去重 "+scene)
		tap("回到故事")
		inspect_page(false)
		tap("小纸条")
		ui.section("心愿")
		check(not button("回到故事") and not button("小纸条"),"心愿不显示夹页")
		ui.section("平安夜")
		inspect_page(false)
		check(app.sim.save_at(app.user_save),"写入手帐")
		check(app.sim.days.eve.restore({"last":{},"seen":{}}),"清空内存夹具")
		app.load_game()
		check(app.sim.days.eve.save()==history,"读档恢复 12 条")
		open_book()
		if tap("小纸条"):inspect_page(true)
	print("平安夜小纸条 ",earned.size(),"/12，检查 ",checks,"，失败 ",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
