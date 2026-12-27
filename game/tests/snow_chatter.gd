extends SceneTree
## 五小只的说话声。沿用 HY4 的隔离环境和记录方法，主会话改成实际翻页、暂停和读回开关。
## 只经真实 life._process(delta) 调用 chatter.mix(g,delta)，不替换实现、不模拟音频输出。
## 后台静音隔离：--headless --audio-driver Dummy -- --free-life --isolated，APPDATA 指向 verify 目录。
## 证据写 game/builds/verify/snow_chatter/。
const OUT:="res://builds/verify/snow_chatter/"
const DT:=0.05

var app:Node
var c:Node
var spoken:Array=[]  # [who, mood, text]
var checks:=0
var errors:=0
var phase:="init"
var rows:Array[String]=[]

func ck(ok:bool,label:String,detail:Variant=null)->void:
	checks+=1
	if ok:return
	errors+=1
	var line:="FAIL [%s] %s%s"%[phase,label," | "+str(detail) if detail!=null else ""]
	print(line)
	rows.append(line)

func note(label:String,detail:Variant=null)->void:
	rows.append("%s\t%s\t%s"%[phase,label,str(detail)])
	print("OBS ",label," | ",detail)

func ready_env()->bool:
	var flags:=OS.get_cmdline_user_args()
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not "--free-life" in flags or not "--isolated" in flags \
			or not "snow_chatter" in ud:
		printerr("拒绝非隔离运行：需要 --headless --audio-driver Dummy -- --free-life --isolated 且 APPDATA 指向 snow_chatter")
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	return true

func frame(n:=1)->void:
	for _i in n:app._process(DT)

func clear()->void:
	spoken.clear()

func on_spoken(who:int,mood:String,text:String)->void:
	spoken.append([who,mood,text])

func find_button(txt:String)->Button:
	for b in app.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and txt in (b as Button).text:return b
	return null

func goto(key:String,line:int)->void:
	app.tale.reset()
	app.tale.st.key=key
	app.tale.st.line=line
	app.tale.st.away=false
	app.tale.go_to(true)
	app.ui.render()

func verify_bank()->void:
	phase="bank"
	var book=app.tale.Book
	var moods=c.Moods
	var lines:=0
	for key in book.Pages:
		var data:String=moods.PAGES.get(key,"")
		var script:Array=book.Pages[key].lines
		ck(data.length()==script.size(),"每句都有情绪",key)
		for mark in data:
			ck(c.FEEL.contains(mark),"合法情绪",[key,mark])
			lines+=1
	for tag in book.CUES:
		var cue:Array=book.CUES[tag]
		var silent:bool=cue[1]<0 or cue[0]=="beat"
		var mood:String=moods.CUES.get(tag,"")
		ck(mood=="静" if silent else mood.length()==1 and c.FEEL.contains(mood),"提示与旁白",tag)
	ck(moods.CUES.size()==book.CUES.size() and moods.PAGES.size()==book.Pages.size(),"无多余映射")
	note("对白及互动提示",[lines,book.CUES.size()])
	for who in 5:
		for index in 12:
			var wav:AudioStreamWAV=c.BANK.get_list_stream(who*12+index)
			ck(wav!=null and wav.loop_mode==0 and wav.get_length()>.12 and wav.get_length()<1.97 and wav.mix_rate==32000,"有效短样本",[who,index])

func more_dialogue()->void:
	phase="keepsakes"
	var d=app.tale
	d.leave()
	for key in ["scarf","star","book","photo","midnight"]:
		clear()
		ck(app.eve.start(key),"进入互动演出",key)
		frame(10)
		var line:Array=app.eve.story.line()
		ck(spoken.size()==1 and spoken[0][0]==app.sim.HEROES.find(line[0]) and spoken[0][2]==line[1],"演出中的说话人",[key,line,spoken])
		app.eve.freeze(true)
		frame(2)
		ck(not c.player.playing,"暂停时不发声",key)
		app.eve.freeze(false)
		frame(7)
		ck(spoken.size()==1,"暂停恢复不重播",key)
		if key=="book":
			app.eve.note="已保存"
			app.eve.note_until=app.eve.story.clock+.53
			frame(18)
			ck(spoken.size()==1,"提示盖住 0.53 秒后同一句不重播",spoken)
		app.eve.leave()
		frame(7)
	phase="companions"
	var moments=app.art.moments
	app.ui.show_page("")
	app.sim.story=0.
	app.sim.select(0)
	for i in 5:
		app.sim.clear(i)
		app.sim.people[i].zone=1
		app.sim.people[i].p=app.sim.PARTY[i]
		app.sim.people[i].face=0.
	app.last_zone=-1
	app._update_view()
	for i in 5:
		moments.halt()
		app.sim.select(i)
		app.tracked=Vector3.INF
		frame(10)
		clear()
		ck(moments.greet(app,i,"face",1),"触碰同伴",i)
		frame(15)
		ck(spoken.size()==1 and spoken[0][0]==i and spoken[0][2]==moments.bubble.HELLO[i][0],"气泡只读一次",[i,spoken,moments.bubble.visible])
		moments.halt()
		frame(8)
	clear()
	app.sim.say("试验中的操作提示")
	frame(6)
	ck(spoken.is_empty(),"操作提示不发声")

func main()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	c=app.chatter
	c.spoken.connect(on_spoken)
	verify_bank()
	phase="opening"
	if not c.enabled:app.toggle_chatter()
	app.tale.begin()
	app.tale.st.auto_read=false
	app.ui.render()
	frame(7)
	ck(spoken==[[2,"笑",app.tale.Book.Pages.paper.lines[0][1]]],"开场只响一遍",spoken)
	ck(c.player.stream==c.phrase.stream and c.phrase.cuts[0].z==25,"Bibi 的笑声")
	app.tale.render(app.ui)
	app.ui.rebuild()
	frame(9)
	ck(spoken.size()==1,"重画字幕不重播",spoken)
	clear()
	app.tale.choose()
	frame(6)
	ck(spoken.size()==1 and spoken[0][0]==0 and spoken[0][1]=="惊","Nobi 抢答",spoken)
	frame(39)
	ck(spoken.size()==2 and spoken[1][1]=="恼","长句中的第二个反应",spoken)
	clear()
	for i in 3:
		app.tale.choose()
		app.ui.render()
		frame(1)
	frame(7)
	ck(spoken.size()==1 and spoken[0][2]==app.tale.current[1],"连点只听落下的一句",spoken)
	phase="roles"
	for row in [["menu",0,3],["menu",3,1],["menu",8,4],["menu",4,0],["menu",5,2]]:
		clear()
		goto(row[0],row[1])
		frame(8)
		ck(spoken.size()==1 and spoken[0][0]==row[2],"角色轮换",row)
		var clip:int=c.last_clip[row[2]]
		ck(clip>=0 and c.player.stream==c.phrase.stream and c.phrase.cuts.all(func(x):return x.z/12==row[2]),"每人用自己的样本",row)
	phase="quiet"
	clear()
	goto("paper",3)
	frame(1)
	ck(spoken.is_empty(),"开口前的读字间隔")
	app.sim.pace=0.
	frame(2)
	ck(not c.player.playing,"暂停")
	app.sim.pace=1.
	app.ui.expanded=true
	frame(2)
	app.ui.expanded=false
	app.welcome.active=true
	frame(3)
	app.welcome.active=false
	frame(6)
	ck(spoken.size()==1 and spoken[0][2]==app.tale.current[1],"暂停前没响过，重新显示时只说一遍",spoken)
	goto("paper",1)
	frame(9)
	clear()
	app.tale.cutting=true
	app.tale.cut_left=.41
	frame(2)
	ck(not c.player.playing and c.reply.is_empty(),"转场不补后半句")
	for row in [["pot",0],["encore",0],["menu",6],["morning",3]]:
		goto(row[0],row[1])
		frame(10)
		ck(spoken.is_empty() and not c.player.playing,"旁白与敲击",row)
	phase="options"
	var prefs:=ConfigFile.new()
	var music:bool=app.music.enabled
	var sounds:bool=app.eve.audio
	goto("paper",0)
	frame(7)
	app.ui.show_page("时光")
	var options:=find_button("声音与操作")
	ck(options!=null,"时光有声音与操作页签")
	if options:
		options.pressed.emit()
		app.ui.render()
		await process_frame
		ck(app.ui.daily.clock_tab=="声音与操作","显式进入声音与操作")
	var button:=find_button("说话声")
	ck(button!=null,"声音与操作有说话声开关")
	if button:
		button.pressed.emit()
		ck(not c.enabled and not c.player.playing,"关掉即停")
		ck(app.music.enabled==music and app.eve.audio==sounds,"其他声部不变")
		prefs.load(app.PREFS)
		ck(prefs.get_value("sound","chatter",true)==false,"保留关闭状态")
		var again:Node=load("res://snow_street/life.tscn").instantiate()
		root.add_child(again)
		again.set_process(false)
		ck(not again.chatter.enabled,"重新进游戏仍关闭")
		again.queue_free()
		app.ui.show_page("")
		goto("paper",1)
		clear()
		frame(40)
		ck(spoken.is_empty(),"关掉后新句和转折都静音")
		app.toggle_chatter()
		goto("paper",2)
		frame(8)
		ck(spoken.size()==1 and c.enabled,"重开后新句发声")
	more_dialogue()
	var f:=FileAccess.open(OUT+"snow_chatter.tsv",FileAccess.WRITE)
	f.store_string("阶段\t观察\t数值\n"+"\n".join(rows)+"\n")
	f.close()
	app.queue_free()
	await process_frame
	await create_timer(.16).timeout
	print("SNOW_CHATTER %d checks, %d failures"%[checks,errors])
	quit(1 if errors else 0)

func _initialize()->void:
	if not ready_env():
		quit(2)
		return
	main.call_deferred()
