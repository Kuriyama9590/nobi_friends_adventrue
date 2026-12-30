extends SceneTree
## HY4 独立逻辑测试：life.tscn 两段配乐 winter_music.gd 的曲目流、混音、开关与留白。
## 只在后台静音隔离运行（--headless --audio-driver Dummy，APPDATA 指到 verify 目录），
## 不测声音输出、不写真实玩家存档、不像素检查。证据只写 game/builds/verify/snow_room_music/。
##
## 运行示例（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_room_music/appdata' | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/snow_room_music/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_room_music.gd -- --free-life `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow_room_music').Path 'run.log')
##
## 判据：用真实 life.tscn 的 _ready 与 _process 入口；观察 AudioStreamPlayer 的 stream / volume_db /
## stream_paused / playing 参数与 music.room / selected / levels，不替代游戏实现、不改判据。
const OUT:="res://builds/verify/snow_room_music/"
const DT:=0.05

var app:Node
var checks:=0
var errors:=0
var fails:Array[String]=[]
var rows:Array[String]=[]
var phase:="init"

func ck(ok:bool,label:String,detail:Variant=null)->void:
	checks+=1
	if ok:return
	errors+=1
	var line:="FAIL [%s] %s%s"%[phase,label," | "+str(detail) if detail!=null else ""]
	fails.append(line)
	print(line)

func note(label:String,detail:Variant=null)->void:
	rows.append("%s\t%s\t%s"%[phase,label,str(detail)])
	print("OBS ",label," | ",detail)

func ready_env()->bool:
	var ad:=DisplayServer.get_name()
	var drv:=AudioServer.get_driver_name()
	var ud:=OS.get_user_data_dir().replace("\\","/")
	if ad!="headless" or drv!="Dummy" or not ("snow_room_music" in ud or "verify" in ud):
		printerr("拒绝非隔离运行：需要 --headless --audio-driver Dummy 且 APPDATA 指向 verify 目录；当前 %s / %s / %s"%[ad,drv,ud])
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	return true

func frame(n:=1)->void:
	for _i in n:
		app._process(DT)

func vol(m:Node,i:int)->float:
	return m.players[i].volume_db

func paused(m:Node,i:int)->bool:
	return m.players[i].stream_paused

func set_actor(z:int,p:Vector2)->void:
	var a:Dictionary=app.sim.actor()
	app.sim.clear(app.sim.selected)
	a.zone=z
	a.p=app.sim.position_for(z,p,app.sim.selected)
	a.face=0.
	a.stair=-1.
	a.moving=false
	a.busy=""

func settle(m:Node,frames:=40)->void:
	# 用真实 _process 逐帧推进混音收敛，不直接写 levels / volume_db。
	frame(frames)

func find_button(txt:String)->Button:
	var b:Button=null
	for c in app.ui.content.find_children("*","Button",true,false):
		if (c as Button).text==txt:
			b=c
			break
	return b

func open_sound_tab()->bool:
	var tab:=find_button("声音与操作")
	if tab==null or not tab.is_visible_in_tree() or tab.disabled:return false
	tab.pressed.emit()
	return app.ui.daily.clock_tab=="声音与操作"

func press_switch(button:Button,what:String)->void:
	var ready:=is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled
	ck(ready,what+" 对应当前页可用按钮")
	if ready:button.pressed.emit()

func line_summary(b:Button)->String:
	## 新版纸页把行状态放在同一热区内的 Summary 子标签，不再拼进按钮文本。
	for c in b.find_children("Summary","Label",true,false):
		return (c as Label).text
	return ""

func find_eve_button(txt:String)->Button:
	for c in app.ui.content.find_children("*","Button",true,false):
		if txt in (c as Button).text:
			return c
	return null

func run()->void:
	phase="ready"
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.ui.hide()
	app.sim.date=24
	app.sim.time=19.5
	app.sim.pace=1.
	var m=app.music
	note("隔离环境","%s / %s / %s"%[DisplayServer.get_name(),AudioServer.get_driver_name(),OS.get_user_data_dir()])
	note("参数","LEVEL_DB=%s HOM=%s MARKET=%s REST=%s"%[m.LEVEL_DB,m.HOME,m.MARKET,m.REST])
	ck(m.LEVEL_DB==-8.,"LEVEL_DB 为 -8 dB")
	ck(m.TRACKS.size()==2 and m.players.size()==2,"两段曲目与两个播放器")
	ck(m.enabled,"默认开启背景音乐")
	ck(str(m.TRACKS[0].resource_path).ends_with("kitchen_tune.res"),"0 号是小屋曲目")
	ck(str(m.TRACKS[1].resource_path).ends_with("fair_tune.res"),"1 号是夜市曲目")

	phase="stream"
	for i in 2:
		var s=m.players[i].stream
		ck(s==m.TRACKS[i],"播放器 %d 绑定对应曲目"%i)
		var dur:float=s.get_length()
		ck(dur>10. and is_finite(dur),"播放器 %d 曲目流时长有效"%i,dur)
		var loop:Variant=null
		if "loop" in s:loop=s.loop
		elif "loop_mode" in s:loop=s.loop_mode!=AudioStreamWAV.LOOP_DISABLED
		ck(loop==true,"播放器 %d 曲目流循环开启"%i,{"class":s.get_class(),"loop":loop})
		note("曲目%d"%i,{"path":s.resource_path,"duration":snappedf(dur,0.001),"loop":loop,"class":s.get_class()})
	ck(m.players[0].stream!=m.players[1].stream,"两段曲目不重复")
	ck(vol(m,0)==-80. and vol(m,1)==-80.,"初始两条音轨静音",[vol(m,0),vol(m,1)])
	note("播放器初始暂停态",{"stream_paused":[paused(m,0),paused(m,1)],"playing":[m.players[0].playing,m.players[1].playing]})

	phase="home_market"
	set_actor(1,Vector2(5.5,4.81))
	ck(m.room(app)==m.HOME,"客厅判定为小屋曲目")
	settle(m,40)
	ck(m.selected==m.HOME,"客厅选中 0 号")
	ck(absf(vol(m,0)-m.LEVEL_DB)<.05 and absf(m.levels[0]-1.)<.001,"小屋升到满音量 -8 dB",[vol(m,0),m.levels[0]])
	ck(vol(m,1)==-80. and not m.players[1].playing,"夜市轨保持静音不播放",[vol(m,1),paused(m,1),m.players[1].playing])
	note("未选中轨暂停态",{"stream_paused":paused(m,1),"playing":m.players[1].playing})
	ck(not paused(m,0) and m.players[0].playing,"小屋轨解除暂停并播放")
	note("小屋满音量",{"db":snappedf(vol(m,0),0.001),"levels":m.levels})
	set_actor(0,Vector2(14.,21.85))
	ck(m.room(app)==m.HOME,"街上住宅区仍为小屋曲目")
	set_actor(0,Vector2(-12.,-40.))
	ck(m.room(app)==m.MARKET,"夜市街段判定为夜市曲目")
	settle(m,40)
	ck(m.selected==m.MARKET,"夜市选中 1 号")
	ck(absf(vol(m,1)-m.LEVEL_DB)<.05 and absf(m.levels[1]-1.)<.001,"夜市升到满音量 -8 dB",[vol(m,1),m.levels[1]])
	ck(vol(m,0)==-80. and paused(m,0),"小屋轨淡出后静音暂停")
	ck(not paused(m,1) and m.players[1].playing,"夜市轨解除暂停并播放")
	note("夜市满音量",{"db":snappedf(vol(m,1),0.001),"levels":m.levels})
	set_actor(18,Vector2(10.,10.))
	ck(m.room(app)==m.MARKET,"18 区判定为夜市曲目")
	set_actor(19,Vector2(10.,10.))
	ck(m.room(app)==m.MARKET,"19 区判定为夜市曲目")
	set_actor(20,Vector2(10.,10.))
	ck(m.room(app)==m.MARKET,"20 区判定为夜市曲目")
	set_actor(1,Vector2(5.5,4.81))
	ck(m.room(app)==m.HOME,"回客厅回到小屋曲目")

	phase="crossfade"
	set_actor(1,Vector2(5.5,4.81))
	settle(m,40)
	var home_db:=vol(m,0)
	set_actor(0,Vector2(-12.,-40.))
	m.mix(app,DT)
	ck(m.selected==m.MARKET and m.levels[0]>0. and m.levels[0]<1. and m.levels[1]>0. and m.levels[1]<1.,"小屋→夜市交叉淡化两轨同时非零",m.levels)
	ck(vol(m,0)>=m.LEVEL_DB-.1 and vol(m,0)<=m.LEVEL_DB and vol(m,1)>-80. and vol(m,1)<=m.LEVEL_DB,"交叉淡化两轨电平均在区间内",[vol(m,0),vol(m,1)])
	note("交叉淡化首帧",{"levels":m.levels,"db":[snappedf(vol(m,0),0.001),snappedf(vol(m,1),0.001)]})
	# 小屋淡出 1.18 秒（约 24 帧）、夜市淡入 1.18 秒；中途切回不残留。
	frame(10)
	ck(m.levels[0]>0. and m.levels[1]>0.,"交叉淡化中段两轨仍并行",m.levels)
	set_actor(1,Vector2(5.5,4.81))
	settle(m,40)
	ck(m.selected==m.HOME and absf(m.levels[0]-1.)<.001 and m.levels[1]==0. and paused(m,1),"中途切回小屋无夜市残留",m.levels)

	phase="menu_soft"
	set_actor(1,Vector2(5.5,4.81))
	settle(m,40)
	var full_db:=vol(m,0)
	app.ui.page="时光"
	m.mix(app,DT)
	ck(m.room(app)==m.HOME,"打开菜单不改变曲目选择")
	var target_db:float=m.LEVEL_DB+linear_to_db(sin(.48*PI*.5))
	ck(absf(m.levels[0]-.48)>.001 and m.levels[0]>.48,"菜单按 1.18 秒淡向 0.48",m.levels[0])
	settle(m,40)
	ck(absf(m.levels[0]-.48)<.002,"菜单稳定在 0.48",m.levels[0])
	ck(vol(m,0)<full_db and absf(vol(m,0)-target_db)<.08,"菜单变小声且符合 0.48 曲线",[full_db,vol(m,0),target_db])
	note("菜单变小声",{"full_db":snappedf(full_db,0.001),"menu_db":snappedf(vol(m,0),0.001),"expect":snappedf(target_db,0.001)})
	app.ui.page=""
	settle(m,40)
	ck(absf(vol(m,0)-full_db)<.01,"关闭菜单恢复到原音量",[full_db,vol(m,0)])
	app.ui.expanded=true
	settle(m,40)
	ck(absf(m.levels[0]-.48)<.002,"展开面板同样变小声",m.levels[0])
	app.ui.expanded=false
	settle(m,40)

	phase="sleep_and_pause"
	set_actor(2,Vector2(6.,4.98))
	settle(m,40)
	ck(m.room(app)==m.HOME,"卧室非睡觉时为小屋曲目")
	app.sim.people[app.sim.selected].busy="睡觉"
	ck(m.room(app)==m.REST,"睡觉时留出八音盒，背景音乐退场")
	m.mix(app,DT)
	ck(m.selected==m.REST,"睡觉选中 REST")
	settle(m,30)
	ck(vol(m,0)==-80. and paused(m,0) and vol(m,1)==-80. and paused(m,1),"睡觉后两轨静音暂停，不抢八音盒与鼓",[vol(m,0),vol(m,1)])
	note("睡觉静默",{"selected":m.selected,"levels":m.levels,"db":[vol(m,0),vol(m,1)]})
	app.sim.pace=0.
	ck(m.room(app)==m.REST,"暂停时背景音乐退场")
	settle(m,30)
	ck(vol(m,0)==-80. and paused(m,0) and vol(m,1)==-80. and paused(m,1),"暂停时两轨静音暂停")
	app.sim.pace=1.
	app.sim.people[app.sim.selected].busy=""
	ck(m.room(app)==m.HOME,"恢复速度与活动后回到小屋曲目")
	settle(m,40)
	ck(absf(vol(m,0)-m.LEVEL_DB)<.05 and not paused(m,0) and m.players[0].playing,"再次恢复后小屋曲目回到满音量",vol(m,0))
	ck(vol(m,1)==-80. and paused(m,1),"恢复后夜市轨不跟着响",vol(m,1))
	note("暂停再恢复",{"selected":m.selected,"db":snappedf(vol(m,0),0.001),"levels":m.levels})

	phase="time_page_switch"
	set_actor(1,Vector2(5.5,4.81))
	settle(m,40)
	var before_eve:bool=app.eve.audio
	app.ui.motion_off=true
	app.ui.show_page("时光")
	ck(app.ui.page=="时光","进入时光页")
	var hidden_tab:=find_button("声音与操作")
	ck(hidden_tab!=null and not hidden_tab.is_visible_in_tree(),"隐藏界面有未显示的标签")
	if hidden_tab!=null:hidden_tab.pressed.emit()
	ck(app.ui.daily.clock_tab=="存档与时间" and m.enabled and app.eve.audio==before_eve,"隐藏界面的回调不能切页或改声音")
	app.ui.show()
	app.ui.render()
	await process_frame
	ck(open_sound_tab(),"时光页进入声音与操作分区")
	var music_btn:=find_button("背景音乐")
	var foley_btn:=find_button("互动音效")
	ck(music_btn!=null and foley_btn!=null,"时光页有背景音乐与互动音效开关")
	var prefs:=ConfigFile.new()
	prefs.load(app.PREFS)
	var saved_music:bool=bool(prefs.get_value("sound","music",true))
	var saved_foley:bool=bool(prefs.get_value("sound","foley",true))
	ck(saved_music==m.enabled and saved_foley==app.eve.audio,"时光页显示的配置与运行态一致",[saved_music,m.enabled,saved_foley,app.eve.audio])
	press_switch(music_btn,"关闭背景音乐")
	ck(app.music.enabled==not saved_music,"时光页切换背景音乐生效")
	ck(app.eve.audio==before_eve,"背景音乐开关不干扰互动音效")
	ck(m.selected==m.REST and vol(m,0)==-80. and paused(m,0),"关闭后 silence 立即静音暂停",[m.selected,vol(m,0)])
	prefs.load(app.PREFS)
	ck(bool(prefs.get_value("sound","music",true))==app.music.enabled,"背景音乐开关写入隔离配置")
	ck(bool(prefs.get_value("sound","foley",true))==app.eve.audio,"互动音效配置未被背景音乐开关改写")
	app.ui.rebuild()
	var music_btn2:=find_button("背景音乐")
	ck(music_btn2!=null and line_summary(music_btn2)=="关","重绘后按钮状态跟随开关",line_summary(music_btn2) if music_btn2!=null else null)
	press_switch(music_btn2,"恢复背景音乐")
	ck(app.music.enabled==saved_music,"时光页可再次打开背景音乐")
	prefs.load(app.PREFS)
	ck(bool(prefs.get_value("sound","music",true))==saved_music,"重开也写回隔离配置")
	foley_btn=find_button("互动音效")
	press_switch(foley_btn,"切换互动音效")
	ck(app.eve.audio==not before_eve,"互动音效开关独立生效")
	ck(app.music.enabled==saved_music,"互动音效开关不干扰背景音乐")
	prefs.load(app.PREFS)
	ck(bool(prefs.get_value("sound","foley",true))==app.eve.audio,"互动音效写入隔离配置")
	ck(bool(prefs.get_value("sound","music",true))==saved_music,"背景音乐配置未被互动音效开关改写")
	app.ui.rebuild()
	press_switch(find_button("互动音效"),"恢复互动音效")
	ck(app.eve.audio==before_eve,"互动音效可恢复")
	app.ui.show_page("")
	settle(m,40)
	ck(absf(vol(m,0)-m.LEVEL_DB)<.05,"开关往返后小屋曲目回到满音量",vol(m,0))
	note("时光页开关",{"music":app.music.enabled,"foley":app.eve.audio,"db":snappedf(vol(m,0),0.001)})

	phase="journal_switch"
	app.ui.show_page("手帐")
	if app.sim.days.daily_home():
		app.ui.section("平安夜")
		ck(app.ui.section_name!="平安夜" and not app.ui.showing_eve_notes and find_eve_button("音效")==null,
				"日常手帐不露出圣诞纸条的音效按钮")
		app.tale.st.key="end"
		app._update_view()
		app.ui.render()
	ck(not app.sim.days.daily_home() and not app.tale.guiding(),"在故事通关后自由活动时检查圣诞纸条")
	app.ui.section("平安夜")
	ck(app.ui.page=="手帐" and app.ui.section_name=="平安夜","手帐平安夜页已打开",[app.ui.page,app.ui.section_name])
	var page_info:Array[String]=[]
	for c in app.ui.content.find_children("*","Button",true,false):
		page_info.append((c as Button).text)
	note("手帐平安夜按钮",", ".join(page_info))
	app.ui.showing_eve_notes=true
	app.ui.rebuild()
	ck(app.ui.showing_eve_notes,"翻到平安夜小纸条页")
	var j_foley:=find_eve_button("音效")
	ck(j_foley!=null and ("开" in j_foley.text)==app.eve.audio,"手帐页音效按钮反映共用开关",j_foley.text if j_foley else null)
	prefs.load(app.PREFS)
	ck(bool(prefs.get_value("sound","music",true))==app.music.enabled,"手帐页与时光页共用 sound/music 配置",[bool(prefs.get_value("sound","music",true)),app.music.enabled])
	# 手帐页只提供互动音效按钮，背景音乐通过共用开关与配置同步；用小纸条页按钮切换互动音效，
	# 再在时光页核对背景音乐同步与互不干扰。
	var j_foley_was:bool=app.eve.audio
	if j_foley:
		press_switch(j_foley,"手帐音效")
		ck(app.eve.audio==not j_foley_was,"手帐页互动音效按钮生效")
		ck(app.music.enabled==saved_music,"手帐页切音效不干扰背景音乐")
		prefs.load(app.PREFS)
		ck(bool(prefs.get_value("sound","foley",true))==app.eve.audio,"手帐页写入同一 sound/foley 配置")
		ck(bool(prefs.get_value("sound","music",true))==app.music.enabled,"手帐页写音效不动 sound/music")
		app.ui.rebuild()
		var j_foley2:=find_eve_button("音效")
		if j_foley2:
			ck(("开" in j_foley2.text)==app.eve.audio,"手帐音效按钮文字跟随共用开关",j_foley2.text)
			press_switch(j_foley2,"手帐恢复音效")
		ck(app.eve.audio==j_foley_was,"手帐页可恢复互动音效")
	app.ui.show_page("时光")
	ck(open_sound_tab(),"时光页声音与操作分区可复用")
	var sync_music:=find_button("背景音乐")
	ck(sync_music!=null and line_summary(sync_music)=="开","时光页显示与手帐一致的背景音乐状态",line_summary(sync_music) if sync_music!=null else null)
	if sync_music:
		press_switch(sync_music,"回到时光切换音乐")
		ck(app.music.enabled==not saved_music,"手帐之后在时光页切换背景音乐仍生效")
		app.ui.rebuild()
		press_switch(find_button("背景音乐"),"回到时光恢复音乐")
		ck(app.music.enabled==saved_music,"背景音乐恢复")
	app.ui.show_page("")
	settle(m,40)
	ck(absf(vol(m,0)-m.LEVEL_DB)<.05,"手帐与时光开关往返后音乐恢复",vol(m,0))
	note("手帐开关",{"music":app.music.enabled,"foley":app.eve.audio,"db":snappedf(vol(m,0),0.001)})

	phase="config_persist"
	# 不写真实存档：只检查隔离目录的 user://winter_camera.cfg 在重开时如何被读取。
	var started_enabled:bool=app.music.enabled
	m.enabled=not started_enabled
	prefs.load(app.PREFS)
	ck(bool(prefs.get_value("sound","music",true))==started_enabled,"隔离配置保留开关设定")
	var reopen:Node=load("res://snow_street/life.tscn").instantiate()
	root.add_child(reopen)
	reopen.set_process(false)
	await process_frame
	ck(reopen.music.enabled==started_enabled,"重新实例化 life.tscn 时读取开关设定",[reopen.music.enabled,started_enabled])
	ck(reopen.music.players.size()==2 and reopen.music.players[0].stream==reopen.music.TRACKS[0],"重开后两轨绑定不变")
	reopen.queue_free()
	app.music.enabled=started_enabled
	note("配置持续",{"cfg":ProjectSettings.globalize_path(app.PREFS),"started_enabled":started_enabled})

	phase="focus"
	set_actor(1,Vector2(5.5,4.81))
	settle(m,40)
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ck(not m.focused and m.selected==m.REST and vol(m,0)==-80. and paused(m,0),"失焦静音暂停")
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	ck(m.focused,"重新聚焦恢复标志")
	settle(m,40)
	ck(absf(vol(m,0)-m.LEVEL_DB)<.05 and not paused(m,0),"重新聚焦后音乐恢复",vol(m,0))
	note("失焦恢复",{"db":snappedf(vol(m,0),0.001)})

	var f:=FileAccess.open(OUT+"snow_room_music.tsv",FileAccess.WRITE)
	if f==null:
		printerr("FAIL 证据写盘失败 "+OUT)
		quit(3)
		return
	f.store_string("阶段\t观察\t数值\n"+"\n".join(rows)+"\n")
	f.close()
	app.queue_free()
	# 等节点退出和音频线程收回最后一段缓冲，再结束后台测试。
	await process_frame
	await create_timer(.16).timeout
	print("SNOW_ROOM_MUSIC %d checks, %d failures"%[checks,errors])
	print("未测：音频实际输出（--audio-driver Dummy）、像素与画面、真机触屏、真实存档与玩家目录")
	quit(1 if errors else 0)

func _initialize()->void:
	if not ready_env():
		quit(2)
		return
	run.call_deferred()
