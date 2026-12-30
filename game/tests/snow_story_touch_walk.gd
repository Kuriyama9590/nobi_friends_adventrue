extends "res://tests/snow_full_story_walk.gd"
## 八批 36。--headless --audio-driver Dummy --script res://tests/snow_story_touch_walk.gd -- --isolated --touch-preview
## 复用旧专项的隔离、逐节点时钟和逐步通行检查。输入只发根视口，不模拟键鼠。
## 正式导航代走，分镜按游戏时钟自动落位。仅途中催写自动档、围炉故障为夹具，存读菜单也用触摸。
# 五处都避开自动观看的默认结局，防止只点中按钮、实际仍被代选。
const PICKS:={"scarf":["tassel","shared"],"star":["bobo","push"],"photo":["yesbi","catch"],
	"book":["leaf","peek"],"midnight":["bobo","hug"]}
const GIFTS:=["sock","sill","unbox","wind","little","retrieve","unwrap","swirl","mitt","handle","clip",
	"stocking","print","match","gift","unfold","insert","place"]
var ui
var taps:=0
var gifts:=[]
var restores:=[]
var rhythm:=[]
var together:=[]
var turn_count:=0
var midnight_seen:=false
var watched_flight:=false
var served:=false

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	var base:=ProjectSettings.globalize_path("res://builds/verify/snow_story_touch_walk").replace("\\","/").simplify_path().to_lower()+"/"
	var app:=OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower().trim_suffix("/")+"/"
	if "--touch-preview" not in args or "--free-life" in args or "--arcade" in args \
			or not OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower().begins_with(app):
		printerr("ABORT 需要隔离的正式手机封面入口")
		quit(2)
		return
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		if not OS.get_environment(key).replace("\\","/").simplify_path().to_lower().begins_with(base):
			printerr("ABORT 未隔离 ",key)
			quit(2)
			return
	# 父类还核对 --isolated、headless、Dummy、用户路径和空白存档目录。
	super._initialize()

func finger(at:Vector2,down:bool,cancel:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=0
	e.position=at
	e.pressed=down
	e.canceled=cancel
	root.push_input(e,true)
	if down:taps+=1

func tap(b:Button,what:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,what+" 可用"):return false
	var box:=b.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,b.size)
	var at:=box.get_center()
	if not check(box.has_area() and root.get_visible_rect().has_point(at),what+" 在屏内 "+str(box)):return false
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true,CONNECT_ONE_SHOT)
	finger(at,true)
	finger(at,false)
	return check(hit[0],what+" 触摸未命中 "+str(at))

func button(parent:Node,label:String)->Button:
	for b:Button in parent.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text==label:return b
	return null

func start_story()->void:
	root.size=Vector2i(1280,800)
	DisplayServer.window_set_size(root.size)
	node_added.connect(on_added)
	if not check(change_scene_to_packed(Life)==OK,"正式 life.tscn"):return
	await scene_changed
	node_added.disconnect(on_added)
	game=current_scene
	game.set_process(false)
	game.music.enabled=false
	game.chatter.enabled=false
	game.eve.audio=false
	sim=game.sim
	tale=game.tale
	ui=game.ui
	await process_frame
	if not check(ui.phone and not ui.motion_off and game.title.active,"手机封面，保留动效"):return
	var panel=game.title.panel
	if not tap(panel.daily_tab,"查看日常") or not check(game.title.daily,"日常页签"):return
	if not tap(panel.story_tab,"圣诞故事") or not check(not game.title.daily and not panel.resume.visible,"新故事档位"):return
	if not tap(panel.start,"开始故事"):return
	await process_frame
	if not check(game.welcome.active and game.welcome.first and not game.title.active,"进入首次登记"):return
	var card=game.welcome.panel
	var prior:String=card.edit.text
	if not tap(card.dice,"换一个建议名"):return
	if not check(prior!=card.edit.text and not card.opt.button_pressed,"登记默认不分享"):return
	if not tap(card.enter,"离线登记"):return
	await process_frame
	if not check(not game.welcome.active and not game.stats.allowed and not game.stats.local_id.is_empty(),"离线进入"):return
	check(game.autosave.active and game.autosave.slot==game.user_save and game.user_save==game.title.story_path,"故事独立槽")
	game.autosave.written.connect(on_write)
	game.eve.episode_closed.connect(record_close)
	check(sim.people.size()==5 and sim.people.all(func(a):return a.zone==1 and a.look==12),"五只毛衫开局")
	check(sim.bag.money==150 and not sim.days.purse.unlocked,"初始余额与锁定")
	check(tale.action=="hello" and Book.stamp(tale.st)=="paper:0" and tale.st.auto_read,"开场等玩家答应")
	if not tap(tale.paper.reading,"手动阅读"):return
	check(not tale.st.auto_read,"关闭自动阅读")
	print("COVER life.tscn phone=",ui.phone," viewport=",root.get_visible_rect()," registration=offline")

# 用真实抽屉保存、继续上次。读指定的手动档走时光页，等开合动画结束才继续触摸。
func storage(label:String)->bool:
	if not tap(ui.compact,"菜单") or not check(ui.expanded,"展开菜单"):return false
	var drawer=ui.drawer.drawer
	if label=="读手动存档":
		if not tap(button(drawer,"时光"),"时光") or not check(ui.page=="时光","存档与时间"):return false
		await ui.page_motion.finished
		if not tap(button(ui.panel,label),label) or not check(ui.page=="","读档收起时光"):return false
		await ui.page_motion.finished
		return check(game.autosave.loaded==game.user_save,"接回手动档")
	if not tap(ui.drawer.change,"存档与设置") or not tap(button(drawer,label),label):return false
	if label=="保存":
		if not check(FileAccess.file_exists(game.user_save) and not game.confirming_save(),"手动档落盘"):return false
		if not tap(button(drawer,"收起"),"收起存档抽屉"):return false
	else:
		if not check(game.autosave.loaded in game.autosave.auto_paths,"接回自动档"):return false
	return check(not ui.expanded and ui.page=="","归还操作")

func road_snapshot()->Array:
	return sim.people.map(func(a):return [a.zone,a.p,a.tasks.duplicate(true)])

func restore_road()->void:
	var saved:=road_snapshot()
	var at:Vector2=sim.actor().p
	if not check(game.autosave.flush(game),"途中催写自动档"):return
	for i in 4:walk_frame("octopus")
	if not check(at.distance_to(sim.actor().p)>.1,"存后继续走"):return
	if not await storage("继续上次"):return
	if not check(tale.moving and tale.st.key=="octopus" and Routes.travelling(sim),"接回章鱼烧导航"):return
	var now:=road_snapshot()
	for i in 5:
		check(saved[i][0]==now[i][0] and saved[i][1].distance_to(now[i][1])<.001 and saved[i][2]==now[i][2],"恢复脚点与行程 "+str(i))
	restored_route=true
	restores.append("octopus")
	print("RESTORE octopus all five via menu auto")

func restore_sentence(stamp:String)->void:
	var original:Array=tale.current.duplicate()
	var history:Dictionary=sim.days.eve.save()
	var cue:String=sim.done.tale_cue
	if not await storage("保存"):return
	if not tap(tale.paper.primary,"读档前翻一句 "+stamp):return
	if not check(tale.st.line==int(stamp.get_slice(":",1))+1,"真实离开存档句 "+stamp):return
	game._process(DT)
	if not await storage("读手动存档"):return
	check(Book.stamp(tale.st)==stamp and tale.talking and tale.current==original and tale.old.text==original[1],"读回原句 "+stamp)
	check(sim.days.eve.save()==history and sim.done.tale_cue==cue and not tale.st.auto_read,"近景、动作和手动阅读保留")
	if stamp=="meal:3":
		check(not sim.meeting and soup()==0 and sim.dirty_dishes==before_dinner+1,"读回不再分汤")
	else:
		check(cue==stamp and tale.action=="" and sim.done.tale_red_thread and sim.done.tale_melody,"红提手拆过不再拆")
	restores.append(stamp)
	print("RESTORE ",stamp," via 时光")

func supper()->void:
	match dinner_stage:
		0:
			if not check(tale.wait_for=="dinner" and tale.paper.primary.disabled and tale.paper.secondary.text=="稍后再来","集合中禁止推进"):return
			if not check(sim.people.all(func(a):return a.tasks.size()==1 and a.tasks[0].kind=="围炉"),"五份围炉任务"):return
			if not tap(tale.paper.secondary,"稍后再来"):return
			if not check(tale.st.away and not sim.meeting and not tale.busy() and soup()==1,"暂离未扣汤"):return
			if not await storage("保存") or not tap(tale.paper.primary,"暂离后继续"):return
			if not check(sim.meeting and not tale.st.away,"先回集合"):return
			if not await storage("读手动存档"):return
			if not check(tale.st.away and not sim.meeting and not tale.busy() and soup()==1,"读回暂离档"):return
			restores.append("meal-away")
			if not tap(tale.paper.primary,"读档后继续集合"):return
			if not check(tale.guiding() and sim.meeting and soup()==1 and not sim.waiting_for_supper().is_empty(),"未到齐，继续集合"):return
			print("RESTORE meal-away; FIXTURE leave_supper before arrival")
			sim.leave_supper()
			dinner_stage=1
		1:
			if not check(tale.wait_for=="blocked" and tale.paper.primary.text=="继续集合" and soup()==1 and not tale.talking,"中断不念词，可重试"):return
			if not tap(tale.paper.primary,"继续集合"):return
			check(sim.meeting and tale.wait_for=="dinner","重试恢复集合")
			dinner_stage=2
		2:
			if sim.story>0. and not served:
				check(sim.waiting_for_supper().is_empty() and not sim.meeting and sim.done.get("tale_soup_shared",false),"到齐才分汤")
				served=true
			if not tale.talking:return
			check(served and tale.st.line==0 and tale.current==Book.Pages.meal.lines[0],"重试后从第一句开始")
			check(soup()==0 and sim.days.shared==Meals.SOUP and sim.dirty_dishes==before_dinner+1,"只分一锅")
			dinner_stage=3
			print("RETRY meal served once")

func record_close(scene:String,done:bool)->void:
	if done:
		episodes.append(scene)
		check(sim.days.eve.last(scene)==PICKS[scene][1],"触摸结局入册 "+scene)
	else:
		check(scene=="star" and not retried_scene and sim.days.eve.last(scene)=="","只主动退出一次饼干近景")

func scene_tap(key:String,cancel:=false)->bool:
	var eve=game.eve
	var st=eve.story
	var area:Rect2=eve.hud.areas.get(key,Rect2())
	var at:=area.get_center()
	if not check(area.has_area() and root.get_visible_rect().has_point(at),"近景按钮可见 "+key):return false
	var phase:String=st.phase
	finger(at,true)
	var control=eve.controls
	check(control.pointer==0 and control.target==key and control.button_rect==area,"按下归属 "+key)
	if key=="ear":
		for i in 24:game._process(DT)
		check(st.holding and st.phase=="hold","按住托耳")
	finger(at,false,cancel)
	print("SCENE ",st.scene,"/",phase," ",key," canceled=",cancel," result=",st.result)
	return check(control.pointer==control.IDLE and control.fingers.is_empty() and not st.holding,"松手清理 "+key)

func scene_step()->void:
	var eve=game.eve
	var st=eve.story
	if st.waiting_for_choice() and st.u()>=1.:
		var k:String=st.scene
		if not check(tale.episode==k and not st.auto_play and st.result=="" and sim.days.eve.last(k)=="","满窗仍等手选 "+k):return
		if k=="star" and not retried_scene:
			if not scene_tap("nobi",true):return
			if not check(st.waiting_for_choice() and st.result=="","系统取消不代选"):return
			if not scene_tap("return"):return
			if not check(not eve.active and tale.st.away and sim.days.eve.last(k)=="","退出不写结局"):return
			game._process(DT)
			if not tap(tale.paper.primary,"重试饼干"):return
			check(tale.guiding() and tale.action=="scene" and Book.stamp(tale.st)=="star:0","回原邀请")
			retried_scene=true
			print("RETRY star")
			return
		if k=="midnight":
			midnight_seen=check(eve.clock_start>0. and sim.date==24,"近景先响零点钟，生活日期待换")
		var pick:Array=PICKS[k]
		if not check(pick[1]!=st.BRANCHES[k+"/"+st.phase],"选非默认结局 "+k):return
		if not scene_tap(pick[0]):return
		check(st.result==pick[1] and sim.days.eve.last(k)=="","选定且未提前入册 "+k)
		return
	match st.scene+"/"+st.phase:
		"star/follow":if scene_tap("bobo"):check(st.phase=="nibble","尝一口")
		"book/read":if scene_tap("ear"):check(st.phase=="cover","松手落耳")
		"photo/invite":if scene_tap("camera"):check(st.phase=="frame","取景")
		"photo/frame":
			if st.u()>=.58 and scene_tap("reflection"):check(st.phase=="turn","喊回 Banban")
		"midnight/invite":if scene_tap("bobo"):check(st.phase=="first","第一抱")
		"midnight/next":if scene_tap("banban"):check(st.joined and st.phase=="group","轮到 Banban")

func cue_step(stamp:String)->void:
	var action:String=tale.action
	if action=="beat" and (tale.beats.count>=3 or tale.beats.since<.64):return
	if not check(Book.CUES.has(stamp) and Book.CUES[stamp][0]==action and tale.old.mode=="talk","正式动作 "+stamp):return
	var other:=action in ["bowl","sew","place"]
	var b:Button=tale.paper.secondary if other else tale.paper.primary
	var money:int=sim.bag.money
	var price:=Meals.total(sim,action)
	var hits:int=tale.beats.count
	var k:String=tale.st.key
	if not check(b.text!="" and b.text==(tale.old.secondary if other else tale.old.primary),"选项文字 "+stamp):return
	if action=="insert" and not check(b.text=="收好五只的画" and not tale.has_print(),"无合照改用画"):return
	if action=="hello":
		check(tale.old.text==Book.Pages.paper.lines[0][1],"第一句邀请")
		lines[stamp]=true
	print("CUE ",stamp," ",action," ",b.text)
	if not tap(b,stamp+" "+action):return
	if action!="beat" and not (action=="scene" and k=="star" and retried_scene):
		check(not cues.has(stamp),"只执行一次 "+stamp)
	cues[stamp]=action
	if action in GIFTS:
		check(sim.done.get("tale_cue","")==stamp,"记住礼物动作 "+action)
		gifts.append(action)
	match action:
		"buy","snack","order":
			check(price>0 and sim.bag.money==money-price,"结账一次 "+stamp)
			if k=="market":check(sim.bag.quantity(5,"胡萝卜")==2,"两根胡萝卜进公共包")
			if k=="milk":check(sim.bag.quantity(5,"牛奶")==1 and sim.bag.money==140,"牛奶进公共包")
			if k=="candy":check(sim.bag.money==113,"四摊共 27 枚")
			if action=="order":check(price==40 and game.art.table_zone==0 and game.art.diners.size()==5,"五只点三道菜")
		"cook":
			for i in 5:
				var jobs:Array=sim.people[i].tasks
				check(jobs.size()==1 and jobs[0].kind==("烹饪" if i==4 else "备餐"),"备餐分工 "+str(i))
			check(soup()==0,"入队未出锅")
		"scene":check(game.eve.active and tale.episode==k and game.eve.story.scene==k,"从邀请进近景 "+k)
		"beat":
			check(tale.beats.player and not tale.beats.automatic and tale.beats.count==hits+1,"手敲第 "+str(hits+1)+" 下")
			if k=="pot" and hits==2:rhythm=sim.done.tale_rhythm.duplicate()
		"wait":check(tale.wait_for=="rhythm" and tale.beats.automatic and tale.beats.taps==rhythm,"次日回敲昨晚节奏")
		"bowl":check(tale.st.bowl==1,"一人一半")
		"clothes":check(sim.done.tale_wore_gala and sim.people.all(func(a):return a.look==11),"五只一起换装")
		"sew":check(sim.done.tale_red_thread,"红色提手")
		"bath","sleep":
			check(tale.wait_for==action and sim.people.all(func(a):return not a.tasks.is_empty() and a.tasks[0].get("tale_pose","")==k),"五人排队 "+action)
		"morning":check(tale.sleigh.active and not tale.sleigh.replay and sim.done.tale_flight==0,"关灯进入首飞")
		"little":check(sim.done.tale_melody and sim.done.tale_visit,"八音盒响")
		"place":check(sim.done.tale_album==1,"圣诞树旁")
		"end":check(tale.st.key=="end" and sim.date==25 and sim.minutes==751,"25 日 12:31 散场")

func read_paper()->void:
	if tale.cutting or tale.wait_for!="" or tale.age<.4 or not tale.paper.is_visible_in_tree():return
	var stamp:=Book.stamp(tale.st)
	if not tale.talking:
		if tale.action!="":cue_step(stamp)
		return
	if not check(tale.current.size()>=2 and tale.old.get("text","")==tale.current[1] and tale.paper.primary.text=="下一句","当前对白 "+stamp):return
	if tale.paper.revealing_subtitle():
		if not tap(tale.paper.primary,"补全 "+stamp):return
		check(Book.stamp(tale.st)==stamp and not tale.paper.revealing_subtitle(),"补字不翻页 "+stamp)
		return
	if tale._turn_guard>0.:return
	var subtitle:Label=tale.paper._text_label
	if not check(subtitle.is_visible_in_tree() and subtitle.text==tale.current[1] and subtitle.visible_ratio==1.,"纸签完整显示 "+stamp):return
	if stamp in ["meal:3","parcels:4"] and stamp not in restores:
		await restore_sentence(stamp)
		return
	if not tap(tale.paper.primary,"翻句 "+stamp):return
	if not check(Book.stamp(tale.st)!=stamp,"手动推进 "+stamp):return
	turn_count+=1
	lines[stamp]=true

func flight()->void:
	var sleigh=tale.sleigh
	flight_frames+=1
	if flight_frames==40:
		var at:float=sleigh.elapsed
		if not tap(sleigh.hold,"暂停雪橇"):return
		game._process(DT)
		check(sleigh.paused and sleigh.elapsed==at,"雪橇停在原拍")
		if not tap(sleigh.hold,"继续雪橇"):return
		watched_flight=check(not sleigh.paused and not sleigh.replay,"继续首飞")

func walk_story()->void:
	var tag:=""
	var unchanged:=0
	for frame in 24000:
		if failures:return
		var k:String=tale.st.key
		if nodes.is_empty() or nodes.back()!=k:
			enter_node(k)
			check(sim.year==2026 and sim.month==12 and not tale.st.auto_read,"固定年月、手动阅读 "+k)
			if k=="quilt":check(midnight_seen and sim.story_seen and sim.minutes==8,"零点后换日")
			if k=="morning":check(sim.done.tale_visit and not sim.done.has("tale_flight") and not sim.done.get("tale_melody",false),"飞行结束才见礼物")
		if failures or k=="end":return
		var here:="%s %s %s moving=%s episode=%s"%[Book.stamp(tale.st),tale.wait_for,tale.action,tale.moving,tale.episode]
		if here!=tag:
			tag=here
			unchanged=0
		unchanged+=1
		if unchanged>1200 or tale.st.away:
			check(false,"停滞或意外离开 "+tag)
			return
		if tale.moving:
			if k=="octopus" and route_frames==12 and not restored_route:await restore_road()
			if failures:return
			walk_frame(k)
		else:
			if tale.wait_for=="bath" and "bath" not in together and sim.people.all(func(a):return a.busy.begins_with("泡澡")):together.append("bath")
			if tale.wait_for=="sleep" and "sleep" not in together and sim.people.all(func(a):return a.busy=="睡觉"):together.append("sleep")
			if tale.sleigh.active:flight()
			elif game.eve.active:scene_step()
			elif k=="meal" and dinner_stage<3:await supper()
			else:await read_paper()
			if failures:return
			# 散场后下一帧开始自由计时。
			if tale.st.key!="end":game._process(DT)
		if frame%60==0:await process_frame
	check(false,"超出总帧数")

func check_result()->void:
	check(not tale.guiding() and not tale.st.active() and tale.st.key=="end" and not tale.paper.visible and not sim.days.daily_home(),"故事结束后自由生活")
	check(sim.done.get("tale_terrace",false) and sim.days.purse.unlocked and sim.bag.money==73 and sim.days.purse.coins==73,"露台午饭、解锁与余额")
	check(sim.people.all(func(a):return a.look==11) and sim.days.has_look(11,0),"五套圣诞装")
	check(sim.done.get("shared_bed",false) and sim.done.get("tale_album",-1)==1 and sim.done.get("tale_red_thread",false),"共眠、树旁相册和红提手")
	check(sim.done.get("tale_visit",false) and sim.done.get("tale_melody",false),"雪橇与八音盒")
	check(rhythm.size()==2 and sim.done.get("tale_rhythm",[])==rhythm and tale.st.bowl==1 and sim.days.shared==Meals.SOUP and soup()==0,"三下、分碗与浓汤")
	check(sim.days.photos.is_empty() and not tale.has_print(),"无头不伪造合影")
	for k in Book.EPISODES:
		check(sim.days.eve.last(k)==PICKS[k][1] and sim.days.eve.save().seen.get(k,[])==[PICKS[k][1]],"各幕只记手选分支 "+k)
	check(not game.stats.allowed and game.user_save==game.title.story_path and not FileAccess.file_exists(game.title.daily_path),"不分享、不串档")
	for path in game.autosave.paths_for(game.title.daily_path):
		check(not FileAccess.file_exists(path),"日常自动槽未写入 "+path)

func finish_story()->void:
	check(nodes.size()==42 and nodes==tale.st.ORDER,"41 节与 end")
	check(walks.size()==11 and Book.STEPS.all(func(k):return walks.count(k)==1),"11 段导航逐步完成")
	check(cues.has_all(Book.CUES.keys()) and gifts==GIFTS,"全部动作与礼物顺序")
	for k in Book.Pages:
		for index in Book.Pages[k].lines.size():
			var stamp:="%s:%d"%[k,index]
			check(lines.has(stamp),"未跳过 "+stamp)
	check(turn_count+1==lines.size(),"除开场邀请外逐句触摸")
	check(episodes==Book.EPISODES and retried_scene and restored_route and dinner_stage==3 and served,"五幕、暂离、重试与恢复")
	check(watched_flight and flight_frames*DT>=tale.sleigh.LENGTH-DT and together==["bath","sleep"],"全员泡汤共眠、雪橇完整播放")
	check(game.art.table_zone==0 and game.art.diners.size()==5,"散场五人仍在桌边")
	check(game.autosave.error.is_empty() and auto_writes>=2,"自动档有效")
	check_result()
	if failures or not await storage("保存"):return
	var at:float=sim.minutes
	for i in 5:game._process(DT)
	check(sim.minutes>at,"时钟恢复")
	if not await storage("读手动存档"):return
	check(sim.date==25 and sim.minutes==at,"散场读回同一天同一分钟")
	check_result()
	restores.append("end")
	check(restores==["meal-away","meal:3","octopus","parcels:4","end"],"五处读档")
	print("RESTORE end via 时光; restores=",restores)

func run()->void:
	await start_story()
	if not failures:await walk_story()
	if not failures:await finish_story()
	if is_instance_valid(game):
		if failures:print("STATE ",tale.st.save()," action=",tale.action," wait=",tale.wait_for," page=",ui.page," episode=",tale.episode)
		game.free()
		await process_frame
	print("STORY_TOUCH_WALK ",checks," checks, ",failures," failures, nodes=",nodes.size()," walks=",walks.size()," cues=",cues.size(),
		" lines=",lines.size()," episodes=",episodes.size()," gifts=",gifts.size()," restores=",restores.size()," taps=",taps," autos=",auto_writes)
	quit(int(failures>0))
