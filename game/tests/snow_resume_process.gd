extends SceneTree
## 每个阶段由新进程运行。以正常入口启动，只操作隔离的存档和未勾选共享的测试身份。
const STAGES:=["talk","walking","pause","check","kitchen","photo","eve","flight","outing","choice","reward","manual"]
const EXPECT:="user://expected_checkpoint.cfg"
var game
var failures:=0
var checks:=0
var phase:=""
var note:=ConfigFile.new()

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var folder:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var allowed:=ProjectSettings.globalize_path("res://builds/verify/shift-resume/").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not folder.begins_with(allowed) or not "--isolated" in flags or flags[-1] not in STAGES:
		printerr("只能用 verify_snow_resume.ps1 在隔离目录无窗静音执行。")
		quit(2)
		return
	phase=flags[-1]
	go.call_deferred()

func expect(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",phase," ",what)

func remember(key:String)->void:
	var s=game.sim
	note.set_value(key,"key",s.days.tale.key)
	note.set_value(key,"line",s.days.tale.line)
	note.set_value(key,"p",s.actor().p)
	note.set_value(key,"zone",s.actor().zone)
	note.set_value(key,"money",s.bag.money)
	note.set_value(key,"moving",game.tale.moving)
	note.set_value(key,"bag",s.bag.dump())
	note.set_value(key,"story_log",s.story_log.duplicate(true))
	expect(note.save(EXPECT)==OK,"保存独立对照")
	print("LEAVE ",key," ",s.days.tale.key," ",s.days.tale.line," ",s.actor().p," ",s.bag.money)

func compare(key:String)->void:
	var s=game.sim
	expect(s.days.tale.key==note.get_value(key,"key"),"章节")
	expect(s.days.tale.line==note.get_value(key,"line"),"对白行号")
	expect(s.actor().zone==note.get_value(key,"zone"),"区域")
	expect(s.actor().p.distance_to(note.get_value(key,"p"))<.001,"落脚点")
	expect(s.bag.money==note.get_value(key,"money") and s.days.purse.coins==s.bag.money and s.bag.dump()==note.get_value(key,"bag"),"食材和萝卜币")
	expect(game.tale.moving==note.get_value(key,"moving"),"接着走")
	var log:Array=note.get_value(key,"story_log")
	expect(s.story_log.slice(0,log.size())==log,"保留中断前看到的对白和顺序")
	expect(not game.welcome.active and not game.stats.allowed,"本机登记和数据分享开关独立")
	print("RETURN ",key," ",s.days.tale.key," ",s.days.tale.line," ",s.actor().p," ",s.bag.money," ",game.autosave.loaded)

func play(until:String)->bool:
	var t=game.tale
	for i in 18000:
		game._process(.08)
		if until=="line" and t.talking and t.st.line>=2:return true
		if until=="walking" and t.moving and t.st.key=="milk" and game.sim.actor().zone==0:return true
		if until=="arrived" and t.st.key=="poster" and t.talking:return true
		if until=="cut" and t.st.key=="kitchen" and t.before_cut():return true
		if until=="photo" and game.eve.active and t.episode=="photo" and game.eve.story.phase=="pick" and game.eve.story.u()>=1.:return true
		if until=="flight" and t.sleigh.active and t.sleigh.elapsed>=6.:return true
		if until=="bed" and t.st.key=="quilt" and t.talking and t.st.line>=2:return true
		if until=="end" and t.st.key=="end":return true
		if game.eve.active:
			if game.eve.paused:game.eve.freeze(false)
			preload("res://tests/snow_choice_driver.gd").answer(game.eve)
			continue
		if t.sleigh.active or t.moving or t.cutting or t.wait_for!="":continue
		if t.action=="beat":
			if t.beats.count<3 and t.beats.since>.64:t.choose()
		elif (t.talking or t.action!="") and t.age>.78:t.choose()
	return false

func go()->void:
	if phase!="talk" and note.load(EXPECT)!=OK:
		quit(3)
		return
	if change_scene_to_file("res://snow_street/life.tscn")!=OK:
		quit(4)
		return
	for i in 5:await process_frame
	game=current_scene
	game.set_process(false)
	var title=game.title.panel
	expect(game.title.active,"打开标题")
	if phase=="talk":
		expect(not title.resume.visible,"空档不显示继续")
		title.start.pressed.emit()
		expect(game.welcome.active,"初次登记")
		game.welcome.panel.edit.text="冬日接续"
		game.welcome.panel.opt.button_pressed=false
		game.welcome.submit()
		expect(play("line"),"走到故事第一段中间")
		game.save_game()
		remember("manual")
		note.set_value("manual","digest",FileAccess.get_sha256(game.user_save))
		game.tale.choose()
		for i in 6:game._process(.08)
		expect(game.tale.st.line!=note.get_value("manual","line"),"手动档和自动档进度不同")
		remember("talk")
		# 直接退出，走场景卸载时的同步落盘，不调用保存接口。
	else:
		expect(title.resume.visible and title.manual.visible,"继续与读手动档分开")
		expect(FileAccess.get_sha256(game.user_save)==note.get_value("manual","digest"),"手动档字节未被改写")
		if phase=="manual":title.manual.pressed.emit()
		else:title.resume.pressed.emit()
		expect(not game.title.active,"已离开标题")
		match phase:
			"walking":
				compare("talk")
				expect(play("walking"),"买菜后正在过街")
				remember(phase)
				game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			"pause":
				compare("walking")
				expect(play("arrived"),"继续买牛奶直至摊前")
				remember(phase)
				game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
				# 排除正常退出兜底，下一次只能读到已在挂起时落盘的进度。
				game.autosave.active=false
			"check":
				compare("pause")
				expect(play("cut"),"在进厨房的淡出途中退出")
				expect(game.sim.actor().zone==24,"离开前还在便利店")
			"kitchen":
				expect(game.tale.st.key=="kitchen" and game.sim.actor().zone==1,"转场存档先安置五人")
				expect(game.sim.people.all(func(a):return a.zone==1),"五只都到家")
				expect(game.sim.bag.money==140,"不再扣买牛奶的钱")
				expect(play("photo"),"走完做饭和夜市，合影停在选择")
				expect(game.sim.days.eve.last("photo")=="" and not game.sim.story_log.is_empty(),"选之前未写入合影结局")
				remember("photo")
				game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
				game.autosave.active=false
			"photo":
				compare("photo")
				expect(not game.eve.active and game.tale.st.key=="photo" and game.tale.action=="scene","未完成的合影回到邀请，不替玩家选择")
				expect(game.sim.days.eve.last("photo")=="" and game.sim.days.photos.is_empty(),"无凭空出现的结局和照片")
				game.tale.choose()
				expect(game.eve.active and game.eve.story.scene=="photo" and game.eve.story.clock<.01,"主动重进从近景开头演")
				expect(play("bed"),"走完合影和温泉")
				expect(game.sim.days.eve.last("photo")=="sit","只记下重进后选的那种结尾")
				expect(game.sim.people.all(func(a):return a.look==11),"圣诞装到手")
				remember("bed")
			"eve":
				compare("bed")
				expect(play("flight"),"看到雪橇飞行中段")
				note.set_value("flight","elapsed",game.tale.sleigh.elapsed)
				remember("flight")
				game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
				game.autosave.active=false
			"flight":
				compare("flight")
				expect(game.tale.sleigh.active and absf(game.tale.sleigh.elapsed-note.get_value("flight","elapsed"))<=.011,"首看雪橇按原时刻续播")
				expect(play("end"),"过夜、开礼物、出门到午饭后")
				expect(game.sim.days.purse.unlocked and game.sim.bag.money==73 and game.sim.days.purse.coins==73,"散场没有重复消费")
				note.set_value("outing","entry",game.sim.bag.money)
				expect(note.save(EXPECT)==OK,"保存出游入场余额")
				game.outing.enter(0)
				for j in 3:game.outing.next()
				expect(game.outing.active and game.outing.line==3,"在裁缝铺对白中退出")
			"outing":
				expect(game.sim.days.tale.key=="end" and game.sim.days.purse.unlocked,"邀约仍开放")
				expect(game.sim.done.get("outing_page",[])==[0,3] and game.outing.resume.slice(0,2)==[0,3],"手帐留下邀约中的那一句")
				game.outing.enter(0)
				expect(game.outing.active and game.outing.line==3,"再赴约接上一句")
				game.outing.next()
				expect(game.outing.choosing(),"再读一句进入选择")
				game.outing.pick(1)
				expect(game.outing.line==5 and game.outing.note.outfit==1,"选择写进便条，停在回应")
				expect(game.sim.bag.money==note.get_value("outing","entry") and game.sim.days.purse.coins==game.sim.bag.money,"选好衣服尚未领币")
				remember("choice")
				game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
				game.autosave.active=false
			"choice":
				compare("choice")
				var before_note:int=game.sim.bag.money
				expect(game.outing.resume.slice(0,2)==[0,5],"出游做出选择后换进程保留回应位置")
				game.outing.enter(0)
				expect(game.outing.active and game.outing.line==5 and game.outing.note.outfit==1 and not game.outing.choosing(),"重进不会再要求作选择")
				for j in 120:
					if not game.outing.active:break
					if game.outing.choosing():game.outing.pick(0)
					else:game.outing.next()
				expect(not game.outing.active and game.sim.days.purse.coins==before_note+8 and game.sim.bag.money==before_note+8,"贴好便条奖励八枚萝卜币")
			"reward":
				var before_replay:int=game.sim.bag.money
				expect(before_replay==int(note.get_value("choice","money"))+8 and game.sim.days.purse.coins==before_replay and game.outing.resume.is_empty(),"奖励和已读进度保留")
				game.outing.enter(0)
				expect(game.outing.replay,"重看进入回放")
				for j in 120:
					if not game.outing.active:break
					if game.outing.choosing():game.outing.pick(1)
					else:game.outing.next()
				expect(game.sim.days.purse.coins==before_replay and game.sim.bag.money==before_replay,"重看不重复领奖")
				game.autosave.active=false
			"manual":
				compare("manual")
				game.autosave.active=false
	print("RESUME ",OS.get_process_id()," ",phase," ",checks," checks ",failures," failures")
	quit(1 if failures else 0)
