extends RefCounted
## 首曲、最新一曲、获奖票根和待接拍的演奏各有所指，后一次完曲不改写先前的约定。
const Choices=preload("res://snow_street/companion_choices.gd")
const Songs=preload("res://snow_street/drum_repertoire.gd")
const PARTY:=[3,4]
const PAIR:="3:4"
const STATIONS:=["双鼓舞台","练习鼓","选曲台"]
const STATES:=["","waiting","invited","later","declined","answered"]
const FIELDS:=["version","pairs","state","day","lead","greeted"]
const SONG_FIELDS:=["date","who","mate","station","mode","variant","easy"]
var pairs:={}
var state:=""
var day:=0
var lead:=-1
var greeted:=0
var _invitation:Dictionary={}
var _ticket:Dictionary={}

# 只有动作进度和场景避让接口不进存档。读档后手帐仍可接拍，不再播开场。
var available:Callable
var action:=""
var elapsed:=0.
var _quiet:=0.
var _viewer:=-1
var _checked_stub:=false
var _busy_since_answer:=false

static func partner(i:int)->int:
	return PARTY[1] if i==PARTY[0] else PARTY[0]

static func date_of(sim)->int:
	return sim.year*10000+sim.month*100+sim.date

static func stamp(date:int)->String:
	var md:="%02d/%02d"%[date/100%100,date%100]
	return "%d/%s"%[date/10000,md] if date>=10000 else md+"（旧票根）"

static func _valid_date(date:int,legacy:=false)->bool:
	var year:=date/10000
	if not (legacy and year==0) and (year<2026 or year>9999):return false
	var month:=date/100%100
	if month<1 or month>12:return false
	var leap:=year%4==0 and (year%100!=0 or year%400==0)
	return date%100>=1 and date%100<=[31,29 if leap else 28,31,30,31,30,31,31,30,31,30,31][month-1]

static func _key(who:int,mate:int)->String:
	return "%d:%d"%[mini(who,mate),maxi(who,mate)]

func invitation_song()->Dictionary:
	if not _invitation.is_empty():return _invitation.duplicate()
	return pairs[PAIR].first.duplicate() if pairs.has(PAIR) else {}

func invitation_title()->String:
	return Songs.title(invitation_song().get("song_id",Songs.SNOW))

func stub_title()->String:
	return Songs.title(_ticket.get("song_id",Songs.SNOW))

## 只读真实完曲。没有模式和难度的旧票根不提供重玩建议。
func previous(who:int,mate:int,piece:int)->Dictionary:
	var row:Dictionary=pairs.get(_key(who,mate),{})
	if row.is_empty():return {}
	if piece!=Songs.SNOW:
		var saved:Dictionary=row.get("new_songs",{})
		return saved[piece].duplicate() if saved.has(piece) else {}
	for song:Dictionary in [row.last,row.first]:
		if song.date>=10000 and not song.has("song_id"):return song.duplicate()
	return {}

func save()->Dictionary:
	if not _checked_stub and pairs.is_empty() and _ticket.is_empty():return {}
	var data:={"version":1,"pairs":pairs.duplicate(true),"state":state,"day":day,"lead":lead,"greeted":greeted}
	# 仅有原曲时维持旧档形状。换过约定或点播过新歌才需要独立记录。
	var extended:bool=not _ticket.is_empty() or (pairs.has(PAIR) and invitation_song()!=pairs[PAIR].first)
	for row:Dictionary in pairs.values():
		if row.has("new_songs"):extended=true
	if extended:
		data.version=2
		data.invitation=invitation_song()
		data.ticket=_ticket.duplicate()
	return data

static func _valid_song(song:Variant,key:String,extended:=false)->bool:
	if not song is Dictionary or not song.has_all(SONG_FIELDS) or not song.station is String:return false
	var picked:bool=song.has("song_id")
	if song.size()!=SONG_FIELDS.size()+int(picked):return false
	for field in ["date","who","mate","mode","variant"]:
		if not song[field] is int:return false
	if song.who not in range(5) or song.mate not in range(5) or song.who==song.mate or _key(song.who,song.mate)!=key:return false
	if not _valid_date(song.date,true):return false
	if song.date<10000:
		return not picked and song.station=="" and song.mode==-1 and song.variant==-1 and song.easy==null
	if picked:
		if not extended or not song.song_id is int or song.song_id not in [Songs.KITCHEN,Songs.RIVER]:return false
		if song.variant!=0 or song.station not in ["双鼓舞台","选曲台"]:return false
	return song.station in STATIONS and song.mode in [1,2] and song.variant in range(4) and song.easy is bool

static func _valid_row(row:Dictionary,key:String,extended:bool,origin:Dictionary,ticket:Dictionary)->bool:
	if not row.has_all(["count","first","last"]) or row.size()!=3+int(row.has("new_songs")):return false
	if not row.count is int or row.count<1 or row.count>2147483647:return false
	if not _valid_song(row.first,key,extended) or not _valid_song(row.last,key,extended):return false
	if row.count==1 and row.first!=row.last:return false
	if row.count>1 and row.last.date<10000:return false
	var evidence:Array=[row.first]
	if row.count>1:evidence.append(row.last)
	if key==PAIR and not origin.is_empty():
		if origin.date<10000 and origin!=row.first:return false
		if origin not in evidence:evidence.append(origin)
	if not ticket.is_empty() and key==_key(ticket.who,ticket.mate) and ticket not in evidence:evidence.append(ticket)
	if row.has("new_songs"):
		if not extended or not row.new_songs is Dictionary or row.new_songs.is_empty() or row.new_songs.size()>2:return false
		for piece:Variant in row.new_songs:
			var record:Variant=row.new_songs[piece]
			if not piece is int or piece not in [Songs.KITCHEN,Songs.RIVER]:return false
			if not _valid_song(record,key,true) or record.get("song_id",-1)!=piece:return false
			if row.last.get("song_id",-1)==piece and row.last!=record:return false
			if record not in evidence:evidence.append(record)
	if evidence.size()>row.count:return false
	for record:Dictionary in evidence:
		if record.has("song_id") and not row.get("new_songs",{}).has(record.song_id):return false
	return true

static func _valid(data:Dictionary)->bool:
	if not data.has_all(FIELDS) or not data.version is int or data.version not in [1,2]:return false
	var extended:bool=data.version==2
	if data.size()!=FIELDS.size()+(2 if extended else 0):return false
	if not data.pairs is Dictionary or data.pairs.size()>10 or not data.state is String or data.state not in STATES:return false
	if not data.day is int or not data.lead is int or not data.greeted is int:return false
	var origin:Dictionary={}
	var ticket:Dictionary={}
	if extended:
		if not data.has_all(["invitation","ticket"]) or not data.invitation is Dictionary or not data.ticket is Dictionary:return false
		origin=data.invitation
		ticket=data.ticket
		if data.pairs.has(PAIR):
			if not _valid_song(origin,PAIR,true):return false
		elif not origin.is_empty():return false
		if not ticket.is_empty():
			if not ticket.get("who") is int or not ticket.get("mate") is int or not ticket.has("song_id"):return false
			var ticket_key:=_key(ticket.who,ticket.mate)
			if not _valid_song(ticket,ticket_key,true):return false
			if not data.pairs.is_empty() and not data.pairs.has(ticket_key):return false
	var legacy:=false
	var extra:=not ticket.is_empty()
	for key in data.pairs:
		var row:Variant=data.pairs[key]
		if not key is String or not row is Dictionary or not _valid_row(row,key,extended,origin,ticket):return false
		if row.has("new_songs") or (key==PAIR and extended and origin!=row.first):extra=true
		if row.first.date<10000:
			if legacy:return false
			legacy=true
	if extended and not extra:return false
	if legacy and not ticket.is_empty():return false
	if not data.pairs.has(PAIR):return data.state=="" and data.lead==-1 and data.day==0 and data.greeted==0
	if data.state=="" or not _valid_date(data.day,data.state=="waiting"):return false
	if data.state=="waiting":
		var first:int=data.pairs[PAIR].first.date
		if extended and (origin.has("song_id") or origin!=data.pairs[PAIR].first) and data.day!=origin.date:return false
		return data.lead==-1 and data.greeted==0 and (data.day==first or (data.day>=10000 and data.pairs[PAIR].count>1))
	if data.lead not in PARTY:return false
	if data.state=="answered":return data.greeted==0 or (_valid_date(data.greeted) and data.greeted>=data.day)
	return data.greeted==0

func restore(data:Dictionary)->bool:
	if not data.is_empty() and not _valid(data):return false
	pairs=data.get("pairs",{}).duplicate(true)
	state=data.get("state","")
	day=data.get("day",0)
	lead=data.get("lead",-1)
	greeted=data.get("greeted",0)
	_invitation=data.get("invitation",{}).duplicate()
	_ticket=data.get("ticket",{}).duplicate()
	_checked_stub=not data.is_empty() and (_ticket.is_empty() or not pairs.is_empty())
	_busy_since_answer=false
	_stop()
	return true

## 旧票根只有月日和一对确切姓名，不能由萝卜币、奖券或支线状态补出参与者。
func recover_stub(sim)->void:
	if _checked_stub or not sim.days.purse.unlocked or sim.days.tale.active():return
	_checked_stub=true
	var stub:Variant=sim.arcade.get("stub")
	if not _ticket.is_empty() and pairs.is_empty():
		# 剧情中的新票在解锁后才转为共同经历。票根的月日和左右两人必须都相符。
		var date_key:int=_ticket.date
		var expected:="%02d/%02d  %s × %s"%[date_key/100%100,date_key%100,sim.HEROES[_ticket.who],sim.HEROES[_ticket.mate]]
		if stub is String and stub==expected:
			_add(sim,_ticket.duplicate())
			return
		_ticket={}
	if not stub is String:return
	var parts:PackedStringArray=stub.split("  ")
	if parts.size()!=2 or parts[0].length()!=5:return
	var date:=parts[0].left(2).to_int()*100+parts[0].right(2).to_int()
	if not _valid_date(date,true) or parts[0]!="%02d/%02d"%[date/100,date%100]:return
	var names:=parts[1].split(" × ")
	if names.size()!=2:return
	var who:int=sim.HEROES.find(names[0])
	var mate:int=sim.HEROES.find(names[1])
	if who<0 or mate<0 or who==mate:return
	_add(sim,{"date":date,"who":who,"mate":mate,"station":"","mode":-1,"variant":-1,"easy":null})

func remember(sim,who:int,mate:int,station:String,mode:int,variant:int,easy:bool,piece:int=Songs.SNOW,first_ticket:bool=false)->bool:
	var song:={"date":date_of(sim),"who":who,"mate":mate,"station":station,"mode":mode,"variant":variant,"easy":easy}
	if piece!=Songs.SNOW:song.song_id=piece
	if not _valid_song(song,_key(who,mate),true):return false
	recover_stub(sim)
	if first_ticket and piece!=Songs.SNOW and _ticket.is_empty() and not sim.arcade.has("stub"):
		_ticket=song.duplicate()
	if not sim.days.purse.unlocked or sim.days.tale.active():return false
	_add(sim,song)
	return true

func _add(sim,song:Dictionary)->void:
	var key:=_key(song.who,song.mate)
	var row:Dictionary=pairs.get(key,{"count":0,"first":song})
	row.count=mini(row.count+1,2147483647)
	row.last=song
	var debut:=false
	if song.has("song_id"):
		if not row.has("new_songs"):row.new_songs={}
		debut=not row.new_songs.has(song.song_id)
		row.new_songs[song.song_id]=song.duplicate()
	pairs[key]=row
	# 不覆盖正在等回应的曲子。已经接过拍的家庭，每首新作初次完曲各有一次新的机会。
	if key==PAIR and (state in ["","declined"] or (state=="answered" and debut)):
		_stop()
		greeted=0
		_busy_since_answer=false
		_invitation=song.duplicate()
		state="waiting"
		day=song.date
		lead=-1
	sim.days.wave+=1

func at_home(sim)->bool:
	if sim.pace<=0. or sim.meeting or sim.story>0. or sim.manual or sim.days.night.active>=0 or sim.days.night.ending:return false
	if not sim.days.purse.unlocked or sim.days.tale.active() or (sim.days.using!="" and sim.days.until>sim.time):return false
	var zone:int=sim.actor().zone
	if zone not in [1,2]:return false
	for i in PARTY:
		var a:Dictionary=sim.people[i]
		if not a.auto or a.zone!=zone or not Choices.free_to_play(a) or a.remaining>0. or a.bath_wait:return false
	return true

func _stop()->void:
	action=""
	elapsed=0.
	_quiet=0.
	_viewer=-1

func _play(sim,what:String)->void:
	_stop()
	_viewer=sim.selected
	action=what
	sim.days.wave+=1

func update(sim,dt:float)->void:
	if dt<=0.:return
	if not _checked_stub:recover_stub(sim)
	if state=="" or state=="declined":return
	var today:=date_of(sim)
	# 接拍后当天必须真去忙过再闲下来，翻页、切人和读档都不算。招呼每天至多一次。
	if state=="answered" and greeted==0 and today==day and not _busy_since_answer:
		for i in PARTY:
			if not Choices.free_to_play(sim.people[i]):
				_busy_since_answer=true
				break
	if action=="":
		if state=="invited":return
		if state=="answered":
			if today<=greeted or today<day or (today==day and not _busy_since_answer):return
		elif day<10000:
			if today%10000==day:return
		elif today<=day:return
	if not at_home(sim) or (available.is_valid() and not available.call()):
		_stop()
		return
	if action!="":
		elapsed+=dt/sim.pace
		if _viewer!=sim.selected or elapsed>=3.2:_stop()
		return
	_quiet+=dt/sim.pace
	if _quiet<.45:return
	if state=="answered":
		greeted=today
		_play(sim,"greet")
		return
	# 旁观时由发出这次约定的那一曲的搭档先敲。
	var origin:=invitation_song()
	lead=partner(sim.selected) if sim.selected in PARTY else origin.mate
	state="invited"
	day=today
	_play(sim,"invite")
	var callout:="咚、咚……"
	if origin.has("song_id"):callout="《%s》　%s"%[invitation_title(),"笃、笃……" if origin.song_id==Songs.KITCHEN else "一步、两步……"]
	sim.say("%s　%s%s，最后一下留给你！　·　手帐「约好了」"%[sim.HEROES[lead],callout,sim.HEROES[partner(lead)]])

func respond(sim,choice:String)->bool:
	if state!="invited" or choice not in ["answered","later","declined"]:return false
	if not sim.days.purse.unlocked or sim.days.tale.active() or date_of(sim)<day:return false
	if choice=="answered" and not at_home(sim):return false
	state=choice
	day=date_of(sim)
	_stop()
	if choice=="answered":
		_play(sim,"answer")
		sim.days.diary.record(sim,"合奏",[lead,partner(lead)],"在家接上了《%s》的最后一拍"%invitation_title())
		sim.say("%s　咚！这回我接住啦！"%sim.HEROES[partner(lead)])
	else:sim.days.wave+=1
	return true
