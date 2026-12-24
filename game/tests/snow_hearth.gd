extends "res://tests/snow_sleigh.gd"
## 烟囱礼物 · hearth 新分场独立验收（独立检查人 GLM，只新增本脚本，不改任何产品文件）。
## 复用 snow_sleigh.gd 的主线流程与全部原有断言，原样保留、不删减不放宽：
## 雪橇夜 20..38 秒、防连点、雪橇中存读、雪橇中离开、旧档 breakfast/parcels、
## 跳晨与倍速、早晨五扇窗、零变化、tale_visit/tale_melody 只置位一次等，
## 全部经继承继续生效。本脚本只补新版需求：
## 「烟囱另放礼物次晨拆开，窗台那份及朋友互赠都保留」。
##
## 已定接口（验收口径，不重议）：
##  - morning 之后新增分场 hearth（八句），走完才进 parcels：morning -> hearth -> parcels。
##  - hearth:0 retrieve「取出绿盒子」、hearth:2 unwrap「拆开绿盒子」、hearth:4 swirl「摇一摇雪景球」，
##    三个操作依次各出现一次。
##  - tale_cue 记当前操作；不发钱，不新增常驻 done 标记。
##  - 新片 36 秒，仍在原 20..38 要求内（继承断言核对，另打印实测值）。
##
## 覆盖：
##  1. 顺序 first_seq morning < hearth < parcels；hearth 八句走满（最远第 8 行）。
##  2. 三处提示的动作名与按钮文案逐一核对，各按一次，按下后 tale_cue 等于该步 stamp。
##  3. 拆开前（取出已按、拆开提示挂起）中途存读：行号保留、tale_cue 保留、取出不重做。
##  4. 拆开后（拆开已按、雪景球提示挂起）中途存读：取出与拆开都不重做。
##  5. hearth 中离开再回来（过自己的日子）：仍停 hearth:1，取出不必重做。
##  6. 退出再进分支：读回 hearth 落点档继续走，不回早晨、不重演取出，
##     拆开与雪景球各一次后到 parcels。
##  7. hearth 进出零钱不变；手帐除 tale_cue（已有标记的原地改写）外不新增键。
##  8. 朋友互赠保留：parcels:0/4/6 提示照常按到；旧档 breakfast/parcels 不倒回 hearth。
##
## 产品依赖（同期成员正在写入，未接通时对应断言 FAIL，按未测处理）：
##  tale_state.gd 的 ORDER 需在 morning 与 parcels 之间插入 "hearth"；
##  tale_script.gd 的 CLOCK 需加 hearth 起点、CUES 需加 hearth:0/2/4（动作与文案见上）、
##  CHAPTERS 加相应章节；tale_lines.gd 的 hearth 页（八句）已在。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离到 glm-hearth）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/deer24/glm-hearth/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/deer24/glm-hearth/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_hearth.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/deer24/glm-hearth').Path 'run.log')
## 退出码：0=全部通过；1=存在失败；2=环境不合（user:// 不在 builds/verify 下、非 Dummy、非 headless）。
## 落盘产物：隔离 user:// 内的 hearth 落点/拆前/拆后各档与引擎日志；不写任何产品文件
## （Godot 首次加载可能自动生成同目录 snow_hearth.gd.uid 伴生文件）。

# 已定接口：stamp -> 动作名 / 主按钮文案。
var hearth_cues:={"hearth:0":"retrieve","hearth:2":"unwrap","hearth:4":"swirl"}
var hearth_want:={"hearth:0":"取出绿盒子","hearth:2":"拆开绿盒子","hearth:4":"摇一摇雪景球"}

# hearth 落点与中途存读路径（隔离 user:// 内）。
var hearth_land_path:="user://hearthqa_land.cfg"
var hearth_pre_path:="user://hearthqa_pre_unwrap.cfg"
var hearth_mid_path:="user://hearthqa_mid_swirl.cfg"

# 主分支 hearth 观测。
var hearth_seen:=false
var hearth_maxline:=-1
var hearth_presses:={}
var hearth_order:Array=[]
var hearth_primary_checked:={}
var hearth_money:=0
var hearth_done_keys:={}
var hearth_pre_done:=false
var hearth_mid_done:=false
var hearth_land_saved:=false

# hearth 中的离开与回来。
var hearth_away_stage:=0
var hearth_away_tries:=0
var hearth_away_done:=false

# 退出再进分支（读回落点档续走）的按压计数。
var reenter_presses:={}

func _slot_enter(key:String)->void:
	super._slot_enter(key)
	if branch!="main":return
	match key:
		"hearth":
			hearth_seen=true
			hearth_money=int(sim.bag.money)
			hearth_done_keys={}
			for k in sim.done.keys():hearth_done_keys[k]=true
			check(_index_of(first_seq,"morning")>=0 and _index_of(first_seq,"morning")<_index_of(first_seq,"hearth"),
				"hearth 在 morning 之后才进（实际 "+str(first_seq)+"）")
		"parcels":
			if not hearth_seen:return
			check(_index_of(first_seq,"hearth")>=0 and _index_of(first_seq,"hearth")<_index_of(first_seq,"parcels"),
				"hearth 走完才进 parcels（实际 "+str(first_seq)+"）")
			check(sim.bag.money==hearth_money,"烟囱礼物拆开不发钱不扣钱")
			var new_keys:Array=[]
			for k in sim.done.keys():
				if not hearth_done_keys.has(k):new_keys.append(k)
			check(new_keys.all(func(k):return k=="tale_cue"),
				"hearth 不新增常驻 done 标记（实际新增："+str(new_keys)+"）")

func _scripted(key:String)->void:
	super._scripted(key)
	if key=="hearth":hearth_maxline=maxi(hearth_maxline,d.st.line)
	if branch!="main":return
	var stamp:String=key+":"+str(d.st.line)
	# 已定接口：三处提示的动作名与按钮文案，各验一次。
	if hearth_cues.has(stamp) and not hearth_primary_checked.has(stamp) \
			and d.action==String(hearth_cues[stamp]) and not d.talking:
		hearth_primary_checked[stamp]=true
		check(String(d.options().get("primary",""))==String(hearth_want[stamp]),"烟囱提示按钮 "+stamp)
		check(str(sim.done.get("tale_cue",""))!=stamp,"按下前 tale_cue 未提前记 "+stamp)
	# 取出完成后：先存落点档，再离开一次马上回来（退出再进）。
	if not hearth_land_saved and str(sim.done.get("tale_cue",""))=="hearth:0" \
			and stamp=="hearth:1" and d.talking and not d.st.away:
		hearth_land_saved=true
		check(sim.save_at(hearth_land_path),"hearth 落点存档")
		hearth_away_stage=1
		hearth_away_tries=0
		away_time=0.
		d.leave()
		check(d.st.away and not d.guiding(),"hearth 中可以离开，先过自己的日子")
		return
	# 拆开前的中途存读：取出不重做。
	if not hearth_pre_done and cue_pressed.has("hearth:0") and not cue_pressed.has("hearth:2") \
			and stamp=="hearth:2" and d.action=="unwrap" and not d.talking and not d.st.away:
		hearth_pre_done=true
		check(sim.save_at(hearth_pre_path),"拆开前中途存档")
		check(sim.read_at(hearth_pre_path),"拆开前中途读档")
		d.loaded()
		check(d.st.key=="hearth" and d.st.line==2,"读回仍在 hearth:2")
		check(str(sim.done.get("tale_cue",""))=="hearth:0","读回保留 tale_cue=hearth:0")
		check(int(hearth_presses.get("hearth:0",0))==1,"读回不重做取出")
		return
	# 拆开后的中途存读：取出与拆开都不重做。
	if not hearth_mid_done and cue_pressed.has("hearth:2") and not cue_pressed.has("hearth:4") \
			and stamp=="hearth:4" and d.action=="swirl" and not d.talking and not d.st.away:
		hearth_mid_done=true
		check(sim.save_at(hearth_mid_path),"拆开后中途存档")
		check(sim.read_at(hearth_mid_path),"拆开后中途读档")
		d.loaded()
		check(d.st.key=="hearth" and d.st.line==4,"读回仍在 hearth:4")
		check(str(sim.done.get("tale_cue",""))=="hearth:2","读回保留 tale_cue=hearth:2")
		check(int(hearth_presses.get("hearth:0",0))==1 and int(hearth_presses.get("hearth:2",0))==1,
			"读回不重做取出与拆开")

func _cue(key:String,stamp:String)->void:
	# 主线和重进共用父脚本的按键记录。按本次是否真的执行动作计数，避免漏掉重进或重复触发。
	var pressing:bool=hearth_cues.has(stamp) and d.age>.56
	var before:String=d.action
	super._cue(key,stamp)
	if not pressing:return
	check(before==hearth_cues[stamp] and d.action=="","确认操作后本次提示消失 "+stamp)
	check(str(sim.done.get("tale_cue",""))==stamp,"tale_cue 记当前操作 "+stamp)
	if branch=="main":
		hearth_presses[stamp]=int(hearth_presses.get(stamp,0))+1
		hearth_order.append(stamp)
	elif branch=="reenter":
		reenter_presses[stamp]=int(reenter_presses.get(stamp,0))+1

func _away_step(key:String)->void:
	if branch=="main" and hearth_away_stage==1:
		away_time+=DT
		if away_time<1.0:return
		away_time=0.
		d.choose()
		if d.st.away:
			hearth_away_tries+=1
			if hearth_away_tries>40:
				check(false,"hearth 中离开后一直回不来故事")
				hearth_away_stage=0
			return
		hearth_away_stage=0
		hearth_away_done=true
		check(d.st.key=="hearth" and d.st.line==1,"回来仍停在 hearth:1")
		check(str(sim.done.get("tale_cue",""))=="hearth:0","回来后取出不必重做（tale_cue 保留）")
		return
	super._away_step(key)

func _final()->void:
	super._final()
	print("HEARTH_ORDER ",hearth_order)
	print("INFO 新片（雪橇夜）实测 %.1f 秒，要求 20..38，本轮新片 36 秒"%sleigh_time)
	check(hearth_seen,"烟囱新分场 hearth 已进入")
	check(_index_of(first_seq,"morning")>=0 and _index_of(first_seq,"morning")<_index_of(first_seq,"hearth")
		and _index_of(first_seq,"hearth")<_index_of(first_seq,"parcels"),
		"顺序 morning->hearth->parcels（实际 "+str(first_seq)+"）")
	check(hearth_maxline>=7,"hearth 八句走满（最远第 %d 行）"%(hearth_maxline+1))
	check(hearth_order==["hearth:0","hearth:2","hearth:4"],
		"取出->拆开->摇雪景球依次各一次（实际 "+str(hearth_order)+"）")
	for stamp in hearth_cues:
		check(cue_pressed.has(stamp),"烟囱操作按到 "+stamp)
		check(hearth_primary_checked.has(stamp),"烟囱提示按钮已验 "+stamp)
	for stamp in ["parcels:0","parcels:4","parcels:6"]:
		check(cue_pressed.has(stamp),"朋友互拆提示仍在 "+stamp)
	check(hearth_pre_done,"拆开前的中途存读已执行")
	check(hearth_mid_done,"拆开后的中途存读已执行")
	check(hearth_land_saved,"hearth 落点档已存")
	check(hearth_away_done,"hearth 中的离开与回来已执行")
	_hearth_reenter()

func _hearth_reenter()->void:
	if not FileAccess.file_exists(hearth_land_path):
		check(false,"缺 hearth 落点档，跳过退出再进分支")
		return
	branch="reenter"
	phase_keys={}
	reenter_presses={}
	stop_when=func():return phase_keys.has("parcels") or phase_keys.has("breakfast") or phase_keys.has("stockings")
	check(sim.read_at(hearth_land_path),"退出再进：读回 hearth 落点档")
	d.loaded()
	money_expected=int(sim.bag.money)
	check(d.st.key=="hearth" and d.st.line==1,"重进仍停在 hearth:1，不回早晨")
	check(str(sim.done.get("tale_cue",""))=="hearth:0","重进保留 tale_cue=hearth:0，取出不用重做")
	_run("退出再进",8000)
	check(phase_keys.has("parcels"),"重进后从 hearth 继续走到 parcels")
	check(not phase_keys.has("morning"),"重进不回早晨")
	check(int(reenter_presses.get("hearth:0",0))==0,"重进不重做取出")
	check(int(reenter_presses.get("hearth:2",0))==1,"重进后拆开一次")
	check(int(reenter_presses.get("hearth:4",0))==1,"重进后摇雪景球一次")

func _old_breakfast()->void:
	super._old_breakfast()
	check(not phase_keys.has("hearth"),"旧档 breakfast 不倒回 hearth")

func _old_parcels()->void:
	super._old_parcels()
	check(not phase_keys.has("hearth"),"旧档 parcels 不倒回 hearth")
