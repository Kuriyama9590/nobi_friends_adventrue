extends RefCounted

const SaveStore=preload("res://snow_street/save_store.gd")
const LifeState=preload("res://snow_street/life_state.gd")

const Payload=preload("res://snow_street/save_payload.gd")
const MAX_CFG_BYTES:=2*1024*1024
const MAX_BACKUP_FILE_BYTES:=16*1024*1024
const MAX_PARSE_DEPTH:=Payload.MAX_DEPTH
const MAX_PARSE_NODES:=Payload.MAX_NODES
const SLOTS:=["daily","story"]
const BACKUP_DIR:=".snow_cloud_backups"
const SAVE_EPOCH_MIN:=946684800000
const SAVE_EPOCH_MAX:=4102444800000
const SAVED_FUTURE_SKEW_MS:=86400000
const MAX_SAVE_REV:=1000000000000
const LOCK_WAIT_MS:=600
const SOURCES:=["manual","auto_a","auto_b"]
const PENDING_SUFFIX:=SaveStore.RESTORE_SUFFIX
const ALLOWED_KEYS:=[
	"version","shop_plan","month","year","days","story_log","teams","saved_teams",
	"selected","people","minutes","date","time","done","book","tree_on","dirt",
	"dirty_dishes","story_seen","greetings","meeting","story","bag","arcade",
	"saved_ms","save_rev","arriving",
]

var last_error: String=""
var last_metadata: Dictionary={}
var _sequence:=0
var world_paths:Array=[]

static func is_valid_slot(slot: String)->bool:
	return slot=="daily" or slot=="story"

static func is_sha256_hex(text: String)->bool:
	if text.length()!=64:
		return false
	for i in 64:
		var code:=text.unicode_at(i)
		if code>=48 and code<=57:
			continue
		if code>=65 and code<=70:
			continue
		if code>=97 and code<=102:
			continue
		return false
	return true

static func path_slot(path: String)->String:
	var name:=path.get_file().to_lower()
	return "daily" if name.ends_with(".daily.cfg") or name.contains(".daily.auto_") else "story"

static func path_matches_slot(path: String, slot: String)->bool:
	return is_valid_slot(slot) and path_slot(path)==slot

static func auto_paths(manual_path: String)->Array[String]:
	var base:=manual_path.get_basename()
	return [base+".auto_a.cfg",base+".auto_b.cfg"]

static func sha256_hex(bytes: PackedByteArray)->String:
	var hashing:=HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256)!=OK:
		return ""
	if not bytes.is_empty() and hashing.update(bytes)!=OK:
		return ""
	return hashing.finish().hex_encode()

static func _absolute(path: String)->String:
	if path.begins_with("user://") or path.begins_with("res://"):
		return ProjectSettings.globalize_path(path).replace("\\","/")
	return path.replace("\\","/")

static func _pid()->int:
	return 0 if OS.has_feature("web") else OS.get_process_id()

static func _is_plain_absolute(path: String)->bool:
	return _absolute(path).is_absolute_path() and path.get_file().strip_edges()!=""

static func _manual_target(path:String,slot:String)->bool:
	var leaf:=_absolute(path).get_file().to_lower()
	return _is_plain_absolute(path) and path_matches_slot(path,slot) and leaf.ends_with(".cfg") \
		and not leaf.ends_with(".auto_a.cfg") and not leaf.ends_with(".auto_b.cfg")

static func _same_path(a: String, b: String)->bool:
	return _absolute(a).simplify_path().to_lower()==_absolute(b).simplify_path().to_lower()

func _fail(message: String, metadata: Dictionary={})->bool:
	last_error=message
	last_metadata=metadata
	return false

func _ok(metadata: Dictionary)->bool:
	last_error=""
	last_metadata=metadata
	return true

static func _read_file_bounded(path: String, limit: int, allow_empty:=false)->Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:
		return {"ok":false,"error":"文件不存在或打不开"}
	var length:=file.get_length()
	if length<0 or (length==0 and not allow_empty):
		return {"ok":false,"error":"文件为空或无法读取"}
	if length>limit:
		return {"ok":false,"error":"文件超过大小上限"}
	var bytes:=file.get_buffer(length) if length>0 else PackedByteArray()
	var complete:=bytes.size()==length and file.get_length()==length and file.get_error()==OK
	file.close()
	if not complete:
		return {"ok":false,"error":"文件没有完整读出"}
	return {"ok":true,"bytes":bytes}

static func _write_file_exact(path: String, bytes: PackedByteArray)->bool:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		return false
	if not bytes.is_empty():
		file.store_buffer(bytes)
	file.flush()
	var complete:=file.get_error()==OK
	file.close()
	var check:=_read_file_bounded(path,bytes.size(),true)
	return complete and check.get("ok",false) and check.bytes==bytes

static func _write_atomic(path: String, bytes: PackedByteArray)->bool:
	if not _is_plain_absolute(path):
		return false
	var target:=_absolute(path)
	if not DirAccess.dir_exists_absolute(target.get_base_dir()):
		return false
	var temp:=target+".cloud.part.%d.%d" % [_pid(),Time.get_ticks_usec()]
	if FileAccess.file_exists(temp) or DirAccess.dir_exists_absolute(temp):
		return false
	if not _write_file_exact(temp,bytes):
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp,target)!=OK:
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
		return false
	return FileAccess.file_exists(target) and FileAccess.get_file_as_bytes(target)==bytes

static func _valid_utf8(bytes: PackedByteArray)->bool:
	var i:=0
	while i<bytes.size():
		var first:int=bytes[i]
		var extra:=0
		if first<=127:
			extra=0
		elif first>=194 and first<=223:
			extra=1
		elif first>=224 and first<=239:
			extra=2
		elif first>=240 and first<=244:
			extra=3
		else:
			return false
		if i+extra>=bytes.size():
			return false
		for offset in range(1,extra+1):
			if int(bytes[i+offset])<128 or int(bytes[i+offset])>191:
				return false
		if first==224 and int(bytes[i+1])<160:
			return false
		if first==237 and int(bytes[i+1])>159:
			return false
		if first==240 and int(bytes[i+1])<144:
			return false
		if first==244 and int(bytes[i+1])>143:
			return false
		i+=extra+1
	return true

static func _safe_utf8(bytes: PackedByteArray)->String:
	if not _valid_utf8(bytes):
		return ""
	var text:=bytes.get_string_from_utf8()
	if text.to_utf8_buffer()!=bytes:
		return ""
	return text

func _validate_internal(bytes: PackedByteArray, expected_slot: String, expected_sha256: String)->Dictionary:
	if not is_valid_slot(expected_slot):
		return {"ok":false,"error":"未知存档槽"}
	if bytes.is_empty():
		return {"ok":false,"error":"存档内容为空"}
	if bytes.size()>MAX_CFG_BYTES:
		return {"ok":false,"error":"存档超过 2 MiB 上限"}
	var digest:=sha256_hex(bytes)
	if digest.is_empty():
		return {"ok":false,"error":"无法计算存档校验值"}
	if not expected_sha256.is_empty():
		if not is_sha256_hex(expected_sha256):
			return {"ok":false,"error":"校验值格式无效"}
		if digest!=expected_sha256.to_lower():
			return {"ok":false,"error":"存档校验值不匹配"}
	var text:=_safe_utf8(bytes)
	if text.is_empty():
		return {"ok":false,"error":"存档不是有效 UTF-8"}
	var values:=Payload.new().parse(text,ALLOWED_KEYS)
	if values.is_empty():
		return {"ok":false,"error":"存档语法、字段或数据类型无效"}
	if not values.get("version") is int or values.version not in [1,2]:
		return {"ok":false,"error":"存档版本无效"}
	var version:int=values.version
	if not values.get("saved_ms",0) is int or values.get("saved_ms",0)<0 \
			or not values.get("save_rev",0) is int or values.get("save_rev",0)<0 or values.get("save_rev",0)>MAX_SAVE_REV \
			or not values.get("arriving",false) is bool or not values.get("story_log",[]) is Array:
		return {"ok":false,"error":"存档附加字段无效"}
	# 严格语法通过后，直接解析无损往返过的原文。验证不依赖磁盘临时目录，
	# 空间不足不能被误判为存档损坏。迁移使用独立配置，原始预览内容保持不变。
	var cfg:=ConfigFile.new()
	if cfg.parse(text)!=OK or not Payload.matches_config(values,cfg):
		return {"ok":false,"error":"原始存档解析不一致"}
	var probe:=ConfigFile.new()
	for key in values:probe.set_value("life",key,values[key])
	var sim:=LifeState.new(world_paths if not world_paths.is_empty() else [[-120,-120,120,120]])
	if not sim.read_config(probe):
		return {"ok":false,"error":"存档未通过生活状态完整校验"}
	var actual_slot:="daily" if sim.days.tale.key=="daily" else "story"
	if actual_slot!=expected_slot:
		return {"ok":false,"error":"存档槽位不匹配，已拒绝跨档"}
	var saved_ms:int=values.get("saved_ms",0)
	var save_rev:int=values.get("save_rev",0)
	return {
		"ok":true,
		"slot":actual_slot,
		"sha256":digest,
		"size":bytes.size(),
		"bytes":bytes,
		"cfg":cfg,
		"version":version,
		"saved_ms":saved_ms,
		"save_rev":save_rev,
		"coins":sim.bag.money,
		"year":sim.year,
		"month":sim.month,
		"day":sim.date,
		"minutes":sim.minutes,
		"hero":sim.selected,
		"zone":sim.actor().zone,
		"chapter":sim.days.tale.key,
	}

func decode_and_validate(bytes: PackedByteArray, expected_slot: String, expected_sha256: String = "") -> Dictionary:
	var decoded:=_validate_internal(bytes,expected_slot,expected_sha256)
	if not decoded.get("ok",false):
		_fail(str(decoded.get("error","存档验证失败")))
		return {}
	last_error=""
	last_metadata=decoded.duplicate()
	last_metadata.erase("cfg")
	return decoded

func encode_local_cfg(path: String, slot: String = "") -> PackedByteArray:
	last_error=""
	last_metadata={}
	var expected:=slot
	if expected.is_empty():
		expected=path_slot(path)
	if not is_valid_slot(expected):
		_fail("未知存档槽")
		return PackedByteArray()
	if not path_matches_slot(path,expected):
		_fail("路径与存档槽不匹配")
		return PackedByteArray()
	var loaded:=_read_file_bounded(path,MAX_CFG_BYTES)
	if not loaded.get("ok",false):
		_fail(str(loaded.get("error","读取存档失败")))
		return PackedByteArray()
	var bytes: PackedByteArray=loaded["bytes"]
	var decoded:=_validate_internal(bytes,expected,"")
	if not decoded.get("ok",false):
		_fail(str(decoded.get("error","存档验证失败")))
		return PackedByteArray()
	last_metadata=decoded.duplicate()
	last_metadata.erase("cfg")
	return bytes

func prepare_upload(slot: String, manual_path: String) -> Dictionary:
	var latest:=latest_local_progress(slot,manual_path)
	if latest.is_empty():
		return {}
	var verified:=decode_and_validate(latest["bytes"],slot,str(latest.get("sha256","")))
	if verified.is_empty():
		return {}
	var metadata:=verified.duplicate()
	metadata.erase("cfg")
	metadata["path"]=latest["path"]
	metadata["source"]=latest.get("source","")
	metadata["mtime"]=int(latest.get("mtime",0))
	metadata["skipped"]=latest["skipped"]
	last_metadata=metadata
	return metadata

func _valid_saved_ms(saved_ms: int, _modified_ms: int)->int:
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	if saved_ms<SAVE_EPOCH_MIN or saved_ms>SAVE_EPOCH_MAX:
		return 0
	if saved_ms>now_ms+SAVED_FUTURE_SKEW_MS:
		return 0
	return saved_ms

func _candidate_time(path: String, metadata: Dictionary)->int:
	var modified:=0
	if FileAccess.file_exists(path):
		modified=FileAccess.get_modified_time(path)*1000
	var saved:=_valid_saved_ms(int(metadata.get("saved_ms",0)),modified)
	return saved if saved>0 else modified

func _newer_candidate(a: Dictionary, b: Dictionary)->bool:
	var ra:=int(a.get("save_rev",0))
	var rb:=int(b.get("save_rev",0))
	if ra>0 and rb>0 and ra!=rb:
		return ra>rb
	return int(a.get("sort_time",0))>int(b.get("sort_time",0))

func latest_local_progress(slot: String, manual_path: String) -> Dictionary:
	last_error=""
	last_metadata={}
	if not is_valid_slot(slot):
		_fail("未知存档槽")
		return {}
	if not path_matches_slot(manual_path,slot):
		_fail("路径与存档槽不匹配")
		return {}
	var paths:Array[String]=[manual_path]
	paths.append_array(auto_paths(manual_path))
	var candidates:Array[Dictionary]=[]
	var problems:Array[String]=[]
	for i in paths.size():
		var path:=paths[i]
		var state:=_state(_absolute(path),false)
		if state==SaveStore.ABSENT:
			continue
		if state==SaveStore.UNREADABLE:
			problems.append("档案不可读")
			continue
		var loaded:=_read_file_bounded(path,MAX_CFG_BYTES)
		if not loaded.get("ok",false):
			problems.append(str(loaded.get("error","读取失败")))
			continue
		var bytes: PackedByteArray=loaded["bytes"]
		var verified:=_validate_internal(bytes,slot,"")
		if not verified.get("ok",false):
			problems.append(str(verified.get("error","校验失败")))
			continue
		# 只过滤主动选择的本机候选。三格原件仍按原指纹备份，明确选中的导入和撤回照旧验档。
		if i>0 and SaveStore.auto_held(path,verified.sha256):
			problems.append("外部变动的自动档已保留")
			continue
		var metadata:=verified.duplicate()
		metadata.erase("cfg")
		metadata["path"]=path
		metadata["source"]=SOURCES[i]
		metadata["mtime"]=FileAccess.get_modified_time(path)*1000
		metadata["sort_time"]=_candidate_time(path,metadata)
		candidates.append(metadata)
	if candidates.is_empty():
		_fail("没有可用的本地进度"+(("："+problems.back()) if not problems.is_empty() else ""))
		return {}
	var best:Dictionary=candidates[0]
	for i in range(1,candidates.size()):
		if _newer_candidate(candidates[i],best):
			best=candidates[i]
	best["skipped"]=not problems.is_empty()
	last_error=""
	last_metadata=best.duplicate()
	last_metadata.erase("bytes")
	return best

func export_file(source_path: String, dest_path: String, slot: String) -> bool:
	last_error=""
	last_metadata={}
	if not _is_plain_absolute(dest_path):
		_fail("导出目标路径无效")
		return false
	var bytes:=encode_local_cfg(source_path,slot)
	if bytes.is_empty():
		return false
	if _same_path(source_path,dest_path):
		return _ok({"slot":slot,"sha256":sha256_hex(bytes),"size":bytes.size(),"path":dest_path,"exported":true})
	var parent:=_absolute(dest_path).get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		_fail("导出目标目录不存在")
		return false
	if not _write_atomic(dest_path,bytes):
		_fail("导出写入失败")
		return false
	return _ok({"slot":slot,"sha256":sha256_hex(bytes),"size":bytes.size(),"path":dest_path,"exported":true})

## 恢复前的备份文件名不含家庭名。以已预览的实际内容和摘要判定槽位，禁止覆盖。
func export_preview(data:Dictionary,dest_path:String,slot:String)->bool:
	if not _is_plain_absolute(dest_path) or _state(_absolute(dest_path))!=SaveStore.ABSENT:
		return _fail("请使用一个尚未使用的文件名")
	if not data.get("bytes") is PackedByteArray or not data.get("sha256") is String \
			or not _validate_internal(data.bytes,slot,data.sha256).get("ok",false):
		return _fail("不能确认这份进度，未导出")
	if not _write_atomic(dest_path,data.bytes):
		return _fail("导出写入失败")
	return _ok({"slot":slot,"sha256":data.sha256,"size":data.bytes.size(),"path":dest_path,"exported":true})

func import_file(source_path:String,dest_path:String,slot:String,backup_root:String="",expected:Dictionary={})->bool:
	var loaded:=_read_file_bounded(source_path,MAX_CFG_BYTES)
	if not loaded.get("ok",false):
		return _fail(loaded.error)
	return _install(slot,dest_path,loaded.bytes,backup_root,expected,{"source":"import","imported":true},
		"",_same_path(source_path,dest_path))

func restore_cloud(slot:String,local_path:String,backup_root:String,cloud_result:Dictionary,expected:Dictionary={})->bool:
	if cloud_result.get("slot",slot)!=slot:
		return _fail("云端结果槽位与恢复目标不匹配")
	var raw:Variant=cloud_result.get("bytes")
	var digest:Variant=cloud_result.get("sha256","")
	if not raw is PackedByteArray or not digest is String or not is_sha256_hex(digest):
		return _fail("云端结果缺少存档字节或校验值")
	var context:={"source":"cloud"}
	for key in ["revision","updated"]:
		if cloud_result.get(key) is int:
			context[key]=cloud_result[key]
	return _install(slot,local_path,raw,backup_root,expected,context,digest)

func safe_write_bytes(slot:String,local_path:String,raw_bytes:PackedByteArray,
		backup_root:String="",expected:Dictionary={})->bool:
	return _install(slot,local_path,raw_bytes,backup_root,expected,{"source":"write"})

static func _paths(target:String)->Array[String]:
	var paths:Array[String]=[target]
	paths.append_array(auto_paths(target))
	return paths

static func _linked(path:String)->bool:
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
		return false
	var parent:=DirAccess.open(path.get_base_dir())
	return parent!=null and parent.is_link(path.get_file())

static func _state(path:String,hash_content:=true)->String:
	var dir:=DirAccess.open(path.get_base_dir())
	if dir==null or dir.dir_exists(path.get_file()):
		return SaveStore.UNREADABLE
	if not FileAccess.file_exists(path):
		# Windows 文件被独占时，单用 file_exists 可能将打不开误当作缺失。
		dir.include_hidden=true
		if dir.list_dir_begin()!=OK:
			return SaveStore.UNREADABLE
		var leaf:=dir.get_next()
		while not leaf.is_empty():
			if leaf==path.get_file() or (OS.get_name()=="Windows" and leaf.nocasecmp_to(path.get_file())==0):
				return SaveStore.UNREADABLE
			leaf=dir.get_next()
		return SaveStore.ABSENT
	if dir.is_link(path.get_file()):
		return SaveStore.UNREADABLE
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>MAX_BACKUP_FILE_BYTES:
		return SaveStore.UNREADABLE
	file.close()
	if not hash_content:
		return "present"
	var digest:=FileAccess.get_sha256(path)
	return digest if is_sha256_hex(digest) else SaveStore.UNREADABLE

static func _snapshot(target:String)->Dictionary:
	var paths:=_paths(target)
	var result:={}
	for i in SOURCES.size():
		var state:=_state(paths[i])
		if state==SaveStore.UNREADABLE:
			return {}
		result[SOURCES[i]]=state
	return result

func fingerprints(manual_path:String)->Dictionary:
	last_metadata={}
	last_error=""
	if not _manual_target(manual_path,path_slot(manual_path)):
		_fail("请提供手动档路径")
		return {}
	var result:=_snapshot(_absolute(manual_path))
	if result.is_empty():
		_fail("手动档或自动档不可读，暂时无法确认本机进度")
	return result

static func _root(target:String)->String:
	return target.get_base_dir().path_join(BACKUP_DIR)

static func _pending(target:String)->bool:
	# 同名文件、损坏目录、断链或父目录无法列举，都不能证明事务已经结束。
	return _state(target+PENDING_SUFFIX,false)!=SaveStore.ABSENT

func journal_exists(manual_path:String)->bool:
	return _pending(_absolute(manual_path))

## 仅查询，不改变上次失败的错误和备份位置。写入时仍须在槽锁内复查。
func has_pending(manual_path:String)->bool:
	if not _manual_target(manual_path,path_slot(manual_path)):
		return true
	var target:=_absolute(manual_path)
	if _pending(target):
		return true
	for path in _paths(target):
		if _state(path,false)==SaveStore.UNREADABLE:
			return true
	return false

## 仅读取未决目录中固定名称的备份，忽略无法通过对应家庭验档的原件。
func recovery_copy(slot:String,manual_path:String)->Dictionary:
	if not _manual_target(manual_path,slot):return {}
	var folder:=_absolute(manual_path)+PENDING_SUFFIX
	if not DirAccess.dir_exists_absolute(folder) or _linked(folder):return {}
	var best:Dictionary={}
	for source:String in SOURCES:
		var path:=folder+"/"+source+".cfg"
		var digest:=_state(path)
		if not is_sha256_hex(digest):continue
		var loaded:=_read_file_bounded(path,MAX_CFG_BYTES)
		if not loaded.get("ok",false):continue
		var item:=_validate_internal(loaded.bytes,slot,digest)
		if not item.get("ok",false):continue
		item.path=path
		item.source=source
		item.sort_time=_candidate_time(path,item)
		if best.is_empty() or _newer_candidate(item,best):best=item
	return best

static func _pending_metadata(target:String,slot:String)->Dictionary:
	var folder:=target+PENDING_SUFFIX
	var meta:={"slot":slot,"path":target,"pending":true}
	if DirAccess.dir_exists_absolute(folder) and not _linked(folder):
		meta.backup_dir=folder
		meta.metadata_path=folder+"/metadata.json"
	return meta

func _install(slot:String,path:String,input:PackedByteArray,backup_root:String,expected:Dictionary,
		context:Dictionary,digest:String="",same_file:=false)->bool:
	if not _manual_target(path,slot):
		return _fail("目标必须是对应槽位的手动档")
	if input.is_empty() or input.size()>MAX_CFG_BYTES:
		return _fail("待恢复的存档大小无效")
	# 调用方仍持有下载缓冲区。校验、临时文件、发布和回读只用本次私有副本。
	var bytes:=input.duplicate()
	var preview:=expected.duplicate()
	var verified:=_validate_internal(bytes,slot,digest)
	if not verified.get("ok",false):
		return _fail(verified.error)
	var target:=_absolute(path)
	var store:=SaveStore.new()
	if not store.acquire(target,0 if OS.has_feature("web") else LOCK_WAIT_MS):
		return _fail("本机进度正在写入或目录不可用，未恢复",_pending_metadata(target,slot) if _pending(target) else {})
	context.merge({"slot":slot,"path":path,"sha256":verified.sha256,"size":bytes.size()})
	var before:=_snapshot(target)
	var ok:=false
	if _pending(target):
		_fail("上次恢复尚未确认，请先处理未完成的恢复",_pending_metadata(target,slot))
	elif before.is_empty():
		_fail("手动档或自动档不可读，未覆盖")
	elif (not preview.is_empty() and preview!=before) or (same_file and before.manual!=verified.sha256):
		_fail("预览后本机进度已改变，请重新预览")
	elif same_file:
		ok=_ok(context)
	else:
		ok=_install_locked(target,bytes,backup_root,before,context)
	store.release()
	return ok

func _unique_backup_dir(root:String,slot:String)->String:
	if not root.is_absolute_path() or _linked(root):
		return ""
	if not DirAccess.dir_exists_absolute(root) and DirAccess.make_dir_recursive_absolute(root)!=OK:
		return ""
	var stamp:=int(Time.get_unix_time_from_system()*1000.)
	for attempt in 100:
		_sequence+=1
		var candidate:=root.path_join("%s_%d_%d_%d" % [slot,stamp,_pid(),_sequence])
		if DirAccess.dir_exists_absolute(candidate) or FileAccess.file_exists(candidate):
			continue
		if DirAccess.make_dir_absolute(candidate)==OK:
			return candidate
	return ""

func _backup(target:String,root:String,before:Dictionary,context:Dictionary)->String:
	var folder:=_unique_backup_dir(root,context.slot)
	if folder.is_empty():
		return ""
	var paths:=_paths(target)
	var files:=[]
	for i in SOURCES.size():
		var source:String=SOURCES[i]
		var exists:bool=before[source]!=SaveStore.ABSENT
		var dest:=folder+"/"+source+".cfg"
		var row:={"original":paths[i],"exists":exists,"backup":dest,"sha256":"","size":0}
		if exists:
			var loaded:=_read_file_bounded(paths[i],MAX_BACKUP_FILE_BYTES,true)
			if not loaded.get("ok",false) or not _write_file_exact(dest,loaded.bytes) or _state(dest)!=before[source]:
				return ""
			row.sha256=before[source]
			row.size=loaded.bytes.size()
		files.append(row)
	var meta:={"slot":context.slot,"reason":context.source,"created_ms":int(Time.get_unix_time_from_system()*1000.),
		"manual_path":context.path,"files":files}
	if not _write_file_exact(folder+"/metadata.json",JSON.stringify(meta).to_utf8_buffer()):
		return ""
	return folder

# 事务日志只含固定行、目标文件名的摘要及内容摘要。绝不从日志或备份说明读取写入路径。
static func _manifest(target:String,slot:String,before:Dictionary,digest:String)->PackedByteArray:
	var rows:=PackedStringArray(["snow-1",slot,target.get_file().sha256_text(),digest])
	for source in SOURCES:
		rows.append(before[source])
	var body:="\n".join(rows)
	return (body+"\n"+body.sha256_text()).to_utf8_buffer()

func _install_locked(target:String,bytes:PackedByteArray,backup_root:String,before:Dictionary,context:Dictionary)->bool:
	var root:=_root(target)
	var folder:=_backup(target,root,before,context)
	if folder.is_empty():
		return _fail("无法建立并核实本机三档备份，未写入")
	context.backup_dir=folder
	# 自定义备份也保留一份在本机，跨盘或换机后启动恢复不依赖外部目录。
	if not backup_root.is_empty() and not _same_path(root,backup_root):
		var extra:=_backup(target,_absolute(backup_root),before,context)
		if extra.is_empty():
			return _fail("指定目录备份失败，未写入",context)
		context.backup_dir=extra
	context.metadata_path=context.backup_dir+"/metadata.json"
	var pending:=target+PENDING_SUFFIX
	var journal:=_manifest(target,context.slot,before,context.sha256)
	if not _write_file_exact(folder+"/incoming",bytes) or not _write_file_exact(folder+"/journal",journal):
		return _fail("恢复准备失败，原档未动",context)
	if _pending(target) or _snapshot(target)!=before:
		return _fail("备份期间本机进度改变，请重新预览",context)
	if DirAccess.rename_absolute(folder,pending)!=OK:
		return _fail("无法发布恢复记录，原档未动",context)
	# 先移开自动档，最后移开手动档。唯一提交点是 incoming 改名为手动档。
	# 中断时 incoming 仍在则回退，已经改名则核实新档并完成归档。
	var paths:=_paths(target)
	var ready:=true
	for i in [1,2,0]:
		var source:String=SOURCES[i]
		var parked:=pending+"/"+source+".old"
		if _state(paths[i])!=before[source] or _state(parked)!=SaveStore.ABSENT:
			ready=false
			break
		if before[source]!=SaveStore.ABSENT and DirAccess.rename_absolute(paths[i],parked)!=OK:
			ready=false
			break
	if ready and _state(target)==SaveStore.ABSENT and _state(pending+"/incoming")==context.sha256:
		DirAccess.rename_absolute(pending+"/incoming",target)
	var result:=_resolve(target,context.slot,folder,journal)
	if result.is_empty():
		context.erase("backup_dir")
		context.erase("metadata_path")
		context.merge(_pending_metadata(target,context.slot),true)
		return _fail("无法确认恢复结果，原件和恢复记录均已保留，请先检查本机备份",context)
	if not result.committed:
		return _fail("恢复被中断，原档已复原并保留备份",context)
	return _ok(context)

# 先检查全部三对文件和日志，再做任何回退。半途再次中断时，旧档只能恰好在
# 活动名或 .old 其中之一，且内容必须和备份一致；不认识的新内容永远不覆盖。
func _resolve(target:String,slot:String,archive:String="",published:PackedByteArray=PackedByteArray())->Dictionary:
	var pending:=target+PENDING_SUFFIX
	if _linked(pending) or _linked(pending+"/journal") or _linked(_root(target)):
		return {}
	var loaded:=_read_file_bounded(pending+"/journal",1024)
	if not loaded.get("ok",false) or (not published.is_empty() and published!=loaded.bytes):
		return {}
	var rows:=_safe_utf8(loaded.bytes).split("\n")
	if rows.size()!=8 or not is_sha256_hex(rows[3]):
		return {}
	var before:={}
	for i in SOURCES.size():
		var state:=rows[4+i]
		if state!=SaveStore.ABSENT and not is_sha256_hex(state):
			return {}
		before[SOURCES[i]]=state
	if _manifest(target,slot,before,rows[3])!=loaded.bytes:
		return {}
	var incoming:=_state(pending+"/incoming")
	var committed:=incoming==SaveStore.ABSENT
	if not committed and incoming!=rows[3]:
		return {}
	var paths:=_paths(target)
	var active:=_snapshot(target)
	if active.is_empty():
		return {}
	var moves:=[]
	for i in SOURCES.size():
		var source:String=SOURCES[i]
		var parked:=pending+"/"+source+".old"
		var saved:=_state(parked)
		if _state(pending+"/"+source+".cfg")!=before[source]:
			return {}
		if committed:
			if active[source]!=(rows[3] if i==0 else SaveStore.ABSENT) or saved!=before[source]:
				return {}
		elif saved==SaveStore.ABSENT:
			if active[source]!=before[source]:
				return {}
		elif saved==before[source] and active[source]==SaveStore.ABSENT:
			moves.append([parked,paths[i],saved,source])
		else:
			return {}
	var isolated:=[]
	if published.is_empty():
		# 重启后不能仅凭本机日志将文件重新放进可被游戏直接加载的位置。
		# 先验完所有待移回的文件，再动其中任何一份。
		var checks:Array=[[target,target,rows[3]]] if committed else moves
		for item in checks:
			var current:=_read_file_bounded(item[0],MAX_BACKUP_FILE_BYTES,true)
			if not current.get("ok",false) or sha256_hex(current.bytes)!=item[2]:
				return {}
			if current.bytes.is_empty() or current.bytes.size()>MAX_CFG_BYTES \
					or not _validate_internal(current.bytes,slot,item[2]).get("ok",false):
				# 原有的坏档在中断前就不可用。只留在备份目录，不把它重新发布到活动档。
				if committed:return {}
				isolated.append(item[3])
				before[item[3]]=SaveStore.ABSENT
	for move in moves:
		if move[3] in isolated:continue
		if _state(move[0])!=move[2] or _state(move[1])!=SaveStore.ABSENT or DirAccess.rename_absolute(move[0],move[1])!=OK:
			return {}
	if _snapshot(target)!=(active if committed else before):
		return {}
	if archive.is_empty():
		# 启动恢复只使用本机目录和新生成的归档名。旧 metadata.json 的路径仅供诊断。
		if not DirAccess.dir_exists_absolute(_root(target)) and DirAccess.make_dir_absolute(_root(target))!=OK:
			return {}
		archive=_root(target).path_join("%s_%d_%d_%d" % [slot,int(Time.get_unix_time_from_system()*1000.),_pid(),Time.get_ticks_usec()])
	if _state(archive)!=SaveStore.ABSENT or DirAccess.rename_absolute(pending,archive)!=OK:
		return {}
	# 恢复和撤回都在确认三档已归档后才让旧标记失效。未决或回退必须保留保护。
	if committed:
		for auto in auto_paths(target):SaveStore.retire_holds_locked(auto,SaveStore.ABSENT)
	return {"committed":committed,"backup_dir":archive,"metadata_path":archive+"/metadata.json","slot":slot,
			"isolated":isolated}

func recover_pending(slot:String,manual_path:String)->bool:
	if not _manual_target(manual_path,slot):
		return _fail("恢复目标不是对应槽位的手动档")
	var target:=_absolute(manual_path)
	if not _pending(target):
		return _ok({})
	if not DirAccess.dir_exists_absolute(target+PENDING_SUFFIX) or _linked(target+PENDING_SUFFIX):
		return _fail("恢复记录位置异常，无法确认写入安全",_pending_metadata(target,slot))
	var store:=SaveStore.new()
	if not store.acquire(target,0 if OS.has_feature("web") else LOCK_WAIT_MS):
		return _fail("本机存档被占用，未处理上次恢复",_pending_metadata(target,slot))
	var result:={}
	if _pending(target):
		result=_resolve(target,slot)
	else:
		result={"slot":slot}
	store.release()
	if result.is_empty():
		return _fail("无法核实上次恢复，原件已保留，请勿继续写入",_pending_metadata(target,slot))
	return _ok(result)

func local_history(slot:String,manual_path:String)->Array:
	last_error=""
	last_metadata={}
	var history:=[]
	if not _manual_target(manual_path,slot):
		_fail("备份槽位与手动档不匹配")
		return history
	var target:=_absolute(manual_path)
	var root:=_root(target)
	if not DirAccess.dir_exists_absolute(root):
		return history
	var dir:=DirAccess.open(root)
	if dir==null or _linked(root):
		_fail("本机备份目录不可读")
		return history
	for entry in dir.get_directories():
		if not entry.begins_with(slot+"_") or dir.is_link(entry):
			continue
		var folder:=root.path_join(entry)
		var info:=folder+"/metadata.json"
		if _linked(info):
			continue
		var loaded:=_read_file_bounded(info,65536)
		if not loaded.get("ok",false):
			continue
		var json:=JSON.new()
		if json.parse(_safe_utf8(loaded.bytes))!=OK or not json.data is Dictionary:
			continue
		var meta:Dictionary=json.data
		if meta.get("slot")!=slot or not meta.get("manual_path") is String or not _same_path(meta.manual_path,target):
			continue
		if not meta.get("files") is Array or meta.files.size()!=3:
			continue
		var stamp:Variant=meta.get("created_ms")
		if typeof(stamp) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(stamp)) or stamp<=0 or stamp>9007199254740991:
			continue
		for i in SOURCES.size():
			var row:Variant=meta.files[i]
			if not row is Dictionary or not is_same(row.get("exists"),true) or not row.get("sha256") is String:
				continue
			# 不跟随清单中的 original 或 backup，旧备份迁移后仍只取当前目录的固定文件。
			var path:=folder+"/"+str(SOURCES[i])+".cfg"
			if not is_sha256_hex(row.sha256) or _state(path)!=row.sha256:
				continue
			history.append({"path":path,"source":SOURCES[i],"created_ms":int(stamp),"sha256":row.sha256})
	history.sort_custom(func(a,b):return a.created_ms>b.created_ms)
	return history
