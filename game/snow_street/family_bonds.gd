extends RefCounted
## 只收真实发生的共同经历。每次事件存一份，十对伙伴都从同一份参与名单查找。
const Diary=preload("res://snow_street/family_diary.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
const Gestures=preload("res://snow_street/family_bonds_gestures.gd")
const MAX_EVENTS:=96
const FIELDS:=["version","events","serial","day","invite","replies","offered","playing"]
const EVENT_FIELDS:=["id","date","time","who","kind","detail","photo"]
const INVITE_FIELDS:=["event","lead","mate","date","ready"]
const REPLY_FIELDS:=["event","lead","mate","date","answer"]
var events:Array=[]
var serial:=0
var day:=0
var invite:={}
var replies:Array=[]
var offered:Array=[]
var action:={}
var elapsed:=0.
var quiet:=0.
var viewer:=-1
var _last_bed:=-1.
var _photo_id:=""
var _bear_party:=[]

static func enabled(sim)->bool:
	return sim.days.purse.unlocked and sim.days.tale.at_leisure()

static func key(a:int,b:int)->String:
	return "%d:%d"%[mini(a,b),maxi(a,b)]

func history(a:int,b:int)->Array:
	if a==b or a not in range(5) or b not in range(5):return []
	return events.filter(func(event):return a in event.who and b in event.who)

func event(id:int)->Dictionary:
	for row in events:
		if row.id==id:return row
	return {}

static func recall_text(source:Dictionary)->String:
	return (Diary.calendar(source.date)+" · "+source.kind+"。"+source.detail).left(120)

# 只从完成的回复反查原件。同日有多张照片或同名活动也不靠猜最近一次。
func source_for(record:Dictionary)->Dictionary:
	if record.kind!="共同回忆":return {}
	for reply in replies:
		if reply.answer!="accept" or reply.date!=record.date or [reply.lead,reply.mate]!=record.who:continue
		var source:=event(reply.event)
		if source.is_empty():continue
		var legacy:String=("又想起了那次"+source.kind+"。"+source.detail).left(120)
		if record.detail==recall_text(source) or record.detail==legacy:return source
	return {}

func remember(sim,kind:String,who:Array,detail:String)->void:
	if who.size()<2 or not Diary._valid_people(who) or kind.is_empty() or detail.is_empty():return
	var date:=Diary.day(sim)
	if not Diary._date_ok(date):return
	for old in events:
		if old.date==date and old.kind==kind and old.who==who and old.detail==detail and old.photo==_photo_id:return
	serial+=1
	var row:={"id":serial,"date":date,"time":clampi(int(sim.minutes),0,1439),"kind":kind.left(24),"who":who.duplicate(),"detail":detail.left(120),"photo":_photo_id}
	events.append(row)
	if events.size()>MAX_EVENTS:
		# 保留最早的共同经历，给后续的日常留出空间。
		var oldest:Dictionary=events.pop_at(1)
		replies=replies.filter(func(r):return r.event!=oldest.id)
		offered.erase(oldest.id)
		if invite.get("event",-1)==oldest.id:invite.clear()
		if action.get("event",-1)==oldest.id:_stop()

## 用实际入镜的角色位掩码。相机外的人、未保存的相片和单人照不构成共同经历。
func photo(sim,id:String,framed:int)->bool:
	if not enabled(sim) or not Diary._photo_id(id) or framed<0 or framed>31:return false
	var leaf:Dictionary=sim.days.diary.pages.get(Diary.day(sim),{})
	if id not in leaf.get("photos",[]) or not sim.days.photos.any(func(pic):return pic.id==id):return false
	if events.any(func(row):return row.photo==id):return false
	var people:=[]
	for i in 5:
		if framed&(1<<i):people.append(i)
	if people.size()<2:return false
	if sim.selected in people:
		people.erase(sim.selected)
		people.push_front(sim.selected)
	var names:=PackedStringArray()
	for i in people:names.append(sim.HEROES[i])
	_photo_id=id
	var detail:="、".join(names)+"一起留了张合影。"
	var n:=1
	for row in events:
		if row.date==Diary.day(sim) and row.photo!="":n+=1
	if n>1:detail+="这是今天第%d张合影。"%n
	sim.days.diary.record(sim,"合影",people,detail)
	_photo_id=""
	return events.any(func(row):return row.photo==id)

## 截图前只对入镜伙伴补一次动作。下一次生活绘制自然恢复。
func prepare_photo(game,framed:int)->void:
	if not enabled(game.sim) or not game.snapping or game.sim.actor().zone!=0 or framed<1 or framed>31:return
	if game.yard.active or game.arcade.active or game.eve.active or game.sim.days.night.playing() or game.sim.story>0.:return
	if game.sim.days.duet.action!="" or game.sim.days.habits._pair_running() or not action.is_empty():return
	var who:=[]
	for i in 5:
		if framed&(1<<i):who.append(i)
	if who.size()<2:return
	for i in who:
		var frame:=Gestures.family(game,i,events,who)
		if frame.is_empty():continue
		var model:Node3D=game.art.models[i]
		model.rotation=frame.rot
		model.animate(frame.pose,frame.cel,game.sim.time,false)

func meal(sim,people:Array,item:String)->void:
	if not enabled(sim) or not Diary._valid_people(people) or people.size()<2 or item.is_empty():return
	sim.days.diary.record(sim,"围桌",people,"围坐在一起，分着吃了"+item+"。")

## 仅在「书里跑出来的小熊」实际同行到机台时设置。普通进店、离场和读档都清空。
func bear_party(sim,people:Array)->void:
	_bear_party.clear()
	if not enabled(sim) or not Diary._valid_people(people) or people.size()!=2 or 2 not in people or 4 not in people:return
	if sim.selected!=people[0] or not Choices.near(sim,2,4):return
	if sim.people[2].zone!=4 or sim.people[4].zone!=4:return
	_bear_party=people.duplicate()

func bear_won(sim,prize:int)->bool:
	if not enabled(sim) or prize!=1 or _bear_party.is_empty():return false
	if sim.selected!=_bear_party[0] or not Choices.near(sim,2,4) or sim.actor().zone!=4:return false
	sim.days.diary.record(sim,"找小熊",_bear_party,"一起在抓娃娃机里找到了蜂蜜熊。")
	_bear_party.clear()
	return true

func _bed(sim)->void:
	if not sim.people.all(func(a):return a.zone==2 and a.busy=="睡觉" and not a.tasks.is_empty() and a.tasks[0].kind=="睡觉"):
		_last_bed=-1.
		return
	var left:float=sim.people[0].remaining
	if _last_bed<0. and left>=17.9:
		sim.days.diary.record(sim,"睡前",[0,1,2,3,4],"五只都到齐了，挤在一起说了晚安。")
	_last_bed=left

func _stop()->void:
	action={}
	elapsed=0.
	quiet=0.
	viewer=-1

static func _idle(sim,a:int,b:int)->bool:
	if not enabled(sim) or sim.pace<=0. or sim.meeting or sim.story>0. or sim.manual or sim.is_bedtime():return false
	if sim.days.night.active>=0 or sim.days.night.ending or (sim.days.using!="" and sim.days.until>sim.time):return false
	if sim.days.duet.action!="" or sim.days.duet.state=="invited":return false
	if not sim.days.habits.invite.is_empty() or sim.days.habits._pair_running():return false
	if sim.actor().zone not in [1,2] or sim.people[a].zone!=sim.actor().zone:return false
	for i in [a,b]:
		var person:Dictionary=sim.people[i]
		if not person.auto or not Choices.free_to_play(person) or person.bath_wait or person.remaining>0.:return false
		if sim.days.habits._listed(i) or sim.days.habits._reserved(sim,i):return false
	return Choices.near(sim,a,b,2.48)

func holds_pair(sim)->bool:
	if invite.get("date",0)!=Diary.day(sim):return false
	# 开口后留短暂回应时间。忽略纸条不会让两只整天停在原地。
	return action.get("accepted",false) or sim.time<invite.ready+12.

# 先翻到最近一件真实经历，再从在场的人里挑一对。回复历史已经随档保存。
func _propose(sim)->Dictionary:
	var last_reply:={}
	var last_pair:=[]
	var skipped:={}
	for index in replies.size():
		var reply:Dictionary=replies[index]
		last_reply[key(reply.lead,reply.mate)]=index+1
	if not replies.is_empty():
		var last:Dictionary=replies.back()
		last_pair=[last.lead,last.mate]
		if last.answer in ["decline","cancel"] and sim.days.habits._date(day)-sim.days.habits._date(last.date)==1:
			skipped=event(last.event)
	var nearby:={}
	for n in range(events.size()-1,-1,-1):
		var row:Dictionary=events[n]
		if row.date>=day or row.id in offered or row.kind=="共同回忆":continue
		var count:int=row.who.size()
		var best:={}
		var lowest:=2147483647
		# 多人合影和晚安不再固定从名单第一位排起。换人先来、婉拒和中止都算主动回应。
		var offset:=posmod(int(row.id)-1,count) if count>2 else 0
		for i in count:
			var a:int=row.who[(offset+i)%count]
			for j in range(i+1,count):
				var b:int=row.who[(offset+j)%count]
				var pair:=key(a,b)
				if pair=="3:4" and row.kind=="合奏":continue
				if a in last_pair and b in last_pair and not skipped.is_empty() and skipped.kind==row.kind and skipped.detail==row.detail:continue
				if not nearby.has(pair):nearby[pair]=_idle(sim,a,b)
				if not nearby[pair]:continue
				# 同样久没开口时，先让刚说过话的歇一歇，再照顾玩家正在陪的伙伴。
				var recent:int=last_reply.get(pair,0)
				var overlap:=int(a in last_pair)+int(b in last_pair)
				var rank:=recent*6+overlap*2+int(sim.selected!=a and sim.selected!=b)
				if rank>=lowest:continue
				var lead:=a
				if sim.selected==a:lead=b
				elif sim.selected!=b and recent>0:lead=replies[recent-1].mate
				lowest=rank
				best={"event":row.id,"lead":lead,"mate":b if lead==a else a,"date":day,"ready":sim.time}
		if not best.is_empty():return best
	return {}

func _reply(sim,answer:String)->void:
	var reply:Dictionary=invite.duplicate()
	reply.erase("ready")
	reply.answer=answer
	replies.append(reply)
	if replies.size()>MAX_EVENTS:replies.pop_front()
	invite={}
	sim.days.wave+=1

func can_accept(sim)->bool:
	return not invite.is_empty() and invite.date==Diary.day(sim) and sim.time>=invite.ready and _idle(sim,invite.lead,invite.mate)

func respond(sim,answer:String,id:=-1)->bool:
	if invite.is_empty() or (id>=0 and invite.event!=id) or not enabled(sim) or invite.date!=Diary.day(sim):return false
	if action.get("accepted",false):return false
	if answer=="later":
		if sim.time<invite.ready:return false
		invite.ready=sim.time+30.
		_stop()
		sim.days.wave+=1
		return true
	if answer=="decline":
		_stop()
		_reply(sim,"decline")
		return true
	if answer!="accept" or not can_accept(sim):return false
	action=invite.duplicate()
	action.accepted=true
	viewer=sim.selected
	elapsed=0.
	sim.days.wave+=1
	return true

func swap(sim,id:int)->bool:
	if invite.is_empty() or invite.event!=id or action.get("accepted",false) or not can_accept(sim):return false
	var first:int=invite.lead
	invite.lead=invite.mate
	invite.mate=first
	_stop()
	sim.days.wave+=1
	return true

func cancel(sim)->void:
	if not action.get("accepted",false):return
	_stop()
	_reply(sim,"cancel")

func update(sim,dt:float)->void:
	if not enabled(sim) or dt<=0. or sim.pace<=0.:return
	var today:=Diary.day(sim)
	if today!=day:
		if action.get("accepted",false):cancel(sim)
		day=today
		invite={}
		_stop()
	_bed(sim)
	if not invite.is_empty() and (sim.days.duet.action!="" or sim.days.duet.state=="invited" or not sim.days.habits.invite.is_empty() or sim.days.habits._pair_running()):
		if action.get("accepted",false):cancel(sim)
		else:
			_stop()
			invite.clear()
			sim.days.wave+=1
		return
	if not action.is_empty():
		if viewer!=sim.selected or not _idle(sim,action.lead,action.mate):
			if action.get("accepted",false):cancel(sim)
			else:_stop()
			return
		elapsed+=dt
		var length:float=Gestures.length(event(action.event),action)
		if elapsed>=length:
			if action.accepted:
				var source:=event(action.event)
				var participants:=[action.lead,action.mate]
				_reply(sim,"accept")
				sim.days.diary.record(sim,"共同回忆",participants,recall_text(source))
			_stop()
		return
	if not invite.is_empty() or events.is_empty() or (not replies.is_empty() and replies.back().date==day):return
	if sim.days.duet.action!="" or sim.days.duet.state=="invited" or not sim.days.habits.invite.is_empty() or sim.days.habits._pair_running():
		quiet=0.
		return
	quiet+=dt
	if quiet<1.2:return
	quiet=0.
	var proposal:=_propose(sim)
	if proposal.is_empty():return
	invite=proposal
	offered.append(invite.event)
	action=invite.duplicate()
	action.accepted=false
	viewer=sim.selected
	sim.days.wave+=1

func pose(game,i:int)->Dictionary:
	var sim=game.sim
	if not enabled(sim) or game.tale.guiding() or game.eve.active or game.arcade.active or game.yard.active or game.outing.active or game.fitting.active or game.workshop.active:return {}
	if sim.days.duet.action!="" or sim.days.duet.state=="invited" or not sim.days.habits.invite.is_empty() or sim.days.habits._pair_running():return {}
	if not action.is_empty() and i in [action.lead,action.mate] and _idle(sim,action.lead,action.mate):
		return Gestures.pair(game,i,action,event(action.event),elapsed)
	return Gestures.family(game,i,events)

func save()->Dictionary:
	if events.is_empty():return {}
	var playing:={}
	if action.get("accepted",false):playing={"viewer":viewer,"elapsed":elapsed}
	return {"version":1,"events":events.duplicate(true),"serial":serial,"day":day,"invite":invite.duplicate(true),"replies":replies.duplicate(true),"offered":offered.duplicate(),"playing":playing}

static func _valid_event(row:Variant)->bool:
	if not row is Dictionary or row.size()!=EVENT_FIELDS.size() or not row.has_all(EVENT_FIELDS):return false
	if not row.id is int or row.id<1 or not Diary._date_ok(row.date) or not row.time is int or row.time not in range(1440):return false
	if not Diary._valid_people(row.who) or row.who.size()<2:return false
	if not row.kind is String or row.kind.is_empty() or row.kind.length()>24 or not row.detail is String or row.detail.is_empty() or row.detail.length()>120:return false
	if not row.photo is String or (row.photo!="" and (row.kind!="合影" or not Diary._photo_id(row.photo))):return false
	return true

static func _valid_link(row:Variant,known:Dictionary,pending:bool)->bool:
	var fields:Array=INVITE_FIELDS if pending else REPLY_FIELDS
	if not row is Dictionary or row.size()!=fields.size() or not row.has_all(fields):return false
	if not row.event is int or not known.has(row.event) or not Diary._date_ok(row.date):return false
	var source:Dictionary=known[row.event]
	if not row.lead is int or not row.mate is int or row.lead==row.mate or row.lead not in source.who or row.mate not in source.who:return false
	if row.date<=source.date:return false
	if pending:return row.ready is float and is_finite(row.ready) and row.ready>=0.
	return row.answer in ["accept","decline","cancel"]

static func _valid(data:Dictionary)->bool:
	if data.size()!=FIELDS.size() or not data.has_all(FIELDS) or not data.version is int or data.version!=1:return false
	if not data.serial is int or data.serial<1 or data.serial>2147483647 or not data.day is int or (data.day!=0 and not Diary._date_ok(data.day)):return false
	if not data.events is Array or data.events.is_empty() or data.events.size()>MAX_EVENTS:return false
	if not data.offered is Array or data.offered.size()>MAX_EVENTS or not data.replies is Array or data.replies.size()>MAX_EVENTS or not data.invite is Dictionary:return false
	var known:={}
	var photos:=[]
	var last:=0
	for row in data.events:
		if not _valid_event(row) or row.id<=last:return false
		if row.photo!="":
			if row.photo in photos:return false
			photos.append(row.photo)
		known[row.id]=row
		last=row.id
	if last!=data.serial:return false
	for id in data.offered:
		if not id is int or not known.has(id) or data.offered.count(id)!=1:return false
	var answered:=[]
	for row in data.replies:
		if not _valid_link(row,known,false) or row.event not in data.offered or row.event in answered:return false
		answered.append(row.event)
	if not data.invite.is_empty():
		if not _valid_link(data.invite,known,true) or data.invite.date!=data.day or data.invite.event not in data.offered or data.invite.event in answered:return false
	if not data.playing is Dictionary:return false
	if not data.playing.is_empty():
		var state:Dictionary=data.playing
		if data.invite.is_empty() or state.size()!=2 or not state.has_all(["viewer","elapsed"]):return false
		if not state.viewer is int or state.viewer not in range(5) or not state.elapsed is float or not is_finite(state.elapsed) or state.elapsed<0.:return false
		var request:Dictionary=data.invite.duplicate()
		request.accepted=true
		if state.elapsed>=Gestures.length(known[request.event],request):return false
	return true

func restore(data:Variant)->bool:
	if not data is Dictionary or (not data.is_empty() and not _valid(data)):return false
	var copy:Dictionary=data.duplicate(true)
	events=copy.get("events",[])
	serial=copy.get("serial",0)
	day=copy.get("day",0)
	invite=copy.get("invite",{})
	replies=copy.get("replies",[])
	offered=copy.get("offered",[])
	_stop()
	var playing:Dictionary=copy.get("playing",{})
	if not playing.is_empty():
		action=invite.duplicate()
		action.accepted=true
		viewer=playing.viewer
		elapsed=playing.elapsed
	_last_bed=-1.
	_photo_id=""
	_bear_party.clear()
	return true
