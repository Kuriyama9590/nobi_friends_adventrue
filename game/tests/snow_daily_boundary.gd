extends "res://tests/snow_daily_start.gd"
## 继承正式封面、隔离目录和真实输入。--batch full 全程走封面重进场景。
## 另可在同一个空白测试目录先 --seed-only，再另启进程 --resume-only。
const OLD_LINES:=[["先松一下","Nobi","今天还来得及抱一下吗？"],["先松一下","Nobi","今天还来得及抱一下吗？"]]
const LOOKS:=[1,2,3,5,6]

func run()->void:
	var flags:=OS.get_cmdline_user_args()
	if not headless or batch!="full" or ("--seed-only" in flags and "--resume-only" in flags):
		printerr("只允许无头 --batch full，冷启动两步分开执行")
		quit(2)
		return
	root.size=Vector2i(1920,1080)
	if "--resume-only" not in flags:
		if not cfg_files().is_empty():
			printerr("请使用空的隔离测试目录")
			quit(2)
			return
		await make_saves()
	if "--seed-only" not in flags and errors==0:
		await resume_saves()
	print("DAILY_BOUNDARY ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func family(path:String)->Dictionary:
	var files:={}
	for p in [path]+Array(preload("res://snow_street/winter_checkpoint.gd").paths_for(path)):
		files[p]=FileAccess.get_sha256(p) if FileAccess.file_exists(p) else ""
	return files

func local_tick(sec:int,year:=2026)->void:
	var t:=posmod(sec,86400)
	game_ref.eve.holiday.tick(game_ref,1.,{"year":year,"month":12,"day":24 if sec<0 else 25,
		"hour":t/3600,"minute":t/60%60,"second":t%60})

func at_home()->void:
	var g=game_ref
	g.interrupt_moment()
	g.sim.message=""
	g.sim.flash_until=0.
	g.sim.selected=2
	for i in 5:
		g.sim.clear(i)
		g.sim.people[i].zone=1
		g.sim.people[i].p=[Vector2(4.37,4.52),Vector2(5.56,4.52),Vector2(4.97,3.48),Vector2(7.,4.),Vector2(7.,5.)][i]
	g._update_view()
	g.ui.render()
	verify(g.eve.holiday.pair_near(g),"Nobi 和 Bobo 同队、靠近且空闲")

func tap_pair(i:int,touch:bool)->void:
	var g=game_ref
	var cam:Camera3D=g.camera
	cam.position=Vector3(5.,2.24,6.45)
	cam.look_at(Vector3(5.,1.06,4.55))
	g.art.paint(cam.position,1)
	var at:=cam.unproject_position(g.art.models[i].parts.head.global_position)
	verify(g.contact.pick(g,at).get("id",-1)==i,"命中 "+g.sim.HEROES[i])
	if touch:await touch_at(at)
	else:await click(at)

func daily_check()->void:
	var g=game_ref
	var s=g.sim
	verify(s.days.tale.key==Story.DAILY and not g.tale.guiding(),"本轮读到日常")
	var logs:Array=s.story_log.duplicate(true)
	var notes:Dictionary=s.days.eve.save()
	var photos_before:Array=s.days.photos.duplicate(true)
	var files:=snap()
	g.story_log.refresh_entry()
	g.story_log.open()
	verify(not g.story_log.entry.visible and not g.story_log.opened,"日常无常驻演出总览")
	for i in [0,1]:
		for touch in [false,true]:
			at_home()
			var before:String=s.snapshot().encode_to_text()
			local_tick(-15)
			verify(not g.eve.holiday.inviting and not g.eve.holiday.can_join(g) and s.message=="","当地 12-24 23:59:45 不抢操作")
			local_tick(-5)
			verify(g.art.moments.current.is_empty() and g.art.moments.pending.is_empty(),"最后五秒不自动靠近")
			verify(s.snapshot().encode_to_text()==before,"当地时钟不改游戏进度")
			await tap_pair(i,touch)
			verify(s.selected==i and not g.eve.active,"日常点伙伴正常换人 %d touch=%s"%[i,touch])
			if g.eve.active:g.eve.leave()
	at_home()
	local_tick(0)
	verify(s.message=="圣诞快乐！" and g.eve.holiday.pulse<0. and not g.eve.active,"日常零点只留一句祝福")
	s.message=""
	s.flash_until=0.
	local_tick(1)
	verify(s.message=="","同年不重复")
	g.pointing=true
	local_tick(0,2027)
	g.pointing=false
	local_tick(6,2027)
	verify(s.message=="" and g.eve.holiday.pulse<0.,"忙时错过不追发")
	s.visit("厨房")
	verify(not s.actor().tasks.is_empty(),"准备已有行程")
	var snapshot:String=s.snapshot().encode_to_text()
	for scene in ["scarf","star","book","photo","midnight","all"]:
		verify(not g.eve.start(scene) and not g.eve.active,"日常拒绝直达演出 "+scene)
		if g.eve.active:g.eve.leave()
	verify(snapshot==s.snapshot().encode_to_text(),"拒绝回看不改时钟、行程、收藏和背包")
	verify(s.story_log==logs and s.days.eve.save()==notes and s.days.photos==photos_before,"点伙伴和错过零点不自动写对白、纸条或照片")
	verify(files==snap(),"日期注入和回看请求不写盘")

func make_saves()->void:
	var g=await boot()
	await enter_daily(g,"touch")
	var daily:String=g.title.daily_path
	var story:String=g.title.story_path
	var untouched:=family(story)
	await daily_check()
	var s=g.sim
	verify(s.story_log.is_empty() and s.days.eve.count()==0,"日常新档没有节日痕迹")
	# 合成此前已有纸条、对白和装扮的日常档，连相邻同句也要原样保留。
	s.story_log=OLD_LINES.duplicate(true)
	s.days.eve.remember("midnight","cheek")
	s.days.add_print("1201","旧合影",false)
	s.days.favorite=LOOKS.duplicate()
	for i in 5:
		verify(s.days.has_look(LOOKS[i],i) and not s.days.has_look(11,i),"日常旧配饰不等于故事礼服 "+str(i))
		s.people[i].look=LOOKS[i]
	s.bag.money=55
	verify(s.days.purse.buy(4) and s.days.has_look(10,4) and not s.days.has_look(10,0),"专属冬装按持有人解锁")
	s.people[4].look=10
	g.save_game()
	verify(FileAccess.file_exists(daily) and family(story)==untouched,"日常手动保存不动故事")
	await close()
	g=await boot()
	var daily_files:=family(daily)
	await click_button(g.title.panel.story_tab)
	await click_button(g.title.panel.start)
	if g.welcome.active:await dismiss_card()
	verify(g.sim.days.tale.key=="paper" and g.tale.guiding(),"新故事正常开始")
	verify(not g.sim.days.has_look(11,0) and not g.sim.days.has_look(1,0),"初次故事拆礼物前未解锁")
	verify(g.sim.days.photos.is_empty() and g.sim.days.eve.count()==0 and g.sim.days.favorite.is_empty(),"不继承日常收藏")
	g.sim.bag.money=77
	g.save_game()
	verify(FileAccess.file_exists(story) and family(daily)==daily_files,"故事手动保存不动日常")
	await close()

func resume_saves()->void:
	for daily in [true,false]:
		var g=await boot()
		var path:String=g.title.daily_path if daily else g.title.story_path
		var other:String=g.title.story_path if daily else g.title.daily_path
		var untouched:=family(other)
		await click_button(g.title.panel.daily_tab if daily else g.title.panel.story_tab,"touch")
		if not verify(g.title.panel.resume.visible and FileAccess.file_exists(path),"可继续 "+path):
			await close()
			return
		await click_button(g.title.panel.resume)
		verify(not g.title.active and g.user_save==path and g.autosave.slot==path,"续档与自动保存同属 "+path)
		var s=g.sim
		if daily:
			verify(s.story_log==OLD_LINES and s.days.eve.last("midnight")=="cheek","旧档对白与纸条完整")
			verify(s.days.photos==[{"id":"1201","label":"旧合影"}] and s.days.favorite==LOOKS,"旧合影与全家收藏完整")
			verify(s.people.map(func(a):return a.look)==[1,2,3,5,10] and s.days.has_look(10,4) and not s.days.has_look(11,4),"当前穿戴和原解锁不变")
			await daily_check()
			g.autosave.tick(g,30.)
		else:
			verify(s.days.tale.key=="paper" and g.tale.guiding() and s.bag.money==77,"日常返回进行中的故事")
			# 独立构造拆礼物和散场状态，完整流程另由故事用例覆盖。
			s.days.tale.key="coats"
			s.days.tale.line=4
			verify(s.days.has_look(11,0) and s.days.has_look(1,0),"故事拆礼物后解锁礼服与配饰")
			s.days.tale.key="end"
			s.days.tale.line=0
			s.days.purse.unlock()
			g.tale.loaded()
			at_home()
			local_tick(-15)
			verify(g.eve.holiday.can_join(g) and g.eve.nearby()=="midnight","故事散场后仍可接受零点邀请")
			await tap_pair(1,true)
			verify(g.eve.active and g.eve.story.scene=="midnight" and s.selected==2,"故事触摸邀请进零点")
			if g.eve.active:g.eve.leave()
			verify(g.eve.start("all") and g.eve.play_all,"保留故事五幕回看")
			if g.eve.active:g.eve.leave()
			g.story_log.refresh_entry()
			verify(g.story_log.entry.visible and not s.story_log.is_empty() and s.days.eve.count()==0,"中退保留已见对白，不写结局")
		await close()
		verify(family(other)==untouched,"返回封面重读不串写 "+other)
