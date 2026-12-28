extends SceneTree
## 《开饭啦》齐声名牌与四声回放的自检。只看名称、音源归属、静音、音量上限、去重与中断。
## 运行：Godot 4.8 --headless --audio-driver Dummy --path game --script res://tests/snow_chorus.gd -- --isolated

const Chatter=preload("res://snow_street/chatter.gd")
const Ribbon=preload("res://snow_street/tale_ribbon.gd")
const OUT:="user://"

var checks:=0
var errors:=0
var rows:Array[String]=[]
var heard:Array=[]

func ck(ok:bool,label:String,detail:Variant=null)->void:
	checks+=1
	if ok:
		rows.append("PASS\t%s\t%s"%[label,str(detail)])
		return
	errors+=1
	var row:="FAIL\t%s\t%s"%[label,str(detail)]
	rows.append(row)
	print(row)

func note(label:String,detail:Variant=null)->void:
	rows.append("NOTE\t%s\t%s"%[label,str(detail)])

func on_spoken(who:int,mood:String,text:String)->void:
	heard.append([who,mood,text])

func any_playing(c:Node)->bool:
	if c.player.playing:return true
	for voice in c.chorus_players:
		if voice.playing:return true
	return false

func any_stream(c:Node)->bool:
	if c.player.stream!=null:return true
	for voice in c.chorus_players:
		if voice.stream!=null:return true
	return false

func reset(c:Node,enabled:=true)->void:
	c.silence()
	c.last_id=-1
	c.last_text=""
	c.elapsed=0.
	c.gap=0.
	c.since_sound=1.
	c.pending=""
	c.reply=[]
	c.quiet=false
	c.enabled=enabled
	heard.clear()

func test_ribbon()->void:
	var ribbon:=Ribbon.new()
	root.add_child(ribbon)
	ribbon.setup(null)
	var cases:=[[-2,"",-1],[-1,"",-1],[0,"Nobi",0],[1,"Bobo",1],[2,"Bibi",2],
		[3,"Banban",3],[4,"Yesbi",4],[5,"大家",5],[6,"",-1],[99,"",-1]]
	for row in cases:
		var raw:int=row[0]
		var wanted:String=row[1]
		var kept:int=row[2]
		ribbon.paint({"mode":"talk","speaker":raw,"text":"来啦——！","primary":"下一句","secondary":""})
		ck(ribbon._speaker==kept,"名牌说话者保留或归旁白",[raw,ribbon._speaker,kept])
		ck(ribbon._speaker_label.text==wanted,"名牌文字",[raw,ribbon._speaker_label.text,wanted])
		ck(ribbon._speaker_label.visible==(wanted!=""),"名牌显示",[raw,wanted,ribbon._speaker_label.visible])
	ck(Ribbon.speaker_name(5)=="大家" and Ribbon.speaker_name(6)=="","说话者工具不越界")
	ck(Ribbon.SPEAKERS.size()==5,"五人名单保持五只",Ribbon.SPEAKERS)
	ribbon.queue_free()
	await process_frame

func test_chatter()->void:
	var c:=Chatter.new()
	root.add_child(c)
	c.spoken.connect(on_spoken)
	await process_frame
	ck(c.CHORUS==5 and c.CHORUS_ROLES==[0,1,2,4],"齐声成员为台下四只",c.CHORUS_ROLES)
	ck(c.chorus_players.size()==4,"四只各有原音播放器",c.chorus_players.size())

	for who in [-2,6,99]:
		reset(c)
		c._say(.05,who,"越界不应发声","闲","")
		c._say(.05,who,"越界不应发声","闲","")
		ck(heard.is_empty() and not any_playing(c),"越界说话者静音",[who,heard])

	reset(c,false)
	c._say(.05,5,"静音时不应发声","笑","")
	c._say(.05,5,"静音时不应发声","笑","")
	ck(heard.is_empty() and not any_playing(c) and not any_stream(c),"关闭说话声后不启动齐声")

	reset(c)
	var text:="来啦——！"
	c._say(.05,5,text,"笑","")
	ck(heard.is_empty() and not any_playing(c),"齐声开口前读字间隔")
	c._say(.05,5,text,"笑","")
	ck(heard==[[5,"笑",text]],"齐声只发一次外显事件",heard)
	ck(c.chorus_phrases.size()==4 and not c.player.playing,"四声不使用单人播放器",c.chorus_phrases.size())
	var refs:=c.chorus_phrases.duplicate()
	var levels:Array=[]  # [bias, normal, quiet]
	var total_linear:=0.
	var valid_parts:=true
	for i in c.CHORUS_ROLES.size():
		var role:int=c.CHORUS_ROLES[i]
		var part=refs[i]
		var voice:AudioStreamPlayer=c.chorus_players[i]
		ck(part.role==role and not part.cuts.is_empty(),"分声使用本人样本",[role,part.role,part.cuts.size()])
		valid_parts=valid_parts and part.cuts.all(func(cut):return int(cut.z/12)==role)
		ck(voice.stream==part.stream and voice.playing,"分声正在播放同一份原音",[role,voice.playing])
		var db:float=voice.volume_db
		levels.append([role,db,0.0])
		total_linear+=pow(10.,db/20.)
		ck(is_finite(db) and db<=c.CHORUS_LIMIT_DB+.001,"齐声每声限幅",[role,db,c.CHORUS_LIMIT_DB])
	ck(valid_parts and not 3 in c.CHORUS_ROLES,"Banban 不在台下四声内",c.CHORUS_ROLES)
	var solo_peak:=0.
	for gain in c.GAIN:solo_peak=maxf(solo_peak,pow(10.,gain/20.))
	ck(total_linear<=solo_peak+.0001,"四声合成幅度不超过单声最大档",[total_linear,solo_peak])
	ck(c.last_clip[0]>=0 and c.last_clip[1]>=0 and c.last_clip[2]>=0 and c.last_clip[4]>=0 and c.last_clip[3]==-1,"齐声记录四只取样",c.last_clip)

	for _i in 8:c._say(.05,5,text,"笑","")
	ck(heard.size()==1,"重复刷新不重播齐声",heard)
	var same:bool=true
	for i in refs.size():same=same and is_same(c.chorus_phrases[i],refs[i])
	ck(same,"重复刷新不重建音句",same)

	c.silence()
	ck(not any_playing(c) and not any_stream(c) and c.chorus_phrases.is_empty(),"中断停止全部齐声并清空流",[any_playing(c),any_stream(c),c.chorus_phrases.size()])
	ck(heard.size()==1,"中断不补发事件",heard.size())

	reset(c)
	c._say(.05,5,"第一句","笑","")
	c._say(.05,5,"第二句","笑","")
	ck(heard.is_empty() and not any_playing(c),"连续翻页未停稳不开口",heard)
	c._say(.05,5,"第二句","笑","")
	ck(heard==[[5,"笑","第二句"]],"连续翻页只播最后一句",heard)

	reset(c)
	c._say(.05,5,"正常齐声","笑","")
	c._say(.05,5,"正常齐声","笑","")
	var normal:Array=[]
	for voice in c.chorus_players:normal.append(voice.volume_db)
	ck(normal.size()==4,"正常齐声四轨音量",normal)
	reset(c)
	c.quiet=true
	c._say(.05,5,"轻声齐声","笑","")
	c._say(.05,5,"轻声齐声","笑","")
	for i in c.chorus_players.size():
		var db:float=c.chorus_players[i].volume_db
		ck(is_finite(db) and db<=c.CHORUS_LIMIT_DB+.001 and absf((float(normal[i])-db)-2.1)<.02,"轻声齐声降低音量",[i,normal[i],db])

	reset(c)
	c._say(.05,5,"齐声","笑","")
	c._say(.05,5,"齐声","笑","")
	c._say(.05,0,"Nobi 接话","笑","")
	ck(not any_playing(c) and c.chorus_phrases.is_empty(),"新说话者立即收住齐声",[any_playing(c),c.chorus_phrases.size()])
	for _i in 4:
		c.since_sound+=.1
		c._say(.1,0,"Nobi 接话","笑","")
	ck(c.player.playing and heard.back()==[0,"笑","Nobi 接话"],"齐声后单声正常接续",[c.player.playing,heard])
	c._drop_chorus()
	c.queue_free()
	await process_frame
	await process_frame

func test_life_encore()->void:
	var app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	var c:Node=app.chatter
	reset(c)
	c.spoken.connect(on_spoken)
	app.tale.begin()
	app.tale.st.auto_read=false
	app.tale.reset()
	app.tale.st.key="encore"
	app.tale.st.line=0
	app.tale.st.away=false
	app.sim.done["tale_cue"]="encore:0"
	app.tale.go_to(true)
	app.ui.render()
	for _i in 8:app._process(.05)
	ck(app.tale.old.get("speaker",-1)==5,"《开饭啦》原句以齐声送入字幕",app.tale.old)
	ck(app.tale.paper._speaker==5 and app.tale.paper._speaker_label.text=="大家","实际纸签名牌显示大家",[app.tale.paper._speaker,app.tale.paper._speaker_label.text])
	ck(heard.size()==1 and heard[0][0]==5 and heard[0][2]=="来啦——！","实际剧情只触发一次四声齐声",heard)
	ck(not c.player.playing and c.chorus_phrases.size()==4 and c.chorus_players.all(func(voice):return voice.playing),"实际剧情启动四只台下原音",[c.player.playing,c.chorus_phrases.size()])
	reset(c)
	app.queue_free()
	await process_frame
	await process_frame

func main()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await test_ribbon()
	await test_chatter()
	await test_life_encore()
	await create_timer(.25).timeout
	note("环境",[DisplayServer.get_name(),AudioServer.get_driver_name(),OS.get_user_data_dir()])
	var file:=FileAccess.open(OUT+"snow_chorus.tsv",FileAccess.WRITE)
	file.store_string("结果\t检查项\t证据\n"+"\n".join(rows)+"\n")
	file.close()
	print("SNOW_CHORUS %d checks, %d failures"%[checks,errors])
	quit(1 if errors else 0)

func _initialize()->void:
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() or not ud.begins_with(base):
		printerr("请使用 --headless --audio-driver Dummy 和 --isolated，并把 APPDATA 等隔离到独立验证目录")
		quit(2)
		return
	main.call_deferred()
