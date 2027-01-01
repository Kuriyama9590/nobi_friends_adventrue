extends RefCounted
signal writing
signal written(ok:bool,usec:int,changed:bool)
## 仅正式生活入口启用。手动档始终独立；两个自动槽轮换，读档先试最近一次。
## 这里没有网络操作。游戏时钟能倒拨，排序用实际写入时刻。
const SaveStore=preload("res://snow_street/save_store.gd")
const SaveGuard=preload("res://snow_street/save_guard.gd")
const LifeState=preload("res://snow_street/life_state.gd")
const EVERY:=25.
const POLL:=.5
const BETWEEN:=3.
const SAVE_EPOCH_MIN:=946684800000
const SAVE_EPOCH_MAX:=4102444800000
const SAVED_FUTURE_SKEW_MS:=86400000
const REV_BASE:=10000000000000
const MAX_SAVE_REV:=1000000000000
const AWAIT_RESUME_MESSAGE:="手动档已保存；自动档有未确认的外来进度，已保留原档。请重新继续上次后再自动保存。"
const HELD_ONLY:="自动档有外部变动，原件已保留。没有可直接继续的进度。"
const HOLD_FAILED:="自动档有外部变动，保护记录未能写入。请检查存储空间，先别退出，重试保存。"
const HELD_BOTH:="两份自动档都需保留，自动保存已暂停。请用菜单里的「保存」手动存档。"
var slot:=""
var _daily_slot:=false
var _enforce_family:=false
var active:=false
var auto_paths:Array[String]=[]
var _store:=SaveStore.new()
var error:=""
var recovered:=false
var loaded:=""
var _known:={}
var _guard:SaveGuard
var _read_manual:=""
var _receipt:={}
var _bad:={}
var _revision_floor:=0
var _conflict_autos:Dictionary={}
var _conflict_changed:Array[String]=[]
var _hold_failed:=false
var _awaiting_resume:=false
var _stamp:=0
var _next:=""
var _until:=0.
var _wait:=0.
var _event:=0
var _changed:=false
var _elapsed:=0.
var _last:=""
var _last_path:=""
var _last_file:=""
var _fresh:=false

static func paths_for(path:String)->Array[String]:
	return [path.get_basename()+".auto_a.cfg",path.get_basename()+".auto_b.cfg"]

func last_activity(path:String,daily:bool)->int:
	# 两个家庭的修订号分别递增。跨家庭只按最后真实保存的时间选封面，不加载或改写存档。
	var latest:=0
	for p:String in [path]+Array(paths_for(path)):
		if not FileAccess.file_exists(p):continue
		if p!=path and SaveStore.auto_held(p,_digest(p)):continue
		var cfg:=ConfigFile.new()
		if cfg.load(p)!=OK or not _looks_like_save(cfg) or not _matches_slot(cfg,daily):continue
		latest=maxi(latest,_config_date(cfg,FileAccess.get_modified_time(p)*1000))
	return latest

func bind(path:String,daily_slot:=false)->void:
	slot=path
	_daily_slot=daily_slot
	_enforce_family=false
	auto_paths=paths_for(slot)
	_revision_floor=0
	_stamp=0
	_known.clear()
	_hold_failed=false
	error=""
	_next=""
	_read_manual=""
	_receipt.clear()
	_watch()

func has_auto()->bool:
	for p in auto_paths:
		if FileAccess.file_exists(p):return true
	return false

func available(path:String)->bool:
	return FileAccess.file_exists(path) or (path==slot and has_auto())

func _digest(path:String)->String:
	return SaveStore.fingerprint(path)

func _date(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var revision:=_file_revision(path)
	if revision>0:return REV_BASE+revision
	return _wall_date(path)

func _wall_date(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var modified:=FileAccess.get_modified_time(path)*1000
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return modified
	return _config_date(cfg,modified)

func _config_date(cfg:ConfigFile,modified:int)->int:
	var saved:=_saved_ms(cfg,modified)
	if saved>0:return saved
	# 0.4.0 旧档没有 saved_ms。结构完整的旧档高于同秒坏档，能解析的残缺内容仍只略高于截断档。
	return modified+(2 if _looks_like_save(cfg) else 1)

func _saved_ms(cfg:ConfigFile,modified:int)->int:
	var saved:Variant=cfg.get_value("life","saved_ms",0)
	if not saved is int or saved<SAVE_EPOCH_MIN or saved>SAVE_EPOCH_MAX:return 0
	# 拒绝把明显来自损坏或伪造的远期毫秒值当成最新档；系统正常回拨由持久代次保证顺序。
	if saved>int(Time.get_unix_time_from_system()*1000.)+SAVED_FUTURE_SKEW_MS:return 0
	# 完整档的 saved_ms 可跨时区/校时回拨保存；残缺坏档仍只认 mtime 附近的当前毫秒值。
	if _looks_like_save(cfg) or absi(saved-modified)<10000:return saved
	return 0

func _saved_revision(cfg:ConfigFile)->int:
	if not _looks_like_save(cfg):return 0
	var revision:Variant=cfg.get_value("life","save_rev",0)
	return revision if revision is int and revision>0 and revision<=MAX_SAVE_REV else 0

func _file_revision(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var cfg:=ConfigFile.new()
	return _saved_revision(cfg) if cfg.load(path)==OK else 0

func _wall_candidate(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var modified:=FileAccess.get_modified_time(path)*1000
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return modified
	return maxi(modified,_saved_ms(cfg,modified))

## 两个新格式槽比较持久代次；与 0.4.0 旧档混排时仍以可信写入时间兼容。
func _newer(a:String,b:String)->bool:
	var ra:=_file_revision(a)
	var rb:=_file_revision(b)
	if ra>0 and rb>0 and ra!=rb:return ra>rb
	return _wall_date(a)>_wall_date(b)

func _looks_like_save(cfg:ConfigFile)->bool:
	var version:Variant=cfg.get_value("life","version",0)
	if not version is int or version not in [1,2]:return false
	for key in ["teams","people","selected","minutes","date","time","bag"]:
		if not cfg.has_section_key("life",key):return false
	if not cfg.get_value("life","teams",null) is Array:return false
	if not cfg.get_value("life","people",null) is Array:return false
	if not cfg.get_value("life","selected",null) is int:return false
	if not cfg.get_value("life","bag",null) is Dictionary:return false
	if version==2 and not cfg.get_value("life","days",null) is Dictionary:return false
	return true

func _substantial(cfg:ConfigFile)->bool:
	var found:=0
	for key in ["teams","people","selected","minutes","date","time","bag"]:
		if cfg.has_section_key("life",key):found+=1
	return found>=4

# 只限制正式封面的两份进度。独立试玩与旧测试可以使用自定义文件名。
func _title_slot(game)->bool:
	if not game is Node or not "title" in game or not "daily_path" in game.title:return false
	return slot!="" and slot==game.user_save and slot in [game.title.daily_path,game.title.story_path]

func _matches_slot(cfg:ConfigFile,daily:bool)->bool:
	# 早期故事没有 days 或 tale，日常从第一版就有明确的 daily 键。
	var days:Variant=cfg.get_value("life","days",{})
	if not days is Dictionary:return false
	var tale:Variant=days.get("tale",{})
	return tale is Dictionary and (tale.get("key","")==LifeState.Days.Tale.DAILY)==daily

func _read_candidate(game,path:String)->bool:
	if not _title_slot(game):return game.sim.read_at(path)
	var cfg:=ConfigFile.new()
	return cfg.load(path)==OK and _matches_slot(cfg,_daily_slot) and game.sim.read_config(cfg)

## 读档成功后，用独立状态验证其余自动槽，避免改变已经选中的生活进度。
## 圣诞故事允许在另一份完整旧档保护下修复缺时间的极小残件。
## 日常小家没有 0.4.0 旧档，读不出的自动档即使只剩一行也保留原件。
func _damaged_auto(game,path:String,fragments:Array[String])->bool:
	if not FileAccess.file_exists(path):return false
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return true
	var modified:=FileAccess.get_modified_time(path)*1000
	if _saved_ms(cfg,modified)<=0 and not _substantial(cfg):
		if _daily_slot:return true
		fragments.append(path)
		return false
	var sim:Variant=game.sim
	if sim is LifeState:
		var probe:=LifeState.new(sim.nav.street.paths)
		return (_title_slot(game) and not _matches_slot(cfg,_daily_slot)) or not probe.read_config(cfg)
	return false

func _protect_other_autos(game,loaded_path:String)->void:
	var fragments:Array[String]=[]
	for path in auto_paths:
		if path!=loaded_path and not _bad.has(path) and _damaged_auto(game,path,fragments):
			_bad[path]=true
	# 保留旧版单残件修复规则。两个自动槽都坏时不能在原件上轮写。
	for path in fragments:
		if loaded_path.is_empty() or _bad.has(_other(path)) or _other(path) in fragments:_bad[path]=true
	if _bad.has(_next):_next=_other(_next)

func _state(path:String)->Dictionary:
	var autos:=paths_for(path)
	return {"manual":_digest(path),"auto_a":_digest(autos[0]),"auto_b":_digest(autos[1])}

func _auto_state(state:Dictionary={})->Dictionary:
	if not state.is_empty():return {auto_paths[0]:state.auto_a,auto_paths[1]:state.auto_b}
	return {auto_paths[0]:_digest(auto_paths[0]),auto_paths[1]:_digest(auto_paths[1])}

## 持有槽锁。只记相对已核实基准发生改变且可读的实档，不把第一次绑定或正常导入当成冲突。
func _hold_changed_locked(current:Dictionary)->bool:
	if _known.size()!=3:return true
	_hold_failed=false
	for p in auto_paths:
		var digest:String=current[p]
		if digest==_known[p] or digest in [SaveStore.ABSENT,SaveStore.UNREADABLE]:continue
		if not SaveStore.hold_auto_locked(p,digest):_hold_failed=true
	return not _hold_failed

func _exclude_held_locked()->void:
	for p in auto_paths:
		if SaveStore.auto_held(p,_known[p]):_bad[p]=true
	if _bad.has(_next):_next=_other(_next)

func has_held_auto()->bool:
	for p in auto_paths:
		if SaveStore.auto_held(p,_known.get(p,"")):return true
	return false

func _watch()->void:
	if slot.is_empty() or not _store.acquire(slot,0 if OS.has_feature("web") else 350):return
	if not SaveStore.restore_pending(slot):
		var state:=_state(slot)
		if not state.values().has(SaveStore.UNREADABLE):_watch_locked(state)
	_store.release()

func ready_for_start(game,daily:bool)->bool:
	# 仅重试未取得基准的绑定，不能把选好家庭之后的外来改动当成本机已确认。
	var path:String=game.user_save
	if slot!=path or _daily_slot!=daily or _known.is_empty():bind(path,daily)
	if _known.size()!=3 or _next.is_empty() or _awaiting_resume:return false
	# 重新开始没有成功续档这一步。确认重开前也要在槽锁内核对两格，不能轮写到异户原件。
	if not _store.acquire(slot):return false
	var ok:=not SaveStore.restore_pending(slot)
	if ok and not _same_files():
		if _title_slot(game) and not _hold_changed_locked(_auto_state()):error=HOLD_FAILED
		ok=false
	if ok and _title_slot(game) and has_auto():
		_exclude_held_locked()
		_protect_other_autos(game,"")
	_store.release()
	return ok

func _watch_locked(state:Dictionary)->void:
	_known={slot:state.manual,auto_paths[0]:state.auto_a,auto_paths[1]:state.auto_b}
	_bad.clear()
	_conflict_autos.clear()
	_conflict_changed.clear()
	_awaiting_resume=false
	_hold_failed=false
	for p in auto_paths:
		SaveStore.recover_hold_locked(p,_known[p])
	for p in [slot,auto_paths[0],auto_paths[1]]:
		_stamp=maxi(_stamp,_wall_candidate(p))
		_revision_floor=maxi(_revision_floor,_file_revision(p))
	_next=auto_paths[1] if _newer(auto_paths[0],auto_paths[1]) else auto_paths[0]
	_exclude_held_locked()

func stamp()->int:
	_stamp=maxi(_stamp+1,int(Time.get_unix_time_from_system()*1000.))
	return _stamp

func _next_revision()->int:
	var highest:=_revision_floor
	var paths:Array[String]=[]
	if not slot.is_empty():paths.append(slot)
	for p in auto_paths:paths.append(p)
	for p in paths:
		highest=maxi(highest,_file_revision(p))
	return mini(MAX_SAVE_REV,highest+1)

## SaveStore 取得统一槽锁后调用，使毫秒值与持久代次都基于串行后的当前文件集合。
func prepare_save(cfg:ConfigFile)->Callable:
	var paths:Array[String]=[]
	if not slot.is_empty():paths.append(slot)
	for p in auto_paths:paths.append(p)
	for p in paths:
		_stamp=maxi(_stamp,_wall_candidate(p))
		_revision_floor=maxi(_revision_floor,_file_revision(p))
	var revision:=mini(MAX_SAVE_REV,_revision_floor+1)
	cfg.set_value("life","saved_ms",stamp())
	cfg.set_value("life","save_rev",revision)
	_revision_floor=maxi(_revision_floor,revision)
	return Callable(self,"_committed")

## 由写入者在原槽锁内回传，不在 written 信号或手动保存通知后重新认领磁盘内容。
func _committed(path:String,digest:String)->void:
	if path in auto_paths:
		_known[path]=digest
		return
	var ready:=false
	if path==slot:
		_known[path]=digest
		ready=_confirm_autos()
	_receipt={"path":path,"digest":digest,"ready":ready}

func manual_saved(path:String)->bool:
	if _receipt.get("path","")!=path or path.is_empty():return false
	var receipt:=_receipt
	_receipt={}
	# 正式入口在 save_at 返回后调用了 mark_current，必须以锁内回执为准。
	if _guard!=null:_guard._known[path]=receipt.digest
	if path!=slot:return false
	if _digest(path)!=receipt.digest:
		error="手动档保存后又有变动，请重新核对进度。"
		return false
	return receipt.ready

func _capture_conflict()->void:
	var current:=_auto_state()
	if _enforce_family:_hold_changed_locked(current)
	if not _conflict_autos.is_empty():return
	_conflict_autos=current
	_conflict_changed.clear()
	for p in auto_paths:
		if current[p]!=str(_known.get(p,"")):_conflict_changed.append(p)

## 手动保存成功后只确认首次冲突时看到的那份外部自动档；确认期间的新改动继续保留并暂停自动写。
func _confirm_autos()->bool:
	var current:=_auto_state()
	if _enforce_family and not _hold_changed_locked(current):
		error="手动档已保存。"+HOLD_FAILED
		_until=EVERY
		return false
	if _awaiting_resume:
		error="手动档已保存。"+HELD_BOTH if _enforce_family else AWAIT_RESUME_MESSAGE
		_until=EVERY
		return false
	if _conflict_autos.is_empty():
		error=""
		return true
	var matches:=true
	for p in auto_paths:
		var digest:=str(current[p])
		if digest.is_empty() or digest==SaveStore.UNREADABLE:
			error="手动档已保存；自动档暂时读不出，自动保存仍暂停并保留原档。请稍后重试或继续上次。"
			_until=EVERY
			return false
		if digest!=str(_conflict_autos.get(p,"")):matches=false
	if not matches:
		# 把确认期间的新改动留作下一轮明确确认；当前不更新 _known，不吞掉这一次变化。
		_conflict_autos=current.duplicate()
		_conflict_changed.clear()
		for p in auto_paths:
			if str(current[p])!=str(_known.get(p,"")):_conflict_changed.append(p)
		error="手动档已保存；自动档在确认期间又有变动，自动保存仍暂停并保留原档。请再次手动保存确认或继续上次。"
		_until=EVERY
		return false
	for p in auto_paths:
		_known[p]=str(current[p])
		_stamp=maxi(_stamp,_wall_candidate(p))
		_revision_floor=maxi(_revision_floor,_file_revision(p))
	var changed:Array=_conflict_changed.duplicate()
	# 手动确认不能授权覆盖外部换入的自动档。重新继续后同一指纹仍退出轮换。
	if _enforce_family:_exclude_held_locked()
	_conflict_autos.clear()
	_conflict_changed.clear()
	var candidates:Array[String]=[]
	for p in auto_paths:
		if not _bad.has(p) and p not in changed:candidates.append(p)
	if candidates.is_empty():
		_next=""
		_awaiting_resume=true
		error="手动档已保存。"+HELD_BOTH if _enforce_family else AWAIT_RESUME_MESSAGE
		_until=EVERY
		return false
	if _next not in candidates:_next=candidates[0]
	error=""
	return true

func read(game,manual_only:=false,expected:Dictionary={})->bool:
	var path:String=game.user_save
	error=""
	recovered=false
	loaded=""
	_read_manual=""
	if not _store.acquire(path):return false
	var ok:=_read_locked(game,path,manual_only,expected)
	_store.release()
	return ok

func _read_locked(game,path:String,manual_only:bool,expected:Dictionary)->bool:
	if SaveStore.restore_pending(path):return false
	var bound:=path==slot and auto_paths.size()==2
	var before:=_state(path) if bound or not expected.is_empty() else {"manual":_digest(path)}
	if before.values().has(SaveStore.UNREADABLE) or (not expected.is_empty() and before!=expected):return false
	var autos:=_auto_state(before) if bound else {}
	if bound and _enforce_family and active and expected.is_empty() and not _hold_changed_locked(autos):
		error=HOLD_FAILED
		return false
	var paths:=[path]
	if bound and not manual_only:paths.append_array(auto_paths)
	var times:={}
	var revisions:={}
	var order:={}
	for i in paths.size():
		revisions[paths[i]]=_file_revision(paths[i])
		times[paths[i]]=_wall_date(paths[i])
		order[paths[i]]=i
	paths.sort_custom(func(a,b):
		if revisions[a]>0 and revisions[b]>0 and revisions[a]!=revisions[b]:
			return revisions[a]>revisions[b]
		if times[a]!=times[b]:return times[a]>times[b]
		return order[a]<order[b])
	var failed:=[]
	var skipped_held:=false
	for p in paths:
		if not FileAccess.file_exists(p):continue
		if autos.has(p) and SaveStore.auto_held(p,autos[p]):
			skipped_held=true
			failed.append(p)
			continue
		if not _read_candidate(game,p):
			failed.append(p)
			continue
		# 同一把锁覆盖选档、实际读取、复核和基准登记。绕过锁的改写也不能成为新基准。
		var after:=_state(path) if before.size()==3 else {"manual":_digest(path)}
		if after!=before or SaveStore.restore_pending(path):
			active=false
			return false
		_receipt.clear()
		loaded=p
		if p==path:_read_manual=before.manual
		recovered=not failed.is_empty()
		if not bound:return true
		_watch_locked(before)
		for invalid in failed:_bad[invalid]=true
		# 自动档有一份损坏时不再写它。正常那份仍通过临时文件原子替换。
		_protect_other_autos(game,p)
		return true
	if skipped_held:error=HELD_ONLY
	return false

func begin(game,fresh:bool)->void:
	_guard=game.save_guard if "save_guard" in game and game.save_guard is SaveGuard else null
	# resume_loaded 的 mark_current 发生在读锁释放之后，只承认 read_at 对应的手动档。
	if not fresh and _guard!=null and loaded==game.user_save and not _read_manual.is_empty():
		_guard._known[loaded]=_read_manual
	_read_manual=""
	if slot.is_empty() or game.user_save!=slot:return
	_enforce_family=_title_slot(game)
	active=true
	_fresh=fresh
	error=""
	_wait=0.
	_until=0.
	_last=""
	_last_path=""
	_last_file=""
	_elapsed=0.
	_event=_progress(game)
	_changed=fresh

func _other(path:String)->String:
	return auto_paths[1] if path==auto_paths[0] else auto_paths[0]

func _progress(g)->int:
	var d=g.sim.days
	var st=d.tale
	var purse=d.purse
	return hash([st.key,st.away,st.puck,st.bear,st.bowl,d.wave,purse.coins,purse.owned,purse.cleared,
		d.ledger.total,g.sim.bag.money,g.sim.arcade,g.sim.done,g.sim.selected,g.sim.actor().zone,
		g.sim.people[0].look,g.sim.people[1].look,g.sim.people[2].look,g.sim.people[3].look,g.sim.people[4].look])

func tick(game,dt:float)->void:
	if not active or game.user_save!=slot:return
	_until-=dt
	_elapsed+=dt
	_wait-=dt
	if _wait>0.:return
	_wait=POLL
	var mark:=_progress(game)
	if mark!=_event:
		_event=mark
		_changed=true
	if _until>0. or not _changed and _elapsed<EVERY:return
	flush(game)

func _same_files()->bool:
	if _known.size()!=3:return false
	for p in _known:
		var known:=str(_known[p])
		if known.is_empty() or known==SaveStore.UNREADABLE or known!=_digest(p):return false
	return true

func _check_files()->bool:
	# 另一个仍在运行的窗口可能刚刚为相同字节发布了保护记录。
	if _same_files() and not SaveStore.auto_held(_next,_known.get(_next,"")):return true
	_capture_conflict()
	return false

func _alert(game,message:String)->bool:
	if _hold_failed:message=HOLD_FAILED
	if message!=error and is_instance_valid(game.ui) and game.ui.is_inside_tree():
		game.ui.notice(message)
	error=message
	_until=EVERY
	return false

func _lock_path()->String:
	return ProjectSettings.globalize_path(slot+".lock")

func _acquire_lock()->bool:
	return true if slot.is_empty() else _store.acquire(slot)

func _release_lock()->void:
	if not slot.is_empty():_store.release()

func _can_save(game)->bool:
	if not active or game.user_save!=slot or game.title.active or game.welcome.active:return false
	if game.snapping or game.eve.capturing:return false
	# 从封面误点重新开始，尚未翻过第一张纸条时保留上次的故事。
	return not (_fresh and game.tale.prior_save and game.sim.days.tale.key=="paper")

func _snapshot(game)->ConfigFile:
	var cfg:ConfigFile=game.sim.snapshot()
	if game.tale.before_cut():cfg.set_value("life","arriving",true)
	if game.outing.active and not game.outing.replay:
		var done:Dictionary=game.sim.done.duplicate()
		done[game.outing.BOOKMARK]=[game.outing.scene,game.outing.line]
		cfg.set_value("life","done",done)
	return cfg

## 刷新后最新候选可能来自别的槽。撤回用的是候选字节，不能借用另一格的现场收据。
func matches_auto_preview(preview:Dictionary)->bool:
	if _last_file.is_empty():return false
	if preview.sha256==_last_file:return true
	# 容许同一现场另存时没有时间戳或代次。只读已通过 Transfer 校验的候选，不改预览原件。
	var cfg:ConfigFile=preview.cfg
	if cfg.get_sections()!=PackedStringArray(["life"]):return false
	var body:=ConfigFile.new()
	for key in cfg.get_section_keys("life"):
		if key not in ["saved_ms","save_rev"]:body.set_value("life",key,cfg.get_value("life",key))
	return body.encode_to_text().sha256_text()==_last

## 面板在预览和确认时复核现场。双坏槽只允许已验档的手动原件保护现场，不改变轮换或上报写入。
func protects_scene(game,expected:Dictionary,manual_digest:String="")->bool:
	if not _can_save(game) or auto_paths.size()!=2 or _awaiting_resume or not _conflict_autos.is_empty():return false
	if expected.is_empty() or not _store.acquire(slot):return false
	var ok:=not SaveStore.restore_pending(slot)
	if ok and _enforce_family and not _same_files():
		_capture_conflict()
		ok=false
	ok=ok and _state(slot)==expected
	if ok and manual_digest.is_empty():
		var source:="auto_a" if _last_path==auto_paths[0] else "auto_b"
		ok=_last_path in auto_paths and expected[source]==_last_file and _snapshot(game).encode_to_text().sha256_text()==_last
	elif ok:
		ok=expected.manual==manual_digest and _same_files() and _manual_matches(game)
	_store.release()
	return ok

func _both_damaged()->bool:
	if auto_paths.size()!=2 or _known.size()!=3:return false
	for path in auto_paths:
		if not _bad.has(path) or _known[path]==SaveStore.ABSENT:return false
	return true

func _manual_matches(game)->bool:
	if not _both_damaged():return false
	var saved:=ConfigFile.new()
	if saved.load(slot)!=OK:return false
	for key in ["saved_ms","save_rev"]:
		if saved.has_section_key("life",key):saved.erase_section_key("life",key)
	return saved.encode_to_text()==_snapshot(game).encode_to_text()

func can_save_scene(game,expected:Dictionary)->bool:
	if not _can_save(game) or not _both_damaged() or game.outing.active or game.confirming_save():return false
	if _awaiting_resume or not _conflict_autos.is_empty() or _guard==null or _guard!=game.save_guard:return false
	if _guard._known.get(slot,"")!=expected.get("manual",SaveStore.ABSENT):return false
	if not _store.acquire(slot):return false
	var ok:=not SaveStore.restore_pending(slot) and _state(slot)==expected and _same_files()
	_store.release()
	return ok

func _prepare_scene(cfg:ConfigFile,expected:Dictionary,verified:String)->Variant:
	# save_at 已持有槽锁。只接受面板刚验过的完整现场和确认时的三份原件。
	if cfg.encode_to_text()!=verified or not _same_files() or _state(slot)!=expected:return false
	return prepare_save(cfg)

func save_scene(game,expected:Dictionary,verified:String)->bool:
	if not can_save_scene(game,expected):return false
	if _guard.needs_confirmation(slot):
		_guard.cancel()
		return false
	var prepare:=Callable(self,"_prepare_scene").bind(expected,verified)
	if not game.sim.save_at(slot,0,game.tale.before_cut(),expected.manual,0,prepare):return false
	var ok:=manual_saved(slot)
	if OS.has_feature("web"):game.browser.sync(ok)
	return ok

# 正常退出、挂起、章节与日常里程碑都走这里。回放和未确认的临时选择不进存档。
func flush(game)->bool:
	if not _can_save(game):return false
	# 暂停期间另一个槽也可能被替换，或上次无法发布。重试不更新待确认的原始快照。
	if _enforce_family and (_awaiting_resume or not _conflict_autos.is_empty() or _bad.has(_next)) and _store.acquire(slot):
		if not SaveStore.restore_pending(slot):_hold_changed_locked(_auto_state())
		_store.release()
		if _hold_failed:return _alert(game,HOLD_FAILED)
		if error==HOLD_FAILED:error=""
	if _awaiting_resume:
		if error.is_empty():error=AWAIT_RESUME_MESSAGE
		_until=EVERY
		return false
	if not _conflict_autos.is_empty():
		if not error.is_empty():
			_until=EVERY
			return false
		return _alert(game,"另一份进度有变动，自动保存已暂停。请用菜单里的「保存」确认。")
	if _next.is_empty() or _bad.has(_next):
		if not error.is_empty():
			_until=EVERY
			return false
		return _alert(game,HELD_BOTH if has_held_auto() else "自动档打不开，请用菜单里的「保存」另存进度。")
	writing.emit()
	var started:=Time.get_ticks_usec()
	var cfg:=_snapshot(game)
	# 同一次切后台可能收到多个系统消息。比较内容，不让两份自动档都变成同一帧。
	var digest:=cfg.encode_to_text().sha256_text()
	if digest==_last and _known.get(_last_path,"")==_last_file:
		# 现场没动，另一个进程仍可能替换了磁盘存档。去重时也要检查监视基准。
		if not _store.acquire(slot):
			written.emit(false,Time.get_ticks_usec()-started,false)
			return _alert(game,"另一份进度正在写入，自动保存已暂停。请稍后在菜单里手动保存。")
		var valid:=not SaveStore.restore_pending(slot) and _check_files()
		_store.release()
		if not valid:
			written.emit(false,Time.get_ticks_usec()-started,false)
			return _alert(game,"另一份进度有变动，自动保存已暂停。请用菜单里的「保存」确认。")
		_changed=false
		_elapsed=0.
		written.emit(true,Time.get_ticks_usec()-started,false)
		return true
	var validator:=Callable(self,"_check_files")
	var result:=_store.write_config(_next,cfg,null,0,validator,slot,Callable(self,"prepare_save"))
	if result!=SaveStore.Result.OK:written.emit(false,Time.get_ticks_usec()-started,true)
	match result:
		SaveStore.Result.BUSY:
			return _alert(game,"另一份进度正在写入，自动保存已暂停。请稍后在菜单里手动保存。")
		SaveStore.Result.CONFLICT:
			return _alert(game,"另一份进度有变动，自动保存已暂停。请用菜单里的「保存」确认。")
		SaveStore.Result.WRITE_FAILED:
			return _alert(game,"自动保存没成功，原进度还在。请检查设备空间。")
		SaveStore.Result.RENAME_FAILED:
			return _alert(game,"自动保存没成功，请在菜单里再存一次。")
		SaveStore.Result.INVALID_PATH:
			return _alert(game,"自动保存没成功，请在菜单里再存一次。")
	_last_path=_next
	_last_file=_known[_next]
	if not _bad.has(_other(_next)):_next=_other(_next)
	_last=digest
	_until=BETWEEN
	_elapsed=0.
	_changed=false
	error=""
	written.emit(true,Time.get_ticks_usec()-started,true)
	return true
