extends RefCounted
signal writing
signal written(ok:bool,usec:int,changed:bool)
## 仅正式生活入口启用。手动档始终独立；两个自动槽轮换，读档先试最近一次。
## 这里没有网络操作。游戏时钟能倒拨，排序用实际写入时刻。
const SaveStore=preload("res://snow_street/save_store.gd")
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
var slot:=""
var _daily_slot:=false
var active:=false
var auto_paths:Array[String]=[]
var _store:=SaveStore.new()
var error:=""
var recovered:=false
var loaded:=""
var _known:={}
var _bad:={}
var _revision_floor:=0
var _conflict_autos:Dictionary={}
var _conflict_changed:Array[String]=[]
var _awaiting_resume:=false
var _stamp:=0
var _next:=""
var _until:=0.
var _wait:=0.
var _event:=0
var _changed:=false
var _elapsed:=0.
var _last:=""
var _fresh:=false

static func paths_for(path:String)->Array[String]:
	return [path.get_basename()+".auto_a.cfg",path.get_basename()+".auto_b.cfg"]

func last_activity(path:String)->int:
	# 两个家庭的修订号分别递增。跨家庭只按最后真实保存的时间选封面，不加载或改写存档。
	var latest:=_wall_date(path)
	for p in paths_for(path):latest=maxi(latest,_wall_date(p))
	return latest

func bind(path:String,daily_slot:=false)->void:
	slot=path
	_daily_slot=daily_slot
	auto_paths=paths_for(slot)
	_revision_floor=0
	_stamp=0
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

## 读档成功后，用独立状态验证其余自动槽，避免改变已经选中的生活进度。
## 圣诞故事允许在另一份完整旧档保护下修复缺时间的极小残件。
## 日常小家没有 0.4.0 旧档，读不出的自动档即使只剩一行也保留原件。
func _damaged_auto(game,path:String)->bool:
	if not FileAccess.file_exists(path):return false
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return true
	var modified:=FileAccess.get_modified_time(path)*1000
	if _saved_ms(cfg,modified)<=0 and not _substantial(cfg):return _daily_slot
	var sim:Variant=game.sim
	if sim is LifeState:
		var probe:=LifeState.new(sim.nav.street.paths)
		return not probe.read_at(path)
	return false

func _protect_other_autos(game,loaded_path:String)->void:
	for path in auto_paths:
		if path!=loaded_path and not _bad.has(path) and _damaged_auto(game,path):
			_bad[path]=true
	if _bad.has(_next):_next=_other(_next)

func _watch()->void:
	_known.clear()
	_bad.clear()
	_conflict_autos.clear()
	_conflict_changed.clear()
	_awaiting_resume=false
	for p in [slot,auto_paths[0],auto_paths[1]]:
		_known[p]=_digest(p)
		_stamp=maxi(_stamp,_wall_candidate(p))
		_revision_floor=maxi(_revision_floor,_file_revision(p))
	_next=auto_paths[1] if _newer(auto_paths[0],auto_paths[1]) else auto_paths[0]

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
func prepare_save(cfg:ConfigFile)->void:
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

func _capture_conflict(refresh:=false)->void:
	if not refresh and not _conflict_autos.is_empty():return
	_conflict_autos.clear()
	_conflict_changed.clear()
	for p in auto_paths:
		var now:=_digest(p)
		_conflict_autos[p]=now
		if now!=str(_known.get(p,"")):_conflict_changed.append(p)

## 手动保存成功后只确认首次冲突时看到的那份外部自动档；确认期间的新改动继续保留并暂停自动写。
func manual_saved(path:String)->bool:
	if path!=slot:return false
	_known[path]=_digest(path)
	_stamp=maxi(_stamp,_wall_candidate(path))
	_revision_floor=maxi(_revision_floor,_file_revision(path))
	if _awaiting_resume:
		if error.is_empty():error=AWAIT_RESUME_MESSAGE
		_until=EVERY
		return false
	if _conflict_autos.is_empty():
		error=""
		return true
	var current:Dictionary={}
	var matches:=true
	for p in auto_paths:
		current[p]=_digest(p)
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
	_conflict_autos.clear()
	_conflict_changed.clear()
	var candidates:Array[String]=[]
	for p in auto_paths:
		if not _bad.has(p) and p not in changed:candidates.append(p)
	if candidates.is_empty():
		_next=""
		_awaiting_resume=true
		error=AWAIT_RESUME_MESSAGE
		_until=EVERY
		return false
	if _next not in candidates:_next=candidates[0]
	error=""
	return true

func read(game,manual_only:=false)->bool:
	var path:String=game.user_save
	recovered=false
	loaded=""
	if path!=slot or auto_paths.is_empty() or manual_only:
		if not game.sim.read_at(path):return false
		loaded=path
		if path==slot:
			_watch()
			_protect_other_autos(game,path)
		return true
	var paths:=[path,auto_paths[0],auto_paths[1]]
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
	for p in paths:
		if not FileAccess.file_exists(p):continue
		if not game.sim.read_at(p):
			failed.append(p)
			continue
		_watch()
		loaded=p
		recovered=not failed.is_empty()
		for invalid in failed:_bad[invalid]=true
		# 自动档有一份损坏时不再写它。正常那份仍通过临时文件原子替换。
		_protect_other_autos(game,p)
		return true
	return false

func begin(game,fresh:bool)->void:
	if slot.is_empty() or game.user_save!=slot:return
	active=true
	_fresh=fresh
	error=""
	_wait=0.
	_until=0.
	_last=""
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
	for p in _known:
		var known:=str(_known[p])
		if known.is_empty() or known==SaveStore.UNREADABLE or known!=_digest(p):return false
	return true

func _check_files()->bool:
	if _same_files():return true
	_capture_conflict()
	return false

func _alert(game,message:String)->bool:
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

# 正常退出、挂起、章节与日常里程碑都走这里。回放和未确认的临时选择不进存档。
func flush(game)->bool:
	if not active or game.user_save!=slot or game.title.active or game.welcome.active:return false
	if game.snapping or game.eve.capturing:return false
	# 从封面误点重新开始，尚未翻过第一张纸条时保留上次的故事。
	if _fresh and game.tale.prior_save and game.sim.days.tale.key=="paper":return false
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
		return _alert(game,"自动档打不开，请用菜单里的「保存」另存进度。")
	writing.emit()
	var started:=Time.get_ticks_usec()
	var cfg:ConfigFile=game.sim.snapshot()
	if game.tale.before_cut():cfg.set_value("life","arriving",true)
	if game.outing.active and not game.outing.replay:
		var done:Dictionary=game.sim.done.duplicate()
		done[game.outing.BOOKMARK]=[game.outing.scene,game.outing.line]
		cfg.set_value("life","done",done)
	# 同一次切后台可能收到多个系统消息。比较内容，不让两份自动档都变成同一帧。
	var digest:=cfg.encode_to_text().sha256_text()
	if digest==_last:
		_changed=false
		_elapsed=0.
		written.emit(true,Time.get_ticks_usec()-started,false)
		return true
	var validator:=Callable(self,"_check_files")
	var result:=_store.write_config(_next,cfg,null,0,validator,slot,Callable(self,"prepare_save"))
	written.emit(result==SaveStore.Result.OK,Time.get_ticks_usec()-started,true)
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
	_known[_next]=_digest(_next)
	if not _bad.has(_other(_next)):_next=_other(_next)
	_last=digest
	_until=BETWEEN
	_elapsed=0.
	_changed=false
	error=""
	return true
