extends SceneTree
## 玩测分享本地同意与撤销的数据边界回归：主测 game/snow_street/playtest.gd，附 welcome.gd 正式入口及名片依赖检查。
## 门禁：仅当 --headless --audio-driver Dummy 且 user:// 路径含 game/builds/verify/evening23/ 时才允许写文件；
## 合成数据只落在隔离 APPDATA 的 user://winter_player.cfg 与 user://winter_playtest.cfg，不触碰真实用户目录。
## 全程不调用 send_now()/tick()、不创建 HTTPRequest、不监听端口、不发任何网络请求；回环端口只用于拼地址字符串。
## 运行（Windows 后台静音，APPDATA 与日志隔离在 game/builds/verify/evening23/snow-shareqa24/）：
##   $work="$PWD\game\builds\verify\evening23\snow-shareqa24"
##   New-Item -ItemType Directory -Force "$work\appdata","$work\logs" | Out-Null
##   $env:APPDATA="$work\appdata"
##   godot --headless --audio-driver Dummy --path game --script res://tests/snow_share_choice.gd *> "$work\logs\snow_share_choice.log"

const PT:=preload("res://snow_street/playtest.gd")
const WELCOME:=preload("res://snow_street/welcome.gd")
const CARD:="res://snow_street/player_card.gd"
const PLAYER:="user://winter_player.cfg"
const METRICS:="user://winter_playtest.cfg"
const PORT_A:=47631
const PORT_B:=47632
const URL_A:="http://127.0.0.1:%d/v1/playtest"%PORT_A
const URL_B:="http://127.0.0.1:%d/v1/playtest"%PORT_B
const KEYS:=["bought","build","choices","client","consent","minutes","opens","plays","schema","seq","step","tried"]

var checks:=0
var failed:=0
var host:Node


func _initialize()->void:
	var display:=DisplayServer.get_name()
	var audio:=AudioServer.get_driver_name()
	var dir:=OS.get_user_data_dir()
	print("环境: godot=",Engine.get_version_info().string," display=",display," audio=",audio," editor=",OS.has_feature("editor")," user://=",dir," args=",OS.get_cmdline_args())
	if not gate_allows(dir,display,audio):
		print("GATE-REFUSED: 不满足 --headless --audio-driver Dummy + game/builds/verify/evening23/ 隔离条件，拒绝写入并退出")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))
	host=Node.new()
	print("── 门禁自检")
	_check_gate_self()
	print("── 玩家 ID 有效性")
	_check_id_rules()
	print("── 默认关")
	_check_default_off()
	print("── 空地址不累计")
	_check_empty_endpoint()
	print("── 同意、累计、保存与重启")
	_check_consent_cycle()
	print("── 改 ID 与选择轮换")
	_check_rotation()
	print("── 撤销后不再保存")
	_check_revoke()
	print("── 接收地址变化重新选择")
	_check_receiver_change()
	print("── 载荷严格字段与边界")
	_check_payload()
	print("── 计数校验边界")
	_check_sane_bounds()
	print("── 保存重启与损坏偏好兼容")
	_check_corrupt_prefs()
	print("── 写盘故障注入")
	_check_write_fault()
	print("── welcome.gd 正式入口")
	_check_welcome_guards()
	print("── 全程无网络")
	check(host.get_child_count()==0,"全程没有创建任何 HTTPRequest 子节点")
	check(PT.SERVICE=="","正式 SERVICE 常量仍为空")
	check(PT.PATH=="/v1/playtest","接收路径未变")
	check(PT.VERSION==1 and PT.BUILD=="winter1","版本与构建标记未变")
	wipe()
	for note in [
		"send_now/tick/HTTPRequest 全链路（20 秒自动发送、60 秒退避、16KiB 超限静默放弃、204 判定）——本单禁止触发网络，未测",
		"minutes 每满 60 秒累计走 tick——同上未测；字段边界与持久化已测",
		"welcome.gd 卡片交互全流程（present/骰子/提交/取消/输入框、时光页重建、reach 触发）——由 snow_player_start.gd 联调",
		"真实磁盘故障（只读盘、磁盘满）——以目录占位注入故障替代",
		"正式 HTTPS SERVICE 与真实接收端联调——SERVICE 常量为空，接收联调由主会话安排",
		"client 随机数分布与碰撞概率——仅断言格式、保留与轮换差异",
	]:
		print("UNTESTED ",note)
	print("Snow share choice: ",checks," checks, ",failed," failed")
	host.free()
	quit(1 if failed else 0)


static func gate_allows(user_dir:String,display:String,audio:String)->bool:
	## Godot 4 会从 OS.get_cmdline_args() 移除引擎自用参数，--headless 与 --audio-driver Dummy
	## 分别以 DisplayServer 名称和 AudioServer 驱动名作为等效证据（与仓库其他门禁一致）。
	var norm:=user_dir.replace("\\","/").to_lower()
	return display=="headless" and audio=="Dummy" and norm.contains("game/builds/verify/evening23/")


func check(ok:bool,what:String,detail:="")->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",what,"" if detail=="" else "  实际: "+detail)


func wipe()->void:
	for path in [PLAYER,METRICS,PLAYER+".new",METRICS+".new"]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func mk(port:=0)->PT:
	var p:=PT.new()
	p.setup(host,port)
	return p


func fresh(port:=0)->PT:
	wipe()
	return mk(port)


func has_metrics()->bool:
	return FileAccess.file_exists(METRICS)


func path_exists(path:String)->bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


func player_cfg()->ConfigFile:
	var f:=ConfigFile.new()
	f.load(PLAYER)
	return f


func write_raw(path:String,text:String)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()


func craft_metrics(receiver:String,counters:Dictionary)->Error:
	var f:=ConfigFile.new()
	var pref:=ConfigFile.new()
	if pref.load(PLAYER)==OK:f.set_value("share","grant",pref.get_value("player","grant",""))
	f.set_value("share","receiver",receiver)
	f.set_value("share","counters",counters)
	return f.save(METRICS)


func hex_ok(value:String)->bool:
	if value.length()!=32:return false
	for c in value:
		if c not in "0123456789abcdef":return false
	return true


func _check_gate_self()->void:
	var sandbox:="E:\\projects\\nobi_friends_adventrue\\game\\builds\\verify\\evening23\\snow-shareqa24\\appdata\\Godot\\app_userdata\\诺比小兔和朋友们的冒险"
	var real:="C:\\Users\\23817\\AppData\\Roaming\\Godot\\app_userdata\\诺比小兔和朋友们的冒险"
	check(gate_allows(sandbox,"headless","Dummy"),"门禁放行 evening23 隔离目录")
	check(not gate_allows(real,"headless","Dummy"),"门禁拒绝真实 AppData 用户目录")
	check(not gate_allows(sandbox.replace("evening23","evening24"),"headless","Dummy"),"门禁拒绝 evening23 以外的目录")
	check(not gate_allows(sandbox,"windows","Dummy"),"门禁拒绝非 headless 显示服务")
	check(not gate_allows(sandbox,"headless","Pulse"),"门禁拒绝非 Dummy 音频驱动")


func _check_id_rules()->void:
	var good:=["ab","a1","a".repeat(16),"中".repeat(16),"a-b_c9","诺比","_x","-9","12","君在冬",String.chr(0x3400)+String.chr(0x9fff)]
	var bad:=["","a","a".repeat(17),"-","_","-_-_","a b","　","a.b","a,b","a:b","a/b","a\\b","a*","a@","😊","かな",String.chr(0x3042),String.chr(0x33ff),String.chr(0xa000),"ＡＢ","ß","³","한국",String.chr(0x3400),String.chr(0x9fff)]
	for name in good:
		check(PT.valid_name(name),"ID 应合法: "+name)
	for name in bad:
		check(not PT.valid_name(name),"ID 应拒绝: "+name)
	for i in 60:
		var s:=PT.suggested()
		check(PT.valid_name(s) and s.length()<=16,"建议 ID 应合法: "+s)
	check(PT.local_test(65535)=="http://127.0.0.1:65535/v1/playtest","回环端口 65535 生成地址")
	for port in [0,-5,65536,70000]:
		check(PT.local_test(port)=="","回环端口 %d 不生成地址"%port)
	check(PT.GAMES==["抓娃娃","气垫球","双鼓舞台","厨房木勺"],"四类玩法名单未变")
	var p:=fresh(PORT_A)
	check(p.endpoint==URL_A,"回环端口注入隔离测试地址")
	var err:Error=p.configure("x",true)
	check(err==ERR_INVALID_PARAMETER,"非法 ID 被拒绝")
	check(not path_exists(PLAYER) and not has_metrics(),"非法 ID 不写任何文件")
	check(p.local_id=="" and p.ask and not p.allowed,"非法 ID 不改变状态")
	check(p.request==null,"拒绝路径不创建网络请求")


func _check_default_off()->void:
	var p:=fresh()
	check(p.endpoint=="" and p.local_id=="" and p.ask and not p.allowed and not p.enabled(),"全新目录默认全关")
	p.reach(3)
	p.choose("clothes",true)
	p.play("抓娃娃")
	p.wear(1,2)
	p.wear(1,2,true)
	check(p.summary.is_empty() and not has_metrics() and not path_exists(PLAYER),"默认关时动作不累计、不落盘")
	check(not p.keep(),"默认关时不保存")
	check(p.request==null,"默认关时无网络请求对象")
	check(PT.valid_name(PT.suggested()),"全新目录仍能给出建议 ID")


func _check_empty_endpoint()->void:
	var p:=fresh()
	check(p.endpoint=="","端口不注入时地址为空")
	check(p.configure("nobi_01",true)==OK,"空地址下同意仍被保存")
	check(p.local_id=="nobi_01" and p.allowed and not p.ask,"空地址下同意仍被记录")
	check(not p.enabled(),"SERVICE 为空时永远不启用")
	check(not has_metrics(),"空地址不建统计文件")
	p.reach(2)
	p.choose("sew",false)
	p.play("气垫球")
	p.wear(2,3)
	p.wear(2,3,true)
	check(p.summary.is_empty(),"空地址不累计任何计数")
	check(not p.keep(),"空地址不保存")
	var q:=mk()
	check(q.local_id=="nobi_01" and not q.ask and q.allowed and not q.enabled(),"重启后同意仍在但统计保持关闭")
	check(not has_metrics(),"重启后仍未产生统计文件")
	var f:=player_cfg()
	check(f.get_value("player","share",null)==true and f.get_value("player","receiver","§")=="","空地址同意写入 receiver 空串")


func _check_consent_cycle()->void:
	var p:=fresh(PORT_A)
	check(p.ask and not p.enabled(),"注入地址后首启仍需询问")
	check(p.configure("nobi_01",true)==OK,"同意并保存成功")
	check(p.enabled() and p.allowed and not p.ask,"同意后统计启用")
	var s:=p.summary
	check(s.schema==1 and s.build=="winter1" and s.consent==true and s.seq==0 and s.opens==1 and s.step==0,"新会话计数初始值")
	check(s.choices==[0,0,0,0,0,0] and s.plays==[0,0,0,0] and s.tried.is_empty() and s.bought.is_empty(),"新会话明细为空")
	check(hex_ok(s.client),"客户端编号为 32 位小写十六进制")
	check(p.request==null,"同意不创建网络请求")
	for g in PT.GAMES:
		p.play(g)
	check(s.plays==[1,1,1,1],"四类玩法各计一次")
	p.play("碰碰车")
	p.play("")
	check(s.plays==[1,1,1,1],"名单外玩法不计")
	p.choose("clothes",false)
	p.choose("clothes",true)
	p.choose("sew",false)
	p.choose("sew",true)
	p.choose("place",false)
	p.choose("place",true)
	check(s.choices==[1,1,1,1,1,1],"服装/缝纫/摆放×两个选项各计一次")
	p.choose("hat",true)
	p.choose("clothes_",false)
	check(s.choices==[1,1,1,1,1,1],"未知选择码不计")
	p.wear(0,0)
	p.wear(412,4,true)
	check(s.tried.keys()==["0:0"] and s.bought.keys()==["412:4"],"尝试与获得分开统计")
	p.wear(413,0)
	p.wear(0,5)
	p.wear(-1,0)
	p.wear(0,-1)
	p.wear(413,5,true)
	check(s.tried.size()==1 and s.bought.size()==1,"编号 413、人物 5 与负数不计")
	for who in 5:
		p.wear(9,who)
	check(s.tried.size()==6,"五个人物的尝试分别计数")
	p.reach(1)
	p.reach(41)
	check(s.step==41,"进度记到 41")
	p.reach(42)
	p.reach(40)
	p.reach(0)
	p.reach(-3)
	check(s.step==41,"进度不回退、不超 41")
	check(p.keep(),"首次保存成功")
	check(s.seq==1,"保存后序号 1")
	check(has_metrics(),"统计文件已写")
	var m:=ConfigFile.new()
	m.load(METRICS)
	check(m.get_value("share","receiver","")==URL_A,"统计文件绑定接收地址")
	check(m.get_value("share","counters",{}).size()==12,"统计文件存 12 字段计数")
	var raw:=FileAccess.get_file_as_string(METRICS)
	check(not raw.contains("nobi_01"),"统计文件不含玩家输入 ID")
	check(player_cfg().get_value("player","id","")=="nobi_01","玩家 ID 只存在本地偏好里")
	var f:=player_cfg()
	check(f.get_value("player","notice",0)==1 and f.get_value("player","share",null)==true and f.get_value("player","receiver","")==URL_A,"偏好四项完整")
	check(not path_exists(PLAYER+".new") and not path_exists(METRICS+".new"),"原子写入不留临时文件")
	check(p.keep(),"无改动再保存仍成功")
	check(s.seq==1,"无改动不涨序号")
	var q:=mk(PORT_A)
	check(q.local_id=="nobi_01" and not q.ask and q.enabled(),"重启后恢复启用")
	var t:=q.summary
	check(t.client==s.client,"重启沿用同一客户端编号")
	check(t.opens==2 and t.seq==1,"重启开幕数加一、序号保留")
	check(t.plays==[1,1,1,1] and t.choices==[1,1,1,1,1,1] and t.step==41 and t.tried.has("0:0") and t.bought.has("412:4"),"重启恢复全部计数")
	q.play("气垫球")
	check(q.keep(),"重启后可继续保存")
	check(t.seq==2 and t.plays==[1,2,1,1],"重启后继续累计并保存")
	check(q.request==null,"重启路径仍无网络请求")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(METRICS))
	var r:=mk(PORT_A)
	check(r.summary.opens==1 and r.summary.seq==0 and r.summary.tried.is_empty(),"统计文件丢失时按新会话重开")


func _check_rotation()->void:
	var p:=fresh(PORT_A)
	p.configure("nobi_01",true)
	var c1:String=p.summary.client
	p.wear(1,1)
	p.keep()
	check(p.summary.seq==1,"轮换前已保存")
	check(p.configure("bobo_02",true)==OK,"改 ID 成功")
	check(p.local_id=="bobo_02","ID 已更新")
	check(p.summary.client!=c1,"改 ID 轮换客户端编号")
	check(p.summary.seq==0 and p.summary.opens==1 and p.summary.tried.is_empty() and p.summary.step==0,"改 ID 清空计数重开")
	check(player_cfg().get_value("player","id","")=="bobo_02","偏好写入新 ID")
	p.keep()
	var c2:String=p.summary.client
	var seq1:int=p.summary.seq
	p.configure("bobo_02",true)
	check(p.summary.client==c2 and p.summary.opens==1 and p.summary.seq==seq1,"同 ID 同选择不重开")
	p.configure("bobo_02",false)
	check(p.summary.is_empty() and not has_metrics(),"撤销清空统计")
	p.configure("bobo_02",true)
	var c3:String=p.summary.client
	check(c3!=c2 and c3!=c1,"撤销再同意也轮换编号")
	p.configure("bobo_02",false)
	p.configure("yesbi_03",false)
	check(player_cfg().get_value("player","id","")=="yesbi_03" and not p.enabled(),"拒绝状态下改 ID 只更新偏好")
	var p2:=fresh(PORT_A)
	p2.configure("nobi_01",true)
	p2.keep()
	check(p2.configure("x",true)==ERR_INVALID_PARAMETER,"同意状态下非法 ID 仍被拒")
	check(p2.enabled() and has_metrics() and p2.local_id=="nobi_01","非法 ID 不撤销已有同意")
	p2.summary.seq=2147483647
	p2.modified=true
	check(not p2.keep(),"序号到上限拒绝保存")
	check(p2.summary.seq==2147483647,"上限序号不回退不增长")
	p2.summary.seq=2147483646
	p2.modified=true
	check(p2.keep() and p2.summary.seq==2147483647,"上限前一次可保存")
	var p3:=fresh(PORT_A)
	p3.configure("nobi_01",true)
	p3.summary.plays[0]=999999
	p3.play("抓娃娃")
	check(p3.summary.plays[0]==999999,"玩法计数封顶不溢出")
	p3.summary.choices[0]=1000000
	check(not PT.sane(p3.summary) and not p3.keep(),"溢出计数拒绝保存")


func _check_revoke()->void:
	var p:=fresh(PORT_A)
	p.configure("nobi_01",true)
	p.play("抓娃娃")
	p.wear(3,2)
	p.keep()
	var c1:String=p.summary.client
	check(has_metrics(),"撤销前统计文件在")
	check(p.configure("nobi_01",false)==OK,"撤销成功")
	check(not p.enabled() and not p.allowed and not p.ask,"撤销后统计关闭且不再询问")
	check(not has_metrics(),"撤销即删统计文件")
	check(p.summary.is_empty(),"撤销清空内存计数")
	p.play("气垫球")
	p.choose("clothes",true)
	p.wear(1,1)
	p.wear(1,1,true)
	p.reach(5)
	check(p.summary.is_empty(),"撤销后动作不累计")
	check(not p.keep(),"撤销后不保存")
	var f:=player_cfg()
	check(f.get_value("player","share",null)==false and f.get_value("player","receiver","§")=="" and f.get_value("player","id","")=="nobi_01","撤销后偏好保留 ID、关闭分享、清空接收地址")
	var q:=mk(PORT_A)
	check(q.local_id=="nobi_01" and not q.ask and not q.allowed and not q.enabled(),"重启沿用撤销状态，ID 仍保留")
	check(not has_metrics(),"重启不复活统计文件")
	q.play("双鼓舞台")
	check(not has_metrics(),"关闭状态下游玩不落盘")
	check(q.configure("nobi_01",true)==OK,"撤销后重新同意")
	check(q.summary.opens==1 and q.summary.seq==0 and q.summary.tried.is_empty(),"重新同意按新会话计数，不复活旧数据")
	check(q.summary.client!=c1,"重新同意轮换编号")
	check(not has_metrics(),"重新同意后未保存前仍无统计文件")
	q.keep()
	check(has_metrics(),"重新保存后统计文件恢复")
	check(q.configure("nobi_01",false)==OK,"再次撤销成功")
	check(q.configure("nobi_01",false)==OK,"重复撤销不报错")
	check(not has_metrics() and not q.enabled(),"重复撤销状态稳定")


func _check_receiver_change()->void:
	var p:=fresh(PORT_A)
	p.configure("nobi_01",true)
	p.wear(2,1)
	var kept:bool=p.keep()
	check(kept,"同意后首次保存成功")
	check(has_metrics(),"保存后统计文件在")
	var c1:String=p.summary.client
	var q:=mk(PORT_B)
	check(q.endpoint==URL_B,"第二端口注入另一地址")
	check(q.ask and not q.allowed and not q.enabled(),"接收地址变化后必须重新选择")
	q.play("抓娃娃")
	q.wear(1,1)
	check(not has_metrics(),"等待重新选择时旧统计文件已被清除")
	check(not q.keep(),"未重新选择不保存")
	check(q.configure("nobi_01",true)==OK,"按新地址重新同意")
	check(q.summary.client!=c1,"换地址同意轮换编号")
	check(q.summary.opens==1 and q.summary.plays==[0,0,0,0],"换地址重开计数，不带旧数据")
	q.keep()
	var m2:=ConfigFile.new()
	m2.load(METRICS)
	check(m2.get_value("share","receiver","")==URL_B,"统计文件换绑新地址")
	var r:=mk(PORT_B)
	check(not r.ask and r.enabled() and r.summary.opens==2,"同地址重启不再询问并恢复计数")
	var r2:=mk(PORT_A)
	check(r2.ask and not r2.enabled(),"换回旧地址也要重新选择")
	var r3:=mk()
	check(r3.ask and not r3.enabled(),"地址清空后同样重新选择")
	var w:=fresh(PORT_A)
	w.configure("yesbi_03",false)
	var w2:=mk(PORT_B)
	check(not w2.ask and not w2.allowed and not w2.enabled(),"拒绝选择换地址仍直接沿用")
	var e:=fresh()
	e.configure("nobi_01",true)
	var e2:=mk(PORT_A)
	check(e2.ask and not e2.enabled(),"从空地址切到真实地址也要重新选择")


func _check_payload()->void:
	var p:=fresh(PORT_A)
	p.configure("nobi_01",true)
	p.play("抓娃娃")
	p.play("气垫球")
	p.play("双鼓舞台")
	p.play("厨房木勺")
	p.choose("clothes",false)
	p.choose("sew",true)
	p.choose("place",false)
	p.wear(7,3)
	p.wear(7,3,true)
	p.wear(8,0)
	p.reach(7)
	var body:=JSON.stringify(p.summary)
	var parsed:Variant=JSON.parse_string(body)
	check(parsed is Dictionary,"载荷可解析为对象")
	if parsed is Dictionary:
		var keys:Array=(parsed as Dictionary).keys()
		keys.sort()
		check(keys==KEYS,"载荷恰好 12 个字段: "+str(keys))
		check(parsed.consent==true and parsed.build=="winter1" and parsed.schema==1,"载荷常量字段")
		check(parsed.client is String and parsed.client==p.summary.client,"载荷只带随机统计编号")
	check(not body.contains("nobi_01"),"载荷不含玩家输入 ID")
	check(not body.contains("user://") and not body.contains("res://") and not body.contains("http"),"载荷不含任何路径或网址")
	check(not body.contains(OS.get_name()),"载荷不含操作系统名")
	check(body.to_ascii_buffer().size()==body.to_utf8_buffer().size(),"载荷纯 ASCII，无图像或设备描述")
	check(body.length()<=16384,"载荷远低于 16KiB 上限: "+str(body.length()))
	var q:=mk(PORT_A)
	q.play("抓娃娃")
	var body2:=JSON.stringify(q.summary)
	var parsed2:Variant=JSON.parse_string(body2)
	check(parsed2 is Dictionary and (parsed2 as Dictionary).keys().size()==12,"恢复会话的载荷字段数不变")
	var big:Dictionary=q._blank()
	for i in 256:
		big.tried["%d:%d"%[i,i%5]]=999999
		big.bought["%d:%d"%[i+100,i%5]]=999999
	check(PT.sane(big),"512 个明细键通过严格校验")
	var bigbody:=JSON.stringify(big)
	check(bigbody.length()<=16384,"512 键载荷仍在上限内: "+str(bigbody.length()))


func _check_sane_bounds()->void:
	var q:=fresh(PORT_A)
	var base:Dictionary=q._blank()
	check(PT.sane(base),"空白计数通过校验")
	check(not PT.sane({}),"空对象不通过")
	var mut:Dictionary=base.duplicate(true)
	mut.extra=1
	check(not PT.sane(mut),"多出的字段被拒绝")
	mut=base.duplicate(true)
	mut.erase("consent")
	check(not PT.sane(mut),"缺字段被拒绝")
	mut=base.duplicate(true);mut.schema=2
	check(not PT.sane(mut),"schema 不符拒绝")
	mut=base.duplicate(true);mut.schema="1"
	check(not PT.sane(mut),"schema 字符串拒绝")
	mut=base.duplicate(true);mut.build="winter2"
	check(not PT.sane(mut),"build 不符拒绝")
	mut=base.duplicate(true);mut.consent=false
	check(not PT.sane(mut),"consent=false 拒绝")
	mut=base.duplicate(true);mut.consent=1
	check(not PT.sane(mut),"consent 非布尔拒绝")
	mut=base.duplicate(true);mut.client="A".repeat(32)
	check(not PT.sane(mut),"client 大写拒绝")
	mut=base.duplicate(true);mut.client="a".repeat(31)
	check(not PT.sane(mut),"client 31 位拒绝")
	mut=base.duplicate(true);mut.client="a".repeat(33)
	check(not PT.sane(mut),"client 33 位拒绝")
	mut=base.duplicate(true);mut.client="g".repeat(32)
	check(not PT.sane(mut),"client 非 hex 拒绝")
	mut=base.duplicate(true);mut.client=123
	check(not PT.sane(mut),"client 非字符串拒绝")
	mut=base.duplicate(true);mut.seq=-1
	check(not PT.sane(mut),"seq 负数拒绝")
	mut=base.duplicate(true);mut.seq=2147483648
	check(not PT.sane(mut),"seq 超 31 位拒绝")
	mut=base.duplicate(true);mut.seq=2147483647
	check(PT.sane(mut),"seq 上限接受")
	mut=base.duplicate(true);mut.opens=1000000
	check(not PT.sane(mut),"opens 超 999999 拒绝")
	mut=base.duplicate(true);mut.opens=999999
	check(PT.sane(mut),"opens 上限接受")
	mut=base.duplicate(true);mut.minutes=-1
	check(not PT.sane(mut),"minutes 负数拒绝")
	mut=base.duplicate(true);mut.step=42
	check(not PT.sane(mut),"step>41 拒绝")
	mut=base.duplicate(true);mut.step=41
	check(PT.sane(mut),"step=41 接受")
	mut=base.duplicate(true);mut.step="3"
	check(not PT.sane(mut),"step 字符串拒绝")
	mut=base.duplicate(true);mut.choices=[0,0,0,0,0]
	check(not PT.sane(mut),"choices 5 项拒绝")
	mut=base.duplicate(true);mut.choices=[0,0,0,0,0,0,0]
	check(not PT.sane(mut),"choices 7 项拒绝")
	mut=base.duplicate(true);mut.choices=[0,0,0,0,0,-1]
	check(not PT.sane(mut),"choices 负数拒绝")
	mut=base.duplicate(true);mut.plays=[0,0,0,0,0]
	check(not PT.sane(mut),"plays 5 项拒绝")
	mut=base.duplicate(true);mut.plays=[0,0,"0",0]
	check(not PT.sane(mut),"plays 字符串元素拒绝")
	mut=base.duplicate(true);mut.tried=[]
	check(not PT.sane(mut),"tried 数组拒绝")
	mut=base.duplicate(true);mut.tried={"1":1}
	check(not PT.sane(mut),"缺人物键拒绝")
	mut=base.duplicate(true);mut.tried={"1:2:3":1}
	check(not PT.sane(mut),"三段键拒绝")
	mut=base.duplicate(true);mut.tried={"a:1":1}
	check(not PT.sane(mut),"非数字键拒绝")
	mut=base.duplicate(true);mut.tried={"413:1":1}
	check(not PT.sane(mut),"服装编号 413 拒绝")
	mut=base.duplicate(true);mut.tried={"1:5":1}
	check(not PT.sane(mut),"人物 5 拒绝")
	mut=base.duplicate(true);mut.tried={"-1:1":1}
	check(not PT.sane(mut),"服装负数拒绝")
	mut=base.duplicate(true);mut.tried={"1:-1":1}
	check(not PT.sane(mut),"人物负数拒绝")
	mut=base.duplicate(true);mut.tried={"01:1":1}
	check(not PT.sane(mut),"服装前导零拒绝")
	mut=base.duplicate(true);mut.tried={"1:01":1}
	check(not PT.sane(mut),"人物前导零拒绝")
	mut=base.duplicate(true);mut.tried={" 1:1":1}
	check(not PT.sane(mut),"带空格键拒绝")
	mut=base.duplicate(true);mut.tried={"1:1":-1}
	check(not PT.sane(mut),"明细负数拒绝")
	mut=base.duplicate(true);mut.tried={"1:1":"1"}
	check(not PT.sane(mut),"明细字符串值拒绝")
	mut=base.duplicate(true);mut.tried={7:1}
	check(not PT.sane(mut),"整型键拒绝")
	var many:={}
	for i in 257:
		many["%d:0"%i]=1
	mut=base.duplicate(true);mut.tried=many
	check(not PT.sane(mut),"257 个明细键拒绝")
	var m256:={}
	for i in 256:
		m256["%d:0"%i]=1
	mut=base.duplicate(true);mut.tried=m256
	check(PT.sane(mut),"256 个明细键接受")
	mut=base.duplicate(true);mut.bought={"412:4":999999}
	check(PT.sane(mut),"bought 上限值接受")
	mut=base.duplicate(true);mut.bought={"412:4":1000000}
	check(not PT.sane(mut),"bought 超 999999 拒绝")
	check(PT.integer(0) and PT.integer(999999) and not PT.integer(1000000) and not PT.integer(-1) and not PT.integer("1") and not PT.integer(1.5),"integer 边界")
	check(PT.integer(2147483647,2147483647) and not PT.integer(2147483648,2147483647),"integer 上限边界")


func _check_corrupt_prefs()->void:
	wipe()
	write_raw(PLAYER,"这不是配置{{{")
	var before:=FileAccess.get_file_as_string(PLAYER)
	var p:=mk(PORT_A)
	check(p.ask and not p.allowed and p.local_id=="","偏好损坏时按未选择处理")
	check(FileAccess.get_file_as_string(PLAYER)==before and not has_metrics(),"损坏偏好不会被静默改写")
	check(p.configure("nobi_01",true)==OK,"损坏偏好可被正常保存覆盖")
	check(FileAccess.file_exists(PLAYER),"重新保存恢复偏好")
	wipe()
	var f:=ConfigFile.new()
	f.set_value("player","id","nobi_01")
	f.set_value("player","notice",1)
	f.save(PLAYER)
	var q:=mk(PORT_A)
	check(q.local_id=="nobi_01" and q.ask,"缺 share 时保留 ID 但重新询问")
	wipe()
	f=ConfigFile.new()
	f.set_value("player","id","nobi_01")
	f.set_value("player","notice",1)
	f.set_value("player","share",1)
	f.set_value("player","receiver",URL_A)
	f.save(PLAYER)
	q=mk(PORT_A)
	check(q.ask and not q.allowed,"share 非布尔重新询问")
	wipe()
	f=ConfigFile.new()
	f.set_value("player","id","nobi_01")
	f.set_value("player","notice",2)
	f.set_value("player","share",true)
	f.set_value("player","receiver",URL_A)
	f.save(PLAYER)
	q=mk(PORT_A)
	check(q.ask,"通知版本升级强制重新选择")
	wipe()
	f=ConfigFile.new()
	f.set_value("player","id","nobi_01")
	f.set_value("player","share",true)
	f.set_value("player","receiver",URL_A)
	f.save(PLAYER)
	q=mk(PORT_A)
	check(q.ask,"缺 notice 视为旧版本")
	wipe()
	f=ConfigFile.new()
	f.set_value("player","share",true)
	f.set_value("player","notice",1)
	f.set_value("player","receiver",URL_A)
	f.save(PLAYER)
	q=mk(PORT_A)
	check(q.ask and q.local_id=="","缺 id 重新询问")
	wipe()
	f=ConfigFile.new()
	f.set_value("player","id",123)
	f.set_value("player","share",true)
	f.set_value("player","notice",1)
	f.set_value("player","receiver",URL_A)
	f.save(PLAYER)
	q=mk(PORT_A)
	check(q.ask and q.local_id=="","id 非字符串重新询问")
	wipe()
	f=ConfigFile.new()
	f.set_value("player","id","nobi_01")
	f.set_value("player","share",true)
	f.set_value("player","notice",1)
	f.set_value("player","receiver",URL_A)
	f.set_value("player","future","待定")
	f.save(PLAYER)
	q=mk(PORT_A)
	check(q.ask and not q.enabled(),"旧授权缺少本轮编号时需重新勾选")
	f.set_value("player","grant","abcdefabcd1234567890abcdef123456")
	f.save(PLAYER)
	q=mk(PORT_A)
	check(not q.ask and q.enabled(),"未知键被忽略")
	wipe()
	var r:=mk(PORT_A)
	r.configure("nobi_01",true)
	r.play("抓娃娃")
	r.keep()
	write_raw(METRICS,"}{{不是配置")
	var r2:=mk(PORT_A)
	check(r2.summary.opens==1 and r2.summary.seq==0 and r2.summary.plays==[0,0,0,0] and r2.summary.client!=r.summary.client,"统计损坏时按新会话重开")
	r2.keep()
	var r3:=mk(PORT_A)
	check(r3.summary.plays==[0,0,0,0] and r3.summary.opens==2 and r3.summary.seq==1,"损坏统计被新会话覆盖恢复","实际 opens=%s seq=%s plays=%s"%[str(r3.summary.opens),str(r3.summary.seq),str(r3.summary.plays)])
	var bad:Dictionary=r3.summary.duplicate(true)
	bad.extra=1
	craft_metrics(URL_A,bad)
	var r4:=mk(PORT_A)
	check(r4.summary.opens==1 and r4.summary.seq==0,"多字段的畸形计数丢弃按新会话重开")
	var blank:Dictionary=r4.summary.duplicate(true)
	blank.opens=5
	blank.plays=[1,2,3,4]
	blank.consent=false
	craft_metrics(URL_A,blank)
	var r5:=mk(PORT_A)
	check(r5.summary.opens==1 and r5.summary.plays==[0,0,0,0],"consent=false 的统计丢弃")
	blank=r4.summary.duplicate(true)
	blank.step=42
	craft_metrics(URL_A,blank)
	var r6:=mk(PORT_A)
	check(r6.summary.step==0,"step 越界的统计丢弃")
	blank=r4.summary.duplicate(true)
	blank.opens=7
	craft_metrics(URL_B,blank)
	var r7:=mk(PORT_A)
	check(r7.summary.opens==1 and r7.summary.plays==[0,0,0,0],"其他接收地址的统计不沿用")
	craft_metrics(URL_A,r4.summary.duplicate(true))
	check(FileAccess.file_exists(METRICS),"r4 快照写入成功")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER))
	var r8:=mk(PORT_A)
	check(r8.ask and not r8.enabled(),"缺偏好时不启用统计")
	check(not FileAccess.file_exists(METRICS),"缺偏好时统计一并遗忘")
	wipe()


func _check_write_fault()->void:
	wipe()
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(PLAYER+".new"))
	var p:=mk(PORT_A)
	var err:Error=p.configure("nobi_01",true)
	check(err!=OK,"偏好写失败返回错误")
	check(not p.allowed and not p.enabled() and p.local_id=="","写失败撤销内存状态")
	check(not has_metrics(),"写失败不留统计")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER+".new"))
	check(p.configure("nobi_01",true)==OK,"故障排除后可重新同意")
	p.play("抓娃娃")
	check(p.keep(),"正常保存一次")
	var seq1:int=p.summary.seq
	DirAccess.remove_absolute(ProjectSettings.globalize_path(METRICS))
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(METRICS))
	p.play("气垫球")
	check(not p.keep(),"统计写失败返回 false")
	check(p.unwritable and p.status()=="统计暂时无法保存","记录本地写入故障")
	check(p.summary.seq==seq1,"失败序号回退")
	check(p.summary.plays==[1,1,0,0],"失败后内存计数保留待重试")
	check(not FileAccess.file_exists(METRICS+".new"),"统计写失败清理临时文件")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(METRICS))
	check(p.keep(),"故障排除后可保存")
	check(not p.unwritable and p.status()=="允许上传","再次保存成功后清除故障状态")
	check(path_exists(METRICS),"恢复后统计文件在")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER))
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(PLAYER))
	err=p.configure("bobo_02",true)
	check(err!=OK,"偏好重命名失败返回错误")
	check(not p.enabled() and not has_metrics(),"重命名失败撤销同意且不留统计")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER))
	# 撤回许可时写失败：移除旧偏好，避免下次启动沿用
	var pf:=fresh(PORT_A)
	pf.configure("nobi_01",true)
	pf.keep()
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(PLAYER+".new"))
	err=pf.configure("nobi_01",false)
	check(err!=OK,"撤回写失败返回错误")
	check(not path_exists(PLAYER),"撤回写失败移除旧偏好")
	check(not pf.enabled() and not has_metrics(),"撤回写失败撤销许可并清统计")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER+".new"))
	var pf2:=mk(PORT_A)
	check(pf2.ask and not pf2.enabled(),"撤回写失败后重启按未选择处理")
	wipe()


func _check_welcome_guards()->void:
	check(ResourceLoader.exists(CARD) and WELCOME.CARD==load(CARD),"正式名片必须作为欢迎页依赖打包")
	var view:=WELCOME.CARD.new()
	check(view.has_method("present"),"卡片入口存在")
	view.free()
	wipe()
	var stats:=mk(PORT_A)
	var dyn:=GDScript.new()
	dyn.source_code="extends Node\nvar stats\n"
	check(dyn.reload()==OK,"测试宿主脚本可编译")
	var app:Node=dyn.new()
	app.set("stats",stats)
	var w:=WELCOME.new()
	w.setup(app,false)
	check(stats.owner==host,"常规入口关闭时不初始化统计")
	check(w.panel==null and not w.active,"常规入口关闭时不弹卡")
	check(stats.ask,"首次启动需要询问")
	check(not path_exists(PLAYER) and not has_metrics(),"初始化前不写入任何偏好")
	check(stats.configure("nobi_01",false)==OK,"本地选择写入")
	w.setup(app,true)
	check(stats.owner==app,"正式入口会初始化统计")
	check(not stats.ask and stats.local_id=="nobi_01" and not stats.enabled(),"离线 ID 恢复成功")
	check(w.panel==null and not w.active,"已选择过不再弹卡")
	check(stats.request==null and app.get_child_count()==0,"welcome 路径不产生网络请求")
	app.free()
	wipe()
