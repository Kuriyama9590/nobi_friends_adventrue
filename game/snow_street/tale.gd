extends RefCounted
## 生活场景里的两日故事。原来的队伍、商店、厨房、相册和机台仍然各管自己的状态。
const Snow=preload("res://snow_street/snow_wishes.gd")
const Story=preload("res://snow_street/tale_state.gd")
const Guide=preload("res://snow_street/tale_guide.gd")
const Book=preload("res://snow_street/tale_script.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const Meals=preload("res://snow_street/tale_meals.gd")
const Ribbon=preload("res://snow_street/tale_ribbon.gd")
const Waiter=preload("res://snow_street/tale_beats.gd")
const Stage=preload("res://snow_street/tale_stage.gd")
const TURN_GUARD:=.30
var game
var sim
var st:Story:
	get:return sim.days.tale
var paper:Ribbon
var beats:=Waiter.new()
var stage:=Stage.new()
var dawn:=preload("res://snow_street/sleigh_dawn.gd").new()
var sleigh:=preload("res://snow_street/sleigh_visit.gd").new()
var prior_save:=false
var old:={}
var age:=0.
var timer:=0.
var moving:=false
var cutting:=false
var cut_left:=0.
var wait_for:=""
var talking:=false
var episode:=""
var pause_for:=0.
var assist:=false
var current:=[]
var action:=""
var pressed_at:=Vector2.INF
var id:=-10
var _turn_guard:=0.
var _pressed_line:=""
var fade:ColorRect
var running:=false

func setup(app)->void:
	game=app
	sim=game.sim
	paper=Ribbon.new()
	paper.name="StoryLetter"
	game.ui.add_child(paper)
	paper.hide()
	paper.setup(game.ui)
	paper.primary.button_down.connect(_primary_down)
	paper.primary.button_up.connect(_primary_up,CONNECT_DEFERRED)
	paper.primary.pressed.connect(_primary_pressed)
	paper.secondary.pressed.connect(choose.bind(true))
	paper.reading.pressed.connect(toggle)
	paper.away.pressed.connect(leave)
	paper.resume.pressed.connect(game.load_game)
	game.eve.episode_closed.connect(episode_closed)
	beats.setup(app)
	stage.setup(app)
	sleigh.setup(app)
	fade=ColorRect.new()
	fade.name="TurnThePage"
	fade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.color=Color("ffefd4",0.)
	game.ui.add_child(fade)
	fade.hide()
	running=true

func guiding()->bool:
	return running and st.active() and not st.away

func visible()->bool:
	return guiding() and game.ui.visible and game.ui.page=="" and not game.ui.expanded and not game.confirming_save() and not game.eve.active and not game.snapping and not game.arcade.active and not game.album_viewing()

func begin()->void:
	if not running or st.key!="":return
	sim.story_log.clear()
	# 只给新开故事的冰箱腾空。独立试玩和旧存档仍保留原来的那份菜。
	var bag:Dictionary=sim.bag.dump()
	bag.boxes[6].clear()
	sim.bag.restore(bag)
	st.key="paper"
	# 第一眼先认出五只。节日礼服留到晚饭后一起拆开。
	sim.days.first_christmas=sim.days.favorite.is_empty() and sim.people.all(func(a):return a.look<=6)
	if sim.days.first_christmas:
		for a in sim.people:a.look=12
	st.line=0
	prior_save=game.autosave.available(game.user_save)
	sim.story_seen=false
	sim.days.night.mute_until=0.
	sim.tree_on=false
	game.dusk=-1.
	game.flurries=-1.
	settle_controls()
	go_to(true)

# 日常存档从第一个周六的厨房开始。沿用 Pantry 的初始材料，不结算圣诞的任何章节。
func begin_daily()->void:
	if not running or st.key!="":return
	sim.story_log.clear()
	st.key=Story.DAILY
	sim.date=26
	sim.minutes=9.*60.
	sim.days.purse.unlock()
	sim.days.first_christmas=false
	var room:Array=sim.Plan.PLACES["厨房"]
	var at:=Vector2(room[1],room[2])
	for i in sim.people.size():
		sim.clear(i)
		var person:Dictionary=sim.people[i]
		person.zone=room[0]
		person.p=sim.position_for(room[0],at,i)
		person.face=0.
		person.look=12
	prior_save=false
	settle_controls()
	game.reset_camera()
	game.dusk=-1.
	game.flurries=-1.
	game.last_zone=-1
	game.after.reset()
	# 登记卡可能开很久。把第一件事放在可收起的生活入口，不启动限时消息。
	preload("res://snow_street/breakfast.gd").set_goal(sim,"active")

func settle_controls()->void:
	game.ui.expanded=false
	game.ui.sync_tray()
	game.interrupt_moment()
	game.clear_gesture()
	game.held.clear()
	game.pointing=false
	game.navigating=false
	game.bird=false
	game.oblique=false
	game.north.active=""
	game.art.moments.reset()
	game.camera.fov=48.
	game.camera.h_offset=0.
	game.camera.v_offset=0.
	sim.pace=1.

func reset()->void:
	game.yard.interrupt()
	_turn_guard=0.
	_pressed_line=""
	sleigh.stop()
	sleigh.bells.stop()
	timer=0.
	age=0.
	pause_for=0.
	cutting=false
	moving=false
	talking=false
	fade.hide()
	beats.reset()
	stage.clear()
	current=[]
	action=""
	wait_for=""
	episode=""
	old={}
	id=-10
	paper.hide()

# 淡出前半秒已经换了章节，人物仍在上一处。读回时要完成站位再打开对白。
func before_cut()->bool:
	return cutting and cut_left>=.21

func loaded()->void:
	stage.lunch.loaded(game)
	# 老档在早餐时还没拆过小包，保留这一趟的原顺序。散场后的老档直接摆好八音盒。
	if st.ORDER.find(st.key)>st.ORDER.find("morning") and not sim.done.has("tale_melody"):
		sim.done.tale_visit=true
		sim.done.tale_melody=true
		if st.key in ["breakfast","parcels"]:sim.done.tale_toast_first=true
	reset()
	prior_save=false
	var pending:bool=sim.restore_arrival
	sim.restore_arrival=false
	game.yard.loaded()
	if not guiding():return
	settle_controls()
	if pending:
		arrive()
		return
	if flight_pending():
		sleigh.play()
		return
	if Routes.travelling(sim):
		# 旧版合影后直接往温泉走，续档时将这一段的目的地改为前院。
		if station()=="front_yard" and sim.people.any(func(a):return not a.tasks.is_empty() and a.tasks[0].get("tale_route","")=="spring"):
			Routes.cancel(sim)
			go_to(false)
			return
		moving=true
		return
	if st.key in ["spring","quilt"] and sim.people.all(func(a):return not a.tasks.is_empty() and a.tasks[0].get("tale_pose","")==st.key):
		wait_for="bath" if st.key=="spring" else "sleep"
		return
	if sim.meeting and dinner_pending():
		wait_for="dinner"
		return
	if sim.meeting or sim.story>0. or busy():
		wait_for="loaded"
		return
	resume_page()

func resume_page()->void:
	# 等候中的读档和空闲读档走同一路。午餐只补座位，晚餐在分汤成功后才翻到第一句。
	if st.key=="lunch":sit_again()
	elif dinner_pending():go_to(true)
	elif station()=="front_yard" and not Routes.arrived(sim,"front_yard"):go_to(false)
	else:read()

# 仍沿用 spring:0 的选择和存档标记。选择泡汤后，原有浴池任务负责进门和入水。
func station()->String:
	if st.key=="spring" and st.line==0 and sim.done.get("tale_cue","")!="spring:0":return "front_yard"
	return Book.spot(st)

func dinner_pending()->bool:
	# tale_served 在喊大家集合时就写入了。有人中途离开，不能把集合当成已经喝过汤。
	if st.key!="meal" or st.line>0:return false
	# 旧档只有上一顿的菜名，新档单独记这一锅，离开去招待客人也不会丢。
	return not sim.done.get("tale_served",false) or not sim.done.get("tale_soup_shared",sim.days.shared==Meals.SOUP)

func busy()->bool:
	return sim.people.any(func(a):return not a.tasks.is_empty() or a.stair>=0. or a.busy!="")

func leave()->void:
	if not guiding() or game.eve.active or game.arcade.active:return
	if st.key=="meal":
		sim.leave_supper()
		# 上桌已经扣过汤。暂离时收好这段近景，回来接第一句，别连播零点。
		if sim.story>0. and sim.done.get("tale_soup_shared",false):
			sim.story=0.
			sim.days.night.ending=false
	Routes.cancel(sim)
	st.away=true
	prior_save=false
	reset()
	game.held.clear()
	game.clear_gesture()
	game.navigating=false
	game.pointing=false
	game.camera.fov=48.
	game.camera.h_offset=0.
	game.camera.v_offset=0.
	game.tracked=Vector3.INF
	game.ui.show()
	game._update_view()
	game.ui.render()

func resume()->void:
	if not st.active() or not st.away:return
	if busy() or sim.meeting or sim.story>0. or sim.days.night.active>=0:
		game.ui.notice("等大家忙完这一件，咱们再接着玩。")
		return
	st.away=false
	settle_controls()
	go_to(true)

func story_time()->void:
	if st.key in ["quilt","morning"]:
		sim.done.shared_bed=true
		sim.done.folded=false
	sim.year=2026
	sim.month=12
	sim.date=25 if st.ORDER.find(st.key)>=st.ORDER.find("quilt") else 24
	if sim.date==25:sim.story_seen=true
	sim.minutes=float(Book.CLOCK[st.key])
	if st.key=="parcels" and sim.done.get("tale_toast_first",false):sim.minutes=537.

func go_to(instant:bool)->void:
	if st.key=="end":
		story_time()
		complete()
		return
	if not guiding():return
	story_time()
	wait_for=""
	age=0.
	talking=false
	current=[]
	action=""
	beats.reset()
	stage.clear()
	if Book.CAST.has(st.key):sim.select(Book.CAST[st.key])
	if st.key=="lunch" and game.art.table_zone==0:
		wait_for="lunch"
		return
	if game.art.table_zone>=0:game.art.leave_table()
	if dinner_pending():
		if sim.bag.quantity(7,Meals.SOUP)==0:
			sim.done.erase("tale_served")
			recover_food()
			return
		wait_for="dinner"
		sim.done.tale_served=true
		sim.done.tale_soup_shared=false
		game.celebrate()
		return
	if not instant and not game.ui.motion_off:
		if st.key in Book.STEPS and not Routes.arrived(sim,station()) and Routes.go(sim,station(),false):
			moving=true
			return
		# 同一处的动作和反应连在一起，不做空转场。
		if st.key not in ["menu","poster","cook","bowl","star","photo","book","sewing","clock","midnight","stockings","prints","parcel","album","mantel","encore"]:
			cutting=true
			cut_left=.42
			fade.color=Color("fff2d8",0.)
			fade.show()
			return
	arrive()

func arrive()->void:
	moving=false
	age=0.
	if busy() and not Routes.travelling(sim):
		wait_for="loaded"
		return
	if not Routes.go(sim,station(),true):
		wait_for="blocked"
		return
	game.last_zone=-1
	game.dusk=-1.
	game.flurries=-1.
	game.tracked=Vector3.INF
	game.north.active=""
	if st.key=="lunch":sit_again()
	# 自动读跨幕也会走到这里。首句从真正显示起算，赶路本身不受限制。
	else:read()

func sit_again()->void:
	if game.art.table_zone!=0:game.shop_sit(true)
	if game.art.table_zone==0:wait_for="lunch"
	else:wait_for="blocked"

func recover_food()->void:
	var food:=Meals.missing(sim)
	if food=="":
		st.key="kitchen"
		st.line=Book.Pages.kitchen.lines.size()
	else:
		st.key="market" if food=="胡萝卜" else "milk"
		st.line=Book.Pages[st.key].lines.size()
		sim.done.tale_refill=true
	sim.done.erase("tale_cue")
	game.ui.notice("锅里还缺几样菜，咱们补齐这一份就回家。")
	go_to(true)

func flight_pending()->bool:
	return st.key=="quilt" and st.line==6 and sim.done.has("tale_flight") and not sim.done.get("tale_visit",false)

func turn_page()->void:
	if sim.done.get("tale_toast_first",false):
		if st.key=="breakfast":
			st.key="parcels"
			st.line=0
			return
		if st.key=="parcels":
			st.key="stockings"
			st.line=0
			sim.done.erase("tale_toast_first")
			return
	st.advance()

func next()->void:
	if not guiding():return
	if st.key in ["spring","quilt"]:
		for a in sim.people:
			if not a.tasks.is_empty():a.tasks[0].erase("tale_pose")
	if busy() and not st.key=="walk":
		wait_for="next"
		talking=false
		action=""
		return
	if sim.done.get("tale_refill",false) and st.key in ["market","milk"]:
		sim.done.erase("tale_refill")
		recover_food()
		return
	turn_page()
	go_to(false)

func read()->void:
	if not guiding():return
	id=-10
	_turn_guard=0.
	wait_for=""
	age=0.
	if flight_pending():
		sleigh.play()
		return
	var stamp:=Book.stamp(st)
	var cue:Array=Book.CUES.get(stamp,[])
	if not cue.is_empty() and sim.done.get("tale_cue","")!=stamp:
		action=cue[0]
		talking=false
		current=[cue[1],cue[2]]
		if action=="bath":
			current=[4,"雪人戴好围巾啦。咱们穿过客厅，去后院泡温泉吧！"] if Snow.memory(sim)>=0 else [4,"前院的雪还这么厚！先陪我堆个雪人再去泡汤，好不好？"]
		if action=="beat":beats.start(sim,3,false)
		return
	action=""
	current=Book.content(st)
	if st.key=="hearth" and Snow.memory(sim)>=0:
		match st.line:
			2:current=[3,"咦，这不是昨天那个雪人吗？连围巾都是"+game.yard.SCARVES[Snow.memory(sim)]+"的！"]
			3:current=[4,"它真的来找我们了！Nobi，你先别碰它的鼻子。"]
			6:current=[4,"我昨晚请它帮忙看的。快挨着我蹲下，他还会从松树后面飞过去。"]
	if st.key=="album" and st.line in [7,8,9] and not has_print():
		current=[[3,"连我那截尾巴也画进去了呀？"],[2,"我记得它最后才进来，当然得给它留个地方。"],[3,"我还以为我藏好了呢。"]][st.line-7]
	if current.is_empty():
		next()
		return
	talking=true
	timer=Book.duration(current[1])
	# 动作后的接话、读档首句和自动翻句一样需要保护，尤其是关掉逐字动效以后。
	_turn_guard=TURN_GUARD

func line_done()->void:
	st.line+=1
	read()

func mark()->void:
	sim.done.tale_cue=Book.stamp(st)
	action=""
	current=[]
	age=0.

func complete()->void:
	if game.art.table_zone==0 and game.art.diners.size()==5:sim.done.tale_terrace=true
	st.away=false
	sim.days.purse.unlock()
	game.after.reset()
	sim.days.wave+=1
	sim.note("Nobi 又往买菜单上添了一只碗。")
	reset()
	game.camera.fov=48.
	game.tracked=Vector3.INF
	game.held.clear()
	game.ui.notice("午饭后自由活动啦！去「生活」看看「今天」，也可以翻翻手帐。")

# 按着「下一句」时自动翻页，松手不能落在新句或刚刚替换出来的选择上。
func _primary_down()->void:
	_pressed_line=Book.stamp(st) if talking else ""

func _primary_up()->void:
	# 松在按钮外时不会触发 pressed。等本次释放处理完再清掉它，保留同帧的新按下。
	if is_instance_valid(paper) and not paper.primary.button_pressed:_pressed_line=""

func _primary_pressed()->void:
	var pressed_line:=_pressed_line
	_pressed_line=""
	if pressed_line!="" and (not talking or pressed_line!=Book.stamp(st)):return
	if action!="" and old.get("primary","")=="下一句":return
	advance_dialogue()

# 仅玩家翻句先补全字幕。点击道具、选分支及剧情内部推进仍交给 choose。
func advance_dialogue()->void:
	if talking and current.size()>1 and visible() and sim.pace>0. and not cutting:
		# 两次输入可能落在一次渲染之间，先对齐新的一句。
		if old.is_empty() or old.text!=current[1] or old.speaker!=current[0]:
			render(game.ui)
		# 还在播放咬糖的特写，字幕尚未出现。
		if not paper.is_visible_in_tree():return
		if paper.finish_subtitle():
			timer=maxf(timer,.9)
			return
		# 补全当句始终可用。连点只拦新句的翻页，不拦分支、物件和内部推进。
		if _turn_guard>0.:return
	choose()

func choose(other:=false)->void:
	if sleigh.active:
		sleigh.forward()
		return
	if st.away:
		resume()
		return
	if not visible() or sim.pace==0. or cutting or episode!="":return
	if other and st.key=="meal" and wait_for in ["dinner","blocked","loaded"]:
		leave()
		return
	if moving:
		Routes.cancel(sim)
		arrive()
		return
	if wait_for=="blocked":
		if not busy():go_to(true)
		else:leave()
		return
	if wait_for!="" or pause_for>0.:return
	if talking:
		line_done()
		return
	if action=="":return
	prior_save=false
	game.stats.choose(action,other)
	match action:
		"hello":
			sound("page")
			line_done()
		"morning":
			sound("wool")
			mark()
			sleigh.play()
		"swirl":
			if game.eve.audio:sleigh.bells.play("chink")
			mark()
			read()
		"wind":
			if game.eve.audio:sleigh.bells.play("first")
			mark()
			read()
		"little":
			if game.eve.audio:sleigh.bells.play("fifth")
			sim.done.tale_melody=true
			sim.done.tale_visit=true
			sim.days.wave+=1
			mark()
			read()
		"go":
			sound("page")
			next()
		"scene":
			stage.clear()
			episode=st.key
			if not game.eve.start(st.key):episode=""
			elif st.key=="photo" and has_print():game.eve.photo_done=true
		"beat":
			beats.press(sim,game.eve.audio,other)
		"wait":
			beats.start(sim,3,true)
			wait_for="rhythm"
		"buy","snack","order":
			if not Meals.pay(game,action):
				game.ui.notice("咱们走到摊子跟前再拿。")
				arrive()
				return
			if action=="snack":
				sound("wool" if st.key=="sweet" else "page")
			else:sound("page")
			var lunch:=action=="order"
			mark()
			if lunch:game.shop_sit(true)
			read()
		"cook":
			if not Meals.cook(sim,game.ui.phone):
				if Meals.missing(sim)!="":recover_food()
				else:game.ui.notice("大家还在忙，等他们有空了再来吧。")
				return
			mark()
			st.advance()
			story_time()
			sim.select(4)
			read()
		"clothes":
			if not other:
				for a in sim.people:a.look=11
			sim.done.tale_wore_gala=not other
			sim.days.wave+=1
			sound("wool")
			mark()
			read()
		"sew":
			sim.done.tale_red_thread=other
			sound("wool")
			mark()
			read()
		"fold":
			sound("page")
			mark()
			read()
		"bowl":
			st.bowl=1 if other else 0
			mark()
			next()
		"bath","sleep":
			if busy():return
			var bathing:=action=="bath"
			if bathing and other and Snow.memory(sim)<0:
				game.yard.begin(true)
				return
			if bathing:game.ui.bath(true,true)
			else:sim.sleep_together()
			for a in sim.people:
				if not a.tasks.is_empty():a.tasks[0].tale_pose=st.key
			mark()
			wait_for="bath" if bathing else "sleep"
		"end":
			next()
		_:
			if action=="place":
				sim.done.tale_album=1 if other else 0
				sim.days.wave+=1
			sound("wool" if action in ["gift","sock","stocking","toast","mitt","handle","clip","sill","unbox","retrieve","unwrap"] else "page")
			mark()
			read()

func has_print()->bool:
	return game.keepsake.photo_id()!=""

func episode_closed(key:String,done:bool)->void:
	if episode!=key:return
	episode=""
	if not guiding():return
	if done:next()
	else:
		# 跳出小演出时仍停在原来的邀请。下次从这里再进，已经存好的合影不会冲洗两次。
		leave()

func sound(what:String)->void:
	if game.eve.audio:game.eve.sound.cue(what)

func toggle()->void:
	st.auto_read=not st.auto_read
	if talking:timer=Book.duration(current[1])
	old={}

func end_of_jobs()->void:
	if busy() or sim.meeting or sim.story>0.:return
	match wait_for:
		"next":next()
		"dinner":
			# 集合机会用完仍然没人到齐，让玩家重试或离开，别在这里无限召集。
			if dinner_pending() and sim.bag.quantity(7,Meals.SOUP)>0:wait_for="blocked"
			else:resume_page()
		"lunch":
			if game.art.diners.size()==5 and game.art.ready_to_share(sim.selected):
				game.art.serve(Book.DISHES[0])
				read()
			elif game.art.diners.size()<5:
				game.art.leave_table()
				arrive()
		"loaded":resume_page()
		"bath","sleep":read()

func step(dt:float)->void:
	if sleigh.active:
		sleigh.step(dt)
		return
	if not visible() or sim.pace<=0.:return
	if _turn_guard>0. and talking and current.size()>1 and paper.is_visible_in_tree() and old.get("text","")==current[1]:
		_turn_guard=maxf(0.,_turn_guard-dt)
	paper.tick_subtitle(dt)
	age+=dt
	pause_for=maxf(0.,pause_for-dt)
	if cutting:
		cut_left-=dt
		fade.color.a=clampf(1.-absf(cut_left-.21)/.21,0.,1.)
		if cut_left<.21 and cut_left+dt>=.21:arrive()
		if cut_left<=0.:
			cutting=false
			fade.hide()
		return
	if moving:
		if not Routes.travelling(sim):arrive()
		return
	if beats.target>0:
		if beats.step(sim,dt,game.eve.audio):
			mark()
			read()
		return
	if wait_for!="":
		if wait_for=="bath" and sim.people.all(func(a):return a.busy.begins_with("泡澡") and a.remaining<10.85):read()
		elif wait_for=="sleep" and sim.people.all(func(a):return a.busy=="睡觉" and a.remaining<16.):read()
		else:end_of_jobs()
		return
	if talking:
		# 声音跟动作过点。手动翻到下一句不补播，暂停和重画也不重复触发。
		var tick:=.01 if game.ui.motion_off else .602
		match st.key:
			"lunch":
				if st.line==0 and age-dt<.54 and age>=.54:sound("wool")
				if st.line==3 and age-dt<.7 and age>=.7:sound("page")
				if st.line==8 and age-dt<.86 and age>=.86:sound("wool")
				if st.line==16 and age-dt<.84 and age>=.84:sound("wool")
			"candy":
				if st.line==0 and age-dt<tick and age>=tick:sound("crunch")
				if st.line==2 and age-dt<.48 and age>=.48:sound("snap")
			"fish":
				if st.line==2 and age-dt<.34 and age>=.34:sound("crunch")
			"octopus":
				if st.line==1 and age-dt<.87 and age>=.87:sound("crunch")
			"sweet":
				if st.line==1 and age-dt<1.37 and age>=1.37:sound("snap")
			"milk":
				if st.line==5 and age-dt<.18 and age>=.18:sound("snap")
	if talking and st.auto_read:
		timer-=dt
		if paper.revealing_subtitle():timer=maxf(timer,.9)
		if timer<=0.:line_done()

func keypress(key:int)->bool:
	if sleigh.active:
		if key==KEY_ESCAPE:sleigh.back()
		elif key==KEY_SPACE:sleigh.freeze()
		return true
	if not visible():return false
	match key:
		KEY_1,KEY_F,KEY_ENTER,KEY_KP_ENTER:
			if sim.pace==0.:game.pause_game()
			else:advance_dialogue()
		KEY_2:
			if action in ["beat","bowl","place","clothes","sew","bath"] or (st.key=="meal" and wait_for in ["dinner","blocked","loaded"]):choose(true)
		KEY_SPACE:
			if sim.pace==0.:game.pause_game()
			else:toggle()
		KEY_ESCAPE:leave()
		KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT:
			if st.key=="meal" and (sim.meeting or sim.story>0.):return true
			leave()
			return false
		KEY_M,KEY_H,KEY_B,KEY_J,KEY_P:return false
		_:pass
	return true

func point(e:InputEvent)->bool:
	if not visible():return false
	var touch:=e is InputEventScreenTouch
	if not touch and not (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT):
		if e is InputEventMouseMotion or e is InputEventScreenDrag:
			if id!=-10 and pressed_at.distance_to(e.position)>18.:id=-10
		return true
	var finger:int=e.index if touch else -1
	if touch and (game.contact.multiple or e.canceled):
		id=-10
		return true
	if e.pressed:
		id=finger
		pressed_at=e.position
	elif id==finger:
		id=-10
		if pressed_at.distance_to(e.position)>(20. if touch else 9.) or sim.pace<=0.:return true
		if paper.subtitle_hit(pressed_at) and paper.subtitle_hit(e.position):
			if talking:advance_dialogue()
			else:paper.finish_subtitle()
		elif stage.hit(e.position,self):
			if talking:advance_dialogue()
			else:choose(action=="sew" and stage.thread_at(e.position)==1)
	return true

func frame(dt:float)->void:
	dawn.sync(game,dt)
	if not running or game.yard.active:return
	if not guiding() or game.ui.page!="" or game.eve.active or episode!="" or game.arcade.active:
		stage.clear()
		return
	if action=="bath" and sim.actor().zone==0:
		stage.clear()
		game.yard.stage.invitation(game)
		return
	stage.paint(self,dt)

func options()->Dictionary:
	var d:={"chapter":Guide.objective(self),"date":"12 月 %d 日"%sim.date,"badge":Guide.badge(self),"auto":st.auto_read,"soft":game.ui.motion_off,"phone":game.ui.phone,"has_save":prior_save,"mode":"talk","speaker":-1,"text":"","primary":"","secondary":""}
	if st.away:
		d.mode="rest"
		d.primary="继续 · "+Guide.GOALS.get(st.key,"接着过圣诞")
		return d
	if moving or wait_for!="":
		d.mode="walk"
		match wait_for:
			"bath":d.text="等大家都坐好，给最后来的留个位置。"
			"sleep":d.text="被子再往那头拉一点，Bobo 还在外边呢。"
			"dinner","loaded":
				if st.key=="meal" and (sim.meeting or sim.story>0.):
					var waiting:Array[String]=sim.waiting_for_supper()
					d.text="汤盛好啦，给大家挪个位置。" if waiting.is_empty() else "还在等 "+"、".join(waiting)+"。"
					if waiting.size()==5:d.text="汤盛好啦，大家正往客厅走。"
					d.primary="正在集合" if sim.meeting else "正在分汤"
					d.secondary="稍后再来"
				else:d.text="等大家忙完手上这一点。"
			"lunch":d.text="五个位置，一人一只小碗。"
			"rhythm":d.text="Banban 把鼓槌背到了身后。"
			"blocked":
				d.text="还有人没到齐呢。"
				d.primary="先逛逛" if busy() else "再走一次"
				if dinner_pending():
					var missing:Array[String]=sim.waiting_for_supper()
					if not missing.is_empty():d.text="还差 "+"、".join(missing)+"。汤还热着呢。"
					d.primary="等伙伴忙完" if busy() else "继续集合"
					d.secondary="稍后再来"
			"":
				var destination:Array=Routes.target(station())
				d.text=Guide.GOALS.get(st.key,"跟着大家走") if destination.size()>=3 else "跟着大家走"
				if station()=="front_yard":
					d.chapter="一起去前院"
					d.text="从玄关出去，往左走就能看见雪堆。"
				if st.key=="hearth":d.text="下楼看看，壁炉旁好像有东西。"
				d.primary="直接过去"
			_:d.text="等大家忙完手上这一点。"
		return d
	if current.size()>1:
		d.speaker=current[0]
		d.text=current[1]
	if talking:
		d.primary="下一句"
	elif action!="":
		var cue:Array=Book.CUES[Book.stamp(st)]
		d.primary=cue[3]
		d.secondary=cue[4] if cue.size()>4 else ""
		if action=="bath" and Snow.memory(sim)<0:
			d.chapter="在前院玩雪，或直接去泡温泉"
			d.primary="直接泡温泉"
			d.secondary="先堆个雪人"
		if action in ["buy","snack","order"]:d.primary=Meals.payment(sim,action)
		if action=="insert" and not has_print():
			d.text="昨晚那张不在这里。先把 Bibi 画的这一张放进去吧。"
			d.primary="收好五只的画"
		if action=="beat":
			var pot:=st.key=="pot"
			if beats.count==1:d.primary="再敲一下锅沿" if pot else "再敲一下鼓面"
			if beats.count>=2:
				d.primary="敲锅盖" if pot else "敲鼓边"
				d.text="Nobi，你躲也没用，碗收回去了，耳朵还露在外头呢。" if pot else "Yesbi 已经抬起脚了，这回它在等你。"
				d.speaker=-1
			if beats.automatic or beats.count==3:
				d.primary=""
				d.secondary=""
	return d

func render(ui)->void:
	if not running:return
	if st.key!="" and st.key!=st.DAILY:ui.invite_button.hide()
	if not st.active() or ui.page!="" or ui.expanded or game.snapping or game.eve.active or game.arcade.active or game.confirming_save() or cutting:
		paper.hide()
		return
	if not st.away:
		ui.bottom.hide()
		ui.prompt.hide()
		ui.speaker.hide()
		if ui.phone:
			ui.touch.actions.hide()
			ui.touch.hours_label.hide()
	if talking and st.key=="candy" and st.line==0 and not ui.motion_off and age<.61:
		paper.hide()
		return
	var d:=options()
	if d!=old:
		old=d
		paper.paint(d)
		paper.primary.disabled=d.primary=="" or (st.key=="meal" and (sim.meeting or sim.story>0. or (wait_for=="blocked" and busy())))
	paper.show()
	if not paper.is_visible_in_tree() or d.text=="":return
	# 只有实际印在纸签上的剧情文字入册。鼓槌藏到身后这一句沿用等候纸签。
	if d.mode!="talk" and not (d.mode=="walk" and wait_for=="rhythm"):return
	var who:="旁白" if d.speaker<0 else Ribbon.speaker_name(d.speaker)
	var title:String=sim.LOG_TITLES.get(st.key,Book.Pages[st.key].title)
	sim.remember_line(title,who,d.text)
