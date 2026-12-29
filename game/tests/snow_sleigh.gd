extends SceneTree
## 圣诞老人送礼 · 雪橇夜与圣诞早晨独立验收（独立检查人 GLM，只新增本脚本，不改任何产品文件）。
## 沿用 snow_story_return.gd 的启动与推进办法（life.tscn 关自动 process、game.tale.begin()、
## 自定义 game.user_save、g._process(.08)、sim.save_at/read_at + d.loaded() 与 d.choose()），
## 模拟走游戏，不硬匹配源码实现；旧档只按外部行为验证。
##
## 覆盖（对应本单要求）：
##  1. quilt:6 按 d.choose() 停留本行，进入 d.wait_for=="sleigh" 雪橇夜，自动 20..38 秒走完。
##  2. 雪橇期间日期固定 12 月 25 日 00:08（抽样核对，不吃时间）。
##  3. 防连点：进雪橇后立刻连按不跳过；约 0.6 秒后 d.choose() 可跳至次晨（单独分支持仓）。
##  4. 雪橇中 d.leave/保存/读回/回故事都继续夜里，不跳晨、不重复睡觉（跳晨分支里验）。
##  5. 夜里自然走完 sim.done.tale_visit 为 true，且全程只置位一次。
##  6. morning:3 倒靴子、9 看窗、11 拆盒、13 转星星、16 第五扇小窗；
##     按下第五扇 sim.done.tale_melody 为 true，保持到散场，只置位一次。
##  7. 新剧情从 morning 起床接四个操作再互拆；过了 morning 主线 parcels -> breakfast -> stockings。
##  8. 快照（雪橇前）到 stockings 结束：金币、背包、衣着、发币钱包零变化，不得产生物品与消耗。
##  9. 第五扇未按之前的中途读回：行号、旗标、夜里进度不丢。
## 10. 旧档（breakfast 或 parcels 落点、done 无 tale_visit/tale_melody）：当成旧档已打开，
##     保持旧版 breakfast->parcels->stockings 流程，不再回早晨重演。
## 11. 重进与连按、调倍速（sim.pace=2 抽查）不重复睡觉、不重复奖励。
## 12. 少动效（ui.motion_off）雪橇仍能走完；收尾仍是 25 号午饭、73 元、散场发币。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离到 snow-santaqa24）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/snow-santaqa24/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/snow-santaqa24/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_sleigh.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/snow-santaqa24').Path 'run.log')
## 退出码：0=全部通过；1=存在失败；2=环境不合（user:// 不在 builds/verify 下、非 Dummy、非 headless）。
## 落盘产物：隔离 user:// 里的雪橇前/雪橇中/早晨中/breakfast/parcels 各档、两个旧档与引擎日志；
## 不写任何产品文件（Godot 首次加载可能自动生成同目录 .uid 伴生文件）。

const DT:=0.08
const CAP_TICKS:=120000
const STALL:=54.
const SLEIGH_MIN:=20.
const SLEIGH_MAX:=38.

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
var first_seq:Array=[]
var phase_seq:Array=[]
var phase_keys:={}
var branch:="main"
var phase_faults:=0
var stop_when:Callable=Callable()
var money_expected:=150

# 各分支持档路径（全部在隔离 user:// 内）。
var main_save:="user://santaqa_main.cfg"
var presleigh_path:="user://santaqa_presleigh.cfg"
var sleigh_mid_path:="user://santaqa_sleigh_mid.cfg"
var morning_mid_path:="user://santaqa_morning_mid.cfg"
var at_breakfast_path:="user://santaqa_at_breakfast.cfg"
var at_parcels_path:="user://santaqa_at_parcels.cfg"
var old_breakfast_path:="user://santaqa_old_breakfast.cfg"
var old_parcels_path:="user://santaqa_old_parcels.cfg"

# 雪橇前快照与零变化核对。
var snap_money:=0
var snap_bag:={}
var snap_looks:Array=[]
var snap_done_keys:={}
var stretch_checked:=false

# 主分支雪橇夜。
var sleigh_pressed:=false
var sleigh_visited:=false
var sleigh_time:=0.
var sleigh_clock_samples:=0
var sleigh_clock_bad:=0
var sleigh_unstick_done:=false
var quilt6_primary_ok:=false

# 跳晨分支（重进/连按/倍速/读回都在这条支路验）。
var skip_stage:=0
var skip_sleigh_time:=0.
var skip_pace_ticks:=0
var skip_retries:=0
var skip_in_sleigh:=false
var scripted_away:=false

var morning_mid_done:=false
var melody_press_done:=false
var melody_before_ok:=false
var cue_primary_checked:={}
var cue_pressed:={}
var prev_asleep:=false
var asleep_flips:=0
var prev_visit:=false
var visit_flips:=0
var prev_melody:=false
var melody_flips:=0
var unexpected_reported:=false
var away_time:=0.
var answer_taps:=0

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
	phase_faults+=1
	printerr("FAIL ",title)

func done_has(name:String)->bool:
	return bool(sim.done.get(name,false))

func _index_of(arr:Array,key:String)->int:
	return arr.find(key)

func _same_bag(a:Dictionary,b:Dictionary)->bool:
	if int(a.get("money",-1))!=int(b.get("money",-1)):return false
	var ab:Array=a.get("boxes",[])
	var bb:Array=b.get("boxes",[])
	if ab.size()!=bb.size():return false
	for i in ab.size():
		if str(ab[i])!=str(bb[i]):return false
	return true

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save=main_save
	sim=g.sim
	d=g.tale
	d.begin()
	g._update_view()
	g.ui.render()
	check(d.st.key=="paper","小屋开场从纸条开始")
	check(sim.bag.money==150 and sim.days.purse.coins==150,"开场萝卜币 150 枚")
	for n in 20:g._process(DT)
	check(d.action=="hello","纸条等主人回应")
	# 主线：一次从纸条走到散场，途中验雪橇夜、早晨五扇窗与顺序。
	branch="main"
	stop_when=func():return d.st.key=="end"
	_run("主线",96000)
	if d.st.key=="end":_final()
	else:check(false,"主线未走到散场，停在 "+d.st.key+":"+str(d.st.line))
	_old_breakfast()
	_old_parcels()
	_skip_branch()
	g.queue_free()
	await process_frame
	print("SLEIGH_TIME ",snappedf(sleigh_time,.1))
	print("VISITS ",visits)
	print("FIRST_SEQ ",first_seq)
	print("SANTA_SLEIGH ",checks," checks ",faults," failures")
	quit(1 if faults else 0)

func _run(label:String,cap:int)->void:
	phase_faults=0
	phase_seq=[]
	print("PHASE ",branch)
	var used:=0
	while used<cap and ticks<CAP_TICKS and faults<40 and phase_faults<14:
		if stop_when.call():break
		_tick()
		used+=1
	if used>=cap or ticks>=CAP_TICKS:
		check(false,label+" 步数超时，停在 "+d.st.key+":"+str(d.st.line))
		_dump()
	print("PHASE_DONE ",branch," key=",d.st.key,":",d.st.line," wait=",d.wait_for," money=",sim.bag.money)

func _tick()->void:
	# 加速演完整晚时关闭拟音，避免无窗测试结束时仍有铃声等待播放。
	g.eve.audio=false
	var key:String=d.st.key
	if key!=slot:
		slot=key
		visits[key]=int(visits.get(key,0))+1
		if not phase_keys.has(key):
			phase_keys[key]=true
			phase_seq.append(key)
			if branch=="main":first_seq.append(key)
			print("AT ",key," t=",snappedf(total,.1)," money=",sim.bag.money,
				" date=",sim.date," ",sim.clock_text()," line=",d.st.line," branch=",branch)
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
	_counters()
	if g.eve.capturing:
		for unused in 4:await process_frame
	# 完成送礼的同一帧就会转到早晨，分别核对换场前后的时钟。
	var in_flight:bool=branch=="main" and d.sleigh.active
	var last_night_tick:bool=in_flight and sim.date==25 and sim.clock_text()=="00:08"
	g._process(DT)
	if in_flight and not d.sleigh.active:
		check(last_night_tick,"送礼最后一帧仍是 25 号 00:08")
		check(d.st.key=="morning" and done_has("tale_visit"),"送礼后直接进入早晨，不再等一轮睡觉")
		sleigh_visited=true
	total+=DT
	still+=DT
	ticks+=1
	if still>STALL:
		check(false,"卡住超过 %.0f 秒 %s"%[STALL,watch])
		_dump()
		return
	if ticks%100==0:await process_frame

func _counters()->void:
	var asleep:bool=sim.people.all(func(a):return a.busy=="睡觉")
	if asleep and not prev_asleep:asleep_flips+=1
	prev_asleep=asleep
	var visit_now:bool=done_has("tale_visit")
	if visit_now and not prev_visit:visit_flips+=1
	prev_visit=visit_now
	var melody_now:bool=done_has("tale_melody")
	if melody_now and not prev_melody:melody_flips+=1
	prev_melody=melody_now
	# 主分支：雪橇等待累计与 00:08 时钟抽样。
	if branch=="main" and d.st.key=="quilt" and String(d.wait_for)=="sleigh":
		sleigh_time+=DT
		if ticks%24==0:
			sleigh_clock_samples+=1
			if sim.date!=25 or sim.clock_text()!="00:08":sleigh_clock_bad+=1
	# 跳晨分支：雪橇等待累计。
	if branch=="skip" and d.st.key=="quilt" and String(d.wait_for)=="sleigh":
		skip_sleigh_time+=DT

func _slot_enter(key:String)->void:
	check(sim.bag.money==money_expected,"钱账核对 "+branch+" "+key)
	match key:
		"quilt":
			if branch=="main":
				check(sim.date==25 and sim.clock_text()=="00:08","关灯后停在 25 号 00:08")
		"morning":
			if branch=="main":
				g.ui.motion_off=false
				if sleigh_visited:
					check(sim.date==25 and sim.clock_text()=="08:18","雪橇走完到次晨 25 号 08:18")
					check(sleigh_time>=SLEIGH_MIN and sleigh_time<=SLEIGH_MAX,
						"雪橇自动时长 %.1f 秒（要求 20..38）"%sleigh_time)
					check(done_has("tale_visit"),"夜里结束 tale_visit 记入手帐")
				else:
					print("INFO morning 到达时未经过雪橇自然完成：visit=",done_has("tale_visit"),
						" sleigh_time=",snappedf(sleigh_time,.1))
		"breakfast":
			if branch=="main" and not FileAccess.file_exists(at_breakfast_path):
				check(sim.save_at(at_breakfast_path),"breakfast 落点存档")
		"parcels":
			if branch=="main" and not FileAccess.file_exists(at_parcels_path):
				check(sim.save_at(at_parcels_path),"parcels 落点存档")
		"stockings":
			if branch=="main":
				check(not sim.days.purse.unlocked and sim.days.purse.coins==snap_money,"新剧情走到袜子仍没发币没扣钱")
		"prints":
			if branch=="main" and not stretch_checked:
				stretch_checked=true
				check(sim.bag.money==snap_money,"雪橇到袜子：萝卜币未变")
				check(_same_bag(sim.bag.dump(),snap_bag),"雪橇到袜子：背包无增减、无消耗")
				var looks:Array=sim.people.map(func(a):return a.look)
				check(looks==snap_looks,"雪橇到袜子：没人换衣")
				var new_keys:Array=[]
				for k in sim.done.keys():
					if not snap_done_keys.has(k):new_keys.append(k)
				# 「睡觉」是任务完成时的通用手帐标记：life_state 任务完成写 done[task.kind]，
				# 选中角色睡醒即写入；HEAD 提交（d6dae64）已有此行为，与雪橇新内容无关。
				# 真正的零副作用（物品/金币/换衣/消耗/发币）已由上面背包、零钱、衣着、钱包核对覆盖。
				check(new_keys.all(func(k):return k in ["tale_visit","tale_melody","睡觉"]),
					"手帐新增标记只有 tale_visit/tale_melody/睡觉（实际新增："+str(new_keys)+"）")

func _scripted(key:String)->void:
	var stamp:String=key+":"+str(d.st.line)
	if branch=="main":
		if stamp=="quilt:6" and not sleigh_pressed and d.action!="":
			_sleigh_start()
			return
		if sleigh_pressed and not sleigh_visited and d.st.key=="quilt" \
				and String(d.wait_for)=="sleigh" and sleigh_time>SLEIGH_MAX+10. and not sleigh_unstick_done:
			sleigh_unstick_done=true
			check(false,"雪橇 %.1f 秒仍未走完（要求 20..38）"%sleigh_time)
			d.choose()
			return
		if d.st.key=="morning":_morning_watch(stamp)
	if branch=="skip":_skip_watch(key,stamp)

func _sleigh_start()->void:
	if not quilt6_primary_ok:
		quilt6_primary_ok=true
		check(String(d.options().get("primary",""))=="关灯，明早见","quilt:6 邀请是「关灯，明早见」")
		snap_money=int(sim.bag.money)
		snap_bag=sim.bag.dump()
		snap_looks=sim.people.map(func(a):return a.look)
		snap_done_keys={}
		for k in sim.done.keys():snap_done_keys[k]=true
		check(not done_has("tale_visit") and not done_has("tale_melody"),"雪橇前没有到访与旋律标记")
		check(sim.save_at(presleigh_path),"雪橇前存档")
		check(sim.date==25 and sim.clock_text()=="00:08","按下前仍是 25 号 00:08")
	sleigh_pressed=true
	d.choose()
	var stayed:bool=(d.st.key=="quilt" and d.st.line==6)
	check(stayed,"quilt:6 按下后停留本行")
	check(String(d.wait_for)=="sleigh","按下后进入雪橇夜等待（wait_for=sleigh）")
	if stayed and String(d.wait_for)=="sleigh":
		for i in 3:d.choose()
		check(d.st.key=="quilt" and d.st.line==6 and String(d.wait_for)=="sleigh",
			"进雪橇后连按不跳过（防连点）")
		g.ui.motion_off=true

func _morning_watch(stamp:String)->void:
	if not cue_primary_checked.has(stamp) and d.action!="" and not d.talking:
		var want:String={
			"morning:3":"把靴子倒过来","morning:9":"拉开窗帘","morning:11":"解开金色的结",
			"morning:13":"拧半圈星星","morning:16":"推开最矮的小窗"}.get(stamp,"")
		if want!="":
			cue_primary_checked[stamp]=true
			check(String(d.options().get("primary",""))==want,"早晨提示按钮 "+stamp)
	# 第五扇按下前：旋律还没入档。
	if stamp=="morning:16" and not melody_press_done and d.action=="little" and not d.talking:
		melody_press_done=true
		melody_before_ok=not done_has("tale_melody")
		check(melody_before_ok,"按第五扇前还没有旋律标记")
	# 四扇之后、第五扇之前的中途读回。
	if not morning_mid_done and cue_pressed.has("morning:13") and not cue_pressed.has("morning:16") \
			and d.st.key=="morning" and d.st.line in [14,15] and String(d.action)=="" and not d.st.away:
		morning_mid_done=true
		var keep_line:int=d.st.line
		check(sim.save_at(morning_mid_path),"第五扇前中途存档")
		check(sim.read_at(morning_mid_path),"第五扇前中途读档")
		d.loaded()
		check(d.st.key=="morning" and d.st.line==keep_line,"读回仍在早晨第 %d 行，进度不丢"%keep_line)
		check(not done_has("tale_melody"),"第五扇未按，读回后仍无旋律标记")
		check(done_has("tale_visit"),"读回保留夜里到访标记")

func _skip_watch(key:String,stamp:String)->void:
	match skip_stage:
		0:
			if stamp=="quilt:6" and d.action!="" and not d.talking and not d.st.away:
				check(not done_has("tale_visit") and not done_has("tale_melody"),
					"雪橇前档读回后没有到访/旋律标记")
				skip_stage=1
				d.choose()
				var entered:bool=(d.st.key=="quilt" and d.st.line==6 and String(d.wait_for)=="sleigh")
				check(entered,"重读档后按下仍停留 quilt:6 并进入雪橇夜")
				if entered:
					skip_in_sleigh=true
					for i in 3:d.choose()
					check(d.st.key=="quilt" and String(d.wait_for)=="sleigh","雪橇前档里连按同样不跳过")
				else:
					print("INFO 跳过分支未进入雪橇：key=",d.st.key," line=",d.st.line," wait=",d.wait_for)
					skip_stage=6
		1:
			if skip_sleigh_time>=.7 and not scripted_away:
				skip_stage=2
				scripted_away=true
				away_time=0.
				d.leave()
				check(d.st.away and not d.guiding(),"雪橇中可以离开，先过自己的日子")
		3:
			skip_stage=4
			var keep_key:String=d.st.key
			var keep_line:int=d.st.line
			check(sim.save_at(sleigh_mid_path),"雪橇中存档")
			check(sim.read_at(sleigh_mid_path),"雪橇中读档")
			d.loaded()
			var still_night:bool=(d.st.key==keep_key and d.st.line==keep_line and not d.st.away)
			check(still_night,"雪橇中读回仍在夜里 %s:%d"%[keep_key,keep_line])
			check(sim.date==25 and sim.clock_text()=="00:08","雪橇中读回时钟仍是 25 号 00:08")
			if still_night and d.action!="":
				d.choose()
			skip_in_sleigh=skip_in_sleigh or (d.st.key=="quilt" and String(d.wait_for)=="sleigh")
			check(skip_in_sleigh,"读回后继续雪橇夜（等待中或已到访）")
		4:
			if (skip_sleigh_time>=1.4 or d.st.key!="quilt") and not scripted_away:
				skip_stage=5
				skip_pace_ticks=0
				sim.pace=2.
		5:
			skip_pace_ticks+=1
			if skip_pace_ticks>=25:
				sim.pace=1.
				skip_stage=6
				check(d.st.key=="quilt","倍速抽查期间雪橇夜照常（不重复睡觉）")
				var pre_key:String=d.st.key
				if pre_key=="quilt":skip_in_sleigh=true
				d.choose()
				check(skip_in_sleigh and pre_key=="quilt" and d.st.key=="morning",
					"0.6 秒防连点后可以跳至次晨（实际到 "+d.st.key+"）")
				print("INFO 跳晨后 tale_visit=",done_has("tale_visit"),
					" tale_melody=",done_has("tale_melody"))

func _drive(key:String)->void:
	var stamp:String=key+":"+str(d.st.line)
	if stamp=="quilt:6" or d.episode!="":
		return
	if d.talking:
		if d.age>.55:d.choose()
	elif d.action!="":
		_cue(key,stamp)

func _cue(key:String,stamp:String)->void:
	if d.age<=.56:return
	cue_pressed[stamp]=true
	var act:String=d.action
	match act:
		"beat":
			if d.beats.count<3 and d.beats.since>.64:d.choose()
		"wait":
			if answer_taps==0:
				answer_taps+=1
				d.choose()
		"clothes","sew","place":
			d.choose(true)
		"bowl":
			d.choose(false)
		"buy","snack","order":
			var before:int=int(sim.bag.money)
			d.choose()
			var paid:int=before-int(sim.bag.money)
			check(paid>0,key+" 买单扣款 "+str(paid)+" 元")
			money_expected=int(sim.bag.money)
			if act=="order":
				check(d.st.key=="lunch" and d.st.line==0,"点完菜停在午餐开席前")
		_:
			d.choose()
			if stamp=="morning:16":
				check(done_has("tale_melody"),"按下第五扇后 tale_melody 记入手帐")

func _away_step(key:String)->void:
	away_time+=DT
	if branch=="skip" and scripted_away:
		if away_time<1.0:return
		away_time=0.
		skip_retries+=1
		if skip_retries>40:
			check(false,"雪橇中离开后一直回不去故事")
			scripted_away=false
			skip_stage=6
			return
		d.choose()
		if not d.st.away:
			scripted_away=false
			var back:bool=(d.st.key=="quilt" and d.st.line==6)
			check(back,"回故事仍在夜里 quilt:6")
			if back and d.action!="":
				d.choose()
			check(String(d.wait_for)=="sleigh","回故事后雪橇夜继续")
			skip_stage=3
		return
	if away_time<1.2:return
	away_time=0.
	if not unexpected_reported:
		unexpected_reported=true
		check(false,"计划外退场 "+key+"（branch="+branch+"）")
	d.choose()

func _final()->void:
	check(not d.st.active(),"故事收尾散场")
	check(sim.date==25 and sim.minutes>=720. and sim.minutes<780.,"25 号午饭时间")
	check(sim.bag.money==73 and money_expected==73,"150-6-4-27-40=73")
	check(done_has("tale_visit"),"散场仍记着夜里到访 tale_visit")
	check(done_has("tale_melody"),"旋律标记保持到散场 tale_melody")
	check(sim.days.purse.unlocked and sim.days.purse.coins==money_expected,"散场开启自由邀约，不送币")
	check(sim.people.map(func(a):return a.look)==snap_looks,"全程没有换衣")
	check(_index_of(first_seq,"quilt")>=0 and _index_of(first_seq,"quilt")<_index_of(first_seq,"morning"),
		"睡前是 quilt，起床先进 morning")
	check(_index_of(first_seq,"morning")<_index_of(first_seq,"parcels"),"早晨四扇窗之后才互拆 parcels")
	check(_index_of(first_seq,"parcels")<_index_of(first_seq,"breakfast"),"互拆之后才是早饭")
	check(_index_of(first_seq,"breakfast")<_index_of(first_seq,"stockings"),"早饭之后才是袜子")
	check(asleep_flips==1,"五只只一起睡了一次（实际 %d 次）"%asleep_flips)
	check(visit_flips==1,"tale_visit 只置位一次（实际 %d 次）"%visit_flips)
	check(melody_flips==1,"tale_melody 只置位一次（实际 %d 次）"%melody_flips)
	check(sleigh_clock_samples>=5 and sleigh_clock_bad==0,
		"雪橇期间时钟抽样固定 25 号 00:08（抽样 %d 次，偏离 %d 次）"%[sleigh_clock_samples,sleigh_clock_bad])
	check(sleigh_time>=SLEIGH_MIN and sleigh_time<=SLEIGH_MAX,
		"雪橇自动时长 %.1f 秒（要求 20..38）"%sleigh_time)
	check(melody_press_done and melody_before_ok,"第五扇按下前后都验到")
	check(morning_mid_done,"第五扇前的中途读回已执行")
	check(stretch_checked,"雪橇到袜子的零变化核对已执行")
	for stamp in ["morning:3","morning:9","morning:11","morning:13","morning:16"]:
		check(cue_pressed.has(stamp),"早晨提示按到 "+stamp)

func _strip_flags(src:String,dst:String)->bool:
	var cfg:=ConfigFile.new()
	if cfg.load(src)!=OK:
		check(false,"落点档读不出 "+src)
		return false
	var done_data:Variant=cfg.get_value("life","done",{})
	if not done_data is Dictionary:
		check(false,"档内 done 不是字典")
		return false
	(done_data as Dictionary).erase("tale_visit")
	(done_data as Dictionary).erase("tale_melody")
	cfg.set_value("life","done",done_data)
	check(cfg.save(dst)==OK,"写出旧档 "+dst)
	return true

func _old_breakfast()->void:
	if not FileAccess.file_exists(at_breakfast_path):
		check(false,"缺 breakfast 落点档，跳过旧档分支")
		return
	if not _strip_flags(at_breakfast_path,old_breakfast_path):return
	branch="oldbreak"
	phase_keys={}
	stop_when=func():return phase_keys.has("stockings") or phase_keys.has("morning")
	check(sim.read_at(old_breakfast_path),"旧档(breakfast)读回")
	d.loaded()
	money_expected=int(sim.bag.money)
	check(d.st.key=="breakfast" and d.st.line==0,"旧档 breakfast 读回仍停在 breakfast:0，不当成没开过")
	_run("旧档 breakfast",16000)
	check(phase_keys.has("parcels"),"旧档 breakfast 之后仍走到 parcels（旧版流程）")
	check(phase_keys.has("stockings"),"旧档 breakfast 之后走到 stockings")
	check(not phase_keys.has("morning"),"旧档不再回早晨重演")
	check(_index_of(phase_seq,"parcels")>=0 and _index_of(phase_seq,"parcels")<_index_of(phase_seq,"stockings"),
		"旧档顺序 parcels 在 stockings 之前（实际 "+str(phase_seq)+"）")

func _old_parcels()->void:
	if not FileAccess.file_exists(at_parcels_path):
		check(false,"缺 parcels 落点档，跳过旧档分支")
		return
	if not _strip_flags(at_parcels_path,old_parcels_path):return
	branch="oldparcels"
	phase_keys={}
	stop_when=func():return phase_keys.has("stockings") or phase_keys.has("breakfast") or phase_keys.has("morning")
	check(sim.read_at(old_parcels_path),"旧档(parcels)读回")
	d.loaded()
	money_expected=int(sim.bag.money)
	check(d.st.key=="parcels" and d.st.line==0,"旧档 parcels 读回仍停在 parcels:0，不当成没开过")
	_run("旧档 parcels",16000)
	check(phase_keys.has("stockings"),"旧档 parcels 之后走到 stockings")
	check(not phase_keys.has("morning"),"旧档 parcels 不回早晨重演")
	check(not phase_keys.has("breakfast"),"旧档 parcels 按旧版流程不再折回 breakfast（实际 "+str(phase_seq)+"）")

func _skip_branch()->void:
	if not FileAccess.file_exists(presleigh_path):
		check(false,"缺雪橇前存档，跳过跳晨分支")
		return
	branch="skip"
	phase_keys={}
	skip_stage=0
	stop_when=func():return skip_stage>=6
	check(sim.read_at(presleigh_path),"读回雪橇前存档")
	d.loaded()
	money_expected=int(sim.bag.money)
	_run("跳晨分支",20000)

func _dump()->void:
	printerr("STUCK 节点=",d.st.key," 行=",d.st.line," wait=",d.wait_for," action=",d.action,
		" talking=",d.talking," away=",d.st.away," moving=",d.moving," cutting=",d.cutting,
		" episode=",d.episode," branch=",branch," eve=",g.eve.active,
		" date=",sim.date," ",sim.clock_text()," money=",sim.bag.money)
	printerr("  当前文本=",d.current)
	printerr("  复现：按本文件头部注释的命令原样重跑即可（同隔离 APPDATA）。")
