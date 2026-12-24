extends SceneTree
## HY4 的主题映射测试。主会话改用真实播放位置、暂停和自然收尾校验，不改写混音状态。
## 只经真实 life.tscn 实例与 m.mix(app,.05) / app._process 验证，不放真声音、不读真实玩家目录。
## 后台静音隔离：--headless --audio-driver Dummy -- --free-life --isolated，APPDATA 指向 snow_theme_music。
const OUT:="res://builds/verify/snow_theme_music/"
const DT:=0.05

var app:Node
var m:Node
var checks:=0
var errors:=0
var phase:="init"
var rows:Array[String]=[]
var fails:Array[String]=[]

func ck(ok:bool,label:String,detail:Variant=null)->void:
	checks+=1
	if ok:return
	errors+=1
	var line:="FAIL [%s] %s%s"%[phase,label," | "+str(detail) if detail!=null else ""]
	fails.append(line)
	print(line)
	rows.append(line)

func note(label:String,detail:Variant=null)->void:
	rows.append("%s\t%s\t%s"%[phase,label,str(detail)])
	print("OBS ",label," | ",detail)

func env_ok()->bool:
	var flags:=OS.get_cmdline_user_args()
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not "--free-life" in flags or not "--isolated" in flags \
			or not "snow_theme_music" in ud:
		printerr("拒绝非隔离运行：需要 --headless --audio-driver Dummy -- --free-life --isolated 且 APPDATA 指向 snow_theme_music")
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	return true

func step(n:=1,dt:=DT)->void:
	for _i in n:m.mix(app,dt)

func set_actor(z:int,p:Vector2)->void:
	var a:Dictionary=app.sim.actor()
	app.sim.clear(app.sim.selected)
	a.zone=z
	a.p=app.sim.position_for(z,p,app.sim.selected)
	a.face=0.
	a.stair=-1.
	a.moving=false
	a.busy=""

func key(k:String,line:=0)->void:
	app.tale.st.key=k
	app.tale.st.line=line
	app.tale.st.away=false

func leave_story(z:=1,p:=Vector2(5.5,4.81))->void:
	app.tale.st.key=""
	app.tale.st.line=0
	app.tale.st.away=false
	set_actor(z,p)

func vol(i:int)->float:
	return m.players[i].volume_db

func main()->void:
	phase="ready"
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.ui.hide()
	m=app.music
	await process_frame
	app.sim.date=24
	app.sim.time=19.5
	app.sim.pace=1.
	m=app.music
	note("隔离环境","%s / %s / %s / %s"%[DisplayServer.get_name(),AudioServer.get_driver_name(),
		OS.get_user_data_dir()," ".join(OS.get_cmdline_user_args())])
	ck(m.THEMES.size()==7 and m.players.size()==2,"7 首故事主题与 2 条普通循环轨")
	var names:Array=m.THEMES.keys()
	note("主题清单",", ".join(PackedStringArray(names)))
	for k in names:
		var s:AudioStream=m.THEMES[k]
		ck(s!=null,"主题 %s 资源存在"%k)
		if s==null:continue
		var dur:float=s.get_length()
		var lp:Variant=null
		if k=="bedtime":ck(absf(dur-83.9)<.1,"睡前用 Cozy Keepsake，保留结尾的余响",dur)
		if "loop" in s:lp=s.loop
		elif "loop_mode" in s:lp=s.loop_mode!=AudioStreamWAV.LOOP_DISABLED
		ck(dur>10. and is_finite(dur),"主题 %s 时长有效"%k,snappedf(dur,0.001))
		ck(lp==false,"主题 %s 非循环"%k,{"class":s.get_class(),"loop":lp})
		note("主题 %s"%k,{"path":s.resource_path,"dur":snappedf(dur,0.001),"loop":lp})
	for i in 2:
		var s:AudioStream=m.players[i].stream
		var lp:Variant=null
		if "loop" in s:lp=s.loop
		elif "loop_mode" in s:lp=s.loop_mode!=AudioStreamWAV.LOOP_DISABLED
		ck(lp==true,"普通循环轨 %d 循环开启"%i,lp)

	phase="cues_and_room"
	ck(m.THEMES.size()==7,"主题 7 首")
	ck(m.cue("paper")=="hills" and m.cue("street")=="hills" and m.cue("menu")=="hills" and m.cue("scarf")=="hills","hills 主题映射")
	ck(m.cue("market")=="outing" and m.cue("milk")=="outing" and m.cue("poster")=="outing","outing 主题映射")
	ck(m.cue("pages")=="bedtime" and m.cue("book")=="bedtime" and m.cue("sewing")=="bedtime" and m.cue("clock")=="bedtime","bedtime 主题映射")
	ck(m.cue("hearth")=="music_box","music_box 主题映射")
	ck(m.cue("parcels")=="keepsake" and m.cue("breakfast")=="keepsake","keepsake 主题映射")
	ck(m.cue("album")=="reprise" and m.cue("mantel")=="reprise","reprise 主题映射")
	ck(m.cue("lunch")=="hearthside","hearthside 主题映射")
	ck(m.cue("pot")=="" and m.cue("morning")=="" and m.cue("encore")=="","留白段无主题")
	# 真实 app.tale.st.key 触发各主题，且与普通区域轨互斥。
	set_actor(1,Vector2(5.5,4.81))
	ck(m.room(app)==m.HOME,"自由逛街选小屋循环轨")
	key("paper")
	ck(m.room(app)==m.HOME,"故事纸页时为小屋区")
	step(2)
	ck(m.theme=="hills" and m.selected==m.REST,"paper 触发 hills 并让普通轨退场",[m.theme,m.selected])
	ck(m.amount>0. and not m.lead.stream_paused and m.lead.playing,"hills 声部淡入播放",m.amount)
	ck(vol(0)==-80. and vol(1)==-80.,"主题播放时两条普通轨静音",[vol(0),vol(1)])
	note("paper->hills",{"theme":m.theme,"amount":snappedf(m.amount,0.001),"room":m.selected,"lead_db":snappedf(m.lead.volume_db,0.001)})

	phase="segment_cross_page"
	key("paper",3)
	step(20)
	var a_hills:float=m.amount
	await create_timer(.13).timeout
	var pos_hills:float=m.lead.get_playback_position()
	ck(a_hills>0.9 and m.theme=="hills" and not m.ended,"同段跨行不重置",[a_hills,pos_hills,m.theme])
	note("跨行不断",{"theme":m.theme,"amount":snappedf(a_hills,0.001),"pos":snappedf(pos_hills,0.001)})
	key("scarf")
	step(10)
	ck(m.theme=="hills" and m.amount>=a_hills-.001,"同段跨页不重置主题",[m.theme,a_hills,m.amount])
	note("跨页不断",{"theme":m.theme,"amount":snappedf(m.amount,0.001),"pos":snappedf(m.lead.get_playback_position(),0.001)})
	# 同一主题段内跨到普通区域，主题不重启，普通轨仍淡入。
	key("scarf",2)
	set_actor(0,Vector2(-12.,-40.))
	step(1)
	ck(m.theme=="hills" and m.selected==m.REST,"普通区域同段跨行不触发主题也不重启",[m.theme,m.selected])
	ck(m.amount>=a_hills-.001,"普通区域同段跨行不重置",[m.theme,m.amount])
	ck(vol(0)==-80. and vol(1)==-80.,"主题仍在时普通轨留白",[vol(0),vol(1)])
	note("普通区域留白",{"room":m.selected,"theme":m.theme,"amount":snappedf(m.amount,0.001),"db":[vol(0),vol(1)]})

	phase="all_themes"
	# 按实际 ORDER 从头到尾快速推进，核对 7 首主题各由真实 key 触发。
	var order:Array=app.tale.st.ORDER
	var seen:={}
	var break_keys:={}
	for k in order:
		key(k)
		step(1)
		var w:String=m.cue(k)
		if w!="":
			step(20)
			ck(m.theme==w,"%s 触发 %s"%[k,w],m.theme)
			ck(m.selected==m.REST and vol(0)==-80. and vol(1)==-80.,"%s 与普通轨互斥"%k,[m.selected,vol(0),vol(1)])
			seen[w]=true
		elif m.room(app)==m.REST:
			break_keys[k]=true
	ck(seen.size()==7,"7 首主题全部由真实故事 key 触发过",seen)
	note("触发记录",{"themes":seen.keys(),"rest_keys":break_keys.keys()})

	phase="rest_and_focus"
	key("paper")
	step(38)
	await create_timer(.24).timeout
	var playback:AudioStreamPlayback=m.lead.get_stream_playback()
	var played:float=m.lead.get_playback_position()
	ck(played>.05,"后台播放位置实际推进",played)
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	step(6)
	ck(not m.focused and m.amount==0. and m.theme=="hills" and m.lead.stream_paused,"失焦立即静音")
	ck(m.selected==m.REST and vol(0)==-80. and vol(1)==-80.,"失焦两轨静音")
	await create_timer(.16).timeout
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	step(24)
	await create_timer(.1).timeout
	ck(m.focused and is_equal_approx(m.amount,1.) and not m.lead.stream_paused,"重新聚焦淡入")
	ck(playback==m.lead.get_stream_playback() and m.lead.get_playback_position()>=played,"从原位置接续")
	app.toggle_sound(true)
	step(3)
	ck(not m.enabled and m.amount==0. and m.lead.stream_paused,"关闭音乐")
	app.toggle_sound(true)
	step(24)
	ck(m.enabled and not m.lead.stream_paused and playback==m.lead.get_stream_playback(),"再开保位")
	app.sim.pace=0.
	step(1)
	ck(m.amount>0. and m.amount<1.,"暂停先淡出")
	step(9)
	ck(m.amount==0. and m.lead.stream_paused,"暂停后归零")
	app.sim.pace=1.
	step(24)
	ck(playback==m.lead.get_stream_playback() and m.theme=="hills" and m.amount==1.,"恢复进度")
	app.tale.st.away=true
	step(30)
	ck(m.amount==0. and m.lead.stream_paused and m.selected!=m.REST,"出去散步可听普通轨")
	app.tale.st.away=false
	step(30)
	ck(playback==m.lead.get_stream_playback() and m.amount==1.,"回来继续听原段")
	playback=null
	for k in ["pot","midnight","quilt","morning","answer","encore"]:
		key(k)
		step(24)
		ck(m.amount==0. and m.lead.volume_db==-80. and m.selected==m.REST and vol(0)==-80. and vol(1)==-80.,"留白",k)
	phase="jump_and_leave"
	for k in ["market","lunch","paper","pages","morning","album"]:
		key(k)
		step(3)
	step(40)
	ck(m.theme=="reprise" and m.amount==1. and m.lead.playing,"连跳后只听最后一首")
	leave_story()
	step()
	ck(m.amount>0. and m.amount<1.,"离开淡出")
	step(35)
	ck(m.amount==0. and vol(0)==m.LEVEL_DB and vol(1)==-80.,"自由逛街回到普通轨")
	phase="natural_end"
	key("lunch")
	step(30)
	ck(m.theme=="hearthside" and m.amount==1. and not m.ended,"午饭主题")
	# 让音频线程自己走完最后一小节，不发假信号。
	m.lead.seek(m.lead.stream.get_length()-.22)
	var until:=Time.get_ticks_msec()+1600
	while not m.ended and Time.get_ticks_msec()<until:await process_frame
	step(36)
	ck(m.theme=="hearthside" and m.ended and not m.lead.playing and m.amount==0. and m.lead.volume_db==-80.,"曲终后停止")
	ck(m.selected==m.MARKET and vol(1)==m.LEVEL_DB and vol(0)==-80.,"午饭后回餐摊环境曲")
	key("lunch",8)
	step(30)
	ck(m.ended and not m.lead.playing and m.amount==0.,"同段再翻页不重播")
	key("street")
	step(26)
	ck(m.theme=="hills" and not m.ended and m.lead.playing,"换段可再次播放")
	phase="release"
	var f:=FileAccess.open(OUT+"snow_theme_music.tsv",FileAccess.WRITE)
	if f==null:
		printerr("FAIL 证据写盘失败 "+OUT)
		quit(3)
		return
	f.store_string("阶段\t观察\t数值\n"+"\n".join(rows)+"\n")
	f.close()
	app.queue_free()
	await process_frame
	await create_timer(.16).timeout
	print("SNOW_THEME_MUSIC %d checks, %d failures"%[checks,errors])
	print("未测：音频实际输出（--audio-driver Dummy）、像素与画面、真机触屏、真实存档与玩家目录")
	quit(1 if errors else 0)

func _initialize()->void:
	if not env_ok():
		quit(2)
		return
	main.call_deferred()
