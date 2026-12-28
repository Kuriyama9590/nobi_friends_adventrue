extends Node
## 发声只跟已显示的台词走。字数、重绘、切换自动阅读都不会改变播放次数。
signal spoken(who:int,mood:String,text:String)

const Phrase=preload("res://snow_street/spoken_phrase.gd")
const BANK=Phrase.BANK
const Moods=preload("res://snow_street/tale_moods.gd")
const FEEL:=Phrase.FEEL
const GAIN:=[-8.7,-8.1,-9.5,-8.9,-10.]
const CHORUS:=5
# 《开饭啦》台下四只：Nobi、Bobo、Bibi、Yesbi。Banban 在鼓台，是额外跟喊的第五声。
const CHORUS_ROLES:=[0,1,2,4]
# 四声同时长时把每声压低，合成峰值不超过原单声最大增益；单声上限用于额外限幅。
const CHORUS_PAD_DB:=-12.1
const CHORUS_LIMIT_DB:=-20.
# 只给确实有转折的长句再接半声。单击、暂停或变场立即取消未到的后半句。
const AFTER:={
	"paper:1":[1.38,"恼"],"menu:8":[1.98,"惊"],"coats:5":[2.35,"惊"],
	"frame:2":[1.98,"问"],"sewing:0":[3.96,"困"],"morning:11":[1.25,"问"],
	"morning:12":[3.12,"困"],"parcels:2":[3.4,"笑"],"breakfast:9":[2.04,"笑"],
	"prints:8":[1.27,"恼"],"album:9":[1.54,"笑"],"mantel:3":[1.89,"笑"],
	"street:0":[2.72,"柔"],"walk:8":[1.82,"问"],
}
const STAGE:={
	"嗯。":"柔","这边还漏风。":"柔","哎，我多绕了一圈！":"惊","你多咬一口嘛。":"恼",
	"哎，太大了！":"惊","小熊躲到了……":"柔","……一个谁也找不着它的地方。":"困",
	"嘘。小熊睡着了。":"困","再挤一挤。":"笑","我接着你！":"急","三，二，一！":"急",
	"今天还来得及抱一下吗？":"柔","来得及。":"柔","刚才那个是昨天的。":"笑",
	"阿嚏！……乐。":"惊","……乐。":"柔","咦，这么长啊。":"惊","下一位。":"笑",
}
var enabled:=true
var player:=AudioStreamPlayer.new()
var chorus_players:Array[AudioStreamPlayer]=[]
var chorus_phrases:Array=[]
var last_id:=-1
var last_text:=""
var elapsed:=0.
var gap:=0.
var stage_run:=-1
var last_event:Dictionary={}
var since_sound:=1.
var pending:=""
var reply:=[]
var last_clip:=[-1,-1,-1,-1,-1]
var quiet:=false
var phrase:Phrase
var attack:=0.
var turn_at:=0.

func _ready()->void:
	add_child(player)
	for i in CHORUS_ROLES.size():
		var voice:=AudioStreamPlayer.new()
		voice.name="ChorusVoice%d"%i
		add_child(voice)
		chorus_players.append(voice)

func _exit_tree()->void:
	silence()
	player.stream=null

func _cancel()->void:
	# 还没响过的那一句重新露出来时，应当有一次开口的机会。
	if pending!="":
		last_text=""
		last_id=-1
	pending=""
	reply=[]

func silence()->void:
	_cancel()
	phrase=null
	_stop_players()
	_drop_chorus()

func _stop_players()->void:
	if player.playing:player.stop()
	for voice in chorus_players:
		if voice.playing:voice.stop()

func _drop_chorus()->void:
	_stop_players()
	for voice in chorus_players:
		voice.stream=null
	chorus_phrases=[]

func _volume_db(who:int,mood:String,tail:bool,group:=false)->float:
	var level:float=GAIN[who]+(CHORUS_PAD_DB if group else 0.)-(2.1 if quiet else 0.)-(1.55 if tail else 0.)-(1.4 if mood in ["惊","困"] else 0.)
	return clampf(level,-48.,CHORUS_LIMIT_DB if group else 0.)

func _mood(text:String)->String:
	if STAGE.has(text):return STAGE[text]
	if text.begins_with("嘘") or text.contains("晚安"):return "困"
	if text.begins_with("哎呀") or text.begins_with("啊？"):return "惊"
	if text.contains("？"):return "问"
	if text.contains("！"):return "笑"
	if text.begins_with("……") or text.begins_with("我帮"):return "柔"
	return "闲"

func _start(who:int,mood:String,tail:=false)->void:
	if who<0 or who>CHORUS or not FEEL.contains(mood) or mood=="":return
	if who==CHORUS:
		_start_chorus(mood,tail)
		return
	var used:=phrase.used_parts if tail and phrase!=null else 0
	phrase=Phrase.new()
	phrase.build(who,last_text,mood,quiet,tail,turn_at,used)
	attack=elapsed
	since_sound=0.
	last_clip[who]=phrase.lead
	_stop_players()
	_drop_chorus()
	if not enabled:return
	player.stream=phrase.stream
	player.pitch_scale=phrase.pitch
	player.volume_db=_volume_db(who,mood,tail)
	player.play()
	spoken.emit(who,mood,last_text)

func _start_chorus(mood:String,tail:=false)->void:
	var previous:=chorus_phrases
	var next:Array=[]
	for i in CHORUS_ROLES.size():
		var role:int=CHORUS_ROLES[i]
		var part:=Phrase.new()
		var used:=int(previous[i].used_parts) if tail and i<previous.size() else 0
		part.build(role,last_text,mood,quiet,tail,turn_at,used)
		next.append(part)
		last_clip[role]=part.lead
	chorus_phrases=next
	attack=elapsed
	since_sound=0.
	_stop_players()
	player.stream=null
	for voice in chorus_players:
		voice.stream=null
	if not enabled:return
	for i in CHORUS_ROLES.size():
		var role:int=CHORUS_ROLES[i]
		var voice:AudioStreamPlayer=chorus_players[i]
		var part:Phrase=chorus_phrases[i]
		voice.stream=part.stream
		voice.pitch_scale=part.pitch
		voice.volume_db=_volume_db(role,mood,tail,true)
		voice.play()
	spoken.emit(CHORUS,mood,last_text)

func lips(who:int,words:String)->Vector2:
	if phrase==null or phrase.role!=who or phrase.who_text!=words:return Vector2.ZERO
	# 把轻微的音频缓冲也算进画面，停顿、静音、无音频输出均沿用同一套时间。
	var clock:=elapsed-attack
	return phrase.lips(clock)

func _say(dt:float,who:int,text:String,mood:String="",stamp:String="")->void:
	if who<0 or who>CHORUS or text=="" or mood=="静":
		_empty(dt)
		return
	gap=0.
	if who!=last_id or text!=last_text:
		last_id=who
		last_text=text
		elapsed=0.
		pending=mood if mood!="" else _mood(text)
		reply=AFTER.get(stamp,[])
		turn_at=0. if reply.is_empty() else reply[0]
		phrase=null
		# 新一句要等玩家停下翻页才开口，上一个人的尾音在换人时收住。
		_stop_players()
		_drop_chorus()
	elapsed+=dt
	# 玩家连续点过几行时，只让停下来读的那句发声。
	if pending!="" and elapsed>=.075 and since_sound>.24:
		_start(who,pending)
		pending=""
	elif not reply.is_empty() and elapsed>=reply[0] and since_sound>.8:
		_start(who,reply[1],true)
		reply=[]

func _empty(dt:float)->void:
	_cancel()
	phrase=null
	_drop_chorus()
	gap+=dt
	if gap>.24:
		last_text=""
		last_id=-1

func mix(g,delta:float)->void:
	var dt:=clampf(delta,0.,.1)
	since_sound+=dt
	var tale=g.tale
	quiet=(tale.guiding() and tale.st.key in ["pages","book","sewing","clock","quilt"]) or (g.eve.active and g.eve.story.scene=="book")
	if not enabled and (player.playing or chorus_players.any(func(voice):return voice.playing)):
		_stop_players()
	if g.yard.active:
		var words:Array=g.yard.voice
		if not g.music.focused or words.size()!=2 or g.snapping:silence()
		else:_say(dt,words[0],words[1])
		return
	if g.outing.active:
		var line:Array=g.outing.voice
		if not g.music.focused or line.size()!=3:silence()
		else:_say(dt,line[0],line[2],line[1])
		return
	if not g.music.focused or g.welcome.active or g.sim.pace==0. or g.confirming_save() or g.arcade.active or g.after.echo.active or tale.sleigh.active or tale.dawn.again or g.fitting.active:
		silence()
		return
	if g.eve.active:
		if g.eve.paused or g.eve.hud_hidden or g.eve.capturing:
			silence()
			return
		if stage_run!=g.eve.generation:
			stage_run=g.eve.generation
			last_id=-1
		var line:Array=g.eve.spoken_line
		# 保存或拍照提示暂时盖住字幕。记住已经说过的那句。
		if line.size()==2 and line[0]!="":_say(dt,g.sim.HEROES.find(line[0]),line[1])
		else:silence()
		return
	if not g.ui.visible or g.ui.expanded or g.ui.page!="" or g.snapping or g.album_viewing():
		silence()
		return
	if tale.guiding():
		if tale.cutting or tale.moving or tale.action=="beat" or tale.beats.target>0 or tale.dawn.hearth.spin>=0.:
			silence()
			return
		if not tale.paper.is_visible_in_tree() or tale.old.is_empty() or tale.old.speaker<0:
			_empty(dt)
			return
		var key:String=tale.st.key
		var stamp:String=tale.Book.stamp(tale.st)
		var mood:=""
		if tale.action!="":
			mood=Moods.CUES.get(stamp,"")
			stamp=""
		elif tale.talking:
			var row:String=Moods.PAGES.get(key,"")
			if tale.st.line<row.length():mood=row[tale.st.line]
			if key=="album" and tale.st.line in [7,8,9] and not tale.has_print():
				mood="问柔笑"[tale.st.line-7]
				stamp=""
		_say(dt,tale.old.speaker,tale.old.text,mood,stamp)
		return
	var moments=g.art.moments
	var bubble=moments.bubble
	if not is_same(last_event,moments.current):
		last_event=moments.current
		if not last_event.is_empty():last_id=-1
	if bubble.is_visible_in_tree():_say(dt,bubble.speaker,bubble.line)
	elif g.ui.speaker.is_visible_in_tree():_say(dt,g.ui.speech_id,g.ui.speech_text)
	elif not last_event.is_empty():silence()
	else:_empty(dt)
