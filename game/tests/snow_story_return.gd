extends SceneTree
## 两天故事 · 中断/偏离/读档独立验收（独立检查人 GLM，只新增本脚本，不改任何产品文件）。
## 参考 snow_tale_run.gd 的驱动方式（life.tscn 关自动 process、game.tale.begin()、
## 自定义 game.user_save、g._process(.08) 与 d.choose()），但走另一组分支：
## 碗选「一人一半」（bowl=1）、相册选「圣诞树旁边」（tale_album=1），并在途中插两处存读。
##
## 覆盖：
##  1. 纸条开场停留（无输入 2.4 秒不推进）与手动/自动阅读切换（toggle 随档保留）。
##  2. 离开再回来保留行号（paper 第 3 行、candy 第 2 行各一次，d.choose() 走 resume 路径）。
##  3. 厨前买齐：田野集 2 根胡萝卜 6 元、雪灯便利店 1 瓶牛奶 4 元，逐笔核对扣款与公共包。
##  4. 准备阶段（kitchen cook → 备餐 + 烹饪排队，汤先不出）、敲三下（pot 主敲 3 次）。
##  5. 吃汤中（围炉 shared=胡萝卜浓汤、汤喝光）、碗分支 bowl=1、夜市后回家（四摊共 27 元）。
##  6. 合影前后（无头环境：photos=0、has_print=false、album:7 走「收好五只的画」）。
##  7. 泡澡中/上床中等待（全员泡澡/睡觉、shared_bed）、answer 自动鼓点（手动只按一次「等它敲完」）。
##  8. 已扣午饭款未上桌：order 扣 40 元后进入 lunch:0（walk 只有 11 行正文，walk:11 是虚拟行，
##     点完菜 read() 读到空行即开席前）→ 立即存读：钱不退不重扣、进度原样、继续走完。
##  9. 同一落点按产品 load_game 顺序退桌（leave_table）再读 → 只补座位、不重复扣钱，重新入座后开饭。
## 10. 收尾（end：发币解锁、5 只留在大排档、25 号午饭、150-6-4-27-40=73、CUES 全部走到）。
## 11. 旧存档兼容：把终档 days 里的 tale/purse 字段整块删除（模拟无 tale 时代的档），
##     read_at 成功 → 故事全新 → 仍能 begin() 从纸条开场，钱包沿用旧档，未散场不发币。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离在 storyReturn）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/storyReturn/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/storyReturn/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_story_return.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/storyReturn').Path 'run.log')
## 退出码：0=全部通过；1=存在失败；2=环境不合（user:// 不在 builds/verify 下、非 Dummy、非 headless）。
## 落盘产物：隔离 user:// 内的生活档、午餐档、无 tale 旧档与引擎日志；不写任何产品文件。

const Meals=preload("res://snow_street/tale_meals.gd")
const Book=preload("res://snow_street/tale_script.gd")
const DT:=0.08
const CAP_TICKS:=48000
const STALL:=48.

var g
var sim
var d
var checks:=0
var faults:=0
var ticks:=0
var total:=0.
var still:=0.
var watch:=""
var slot:=""
var visits:={}
var trail:=[]
var cues_seen:={}
var beat_max:={}
var money_expected:=150
var lunch_path:=""
# 一次性检查的推进旗标。
var paper_hold:=0.
var paper_hold_done:=false
var manual_wait:=0.
var manual_probe_done:=false
var paper_leave_done:=false
var candy_leave_done:=false
var left_done:=false
var left_key:=""
var left_line:=0
var left_text:=""
var away_time:=0.
var unexpected_reported:=false
var kitchen_load_done:=false
var probe_started:=false
var probe_done:=false
var probe_key:=""
var probe_line:=0
var probe_wait:=0.
var meal_entry_done:=false
var soup_shared_done:=false
var photo_before_done:=false
var bath_window:=false
var bath_checked:=false
var sleep_window:=false
var sleep_checked:=false
var rhythm_seen:=false
var answer_taps:=0
var walk_load_done:=false
var lunch2b_ran:=false

func _initialize()->void:
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless":
		printerr("环境不符：需要 --headless --audio-driver Dummy，且 APPDATA 隔离到 game/builds/verify/ 之下")
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,title:String)->void:
	checks+=1
	if ok:return
	faults+=1
	printerr("FAIL ",title)

func qty(box:int,item:String)->int:
	return int(sim.bag.quantity(box,item))

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://story_return_main.cfg"
	lunch_path="user://story_return_lunch.cfg"
	sim=g.sim
	d=g.tale
	d.begin()
	g._update_view()
	g.ui.render()
	check(d.st.key=="paper" and sim.date==24 and sim.minutes==620.,"小屋开场 12/24 10:20")
	check(sim.people.all(func(a):return a.zone==1),"开场五人在屋里")
	check(not g.ui.bottom.visible and not g.ui.invite_button.visible,"初见只有纸条")
	check(not sim.days.purse.unlocked and sim.days.purse.coins==150 and sim.bag.money==150,"初始余额 150 枚，邀约未解锁")
	check(d.st.auto_read,"默认自动阅读")
	check(sim.bag.money==150,"开场萝卜币 150 枚")
	for n in 20:g._process(DT)
	check(d.action=="hello" and d.st.line==0,"纸条等主人回应")
	while d.st.active() and faults<14 and ticks<CAP_TICKS:
		_tick()
	if ticks>=CAP_TICKS and faults==0:
		check(false,"总步数超时，停在 "+d.st.key)
		_dump()
	if d.st.key=="end":
		_final()
		_end_load()
		_old_save()
	g.queue_free()
	await process_frame
	print("SECONDS total=",snappedf(total,.1))
	print("VISITS ",visits)
	print("BEATS ",beat_max)
	print("STORY_RETURN ",checks," checks ",faults," failures")
	quit(1 if faults else 0)

func _tick()->void:
	var key:String=d.st.key
	if key!=slot:
		slot=key
		visits[key]=int(visits.get(key,0))+1
		trail.append(key)
		print("AT ",key," t=",snappedf(total,.1)," money=",sim.bag.money," date=",sim.date," ",sim.clock_text()," line=",d.st.line)
		_slot_enter(key)
	var tag:String="%s-%d-%s-%s-%s-%s"%[key,d.st.line,d.wait_for,d.action,d.episode,d.moving]
	if tag!=watch:
		watch=tag
		still=0.
	if g.eve.active and g.eve.paused:g.eve.freeze(false)
	preload("res://tests/snow_choice_driver.gd").answer(g.eve)
	_scripted(key)
	var transit:bool=d.moving or d.cutting
	if d.st.away:
		_away_step(key)
	elif not g.eve.active and not transit:
		if d.wait_for=="blocked" and d.age>1.:
			d.choose()
		elif d.wait_for=="":
			_drive(key)
	if d.wait_for=="bath":
		bath_window=true
		if not bath_checked and sim.people.all(func(a):return String(a.busy).begins_with("泡澡")):
			bath_checked=true
			check(sim.people.all(func(a):return String(a.busy).begins_with("泡澡")),"泡澡中：五只都在水里")
	if bath_window and key!="spring":
		check(bath_checked,"泡澡等待里见过全员入水")
		bath_window=false
	if d.wait_for=="sleep":
		sleep_window=true
		if not sleep_checked and sim.people.all(func(a):return a.busy=="睡觉"):
			sleep_checked=true
			check(sim.done.get("shared_bed",false),"上床中被窝集合记入手帐")
	if sleep_window and key!="quilt":
		check(sleep_checked,"上床等待里见过全员睡觉")
		sleep_window=false
	if key=="answer" and d.wait_for=="rhythm" and not rhythm_seen:
		rhythm_seen=true
		check(d.beats.automatic,"第二天鼓点自动敲（等它敲完）")
	if key=="meal" and d.talking and not soup_shared_done:
		soup_shared_done=true
		check(sim.days.shared=="胡萝卜浓汤","喝掉同一锅汤")
		check(qty(7,"胡萝卜浓汤")==0,"汤分完了")
		check(sim.dirty_dishes>=1,"围炉的碗记进手帐")
	if g.eve.capturing:
		for unused in 4:await process_frame
	g._process(DT)
	total+=DT
	still+=DT
	ticks+=1
	if still>STALL:
		check(false,"卡住超过 %.0f 秒 %s"%[STALL,watch])
		_dump()
		return
	if ticks%100==0:await process_frame
	if not d.st.away:
		away_time=0.
		unexpected_reported=false

func _slot_enter(key:String)->void:
	check(sim.bag.money==money_expected,"钱账核对 "+key)
	match key:
		"meal":
			meal_entry_done=true
			check(sim.done.get("tale_served",false),"汤已开席")
			check(qty(7,"胡萝卜浓汤")==1,"买来的料煮成了一锅汤")
			check(d.wait_for=="dinner","等大家围炉")
		"morning":
			check(sim.date==25,"睡前关灯，醒来是 25 号")
		"frame":
			check(sim.date==24 and sim.minutes>=1260.,"夜市后回到家里")
		"spring":
			if photo_before_done:
				check(g.eve.photo_done,"合影演出拍完了")
				check(sim.days.photos.size()==0 and not d.has_print(),"无头环境不落照片文件")

func _scripted(key:String)->void:
	if key=="paper" and d.action=="hello" and not paper_hold_done:
		paper_hold+=DT
		if paper_hold>=2.4:
			check(d.st.line==0 and d.action=="hello","纸条停留 2.4 秒不推进")
			d.toggle()
			check(not d.st.auto_read,"切到手动阅读")
			paper_hold_done=true

func _drive(key:String)->void:
	# 纸条停留期：不替玩家按任何键，让 hello 一直等着。
	if key=="paper" and not paper_hold_done:
		return
	if d.talking:
		if not d.st.auto_read:
			_manual(key)
			return
		if kitchen_load_done and not probe_started:
			probe_started=true
			probe_key=key
			probe_line=d.st.line
			probe_wait=0.
			return
		if probe_started and not probe_done:
			probe_wait+=DT
			if key!=probe_key or d.st.line>probe_line:
				check(key!=probe_key or d.st.line==probe_line+1,"自动阅读自己翻行")
				probe_done=true
			elif probe_wait>6.5:
				check(false,"自动阅读 6.5 秒未自己翻行 "+watch)
				probe_done=true
			return
		if key=="candy" and d.st.line==2 and not candy_leave_done:
			candy_leave_done=true
			_leave_now()
			return
		if d.age>.55:
			d.choose()
	elif d.action!="":
		_cue(key)

func _manual(key:String)->void:
	if key=="paper" and d.st.line==1 and not manual_probe_done:
		manual_wait+=DT
		if manual_wait>=4.2:
			check(d.st.line==1 and not d.st.auto_read,"手动档 4.2 秒不自动翻行")
			manual_probe_done=true
		return
	if key=="paper" and d.st.line==3 and not paper_leave_done:
		paper_leave_done=true
		_leave_now()
		return
	if d.age>.56:
		d.choose()

func _cue(key:String)->void:
	var stamp:String=key+":"+str(d.st.line)
	if not cues_seen.has(stamp):cues_seen[stamp]=true
	if stamp=="photo:0" and not photo_before_done:
		photo_before_done=true
		check(not d.has_print() and sim.days.photos.size()==0,"合影前没有冲洗好的照片")
	if d.action=="beat":
		if d.beats.count<3 and d.beats.since>.64:
			d.choose()
			beat_max[key]=maxi(int(beat_max.get(key,0)),d.beats.count)
		return
	if d.age<=.56:
		return
	match d.action:
		"buy":
			var before:int=sim.bag.money
			var price:int=Meals.total(sim,"buy")
			check(price>0,"菜价有效 "+key)
			d.choose()
			_pay_check(key,before,price)
			if key=="market":check(qty(5,"胡萝卜")==2,"两根胡萝卜进了公共包")
			if key=="milk":check(qty(5,"牛奶")==1,"一瓶牛奶进了公共包")
		"snack":
			var before2:int=sim.bag.money
			var price2:int=Meals.total(sim,"snack")
			check(price2>0,"摊价有效 "+key)
			d.choose()
			_pay_check(key,before2,price2)
		"order":
			_order()
		"clothes":
			var money:int=sim.bag.money
			d.choose(true)
			check(sim.people.all(func(a):return a.look==12),"先收好，五只仍穿日常毛衫")
			check(sim.days.has_look(11,4) and money==sim.bag.money,"圣诞装已入衣橱，不收钱")
		"sew":
			d.choose(true)
			check(sim.done.get("tale_red_thread",false),"选中红布")
		"bowl":
			d.choose(true)
			check(d.st.bowl==1,"碗分支：一人一半")
		"place":
			d.choose(true)
			check(sim.done.get("tale_album",-1)==1,"相册放圣诞树旁边")
		"cook":
			if not kitchen_load_done:
				_kitchen_load()
			var soup0:int=qty(7,"胡萝卜浓汤")
			d.choose()
			check(qty(7,"胡萝卜浓汤")==soup0,"点灶先排备餐，汤还没煮好")
			check(sim.people.any(func(a):return a.tasks.any(func(t):return t.kind=="烹饪")),"排上了烹饪")
		"insert":
			var o:Dictionary=d.options()
			check(String(o.get("text","")).contains("昨晚那张") and String(o.get("primary",""))=="收好五只的画","没有冲洗时先收好五只的画")
			d.choose()
		"wait":
			if key=="answer":answer_taps+=1
			d.choose()
		_:
			d.choose()

func _pay_check(key:String,before:int,price:int)->void:
	var after:int=sim.bag.money
	check(before-after==price,"%s 扣款 %d 元"%[key,price])
	money_expected=after

func _order()->void:
	var before:int=sim.bag.money
	check(Meals.total(sim,"order")==40,"灯下三道 40 元")
	d.choose()
	var after:int=sim.bag.money
	check(before-after==40,"午饭已扣款 40 元")
	money_expected=after
	check(sim.done.get("tale_cue","")=="walk:11","点菜只记一次")
	check(g.art.table_zone==0 and g.art.diners.size()==5,"点菜后五人排队入座")
	check(g.art.diners.values().any(func(t:Variant)->bool:return t<0.),"此刻还没有五只上桌")
	# walk 只有 11 行正文，walk:11 是虚拟行：点完菜 read() 读到空行直接进午餐。
	# 所以「已扣午饭款未上桌」的落点是 lunch:0 + 五只还在路上 + 钱已扣。
	check(d.st.key=="lunch" and d.st.line==0,"点完菜停在午餐开席前")
	# 第一处读档：钱不退、进度原样。
	check(sim.save_at(g.user_save),"已扣款未上桌时存档")
	check(sim.read_at(g.user_save),"已扣款未上桌时读档")
	d.loaded()
	check(d.st.key=="lunch" and d.st.line==0,"读档保留 lunch:0")
	check(sim.bag.money==after,"读档不退也不重扣午饭钱")
	walk_load_done=true
	# 第二处读档：按产品 load_game 的顺序退桌再读，验证「只补座位，不重复扣钱」。
	lunch2b_ran=true
	check(sim.save_at(lunch_path),"午餐再存一份")
	check(sim.read_at(lunch_path),"午餐按产品顺序再读一次")
	g.art.leave_table(false)
	d.loaded()
	check(sim.bag.money==73,"退桌补座不重复扣钱")
	check(g.art.table_zone==-1 and g.art.diners.is_empty(),"退桌后是空桌")
	check(d.st.key=="lunch" and d.st.line==0,"退桌后读档同样保留 lunch:0")

func _kitchen_load()->void:
	kitchen_load_done=true
	check(sim.bag.money==140 and money_expected==140,"厨前萝卜币 150-6-4")
	check(qty(5,"胡萝卜")==2 and qty(5,"牛奶")==1,"厨前买齐两根萝卜一瓶牛奶")
	check(sim.days.tale.needed(sim,"胡萝卜")==0 and sim.days.tale.needed(sim,"牛奶")==0,"不再缺菜")
	check(sim.save_at(g.user_save),"厨前存档")
	check(sim.read_at(g.user_save),"厨前读档")
	d.loaded()
	check(d.st.key=="kitchen" and d.st.line==6,"读档保留 kitchen:6")
	check(not d.st.auto_read,"手动/自动开关随档保留")
	check(sim.days.tale.bear==-1 and sim.days.tale.bowl==-1,"结果分支未提前定")
	d.toggle()
	check(d.st.auto_read,"读档后恢复自动阅读")

func _leave_now()->void:
	left_key=d.st.key
	left_line=d.st.line
	left_text=String(d.current[1]) if d.current.size()>1 else ""
	d.leave()
	away_time=0.
	left_done=true

func _away_step(key:String)->void:
	away_time+=DT
	if away_time<1.2:return
	if left_done:
		check(d.st.key==left_key and d.st.line==left_line,"离开保留 %s:%d"%[left_key,left_line])
		check(not d.guiding() and g.ui.visible,"离开后先过自己的日子")
		d.choose()
		check(not d.st.away,"从离开处继续")
		check(d.st.key==left_key and d.st.line==left_line,"回来仍是 %s:%d"%[left_key,left_line])
		check(d.current.size()>1 and String(d.current[1])==left_text,"回来还是同一句话")
		left_done=false
	else:
		if not unexpected_reported:
			unexpected_reported=true
			check(false,"意外退场 "+key)
		d.choose()

func _dump()->void:
	printerr("STUCK 节点=",d.st.key," 行=",d.st.line," wait=",d.wait_for," action=",d.action,
		" talking=",d.talking," away=",d.st.away," moving=",d.moving," cutting=",d.cutting,
		" episode=",d.episode," eve=",g.eve.active)
	printerr("  当前文本=",d.current)
	printerr("  date=",sim.date," ",sim.clock_text()," money=",sim.bag.money,
		" meeting=",sim.meeting," story=",sim.story," table=",g.art.table_zone," diners=",g.art.diners)
	for i in 5:
		var a:Dictionary=sim.people[i]
		printerr("  P%d zone=%d busy=%s rem=%.1f tasks=%d p=%s"%[i,a.zone,a.busy,a.remaining,a.tasks.size(),a.p])
	var recent:=trail.size()
	printerr("  最近节点=",trail.slice(maxi(0,recent-12),recent))
	printerr("  复现：按本文件头部注释的命令原样重跑即可（同隔离 APPDATA）。")

func _final()->void:
	check(not d.st.active() and not d.guiding(),"故事收尾")
	check(sim.date==25 and sim.minutes>=720. and sim.minutes<780.,"25 号午饭时间")
	check(sim.bag.money==73 and money_expected==73,"150-6-4-27-40=73")
	check(sim.days.shared=="胡萝卜浓汤","手帐记着同一锅汤")
	check(sim.done.get("tale_red_thread",false) and sim.days.has_look(11,1),"重新读档仍有红色提手和圣诞装")
	check(qty(7,"胡萝卜浓汤")==0,"汤不剩")
	check(qty(5,"胡萝卜")==0 and qty(5,"牛奶")==0,"买来的料全部下锅")
	check(not sim.done.get("tale_refill",false),"没有触发补菜重买")
	check(int(visits.get("market",0))==1 and int(visits.get("milk",0))==1,"田野集/便利店各只进一次")
	for stamp:Variant in Book.CUES:
		check(cues_seen.has(stamp),"提示未走到 "+str(stamp))
	check(int(beat_max.get("pot",0))==3,"锅沿锅盖三下")
	check(int(beat_max.get("encore",0))==3,"第二天鼓面三下")
	var rhythm:Variant=sim.done.get("tale_rhythm",[])
	check(rhythm is Array and (rhythm as Array).size()==2,"三下的间隔留在档里")
	check(sim.done.get("tale_album",-1)==1,"相册选了圣诞树旁边")
	check(sim.days.tale.bowl==1,"碗是一人一半")
	check(sim.done.get("shared_bed",false),"一起睡过")
	check(g.art.table_zone==0 and g.art.diners.size()==5,"五只留在大排档")
	check(sim.days.purse.unlocked and sim.days.purse.coins==money_expected,"散场开启自由邀约，不送币")
	check(sim.days.photos.size()==0,"无头环境没有冲洗照片")
	check(sim.story_seen,"日历记得平安夜")
	check(rhythm_seen and answer_taps==1,"「等它敲完」只按了一次")
	check(meal_entry_done and soup_shared_done,"汤从灶到桌走完")
	check(photo_before_done,"合影前后都走到")
	check(walk_load_done and lunch2b_ran,"两处午饭读档都执行")
	check(kitchen_load_done,"厨前存读执行")
	check(paper_hold_done and manual_probe_done and probe_done,"停留/手动/自动都验到")
	check(paper_leave_done and candy_leave_done,"两处离开续玩都验到")

func _end_load()->void:
	check(sim.save_at(g.user_save),"收尾存档")
	check(sim.read_at(g.user_save),"收尾读档")
	d.loaded()
	check(sim.days.purse.unlocked and sim.bag.money==73 and sim.days.purse.coins==73,"读档保留新章与钱")
	check(d.st.key=="end","读档停在散场")

func _old_save()->void:
	var old_path:="user://story_return_old_notale.cfg"
	var cfg:=ConfigFile.new()
	check(cfg.load(g.user_save)==OK,"终档可以读出")
	var days_data:Variant=cfg.get_value("life","days",{})
	check(days_data is Dictionary and (days_data as Dictionary).has("tale"),"终档 days 里带 tale 字段")
	var stripped:Dictionary=(days_data as Dictionary).duplicate()
	stripped.erase("tale")
	stripped.erase("purse")
	# 无衣橱的旧档只含 v1 背包。
	var old_bag:Dictionary=cfg.get_value("life","bag")
	old_bag.version=1
	cfg.set_value("life","bag",old_bag)
	stripped.erase("first_christmas")
	# 真旧档没有新式针织衫或圣诞礼服。恢复旧版五只各自的普通预搭。
	var cast:Array=cfg.get_value("life","people")
	for i in 5:cast[i].look=[1,4,3,2,5][i]
	cfg.set_value("life","people",cast)
	cfg.set_value("life","days",stripped)
	check(cfg.save(old_path)==OK,"写出无 tale 的旧档")
	check(sim.read_at(old_path),"无 tale 旧档能读")
	check(sim.days.tale.key=="" and sim.days.tale.line==0,"旧档的故事进度全新")
	check(not sim.days.purse.unlocked,"旧档没有发过币")
	check(sim.bag.money==73 and sim.days.purse.coins==73,"无衣橱旧档沿用原余额")
	d.begin()
	for n in 12:g._process(DT)
	check(d.st.key=="paper" and sim.date==24 and sim.minutes==620.,"旧档仍能从纸条开场")
	check(sim.people.all(func(a):return a.zone==1),"旧档开场五人回家")
	check(d.action=="hello","旧档开场等主人回应")
	d.leave()
	check(d.st.away,"旧档试玩可随时离开")
