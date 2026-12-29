extends Node

signal cloud_finished(ok: bool,action: String,code: int,result: Dictionary)
signal error_changed(message: String)

const SaveTransfer=preload("res://snow_street/save_transfer.gd")
const MAX_CFG_BYTES:=SaveTransfer.MAX_CFG_BYTES
const MAX_RESPONSE_BYTES:=4*1024*1024
const MAX_JSON_INT:=9007199254740991
const REQUEST_TIMEOUT_SECONDS:=20.0
const SLOTS:=["daily","story"]

var _base_url: String=""
var _sync_code: String=""
var _active:=false
var _http: HTTPRequest
var _generation:=0
var _pending_action: String=""
var _pending_slot: String=""
var _pending_decode:=false
var _pending_expected_sha: String=""
var _pending_revision:=0
var world_paths:Array=[]
var _last_error: String=""
var _last_result: Dictionary={}
var _last_code:=0

var busy: bool:
	get:
		return _active

var last_error: String:
	get:
		return _last_error

var last_result: Dictionary:
	get:
		return _last_result

var last_code: int:
	get:
		return _last_code

var base_url: String:
	get:
		return _base_url
	set(value):
		if _active:
			_set_error("请先取消当前同步请求")
			return
		if value!=_base_url:_sync_code=""
		if value.is_empty():
			_base_url=""
			if not _active and _sync_code.is_empty():
				_set_error("")
		elif is_valid_base_url(value):
			_base_url=value
			if not _sync_code.is_empty():
				_set_error("")
		else:
			_set_error("云服务地址无效，只允许不带末尾斜杠的 HTTPS 或本机 127.0.0.1 HTTP")

var sync_code: String:
	get:
		return _sync_code
	set(value):
		if _active:
			_set_error("请先取消当前同步请求")
			return
		if value.is_empty():
			_sync_code=""
			if not _active and _base_url.is_empty():
				_set_error("")
		elif _valid_sync_code(value):
			_sync_code=value.to_lower()
			if not _base_url.is_empty():
				_set_error("")
		else:
			_set_error("个人同步码必须是 64 位十六进制")

static func _hex_code(code: int)->bool:
	return (code>=48 and code<=57) or (code>=65 and code<=70) or (code>=97 and code<=102)

static func _valid_sync_code(code: String)->bool:
	if code.length()!=64:
		return false
	for i in 64:
		if not _hex_code(code.unicode_at(i)):
			return false
	return true

static func _valid_port(text: String)->bool:
	if text.is_empty() or text.length()>5:
		return false
	for i in text.length():
		var code:=text.unicode_at(i)
		if code<48 or code>57:
			return false
	var port:=int(text)
	return port>=1 and port<=65535

static func _valid_https_host(host: String)->bool:
	if host.is_empty() or host.length()>253:
		return false
	var labels:=host.split(".",true)
	for label in labels:
		if label.is_empty() or label.length()>63:
			return false
		if label.begins_with("-") or label.ends_with("-"):
			return false
		for i in label.length():
			var code:=label.unicode_at(i)
			if (code>=48 and code<=57) or (code>=65 and code<=90) or (code>=97 and code<=122) or code==45:
				continue
			return false
	return true

static func _valid_path(path: String)->bool:
	if path.is_empty():
		return true
	if not path.begins_with("/") or path.ends_with("/"):
		return false
	var i:=0
	while i<path.length():
		var code:=path.unicode_at(i)
		if (code>=48 and code<=57) or (code>=65 and code<=90) or (code>=97 and code<=122):
			i+=1
			continue
		if code==47 or code==45 or code==46 or code==95 or code==126:
			i+=1
			continue
		if code==37:
			if i+2>=path.length() or not _hex_code(path.unicode_at(i+1)) or not _hex_code(path.unicode_at(i+2)):
				return false
			i+=3
			continue
		return false
	return true

static func is_valid_base_url(url: String)->bool:
	if url.is_empty() or url.length()>2048 or url.ends_with("/"):
		return false
	for i in url.length():
		var code:=url.unicode_at(i)
		if code<=32 or code>=127:
			return false
	var https:=url.begins_with("https://")
	var local_http:=url.begins_with("http://")
	if not https and not local_http:
		return false
	var scheme_end:=8 if https else 7
	var rest:=url.substr(scheme_end)
	if rest.is_empty():
		return false
	var slash:=rest.find("/")
	var authority:=rest if slash<0 else rest.substr(0,slash)
	var path:="" if slash<0 else rest.substr(slash)
	if authority.is_empty() or authority.contains("@") or authority.contains("\\"):
		return false
	var colon:=authority.find(":")
	var host:=authority
	if colon>=0:
		if authority.find(":",colon+1)>=0:
			return false
		host=authority.substr(0,colon)
		if not _valid_port(authority.substr(colon+1)):
			return false
	if local_http:
		if host!="127.0.0.1":
			return false
	elif not _valid_https_host(host):
		return false
	return _valid_path(path)

static func is_valid_sync_code(code: String)->bool:
	return _valid_sync_code(code)

static func is_valid_slot(slot: String)->bool:
	return slot=="daily" or slot=="story"

func configure(url: String, code: String)->bool:
	if _active:
		_set_error("请先取消当前同步请求")
		return false
	_sync_code=""
	_base_url=""
	_reset_result()
	if not is_valid_base_url(url):
		_set_error("云服务地址无效，只允许不带末尾斜杠的 HTTPS 或本机 127.0.0.1 HTTP")
		return false
	if not _valid_sync_code(code):
		_set_error("个人同步码必须是 64 位十六进制")
		return false
	_base_url=url
	_sync_code=code.to_lower()
	_set_error("")
	return true

func clear_auth()->void:
	_sync_code=""
	if not _active:
		_reset_result()
		_set_error("")

func _set_error(message: String)->void:
	if _last_error==message:
		return
	_last_error=message
	error_changed.emit(_last_error)

func _reset_result()->void:
	_last_result={}
	_last_code=0

func _reject(action: String,message: String,result: Dictionary={})->bool:
	var packed:=result.duplicate(true)
	packed["error"]=message
	_active=false
	_pending_action=""
	_pending_slot=""
	_pending_decode=false
	_pending_expected_sha=""
	_last_code=0
	_last_result=packed
	_set_error(message)
	cloud_finished.emit(false,action,0,packed)
	return false

func _complete(ok: bool,action: String,code: int,result: Dictionary,message: String)->void:
	_active=false
	_pending_action=""
	_pending_slot=""
	_pending_decode=false
	_pending_expected_sha=""
	_http=null
	_last_code=code
	_last_result=result.duplicate(true)
	_set_error(message)
	cloud_finished.emit(ok,action,code,_last_result.duplicate(true))

func _new_http(gen: int)->HTTPRequest:
	var request:=HTTPRequest.new()
	request.name="CloudSaveHTTP%d" % gen
	request.timeout=REQUEST_TIMEOUT_SECONDS
	request.max_redirects=0
	request.body_size_limit=MAX_RESPONSE_BYTES
	request.accept_gzip=false
	request.use_threads=false
	add_child(request)
	request.request_completed.connect(_on_request_completed.bind(request,gen),CONNECT_ONE_SHOT)
	return request

func _headers(put: bool)->PackedStringArray:
	var headers:=PackedStringArray([
		"Authorization: Bearer "+_sync_code,
		"Accept: application/json",
	])
	if put:
		headers.append("Content-Type: application/json")
	return headers

func _can_start(action: String)->bool:
	if _active:
		# 第二次按下不能更改上一次请求的槽位、回执或取消状态。
		_set_error("已有同步请求正在进行")
		return false
	if not is_valid_base_url(_base_url) or not _valid_sync_code(_sync_code):
		return _reject(action,"请先填写有效的云服务地址和个人同步码")
	return true

func _endpoint(slot: String,tail: String="")->String:
	return _base_url+"/v1/"+slot+tail

func _start_request(action: String,slot: String,url: String,method: int,body: PackedByteArray,
		put: bool,decode_payload: bool,expected_sha: String,expected_revision:=0)->bool:
	_reset_result()
	_generation+=1
	var gen:=_generation
	var request:=_new_http(gen)
	var err:=request.request_raw(url,_headers(put),method,body)
	if err!=OK:
		request.cancel_request()
		request.queue_free()
		return _reject(action,"无法发起网络请求")
	_http=request
	_active=true
	_pending_action=action
	_pending_slot=slot
	_pending_decode=decode_payload
	_pending_expected_sha=expected_sha
	_pending_revision=expected_revision
	_set_error("")
	return true

func fetch(slot: String,revision: int=0)->bool:
	if not _can_start("fetch"):
		return false
	if not is_valid_slot(slot):
		return _reject("fetch","未知存档槽",{"slot":slot})
	if revision<0 or revision>MAX_JSON_INT:
		return _reject("fetch","历史版本号无效",{"slot":slot})
	var tail: String="" if revision==0 else "/%d" % revision
	return _start_request("fetch",slot,_endpoint(slot,tail),HTTPClient.METHOD_GET,
		PackedByteArray(),false,false,"",revision)

func download(slot: String,revision: int=0)->bool:
	if not _can_start("download"):
		return false
	if not is_valid_slot(slot):
		return _reject("download","未知存档槽",{"slot":slot})
	if revision<0 or revision>MAX_JSON_INT:
		return _reject("download","历史版本号无效",{"slot":slot})
	var tail: String="" if revision==0 else "/%d" % revision
	return _start_request("download",slot,_endpoint(slot,tail),HTTPClient.METHOD_GET,
		PackedByteArray(),false,true,"",revision)

func list_history(slot: String)->bool:
	if not _can_start("history"):
		return false
	if not is_valid_slot(slot):
		return _reject("history","未知存档槽",{"slot":slot})
	return _start_request("history",slot,_endpoint(slot,"/history"),HTTPClient.METHOD_GET,
		PackedByteArray(),false,false,"")

func upload(slot: String,raw_bytes: PackedByteArray,base_revision: int)->bool:
	if not _can_start("upload"):
		return false
	if not is_valid_slot(slot):
		return _reject("upload","未知存档槽",{"slot":slot})
	if base_revision<0 or base_revision>=MAX_JSON_INT:
		return _reject("upload","基础版本号无效",{"slot":slot})
	if raw_bytes.is_empty() or raw_bytes.size()>MAX_CFG_BYTES:
		return _reject("upload","只允许上传不超过 2 MiB 的单份生活存档",{"slot":slot})
	var validator:=SaveTransfer.new()
	validator.world_paths=world_paths
	var verified:=validator.decode_and_validate(raw_bytes,slot)
	if verified.is_empty():
		return _reject("upload",validator.last_error,{"slot":slot})
	var digest:=str(verified["sha256"])
	var envelope:={
		"base_revision":base_revision,
		"payload":Marshalls.raw_to_base64(raw_bytes),
		"sha256":digest,
	}
	var body:=JSON.stringify(envelope).to_utf8_buffer()
	return _start_request("upload",slot,_endpoint(slot),HTTPClient.METHOD_PUT,
		body,true,false,digest,base_revision+1)

func cancel()->void:
	if not _active:
		return
	var action:=_pending_action
	var request:=_http
	_http=null
	_generation+=1
	_active=false
	_pending_action=""
	_pending_slot=""
	_pending_decode=false
	_pending_expected_sha=""
	if is_instance_valid(request):
		request.cancel_request()
		request.queue_free()
	_last_code=0
	_last_result={"cancelled":true,"action":action}
	_set_error("已取消同步请求")
	cloud_finished.emit(false,"cancel",0,_last_result.duplicate(true))

func _exit_tree()->void:
	if is_instance_valid(_http):
		_http.cancel_request()
	_generation+=1
	_active=false
	_http=null
	_sync_code=""
	_reset_result()

static func _json_int(value: Variant,minimum: int)->int:
	var number:=0
	if value is int:
		number=int(value)
	elif value is float:
		if not is_finite(float(value)) or floorf(float(value))!=float(value):
			return -1
		if absf(float(value))>float(MAX_JSON_INT):
			return -1
		number=int(value)
	else:
		return -1
	return number if number>=minimum and number<=MAX_JSON_INT else -1

static func _parse_json_object(body: PackedByteArray)->Dictionary:
	if body.is_empty() or body.size()>MAX_RESPONSE_BYTES:
		return {}
	var text:=SaveTransfer._safe_utf8(body)
	if text.is_empty():
		return {}
	var parser:=JSON.new()
	if parser.parse(text)!=OK or not parser.data is Dictionary:
		return {}
	return parser.data

static func _strict_base64(text: String)->PackedByteArray:
	if text.is_empty() or text.length()%4!=0:
		return PackedByteArray()
	var padding:=0
	if text.ends_with("=="):
		padding=2
	elif text.ends_with("="):
		padding=1
	var limit:=text.length()-padding
	for i in limit:
		var code:=text.unicode_at(i)
		var ok:=(code>=48 and code<=57) or (code>=65 and code<=90) or (code>=97 and code<=122) or code==43 or code==47
		if not ok:
			return PackedByteArray()
	for i in range(limit,text.length()):
		if text.unicode_at(i)!=61:
			return PackedByteArray()
	var raw:=Marshalls.base64_to_raw(text)
	if raw.is_empty() or raw.size()>MAX_CFG_BYTES:
		return PackedByteArray()
	if Marshalls.raw_to_base64(raw)!=text:
		return PackedByteArray()
	return raw

func _decode_save_record(root: Dictionary,slot: String)->Dictionary:
	if root.size()!=4 or not root.has_all(["revision","updated","payload","sha256"]):
		return {"ok":false,"error":"云端存档结构无效"}
	var revision:=_json_int(root["revision"],1)
	var updated:=_json_int(root["updated"],0)
	if revision<0 or updated<0:
		return {"ok":false,"error":"云端版本或时间无效"}
	var payload:Variant=root["payload"]
	var sha_value:Variant=root["sha256"]
	if not payload is String or not sha_value is String:
		return {"ok":false,"error":"云端存档字段类型无效"}
	if not SaveTransfer.is_sha256_hex(sha_value):
		return {"ok":false,"error":"云端校验值格式无效"}
	var raw:=_strict_base64(payload)
	if raw.is_empty():
		return {"ok":false,"error":"云端存档编码损坏或超过 2 MiB"}
	var digest:=SaveTransfer.sha256_hex(raw)
	if digest.is_empty() or digest!=(sha_value as String).to_lower():
		return {"ok":false,"error":"云端存档校验值不匹配"}
	var validator:=SaveTransfer.new()
	validator.world_paths=world_paths
	var safe:=validator.decode_and_validate(raw,slot,digest)
	if safe.is_empty():
		return {"ok":false,"error":"云端内容不是该槽位的生活存档"}
	return {"ok":true,"revision":revision,"updated":updated,"sha256":digest,
		"payload":payload,"bytes":raw,"slot":slot}

func _decode_upload_reply(root: Dictionary,expected_sha: String)->Dictionary:
	if root.size()!=3 or not root.has_all(["revision","updated","sha256"]):
		return {"ok":false,"error":"上传回执结构无效"}
	var revision:=_json_int(root["revision"],1)
	var updated:=_json_int(root["updated"],0)
	var sha_value:Variant=root["sha256"]
	if revision<0 or updated<0 or not sha_value is String:
		return {"ok":false,"error":"上传回执字段无效"}
	var digest:=str(sha_value).to_lower()
	if not SaveTransfer.is_sha256_hex(digest) or digest!=expected_sha:
		return {"ok":false,"error":"上传回执校验值不匹配"}
	return {"ok":true,"revision":revision,"updated":updated,"sha256":digest}

func _decode_history(root: Dictionary)->Dictionary:
	if root.size()!=1 or not root.has("versions") or not root["versions"] is Array:
		return {"ok":false,"error":"历史列表结构无效"}
	var source:Array=root["versions"]
	if source.size()>20:return {"ok":false,"error":"历史版本数量异常"}
	var versions:Array[Dictionary]=[]
	var previous:=MAX_JSON_INT+1
	for item in source:
		if not item is Dictionary:
			return {"ok":false,"error":"历史版本项无效"}
		var row:Dictionary=item
		if row.size()!=3 or not row.has_all(["revision","updated","sha256"]):
			return {"ok":false,"error":"历史版本项结构无效"}
		var revision:=_json_int(row["revision"],1)
		var updated:=_json_int(row["updated"],0)
		var sha_value:Variant=row["sha256"]
		if revision<0 or updated<0 or not sha_value is String:
			return {"ok":false,"error":"历史版本字段无效"}
		var digest:=str(sha_value).to_lower()
		if not SaveTransfer.is_sha256_hex(digest) or revision>=previous:
			return {"ok":false,"error":"历史版本顺序或校验值无效"}
		previous=revision
		versions.append({"revision":revision,"updated":updated,"sha256":digest})
	return {"ok":true,"versions":versions}

func _on_request_completed(result: int,response_code: int,_headers: PackedStringArray,
		body: PackedByteArray,sender: HTTPRequest,gen: int)->void:
	if is_instance_valid(sender):
		sender.queue_free()
	if not _active or gen!=_generation or sender!=_http:
		return
	var action:=_pending_action
	var slot:=_pending_slot
	var decode_payload:=_pending_decode
	var expected_sha:=_pending_expected_sha
	var expected_revision:=_pending_revision
	if result!=HTTPRequest.RESULT_SUCCESS:
		_complete(false,action,0,{"transport_result":result},"网络连接失败（%d）" % result)
		return
	if response_code==401:
		_complete(false,action,response_code,{"auth_invalid":true},"个人同步码无效")
		return
	if response_code==409:
		_complete(false,action,response_code,{"conflict":true,"slot":slot},"云端已有更新版本，未覆盖")
		return
	if response_code==404:
		_complete(false,action,response_code,{"not_found":true,"slot":slot},"云端没有这份存档")
		return
	if response_code!=200:
		_complete(false,action,response_code,{"http_status":response_code},"云端请求失败（%d）" % response_code)
		return
	var root:=_parse_json_object(body)
	if root.is_empty():
		_complete(false,action,response_code,{"invalid_response":true},"云端返回了无法识别的 JSON")
		return
	match action:
		"upload":
			var uploaded:=_decode_upload_reply(root,expected_sha)
			if uploaded.get("ok",false) and uploaded.revision!=expected_revision:
				uploaded={"ok":false,"error":"上传回执版本不符，请重新查看云端进度"}
			if not uploaded.get("ok",false):
				_complete(false,action,response_code,{"invalid_response":true},str(uploaded.get("error","上传回执无效")))
				return
			uploaded.erase("ok")
			uploaded["slot"]=slot
			_complete(true,action,response_code,uploaded,"")
		"history":
			var history:=_decode_history(root)
			if not history.get("ok",false):
				_complete(false,action,response_code,{"invalid_response":true},str(history.get("error","历史列表无效")))
				return
			var versions:Array=history["versions"]
			_complete(true,action,response_code,{"slot":slot,"versions":versions},"")
		"fetch","download":
			var record:=_decode_save_record(root,slot)
			if record.get("ok",false) and expected_revision!=0 and record.revision!=expected_revision:
				record={"ok":false,"error":"收到的进度与所选版本不符，未恢复"}
			if not record.get("ok",false):
				_complete(false,action,response_code,{"invalid_response":true},str(record.get("error","云端存档无效")))
				return
			if action=="download" or decode_payload:
				_complete(true,action,response_code,record,"")
			else:
				record.erase("bytes")
				_complete(true,action,response_code,record,"")
