extends SceneTree

const Sim=preload("res://snow_street/life_state.gd")
const Transfer=preload("res://snow_street/save_transfer.gd")
const Cloud=preload("res://snow_street/cloud_save.gd")

const TEST_ROOT:="snow-cloud-save"
const TOKEN_GOOD:="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
const TOKEN_BAD:="fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210"

class FakeCloudServer:
	extends RefCounted

	var listener:=TCPServer.new()
	var connection: StreamPeerTCP
	var request_bytes:=PackedByteArray()
	var pending:Dictionary={}
	var expected_token: String=""
	var port:=0
	var records:Dictionary={"daily":[],"story":[]}
	var next_updated:=1800000000
	var corrupt_sha:=false
	var force_cross_slot:=false
	var delay_frames:=0
	var request_count:=0
	var put_count:=0

	func _init(token: String)->void:
		expected_token=token

	func listen()->bool:
		var pid:=OS.get_process_id()
		for attempt in 120:
			var candidate:=39000+((pid*37+attempt*211)%21000)
			if listener.listen(candidate,"127.0.0.1")==OK:
				port=candidate
				return true
		return false

	func stop()->void:
		if connection!=null:
			connection.disconnect_from_host()
			connection=null
		listener.stop()

	func poll()->void:
		if not pending.is_empty():
			pending["frames"]=int(pending["frames"])-1
			if int(pending["frames"])>0:
				return
			var response:Dictionary=pending["response"]
			var peer:StreamPeerTCP=pending["peer"]
			pending={}
			_send(peer,response)
			if peer==connection:
				connection=null
				request_bytes=PackedByteArray()
			return
		if connection==null:
			if not listener.is_connection_available():
				return
			connection=listener.take_connection()
			request_bytes=PackedByteArray()
		if connection==null:
			return
		connection.poll()
		if connection.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
			connection=null
			request_bytes=PackedByteArray()
			return
		var available:=connection.get_available_bytes()
		if available>0:
			var chunk:Array=connection.get_partial_data(available)
			if int(chunk[0])==OK:
				request_bytes.append_array(chunk[1])
		var parsed:=_parse_request()
		if parsed.is_empty():
			return
		var response:=_respond(parsed)
		pending={"peer":connection,"response":response,"frames":maxi(1,delay_frames)}
		if delay_frames<=0:
			pending["frames"]=1

	func _find_bytes(haystack: PackedByteArray, needle: PackedByteArray)->int:
		if needle.is_empty() or haystack.size()<needle.size():
			return -1
		for i in range(0,haystack.size()-needle.size()+1):
			var same:=true
			for j in needle.size():
				if haystack[i+j]!=needle[j]:
					same=false
					break
			if same:
				return i
		return -1

	func _parse_request()->Dictionary:
		var marker:=PackedByteArray([13,10,13,10])
		var end:=_find_bytes(request_bytes,marker)
		if end<0:
			return {}
		var head:=request_bytes.slice(0,end).get_string_from_utf8()
		var lines:=head.split("\r\n",false)
		if lines.size()<1:
			return {}
		var first:=lines[0].split(" ",false)
		if first.size()<2:
			return {}
		var headers:Dictionary={}
		for index in range(1,lines.size()):
			var at:=lines[index].find(":")
			if at<=0:
				continue
			headers[lines[index].substr(0,at).strip_edges().to_lower()]=lines[index].substr(at+1).strip_edges()
		var length:=int(str(headers.get("content-length","0")))
		var body_start:=end+4
		if request_bytes.size()<body_start+length:
			return {}
		return {
			"method":first[0],
			"path":first[1],
			"headers":headers,
			"body":request_bytes.slice(body_start,body_start+length),
		}

	func _send(peer: StreamPeerTCP,response: Dictionary)->void:
		var status:=int(response.get("status",500))
		var reasons:={
			200:"OK",400:"Bad Request",401:"Unauthorized",404:"Not Found",
			409:"Conflict",413:"Payload Too Large",500:"Internal Server Error",
		}
		var body: PackedByteArray=response.get("body",PackedByteArray())
		if body.is_empty():
			body="{}".to_utf8_buffer()
		var head:="HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [
			status,str(reasons.get(status,"Error")),body.size()]
		peer.put_data(head.to_utf8_buffer())
		peer.put_data(body)
		peer.disconnect_from_host()

	func _sha(bytes: PackedByteArray)->String:
		var h:=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(bytes)
		return h.finish().hex_encode()

	func _json_int(value: Variant)->int:
		if value is int:
			return int(value)
		if value is float and is_finite(float(value)) and floorf(float(value))==float(value):
			return int(value)
		return -1

	func _json_response(status: int,value: Dictionary)->Dictionary:
		return {"status":status,"body":JSON.stringify(value).to_utf8_buffer()}

	func _latest(slot: String)->Dictionary:
		var rows:Array=records.get(slot,[])
		return {} if rows.is_empty() else rows.back()

	func _envelope(row: Dictionary)->Dictionary:
		var raw: PackedByteArray=row["raw"]
		var sha:=str(row["sha256"])
		if corrupt_sha:
			sha=("0" if sha.substr(0,1)!="0" else "1")+sha.substr(1)
		return {
			"revision":int(row["revision"]),
			"updated":int(row["updated"]),
			"payload":Marshalls.raw_to_base64(raw),
			"sha256":sha,
		}

	func _respond(request: Dictionary)->Dictionary:
		request_count+=1
		var headers:Dictionary=request["headers"]
		if str(headers.get("authorization",""))!="Bearer "+expected_token:
			return _json_response(401,{})
		var method:=str(request["method"])
		var path:=str(request["path"])
		var prefix:="/api/saves/v1/"
		if not path.begins_with(prefix):
			return _json_response(404,{})
		var parts:=path.substr(prefix.length()).split("/",true)
		if parts.is_empty() or parts[0] not in ["daily","story"]:
			return _json_response(404,{})
		var slot:=parts[0]
		if parts.size()==1:
			if method=="GET":
				if force_cross_slot and slot=="daily" and not _latest("story").is_empty():
					return _json_response(200,_envelope(_latest("story")))
				var latest:=_latest(slot)
				return _json_response(404,{}) if latest.is_empty() else _json_response(200,_envelope(latest))
			if method!="PUT":
				return _json_response(404,{})
			put_count+=1
			var parser:=JSON.new()
			if parser.parse(request["body"].get_string_from_utf8())!=OK or not parser.data is Dictionary:
				return _json_response(400,{})
			var body:Dictionary=parser.data
			if body.size()!=3 or not body.has_all(["base_revision","payload","sha256"]):
				return _json_response(400,{})
			var base_revision:=_json_int(body["base_revision"])
			if base_revision<0 or not body["payload"] is String or not body["sha256"] is String:
				return _json_response(400,{})
			var payload:String=body["payload"]
			var raw:=Marshalls.base64_to_raw(payload)
			if raw.is_empty() or raw.size()>2*1024*1024 or _sha(raw)!=str(body["sha256"]).to_lower():
				return _json_response(400,{})
			var latest:=_latest(slot)
			var current:=0 if latest.is_empty() else int(latest["revision"])
			if base_revision!=current:
				return _json_response(409,{})
			var revision:=current+1
			var updated:=next_updated+revision
			var digest:=_sha(raw)
			var rows:Array=records[slot]
			rows.append({"revision":revision,"updated":updated,"raw":raw,"sha256":digest})
			records[slot]=rows
			return _json_response(200,{"revision":revision,"updated":updated,"sha256":digest})
		if parts.size()!=2:
			return _json_response(404,{})
		if parts[1]=="history":
			if method!="GET":
				return _json_response(404,{})
			var rows:Array=records.get(slot,[])
			var versions:Array=[]
			for index in range(rows.size()-1,-1,-1):
				var row:Dictionary=rows[index]
				versions.append({"revision":int(row["revision"]),"updated":int(row["updated"]),"sha256":str(row["sha256"])})
			return _json_response(200,{"versions":versions})
		if method!="GET" or not parts[1].is_valid_int():
			return _json_response(404,{})
		var wanted:=int(parts[1])
		for row in records.get(slot,[]):
			if int(row["revision"])==wanted:
				return _json_response(200,_envelope(row))
		return _json_response(404,{})

var work:=""
var checks:=0
var failures:=0
var event_serial:=0
var last_event:Dictionary={}
var cloud
var server

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	var options:=_options()
	work=str(options.get("work","")).replace("\\","/").trim_suffix("/")
	if not _isolated(work):
		printerr("ABORT: user:// 必须在 game/builds/verify/snow-cloud-save/<唯一目录>/appdata 下")
		quit(2)
		return
	_run.call_deferred()

func _options()->Dictionary:
	var found:Dictionary={}
	var args:=OS.get_cmdline_user_args()
	var i:=0
	while i<args.size():
		var arg:=str(args[i])
		if arg.begins_with("--") and i+1<args.size():
			found[arg.substr(2)]=str(args[i+1])
			i+=2
		else:
			i+=1
	return found

func _isolated(target: String)->bool:
	var user_dir:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var root:=ProjectSettings.globalize_path("res://builds/verify/"+TEST_ROOT).replace("\\","/").to_lower().trim_suffix("/")
	var normalized:=target.to_lower()
	return not normalized.is_empty() and normalized.begins_with(root+"/") \
		and user_dir.begins_with(normalized+"/appdata/")

func _check(ok: bool,label: String,detail: Variant=null)->bool:
	checks+=1
	if not ok:
		failures+=1
		var suffix:=""
		if detail!=null and str(detail)!="":
			suffix="  实际: "+str(detail)
		print("FAIL ",label,suffix)
	return ok

func _user(path: String)->String:
	return "user://"+path

func _exists(path: String)->bool:
	return FileAccess.file_exists(path)

func _read(path: String)->PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()

func _hash(bytes: PackedByteArray)->String:
	return Transfer.sha256_hex(bytes)

func _make_sim(slot: String):
	var sim=Sim.new([[-120,-120,120,120]])
	if slot=="daily":
		sim.days.tale.key="daily"
		sim.days.tale.line=0
		sim.days.tale.away=false
		sim.days.tale.bear=-1
		sim.days.tale.puck=-1
		sim.days.tale.bowl=-1
		sim.days.first_christmas=false
		sim.days.purse.unlock()
		sim.date=26
	else:
		sim.days.tale.key="paper"
		sim.days.tale.line=0
		sim.days.purse.unlocked=false
	return sim

func _write_save(slot: String,path: String,tag: String,stamp: int)->bool:
	var folder:=ProjectSettings.globalize_path(path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(folder)
	var sim=_make_sim(slot)
	sim.done["cloud_probe"]=tag
	return sim.save_at(path,stamp,false,null,600)

func _set_rev(cfg: ConfigFile,revision: int)->void:
	cfg.set_value("life","save_rev",revision)

func _write_rev_save(slot: String,path: String,tag: String,stamp: int,revision: int)->bool:
	var folder:=ProjectSettings.globalize_path(path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(folder)
	var sim=_make_sim(slot)
	sim.done["cloud_probe"]=tag
	return sim.save_at(path,stamp,false,null,600,Callable(self,"_set_rev").bind(revision))

func _write_text(path: String,text: String)->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _on_cloud_finished(ok: bool,action: String,code: int,result: Dictionary)->void:
	event_serial+=1
	last_event={"serial":event_serial,"ok":ok,"action":action,"code":code,"result":result.duplicate(true)}

func _wait_serial(before: int,timeout_ms: int=8000)->bool:
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while event_serial<=before and Time.get_ticks_msec()<deadline:
		if server!=null:
			server.poll()
		await process_frame
	return event_serial>before

func _call_cloud(method: String,args: Array,timeout_ms: int=8000)->Dictionary:
	var before:=event_serial
	var started:bool=bool(cloud.callv(method,args))
	if event_serial>before:
		return last_event.duplicate(true)
	if not started:
		return {"ok":false,"action":method,"code":0,"result":{},"error":cloud.last_error}
	if not await _wait_serial(before,timeout_ms):
		return {"ok":false,"action":method,"code":0,"result":{},"error":"等待超时"}
	return last_event.duplicate(true)

func _drain(frames: int)->void:
	for i in frames:
		if server!=null:
			server.poll()
		await process_frame

func _run()->void:
	print("隔离 user:// = ",OS.get_user_data_dir())
	_check(true,"后台 headless + Dummy + 隔离 user://")
	_run_interfaces_and_validation()
	_run_local_transfer()
	await _run_cloud_transport()
	print("Snow cloud save: %d checks, %d failures" % [checks,failures])
	if server!=null:
		server.stop()
	if is_instance_valid(cloud):
		cloud.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)

func _run_interfaces_and_validation()->void:
	_check(Transfer.is_valid_slot("story") and Transfer.is_valid_slot("daily")
		and not Transfer.is_valid_slot("config"),"槽位只允许 story 与 daily")
	_check(Cloud.is_valid_base_url("https://example.org/api/saves"),"允许 HTTPS 无尾斜杠")
	_check(Cloud.is_valid_base_url("http://127.0.0.1:41234/api/saves"),"允许本机 127.0.0.1 HTTP")
	_check(not Cloud.is_valid_base_url("http://example.org/api/saves"),"拒绝远程 HTTP")
	_check(not Cloud.is_valid_base_url("https://example.org/api/saves/"),"拒绝末尾斜杠")
	_check(not Cloud.is_valid_base_url("https://user@example.org/api"),"拒绝 URL 用户信息")
	_check(not Cloud.is_valid_base_url("https://example.org/api?x=1"),"拒绝 URL 查询串")
	_check(not Cloud.is_valid_base_url("https://example.org/api#x"),"拒绝 URL 片段")
	_check(not Cloud.is_valid_base_url("http://127.0.0.1.evil/api"),"拒绝伪本机域名")
	_check(Cloud.is_valid_sync_code(TOKEN_GOOD),"接受 64 位十六进制同步码")
	_check(not Cloud.is_valid_sync_code(TOKEN_GOOD.left(63))
		and not Cloud.is_valid_sync_code("z".repeat(64)),"拒绝错误同步码")
	var transfer=Transfer.new()
	var probe:=transfer.decode_and_validate(PackedByteArray(),"story")
	_check(probe.is_empty() and not transfer.last_error.is_empty(),"空字节不能通过验证")
	var huge:=PackedByteArray()
	huge.resize(Transfer.MAX_CFG_BYTES+1)
	_check(transfer.decode_and_validate(huge,"story").is_empty(),"拒绝超过 2 MiB 的存档")
	var evil:="[life]\nversion=2\nevil=Object(\"Resource\",\"res://x\")\n".to_utf8_buffer()
	_check(transfer.decode_and_validate(evil,"story").is_empty(),"拒绝 Object 反序列化载荷")
	var resource:=Resource.new()
	var serialized_object:="[life]\nversion=2\nevil="+var_to_str(resource)+"\n"
	_check(transfer.decode_and_validate(serialized_object.to_utf8_buffer(),"story").is_empty(),
		"拒绝真实脚本序列化对象")
	resource=null
	var extra:="[life]\nversion=2\nphoto=PackedByteArray(1, 2, 3)\n".to_utf8_buffer()
	_check(transfer.decode_and_validate(extra,"story").is_empty(),"拒绝未知生活习惯字段夹带数据")
	var bad_utf8:=PackedByteArray([91,108,105,102,101,93,10,255])
	_check(transfer.decode_and_validate(bad_utf8,"story").is_empty(),"拒绝非 UTF-8 存档")

func _run_local_transfer()->void:
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	var transfer=Transfer.new()
	var root_dir:=_user("local-transfer")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root_dir))
	var manual_story:=root_dir+"/winter_life_1.cfg"
	var auto_a:=root_dir+"/winter_life_1.auto_a.cfg"
	var auto_b:=root_dir+"/winter_life_1.auto_b.cfg"
	var manual_daily:=root_dir+"/winter_life_1.daily.cfg"
	_check(_write_save("story",manual_story,"manual",now_ms-3000),"生成手动故事档")
	_check(_write_save("story",auto_a,"auto_a",now_ms-2000),"生成故事自动档 A")
	_check(_write_save("story",auto_b,"auto_b",now_ms-1000),"生成故事自动档 B")
	_check(_write_save("daily",manual_daily,"daily",now_ms-1500),"生成日常手动档")
	var story_bytes=transfer.encode_local_cfg(manual_story,"story")
	var daily_bytes=transfer.encode_local_cfg(manual_daily,"daily")
	_check(not story_bytes.is_empty() and not daily_bytes.is_empty(),"合法生活档可编码")
	var daily_decoded=transfer.decode_and_validate(daily_bytes,"daily")
	_check(not daily_decoded.is_empty() and str(daily_decoded.get("slot",""))=="daily","日常档校验通过")
	_check(transfer.decode_and_validate(daily_bytes,"story").is_empty(),"日常内容拒绝写入故事槽")
	_check(transfer.decode_and_validate(story_bytes,"daily").is_empty(),"故事内容拒绝写入日常槽")
	var story_sha:=_hash(story_bytes)
	_check(transfer.decode_and_validate(story_bytes,"story","0".repeat(64)).is_empty(),"校验值不符时拒绝")
	_check(not transfer.decode_and_validate(story_bytes,"story",story_sha).is_empty(),"校验值一致时接受")
	var latest:=transfer.prepare_upload("story",manual_story)
	_check(not latest.is_empty() and str(latest.get("path",""))==auto_b,"本地上传源选择最近自动档而非手动档",latest.get("source",""))
	var latest_verified=transfer.decode_and_validate(latest["bytes"],"story",str(latest.get("sha256","")))
	_check(not latest_verified.is_empty()
		and str(latest_verified["cfg"].get_value("life","done",{}).get("cloud_probe",""))=="auto_b",
		"最近自动档内容确为最新进度")
	_write_text(auto_b,"broken-newest")
	var fallback:=transfer.prepare_upload("story",manual_story)
	_check(not fallback.is_empty() and str(fallback.get("source",""))=="auto_a","坏自动档被跳过并回退到上一份有效进度",fallback.get("source",""))
	_check(_write_save("story",auto_b,"auto_b_restored",now_ms-500),"恢复有效自动档夹具")
	var rev_root:=root_dir+"/revision-case"
	var rev_manual:=rev_root+"/winter_life_1.cfg"
	var rev_auto:=rev_root+"/winter_life_1.auto_a.cfg"
	_check(_write_rev_save("story",rev_manual,"rev1_newer_time",now_ms-4000,1),"建立修订 1 手动档")
	_check(_write_rev_save("story",rev_auto,"rev2_older_time",now_ms-5000,2),"建立修订 2 自动档")
	var rev_latest:=transfer.prepare_upload("story",rev_manual)
	_check(not rev_latest.is_empty() and str(rev_latest.get("source",""))=="auto_a"
		and int(rev_latest.get("save_rev",0))==2,"双新格式档按持久修订号选择最近进度",rev_latest.get("source",""))

	var export_path:=root_dir+"/export_story.cfg"
	_check(transfer.export_file(manual_story,export_path,"story"),"导出故事档")
	_check(_read(export_path)==story_bytes,"导出字节与源档一致")
	var import_dest:=root_dir+"/imported_story.cfg"
	var import_auto_a:=root_dir+"/imported_story.auto_a.cfg"
	var import_auto_b:=root_dir+"/imported_story.auto_b.cfg"
	_write_save("story",import_dest,"dest_manual",now_ms-2200)
	_write_save("story",import_auto_a,"dest_auto_a",now_ms-2100)
	_write_save("story",import_auto_b,"dest_auto_b",now_ms-2000)
	var before_manual:=_read(import_dest)
	var before_a:=_read(import_auto_a)
	var before_b:=_read(import_auto_b)
	var import_backup:=root_dir+"/import-backups"
	_check(transfer.import_file(export_path,import_dest,"story",import_backup),"导入故事档并先备份")
	_check(_read(import_dest)==story_bytes,"导入目标字节正确")
	_check(not _exists(import_auto_a) and not _exists(import_auto_b),"恢复后旧自动档已移出活动读取路径")
	var import_backup_dir:=str(transfer.last_metadata.get("backup_dir",""))
	_check(FileAccess.file_exists(import_backup_dir+"/manual.cfg")
		and FileAccess.file_exists(import_backup_dir+"/auto_a.cfg")
		and FileAccess.file_exists(import_backup_dir+"/auto_b.cfg")
		and FileAccess.file_exists(import_backup_dir+"/metadata.json"),"导入前手动档与双自动档均有备份")
	_check(_read(import_backup_dir+"/manual.cfg")==before_manual
		and _read(import_backup_dir+"/auto_a.cfg")==before_a
		and _read(import_backup_dir+"/auto_b.cfg")==before_b,"备份内容逐字节一致")

	var reject_dest:=root_dir+"/crossslot.daily.cfg"
	_write_save("daily",reject_dest,"keep_daily",now_ms-1000)
	var keep_daily:=_read(reject_dest)
	_check(not transfer.import_file(export_path,reject_dest,"daily",root_dir+"/cross-backups"),"跨槽导入被拒绝")
	_check(_read(reject_dest)==keep_daily,"跨槽拒绝后目标保持原样")

	var restore_bad:=root_dir+"/restore_bad.cfg"
	_write_save("story",restore_bad,"keep_before_bad_restore",now_ms-800)
	var bad_keep:=_read(restore_bad)
	var invalid_cloud={"bytes":story_bytes,"sha256":"0".repeat(64),"revision":1,"updated":1}
	_check(not transfer.restore_cloud("story",restore_bad,root_dir+"/restore-backups",invalid_cloud),
		"恢复前拒绝错误云端校验")
	_check(_read(restore_bad)==bad_keep,"错误云端校验不写入目标")
	var mismatched_cloud={"bytes":story_bytes,"sha256":_hash(story_bytes),"slot":"daily"}
	_check(not transfer.restore_cloud("story",restore_bad,root_dir+"/restore-backups",mismatched_cloud),
		"恢复前拒绝不匹配的云端槽位标记")
	_check(_read(restore_bad)==bad_keep,"跨槽云端结果不写入目标")
	var safe_dest:=root_dir+"/safe_story.cfg"
	_write_save("story",safe_dest,"safe_old",now_ms-500)
	_check(transfer.safe_write_bytes("story",safe_dest,story_bytes,root_dir+"/safe-backups"),
		"safe_write_bytes 可写入已验证字节")
	_check(_read(safe_dest)==story_bytes,"safe_write_bytes 写入字节一致并已备份",
		transfer.last_metadata.get("backup_dir",""))
	var root_dest:=_user("root_backup_case.cfg")
	_write_save("story",root_dest,"root_old",now_ms-500)
	_check(transfer.safe_write_bytes("story",root_dest,story_bytes),"user:// 根目录目标可使用默认备份目录")
	_check(_read(root_dest)==story_bytes and DirAccess.dir_exists_absolute(
		ProjectSettings.globalize_path("user://"+Transfer.BACKUP_DIR)),"根目录默认备份落盘")

func _run_cloud_transport()->void:
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	var transfer=Transfer.new()
	var root_dir:=_user("cloud-transfer")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root_dir))
	var manual:=root_dir+"/winter_life_1.cfg"
	var auto_a:=root_dir+"/winter_life_1.auto_a.cfg"
	var auto_b:=root_dir+"/winter_life_1.auto_b.cfg"
	_write_save("story",manual,"story_v1",now_ms-3000)
	var story_v1:=_read(manual)
	_write_save("story",manual,"story_v2",now_ms-2000)
	var story_v2:=_read(manual)
	var daily:=root_dir+"/winter_life_1.daily.cfg"
	_write_save("daily",daily,"daily_v1",now_ms-1500)
	var daily_v1:=_read(daily)

	cloud=Cloud.new()
	cloud.name="CloudSaveTest"
	root.add_child(cloud)
	cloud.cloud_finished.connect(_on_cloud_finished)
	server=FakeCloudServer.new(TOKEN_GOOD)
	_check(server.listen(),"在本机回环启动测试服务")
	if server.port<=0:
		return
	var base_url:="http://127.0.0.1:%d/api/saves" % server.port
	_check(not cloud.configure("http://example.org/api/saves",TOKEN_GOOD),"客户端拒绝远程 HTTP 配置")
	_check(cloud.configure(base_url,TOKEN_GOOD),"客户端接受本机 HTTP 与同步码")
	_check(cloud.base_url==base_url and cloud.sync_code==TOKEN_GOOD and not cloud.busy,"配置属性生效")

	var empty=await _call_cloud("fetch",["story"])
	_check(not bool(empty.get("ok",true)) and int(empty.get("code",0))==404
		and bool(empty.get("result",{}).get("not_found",false)),"无云端存档收到 404 并明确标记")

	var before_upload:=event_serial
	var started:bool=cloud.upload("story",story_v1,0)
	_check(started and cloud.busy and event_serial==before_upload,"上传立即返回且不阻塞主循环")
	var upload_finished:bool=await _wait_serial(before_upload)
	_check(upload_finished,"非阻塞上传完成回调")
	var first=last_event.duplicate(true)
	_check(bool(first["ok"]) and int(first["code"])==200
		and str(first["result"].get("sha256",""))==_hash(story_v1)
		and int(first["result"].get("revision",0))==1,"首次上传成功返回版本与校验值",first)

	var conflict=await _call_cloud("upload",["story",story_v2,0])
	_check(not bool(conflict.get("ok",true)) and int(conflict.get("code",0))==409
		and bool(conflict.get("result",{}).get("conflict",false)),"旧基础版本上传遇到 409，不静默覆盖")
	var still_first=await _call_cloud("download",["story"])
	_check(bool(still_first.get("ok",false)) and still_first["result"].get("bytes",PackedByteArray())==story_v1,
		"冲突后云端仍保留旧版本")

	var daily_first=await _call_cloud("upload",["daily",daily_v1,0])
	_check(bool(daily_first.get("ok",false)) and int(daily_first.get("code",0))==200,"日常槽独立上传")
	var second=await _call_cloud("upload",["story",story_v2,1])
	_check(bool(second.get("ok",false)) and int(second["result"].get("revision",0))==2,"以正确基础版本上传第二版")

	var downloaded=await _call_cloud("download",["story"])
	_check(bool(downloaded.get("ok",false)) and int(downloaded["code"])==200
		and downloaded["result"].get("bytes",PackedByteArray())==story_v2
		and str(downloaded["result"].get("sha256",""))==_hash(story_v2)
		and int(downloaded["result"].get("revision",0))==2,"下载当前版本并校验字节")
	var fetched=await _call_cloud("fetch",["story"])
	_check(bool(fetched.get("ok",false)) and not fetched["result"].has("bytes")
		and str(fetched["result"].get("payload",""))==Marshalls.raw_to_base64(story_v2),"fetch 返回同结构信封")
	var history=await _call_cloud("list_history",["story"])
	var versions:Array=history.get("result",{}).get("versions",[])
	_check(bool(history.get("ok",false)) and versions.size()==2
		and int(versions[0].get("revision",0))==2 and int(versions[1].get("revision",0))==1,
		"最近历史按新在前列出",versions)
	var old_version=await _call_cloud("download",["story",1])
	_check(bool(old_version.get("ok",false)) and old_version["result"].get("bytes",PackedByteArray())==story_v1,
		"按版本号取回历史内容")
	var missing_version=await _call_cloud("fetch",["story",999])
	_check(not bool(missing_version.get("ok",true)) and int(missing_version.get("code",0))==404,
		"不存在历史版本返回 404")
	var daily_download=await _call_cloud("download",["daily"])
	_check(bool(daily_download.get("ok",false)) and daily_download["result"].get("bytes",PackedByteArray())==daily_v1,
		"日常槽下载不与故事槽混用")

	_check(cloud.configure(base_url,TOKEN_BAD),"切换为无效同步码用于认证测试")
	var unauthorized=await _call_cloud("fetch",["story"])
	_check(not bool(unauthorized.get("ok",true)) and int(unauthorized.get("code",0))==401,
		"无效同步码得到 401")
	_check(not cloud.last_error.contains(TOKEN_BAD) and not str(unauthorized).contains(TOKEN_BAD),
		"认证错误不回显个人同步码")
	_check(cloud.configure(base_url,TOKEN_GOOD),"恢复有效同步码")

	var before_rejects:int=int(server.request_count)
	var cross_upload=await _call_cloud("upload",["story",daily_v1,2])
	_check(not bool(cross_upload.get("ok",true)) and cross_upload.get("error",cloud.last_error)!="",
		"客户端上传前拒绝跨槽内容")
	var junk:= "not a config".to_utf8_buffer()
	var junk_upload=await _call_cloud("upload",["story",junk,2])
	_check(not bool(junk_upload.get("ok",true)),"客户端上传前拒绝非存档数据")
	var huge:=PackedByteArray()
	huge.resize(Transfer.MAX_CFG_BYTES+1)
	var huge_upload=await _call_cloud("upload",["story",huge,2])
	_check(not bool(huge_upload.get("ok",true)),"客户端上传前拒绝超过 2 MiB")
	_check(server.request_count==before_rejects,"被客户端拒绝的数据未发往网络")

	server.corrupt_sha=true
	var corrupt=await _call_cloud("download",["story"])
	_check(not bool(corrupt.get("ok",true)) and int(corrupt.get("code",0))==200
		and bool(corrupt.get("result",{}).get("invalid_response",false)),"下载时拒绝错误 SHA-256")
	server.corrupt_sha=false
	server.force_cross_slot=true
	var wrong_slot=await _call_cloud("download",["daily"])
	_check(not bool(wrong_slot.get("ok",true)),"下载时拒绝云端跨槽载荷")
	server.force_cross_slot=false

	var restore_target:=root_dir+"/restore_story.cfg"
	var restore_a:=root_dir+"/restore_story.auto_a.cfg"
	var restore_b:=root_dir+"/restore_story.auto_b.cfg"
	_write_save("story",restore_target,"restore_old_manual",now_ms-700)
	_write_save("story",restore_a,"restore_old_a",now_ms-600)
	_write_save("story",restore_b,"restore_old_b",now_ms-500)
	var backup_manual:=_read(restore_target)
	var backup_a:=_read(restore_a)
	var backup_b:=_read(restore_b)
	var restore_backup_root:=root_dir+"/cloud-backups"
	_check(transfer.restore_cloud("story",restore_target,restore_backup_root,downloaded["result"]),
		"云端下载结果可安全恢复",transfer.last_error)
	_check(_read(restore_target)==story_v2 and not _exists(restore_a) and not _exists(restore_b),
		"恢复写入目标并移走旧自动档")
	var backup_dir:=str(transfer.last_metadata.get("backup_dir",""))
	_check(FileAccess.file_exists(backup_dir+"/metadata.json")
		and _read(backup_dir+"/manual.cfg")==backup_manual
		and _read(backup_dir+"/auto_a.cfg")==backup_a
		and _read(backup_dir+"/auto_b.cfg")==backup_b,"云恢复前完整备份手动与双自动档")

	server.delay_frames=10
	var before_cancel:=event_serial
	_check(cloud.download("story",1) and cloud.busy,"慢响应请求在后台保持进行中")
	server.poll()
	await process_frame
	server.poll()
	await process_frame
	_check(cloud.busy,"等待网络期间主循环仍可继续")
	cloud.cancel()
	_check(event_serial==before_cancel+1 and action_cancelled(),"取消立即返回取消信号")
	await _drain(12)
	server.delay_frames=0
	var after_cancel=await _call_cloud("fetch",["story"])
	_check(bool(after_cancel.get("ok",false)),"取消后可重新发起请求")
	_check(not cloud.last_error.contains(TOKEN_GOOD),"正常完成或错误信息不含同步码")
	cloud.clear_auth()
	_check(cloud.sync_code.is_empty(),"clear_auth 清除同步码")

func action_cancelled()->bool:
	return str(last_event.get("action",""))=="cancel" \
		and bool(last_event.get("result",{}).get("cancelled",false))
