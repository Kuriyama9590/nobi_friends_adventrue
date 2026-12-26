extends Node
## 小屋和夜市各留在上次听到的小节。剧情旋律按段播放一次，不跟着翻页和游戏时钟重头奏。
const HOME:=0
const MARKET:=1
const REST:=-1
const LEVEL_DB:=-8.
const TRACKS:=[preload("res://snow_street/kitchen_tune.res"),preload("res://snow_street/fair_tune.res")]

const THEMES:={
	"hills":preload("res://snow_street/hills_tune.res"),
	"outing":preload("res://snow_street/outing_tune.res"),
	"bedtime":preload("res://snow_street/bedtime_tune.res"),
	"music_box":preload("res://snow_street/music_box_tune.res"),
	"keepsake":preload("res://snow_street/keepsake_tune.res"),
	"reprise":preload("res://snow_street/reprise_tune.res"),
	"hearthside":preload("res://snow_street/hearthside_tune.res"),
}
var lead:=AudioStreamPlayer.new()
var theme:=""
var ended:=false
var amount:=0.
var duck:=0.

var enabled:=true
var players:Array[AudioStreamPlayer]=[]
var levels:=[0.,0.]
var selected:=REST
var focused:=true

func _ready()->void:
	lead.volume_db=-80.
	lead.finished.connect(_finish)
	add_child(lead)
	for music in TRACKS:
		var p:=AudioStreamPlayer.new()
		p.stream=music
		p.volume_db=-80.
		add_child(p)
		players.append(p)

func _finish()->void:
	lead.volume_db=-80.
	ended=true
	amount=0.

func _exit_tree()->void:
	finish()

func finish()->void:
	# 退场先停掉声部并解绑流，让音频服务器释放播放实例后再销毁场景。
	for p in players+[lead]:
		p.stop()
		p.stream_paused=false
		p.stream=null

func _notification(what:int)->void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		focused=false
		silence()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		focused=true

func silence()->void:
	selected=REST
	amount=0.
	lead.volume_db=-80.
	lead.stream_paused=true
	for i in players.size():
		levels[i]=0.
		players[i].volume_db=-80.
		players[i].stream_paused=true

func room(g)->int:
	# 给独奏、窗台的八音盒、梦里的铃声和两面鼓留白。
	if not enabled or not focused or g.welcome.active or g.confirming_save():return REST
	var tale=g.tale
	if g.outing.active:return HOME if g.outing.scene==0 else MARKET
	if g.sim.pace==0.:return REST
	if g.arcade.active or g.after.echo.active or tale.sleigh.active or tale.dawn.again or tale.dawn.hearth.spin>=0.:return REST
	if g.eve.active and g.eve.paused:return REST
	if tale.guiding():
		match tale.st.key:
			"pot","midnight","quilt","morning","answer","encore":return REST
			"night","octopus","sweet","fish","candy","walk","lunch":return MARKET
			"clock","frame","photo","spring","pages","book","sewing","hearth","parcels","breakfast","stockings":return HOME
	var a:Dictionary=g.sim.actor()
	if a.busy=="睡觉":return REST
	if a.zone==0 and a.p.y< -32. and a.p.y> -55.:return MARKET
	if a.zone in [18,19,20]:return MARKET
	return HOME

func cue(key:String)->String:
	match key:
		"paper","menu","scarf","street":return "hills"
		"market","milk","poster":return "outing"
		"pages","book","sewing","clock":return "bedtime"
		"hearth":return "music_box"
		"parcels","breakfast":return "keepsake"
		"album","mantel":return "reprise"
		"lunch":return "hearthside"
	return ""

func _score(g,dt:float,full:float,cover:bool)->void:
	var wanted:="bedtime" if cover else cue(g.tale.st.key)
	var audible:bool=(cover or g.tale.guiding()) and selected!=REST
	# 用一个声部换段。中途去逛逛、失焦、暂停或关音乐都保留同一段的播放位置。
	if theme!=wanted and amount<=0.:
		lead.stop()
		theme=wanted
		ended=false
		lead.stream=THEMES.get(wanted)
	var use:bool=audible and wanted!="" and not ended
	if use:selected=REST
	var to:float=full if use and wanted==theme else 0.
	var fade:=.28 if not audible else .62 if to==0. else .93
	var was:=amount
	amount=move_toward(amount,to,dt/fade)
	if amount<=0.:
		if was>0.:
			lead.stream_paused=true
			lead.volume_db=-80.
		return
	if was<=0.:
		lead.stream_paused=false
		if not lead.playing:lead.play()
	lead.volume_db=LEVEL_DB-duck+linear_to_db(sin(amount*PI*.5))

func mix(g,dt:float,cover:=false)->void:
	selected=room(g)
	var seconds:=clampf(dt,0.,.1)
	var soft:bool=(not g.outing.active and (g.ui.page!="" or g.ui.expanded)) or g.eve.active
	var full:=.48 if soft else 1.
	var prior:=duck
	duck=move_toward(duck,2.6 if g.chatter.player.playing else 0.,seconds*(34. if g.chatter.player.playing else 6.))
	_score(g,seconds,full,cover)
	for i in players.size():
		var target:float=full if i==selected else 0.
		var before:float=levels[i]
		if before==target and prior==duck:continue
		var p:=players[i]
		var duration:=.27 if selected==REST else 1.18
		levels[i]=move_toward(before,target,seconds/duration)
		if levels[i]<=0.:
			p.volume_db=-80.
			p.stream_paused=true
			continue
		p.volume_db=LEVEL_DB-duck+linear_to_db(sin(levels[i]*PI*.5))
		if before==0.:
			p.stream_paused=false
			if not p.playing:p.play()
