extends SceneTree
## 在隔离 APPDATA 下驱动生活场景和真实手帐按钮，检查姿态骨骼及进度。无渲染帧断言。
const Life=preload("res://snow_street/life.tscn")
const PATH:="user://test_duet_home.cfg"
var game
var sim
var checks:=0
var failures:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1

func push(label:String)->bool:
	for b in game.ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and label in b.text:
			b.pressed.emit()
			return true
	return false

func drive(n:int)->void:
	for frame in n:game._process(.05)

func book()->void:
	game.ui.open_mail("心愿")
	game.ui.render()
	check(game.ui.page=="手帐" and game.ui.section_name=="约好了","约好了入口")

func reload_progress()->void:
	if game.ui.page!="":game.ui.show_page("")
	check(sim.read_at(PATH),"磁盘读回")
	game.after.reset()
	game._update_view()
	game.ui.render()

func roundtrip()->void:
	var before:Dictionary=sim.days.duet.save()
	check(sim.save_at(PATH),"存入测试档 "+sim.days.duet.state)
	reload_progress()
	check(sim.days.duet.save()==before and sim.days.duet.action=="","重进保留记忆，清理瞬时动作")

func hand(i:int)->float:
	return game.art.models[i].parts.right_hand.position.y

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	var entry_balance:int=sim.bag.money
	sim.days.tale.key="end"
	sim.date=31
	sim.minutes=1439.
	game.tale.complete()
	sim.select(3)
	for i in [3,4]:
		sim.clear(i)
		sim.people[i].zone=1
		sim.people[i].p=sim.PARTY[i]
		sim.people[i].auto=true
	sim.arcade={"stub":"12/31  Banban × Yesbi","tickets":6}
	var cfg:ConfigFile=sim.snapshot()
	var old:Dictionary=cfg.get_value("life","days")
	old.erase("duet")
	old.erase("diary")
	cfg.set_value("life","days",old)
	check(cfg.save(PATH)==OK,"构造无新字段的真实旧档")
	reload_progress()
	check(sim.days.duet.state=="waiting" and sim.days.diary.pages.is_empty(),"旧票根恢复无日记")
	roundtrip()
	book()
	var front:=false
	for button in game.ui.content.find_children("*","Button",true,false):
		if button.text.begins_with("去前院"):front=true
	check(front,"前院雪人入口")
	drive(40)
	check(sim.year==2027 and sim.month==1 and sim.date==1 and sim.days.duet.state=="waiting","翻手帐时自然跨年不抢场")
	game.ui.show_page("")
	game.art.moments.greet(game,3,"head",0)
	drive(12)
	check(sim.days.duet.state=="waiting","既有招呼未完继续等")
	game.art.moments.halt()
	var team:Array=sim.teams.duplicate(true)
	var resting:=hand(4)
	drive(14)
	var lifted:=hand(4)
	drive(6)
	check(sim.days.duet.action=="invite" and sim.days.duet.lead==4 and "Yesbi" in sim.message,"Yesbi 先敲")
	check(lifted>resting+8. and lifted>hand(4)+8.,"场景里确实抬手落拍")
	game.set_hero(4)
	drive(2)
	check(sim.days.duet.action=="" and sim.days.duet.state=="invited" and sim.teams==team,"切人不抢队")
	roundtrip()
	book()
	check(push("明天再约") and sim.days.duet.state=="later","手帐延期")
	game.ui.show_page("")
	drive(30)
	check(sim.days.duet.state=="later" and sim.days.diary.pages.is_empty(),"当天不催不记完成")
	sim.date=2
	drive(16)
	check(sim.days.duet.lead==3 and sim.days.duet.state=="invited","这回 Banban 先敲")
	book()
	check(push("这次算啦") and sim.days.duet.state=="declined","手帐婉拒")
	game.ui.show_page("")
	sim.date=3
	drive(30)
	check(sim.days.duet.state=="declined" and sim.days.diary.pages.is_empty(),"隔天不追问")
	sim.days.duet.remember(sim,3,4,"双鼓舞台",1,0,false)
	roundtrip()
	sim.date=4
	drive(16)
	book()
	sim.people[3].zone=0
	check(push("接上最后一拍") and sim.days.duet.state=="invited","离开后旧按钮不误接")
	sim.people[3].zone=1
	check(push("接上最后一拍") and game.ui.page=="" and sim.days.duet.action=="answer","接拍收起手帐")
	drive(30)
	var high:=hand(4)
	drive(5)
	check(high>hand(4)+8.,"搭档落下第三拍")
	check(sim.selected==4 and sim.teams==team and sim.people[3].tasks.is_empty() and sim.people[4].tasks.is_empty(),"接拍不改领队、队伍和待办")
	roundtrip()
	var page:Dictionary=sim.days.diary.pages.get(20270104,{})
	check(not page.is_empty() and page.lines.size()==1 and page.lines[0].kind=="合奏" and page.lines[0].who==[3,4] and "最后一拍" in page.lines[0].detail,"家中接拍日记一次，发起者在前")
	check(sim.arcade.tickets==6 and sim.arcade.stub=="12/31  Banban × Yesbi" and sim.days.purse.coins==entry_balance and sim.bag.money==entry_balance,"读档未补票根、奖励")
	book()
	sim.queue(3,1,sim.PARTY[3],"自己的待办")
	check(push("和老搭档再去双鼓舞台") and sim.days.purse.quest==-1 and sim.people[3].tasks.front().label=="自己的待办","再约不抢任务")
	sim.clear(3)
	check(push("和老搭档再去双鼓舞台") and game.after.walking==2 and sim.days.purse.quest==2,"明确点选才再赴约")
	for n in 4000:
		sim.update(.08,Vector2.ZERO,true)
		game.after.step()
		if game.arcade.active:break
	check(game.arcade.active and game.arcade.cast[game.arcade.partner]==4 and game.arcade.mode==1 and sim.teams==team,"实走回双鼓舞台，指名搭档")
	if game.arcade.active:game.arcade.leave()
	print("snow_duet_home checks=",checks," failures=",failures)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
