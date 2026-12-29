extends SceneTree
## 平安夜剧情独立回归。只认行为令牌与结构，不绑定台词文案。
## 覆盖：五段时间推进、12 个结尾、选择窗口、长按托耳与释放、自动超时、手动分支保护、错误对象、
## 再次进入、五场进度历史重复与损坏、旧无 eve 存档、晚餐 11+16 s 跨零点收尾与近退避重复记录、
## 文件级 v1 旧档（无 days/eve）读档、v2 往返与损坏 eve 拒读。
## 夹具：存档用例写入 user://verify/evening23/plot-glm/，不触碰正式存档；日志写在本目录。
## 运行（PowerShell，仓库根目录）：
##   $env:APPDATA="$PWD\game\builds\verify\evening23\plot-glm\appdata"
##   godot --headless --audio-driver Dummy --path game --script res://tests/snow_eve_story.gd
const Story=preload("res://snow_street/eve_story.gd")
const Memory=preload("res://snow_street/eve_memory.gd")
const Days=preload("res://snow_street/winter_days.gd")
const Life=preload("res://snow_street/life_state.gd")

const DIR:="res://builds/verify/evening23/plot-glm/"
const LOG_PATH:=DIR+"snow_eve_story.log"
const FIXTURES:="user://verify/evening23/plot-glm/"

const ORDER:=["scarf","star","book","photo","midnight"]
const DEFAULTS:={"scarf":"wrist","star":"big","book":"turn","photo":"sit","midnight":"cheek"}
## 手动分支里代表原默认收尾的可点目标。
const DEFAULT_PICK:={
	"scarf/wait":"bobo",
	"star/choose":"nobi",
	"book/listen":"bibi",
	"photo/pick":"banban",
	"midnight/ready":"cheek",
}
## 无操作时的完整阶段序列（默认结局路径）。
const SEQ:={
	"scarf":"give wait wrist rest",
	"star":"offer follow nibble flip choose big chew rest",
	"book":"read lift hold cover listen turn settle",
	"photo":"invite frame turn pick rush snap after",
	"midnight":"invite first apart ready second next group finish",
}
## 各选择窗口放任超时后应到达的阶段与结局令牌。
const AFTER:={
	"scarf/wait":["wrist","wrist"],
	"star/choose":["big","big"],
	"book/listen":["turn","turn"],
	"photo/pick":["rush","sit"],
	"midnight/ready":["second","cheek"],
}
## 每个阶段开放的可点对象（只比对令牌，不比对按钮文案）。
const WINDOWS:={
	"scarf/wait":["tassel","bobo"],
	"star/follow":["bobo","biscuit"],
	"star/choose":["nobi","bobo"],
	"book/read":["ear"],
	"book/hold":["ear"],
	"book/listen":["leaf","bibi"],
	"photo/invite":["camera"],
	"photo/frame":["reflection"],
	"photo/pick":["gap","yesbi","banban"],
	"midnight/invite":["bobo"],
	"midnight/ready":["bobo","nobi","cheek"],
	"midnight/next":["banban"],
}
## 持握期间暂停推进的阶段（托耳手势家族）与其后的下一阶段。
const FROZEN:={"star/follow":"nibble","star/choose":"big","midnight/ready":"second"}
## 错误对象池：空串、未知令牌与跨窗口令牌。
const POOL:=["","ghost","ear","tassel","banban"]

var checks:=0
var failed:=0
var driven:Array=[]
var notes:=PackedStringArray()
var world_paths:Array=[]

func _initialize()->void:
	call_deferred("run")

## 裸读街区场景取导航数据，不进场景树，读完立即释放。
func load_paths()->Array:
	var packed:PackedScene=load("res://snow_street/district.scn")
	if packed==null:return []
	var app:Node=packed.instantiate()
	if app==null:return []
	var paths:Variant=app.get_meta("paths") if app.has_meta("paths") else []
	app.free()
	if paths is Array:return paths
	return []

func note(s:String)->void:
	notes.append(s)
	print(s)

func expect(ok:bool,msg:String)->void:
	checks+=1
	if ok:note("PASS "+msg)
	else:
		failed+=1
		printerr("FAIL "+msg)
		note("FAIL "+msg)

## 每个分节后把整份日志落盘，中途出错也保留已完成分节的证据。
func flush()->void:
	var f:=FileAccess.open(LOG_PATH,FileAccess.WRITE)
	if f:
		f.store_string("\n".join(notes)+"\n")
		f.close()

func section(title:String,fn:Callable)->void:
	var c0:=checks
	var f0:=failed
	note("["+title+"]")
	fn.call()
	note("[/"+title+"] 检查 "+str(checks-c0)+" 失败 "+str(failed-f0))
	flush()

## 不做任何选择，一步步走到结束，返回经历过的阶段序列（仅记录变化）。
func walk(st:Story)->String:
	var seq:=""
	var last:=""
	var guard:=8000
	while not st.finished and guard>0:
		if st.phase!=last:
			seq+=" "+st.phase
			last=st.phase
		st.step(.05)
		guard-=1
	expect(st.finished,"片段走完 "+st.scene)
	return seq.substr(1)

func to_phase(st:Story,target:String)->bool:
	var guard:=8000
	while st.phase!=target and not st.finished and guard>0:
		st.step(.05)
		guard-=1
	var ok:bool=st.phase==target
	expect(ok,"推进到 "+st.scene+"/"+target)
	return ok

## 把当前结局令牌登记为已驱动并记入五场历史。
func collect(mem:Memory,st:Story,scene:String)->void:
	driven.append(st.result)
	expect(mem.remember(scene,st.result),"记录结局 "+scene+"/"+st.result)

func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIXTURES))
	var outside:=OS.get_environment("APPDATA")
	note("=== 平安夜剧情独立回归 ===")
	note("时间 "+Time.get_datetime_string_from_system())
	note("Godot "+Engine.get_version_info().string)
	note("启动 APPDATA "+(outside if outside!="" else "<未设置>"))
	note("夹具目录 "+FIXTURES)
	note("日志输出 "+ProjectSettings.globalize_path(LOG_PATH))
	note("运行 $env:APPDATA='"+outside+"'; godot --headless --audio-driver Dummy --path game --script res://tests/snow_eve_story.gd")
	world_paths=load_paths()
	expect(world_paths.size()>0,"district.scn 导航数据")
	note("导航数据 "+str(world_paths.size())+" 条")
	var mem:=Memory.new()
	section("01 骨架与五段推进",skeleton)
	section("02 选择窗口",windows)
	section("03 托耳长按与释放",ear)
	section("04 超时",timeouts)
	section("05 错误对象",errors)
	section("06 再次进入",reentry)
	section("07 十二结局",endings.bind(mem))
	section("08 五场进度历史",history.bind(mem))
	section("09 旧无 eve 存档（days 级）",days_legacy)
	section("10 晚餐 11+16s 跨零点收尾",life_midnight)
	section("11 存档文件级",life_files.bind(mem))
	note("=== 汇总 检查 "+str(checks)+" 失败 "+str(failed)+" ===")
	note("日志 "+ProjectSettings.globalize_path(LOG_PATH))
	flush()
	quit(1 if failed>0 else 0)

func skeleton()->void:
	expect(Story.ORDER==ORDER,"五段顺序")
	for scene: String in ORDER:
		expect(Story.TIMES.has(scene),"时长表 "+scene)
		var first:String=Story.TIMES[scene].keys()[0]
		for phase: String in Story.TIMES[scene]:
			expect(Story.TIMES[scene][phase]>0.,"时长为正 "+scene+"/"+phase)
		var st:Story=Story.new()
		st.begin(scene,false,true)
		expect(st.auto_play,"自动观看模式 "+scene)
		expect(st.phase==first,"开场阶段 "+scene)
		expect(st.result=="" and not st.joined and not st.holding and st.pull==0. and st.slide==0. and st.clock==0. and not st.finished,"开场清零 "+scene)
		expect(walk(st)==SEQ[scene],"无操作推进序列 "+scene)
		expect(st.result==DEFAULTS[scene],"超时默认结局 "+scene)
		var said:=st.line()
		expect(said.size()==2 and said[0] is String and said[1] is String,"台词结构 "+scene)

func windows()->void:
	for scene: String in ORDER:
		var st:Story=Story.new()
		st.begin(scene)
		for phase: String in Story.TIMES[scene]:
			st.change(phase)
			var key:String=scene+"/"+phase
			var got:Array=[]
			for item in st.choices():got.append(item[0])
			if WINDOWS.has(key):expect(got==WINDOWS[key],"窗口目标 "+key+" → "+str(got))
			else:expect(got.is_empty(),"非窗口无选项 "+key)
	for key: String in WINDOWS:
		var p:PackedStringArray=key.split("/")
		for t: String in WINDOWS[key]:
			var st2:Story=Story.new()
			st2.begin(p[0])
			st2.change(p[1])
			expect(st2.choose(t),"窗口接受 "+key+" "+t)

func ear()->void:
	# 抬手时放开：落下保留朗读的一拍。
	var st:Story=Story.new()
	st.begin("book")
	if to_phase(st,"read") and st.choose("ear"):
		expect(st.phase=="lift","read 托耳进入 lift")
		st.keep_ear()
		expect(st.pending=="held","长按登记 held")
		st.release_ear()
		expect(st.pending=="release","抬起时放开")
		to_phase(st,"hold")
		expect(is_equal_approx(st.elapsed,Story.TIMES.book.hold-1.25),"放下保留一拍")
		expect(not st.holding,"放下后未持续托住")
	# 长按跨越 lift 进入 hold，托住期间不推进、不超时，时钟照走。
	st=Story.new()
	st.begin("book")
	to_phase(st,"read")
	st.choose("ear")
	st.keep_ear()
	to_phase(st,"hold")
	expect(st.holding,"托住进入 hold")
	var clock0:float=st.clock
	var ok:=true
	for i in 40:
		st.step(.5)
		if st.phase!="hold" or st.u()>.98:ok=false
	expect(ok,"托住期间不推进不超时")
	expect(is_equal_approx(clock0+20.,st.clock),"托住期间时钟照走")
	st.release_ear()
	expect(st.phase=="cover","松手翻到 cover")
	# hold 内点按等同于放下。
	st=Story.new()
	st.begin("book")
	to_phase(st,"read")
	st.choose("ear")
	to_phase(st,"hold")
	expect(not st.holding,"未长按默认不托住")
	expect(st.choose("ear"),"hold 窗口接受 ear")
	expect(st.phase=="cover","hold 点按翻页")
	# 未长按就释放：无效果，hold 仍按超时自然翻页。
	st=Story.new()
	st.begin("book")
	to_phase(st,"read")
	st.choose("ear")
	st.release_ear()
	expect(st.pending=="","未长按无释放标记")
	to_phase(st,"hold")
	expect(not st.holding and st.phase=="hold","未长按不托住")
	expect(to_phase(st,"cover"),"hold 超时自动翻页")
	# 非本书场景：手势完全无效。
	st=Story.new()
	st.begin("photo")
	st.keep_ear()
	st.release_ear()
	expect(st.phase=="invite" and st.pending=="" and not st.holding,"非本书场景无效")
	# 持握冻结家族：follow / choose / ready 同样等待松手。
	for key: String in FROZEN:
		var pp:PackedStringArray=key.split("/")
		var fz:Story=Story.new()
		fz.begin(pp[0])
		to_phase(fz,pp[1])
		fz.holding=true
		var ok2:=true
		for i in 30:
			fz.step(1.)
			if fz.phase!=pp[1] or fz.u()>1.:ok2=false
		expect(ok2,"持握冻结 "+key)
		fz.holding=false
		if DEFAULT_PICK.has(key):
			expect(fz.waiting_for_choice() and fz.result=="","松手后仍等待分支选择 "+key)
			expect(fz.choose(DEFAULT_PICK[key]),"松手后手动收尾 "+key)
		expect(to_phase(fz,FROZEN[key]),"解除后推进 "+key)

func timeouts()->void:
	for key: String in AFTER:
		var p:PackedStringArray=key.split("/")
		var arr:Array=AFTER[key]
		var st:Story=Story.new()
		st.begin(p[0],false,true)
		to_phase(st,p[1])
		expect(to_phase(st,arr[0]),key+" 超时推进到 "+arr[0])
		expect(st.result==arr[1],key+" 超时默认结局 "+arr[1])
		# 手动观看：分支窗口走到末尾仍保持开放，主动选择原默认目标也能收尾。
		var manual:Story=Story.new()
		manual.begin(p[0])
		to_phase(manual,p[1])
		expect(manual.waiting_for_choice(),"手动分支等待 "+key)
		var kept:=true
		for i in 24:
			manual.step(.25)
			if manual.phase!=p[1] or manual.result!="":kept=false
		expect(kept,"满窗不默认收尾 "+key)
		expect(is_equal_approx(manual.u(),1.),"满窗停在窗口末尾 "+key)
		expect(manual.choose(DEFAULT_PICK[key]),"手动默认目标可选 "+key)
		expect(manual.phase==arr[0] and manual.result==arr[1],"手动选择进入默认路径 "+key)
	# 窗口只在所属阶段开放，超时错过即关闭。
	var stc:Story=Story.new()
	stc.begin("scarf",false,true)
	to_phase(stc,"wait")
	to_phase(stc,"wrist")
	expect(not stc.choose("tassel"),"超时后窗口关闭")

func errors()->void:
	for key: String in WINDOWS:
		var p:PackedStringArray=key.split("/")
		for t: String in POOL:
			if t in WINDOWS[key]:continue
			var st:Story=Story.new()
			st.begin(p[0])
			st.change(p[1])
			expect(not st.choose(t) and st.phase==p[1] and st.result=="","拒绝错误对象 "+key+" «"+t+"»")
	for key: String in ["scarf/give","star/offer","star/nibble","book/settle","photo/after","midnight/apart","midnight/finish"]:
		var p2:PackedStringArray=key.split("/")
		var st2:Story=Story.new()
		st2.begin(p2[0])
		st2.change(p2[1])
		expect(not st2.choose("bobo") and st2.phase==p2[1],"无窗口阶段拒绝 "+key)
	var fin:Story=Story.new()
	fin.begin("scarf",false,true)
	walk(fin)
	expect(fin.choices().is_empty() and not fin.choose("tassel") and fin.result=="wrist","结束后无窗口")
	var mem:=Memory.new()
	expect(not mem.remember("ghost","shared"),"未知分场拒绝")
	expect(not mem.remember("scarf","peek"),"跨场结局拒绝")
	expect(not mem.remember("scarf",""),"空结局拒绝")
	expect(not mem.remember("","shared"),"空分场拒绝")
	expect(mem.count()==0 and mem.last("scarf")=="" and not mem.seen("scarf","shared"),"拒绝后不留痕")

func reentry()->void:
	var st:Story=Story.new()
	st.begin("midnight",false,true)
	to_phase(st,"next")
	expect(st.choose("banban"),"next 接受 banban")
	expect(st.joined,"入列标记")
	expect(walk(st)=="group finish","点名后剩余序列不变")
	expect(st.result=="cheek","点名不影响结局")
	# encore 重进：全部状态清零，推进不受影响。
	st.joined=true
	st.pull=5.
	st.slide=3.
	st.clock=99.
	st.result="run"
	st.again=true
	st.begin("midnight",true,true)
	expect(st.again and st.phase=="invite" and not st.joined and not st.holding and st.pull==0. and st.slide==0. and st.clock==0. and st.result=="" and not st.finished,"encore 重进清零")
	expect(walk(st)==SEQ.midnight,"encore 推进一致")
	st.begin("midnight")
	expect(not st.again,"默认重进非 encore")
	# 中途重进：进行中的段落整体作废。
	st=Story.new()
	st.begin("star")
	to_phase(st,"choose")
	st.begin("star",true)
	expect(st.phase=="offer" and st.result=="" and not st.finished,"中途重进复位")

func endings(mem:Memory)->void:
	driven.clear()
	var st:Story
	# 1 wrist（scarf 全程超时）
	st=Story.new()
	st.begin("scarf",false,true)
	expect(walk(st)==SEQ.scarf,"wrist 序列")
	expect(st.result=="wrist","结局 wrist")
	collect(mem,st,"scarf")
	# 2 shared（wait 点 tassel）
	st=Story.new()
	st.begin("scarf")
	to_phase(st,"wait")
	expect(st.choose("tassel"),"wait 接受 tassel")
	expect(walk(st)=="unwrap tuck rest","shared 序列")
	expect(st.result=="shared","结局 shared")
	collect(mem,st,"scarf")
	# 3 big（choose 点 nobi）
	st=Story.new()
	st.begin("star")
	to_phase(st,"choose")
	expect(st.choose("nobi"),"choose 接受 nobi")
	expect(walk(st)=="big chew rest","big 序列")
	expect(st.result=="big","结局 big")
	collect(mem,st,"star")
	# 4 push（follow 点 biscuit，choose 点 bobo）
	st=Story.new()
	st.begin("star")
	to_phase(st,"follow")
	expect(st.choose("biscuit"),"follow 接受 biscuit")
	to_phase(st,"choose")
	expect(st.choose("bobo"),"choose 接受 bobo")
	expect(walk(st)=="push chew rest","push 序列")
	expect(st.result=="push","结局 push")
	collect(mem,st,"star")
	# 5 turn（book 全程超时）
	st=Story.new()
	st.begin("book",false,true)
	expect(walk(st)==SEQ.book,"turn 序列")
	expect(st.result=="turn","结局 turn")
	collect(mem,st,"book")
	# 6 peek（长按托耳越过 hold，listen 点 leaf）
	st=Story.new()
	st.begin("book")
	to_phase(st,"read")
	expect(st.choose("ear"),"read 接受 ear")
	st.keep_ear()
	to_phase(st,"hold")
	expect(st.holding,"peek 路径托住")
	st.release_ear()
	to_phase(st,"listen")
	expect(st.choose("leaf"),"listen 接受 leaf")
	expect(walk(st)=="peek settle","peek 序列")
	expect(st.result=="peek","结局 peek")
	collect(mem,st,"book")
	# 7 sit（photo 全程超时）
	st=Story.new()
	st.begin("photo",false,true)
	expect(walk(st)==SEQ.photo,"sit 序列")
	expect(st.result=="sit","结局 sit")
	collect(mem,st,"photo")
	# 8 center（camera → reflection → gap）
	st=Story.new()
	st.begin("photo")
	to_phase(st,"invite")
	expect(st.choose("camera"),"invite 接受 camera")
	to_phase(st,"frame")
	expect(st.choose("reflection"),"frame 接受 reflection")
	to_phase(st,"pick")
	expect(st.choose("gap"),"pick 接受 gap")
	expect(walk(st)=="rush snap after","center 序列")
	expect(st.result=="center","结局 center")
	collect(mem,st,"photo")
	# 9 catch（camera → reflection → yesbi）
	st=Story.new()
	st.begin("photo")
	to_phase(st,"invite")
	st.choose("camera")
	to_phase(st,"frame")
	st.choose("reflection")
	to_phase(st,"pick")
	expect(st.choose("yesbi"),"pick 接受 yesbi")
	expect(st.result=="catch","结局 catch")
	collect(mem,st,"photo")
	walk(st)
	# 10 cheek（midnight 全程超时）
	st=Story.new()
	st.begin("midnight",false,true)
	expect(walk(st)==SEQ.midnight,"cheek 序列")
	expect(st.result=="cheek","结局 cheek")
	collect(mem,st,"midnight")
	# 11 hug（ready 点 bobo）
	st=Story.new()
	st.begin("midnight")
	to_phase(st,"ready")
	expect(st.choose("bobo"),"ready 接受 bobo")
	expect(st.result=="hug","结局 hug")
	expect(st.pull==0.,"轻抱拉距归零")
	collect(mem,st,"midnight")
	walk(st)
	# 12 run（ready 点 nobi，默认拉距 0.72）
	st=Story.new()
	st.begin("midnight")
	to_phase(st,"ready")
	expect(st.choose("nobi"),"ready 接受 nobi")
	expect(st.result=="run","结局 run")
	expect(is_equal_approx(st.pull,.72),"默认拉距 0.72")
	collect(mem,st,"midnight")
	walk(st)
	# 已有拉距不被覆盖。
	st=Story.new()
	st.begin("midnight")
	to_phase(st,"ready")
	st.pull=.5
	expect(st.choose("nobi") and st.result=="run","拉距保留路径 run")
	expect(is_equal_approx(st.pull,.5),"已有拉距保留")
	walk(st)
	# 12 个结局齐全，与五场历史表一致。
	expect(driven.size()==12,"12 个结局齐全 "+str(driven))
	var union:Array=[]
	for scene: String in Memory.OPTIONS:
		for r: String in Memory.OPTIONS[scene]:
			union.append(r)
			expect(r in driven,"已驱动 "+scene+"/"+r)
	expect(union.size()==12,"OPTIONS 共 12 项")

func history(mem:Memory)->void:
	expect(mem.count()==5,"五场都有最近结局")
	var sizes:={"scarf":2,"book":2,"star":2,"photo":3,"midnight":3}
	var snap:=mem.save()
	for scene: String in sizes:
		expect(snap["seen"][scene].size()==sizes[scene],"历史去重 "+scene)
		for r: String in Memory.OPTIONS[scene]:expect(mem.seen(scene,r),"已见 "+scene+"/"+r)
		expect(not mem.seen(scene,"ghost"),"未见拒绝 "+scene)
	# 重复记录不增史。
	expect(mem.remember("scarf","shared"),"重复记录仍接受")
	expect(mem.save()["seen"]["scarf"].size()==2,"重复记录不入史")
	# 最近结局交错更新。
	expect(mem.remember("scarf","wrist") and mem.last("scarf")=="wrist","最近结局更新")
	expect(mem.remember("scarf","shared") and mem.last("scarf")=="shared","最近结局还原")
	# 存档往返。
	var fresh:=Memory.new()
	expect(fresh.restore(snap),"历史往返")
	expect(fresh.count()==5,"往返场数")
	var back:=fresh.save()
	for scene: String in Memory.OPTIONS:
		expect(back["last"][scene]==snap["last"][scene],"往返最近 "+scene)
		expect(back["seen"][scene].size()==snap["seen"][scene].size(),"往返历史数 "+scene)
		for r: String in Memory.OPTIONS[scene]:expect(back["seen"][scene].has(r),"往返成员 "+scene+"/"+r)
	# 损坏历史：类型、缺键、数量不齐、未知分场、空历史数组、非法与重复成员、最近结局不一致。
	var corrupts:=[
		{}, {"last":{}}, {"last":{},"seen":{},"x":0},
		{"last":5,"seen":{}}, {"last":{},"seen":5},
		{"last":{"scarf":"shared"},"seen":{}},
		{"last":{},"seen":{"scarf":["shared"]}},
		{"last":{"scarf":"shared"},"seen":{"scarf":[]}},
		{"last":{"scarf":"shared"},"seen":{"scarf":"shared"}},
		{"last":{"scarf":"shared"},"seen":{"scarf":[1]}},
		{"last":{"scarf":"shared"},"seen":{"scarf":["nope"]}},
		{"last":{"scarf":"shared"},"seen":{"scarf":["shared","shared"]}},
		{"last":{"scarf":5},"seen":{"scarf":["shared"]}},
		{"last":{"scarf":"big"},"seen":{"scarf":["shared"]}},
		{"last":{"scarf":"wrist"},"seen":{"scarf":["shared"]}},
		{"last":{"ghost":"shared"},"seen":{"ghost":["shared"]}},
		{"last":{"scarf":"shared"},"seen":{42:["shared"]}},
		null, [], "x", 5,
	]
	for c in corrupts:
		var probe:=Memory.new()
		probe.remember("star","push")
		var before:=probe.save()
		var tag:=str(c)
		if tag.length()>60:tag=tag.substr(0,60)
		expect(not probe.restore(c),"拒绝损坏历史 "+tag)
		expect(str(probe.save())==str(before),"损坏不入状态 "+tag)
	# 空历史是合法空态；最小合法单场可恢复。
	var empty:=Memory.new()
	expect(empty.restore({"last":{},"seen":{}}),"空历史可恢复")
	expect(empty.count()==0,"空历史为空")
	var mini:=Memory.new()
	expect(mini.restore({"last":{"scarf":"shared"},"seen":{"scarf":["shared"]}}),"最小历史可恢复")
	expect(mini.last("scarf")=="shared","最小历史生效")

func days_legacy()->void:
	var base:Dictionary=Days.new().save()
	expect(base.has("eve"),"现版 days 存档含 eve")
	base.erase("eve")
	var old:=Days.new()
	expect(old.restore(base),"旧档无 eve 可读")
	expect(old.eve.count()==0 and old.eve.last("scarf")=="" and not old.eve.seen("scarf","shared"),"旧档 eve 为空")
	var again:Dictionary=old.save()
	expect(again.has("eve") and again["eve"]["last"].is_empty() and again["eve"]["seen"].is_empty(),"旧档再存 eve 为空")
	var mem:=Memory.new()
	mem.remember("photo","catch")
	var payload:Dictionary=Days.new().save()
	payload["eve"]=mem.save()
	var loaded:=Days.new()
	expect(loaded.restore(payload),"days 携带合法 eve 可读")
	expect(loaded.eve.last("photo")=="catch" and loaded.eve.seen("photo","catch"),"days eve 生效")
	var bad:Dictionary=Days.new().save()
	bad["eve"]={"last":{"star":"big"},"seen":{"star":["big","big"]}}
	expect(not Days.new().restore(bad),"days 拒绝损坏 eve")
	# treats/stamps/tracking/guest/visiting 缺失时由 restore 回填默认值，属兼容行为；其余字段缺失必须拒绝。
	var filled:Dictionary=Days.new().save()
	filled.erase("stamps")
	var filler:=Days.new()
	expect(filler.restore(filled),"days 回填缺省 stamps")
	expect(filler.stamps==0,"回填 stamps 为 0")
	var missing:Dictionary=Days.new().save()
	missing.erase("wishes")
	expect(not Days.new().restore(missing),"days 拒绝缺字段旧档")

## 晚餐收尾 11 s 触发跨零点段 16 s；3.5 s 与 0 s 两个临界只记账一次；
## 人不在客厅不触发；结束段内排队立即退避且不记账；再来一整夜同结果不重复入史。
func life_midnight()->void:
	note("LIFE 构造前标记")
	var st:Life=Life.new(world_paths)
	expect(st.people.size()==5,"LifeState 构造")
	var closer:Variant=st.days.night.closer
	var expected:String="hug" if closer else "cheek"
	note("night.closer="+str(closer)+" 期望结局 "+expected)
	for i in 5:st.people[i].zone=1
	var wave0:int=st.days.wave
	# 第一段：晚餐收尾 11 s。
	st.story=11.
	var guard:=0
	note("LIFE 第一段循环前标记")
	while not st.days.night.ending and guard<900:
		st.update(.12,Vector2.ZERO,true)
		guard+=1
	expect(st.days.night.ending,"11 s 收尾触发跨零点段")
	expect(is_equal_approx(st.story,16.),"跨零点段 16 s")
	expect(not st.midnight_settled,"跨零点段先不记账")
	expect(st.days.eve.count()==0,"跨零点段开始无记录")
	# 第二段：3.5 s 与 0 s 两个临界只记一次。
	guard=0
	var settled_story:=-1.
	note("LIFE 第二段循环前标记")
	while st.days.night.ending and st.story>0. and guard<900:
		st.update(.12,Vector2.ZERO,true)
		if st.midnight_settled and settled_story<0.:settled_story=st.story
		guard+=1
	expect(st.midnight_settled,"临界记账一次")
	expect(settled_story>0. and settled_story<=3.5,"3.5 s 临界记账")
	expect(st.days.eve.count()==1,"零点只记一场")
	expect(st.days.eve.last("midnight")==expected,"近退避结果 "+st.days.eve.last("midnight"))
	expect(st.days.wave==wave0+1,"记账恰好一次")
	expect(not st.days.night.ending and is_equal_approx(st.story,0.),"跨零点段收束")
	expect(st.days.eve.save()["seen"]["midnight"].size()==1,"零点历史无重复")
	# 人不在客厅：跨零点段不触发、不记账。
	for i in 5:st.people[i].zone=0
	st.story=11.
	guard=0
	while st.story>0. and guard<900:
		st.update(.12,Vector2.ZERO,true)
		guard+=1
	expect(not st.days.night.ending,"人不在客厅不触发")
	expect(st.days.eve.count()==1 and st.days.wave==wave0+1,"缺席不记账")
	# 近退避：跨零点段内排队立即退出且不记账。
	for i in 5:st.people[i].zone=1
	st.story=11.
	guard=0
	while not st.days.night.ending and guard<900:
		st.update(.12,Vector2.ZERO,true)
		guard+=1
	expect(st.days.night.ending and not st.midnight_settled,"退避前未记账")
	st.queue(0,1,st.people[0].p,"退避探针")
	expect(is_equal_approx(st.story,0.) and not st.days.night.ending,"排队立即退避")
	guard=0
	while guard<60:
		st.update(.12,Vector2.ZERO,true)
		guard+=1
	expect(st.days.eve.count()==1 and st.days.wave==wave0+1 and not st.midnight_settled,"退避后不记账")
	st.people[0].tasks.clear()
	# 再来一整夜：同结果仍只记一场、历史不重复。
	st.story=11.
	guard=0
	while guard<2000:
		st.update(.12,Vector2.ZERO,true)
		if not st.days.night.ending and is_equal_approx(st.story,0.):break
		guard+=1
	expect(st.days.eve.count()==1,"两夜仍只一场")
	expect(st.days.eve.save()["seen"]["midnight"].size()==1,"两夜历史无重复")
	expect(st.days.eve.last("midnight")==expected,"两夜最近结局一致")
	expect(st.days.wave==wave0+2,"两夜各记账一次")

## 文件级存档用真实街区导航：v1（无 days/eve 的旧格式）可读且 eve 为空；
## v2 往返；v2 携带 12 结局历史；损坏 eve 拒绝读档。夹具全部在 user:// 测试子目录。
func life_files(mem:Memory)->void:
	var probe:Life=Life.new(world_paths)
	expect(probe.nav.allows(0,probe.people[0].p),"真实导航接受默认落点")
	expect(probe.days.has_look(probe.people[0].look),"默认装束合法")
	var src:Life=Life.new(world_paths)
	expect(src.save_at(FIXTURES+"life-v2.cfg"),"v2 存档写盘")
	var cfg:=ConfigFile.new()
	expect(cfg.load(ProjectSettings.globalize_path(FIXTURES+"life-v2.cfg"))==OK,"v2 存档读回")
	# v1 旧格式没有 days，余额只记在同一份样本的旧背包里。
	cfg.set_value("life","version",1)
	cfg.erase_section_key("life","days")
	var legacy_bag:Dictionary=cfg.get_value("life","bag")
	legacy_bag.version=1
	cfg.set_value("life","bag",legacy_bag)
	expect(cfg.save(ProjectSettings.globalize_path(FIXTURES+"life-v1-no-eve.cfg"))==OK,"v1 旧档写盘")
	# v2 携带 12 结局历史。
	var cfg2:=ConfigFile.new()
	cfg2.load(ProjectSettings.globalize_path(FIXTURES+"life-v2.cfg"))
	var days:Dictionary=cfg2.get_value("life","days")
	days["eve"]=mem.save()
	cfg2.set_value("life","days",days)
	expect(cfg2.save(ProjectSettings.globalize_path(FIXTURES+"life-v2-with-eve.cfg"))==OK,"v2+eve 写盘")
	# 损坏 eve：历史数组带重复成员。
	var cfg3:=ConfigFile.new()
	cfg3.load(ProjectSettings.globalize_path(FIXTURES+"life-v2-with-eve.cfg"))
	var bad:Dictionary=cfg3.get_value("life","days")
	bad["eve"]={"last":{"photo":"sit"},"seen":{"photo":["sit","sit"]}}
	cfg3.set_value("life","days",bad)
	expect(cfg3.save(ProjectSettings.globalize_path(FIXTURES+"life-v2-corrupt-eve.cfg"))==OK,"损坏档写盘")
	var r1:Life=Life.new(world_paths)
	expect(r1.read_at(FIXTURES+"life-v1-no-eve.cfg"),"v1 无 eve 旧档可读")
	expect(r1.days.eve.count()==0 and r1.days.eve.last("scarf")=="","v1 eve 为空")
	expect(is_equal_approx(r1.minutes,1080.) and r1.date==24,"v1 基础字段还原")
	var r2:Life=Life.new(world_paths)
	expect(r2.read_at(FIXTURES+"life-v2.cfg"),"v2 空 eve 往返")
	var r3:Life=Life.new(world_paths)
	expect(r3.read_at(FIXTURES+"life-v2-with-eve.cfg"),"v2+eve 可读")
	expect(r3.days.eve.count()==5,"v2+eve 场数")
	expect(r3.days.eve.seen("photo","catch"),"v2+eve 成员")
	expect(r3.days.eve.last("midnight") in Memory.OPTIONS["midnight"],"v2+eve 最近结局")
	var r4:Life=Life.new(world_paths)
	expect(not r4.read_at(FIXTURES+"life-v2-corrupt-eve.cfg"),"损坏 eve 拒绝读档")
