extends RefCounted
## 仅正式生活入口启用。手动档始终独立；两个自动槽轮换，读档先试最近一次。
## 这里没有网络操作。游戏时钟能倒拨，排序用实际写入时刻。
const EVERY:=25.
const POLL:=.5
const BETWEEN:=3.
var slot:=""
var active:=false
var auto_paths:Array[String]=[]
var error:=""
var recovered:=false
var loaded:=""
var _known:={}
var _bad:={}
var _stamp:=0
var _next:=""
var _until:=0.
var _wait:=0.
var _event:=0
var _changed:=false
var _elapsed:=0.
var _last:=""
var _fresh:=false

func bind(path:String)->void:
	slot=path
	auto_paths.assign([slot.get_basename()+".auto_a.cfg",slot.get_basename()+".auto_b.cfg"])
	_watch()

func has_auto()->bool:
	for p in auto_paths:
		if FileAccess.file_exists(p):return true
	return false

func available(path:String)->bool:
	return FileAccess.file_exists(path) or (path==slot and has_auto())

func _digest(path:String)->String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "-"

func _date(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var modified:=FileAccess.get_modified_time(path)*1000
	var cfg:=ConfigFile.new()
	if cfg.load(path)==OK:
		var saved:Variant=cfg.get_value("life","saved_ms",0)
		if saved is int and saved>0 and absi(saved-modified)<10000:return saved
	return modified

func _watch()->void:
	_known.clear()
	_bad.clear()
	_stamp=0
	for p in [slot,auto_paths[0],auto_paths[1]]:
		_known[p]=_digest(p)
		_stamp=maxi(_stamp,_date(p))
	_next=auto_paths[0] if _date(auto_paths[0])<=_date(auto_paths[1]) else auto_paths[1]

func stamp()->int:
	_stamp=maxi(_stamp+1,int(Time.get_unix_time_from_system()*1000.))
	return _stamp

func manual_saved(path:String)->void:
	if path!=slot:return
	_known[path]=_digest(path)
	error=""

func read(game,manual_only:=false)->bool:
	var path:String=game.user_save
	recovered=false
	loaded=""
	if path!=slot or auto_paths.is_empty() or manual_only:
		if not game.sim.read_at(path):return false
		loaded=path
		if path==slot:_watch()
		return true
	var paths:=[path,auto_paths[0],auto_paths[1]]
	var times:={}
	for p in paths:times[p]=_date(p)
	paths.sort_custom(func(a,b):return times[a]>times[b])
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
		if _bad.has(_next):_next=_other(_next)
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
		if _known[p]=="" or _known[p]!=_digest(p):return false
	return true

func _alert(game,message:String)->bool:
	if message!=error and is_instance_valid(game.ui) and game.ui.is_inside_tree():
		game.ui.notice(message)
	error=message
	_until=EVERY
	return false

# 正常退出、挂起、章节与日常里程碑都走这里。回放和未确认的临时选择不进存档。
func flush(game)->bool:
	if not active or game.user_save!=slot or game.title.active or game.welcome.active:return false
	if game.snapping or game.eve.capturing:return false
	# 从封面误点重新开始，尚未翻过第一张纸条时保留上次的故事。
	if _fresh and game.tale.prior_save and game.sim.days.tale.key=="paper":return false
	if _next.is_empty() or _bad.has(_next):
		return _alert(game,"自动档打不开，请用菜单里的「保存」另存进度。")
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
		return true
	cfg.set_value("life","saved_ms",stamp())
	var temp:=_next+".part."+str(OS.get_process_id())
	if cfg.save(temp)!=OK:
		return _alert(game,"自动保存没成功，原进度还在。请检查设备空间。")
	if not _same_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		return _alert(game,"另一份进度有变动，自动保存已暂停。请用菜单里的「保存」确认。")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(_next))!=OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		return _alert(game,"自动保存没成功，请在菜单里再存一次。")
	_known[_next]=_digest(_next)
	if not _bad.has(_other(_next)):_next=_other(_next)
	_last=digest
	_until=BETWEEN
	_elapsed=0.
	_changed=false
	error=""
	return true
