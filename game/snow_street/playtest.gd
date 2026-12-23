extends RefCounted
## 只在本机保留玩家自己填的 ID。获得同意后，为这一轮授权单独生成统计编号。
## 正式构建时在这里填写完整的 HTTPS 接收地址。空值不累计、不联网、不追传离线期间的数据。
const SERVICE:=""
const VERSION:=1
const BUILD:="winter1"
const PLAYER:="user://winter_player.cfg"
const METRICS:="user://winter_playtest.cfg"
const STOPPED:="user://winter_sharing_off.cfg"
const LIMIT:=999999
const PATH:="/v1/playtest"
const GAMES:=["抓娃娃","气垫球","双鼓舞台","厨房木勺"]
var owner:Node
var endpoint:=""
var local_id:=""
var allowed:=false
var ask:=true
var summary:={}
var request:HTTPRequest
var sent:=-1
var pending:=-1
var waited:=0.
var seconds:=0.
var grant:=""
var warning:=""
var modified:=false
var retry:=0.
var failed:=false
var unwritable:=false

static func valid_name(value:String)->bool:
	if value.length()<2 or value.length()>16:return false
	var letters:=false
	for k in value.length():
		var c:=value.unicode_at(k)
		if c in [45,95]:continue
		if not (c>=48 and c<=57 or c>=65 and c<=90 or c>=97 and c<=122 or c>=0x3400 and c<=0x9fff):return false
		letters=true
	return letters

static func suggested()->String:
	var front:=["松针","围巾","栗子","雪灯","团子","铃铛","草莓","橘子","暖炉","可可","冬青","棉花"]
	return front.pick_random()+["小屋","来信","星星","奶糖","小熊","口袋"].pick_random()+str(randi_range(10,99))

static func local_test(port:int)->String:
	# 回环端口只能由隔离测试脚本注入，不读命令行、存档或玩家输入。
	return "http://127.0.0.1:%d%s"%[port,PATH] if port in range(1,65536) else ""

func setup(host:Node,loopback_port:=0)->void:
	# 重开同一实例也先脱离上一局的请求。只恢复同一接收方、同一说明下的明确授权。
	_stop()
	owner=host
	local_id=""
	grant=""
	warning=""
	ask=true
	endpoint=SERVICE if SERVICE.begins_with("https://") and SERVICE.ends_with(PATH) else ""
	if loopback_port>0 and OS.has_feature("editor") and "evening23" in OS.get_user_data_dir():
		endpoint=local_test(loopback_port)
	_load_choice()
	if enabled():_open_session()
	else:_forget()

func _load_choice()->void:
	var pref:=ConfigFile.new()
	if not FileAccess.file_exists(PLAYER) or pref.load(PLAYER)!=OK:return
	var value:Variant=pref.get_value("player","id","")
	if not value is String or not valid_name(value):return
	local_id=value
	var share:Variant=pref.get_value("player","share",-1)
	var notice:Variant=pref.get_value("player","notice",-1)
	if not share is bool or not notice is int or notice!=VERSION:return
	# 接收方变更后再次让玩家选。选择了不分享时直接沿用。
	var receiver:Variant=pref.get_value("player","receiver",false)
	if share:
		if FileAccess.file_exists(STOPPED) or not receiver is String or receiver!=endpoint:return
		if not endpoint.is_empty():
			var nonce:Variant=pref.get_value("player","grant","")
			if not nonce is String or not valid_code(nonce):return
			grant=nonce
	ask=false
	allowed=share

func enabled()->bool:
	return allowed and not ask and not endpoint.is_empty() and not grant.is_empty()

static func _random_code()->String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func valid_code(code:String)->bool:
	if code.length()!=32:return false
	for digit in code:
		if digit not in "0123456789abcdef":return false
	return true

func configure(player:String,share:bool)->Error:
	warning=""
	if not valid_name(player):
		if share or not valid_name(local_id):return ERR_INVALID_PARAMETER
		player=local_id
	var reset:=player!=local_id or allowed!=share or ask
	var had_consent:=allowed
	var leaving:=had_consent and (reset or not share)
	# 换人或撤回先让旧授权失效。即使偏好只读或中途关机也优先认停用标记。
	if leaving:_mark_stopped()
	if reset or not share or endpoint.is_empty():cancel()
	if share and not endpoint.is_empty() and (reset or grant.is_empty()):
		grant=_random_code()
		if not valid_code(grant):
			cancel()
			return ERR_CANT_CREATE
	var f:=ConfigFile.new()
	f.set_value("player","id",player)
	f.set_value("player","notice",VERSION)
	f.set_value("player","share",share)
	f.set_value("player","receiver",endpoint if share else "")
	if share and not grant.is_empty():f.set_value("player","grant",grant)
	var err:=write(f,PLAYER)
	if err!=OK:
		cancel()
		if had_consent or not share:
			if FileAccess.file_exists(PLAYER):DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER))
			if FileAccess.file_exists(PLAYER) and not _mark_stopped():
				warning="本次已停止。磁盘无法写入，下次启动可能沿用旧选择。"
		return err
	local_id=player
	if FileAccess.file_exists(STOPPED):
		var clean:=DirAccess.remove_absolute(ProjectSettings.globalize_path(STOPPED))
		if clean!=OK and share:
			cancel()
			return clean
	allowed=share
	ask=false
	if reset and enabled():_open_session(false)
	return OK

func _mark_stopped()->bool:
	if FileAccess.file_exists(STOPPED):return true
	var guard:=ConfigFile.new()
	guard.set_value("share","off",true)
	return write(guard,STOPPED)==OK

func write(c:ConfigFile,path:String)->Error:
	var tmp:=path+".new"
	var err:=c.save(tmp)
	if err==OK:
		err=DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path))
	if err!=OK and FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return err

func cancel()->void:
	grant=""
	_stop()
	_forget()

func _stop()->void:
	allowed=false
	if is_instance_valid(request):
		request.cancel_request()
		request.queue_free()
	request=null
	summary.clear()
	waited=0.
	retry=0.
	pending=-1
	sent=-1
	modified=false
	failed=false
	unwritable=false
	seconds=0.

func _forget()->void:
	for path in [METRICS,METRICS+".new"]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(path))!=OK:
			warning="本机有一份旧统计没能删除，已停止使用这份记录。"

func _blank()->Dictionary:
	return {"schema":VERSION,"build":BUILD,"consent":true,"client":_random_code(),
		"seq":0,"minutes":0,"step":0,"opens":0,"choices":[0,0,0,0,0,0],"plays":[0,0,0,0],"tried":{},"bought":{}}

func _open_session(resume:=true)->void:
	if not enabled():return
	var f:=ConfigFile.new()
	summary=_blank()
	if resume and FileAccess.file_exists(METRICS) and f.load(METRICS)==OK and f.get_value("share","receiver","")==endpoint and f.get_value("share","grant","")==grant:
		var prev:Variant=f.get_value("share","counters",{})
		if prev is Dictionary and sane(prev):
			summary=prev
			var carry:Variant=f.get_value("share","seconds",0.)
			if carry is float and is_finite(carry) and carry>=0. and carry<60.:seconds=carry
	summary.opens=mini(LIMIT,summary.opens+1)
	modified=true

static func integer(value:Variant,max_value:=LIMIT)->bool:
	return value is int and value>=0 and value<=max_value

static func sane(data:Dictionary)->bool:
	if data.size()!=12 or not data.has_all(["schema","build","consent","client","seq","minutes","step","opens","choices","plays","tried","bought"]):return false
	if data.schema is not int or data.schema!=VERSION or data.build is not String or data.build!=BUILD or data.consent is not bool or not data.consent:return false
	if not data.client is String or not valid_code(data.client):return false
	if not integer(data.seq,2147483647) or not integer(data.minutes) or not integer(data.opens) or not integer(data.step,41):return false
	for key in ["choices","plays"]:
		if not data[key] is Array or data[key].size()!=(6 if key=="choices" else 4):return false
		for n in data[key]:
			if not integer(n):return false
	for key in ["tried","bought"]:
		if not data[key] is Dictionary or data[key].size()>256:return false
		for k in data[key]:
			if not k is String or k.length()>5 or not integer(data[key][k]):return false
			var parts:PackedStringArray=k.split(":")
			if parts.size()!=2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():return false
			var item:=int(parts[0])
			var who:=int(parts[1])
			if not integer(item,412) or not integer(who,4) or k!="%d:%d"%[item,who]:return false
	return true

func reach(n:int)->void:
	if not enabled() or n<=summary.step or n>41:return
	summary.step=n
	modified=true

func choose(code:String,alt:bool)->void:
	if not enabled():return
	var i:=["clothes","sew","place"].find(code)
	if i<0:return
	var j:=i*2+int(alt)
	summary.choices[j]=mini(LIMIT,summary.choices[j]+1)
	modified=true

func play(place:String,_won:=0,_prize:=0)->void:
	if not enabled():return
	var j:=2 if place in ["练习鼓","选曲台"] else GAMES.find(place)
	if j<0:return
	summary.plays[j]=mini(LIMIT,summary.plays[j]+1)
	modified=true

func wear(which:int,who:int,paid:=false)->void:
	if not enabled() or which not in range(413) or who not in range(5):return
	var bin:Dictionary=summary.bought if paid else summary.tried
	var k:="%d:%d"%[which,who]
	if not bin.has(k) and bin.size()>=256:return
	bin[k]=mini(LIMIT,bin.get(k,0)+1)
	modified=true

func keep(flush_time:=false)->bool:
	if not enabled() or not sane(summary):return false
	if not modified and not flush_time:return true
	if summary.seq>=2147483647:return false
	summary.seq+=1
	var f:=ConfigFile.new()
	f.set_value("share","receiver",endpoint)
	f.set_value("share","counters",summary)
	f.set_value("share","seconds",seconds)
	f.set_value("share","grant",grant)
	unwritable=write(f,METRICS)!=OK
	if unwritable:
		summary.seq-=1
		return false
	modified=false
	return true

func status()->String:
	if not allowed:return "未开启上传"
	if endpoint.is_empty():return "离线，未上传"
	if unwritable:return "统计暂时无法保存"
	if failed:return "上传失败，稍后重试"
	return "允许上传"

func send_now()->void:
	if not enabled() or pending!=-1 or retry>0.:return
	waited=0.
	if not keep():
		failed=true
		return
	if summary.seq<=sent:return
	var body:=JSON.stringify(summary)
	if body.to_utf8_buffer().size()>16384:return
	if not is_instance_valid(request):
		request=HTTPRequest.new()
		request.name="OptionalPlaytest"
		request.timeout=6.
		request.max_redirects=0
		request.body_size_limit=512
		owner.add_child(request)
		request.request_completed.connect(_finished.bind(request))
	pending=summary.seq
	var error:=request.request(endpoint,["Content-Type: application/json"],HTTPClient.METHOD_POST,body)
	if error!=OK:_finished(-1,-1,[],PackedByteArray(),request)

func _finished(result:int,code:int,_headers:PackedStringArray,_body:PackedByteArray,sender:HTTPRequest)->void:
	if not enabled() or request!=sender:return
	failed=result!=HTTPRequest.RESULT_SUCCESS or code!=204
	if failed:retry=60.
	else:sent=pending
	pending=-1

func tick(dt:float,playing:bool)->void:
	if not enabled():return
	retry=maxf(0.,retry-dt)
	if playing:
		seconds+=clampf(dt,0.,1.)
		if seconds>=60.:
			seconds-=60.
			summary.minutes=mini(LIMIT,summary.minutes+1)
			modified=true
	waited+=dt
	if waited>=20. and pending==-1 and retry<=0.:send_now()
