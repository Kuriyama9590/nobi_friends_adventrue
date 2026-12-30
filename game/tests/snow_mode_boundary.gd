extends "res://tests/snow_daily_boundary.gd"
## R-04 补测。沿用 daily-start 隔离目录、封面尺寸和触屏命中判据。
## --isolated --batch full --touch-preview。冷启分 --seed-only / --resume-only。
## --misfile 另用空目录，模拟本机自动槽误放了另一家庭的完整进度。
const BEAR:="栗色小熊"
const COAT:="coats"
var other_path:=""
var other_files:={}

# 让真实生活帧决定何时查日期。故事引导中不应强行调用节日逻辑。
class LocalClock extends "res://snow_street/eve_holiday.gd":
	var second:=-16
	var calls:=0
	func tick(game,delta:float,local:Dictionary={})->void:
		calls+=1
		var t:=posmod(second,86400)
		var now:={"year":2026,"month":12,"day":24 if second<0 else 25,
			"hour":t/3600,"minute":t/60%60,"second":t%60}
		super.tick(game,delta,now if local.is_empty() else local)

func run()->void:
	var flags:=OS.get_cmdline_user_args()
	var seed:="--seed-only" in flags
	var resume:="--resume-only" in flags
	var misfile:="--misfile" in flags or "--mode=misfile" in flags
	var order:=[false,true] if "--story-first" in flags else [true,false]
	if not headless or batch!="full" or "--touch-preview" not in flags or int(seed)+int(resume)+int(misfile)>1:
		printerr("需要无头 --batch full --touch-preview，阶段参数互斥")
		quit(2)
		return
	if not resume and not cfg_files().is_empty():
		printerr("请换空的 daily-start 隔离目录")
		quit(2)
		return
	root.size=Vector2i(1920,1080)
	if misfile:
		for daily in [true,false]:
			if not await enter_slot(daily,true):
				await close()
				break
			game_ref.save_game()
			verify(game_ref.autosave.flush(game_ref),"错槽对照组保留同户手动和自动进度")
			await leave_slot()
		if errors==0:
			for daily in [true,false]:await wrong_auto(daily)
		if errors==0:
			for daily in [true,false]:await restart_with_foreign_autos(daily)
		if errors==0:
			for daily in [true,false]:await replace_while_playing(daily)
	elif not resume:
		for daily in order:await visit_slot(daily,"new")
	if errors==0 and not seed and not misfile:
		for phase in ["reward","replay","reread"]:
			for daily in order:await visit_slot(daily,phase)
			if errors:break
	print("MODE_BOUNDARY ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func enter_slot(daily:bool,fresh:bool)->bool:
	var g=await boot()
	g.eve.audio=false
	g.eve.holiday=LocalClock.new()
	if not verify(g.ui.phone and g.title.active,"正式手机封面"):return false
	var panel=g.title.panel
	verify(panel.story_tab.text=="圣诞故事" and panel.daily_tab.text=="日常小家","两种模式名称与说明对应")
	var path:String=g.title.daily_path if daily else g.title.story_path
	other_path=g.title.story_path if daily else g.title.daily_path
	other_files=family(other_path)
	var files:=family(path)
	verify(path!=other_path and files.size()==3,"两户独立手动档和自动档")
	# 从另一签的说明文字点回，验证常显文案本身也能切签，不依赖悬停。
	for want in [not daily,daily]:
		var tab:Button=panel.daily_tab if want else panel.story_tab
		var hint:Label=tab.get_node_or_null("ModeHint")
		if not verify(hint!=null and hint.is_visible_in_tree(),"切签前常显说明"):return false
		await touch_at(hint.get_global_rect().get_center())
		var target:String=g.title.daily_path if want else g.title.story_path
		verify(g.title.daily==want and g.user_save==target and g.autosave.slot==target,"触摸说明切换主档和轮换槽 "+target)
	verify(files==family(path) and other_files==family(other_path),"切签不写任何进度")
	audit_cover(panel,path)
	if not verify(panel.resume.visible!=fresh,"开档或继续 "+path):return false
	if not await click_button(panel.start if fresh else panel.resume,"touch"):return false
	if g.welcome.active:await dismiss_card()
	if not verify(not g.title.active and g.user_save==path and g.autosave.slot==path and g.autosave.active,"进入目标家庭 "+path):return false
	print("ENTER ",path," from=",g.autosave.loaded," key=",g.sim.days.tale.key," log=",g.sim.story_log.size())
	return verify(g.sim.days.daily_home()==daily,"内容和封面家庭相符 "+path)

func leave_slot()->void:
	await close()
	verify(other_files==family(other_path),"离场后另一户手动档和两个自动档逐字节不变 "+other_path)

func visit_slot(daily:bool,phase:String)->void:
	if not await enter_slot(daily,phase=="new"):
		await close()
		return
	var g=game_ref
	var s=g.sim
	if phase!="new":
		var files:=family(g.user_save)
		verify(g.autosave.loaded==latest_path(files.keys()) and g.autosave.loaded!=g.user_save,"继续读最新自动档")
		var cfg:=ConfigFile.new()
		verify(cfg.load(g.autosave.loaded)==OK and s.story_log==cfg.get_value("life","story_log",[]),"续读不增删已见台词")
	if daily:
		await daily_visit(phase=="new")
	elif phase=="new":
		verify(s.days.tale.key=="paper" and g.tale.guiding() and s.days.favorite.is_empty(),"故事新档未继承另一户")
		# 跳到试衣前一句，后续经正式选择触发解锁。全篇实走由 full_story_walk 覆盖。
		g.tale.reset()
		g.tale.st.auto_read=false
		g.tale.st.key=COAT
		g.tale.st.line=3
		g.tale.go_to(true)
		g.ui.render()
		verify(not s.days.has_look(11,0) and not s.days.has_look(1,0),"故事拆包前未解锁")
	elif phase=="reward":
		earn_reward()
	else:
		await after_story(phase=="replay")
	if phase=="new":
		g.save_game()
		verify(rev(g.user_save)>0,"生成手动档")
	if phase!="reread":
		var before:=rev(g.user_save)
		verify(g.autosave.flush(g),"保存自动进度")
		var latest:=latest_path(g.autosave.auto_paths)
		var saved:=ConfigFile.new()
		verify(rev(latest)>before and saved.load(latest)==OK and saved.get_value("life","story_log",[])==s.story_log,"自动档版本和对白落盘")
	await leave_slot()

func daily_visit(fresh:bool)->void:
	var g=game_ref
	var s=g.sim
	var d=s.days
	if fresh:
		verify(s.story_log.is_empty() and d.eve.count()==0,"新日常没有五幕记录")
	else:
		verify(s.story_log==OLD_LINES and d.eve.last("midnight")=="cheek" and d.photos==[{"id":"1201","label":"旧合影"}],"旧对白、纸条和合影原样保留")
		verify(d.favorite==LOOKS and s.people.map(func(a):return a.look)==[1,2,3,5,10],"收藏搭配与实际穿戴各自保留")
		verify(d.has_look(10,4) and not d.has_look(10,0) and d.has_look(1,0) and not d.has_look(11,0),"原配饰、个人冬装和故事礼服区分持有来源")
		verify(d.visits==1 and d.treats.get(BEAR)==1 and s.bag.quantity(5,"苹果")==1,"重进不重复回礼")
	var lines:Array=s.story_log.duplicate(true)
	var notes:Dictionary=d.eve.save()
	var before:=family(g.user_save)
	for page in ["生活","时光","手帐"]:
		g.ui.show_page(page)
		await settle(2)
		var words:=""
		for item in g.ui.panel.find_children("*","Control",true,false):
			if item.is_visible_in_tree() and (item is Button or item is Label or item is RichTextLabel):words+=item.text+" "
		verify(g.ui.page==page and not words.is_empty() and not "今晚，挤一挤" in words and not "平安夜" in words and not "接着过圣诞" in words,"006 日常菜单无节日引导 "+page)
		g.ui.show_page("")
		await settle(2)
	g.story_log.refresh_entry()
	verify(not g.story_log.entry.visible and not g.story_log.opened,"257 日常无常驻回顾")
	for i in [0,1]:
		at_home()
		for sec in [-16,-15,-14,-5]:
			g.eve.holiday.second=sec
			g._process(.01)
			verify(not g.eve.holiday.inviting and g.eve.nearby()=="" and not g.eve.active and s.story_log==lines,"016 日常零点前不抢主操作 "+str(sec))
		await tap_pair(i,true)
		verify(s.selected==i and not g.eve.active,"048 日常触摸换人 "+str(i))
	verify(g.eve.holiday.calls==8 and before[g.user_save]==family(g.user_save)[g.user_save],"生活帧实际查钟且不动手动档")
	if fresh:
		verify(d.ledger.finish("slot0:0",0,s.bag) and d.invite(BEAR) and s.bag.cook(s.selected,"胡萝卜浓汤"),"邀请阿栗并用开局食材煮汤")
		g.celebrate()
		verify(s.meeting,"日常开始集合")
		for i in 600:
			if not s.meeting:break
			g._process(.06)
		verify(s.story>0. and d.shared=="胡萝卜浓汤" and d.treats.get(BEAR)==1,"聚餐开始且已回礼")
	g.eve.holiday.second=0
	g._process(.01)
	g.eve.holiday.second=121
	for i in 220:
		g._process(.06)
		if s.story<=0.:break
	verify(not s.meeting and s.story==0. and not d.night.ending and not g.eve.active and s.date==26 and s.minutes<570.,"聚餐及错过零点不强制跳时或补播")
	verify(d.visits==1 and d.guest=="" and s.bag.quantity(5,"苹果")==1 and d.treats.get(BEAR)==1,"一次回礼入公共包")
	verify(s.story_log==lines and d.eve.save()==notes and not g.story_log.entry.visible and not d.has_look(11,0) and not s.done.has("tale_melody") and not s.done.has("tale_visit"),"257 不增演出对白、纸条或故事奖励")
	# 正常生活帧会按开档和换人自动落盘，逐个检查新写出的进度。
	var after:=family(g.user_save)
	for path in g.autosave.auto_paths:
		if after[path]==before[path]:continue
		var cfg:=ConfigFile.new()
		verify(cfg.load(path)==OK and cfg.get_value("life","story_log",[])==lines and cfg.get_value("life","days",{}).get("eve")==notes,"257 生活自动保存未夹带新对白和纸条 "+path)
	if fresh:
		# 合成带旧记录的日常进度，不接触外部档案。
		s.story_log=OLD_LINES.duplicate(true)
		d.eve.remember("midnight","cheek")
		d.add_print("1201","旧合影",false)
		d.favorite=LOOKS.duplicate()
		for i in 5:s.people[i].look=LOOKS[i]
		verify(d.purse.buy(4),"购买个人冬装")
		s.people[4].look=10

func earn_reward()->void:
	var g=game_ref
	var s=g.sim
	verify(g.tale.guiding() and g.tale.st.key==COAT and g.tale.st.line==3 and not s.days.has_look(11,0),"故事进行中续读未提前发衣")
	for sec in [-16,-15,-14,0]:
		g.eve.holiday.second=sec
		g._process(.01)
	verify(g.eve.holiday.calls==0 and not g.eve.active,"剧情进行中不调当地节日邀请")
	g.tale.choose()
	verify(g.tale.action=="clothes" and s.days.has_look(11,0),"拆包到达衣物选择")
	g.tale.choose()
	verify(s.done.get("tale_wore_gala",false) and s.people.all(func(a):return a.look==11),"选择一起换上，五人穿礼服")
	# 模拟散场老档缺少到访、旋律标志，正式 loaded() 应只在故事补发。
	g.tale.st.key="end"
	g.tale.st.line=0
	g.tale.complete()
	verify(not s.done.has("tale_melody") and not s.done.has("tale_visit"),"旧档缺少礼物标志")

func after_story(replay:bool)->void:
	var g=game_ref
	var s=g.sim
	verify(s.days.tale.key=="end" and s.done.get("tale_melody",false) and s.done.get("tale_visit",false),"散场重读保留礼物")
	verify(s.done.get("tale_wore_gala",false) and s.people.all(func(a):return a.look==11) and s.days.has_look(11,4) and not s.days.has_look(10,4),"礼服解锁与日常冬装独立")
	verify(s.days.eve.count()==0 and s.days.photos.is_empty() and s.days.visits==0,"无日常纸条、合影或请客记录")
	if not replay:
		verify(s.story_log.back()[0]=="一人一半" and not g.eve.active,"重读保留中退可见台词，不自动续播")
		return
	at_home()
	var log_before:Array=s.story_log.duplicate(true)
	var files:=snap()
	var before:ConfigFile=s.snapshot()
	before.erase_section_key("life","story_log")
	local_tick(-16)
	verify(not g.eve.holiday.can_join(g),"故事散场 23:59:44 无邀请")
	local_tick(-15)
	verify(g.eve.holiday.can_join(g) and g.eve.nearby()=="midnight","故事散场 23:59:45 可加入")
	local_tick(-14)
	verify(g.eve.holiday.can_join(g) and s.story_log==log_before,"邀请本身不自动写对白")
	await tap_pair(0,true)
	verify(g.eve.active and g.eve.story.scene=="midnight" and s.selected==2,"故事点 Nobi 进入零点，不换人")
	if g.eve.active:g.eve.leave()
	verify(g.eve.start("all") and g.eve.play_all,"散场后可主动回看")
	if g.eve.active:g.eve.leave()
	verify(s.story_log.slice(0,log_before.size())==log_before and s.story_log.size()==log_before.size()+2 and s.story_log[-2]==OLD_LINES[0] and s.story_log[-1][0]=="一人一半","仅记录实际出现的两句")
	var after:ConfigFile=s.snapshot()
	after.erase_section_key("life","story_log")
	verify(before.encode_to_text()==after.encode_to_text(),"中退除已见台词外完整生活快照不变")
	verify(s.days.eve.count()==0 and files==snap(),"中退不结算、不立即写档")

func wrong_auto(daily:bool)->void:
	var base:String=preload("res://snow_street/life.gd").SAVE
	var home:=base.get_basename()+".daily.cfg"
	var path:=home if daily else base
	var foreign:=base if daily else home
	var autos:=preload("res://snow_street/winter_checkpoint.gd").paths_for(path)
	var misplaced:=autos[1] if FileAccess.file_exists(autos[0]) else autos[0]
	var cfg:=ConfigFile.new()
	if not verify(not FileAccess.file_exists(misplaced) and cfg.load(foreign)==OK,"夹具只写空槽"):return
	cfg.set_value("life","save_rev",rev(latest_path(family(path).keys()))+1)
	if not verify(cfg.save(misplaced)==OK,"注入更高版本的异户自动档"):return
	var digest:=FileAccess.get_sha256(misplaced)
	if await enter_slot(daily,false):
		var g=game_ref
		verify(g.autosave.recovered and g.autosave.loaded!=misplaced,"错槽回退同户进度")
		verify(g.autosave.flush(g) and FileAccess.get_sha256(misplaced)==digest,"保留异户自动档原件")
	await leave_slot()
	if errors:return
	# 现在错槽较旧，读档排序不会尝试它。再次轮写也必须保护原件。
	if await enter_slot(daily,false):
		var g=game_ref
		verify(not g.autosave.recovered and g.autosave.loaded!=misplaced,"先读较新的同户自动档")
		verify(g.autosave.flush(g) and FileAccess.get_sha256(misplaced)==digest,"轮换不覆盖较旧的错槽")
	await leave_slot()

# 续档会探测其余槽，重开不会加载它们。用两次实际轮写覆盖这两条分开的路径。
func restart_with_foreign_autos(daily:bool)->void:
	var base:String=preload("res://snow_street/life.gd").SAVE
	var home:=base.get_basename()+".daily.cfg"
	var path:=home if daily else base
	other_path=base if daily else home
	var autos:=preload("res://snow_street/winter_checkpoint.gd").paths_for(path)
	var cfg:=ConfigFile.new()
	if not verify(cfg.load(other_path)==OK,"读取独立测试家庭的手动档"):return
	# 正确的另一户比本户新，错槽时间再晚一秒。封面不能把错槽当本户最近的活动。
	var ms:=int(Time.get_unix_time_from_system()*1000.)+(60000 if daily else 120000)
	cfg.set_value("life","saved_ms",ms)
	if not verify(cfg.save(other_path)==OK,"更新隔离夹具的最近一次活动"):return
	other_files=family(other_path)
	var manual:=FileAccess.get_sha256(path)
	for count in [1,2]:
		cfg.set_value("life","saved_ms",ms+1000)
		cfg.set_value("life","save_rev",rev(latest_path(family(path).keys()))+10)
		# wrong_auto 已经写满这两格。第一轮固定 A 为外户，B 写回本户，以免依赖轮换先后。
		if count==1:
			var own:=ConfigFile.new()
			if not verify(own.load(path)==OK and own.save(autos[1])==OK,"本户对照格"):return
		if not verify(cfg.save(autos[count-1])==OK,"写入隔离错槽 "+str(count)):return
		var before:=family(path)
		var g=await boot()
		g.eve.audio=false
		var panel=g.title.panel
		verify(g.title.daily!=daily,"错槽不改变封面推荐 "+path+" "+str(count))
		await click_button(panel.daily_tab if daily else panel.story_tab,"touch")
		await click_button(panel.start,"touch")
		verify(g.title.active and g.title.confirming_restart and family(path)==before,"第一按只确认，不写盘")
		if count==2:verify("手动存档" in panel.warning.text,"两格皆受保护时重开前先告知")
		await click_button(panel.start,"touch")
		if g.welcome.active:await dismiss_card()
		if not verify(not g.title.active and g.sim.days.daily_home()==daily,"错槽下可以重新开始本户"):
			await leave_slot()
			return
		if not daily:
			verify(not g.autosave.flush(g) and family(path)==before,"故事翻页前保留全部原件")
			g.sim.pace=1.
			g.tale.choose()
			verify(not g.tale.prior_save,"已实际翻过首张纸条")
		for step in 2:
			g.sim.bag.money+=1
			var ok:bool=g.autosave.flush(g)
			verify(ok==(count==1),"单错槽只写另一格，双错槽停止自动保存 "+path+" "+str(step))
			for i in count:
				verify(FileAccess.get_sha256(autos[i])==before[autos[i]],"重开不覆盖另户自动档 "+autos[i])
		if count==1:verify(FileAccess.get_sha256(autos[1])!=before[autos[1]],"可用槽确实写入")
		else:verify(g.autosave.error.contains("保存") and family(path)==before,"双错槽提示手动保存并保留现场")
		verify(FileAccess.get_sha256(path)==manual,"重开不改手动档")
		await leave_slot()

func replace_while_playing(daily:bool)->void:
	var base:String=preload("res://snow_street/life.gd").SAVE
	var path:=base.get_basename()+".daily.cfg" if daily else base
	var autos:=preload("res://snow_street/winter_checkpoint.gd").paths_for(path)
	var own:=ConfigFile.new()
	if not verify(own.load(path)==OK,"外来变更前恢复本户测试夹具"):return
	for p in autos:verify(own.save(p)==OK,"两个槽从同一份健康档开始")
	if not await enter_slot(daily,false):
		await close()
		return
	var g=game_ref
	var cp=g.autosave
	var foreign:=ConfigFile.new()
	var replaced:String=cp._next
	if not verify(foreign.load(other_path)==OK and foreign.save(replaced)==OK,"进行中插入异户自动档"):
		await leave_slot()
		return
	var digest:=FileAccess.get_sha256(replaced)
	g.sim.bag.money+=1
	verify(not cp.flush(g) and "变动" in cp.error,"外来写入先提示冲突")
	g.save_game()
	if g.confirming_save():g.save_prompt._confirm()
	verify(cp.error=="" and cp._next!=replaced,"手动确认后可写未换过的自动格")
	for i in 3:
		g.sim.bag.money+=1
		verify(cp.flush(g) and FileAccess.get_sha256(replaced)==digest,"手动确认不能授权覆盖另一家庭 "+str(i))
	await leave_slot()
