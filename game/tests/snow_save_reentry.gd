extends "res://tests/snow_save_same_mode.gd"
## 38 号。四次独立进程依次使用同一个新建的隔离用户目录，绝不在玩家目录建夹具。
## --isolated --phase=seed / cold / again / verify
const Store=Transfer.SaveStore
const PHASES:=["seed","cold","again","verify"]
const CASES:=["reject","confirm_a","confirm_b","both","second","during","only","new_start",
	"manual_first","reread","stale","transfer","blocked","later","desk","legacy",
	"default","deep","occupied","link","pending","recreated","many","plain","torn"]
const RECEIPT:="user://reentry_fixture.json"
var phase:=""
var receipt:Dictionary={}
var tx:=Transfer.new()
var mode:=""
var path:=""
var cp
var peer:State
var context:=""

func _initialize()->void:
	var root_dir:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").simplify_path().to_lower()+"/"
	var home:=OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower()
	var data:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	var args:=OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--phase="):phase=arg.trim_prefix("--phase=")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in args or phase not in PHASES or not home.begins_with(root_dir) \
			or not home.ends_with("/appdata") or not data.begins_with(home+"/") \
			or home!=OS.get_environment("LOCALAPPDATA").replace("\\","/").simplify_path().to_lower():
		printerr("ABORT 需要独立工程、隔离用户目录、无头静音和指定阶段")
		quit(2)
		return
	if phase=="seed":
		if not DirAccess.get_files_at("user://").is_empty():
			quit(2)
			return
	else:
		if not FileAccess.file_exists(RECEIPT):
			quit(2)
			return
		var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string(RECEIPT))
		if not prior is Dictionary or prior.get("phase")!=PHASES[PHASES.find(phase)-1]:
			quit(2)
			return
		receipt=prior
	print("ENV ",Engine.get_version_info().string," ",DisplayServer.get_name()," ",AudioServer.get_driver_name()," phase=",phase," pid=",OS.get_process_id())
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	return super.check(ok,context+" "+label)

func bind_case(g,name:String,daily:bool)->void:
	context=mode+"/"+name
	g.sim.bag.money=150
	g.title.story_path="user://r_"+name+".cfg"
	g.title.daily_path="user://r_"+name+".daily.cfg"
	if name in ["default","deep"]:
		var folder:="user://"
		if name=="deep":
			folder+="legacy/"+"d".repeat(maxi(8,202-ProjectSettings.globalize_path("user://").length()))+"/"
			check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))==OK,"建立隔离旧路径")
		g.title.story_path=folder+"winter_life_1.cfg"
		g.title.daily_path=folder+"winter_life_1.daily.cfg"
	path=g.title.daily_path if daily else g.title.story_path
	g.user_save=path
	cp=g.autosave
	cp.active=false
	cp.bind(path,daily)

func foreign(i:int,rev:int=1000)->ConfigFile:
	peer.minutes=710.+i
	var cfg:=peer.snapshot()
	cfg.set_value("life","save_rev",rev+i)
	cfg.set_value("life","saved_ms",receipt.stamp+60000)
	return cfg

func inject(i:int,rev:int=1000)->String:
	var dest:String=cp.auto_paths[i]
	var cfg:=foreign(i,rev)
	check(cfg.save(dest)==OK and not tx.decode_and_validate(FileAccess.get_file_as_bytes(dest),mode).is_empty(),"外部写入完整格 "+str(i))
	return FileAccess.get_sha256(dest)

func marker(i:int,suffix:=".hold")->String:
	return ProjectSettings.globalize_path(cp.auto_paths[i]+suffix)

func put_fixture(dest:String,bytes:PackedByteArray)->bool:
	var file:=FileAccess.open(dest,FileAccess.WRITE)
	if file==null:return false
	file.store_buffer(bytes)
	file.close()
	return FileAccess.get_file_as_bytes(dest)==bytes

func held_record(i:int,digest:String)->bool:
	var body:PackedByteArray=("snow-hold-1\n"+digest+"\n"+(cp.auto_paths[i].get_file().to_lower()+"\n"+digest).sha256_text()+"\n").to_ascii_buffer()
	for suffix in [".hold",".hold2"]:
		if FileAccess.file_exists(marker(i,suffix)) and FileAccess.get_file_as_bytes(marker(i,suffix))==body:return true
	return false

func same_kept(kept:Dictionary)->bool:
	for key in kept:
		if Store.fingerprint(cp.auto_paths[int(key)])!=kept[key]:return false
	return true

func begin_again(g)->void:
	cp.begin(g,true)
	if g.tale.prior_save and g.sim.days.tale.key=="paper":
		var before:=tx.fingerprints(path)
		check(not cp.flush(g) and tx.fingerprints(path)==before,"重开故事翻页前不落盘")
		g.sim.pace=1.
		g.tale.choose()
		check(not g.tale.prior_save,"翻过首张纸条后再测轮写")

func seed_case(g,name:String)->void:
	var one:=1 if name=="confirm_b" else 0
	var kept:={}
	if name=="legacy":
		var old:ConfigFile=g.sim.snapshot()
		old.set_value("life","minutes",618.)
		check(old.save(cp.auto_paths[0])==OK,"无基准旧档仅放入一格，无代次与毫秒")
		return
	g.sim.minutes=520.
	cp.begin(g,true)
	if name!="only":
		g.save_game()
		for i in 2:
			g.sim.minutes+=1.
			if not check(cp.flush(g),"准备本机自动格 "+str(i)):return
	var prior:=tx.fingerprints(path)
	if name in ["plain","torn"]:
		var suffix:=".hold" if name=="plain" else ".hold~"
		var invalid:PackedByteArray=("snow-hold-1\n"+prior.auto_a+"\n"+"0".repeat(64)+"\n").to_ascii_buffer()
		if name=="torn":invalid=invalid.slice(0,60)
		check(put_fixture(marker(0,suffix),invalid),"放入同名无效文件")
		receipt[context+"/junk"]=FileAccess.get_sha256(marker(0,suffix))
		return
	if name in ["default","deep"]:
		print("PATH ",context," cfg=",marker(0,"").length()," old=",marker(0,".hold."+"a".repeat(64)).length()," new=",marker(0).length()," stage=",marker(0,".hold~").length())
	if name=="link":
		if not DirAccess.dir_exists_absolute(marker(0)):
			check(DirAccess.make_dir_absolute(marker(0))==OK,"同名目录夹具")
		var parent:=DirAccess.open(marker(0).get_base_dir())
		var linked:=parent.is_link(marker(0).get_file())
		print("LINK ",context," reparse=",linked)
		if "--junction" in OS.get_cmdline_user_args():check(linked,"检测到隔离目录内的重解析点")
		check(not cp.has_held_auto() if cp.has_method("has_held_auto") else true,"同名目录不认领本机档")
	kept[str(one)]=inject(one)
	if name=="both":kept["1"]=inject(1)
	if name in ["blocked","occupied"]:
		check(put_fixture(marker(one),"occupied by fixture".to_ascii_buffer()),"建立同名文件模拟记录路径占用")
		if name=="blocked":check(put_fixture(marker(one,".hold2"),"other fixture".to_ascii_buffer()),"备用名也占用")
	if name=="reread":
		check(cp.read(g) and cp.loaded!=cp.auto_paths[one] and g.sim.bag.money!=73,"未先触发写入，直接继续也不选外部替换")
	elif name=="manual_first":
		g.save_game()
		check(Store.fingerprint(path)!=prior.manual,"未先自动写时保留手动保存功能")
	elif name=="desk":
		# 本例先在正常基准上打开面板，再换掉非现场格。
		cp.active=false
		cp.bind(path,mode=="daily")
		cp.begin(g,false)
		g.sim.minutes+=1.
		g.open_save_desk()
		var desk=g.save_desk
		var replaced:int=cp.auto_paths.find(cp._other(cp._last_path))
		kept={str(replaced):inject(replaced,3000)}
		desk._home()
		check(not desk._usable,"刷新已打开的面板后拒绝借用旧收据")
		desk.close()
	else:
		if name!="reject":g.sim.minutes+=1.
		check(not cp.flush(g) and same_kept(kept),"冲突停写，原字节保留")
		if name=="blocked":
			var collision:=marker(one)
			check("保护记录" in cp.error and FileAccess.get_file_as_string(collision)=="occupied by fixture","保护记录受阻明确提示，不覆盖占位文件")
			check(DirAccess.remove_absolute(collision)==OK,"仅释放自建占位文件")
			check(not cp.flush(g) and held_record(one,kept[str(one)]),"仍暂停时重试记录成功")
		if name=="during":
			kept["0"]=inject(0,1500)
			kept["1"]=inject(1)
			g.save_game()
			check("确认期间" in cp.error and same_kept(kept),"确认期间 A 再变且 B 换入，拒绝认可")
		elif name in ["confirm_a","confirm_b","both","second","transfer"]:
			g.save_game()
			if name=="second":
				kept["1"]=inject(1)
				check(not cp.flush(g),"已保留 A 后再发现 B")
				g.save_game()
			for i in 3:
				g.sim.minutes+=1.
				check(cp.flush(g)==(kept.size()==1) and same_kept(kept),"手动确认后第 %d 轮保留原件"%(i+1))
			if kept.size()==2:
				g.save_game()
				check(not cp.flush(g) and same_kept(kept) and "保存" in cp.error,"两格均受保护，重复手动保存无自动覆盖")
		elif name=="later":
			kept["1"]=inject(1)
			check(not cp.flush(g),"首次拒绝后又有另一格变化")
		elif name=="many":
			for i in 8:
				kept["0"]=inject(0,2000+i)
				check(not cp.flush(g) and held_record(0,kept["0"]),"多次变动换代 "+str(i))
			var count:=0
			for leaf in DirAccess.get_files_at("user://"):
				if leaf.begins_with(cp.auto_paths[0].get_file()+".hold"):count+=1
			check(count==1,"连续八次替换仅留当前一份记录")
	for key in kept:
		check(held_record(int(key),kept[key]),"退出前已发布对应指纹的原子保护记录 "+key)
	if name=="pending":
		check(DirAccess.rename_absolute(marker(0),marker(0,".hold~"))==OK,"模拟完整暂存尚未改名")
	if name=="recreated":
		check(DirAccess.remove_absolute(ProjectSettings.globalize_path(cp.auto_paths[0]))==OK,"移走测试格，模拟原位新建")
		kept={}
	if name=="stale":
		var different:ConfigFile=g.sim.snapshot()
		different.set_value("life","minutes",603.)
		different.set_value("life","save_rev",9000)
		check(different.save(cp.auto_paths[0])==OK,"离线换回与标记不同的完整正文")
		kept={}
	receipt[context+"/kept"]=kept

func restore_case(g,kept:Dictionary)->void:
	var before:=tx.fingerprints(path)
	var previous:=tx.latest_local_progress(mode,path)
	if not check(not previous.is_empty() and previous.sha256!=kept["0"],"恢复前的撤回候选来自未受保护格"):return
	var other:=FileAccess.get_file_as_bytes(cp.auto_paths[0])
	var busy:=Store.new()
	if not check(busy.acquire(path),"占用槽锁"):return
	check(not cp.read(g) and tx.fingerprints(path)==before,"占锁时不读不写")
	busy.release()
	var journal:=ProjectSettings.globalize_path(path+Store.RESTORE_SUFFIX)
	if not check(DirAccess.make_dir_absolute(journal)==OK,"模拟未决恢复"):return
	check(not cp.read(g) and not cp.flush(g) and tx.fingerprints(path)==before,"未决期间原件不动")
	check(DirAccess.remove_absolute(journal)==OK,"释放本次空日志夹具")
	if not check(tx.safe_write_bytes(mode,path,other,"",before),"玩家明确选中同一份外部内容后允许导入"):return
	check(not FileAccess.file_exists(marker(0)) and not FileAccess.file_exists(marker(0,".hold~")),"确认归档后回收旧保护记录")
	var backup:String=tx.last_metadata.backup_dir
	for key in ["manual","auto_a","auto_b"]:
		check(Store.fingerprint(backup+"/"+key+".cfg")==before[key],"三格归档 "+key)
	var installed:=tx.fingerprints(path)
	check(cp.read(g,true,installed) and cp.loaded==path and g.sim.bag.money==73,"同指纹手动安装后按回执明确读取")
	check(not tx.safe_write_bytes(mode,path,previous.bytes,"",before) and tx.fingerprints(path)==installed,"过期预览不能撤回")
	if not check(tx.safe_write_bytes(mode,path,previous.bytes,"",installed) and FileAccess.get_file_as_bytes(path)==previous.bytes,"撤回到原现场字节"):return
	check(not FileAccess.file_exists(marker(0)),"撤回不复活旧记录")
	check(cp.read(g,true,tx.fingerprints(path)) and g.sim.bag.money!=73,"撤回后手动回读")
	cp.begin(g,false)
	for i in 2:
		g.sim.minutes+=1.
		check(cp.flush(g) and FileAccess.file_exists(cp.auto_paths[i]),"明确恢复后正常轮写 "+str(i))
	receipt[context+"/kept"]={}

func resume_case(g,name:String,daily:bool)->void:
	var before:=tx.fingerprints(path)
	if not check(before==receipt.get(context+"/files",{}),"前一进程退出后原字节仍在"):return
	var kept:Dictionary=receipt.get(context+"/kept",{})
	check(same_kept(kept),"已知冲突格未遭覆盖")
	if name in ["stale","recreated"]:check(not FileAccess.file_exists(marker(0)),"重绑回收已失效的本槽保护记录")
	if name=="pending":check(held_record(0,kept["0"]) and not FileAccess.file_exists(marker(0,".hold~")),"完整暂存恢复为正式保护记录")
	if name=="occupied":check(FileAccess.get_file_as_string(marker(0))=="occupied by fixture" and FileAccess.file_exists(marker(0,".hold2")),"同名普通文件原样保留，备用名生效")
	if name=="link":check(DirAccess.dir_exists_absolute(marker(0)) and FileAccess.file_exists(marker(0,".hold2")),"同名目录或链接保留，备用名生效")
	if name in ["plain","torn"]:
		check(FileAccess.get_sha256(marker(0,".hold" if name=="plain" else ".hold~"))==receipt[context+"/junk"],"校验失败或残片不能误锁或被删除")
	if name=="only":
		check(cp.last_activity(path,daily)==0,"仅有异动格时不推荐该进度")
		check(not cp.read(g) and cp.loaded.is_empty() and "保留" in cp.error,"仅剩异动格时拒绝自动接管并提示")
		check(tx.latest_local_progress(mode,path).is_empty() and tx.fingerprints(path)==before,"无本机候选，不把保留格当成现场")
		if phase=="verify":
			check(cp.ready_for_start(g,daily),"只有保留格仍可自主重开")
			begin_again(g)
			g.sim.minutes+=1.
			check(cp.flush(g) and same_kept(kept) and FileAccess.file_exists(cp.auto_paths[1]),"重开只写另一空格")
		return
	if name=="new_start":
		check(cp.ready_for_start(g,daily),"允许重开，原件继续保留")
		begin_again(g)
	else:
		if not check(cp.read(g) and g.sim.bag.money!=73 and tx.fingerprints(path)==before,"重新继续选择原档且读取不写盘"):return
		if name=="legacy" and phase=="cold":check(g.sim.minutes==618.,"没有来源标记的旧档照常续玩")
		if name=="stale" and phase=="cold":check(g.sim.minutes==603. and cp.loaded==cp.auto_paths[0],"旧指纹失效，不误锁新正文")
		cp.begin(g,false)
		if not kept.is_empty():
			var latest:=tx.latest_local_progress(mode,path)
			check(not latest.is_empty() and not latest.sha256 in kept.values(),"备份候选跳过保留格")
			check(cp.last_activity(path,daily)<receipt.stamp+60000 or cp._wall_date(cp.loaded)>=receipt.stamp+60000,"封面不被高时间异动格抢占")
	if name=="transfer" and phase=="cold":
		restore_case(g,kept)
		return
	var untouched:=Store.fingerprint(path)
	for i in 3:
		g.sim.minutes+=1.
		var ok:bool=cp.flush(g)
		check(ok==(kept.size()<2) and same_kept(kept) and Store.fingerprint(path)==untouched,"第 %d 轮自动保存去向及字节"%(i+1))
	if kept.size()==2:
		check("保存" in cp.error,"双保留格有手动保存提示")
		g.save_game()
		check(same_kept(kept) and Store.fingerprint(path)!=untouched,"双格停写仍允许手动保存")
	elif kept.is_empty():
		var after:=tx.fingerprints(path)
		check(after.auto_a!=before.auto_a and after.auto_b!=before.auto_b,"两格恢复正常轮换")

func run()->void:
	if phase=="seed":receipt.stamp=int(Time.get_unix_time_from_system()*1000.)
	var completed:=0
	for daily in [false,true]:
		var g=Life.instantiate()
		g.music.enabled=false
		g.eve.audio=false
		g.chatter.enabled=false
		root.add_child(g)
		g.set_process(false)
		mode="daily" if daily else "story"
		tx.world_paths=g.district.get_meta("paths")
		peer=State.new(tx.world_paths)
		if daily:
			g.tale.begin_daily()
			peer.days.tale.key=State.Days.Tale.DAILY
			peer.days.first_christmas=false
			peer.days.purse.unlock()
		else:g.tale.begin()
		peer.bag.money=73
		for name in CASES:
			bind_case(g,name,daily)
			if phase=="seed":seed_case(g,name)
			else:resume_case(g,name,daily)
			receipt[context+"/files"]=tx.fingerprints(path)
			completed+=1
		cp.active=false
		g.queue_free()
		await process_frame
	check(completed==CASES.size()*2,"两种模式阶段执行完毕")
	receipt.phase=phase
	var file:=FileAccess.open(RECEIPT,FileAccess.WRITE)
	if not check(file!=null,"写下一进程夹具清单"):
		quit(1)
		return
	file.store_string(JSON.stringify(receipt))
	file.close()
	print("REENTRY ",phase," checks=",checks," failures=",failures," cases=",completed)
	quit(1 if failures else 0)
