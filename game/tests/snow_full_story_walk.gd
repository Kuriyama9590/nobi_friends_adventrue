extends SceneTree
## 八批 36。每轮用 builds/verify 下新的隔离目录，--headless --audio-driver Dummy --script res://tests/snow_full_story_walk.gd -- --isolated
## 按键只送给测试视口。沿用正式转场，不按「直接过去」。夹具仅用于制造集合故障、构造旧早餐档。
const Life=preload("res://snow_street/life.tscn")
const Book=preload("res://snow_street/tale_script.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const Meals=preload("res://snow_street/tale_meals.gd")
const Choices=preload("res://tests/snow_choice_driver.gd")
const DT:=.08
const LEGACY:="user://walk_old_breakfast.cfg"
var game
var sim
var tale
var checks:=0
var failures:=0
var nodes:=[]
var walks:=[]
var cues:={}
var lines:={}
var episodes:=[]
var auto_writes:=0
var old_run:=false
var retried_scene:=false
var restored_route:=false
var restored_line:=false
var saved_line:=[]
var flight_frames:=0
var dinner_stage:=0
var before_dinner:=0
var legacy_ready:=false
var route_frames:=0
var distances:=[]

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() \
			or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base):
		quit(2)
		return
	for path in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		if not OS.get_environment(path).replace("\\","/").simplify_path().to_lower().begins_with(base):
			printerr("ABORT 未隔离 ",path)
			quit(2)
			return
	for file in DirAccess.get_files_at("user://"):
		if file.ends_with(".cfg"):
			printerr("ABORT 需要全新测试目录")
			quit(2)
			return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func key(code:Key,ctrl:=false,hold_frame:=false)->void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.ctrl_pressed=ctrl
		event.pressed=down
		root.push_input(event,true)
		if down and hold_frame:game._process(DT)

func click(button:Button)->void:
	if not check(button.is_visible_in_tree() and not button.disabled,"按钮可按 "+button.text):return
	var at:=button.get_global_transform_with_canvas()*(button.size*.5)
	var move:=InputEventMouseMotion.new()
	move.position=at
	move.global_position=at
	root.push_input(move,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.position=at
		event.global_position=at
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)

func on_added(node:Node)->void:
	if node.scene_file_path!=Life.resource_path:return
	node.set_process(false)
	if old_run:node.user_save=LEGACY

func boot()->void:
	node_added.connect(on_added)
	if not check(change_scene_to_packed(Life)==OK,"正式生活入口"):return
	await scene_changed
	node_added.disconnect(on_added)
	game=current_scene
	game.set_process(false)
	game.music.enabled=false
	game.chatter.enabled=false
	game.eve.audio=false
	sim=game.sim
	tale=game.tale
	# 未登记进套件时，通用启动器可能附带 --free-life。此时显式打开同一个封面。
	if "--free-life" in OS.get_cmdline_user_args():
		print("FIXTURE --free-life 手动打开封面")
		game.title.open(game)
	await process_frame
	if not check(game.title.active and not game.ui.motion_off,"封面已开，保留行走动效"):return
	var panel=game.title.panel
	click(panel.story_tab)
	if not check(not game.title.daily and panel.resume.visible==old_run,"圣诞故事独立档位"):return
	click(panel.resume if old_run else panel.start)
	await process_frame
	if game.welcome.active:
		var card=game.welcome.panel
		if not check(not card.opt.button_pressed,"登记默认不分享"):return
		card.edit.text="StoryWalk36"
		click(card.enter)
		await process_frame
	if not check(not game.title.active and not game.welcome.active and not game.stats.allowed,"离线进入故事"):return
	check(game.autosave.active and game.autosave.slot==game.user_save,"自动槽已绑定")
	game.autosave.written.connect(on_write)
	game.eve.episode_closed.connect(on_close)
	if old_run:
		check(game.autosave.loaded==LEGACY and Book.stamp(tale.st)=="breakfast:0","封面继续旧档原句")
		check(sim.done.get("tale_melody",false) and sim.done.get("tale_visit",false) and sim.done.get("tale_toast_first",false),"旧档补旋律，保留先早餐顺序")
	else:
		check(tale.action=="hello" and Book.stamp(tale.st)=="paper:0","开场等玩家答应")
		check(sim.bag.money==150 and not sim.days.purse.unlocked and sim.people.all(func(a):return a.zone==1 and a.look==12),"五只毛衫开局，150 枚")
		key(KEY_SPACE)
		check(not tale.st.auto_read,"切到手动阅读")

func on_write(ok:bool,_usec:int,changed:bool)->void:
	if not ok:check(false,"自动档写入失败")
	elif changed:auto_writes+=1

func on_close(scene:String,done:bool)->void:
	if done:
		episodes.append(scene)
		check(sim.days.eve.last(scene)==Choices.ROUTE[scene][1],"近景结局入册 "+scene)
	else:check(scene=="star" and not retried_scene,"只主动退出一次饼干近景")

func enter_node(k:String)->void:
	var order:Array=["breakfast","parcels","stockings"] if old_run else tale.st.ORDER
	if not check(nodes.size()<order.size() and k==order[nodes.size()],"顺序 "+str(nodes)+" -> "+k):return
	nodes.append(k)
	var day:=25 if tale.st.ORDER.find(k)>=tale.st.ORDER.find("quilt") else 24
	var minute:int=537 if old_run and k=="parcels" else Book.CLOCK[k]
	check(sim.date==day and sim.minutes==minute,"固定日期时钟 "+k)
	print("NODE ",nodes.size()," ",k," date=",sim.date," minute=",sim.minutes," money=",sim.bag.money," moving=",tale.moving," cut=",tale.cutting," wait=",tale.wait_for)
	if old_run and k=="breakfast":
		check(Routes.arrived(sim,tale.station()),"旧档已在早餐桌旁")
	elif k in Book.STEPS:
		if not check(tale.moving and Routes.travelling(sim),"应有正式导航任务 "+k):return
		route_frames=0
		distances=[0.,0.,0.,0.,0.]
		for a in sim.people:
			check(not a.tasks.is_empty() and a.tasks[0].get("tale_route","")==tale.station(),"五只正式目的地 "+k)
	if k=="meal":
		before_dinner=sim.dirty_dishes
		check(sim.meeting and soup()==1 and not tale.talking,"敲锅后带一份汤集合")

func walk_frame(k:String)->void:
	var station:String=tale.station()
	var before:=[]
	for a in sim.people:before.append([a.zone,a.p])
	game._process(DT)
	route_frames+=1
	for i in 5:
		var a:Dictionary=sim.people[i]
		var p:Vector2=before[i][1]
		if not check(sim.nav.allows(a.zone,a.p),"%s 第%d只越界 %s"%[k,i,a.p]):return
		if before[i][0]==a.zone:
			var step:=p.distance_to(a.p)
			if not check(step<=1.2 and sim.nav.clear(a.zone,p,a.p),"%s 第%d只跳步或穿障 %s -> %s"%[k,i,p,a.p]):return
			distances[i]+=step
	if tale.moving:return
	check(route_frames>1 and distances.all(func(d):return d>.01),"人人实走 "+k)
	check(Routes.arrived(sim,station) and not Routes.travelling(sim),"五只到齐 "+station)
	walks.append(k)
	print("WALK ",k," -> ",station," frames=",route_frames," same_zone_m=",distances)

func restore_on_road()->void:
	var at:Vector2=sim.actor().p
	var tasks:Array=sim.actor().tasks.duplicate(true)
	if not check(game.autosave.flush(game),"章鱼烧途中自动档"):return
	for i in 4:walk_frame("octopus")
	check(at.distance_to(sim.actor().p)>.1,"存后继续走，区分原地未读")
	game.load_game()
	check(game.autosave.loaded in game.autosave.auto_paths and tale.moving and tale.st.key=="octopus","从自动槽接回导航")
	check(at.distance_to(sim.actor().p)<.001 and sim.actor().tasks==tasks,"恢复脚点和任务")
	restored_route=true
	print("RESTORE octopus ",game.autosave.loaded)

func episode()->void:
	var st=game.eve.story
	if not st.waiting_for_choice() or st.u()<1.:return
	if st.scene=="star" and not retried_scene:
		key(KEY_ESCAPE)
		check(not game.eve.active and tale.st.away and not sim.days.eve.seen("star","big"),"饼干退出不记完成")
		game._process(DT)
		click(tale.paper.primary)
		check(tale.guiding() and tale.action=="scene" and Book.stamp(tale.st)=="star:0","重试回原邀请")
		retried_scene=true
		print("RETRY star")
		return
	var choice:Array=Choices.ROUTE[st.scene]
	key(choice[0])
	check(st.result==choice[1],"近景按键 "+st.scene)

func soup()->int:
	return sim.bag.quantity(7,Meals.SOUP)

func dinner()->void:
	match dinner_stage:
		0:
			key(KEY_D,false,true)
			check(tale.guiding() and sim.meeting and tale.wait_for=="dinner" and soup()==1,"方向键不打散集合")
			click(tale.paper.secondary)
			if not check(tale.st.away and not sim.meeting and not tale.busy() and soup()==1,"主动稍后再来"):return
			key(KEY_S,true)
			check(FileAccess.file_exists(game.user_save) and not game.confirming_save(),"暂离手动存档")
			click(tale.paper.primary)
			check(sim.meeting and not tale.st.away,"先回集合再读暂离档")
			game.load_game(true)
			if not check(game.autosave.loaded==game.user_save and tale.st.away and not sim.meeting and soup()==1,"读回暂离状态"):return
			click(tale.paper.primary)
			check(tale.guiding() and sim.meeting and soup()==1,"继续集合未扣汤")
			# 故障注入。正常方向键已不能清空集合，模拟集合在有人未到时中断。
			sim.leave_supper()
			dinner_stage=1
			print("RESTORE meal away; FIXTURE leave_supper")
		1:
			if not check(tale.wait_for=="blocked" and tale.paper.primary.text=="继续集合" and soup()==1 and not tale.talking,"未到齐可重试，不提前念词"):return
			click(tale.paper.primary)
			check(sim.meeting and tale.wait_for=="dinner","点击继续集合")
			dinner_stage=2
		2:
			if not tale.talking:return
			check(tale.st.line==0 and tale.current==Book.Pages.meal.lines[0],"重试后从第一句开始")
			check(soup()==0 and sim.days.shared==Meals.SOUP and sim.dirty_dishes==before_dinner+1,"只分一锅")
			dinner_stage=3
			print("RETRY meal served once")

func restore_dialogue(stamp:String)->void:
	if stamp=="meal:3" and saved_line.is_empty():
		saved_line=tale.current.duplicate()
		key(KEY_S,true)
		check(not game.confirming_save(),"对白中途存档")
	elif stamp=="meal:4" and not restored_line:
		game.load_game(true)
		check(Book.stamp(tale.st)=="meal:3" and tale.talking and tale.current==saved_line,"读回上一句原文")
		check(not sim.meeting and soup()==0 and sim.dirty_dishes==before_dinner+1,"读回对白不再分汤")
		restored_line=true
		print("RESTORE meal:4 -> meal:3")

func make_legacy()->void:
	# 同 snow_sleigh，取自然抵达的早餐原档，仅去掉旧版没有的两个标志。
	key(KEY_S,true)
	var cfg:=ConfigFile.new()
	if not check(not game.confirming_save() and cfg.load(game.user_save)==OK,"早餐存盘"):return
	var done:Dictionary=cfg.get_value("life","done")
	if not check(done.erase("tale_visit") and done.erase("tale_melody"),"去掉旧版缺少的标志"):return
	cfg.set_value("life","done",done)
	legacy_ready=check(cfg.save(LEGACY)==OK,"写入独立旧版夹具")

func respond()->void:
	if tale.cutting or tale.wait_for!="" or tale.sleigh.active or tale.age<.4:return
	if not tale.paper.is_visible_in_tree():return
	var stamp:=Book.stamp(tale.st)
	if not old_run and stamp=="breakfast:0" and not legacy_ready:make_legacy()
	if tale.talking:
		if not lines.has(stamp):
			check(tale.current.size()>=2 and tale.old.get("text","")==tale.current[1],"纸签有当前句 "+stamp)
			lines[stamp]=true
		if not restored_line and tale.st.key=="meal":
			restore_dialogue(stamp)
			if restored_line or failures:return
		key(KEY_F)
		return
	var action:String=tale.action
	if action=="":return
	if action=="beat" and (tale.beats.count>=3 or tale.beats.since<.64):return
	if not check(Book.CUES.has(stamp) and Book.CUES[stamp][0]==action and not tale.paper.primary.disabled,"动作可操作 "+stamp):return
	cues[stamp]=action
	if action=="hello":lines[stamp]=true # 开头邀请就是 paper 第一句
	var money:int=sim.bag.money
	var price:=Meals.total(sim,action)
	key(KEY_F)
	if action in ["buy","snack","order"]:
		check(sim.bag.money==money-price and price>0,"只结一次账 "+stamp)

func play()->void:
	var tag:=""
	var unchanged:=0
	for frame in 24000:
		if failures:return
		var k:String=tale.st.key
		if nodes.is_empty() or nodes.back()!=k:enter_node(k)
		if failures or k=="end" or (old_run and k=="stockings"):return
		var here:="%s %s %s moving=%s episode=%s"%[Book.stamp(tale.st),tale.wait_for,tale.action,tale.moving,tale.episode]
		if tag!=here:
			tag=here
			unchanged=0
		unchanged+=1
		if unchanged>1200 or tale.st.away:
			check(false,"停滞或意外退场 "+tag)
			return
		if tale.moving:
			if k=="octopus" and route_frames==12 and not restored_route:restore_on_road()
			walk_frame(k)
		else:
			if tale.sleigh.active:flight_frames+=1
			elif game.eve.active:episode()
			elif k=="meal" and dinner_stage<3:dinner()
			else:respond()
			if failures:return
			# 散场的同一帧读取 12:31，下一帧已进入自由计时。
			if tale.st.key=="end":continue
			game._process(DT)
		if frame%60==0:await process_frame
	check(false,"超过总帧数")

func ending()->void:
	check(nodes.size()==42 and nodes==tale.st.ORDER,"逐个经过 41 节及 end")
	check(walks.size()==11 and Book.STEPS.all(func(k):return walks.count(k)==1),"全部 11 段导航")
	check(cues.has_all(Book.CUES.keys()),"所有动作均已操作")
	for k in Book.Pages:
		for index in Book.Pages[k].lines.size():
			var stamp:="%s:%d"%[k,index]
			check(lines.has(stamp),"未跳过 "+stamp)
	check(episodes==Book.EPISODES and retried_scene and restored_route and restored_line and dinner_stage==3,"五幕、退场、集合重试、途中恢复")
	check(flight_frames>1 and sim.done.get("tale_visit",false) and sim.done.get("tale_melody",false),"雪橇到访和八音盒")
	check(not tale.guiding() and not tale.st.active() and not tale.paper.visible and not sim.days.daily_home(),"故事结束进入自由生活")
	check(sim.done.get("tale_terrace",false) and game.art.table_zone==0 and game.art.diners.size()==5,"大排档五人午饭")
	check(sim.days.purse.unlocked and sim.bag.money==73 and sim.days.purse.coins==73,"150-10-27-40，解锁自由邀约")
	check(sim.people.all(func(a):return a.look==11) and sim.days.has_look(11,0),"五套圣诞装")
	check(sim.done.get("shared_bed",false) and sim.done.get("tale_album",-1)==0 and not sim.done.get("tale_red_thread",true),"共眠、矮柜、蓝提手")
	check(sim.done.has("tale_rhythm") and tale.st.bowl==0 and sim.days.shared==Meals.SOUP and soup()==0,"三下、分碗与浓汤")
	check(sim.days.photos.is_empty(),"无头不伪造合影")
	check(game.autosave.error.is_empty() and auto_writes>=2,"自动档有效")
	check(game.user_save==game.title.story_path and not FileAccess.file_exists(game.title.daily_path),"故事独立保存")
	for path in game.autosave.paths_for(game.title.daily_path):
		check(not FileAccess.file_exists(path),"日常自动槽未写入 "+path)
	key(KEY_S,true)
	var at:float=sim.minutes
	for i in 5:game._process(DT)
	check(sim.minutes>at,"散场时钟恢复")
	game.load_game(true)
	check(game.autosave.loaded==game.user_save and tale.st.key=="end" and sim.minutes==at and not tale.guiding(),"午饭后手动档恢复")
	check(sim.done.get("tale_terrace",false) and sim.days.purse.unlocked and sim.bag.money==73 and sim.days.purse.coins==73,"散场读档保留余额与解锁")
	check(legacy_ready,"已保留旧档样本")

func run()->void:
	await boot()
	if not failures:await play()
	if not failures:ending()
	print("MAIN nodes=",nodes.size()," walks=",walks," cues=",cues.size()," lines=",lines.size()," episodes=",episodes," flight_frames=",flight_frames," autos=",auto_writes)
	if not failures:
		old_run=true
		nodes.clear()
		await boot()
		if not failures:await play()
		if not failures:
			check(nodes==["breakfast","parcels","stockings"] and not sim.done.has("tale_toast_first"),"旧顺序只拆一次，不重播早晨")
			check(sim.bag.money==113 and sim.days.purse.coins==113,"旧档未再次消费")
	if is_instance_valid(game):
		if failures:
			print("STATE ",tale.st.save()," action=",tale.action," wait=",tale.wait_for," message=",sim.message)
			for a in sim.people:print("P ",a.zone," ",a.p," ",a.busy," ",a.tasks)
		game.free()
		await process_frame
	print("FULL_STORY_WALK ",checks," checks ",failures," failures")
	quit(int(failures>0))
