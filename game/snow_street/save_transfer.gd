extends RefCounted

const SaveStore=preload("res://snow_street/save_store.gd")
const LifeState=preload("res://snow_street/life_state.gd")

const MAX_CFG_BYTES:=2*1024*1024
const MAX_BACKUP_FILE_BYTES:=16*1024*1024
const MAX_PARSE_DEPTH:=64
const MAX_PARSE_NODES:=200000
const SLOTS:=["daily","story"]
const BACKUP_DIR:=".snow_cloud_backups"
const SAVE_EPOCH_MIN:=946684800000
const SAVE_EPOCH_MAX:=4102444800000
const SAVED_FUTURE_SKEW_MS:=86400000
const MAX_SAVE_REV:=1000000000000
const LOCK_WAIT_MS:=600
const ALLOWED_KEYS:=[
	"version","shop_plan","month","year","days","story_log","teams","saved_teams",
	"selected","people","minutes","date","time","done","book","tree_on","dirt",
	"dirty_dishes","story_seen","greetings","meeting","story","bag","arcade",
	"saved_ms","save_rev","arriving",
]

var last_error: String=""
var last_metadata: Dictionary={}
var _sequence:=0
var _budget: Dictionary={}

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
	if hashing.update(bytes)!=OK:
		return ""
	return hashing.finish().hex_encode()

static func _absolute(path: String)->String:
	if path.begins_with("user://") or path.begins_with("res://"):
		return ProjectSettings.globalize_path(path).replace("\\","/")
	return path.replace("\\","/")

static func _child_path(base: String,leaf: String)->String:
	return base+leaf if base.ends_with("/") else base+"/"+leaf

static func _is_plain_absolute(path: String)->bool:
	return not path.is_empty() and path.get_file().strip_edges()!=""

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

static func _read_file_bounded(path: String, limit: int)->Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok":false,"error":"文件不存在"}
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:
		return {"ok":false,"error":"文件打不开"}
	var length:=file.get_length()
	if length<=0:
		file.close()
		return {"ok":false,"error":"文件为空"}
	if length>limit:
		file.close()
		return {"ok":false,"error":"文件超过大小上限"}
	var bytes:=file.get_buffer(length)
	file.close()
	if bytes.size()!=length:
		return {"ok":false,"error":"文件没有完整读出"}
	return {"ok":true,"bytes":bytes}

static func _write_file_exact(path: String, bytes: PackedByteArray)->bool:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		return false
	file.store_buffer(bytes)
	file.flush()
	file.close()
	return FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path)==bytes

static func _write_atomic(path: String, bytes: PackedByteArray)->bool:
	if not _is_plain_absolute(path):
		return false
	var target:=_absolute(path)
	if not DirAccess.dir_exists_absolute(target.get_base_dir()):
		return false
	var temp:=target+".cloud.part.%d.%d" % [OS.get_process_id(),Time.get_ticks_usec()]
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

static func _json_safe_value(value: Variant, depth: int, budget: Dictionary)->bool:
	if depth>MAX_PARSE_DEPTH:
		return false
	budget["nodes"]=int(budget.get("nodes",0))+1
	if int(budget["nodes"])>MAX_PARSE_NODES:
		return false
	match typeof(value):
		TYPE_NIL,TYPE_BOOL,TYPE_INT,TYPE_STRING,TYPE_STRING_NAME,TYPE_NODE_PATH:
			return true
		TYPE_FLOAT:
			return is_finite(float(value))
		TYPE_VECTOR2,TYPE_VECTOR2I,TYPE_RECT2,TYPE_RECT2I,TYPE_VECTOR3,TYPE_VECTOR3I:
			return true
		TYPE_TRANSFORM2D,TYPE_VECTOR4,TYPE_VECTOR4I,TYPE_PLANE,TYPE_QUATERNION:
			return true
		TYPE_AABB,TYPE_BASIS,TYPE_TRANSFORM3D,TYPE_PROJECTION,TYPE_COLOR:
			return true
		TYPE_PACKED_BYTE_ARRAY,TYPE_PACKED_INT32_ARRAY,TYPE_PACKED_INT64_ARRAY:
			return true
		TYPE_PACKED_FLOAT32_ARRAY,TYPE_PACKED_FLOAT64_ARRAY,TYPE_PACKED_STRING_ARRAY:
			return true
		TYPE_PACKED_VECTOR2_ARRAY,TYPE_PACKED_VECTOR3_ARRAY,TYPE_PACKED_COLOR_ARRAY:
			return true
		TYPE_PACKED_VECTOR4_ARRAY:
			return true
		TYPE_ARRAY:
			for item in value:
				if not _json_safe_value(item,depth+1,budget):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if not _json_safe_value(key,depth+1,budget):
					return false
				if not _json_safe_value(value[key],depth+1,budget):
					return false
			return true
		_:
			return false

static func _valid_key_name(key: String)->bool:
	if key.is_empty() or key.length()>128:
		return false
	for i in key.length():
		var code:=key.unicode_at(i)
		if code>=48 and code<=57:
			continue
		if code>=65 and code<=90:
			continue
		if code>=97 and code<=122:
			continue
		if code==45 or code==46 or code==95:
			continue
		return false
	return true

static func _parse_cfg_text(text: String)->Dictionary:
	if text.is_empty() or text.begins_with("\ufeff"):
		return {"ok":false,"error":"存档文本为空或含 BOM"}
	if text.contains("\r") and not text.contains("\r\n"):
		return {"ok":false,"error":"存档含孤立回车"}
	var source:=text.replace("\r\n","\n")
	for i in source.length():
		var code:=source.unicode_at(i)
		if code<32 and code!=9 and code!=10:
			return {"ok":false,"error":"存档含控制字符"}
		if code==127:
			return {"ok":false,"error":"存档含控制字符"}
	var values:Dictionary={}
	var cfg:=ConfigFile.new()
	var i:=0
	var length:=source.length()
	var seen_section:=false
	while i<length:
		while i<length:
			var ws:=source.unicode_at(i)
			if ws==32 or ws==9 or ws==10:
				i+=1
			else:
				break
		if i>=length:
			break
		var first:=source.unicode_at(i)
		if first==59 or first==35:
			var line_end:=source.find("\n",i)
			i=length if line_end<0 else line_end+1
			continue
		if first==91:
			if seen_section:
				return {"ok":false,"error":"存档包含重复或额外区段"}
			var close:=source.find("]",i+1)
			if close<0 or close-i>64:
				return {"ok":false,"error":"存档区段标题无效"}
			var section_name:=source.substr(i+1,close-i-1)
			if section_name!="life":
				return {"ok":false,"error":"只接受 life 单个存档区段"}
			var tail_end:=source.find("\n",close+1)
			var tail:=source.substr(close+1,(length if tail_end<0 else tail_end)-close-1)
			var tail_trim:=tail.strip_edges()
			if not tail_trim.is_empty() and not tail_trim.begins_with(";") and not tail_trim.begins_with("#"):
				return {"ok":false,"error":"存档区段标题后有杂项"}
			seen_section=true
			i=length if tail_end<0 else tail_end+1
			continue
		if not seen_section:
			return {"ok":false,"error":"存档首项不是 life 区段"}
		var eq:=source.find("=",i)
		if eq<0 or eq-i>160:
			return {"ok":false,"error":"存档键名无效"}
		var key_raw:=source.substr(i,eq-i)
		if key_raw.contains("\n") or key_raw.contains("\r"):
			return {"ok":false,"error":"存档键行无效"}
		var key:=key_raw.strip_edges()
		if key!=key_raw or not _valid_key_name(key):
			return {"ok":false,"error":"存档键名不在安全字符集"}
		if key not in ALLOWED_KEYS:
			return {"ok":false,"error":"存档含未知或非生活进度字段"}
		if values.has(key):
			return {"ok":false,"error":"存档键重复"}
		i=eq+1
		while i<length and (source.unicode_at(i)==32 or source.unicode_at(i)==9):
			i+=1
		if i>=length or source.unicode_at(i)==10:
			return {"ok":false,"error":"存档键缺少值"}
		var value_start:=i
		var depth:=0
		var in_string:=false
		var escaped:=false
		while i<length:
			var code:=source.unicode_at(i)
			if in_string:
				if escaped:
					escaped=false
				elif code==92:
					escaped=true
				elif code==34:
					in_string=false
				elif code==10:
					return {"ok":false,"error":"存档字符串未闭合"}
				i+=1
				continue
			if code==34:
				in_string=true
				i+=1
				continue
			if code==91 or code==123 or code==40:
				depth+=1
				if depth>MAX_PARSE_DEPTH:
					return {"ok":false,"error":"存档嵌套过深"}
				i+=1
				continue
			if code==93 or code==125 or code==41:
				depth-=1
				if depth<0:
					return {"ok":false,"error":"存档括号不匹配"}
				i+=1
				continue
			if code==10:
				if depth==0:
					break
				i+=1
				continue
			if (code==59 or code==35) and depth==0:
				break
			i+=1
		if in_string or depth!=0:
			return {"ok":false,"error":"存档值结构未闭合"}
		var raw:=source.substr(value_start,i-value_start).strip_edges()
		if raw.is_empty():
			return {"ok":false,"error":"存档值为空"}
		var parsed:Variant=str_to_var(raw)
		if parsed==null and raw!="null":
			return {"ok":false,"error":"存档值无法安全解析"}
		var budget:Dictionary={"nodes":0}
		if not _json_safe_value(parsed,0,budget):
			return {"ok":false,"error":"存档含不允许或危险的数据类型"}
		values[key]=parsed
		cfg.set_value("life",key,parsed)
	if not seen_section or values.is_empty():
		return {"ok":false,"error":"存档没有 life 内容"}
	return {"ok":true,"cfg":cfg,"values":values}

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
	var parsed:=_parse_cfg_text(text)
	if not parsed.get("ok",false):
		return {"ok":false,"error":str(parsed.get("error","存档文本无效"))}
	var cfg:ConfigFile=parsed["cfg"]
	var version:Variant=cfg.get_value("life","version",0)
	if not version is int or version not in [1,2]:
		return {"ok":false,"error":"存档版本无效"}
	var temp:="user://.snow_transfer_validate_%d_%d_%d.cfg" % [
		OS.get_process_id(),Time.get_ticks_usec(),_sequence]
	_sequence+=1
	var temp_abs:=_absolute(temp)
	if cfg.save(temp)!=OK:
		if FileAccess.file_exists(temp_abs):
			DirAccess.remove_absolute(temp_abs)
		return {"ok":false,"error":"无法建立隔离校验副本"}
	var sim:=LifeState.new([[-120,-120,120,120]])
	var valid:=sim.read_at(temp)
	if FileAccess.file_exists(temp_abs):
		DirAccess.remove_absolute(temp_abs)
	if not valid:
		return {"ok":false,"error":"存档未通过生活状态完整校验"}
	var actual_slot:="daily" if sim.days.tale.key=="daily" else "story"
	if actual_slot!=expected_slot:
		return {"ok":false,"error":"存档槽位不匹配，已拒绝跨档"}
	var saved_ms:Variant=cfg.get_value("life","saved_ms",0)
	if not saved_ms is int or saved_ms<0:
		saved_ms=0
	var save_rev:Variant=cfg.get_value("life","save_rev",0)
	if not save_rev is int or save_rev<0 or save_rev>MAX_SAVE_REV:
		save_rev=0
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
	var sources:=["manual","auto_a","auto_b"]
	var candidates:Array[Dictionary]=[]
	var problems:Array[String]=[]
	for i in paths.size():
		var path:=paths[i]
		if not FileAccess.file_exists(path):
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
		var metadata:=verified.duplicate()
		metadata.erase("cfg")
		metadata["path"]=path
		metadata["source"]=sources[i]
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

func import_file(source_path: String, dest_path: String, slot: String, backup_root: String = "") -> bool:
	last_error=""
	last_metadata={}
	if not _is_plain_absolute(dest_path) or not path_matches_slot(dest_path,slot):
		_fail("导入目标路径与存档槽不匹配")
		return false
	var loaded:=_read_file_bounded(source_path,MAX_CFG_BYTES)
	if not loaded.get("ok",false):
		_fail(str(loaded.get("error","读取导入文件失败")))
		return false
	var bytes: PackedByteArray=loaded["bytes"]
	var verified:=_validate_internal(bytes,slot,"")
	if not verified.get("ok",false):
		_fail(str(verified.get("error","导入文件验证失败")))
		return false
	if _same_path(source_path,dest_path):
		return _ok({"slot":slot,"sha256":verified["sha256"],"size":bytes.size(),"path":dest_path,"imported":true})
	var root:=backup_root if not backup_root.is_empty() else _child_path(dest_path.get_base_dir(),BACKUP_DIR)
	return _install_validated(slot,dest_path,bytes,str(verified["sha256"]),root,{"source":"import"})

func restore_cloud(slot: String, local_path: String, backup_root: String, cloud_result: Dictionary) -> bool:
	last_error=""
	last_metadata={}
	if not _is_plain_absolute(local_path) or not path_matches_slot(local_path,slot):
		_fail("恢复路径与存档槽不匹配")
		return false
	if cloud_result.has("slot") and str(cloud_result.get("slot",""))!=slot:
		_fail("云端结果槽位与恢复目标不匹配")
		return false
	var raw:Variant=cloud_result.get("bytes",null)
	if not raw is PackedByteArray or raw.is_empty():
		_fail("云端结果缺少存档字节")
		return false
	var expected_sha:=str(cloud_result.get("sha256",""))
	var verified:=_validate_internal(raw,slot,expected_sha)
	if not verified.get("ok",false):
		_fail(str(verified.get("error","云端存档验证失败")))
		return false
	var root:=backup_root if not backup_root.is_empty() else _child_path(local_path.get_base_dir(),BACKUP_DIR)
	var context:Dictionary={"source":"cloud"}
	if cloud_result.has("revision"):
		context["revision"]=cloud_result["revision"]
	if cloud_result.has("updated"):
		context["updated"]=cloud_result["updated"]
	return _install_validated(slot,local_path,raw,str(verified["sha256"]),root,context)

func safe_write_bytes(slot: String, local_path: String, raw_bytes: PackedByteArray,
		backup_root: String = "") -> bool:
	last_error=""
	last_metadata={}
	if not _is_plain_absolute(local_path) or not path_matches_slot(local_path,slot):
		_fail("写入路径与存档槽不匹配")
		return false
	var verified:=_validate_internal(raw_bytes,slot,"")
	if not verified.get("ok",false):
		_fail(str(verified.get("error","待写入存档验证失败")))
		return false
	var root:=backup_root if not backup_root.is_empty() else _child_path(local_path.get_base_dir(),BACKUP_DIR)
	return _install_validated(slot,local_path,raw_bytes,str(verified["sha256"]),root,{"source":"write"})

func _unique_backup_dir(root: String, slot: String)->String:
	if root.strip_edges().is_empty():
		return ""
	var clean:=root.trim_suffix("/")
	var abs:=_absolute(clean)
	if DirAccess.make_dir_recursive_absolute(abs)!=OK and not DirAccess.dir_exists_absolute(abs):
		return ""
	var stamp:=int(Time.get_unix_time_from_system()*1000.)
	for attempt in 1000:
		_sequence+=1
		var candidate=abs+"/%s_%d_%d_%d" % [slot,stamp,OS.get_process_id(),_sequence]
		if DirAccess.dir_exists_absolute(candidate):
			continue
		if DirAccess.make_dir_absolute(candidate)==OK:
			return candidate
	return ""

func _backup_items(manual_path: String, slot: String, reason: String, root: String) -> Dictionary:
	var backup_dir:=_unique_backup_dir(root,slot)
	if backup_dir.is_empty():
		return {"ok":false,"error":"无法建立恢复前备份目录"}
	var paths:Array[String]=[manual_path]
	paths.append_array(auto_paths(manual_path))
	var labels:=["manual.cfg","auto_a.cfg","auto_b.cfg"]
	var records:Array[Dictionary]=[]
	for i in paths.size():
		var path:=paths[i]
		var record:Dictionary={"original":path,"exists":FileAccess.file_exists(path),"backup":backup_dir+"/"+labels[i],"label":labels[i]}
		if bool(record["exists"]):
			var loaded:=_read_file_bounded(path,MAX_BACKUP_FILE_BYTES)
			if not loaded.get("ok",false):
				return {"ok":false,"error":"备份本地档案失败："+str(loaded.get("error","读取失败"))}
			var bytes: PackedByteArray=loaded["bytes"]
			if not _write_file_exact(str(record["backup"]),bytes):
				return {"ok":false,"error":"备份写入失败"}
			record["sha256"]=sha256_hex(bytes)
			record["size"]=bytes.size()
			record["bytes"]=bytes
		records.append(record)
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	var meta:={
		"slot":slot,
		"reason":reason,
		"created_ms":now_ms,
		"manual_path":manual_path,
		"files":[],
	}
	for record in records:
		meta["files"].append({
			"original":record["original"],
			"exists":record["exists"],
			"backup":record["backup"],
			"sha256":str(record.get("sha256","")),
			"size":int(record.get("size",0)),
		})
	var meta_path:=backup_dir+"/metadata.json"
	if not _write_file_exact(meta_path,JSON.stringify(meta).to_utf8_buffer()):
		return {"ok":false,"error":"备份说明写入失败"}
	return {"ok":true,"dir":backup_dir,"records":records,"metadata_path":meta_path}

func _restore_backup_records(records: Array[Dictionary])->bool:
	var all_ok:=true
	for record in records:
		var path:=str(record.get("original",""))
		if bool(record.get("exists",false)):
			var bytes: PackedByteArray=record["bytes"]
			if not _write_atomic(path,bytes):
				all_ok=false
		elif FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			if DirAccess.remove_absolute(path)!=OK:
				all_ok=false
	return all_ok

func _install_validated(slot: String, local_path: String, raw: PackedByteArray, digest: String,
		backup_root: String, context: Dictionary)->bool:
	if raw.size()>MAX_CFG_BYTES or raw.is_empty():
		_fail("待恢复存档大小无效")
		return false
	var target:=_absolute(local_path)
	if not DirAccess.dir_exists_absolute(target.get_base_dir()):
		_fail("恢复目标目录不存在")
		return false
	var store:=SaveStore.new()
	if not store.acquire(local_path,LOCK_WAIT_MS):
		_fail("另一份进度正在写入，未恢复")
		return false
	var result_ok:=false
	var result_meta:Dictionary={}
	var result_error:=""
	var backup:Dictionary=_backup_items(local_path,slot,str(context.get("source","restore")),backup_root)
	if not backup.get("ok",false):
		result_error=str(backup.get("error","恢复前备份失败"))
	else:
		var backup_dir:=str(backup["dir"])
		var records:Array[Dictionary]=backup["records"]
		var temp:=target+".restore.part.%d.%d" % [OS.get_process_id(),Time.get_ticks_usec()]
		var part_ok:=_write_file_exact(temp,raw)
		if not part_ok:
			result_error="恢复临时文件写入失败"
		else:
			var autos:Array[String]=auto_paths(local_path)
			var removed:Array[String]=[]
			var remove_ok:=true
			for auto in autos:
				var auto_abs:=_absolute(auto)
				if FileAccess.file_exists(auto_abs):
					if DirAccess.remove_absolute(auto_abs)==OK:
						removed.append(auto_abs)
					else:
						remove_ok=false
						result_error="旧自动档无法移入安全备份，未恢复"
						break
			if remove_ok:
				if DirAccess.rename_absolute(temp,target)!=OK:
					result_error="恢复替换失败"
				elif not FileAccess.file_exists(target) or FileAccess.get_file_as_bytes(target)!=raw:
					result_error="恢复后回读校验失败"
				else:
					result_ok=true
			if not result_ok:
				var restored:=_restore_backup_records(records)
				if not restored:
					result_error+="；旧档回滚未完全成功，备份保留在 "+backup_dir
				if FileAccess.file_exists(temp):
					DirAccess.remove_absolute(temp)
				if result_error.find("备份保留在")<0:
					result_error+="；原档已回滚并保留在 "+backup_dir
		result_meta=context.duplicate()
		result_meta["slot"]=slot
		result_meta["path"]=local_path
		result_meta["sha256"]=digest
		result_meta["size"]=raw.size()
		result_meta["backup_dir"]=backup_dir
		result_meta["metadata_path"]=str(backup.get("metadata_path",""))
	store.release()
	if not result_ok:
		_fail(result_error if not result_error.is_empty() else "恢复失败",result_meta)
		return false
	return _ok(result_meta)
