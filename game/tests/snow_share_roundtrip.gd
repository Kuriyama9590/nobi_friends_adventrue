extends SceneTree
## 仅供 tools/test_playtest_roundtrip.py。进程间只用临时的回环端口和合成数据。
const Stats=preload("res://snow_street/playtest.gd")
var port:=0
var stats:=Stats.new()
var failures:=0
var checks:=0

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	var here:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if not OS.has_feature("editor") or not "/builds/verify/evening23/roundtrip-" in here or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless" or args.size()!=2 or args[0]!="--port" or not args[1].is_valid_int() or Stats.SERVICE!="":
		quit(2)
		return
	port=int(args[1])
	if port<=0 or port>65535:
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:return
	failures+=1
	print("FAIL ",msg)

func settle()->void:
	var deadline:=Time.get_ticks_msec()+8000
	while stats.pending>=0 and Time.get_ticks_msec()<deadline:await process_frame
	check(stats.pending==-1,"HTTP 请求应在限定时间内结束")

func run()->void:
	stats.setup(root)
	check(stats.configure("灯下玩家88",true)==OK,"离线选择")
	stats.tick(80.,true)
	check(stats.request==null and stats.summary.is_empty(),"离线不累计")
	stats.setup(root,port)
	check(stats.ask and not stats.allowed,"换接收端重新选择")
	stats.configure("灯下玩家88",false)
	stats.reach(41)
	stats.wear(10,1,true)
	stats.play("抓娃娃")
	stats.send_now()
	stats.tick(77.,true)
	check(stats.request==null and stats.summary.is_empty(),"拒绝后无请求")
	check(stats.configure("灯下玩家88",true)==OK,"同意")
	var first:String=stats.summary.client
	stats.choose("clothes",true)
	stats.choose("sew",false)
	stats.choose("place",true)
	stats.reach(19)
	stats.wear(9,1)
	stats.wear(10,1,true)
	stats.play("练习鼓")
	stats.send_now()
	await settle()
	check(stats.failed and stats.retry>0.,"接收端首次 503 后退避")
	stats.send_now()
	check(stats.pending==-1,"退避期间不重传")
	stats.tick(60.5,false)
	await settle()
	check(stats.sent==1 and not stats.failed,"重传累计数，序号不变")
	for i in 60:stats.tick(1.,true)
	await settle()
	check(stats.summary.minutes==1 and stats.sent==2,"累计一分钟触发一次提交")
	stats.tick(80.,false)
	check(stats.pending==-1 and stats.sent==2,"暂停及无变化不重复发送")
	stats.reach(40)
	stats.send_now()
	await settle()
	check(stats.failed and stats.sent==2,"重定向不跟随")
	stats.tick(61.,false)
	await settle()
	check(stats.sent==3 and not stats.failed,"沿用原端点重试")
	check(stats.configure("灯下玩家88",false)==OK,"撤回")
	stats.reach(41)
	stats.send_now()
	stats.tick(120.,true)
	check(stats.request==null and not FileAccess.file_exists(Stats.METRICS),"撤回停止和清理")
	stats.setup(root,port)
	check(not stats.enabled() and not stats.ask,"重启保持撤回")
	check(stats.configure("灯下玩家88",true)==OK and stats.summary.client!=first,"重新授权换统计编号")
	stats.play("厨房木勺")
	stats.wear(10,3)
	stats.send_now()
	await settle()
	check(stats.sent==1,"新授权从序号一开始")
	stats.configure("灯下玩家88",false)
	await process_frame
	print("PLAYTEST_HTTP %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
