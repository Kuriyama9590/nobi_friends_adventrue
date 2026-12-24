extends SceneTree
## 真实的一锅浓汤。集合、分汤、对白、暂离和中断分别存读，检查不会跳过或重复做饭。
const Life=preload("res://snow_street/life.tscn")
const Meals=preload("res://snow_street/tale_meals.gd")
var game
var tale
var sim
var checks:=0
var faults:=0

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var root_dir:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not "--isolated" in flags or not "--free-life" in flags \
			or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(root_dir):
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,title:String)->void:
	checks+=1
	if not ok:
		faults+=1
		printerr("FAIL ",title)

func dishes()->int:
	return sim.bag.quantity(7,Meals.SOUP)

func reset_table()->void:
	sim.meeting=false
	sim.story=0.
	sim.days.shared=""
	sim.days.visiting=""
	sim.days.guest=""
	sim.days.night.ending=false
	for i in 5:sim.clear(i)
	for mark in ["tale_served","tale_refill","tale_cue","tale_soup_shared"]:sim.done.erase(mark)
	tale.st.key="pot"
	tale.st.line=0
	tale.st.away=false
	tale.st.auto_read=false
	tale.go_to(true)
	var stock:Dictionary=sim.bag.dump()
	for box in stock.boxes:box.clear()
	stock.boxes[6]={"胡萝卜":2,"牛奶":1}
	check(sim.bag.restore(stock),"两根胡萝卜一瓶牛奶")
	check(Meals.cook(sim),"五只按正常流程开始准备")
	for n in 360:
		if not tale.busy():break
		game._process(.08)
	check(dishes()==1 and not tale.busy(),"只做一份汤")
	tale.st.key="meal"
	tale.go_to(true)
	check(sim.meeting and not tale.talking and tale.wait_for=="dinner","从厨房喊大家围炉")

func roundtrip()->void:
	var count:int=sim.dirty_dishes
	game.save_game()
	check(not game.confirming_save() and FileAccess.file_exists(game.user_save),"在隔离档写入进度")
	sim.dirty_dishes=count+1
	game.load_game()
	check(sim.dirty_dishes==count,"确实从磁盘恢复，而非留在存之前的状态")

func finish_reunion(before:int)->void:
	var elapsed:=0.
	for n in 1200:
		if tale.talking:break
		elapsed+=.08
		game._process(.08)
	check(tale.talking and tale.st.key=="meal" and tale.st.line==0,"回到第一句（%s:%d，等待 %s，集合 %s）"%[tale.st.key,tale.st.line,tale.wait_for,sim.meeting])
	print("REUNION dishes=",before," seconds=",snappedf(elapsed,.01))
	check(dishes()==0 and sim.days.shared==Meals.SOUP,"上桌的是刚做的那锅汤")
	check(sim.dirty_dishes==before+1 and not sim.meeting,"只分一次汤")

func interrupt()->void:
	for i in 5:sim.clear(i)
	sim.meeting=false
	check(sim.done.get("tale_served",false) and not tale.busy() and sim.days.shared=="","有人提前离队，未分汤")

func go()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.user_save="user://supper_%d.cfg"%Time.get_ticks_usec()
	tale=game.tale
	sim=game.sim
	tale.begin()

	reset_table()
	var before:int=sim.dirty_dishes
	game._process(.08)
	roundtrip()
	check(not tale.talking and sim.meeting and dishes()==1,"集合途中读回，没提前用掉汤或念对白")
	for n in 300:
		if sim.story>0.:break
		game._process(.08)
	check(sim.story>0. and dishes()==0,"五只真的到齐并且用掉一份汤")
	roundtrip()
	check(not tale.talking and sim.story>0. and not sim.meeting,"围炉动画中途读回不重来")
	finish_reunion(before)
	roundtrip()
	finish_reunion(before)
	tale.st.line=3
	tale.read()
	var spoken:String=tale.current[1]
	roundtrip()
	check(tale.st.line==3 and tale.talking and tale.current[1]==spoken and sim.dirty_dishes==before+1,"保留念到的那句，不扣第二份汤")

	reset_table()
	before=sim.dirty_dishes
	interrupt()
	roundtrip()
	check(not tale.talking and sim.meeting and dishes()==1,"集合中断后还有汤，重新喊齐五只")
	finish_reunion(before)

	reset_table()
	before=sim.dirty_dishes
	interrupt()
	tale.leave()
	roundtrip()
	check(tale.st.away and not sim.meeting,"先逛逛时不强拉回餐桌")
	tale.resume()
	check(sim.meeting and not tale.talking,"回到故事后再邀请")
	finish_reunion(before)

	reset_table()
	interrupt()
	var stock:Dictionary=sim.bag.dump()
	stock.boxes[7].clear()
	check(sim.bag.restore(stock),"离开期间汤已被取走")
	roundtrip()
	check(not sim.meeting and not tale.talking and tale.st.key=="market" and tale.action=="buy","缺材料先回菜摊补齐")
	check(sim.done.get("tale_refill",false) and not sim.done.get("tale_served",false),"重做之前不算已上桌")
	reset_table()
	before=sim.dirty_dishes
	stock=sim.bag.dump()
	stock.boxes[0]["热可可"]=1
	stock.boxes[7]["热可可"]=1
	check(sim.bag.restore(stock),"另有一份留给赤狐的热可可")
	interrupt()
	tale.leave()
	sim.select(0)
	var jobs=sim.days.ledger
	check(sim.days.accept(sim,jobs.offers()[1].token),"接下赤狐在灯笼广场的委托")
	tale.resume()
	check(tale.st.away,"没送到前不丢下客人回到主线")
	for n in 1700:
		if jobs.history.has("赤狐"):break
		game._process(.08)
	check(jobs.history.has("赤狐") and sim.days.invite("赤狐"),"送完热可可后再约赤狐来家里")
	for i in 5:sim.clear(i)
	tale.resume()
	finish_reunion(before)
	check(sim.days.guest=="赤狐" and sim.bag.quantity(7,"热可可")==1,"故事不提前拿掉给客人的可可")
	if tale.st.key=="meal" and tale.talking:
		tale.leave()
		var gifts:int=sim.bag.quantity(5,"牛奶")
		game.celebrate()
		for n in 650:
			game._process(.08)
			if not sim.meeting and sim.story<=0.:break
		check(sim.days.shared=="热可可" and sim.days.guest=="","暂离后照常待客")
		check(sim.days.treats.get("赤狐",0)==1 and sim.bag.quantity(5,"牛奶")==gifts+1,"回礼进公共包一次")
		roundtrip()
		tale.resume()
		check(tale.st.key=="meal" and tale.st.line==0 and tale.talking and not sim.meeting,"招待过客人，回来仍然从第一句接着说")
		check(dishes()==0 and sim.dirty_dishes==before+2,"主线与待客各一次，不重复消耗")
		check(sim.days.treats.get("赤狐",0)==1 and sim.bag.quantity(5,"牛奶")==gifts+1,"读档后不重复送回礼")

	reset_table()
	interrupt()
	stock=sim.bag.dump()
	stock.boxes[7].clear()
	stock.boxes[6]={"胡萝卜":2,"牛奶":1}
	check(sim.bag.restore(stock),"桌上没汤，冰箱还有一份材料")
	game._process(.08)
	check(not sim.meeting and tale.st.key=="kitchen" and tale.action=="cook","直接回厨房重新煮，不用再去买菜")

	tale.choose()
	for n in 400:
		if not tale.busy():break
		game._process(.08)
	check(dishes()==1 and not tale.busy(),"按一起准备晚饭后，材料真正变成一锅汤")

	reset_table()
	before=sim.dirty_dishes
	interrupt()
	for n in 20:game._process(.08)
	check(tale.wait_for=="blocked" and not sim.meeting,"召集失败不反复触发围炉")
	tale.choose()
	check(sim.meeting and not tale.talking,"点再走一次才重新集合")
	finish_reunion(before)

	reset_table()
	sim.done.erase("tale_soup_shared")
	roundtrip()
	before=sim.dirty_dishes
	finish_reunion(before)
	sim.done.erase("tale_soup_shared")
	roundtrip()
	finish_reunion(before)
	print("SUPPER ",checks," checks ",faults," failures")
	game.queue_free()
	await process_frame
	quit(1 if faults else 0)
